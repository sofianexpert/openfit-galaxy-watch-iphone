import Foundation

/// One value per calendar day for each measurable thing, computed only from what the watch recorded.
/// A metric with no real source is simply absent, and the screens say so.
struct DailyMetrics {
    var series: [Metric: [MetricPoint]] = [:]
    var stepsToday: Int?
    var lastNight: SleepEstimator.Period?

    /// A still, calm stretch counts as a night's sleep only if it is long and sits in the usual sleeping hours.
    /// Naps and quiet afternoons are not counted: they would pollute the sleep and recovery picture.
    static func isNight(_ p: SleepEstimator.Period) -> Bool {
        guard p.end - p.start >= 90 * 60 else { return false }
        let mid = Date(timeIntervalSince1970: (p.start + p.end) / 2)
        let h = Calendar.current.component(.hour, from: mid)
        return h >= 21 || h < 10
    }

    static func compute(_ rec: Recording, periods: [SleepEstimator.Period], windows: [HRV.Window]) -> DailyMetrics {
        var out = DailyMetrics()
        let cal = Calendar.current
        func day(_ t: Double) -> Date { cal.startOfDay(for: Date(timeIntervalSince1970: t)) }
        func points(_ byDay: [Date: Double]) -> [MetricPoint] { byDay.keys.sorted().map { MetricPoint(date: $0, value: byDay[$0]!) } }

        // Sleep: hours asleep per night, dated by the morning you woke.
        let nights = periods.filter(isNight)
        var sleep: [Date: Double] = [:]
        for n in nights { sleep[day(n.end), default: 0] += (n.end - n.start) / 3600 }
        if !sleep.isEmpty { out.series[.sleep] = points(sleep) }
        out.lastNight = nights.last

        // Resting heart rate: the calmest 5 minutes inside each day's still periods.
        var resting: [Date: Double] = [:]
        for d in Set(periods.map { day($0.start) }) {
            let ps = periods.filter { day($0.start) == d }
            if let r = SleepEstimator.restingHR(rec, within: ps) { resting[d] = r }
        }
        if !resting.isEmpty { out.series[.restingHR] = points(resting) }

        // HRV: median RMSSD of the clean windows that fall inside a still period.
        var hrv: [Date: [Double]] = [:]
        for w in windows where periods.contains(where: { $0.start <= w.start && w.start < $0.end }) { hrv[day(w.start), default: []].append(w.rmssd) }
        let hrvDaily = hrv.compactMapValues { HRV.median($0) }
        if !hrvDaily.isEmpty { out.series[.hrv] = points(hrvDaily) }

        // Skin temperature: each night's average against your own median night (needs at least 3 nights).
        var skin: [Date: Double] = [:]
        for n in nights {
            let v = rec.skin.filter { $0.time >= n.start && $0.time < n.end && $0.object > 20 }.map(\.object)
            if v.count >= 10 { skin[day(n.end)] = v.reduce(0, +) / Double(v.count) }
        }
        if skin.count >= 3, let base = HRV.median(Array(skin.values)) { out.series[.skinTemp] = points(skin.mapValues { $0 - base }) }

        // Steps: add up the increases of the watch's running counter; a drop means the watch restarted.
        var steps: [Date: Double] = [:]
        var prev: (time: Double, count: Int)?
        for s in rec.steps {
            if let p = prev, s.count >= p.count, s.count - p.count < 20_000 { steps[day(s.time), default: 0] += Double(s.count - p.count) }
            prev = s
        }
        if !steps.isEmpty {
            out.series[.steps] = points(steps)
            out.stepsToday = steps[cal.startOfDay(for: Date())].map { Int($0) }
        }
        return out
    }
}
