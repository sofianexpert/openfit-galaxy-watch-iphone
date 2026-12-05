import CoreBluetooth
import Foundation
import Network

/// OpenFit Link v1, iPhone side (the watch side is LinkServer.kt).
/// Finds the watch by its service UUID, subscribes, lists files and downloads a file with an offset, then verifies it.
@Observable
final class LinkClient: NSObject {
    enum State: Equatable {
        case idle, bluetoothOff, unauthorized, scanning, connecting, preparing, transferring, done, linked
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var lines: [String] = []

    static let serviceID = CBUUID(string: "0B1F5C3A-7D2E-4A96-8C41-5E3A9D0F1A00")
    static let controlID = CBUUID(string: "0B1F5C3A-7D2E-4A96-8C41-5E3A9D0F1A01")
    static let dataID = CBUUID(string: "0B1F5C3A-7D2E-4A96-8C41-5E3A9D0F1A02")
    private static let testSize = 2 * 1024 * 1024

    private var central: CBCentralManager?
    private var watch: CBPeripheral?
    private var control: CBCharacteristic?
    private var data: CBCharacteristic?

    private enum Step { case list, full, resume, wifi }
    private var step: Step = .list
    private var received = Data()
    private var startedAt = Date()
    private var offset = 0
    private var lastSeq = -1
    private var gaps = 0
    private static let wifiSize = 16 * 1024 * 1024
    private var wifiConn: NWConnection?
    private var wifiBuf = Data()
    private var wifiHeaderEnd: Int?
    private var wifiExpected = 0
    private var wifiStart = Date()
    private var wifiAttempts = 0

    private var keepOpen = false

