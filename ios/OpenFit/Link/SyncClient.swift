import CoreBluetooth
import Foundation
import AudioToolbox
import UIKit
import OSLog

/// Downloads the watch's recording files over the OpenFit link (Bluetooth), resuming where each file left off.
/// Protocol: see LinkServer.kt. LIST returns "name,size" lines; GET returns the bytes from an offset with a checksum.
@Observable
final class SyncClient: NSObject {
    enum State: Equatable {
        case idle, bluetoothOff, unauthorized, scanning, connecting, preparing, listing, downloading, done
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var lines: [String] = []
    private(set) var filesNew = 0
    private(set) var bytesNew = 0
    /// When a sync last finished. Kept across launches and also told to the watch, which shows it too.
    private(set) var lastSynced: Date? = UserDefaults.standard.object(forKey: "lastSynced") as? Date

    private var central: CBCentralManager?
    private var lastProgress = Date()
    private let log = Logger(subsystem: "app.openfit.OpenFit", category: "WatchLink")
    private var savedWatchID: UUID? {
        UserDefaults.standard.string(forKey: "linkedWatchUUID").flatMap(UUID.init(uuidString:))
    }
    private var watch: CBPeripheral?
    private var control: CBCharacteristic?
    private var dataChar: CBCharacteristic?

    private var listing = Data()
    private let actions = WatchActions()
    private var queue: [(name: String, remote: Int, local: Int)] = []
    private var current: (name: String, remote: Int, local: Int)?
    private var received = Data()
    private var startedAt = Date()
    private var sessionStart = Date()

    /// Where downloaded recordings live: Documents/Recordings/<session>/<file>.csv
    static var root: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    var isBusy: Bool { busy }
    private var busy: Bool { [.scanning, .connecting, .preparing, .listing, .downloading].contains(state) }

