import Foundation

/// Heart-rate variability from wrist beat-to-beat intervals.
/// Method: Task Force of the ESC/NASPE (1996) time-domain measures; wrist data is cleaned first, and a window
/// is only reported when most of its beats are usable (Shaffer & Ginsberg 2017). Wrist HRV is only reliable
/// at rest or asleep, so daytime windows are expected to be rejected.
enum HRV {
    struct Window { let start: Double; let rmssd: Double; let sdnn: Double; let meanHR: Double; let validFraction: Double }

    static let windowSeconds = 300.0
    static let minValidFraction = 0.8
    static let minPairs = 100

    /// Marks each beat usable or not: in physiological range, flagged good by the watch, and within 25% of the local median.
    static func clean(_ beats: [Beat]) -> [Bool] {
        var ok = beats.map { $0.good && (300...2000).contains($0.ms) }
        for i in beats.indices where ok[i] {
            let lo = max(0, i - 4), hi = min(beats.count - 1, i + 4)
            let near = (lo...hi).filter { $0 != i && ok[$0] }.map { beats[$0].ms }.sorted()
            guard near.count >= 3 else { ok[i] = false; continue }
            let median = Double(near[near.count / 2])
            if abs(Double(beats[i].ms) - median) > 0.25 * median { ok[i] = false }
        }
        return ok
    }

    /// 5-minute windows. Successive differences only count between neighbouring beats that are both usable
    /// with nothing dropped in between, so a gap never creates a fake jump.
    static func windows(_ beats: [Beat]) -> [Window] {
        guard let first = beats.first?.time, let last = beats.last?.time else { return [] }
        let ok = clean(beats)
        var out: [Window] = []
        var t = (first / windowSeconds).rounded(.down) * windowSeconds
        var i = 0
        while t <= last {
            let end = t + windowSeconds
            while i < beats.count && beats[i].time < t { i += 1 }
            var j = i
            while j < beats.count && beats[j].time < end { j += 1 }
            let range = i..<j
            if range.count > 20 {
                let usable = range.filter { ok[$0] }
                let fraction = Double(usable.count) / Double(range.count)
                var diffs: [Double] = []
                for k in range.dropLast() where ok[k] && ok[k + 1] { diffs.append(Double(beats[k + 1].ms - beats[k].ms)) }
                if fraction >= minValidFraction, diffs.count >= minPairs {
                    let intervals = usable.map { Double(beats[$0].ms) }
                    let mean = intervals.reduce(0, +) / Double(intervals.count)
                    let sd = (intervals.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(intervals.count - 1)).squareRoot()
                    let rmssd = (diffs.map { $0 * $0 }.reduce(0, +) / Double(diffs.count)).squareRoot()
                    out.append(Window(start: t, rmssd: rmssd, sdnn: sd, meanHR: 60000 / mean, validFraction: fraction))
                }
            }
            t = end
        }
        return out
    }

    static func median(_ v: [Double]) -> Double? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted(); return s[s.count / 2]
    }
}