    /// keepOpen = true connects and stays connected (for notifications) instead of running the transfer test.
    func start(keepOpen: Bool = false) {
        self.keepOpen = keepOpen
        lines = []
        state = .scanning
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) }
        else { beginScan() }
        note("Starting")
    }

    func stop() {
        central?.stopScan()
        if let watch { central?.cancelPeripheralConnection(watch) }
        state = .idle
    }

    private func note(_ s: String) { lines.append(s) }

    /// Sends today's headline numbers to the watch, for its Today tile. Only real values are included.
    func pushSummary() {
        let snapshot = SnapshotStore.load() ?? .empty
        guard let json = try? JSONEncoder().encode(snapshot) else { return }
        send([0x40] + Array(json))
        note("Sent today's summary to the watch.")
    }

    private func beginScan() {
        guard let central, central.state == .poweredOn else { return }
        state = .scanning
        note("Looking for the watch…")
        central.scanForPeripherals(withServices: [Self.serviceID])
    }

    private func send(_ bytes: [UInt8]) {
        guard let watch, let control else { return }
        watch.writeValue(Data(bytes), for: control, type: .withResponse)
    }

    private func get(offset: Int) {
        let name = Array("test.bin".utf8)
        var cmd: [UInt8] = [0x02, UInt8(name.count)] + name
        withUnsafeBytes(of: UInt32(offset).littleEndian) { cmd += $0 }
        withUnsafeBytes(of: UInt32(0).littleEndian) { cmd += $0 }   // 0 = to end of file
        // Tell the watch how much file data fits in one notification: the negotiated ATT payload minus our 3-byte frame header.
        let payload = watch?.maximumWriteValueLength(for: .withoutResponse) ?? 20
        let chunk = UInt16(max(17, min(payload - 3, 500)))
        withUnsafeBytes(of: chunk.littleEndian) { cmd += $0 }
        note("Using \(chunk)-byte chunks")
        received = Data(); self.offset = offset; lastSeq = -1; gaps = 0; startedAt = Date()
        send(cmd)
    }

    private func finish(_ message: String) {
        note(message)
        state = .done
        if let watch { central?.cancelPeripheralConnection(watch) }
    }

    private func fail(_ message: String) {
        note("Failed: \(message)")
        state = .failed(message)
        if let watch { central?.cancelPeripheralConnection(watch) }
    }

    private func handleFrame(_ d: Data) {
        guard d.count >= 3 else { return }
        let type = d[0]
        let seq = Int(d[1]) | Int(d[2]) << 8
        let body = d.dropFirst(3)
        switch type {
        case 0x10:
            if lastSeq >= 0, seq != (lastSeq + 1) & 0xFFFF { gaps += 1 }
            lastSeq = seq
            received.append(body)
        case 0x11:
            guard body.count >= 8 else { return fail("short END frame") }
            let b = Array(body)
            let total = Int(UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24)
            let crc = UInt32(b[4]) | UInt32(b[5]) << 8 | UInt32(b[6]) << 16 | UInt32(b[7]) << 24
            verify(total: total, crc: crc)
        case 0x12:
            note("Files: " + (String(data: body, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "?"))
            step = .full; state = .transferring
            note("Downloading the full test file…")
            get(offset: 0)
        case 0x13:
            startWifi(String(data: body, encoding: .utf8) ?? "none")
        case 0x1F:
            fail("watch said: " + (String(data: body, encoding: .utf8) ?? "error"))
        default: break
        }
    }

    private func verify(total: Int, crc: UInt32) {
        let seconds = max(Date().timeIntervalSince(startedAt), 0.001)
        var bad = 0
        received.withUnsafeBytes { raw in
            for (i, byte) in raw.enumerated() where byte != UInt8(truncatingIfNeeded: (offset + i) &* 31 &+ 7) { bad += 1 }
        }
        let crcOK = CRC32.checksum(received) == crc
        let ok = received.count == total && crcOK && bad == 0
        let rate = Double(received.count) / 1024 / seconds
        note(String(format: "%@: %d bytes in %.1f s = %.1f KB/s, checksum %@, wrong bytes %d, gaps %d → %@",
                    step == .full ? "Full" : "Resume", received.count, seconds, rate, crcOK ? "ok" : "BAD", bad, gaps, ok ? "PASS" : "FAIL"))
        guard ok else { return fail("data did not match") }
        if step == .full {
            step = .resume
            note("Testing resume from the halfway point…")
            get(offset: Self.testSize / 2)
        } else {
            step = .wifi
            note("Bluetooth passed. Asking the watch for its Wi-Fi address…")
            send([0x04])
        }
    }

    // MARK: Wi-Fi fast lane

    private func startWifi(_ address: String) {
        guard address != "none", let colon = address.lastIndex(of: ":"),
              let port = UInt16(address[address.index(after: colon)...]), port > 0 else {
            return finish("Link test passed over Bluetooth. Wi-Fi skipped: the watch is not on Wi-Fi.")
        }
        let host = String(address[..<colon])
        note("Wi-Fi: connecting to \(host):\(port). iOS may ask for Local Network access.")
        wifiAttempts = 0
        connectWifi(host: host, port: port)
    }

    /// iOS leaves a connection "waiting" if it was started before Local Network access was granted, so retry on a fresh one.
    private func connectWifi(host: String, port: UInt16) {
        wifiConn?.cancel()
        wifiBuf = Data(); wifiHeaderEnd = nil; wifiExpected = 0
        wifiAttempts += 1
        let attempt = wifiAttempts
        let conn = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        wifiConn = conn
        conn.stateUpdateHandler = { [weak self] st in
            guard let self else { return }
            switch st {
            case .ready:
                self.wifiStart = Date()
                conn.send(content: Data("GET /test?size=\(Self.wifiSize) HTTP/1.1\r\nHost: watch\r\nConnection: close\r\n\r\n".utf8), completion: .contentProcessed { _ in })
                self.wifiReceive()
            case .waiting:
                guard attempt == self.wifiAttempts, attempt <= 5 else { return }
                self.note("Wi-Fi: waiting (try \(attempt) of 5). If iOS asked for Local Network access, tap Allow.")
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                    guard let self, attempt == self.wifiAttempts, self.state == .transferring, self.wifiConn === conn, conn.state != .ready else { return }
                    if attempt == 5 { self.fail("Wi-Fi could not connect. Check that the iPhone is on the same Wi-Fi as the watch and that Local Network access is on for OpenFit.") }
                    else { self.connectWifi(host: host, port: port) }
                }
            case .failed(let err): self.fail("Wi-Fi connection failed: \(err.localizedDescription)")
            default: break
            }
        }
        conn.start(queue: .main)
    }

    private func wifiReceive() {
        wifiConn?.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [weak self] d, _, isDone, err in
            guard let self else { return }
            if let d { self.wifiBuf.append(d) }
            if self.wifiHeaderEnd == nil, let r = self.wifiBuf.range(of: Data("\r\n\r\n".utf8)) {
                self.wifiHeaderEnd = r.upperBound
                let head = String(decoding: self.wifiBuf[..<r.lowerBound], as: UTF8.self).lowercased()
                if let line = head.split(separator: "\r\n").first(where: { $0.hasPrefix("content-length:") }) {
                    self.wifiExpected = Int(line.dropFirst(15).trimmingCharacters(in: .whitespaces)) ?? 0
                }
            }
            if let he = self.wifiHeaderEnd, self.wifiExpected > 0, self.wifiBuf.count - he >= self.wifiExpected { return self.finishWifi() }
            if let err { return self.fail("Wi-Fi: \(err.localizedDescription)") }
            if isDone { return self.fail("Wi-Fi closed early after \(self.wifiBuf.count) bytes") }
            self.wifiReceive()
        }
    }

    private func finishWifi() {
        let seconds = max(Date().timeIntervalSince(wifiStart), 0.001)
        let body = wifiBuf.dropFirst(wifiHeaderEnd ?? 0)
        var bad = 0
        body.withUnsafeBytes { raw in
            for (i, byte) in raw.enumerated() where byte != UInt8(truncatingIfNeeded: i &* 31 &+ 7) { bad += 1 }
        }
        wifiConn?.cancel(); wifiConn = nil
        let ok = body.count == Self.wifiSize && bad == 0
        note(String(format: "Wi-Fi: %d bytes in %.2f s = %.1f MB/s, wrong bytes %d → %@",
                    body.count, seconds, Double(body.count) / 1_048_576 / seconds, bad, ok ? "PASS" : "FAIL"))
        ok ? finish("Link test passed over Bluetooth and Wi-Fi.") : fail("Wi-Fi data did not match")
    }
}

