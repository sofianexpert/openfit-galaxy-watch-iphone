import SwiftUI

struct LinkTestView: View {
    @State private var client = LinkClient()
    @Environment(AppModel.self) private var model
    private var sync: SyncClient { model.sync }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Label(statusText, systemImage: statusSymbol)
                    .font(.headline)
                    .padding(.horizontal, 4)
                GroupedBlock {
                    ForEach(Array(client.lines.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                    }
                    if client.lines.isEmpty {
                        Text("Open OpenFit Link on your watch, then tap the button.")
                            .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                    }
                }
                Button { client.start() } label: {
                    Text(busy ? "Working…" : "Find Watch and Test").font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                .tint(.primary).foregroundStyle(Color.canvas)
                .disabled(busy)
                Button { client.start(keepOpen: true) } label: {
                    Text("Keep Link Open for Notifications").font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(busy)
                Button { Task { if await ContactsSender.enable() { sync.sendContacts() } } } label: {
                    Text("Send Contacts to Watch").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                Button { sync.start() } label: {
                    Text("Sync Recordings from Watch").font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                }
                Button { sync.findWatch() } label: {
                    Label("Find Watch", systemImage: "applewatch.radiowaves.left.and.right")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                if !sync.lines.isEmpty {
                    GroupedBlock {
                        ForEach(Array(sync.lines.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16).padding(.vertical, 10)
                        }
                    }
                }
                FootNote("Downloads a 2 MB test file from the watch over Bluetooth, checks every byte, then tests resuming. iOS asks to pair the first time.")
            }
            .padding(.horizontal, 16).padding(.bottom, 24)
        }
        .background(Color.canvas)
        .navigationTitle("Watch Link")
        .navigationBarTitleDisplayMode(.large)
        .onDisappear { client.stop() }
    }

    private var busy: Bool {
        switch client.state {
        case .scanning, .connecting, .preparing, .transferring: true
        default: false
        }
    }

    private var statusText: String {
        switch client.state {
        case .idle: "Ready"
        case .bluetoothOff: "Bluetooth is off"
        case .unauthorized: "Bluetooth access is off"
        case .scanning: "Looking for your watch"
        case .connecting: "Connecting"
        case .preparing: "Pairing and setting up"
        case .transferring: "Transferring"
        case .done: "Link test passed"
        case .linked: "Link open"
        case .failed(let m): "Failed: \(m)"
        }
    }

    private var statusSymbol: String {
        switch client.state {
        case .done, .linked: "checkmark.circle.fill"
        case .failed, .bluetoothOff, .unauthorized: "exclamationmark.triangle.fill"
        case .idle: "dot.radiowaves.left.and.right"
        default: "arrow.triangle.2.circlepath"
        }
    }
}