    /// Sync now. Reuses the open connection when there is one, otherwise looks for the watch.
    func start() {
        if state == .scanning { beginScan(); return }
        guard !busy else { return }
        beginRun()
        if let watch, watch.state == .connected, control != nil, dataChar?.isNotifying == true { return requestList() }
        state = .scanning
        if central == nil {
            // The restore identifier lets iOS relaunch the app in the background when the watch comes back in range.
            central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionRestoreIdentifierKey: "openfit.sync"])
        } else { beginScan() }
    }

    /// Called when the app opens or returns to the foreground: syncs if the last one is more than `minutes` old.
    func startIfDue(minutes: Double = 5) {
        // Foregrounding must recover a stalled discovery or transfer as well as an idle link.
        if busy, Date().timeIntervalSince(lastProgress) > 20 {
            note("Recovering the watch connection…")
            control = nil
            dataChar = nil
            state = .scanning
            if let watch, watch.state != .disconnected {
                central?.cancelPeripheralConnection(watch)
            } else {
                beginScan()
            }
            return
        }
        if watch?.state == .connected, dataChar?.isNotifying == true,
           let lastSynced, Date().timeIntervalSince(lastSynced) < minutes * 60 { return }
        start()
    }

    private func beginRun() { lines = []; filesNew = 0; bytesNew = 0; sessionStart = Date() }

    private func note(_ s: String) {
        lastProgress = Date()
        lines.append(s)
        log.notice("\(s, privacy: .public)")
    }

    private func beginScan() {
        guard let central, central.state == .poweredOn else { return }
        let connected = central.retrieveConnectedPeripherals(withServices: [LinkClient.serviceID])
        if let p = connected.first(where: { savedWatchID == nil || $0.identifier == savedWatchID }) {
            central.stopScan()
            watch = p; p.delegate = self; state = .connecting
            note("Reconnecting to the watch already linked to iOS…")
            central.connect(p)
            return
        }
        state = .scanning
        note("Looking for the watch…")
        central.scanForPeripherals(withServices: [LinkClient.serviceID])
        if let id = savedWatchID, let p = central.retrievePeripherals(withIdentifiers: [id]).first {
            watch = p; p.delegate = self
            if p.state == .disconnected { central.connect(p) }
        }
    }

    private func send(_ bytes: [UInt8]) {
        guard let watch, let control else { return }
        watch.writeValue(Data(bytes), for: control, type: .withResponse)
    }

    private var chunkSize: UInt16 {
        let payload = watch?.maximumWriteValueLength(for: .withoutResponse) ?? 20
        return UInt16(max(17, min(payload - 3, 500)))
    }

    private func localURL(_ name: String) -> URL { Self.root.appendingPathComponent(name) }

    private func localSize(_ name: String) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: localURL(name).path)[.size] as? Int) ?? 0
    }

    private func fail(_ message: String) {
        note("Failed: \(message)")
        state = .failed(message)
        if let watch, watch.state != .connected { central?.connect(watch) }
    }

    private func finish() {
        let seconds = max(Date().timeIntervalSince(sessionStart), 0.001)
        note(String(format: "Done: %d files updated, %.1f MB in %.0f s.", filesNew, Double(bytesNew) / 1_048_576, seconds))
        state = .done
        let now = Date()
        lastSynced = now
        UserDefaults.standard.set(now, forKey: "lastSynced")
        // Tell the watch, so it can show "Synced 2 min ago" too. The connection stays open for the next nudge.
        var cmd: [UInt8] = [0x41]
        withUnsafeBytes(of: UInt32(now.timeIntervalSince1970).littleEndian) { cmd += $0 }
        send(cmd)
        NotificationCenter.default.post(name: .recordingsChanged, object: nil)
        sendContacts()
        confirmToWatch()
    }

    /// Tells the watch exactly how many bytes of each file this phone now holds, so the watch can delete what it has safely handed over.
    private func confirmToWatch() {
        var lines: [String] = []
        if let e = FileManager.default.enumerator(at: Self.root, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) {
            for case let url as URL in e where url.pathExtension == "csv" {
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                lines.append("\(url.deletingLastPathComponent().lastPathComponent)/\(url.lastPathComponent),\(size)")
            }
        }
        let data = Data(lines.joined(separator: "\n").utf8)
        guard !data.isEmpty else { return }
        var offset = 0
        repeat {
            let end = min(offset + 150, data.count)
            let flags: UInt8 = UInt8((offset == 0 ? 1 : 0) | (end == data.count ? 2 : 0))
            send([0x43, flags] + [UInt8](data[offset..<end]))
            offset = end
        } while offset < data.count
    }

    /// Sends the contact list to the watch in small ordered pieces (bit 0 of the flag starts a list, bit 1 ends it).
    func sendContacts() {
        guard let data = ContactsSender.payload() else { return }
        let size = 150
        var offset = 0
        repeat {
            let end = min(offset + size, data.count)
            let flag: UInt8 = (offset == 0 ? 1 : 0) | (end == data.count ? 2 : 0)
            send([0x42, flag] + [UInt8](data[offset..<end]))
            offset = end
        } while offset < data.count
        note("Sent \(data.count / 1024) KB of contacts to the watch.")
    }

    /// Ask the watch to vibrate and show an alert so it can be found from the iPhone.
    func findWatch() {
        send([0x51])
        lines.append("Find Watch requested")
    }

    // MARK: Protocol

    private func requestList() {
        state = .listing
        listing = Data()
        let c = chunkSize
        send([0x01, UInt8(c & 0xFF), UInt8(c >> 8)])
    }

    private func parseListing() {
        let text = String(decoding: listing, as: UTF8.self)
        queue = text.split(separator: "\n").compactMap { line in
            let p = line.split(separator: ",")
            guard p.count == 2, let size = Int(p[1]), p[0] != "test.bin" else { return nil }
            if let session = p[0].split(separator: "/").first, DailyStore.retired.contains(String(session)) { return nil }
            let name = String(p[0])
            let local = localSize(name)
            return local < size ? (name, size, local) : nil
        }
        note("Watch has \(text.split(separator: "\n").count - 1) recording files; \(queue.count) need updating.")
        state = .downloading
        next()
    }

    private func next() {
        guard !queue.isEmpty else { return finish() }
        let item = queue.removeFirst()
        current = item
        received = Data(); startedAt = Date()
        let name = Array(item.name.utf8)
        var cmd: [UInt8] = [0x02, UInt8(name.count)] + name
        withUnsafeBytes(of: UInt32(item.local).littleEndian) { cmd += $0 }
        // At most 128 KB per request, saved as soon as it arrives, so a dropped link only costs the piece in flight.
        let piece = min(max(item.remote - item.local, 1), 131_072)
        withUnsafeBytes(of: UInt32(piece).littleEndian) { cmd += $0 }
        withUnsafeBytes(of: chunkSize.littleEndian) { cmd += $0 }
        send(cmd)
    }

    private func handle(_ d: Data) {
        guard d.count >= 3 else { return }
        let type = d[0]
        let body = d.dropFirst(3)
        switch type {
        case 0x50: // find-phone request from the watch
            log.notice("Find iPhone received via Bluetooth")
            note("Find iPhone requested by watch")
            for _ in 0..<8 { AudioServicesPlaySystemSound(1005) }
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case 0x60...0x65:
            let value = String(decoding: body, as: UTF8.self)
            let peer = watch
            Task { @MainActor in
                let result = await actions.perform(type, value)
                guard let peer, peer === watch, peer.state == .connected else { return }
                let limit = min(510, peer.maximumWriteValueLength(for: .withResponse) - 2)
                var bytes = Array(result.utf8.prefix(max(0, limit)))
                while !bytes.isEmpty && String(bytes: bytes, encoding: .utf8) == nil { bytes.removeLast() }
                send([0x70, type] + bytes)
            }
        case 0x12: listing.append(body)
        case 0x10: received.append(body)
        case 0x11:
            if state == .listing { return parseListing() }
            guard body.count >= 8, let item = current else { return }
            let b = Array(body)
            let total = Int(UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24)
            let crc = UInt32(b[4]) | UInt32(b[5]) << 8 | UInt32(b[6]) << 16 | UInt32(b[7]) << 24
            guard received.count == total, CRC32.checksum(received) == crc else { return fail("\(item.name) did not arrive intact") }
            append(received, to: item.name)
            bytesNew += received.count
            let nowLocal = item.local + received.count
            if nowLocal < item.remote && !received.isEmpty { queue.insert((item.name, item.remote, nowLocal), at: 0) } else { filesNew += 1 }
            let secs = max(Date().timeIntervalSince(startedAt), 0.001)
            note(String(format: "%@ +%d bytes (%.0f KB/s)", item.name, received.count, Double(received.count) / 1024 / secs))
            next()
        case 0x14:   // the watch says there may be new data
            if !busy { beginRun(); requestList() }
        case 0x1F: fail("watch said: " + (String(data: body, encoding: .utf8) ?? "error"))
        default: break
        }
    }

    private func append(_ data: Data, to name: String) {
        let url = localURL(name)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(data); try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
}

