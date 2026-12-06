import SwiftUI
import Charts

struct HeartView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Screen(title: "Heart") {
            if let d = model.watchData { WatchHeartCard(data: d, sync: model.sync, health: model.health) { Task { await model.health.requestAccess(); await model.pushToHealth() } } }
            else { EmptyCard(symbol: "heart.slash", title: "No heart data yet", text: "Wear your Galaxy Watch with OpenFit running, then open this app to sync.") }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach([Metric.hrv, .restingHR, .skinTemp], id: \.self) { m in
                    NavigationLink(value: m) { MetricCard(metric: m) }.buttonStyle(.plain)
                }
            }
        }
    }
}

/// Real heart rate from the watch's recordings, with an honest HRV status.
private struct WatchHeartCard: View {
    let data: WatchData
    let sync: SyncClient
    let health: HealthWriter
    let connectHealth: () -> Void
    private var span: String {
        let h = data.span.upperBound.timeIntervalSince(data.span.lowerBound) / 3600
        return String(format: "%.1f h recorded", h)
    }
    private var syncText: String {
        if sync.isBusy { return "Syncing…" }
        guard let t = sync.lastSynced else { return "Not synced yet" }
        return "Synced " + t.formatted(.relative(presentation: .named))
    }
    private var healthText: String {
        switch health.status {
        case .ready:
            guard let t = health.lastWritten else { return "Apple Health is on" }
            return "Apple Health updated \(t.formatted(.relative(presentation: .named))), \(health.lastWrittenCount) readings"
        case .unavailable: return "Apple Health is not available on this device"
        case .denied: return "Apple Health is off for OpenFit. Turn it on in the Health app under Sharing."
        case .failed(let m): return "Apple Health problem: \(m)"
        default: return "Apple Health is not connected"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your watch").font(.headline)
                Spacer()
                Text(span).font(.caption).foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(data.latestHR.map(String.init) ?? "–").font(.largeTitle.weight(.semibold)).monospacedDigit()
                Text("bpm, latest").foregroundStyle(.secondary)
            }
            Chart(data.heartRate) { p in
                LineMark(x: .value("Time", p.time), y: .value("BPM", p.bpm))
                    .foregroundStyle(.red).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 130)
            .accessibilityLabel("Heart rate from your watch")
            HStack {
                Label(syncText, systemImage: "arrow.triangle.2.circlepath").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Sync Now") { sync.start() }.font(.caption.weight(.semibold)).disabled(sync.isBusy)
            }
            HStack {
                Label(healthText, systemImage: "heart.text.square").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if health.status != .ready && health.status != .unavailable {
                    Button("Connect") { connectHealth() }.font(.caption.weight(.semibold))
                }
            }
            if let hrv = data.hrvMedian {
                Text("HRV \(Int(hrv)) ms (RMSSD), from \(data.hrvWindows) clean 5-minute windows.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Label("No HRV yet. Wrist HRV is only trustworthy at rest or asleep, and only \(Int(data.beatsUsable * 100))% of beats so far were clean enough. Wear the watch tonight.",
                      systemImage: "moon.zzz")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .surface()
    }
}
