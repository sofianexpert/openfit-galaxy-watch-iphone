import Foundation

/// The numbers the screens show, derived from the watch's recordings.
struct WatchData {
    struct Point: Identifiable { let id: Int; let time: Date; let bpm: Double }

    var heartRate: [Point]          // one point per minute
    var latestHR: Int?
    var latestTime: Date?
    var span: ClosedRange<Date>
    var hrvMedian: Double?          // RMSSD ms, only from windows that passed the quality rule
    var hrvWindows: Int
    var beatsUsable: Double         // fraction of beats that survived cleaning
    var calmPeriods: [Range<Date>]
    var restingHR: Int?
    var hrvSDNN: [(date: Date, ms: Double)] = []
    var daily = DailyMetrics()

    static func compute(_ rec: Recording) -> WatchData? {
        guard let span = rec.span, !rec.hr.isEmpty else { return nil }
        var perMinute: [Int: [Double]] = [:]
        for h in rec.hr where h.status == 1 && h.bpm > 30 { perMinute[Int(h.time / 60), default: []].append(Double(h.bpm)) }
        let series = perMinute.keys.sorted().map { m in
            Point(id: m, time: Date(timeIntervalSince1970: Double(m) * 60 + 30), bpm: HRV.median(perMinute[m]!) ?? 0)
        }
        let usable = HRV.clean(rec.beats)
        let windows = HRV.windows(rec.beats)
        let periods = SleepEstimator.periods(rec)
        let last = rec.hr.last { $0.status == 1 && $0.bpm > 30 }
        return WatchData(
            heartRate: series,
            latestHR: last?.bpm,
            latestTime: last.map { Date(timeIntervalSince1970: $0.time) },
            span: Date(timeIntervalSince1970: span.lowerBound)...Date(timeIntervalSince1970: span.upperBound),
            hrvMedian: HRV.median(windows.map(\.rmssd)),
            hrvWindows: windows.count,
            beatsUsable: rec.beats.isEmpty ? 0 : Double(usable.filter { $0 }.count) / Double(rec.beats.count),
            calmPeriods: periods.map { Date(timeIntervalSince1970: $0.start)..<Date(timeIntervalSince1970: $0.end) },
            restingHR: SleepEstimator.restingHR(rec, within: periods).map { Int($0) },
            hrvSDNN: windows.map { (Date(timeIntervalSince1970: $0.start + HRV.windowSeconds / 2), $0.sdnn) },
            daily: DailyMetrics.compute(rec, periods: periods, windows: windows))
    }
}