extension LinkClient: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn: beginScan()
        case .poweredOff: state = .bluetoothOff; note("Bluetooth is off.")
        case .unauthorized: state = .unauthorized; note("Bluetooth access is not allowed for OpenFit.")
        default: break
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        note("Found \(p.name ?? "watch") (signal \(RSSI))")
        c.stopScan()
        watch = p
        p.delegate = self
        state = .connecting
        c.connect(p)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        note("Connected. Setting up (you may be asked to pair)…")
        state = .preparing
        p.discoverServices([Self.serviceID])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        fail("could not connect: \(error?.localizedDescription ?? "unknown")")
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        if state == .linked { state = .idle; note("Link closed."); return }
        if state == .transferring || state == .preparing { fail("link dropped: \(error?.localizedDescription ?? "disconnected")") }
    }
}

extension LinkClient: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == Self.serviceID }) else { return fail("watch service not found") }
        p.discoverCharacteristics([Self.controlID, Self.dataID], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        control = s.characteristics?.first { $0.uuid == Self.controlID }
        data = s.characteristics?.first { $0.uuid == Self.dataID }
        guard let data, control != nil else { return fail("watch characteristics missing") }
        p.setNotifyValue(true, for: data)   // encrypted: this is where iOS asks you to pair
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        if let error { return fail("could not subscribe: \(error.localizedDescription)") }
        guard ch.isNotifying else { return }
        if keepOpen {
            state = .linked
            note("Link is open. Keep this screen or the app running. Notifications use the same bonded link.")
            pushSummary()
            return
        }
        note("Paired and subscribed. Asking for the file list…")
        step = .list
        send([0x01])
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        if let error { fail("write failed: \(error.localizedDescription)") }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        if let v = ch.value, error == nil { handleFrame(v) }
    }
}

enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { i in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1) }
        return c
    }

    static func checksum(_ d: Data) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for b in d { c = table[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }
}
