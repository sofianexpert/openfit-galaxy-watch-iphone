import SwiftUI
import WidgetKit

enum DataSource: Equatable {
    case none
    case watch(name: String)
}

/// Single source of truth the views read from. Everything here is computed from what the watch recorded;
/// until a sync has brought data, the values are simply absent and the screens say so.
@MainActor
@Observable
final class AppModel {
    var source: DataSource = .none

    var profile = BodyProfile.load() { didSet { profile.save() } }

    let health = HealthWriter()
    let activities = LiveActivityController()
    let notifications = NotificationController()
    /// The one connection to the watch: syncs on launch, when the app opens, when the watch nudges, and when it reconnects.
    let sync = SyncClient()

    /// What the watch's recordings say, computed on this phone. Nil until a sync brings data.
    var watchData: WatchData?

    init() {
        reloadRecordings()
        sync.start()
        NotificationCenter.default.addObserver(forName: .recordingsChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.reloadRecordings() }
        }
    }

    /// Re-reads everything in Documents/Recordings and recomputes the numbers off the main thread.
    func reloadRecordings() {
        Task.detached(priority: .userInitiated) {
            DailyStore.pruneRaw(root: SyncClient.root)
            let rec = Recording.load(root: SyncClient.root)
            var data = WatchData.compute(rec)
            // Daily numbers are kept permanently; raw files only for a window.
            let merged = DailyStore.merge(data?.daily.series ?? [:], rawStart: rec.span.map { Date(timeIntervalSince1970: $0.lowerBound) })
            data?.daily.series = merged
            let keep = data
            await MainActor.run {
                let data = keep
                self.watchData = data
                var daily = data?.daily ?? DailyMetrics()
                if data == nil { daily.series = merged }
                MetricStore.shared.data = daily
                if data != nil { self.source = .watch(name: "Galaxy Watch") }
                self.publishSnapshot()
                Task { await self.pushToHealth() }
            }
        }
    }

    /// Saves what the watch recorded into Apple Health. Does nothing until the person has allowed it.
    func pushToHealth() async {
        health.refreshStatus()
        guard health.status == .ready, let d = watchData else { return }
        do {
            try await health.saveWatchHeartRates(d.heartRate.map { ($0.time, $0.bpm) })
            for w in d.hrvSDNN { try await health.saveHRV(sdnnMs: w.ms, at: w.date, id: "watch-sdnn-\(Int(w.date.timeIntervalSince1970))") }
            health.clearNote()
        } catch { health.report(error) }
    }

    /// Writes the numbers the widgets show. Only real values go in; anything missing stays missing.
    func publishSnapshot() {
        let d = MetricStore.shared.data
        let snapshot = DailySnapshot(
            sleepMinutes: Metric.sleep.latest.map { Int($0.value * 60) },
            hrv: Metric.hrv.latest.map { Int($0.value) },
            restingHR: Metric.restingHR.latest.map { Int($0.value) },
            steps: d.stepsToday,
            latestHR: watchData?.latestHR,
            updated: Date())
        SnapshotStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    var snapshot: DailySnapshot { SnapshotStore.load() ?? .empty }
}
