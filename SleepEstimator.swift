import Foundation

/// Sleep versus awake from wrist movement and heart rate.
/// Movement per minute is the summed change in acceleration magnitude (a zero-crossing-style activity count).
/// This is a first heuristic, not a validated stager: it reports when you were still and your heart rate was
/// low, and it makes no claim about light, deep or REM sleep.
enum SleepEstimator {
    struct Period { let start: Double; let end: Double
        var minutes: Int { Int((end - start) / 60) } }

    struct Epochs { let start: Double; let activity: [Double]; let hr: [Double?] }

    static func epochs(_ rec: Recording) -> Epochs? {
        guard let span = rec.span else { return nil }
        let t0 = (span.lowerBound / 60).rounded(.down) * 60
        let n = Int((span.upperBound - t0) / 60) + 1
        var act = [Double](repeating: 0, count: n), seen = [Bool](repeating: false, count: n)
        var prev: AccSample?
        for s in rec.acc {
            let k = Int((s.time - t0) / 60)
            if let p = prev, s.time - p.time < 0.5, k >= 0, k < n { act[k] += abs(s.magnitude - p.magnitude) }
            if k >= 0, k < n { seen[k] = true }
            prev = s
        }
        // The watch's own 10-second motion summaries count the same way as the raw samples.
        for a in rec.activity {
            let k = Int((a.time - t0) / 60)
            if k >= 0, k < n { act[k] += a.value; seen[k] = true }
        }
        var sums = [Double](repeating: 0, count: n), counts = [Int](repeating: 0, count: n)
        for h in rec.hr where h.status == 1 && h.bpm > 30 {
            let k = Int((h.time - t0) / 60)
            if k >= 0, k < n { sums[k] += Double(h.bpm); counts[k] += 1 }
        }
        let hr: [Double?] = (0..<n).map { counts[$0] >= 10 ? sums[$0] / Double(counts[$0]) : nil }
        // Minutes with no accelerometer data are unknown, not still.
        return Epochs(start: t0, activity: (0..<n).map { seen[$0] ? act[$0] : .nan }, hr: hr)
    }

    /// Sleep periods of at least `minMinutes`, allowing short wake blips inside one period.
    static func periods(_ rec: Recording, minMinutes: Int = 30) -> [Period] {
        guard let e = epochs(rec) else { return [] }
        let known = e.activity.filter { !$0.isNaN }
        guard known.count > 60 else { return [] }
        // Still means well below the day's usual movement; asleep also needs a calm heart rate.
        let activeLevel = HRV.median(known.filter { $0 > 0 }) ?? 1
        let stillThreshold = activeLevel * 0.35
        let hrs = e.hr.compactMap { $0 }
        let restHR = HRV.median(hrs) ?? 70
        var asleep = (0..<e.activity.count).map { i -> Bool in
            let a = e.activity[i]
            guard !a.isNaN, a <= stillThreshold else { return false }
            if let h = e.hr[i] { return h <= restHR }
            return true
        }
        // Smooth: a minute is asleep when most of its 5-minute neighbourhood is.
        let raw = asleep
        for i in raw.indices {
            let lo = max(0, i - 2), hi = min(raw.count - 1, i + 2)
            asleep[i] = Double(raw[lo...hi].filter { $0 }.count) >= 3
        }
        var out: [Period] = []
        var i = 0
        while i < asleep.count {
            guard asleep[i] else { i += 1; continue }
            var j = i, gap = 0
            while j < asleep.count && gap <= 10 { if asleep[j] { gap = 0 } else { gap += 1 }; j += 1 }
            let endIndex = j - gap
            if endIndex - i >= minMinutes {
                out.append(Period(start: e.start + Double(i) * 60, end: e.start + Double(endIndex) * 60))
            }
            i = max(j, i + 1)
        }
        return out
    }

    /// The lowest 5-minute median heart rate inside the given periods, a standard resting heart rate proxy.
    static func restingHR(_ rec: Recording, within periods: [Period]) -> Double? {
        var lows: [Double] = []
        for p in periods {
            let v = rec.hr.filter { $0.time >= p.start && $0.time < p.end && $0.status == 1 && $0.bpm > 30 }.map { Double($0.bpm) }
            guard v.count >= 300 else { continue }
            var best = Double.infinity
            var k = 0
            while k + 300 <= v.count { best = min(best, HRV.median(Array(v[k..<k + 300])) ?? best); k += 60 }
            lows.append(best)
        }
        return lows.min()
    }
}