extension SyncClient: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn: beginScan()
        case .poweredOff: state = .bluetoothOff; note("Bluetooth is off.")
        case .unauthorized: state = .unauthorized; note("Bluetooth access is not allowed for OpenFit.")
        default: break
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard state == .scanning, savedWatchID == nil || p.identifier == savedWatchID else { return }
        note("Found the watch.")
        c.stopScan(); watch = p; p.delegate = self; state = .connecting
        if p.state != .connecting { c.connect(p) }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        c.stopScan()
        watch = p
        p.delegate = self
        control = nil
        dataChar = nil
        note("Bluetooth connected; preparing the command channel…")
        if !busy || state == .connecting { if state != .connecting { beginRun() } }
        state = .preparing
        p.discoverServices([LinkClient.serviceID])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { fail("could not connect") }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        control = nil; dataChar = nil
        state = .connecting
        note("Watch disconnected; reconnecting…")
        // A pending connect never times out and wakes the app when the watch is back, so the next sync starts by itself.
        c.connect(p)
    }

    func centralManager(_ c: CBCentralManager, willRestoreState dict: [String: Any]) {
        guard let p = (dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral])?.first else { return }
        watch = p; p.delegate = self
        beginRun()
        if p.state == .connected { state = .preparing; p.discoverServices([LinkClient.serviceID]) } else { c.connect(p) }
    }
}

extension SyncClient: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == LinkClient.serviceID }) else { return fail("watch service not found") }
        p.discoverCharacteristics([LinkClient.controlID, LinkClient.dataID], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        control = s.characteristics?.first { $0.uuid == LinkClient.controlID }
        dataChar = s.characteristics?.first { $0.uuid == LinkClient.dataID }
        guard let dataChar, control != nil else { return fail("watch characteristics missing") }
        p.setNotifyValue(true, for: dataChar)
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        if let error { return fail("could not subscribe: \(error.localizedDescription)") }
        if ch.isNotifying {
            UserDefaults.standard.set(p.identifier.uuidString, forKey: "linkedWatchUUID")
            log.notice("Watch command channel subscribed")
            note("Watch connected · Find iPhone ready")
            requestList()
        }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        if let error { fail("write failed: \(error.localizedDescription)") }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        if let v = ch.value, error == nil {
            lastProgress = Date()
            handle(v)
        }
    }
}

extension Notification.Name { static let recordingsChanged = Notification.Name("openfit.recordingsChanged") }
