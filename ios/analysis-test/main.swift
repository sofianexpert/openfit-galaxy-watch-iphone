import Foundation

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let rec = Recording.load(root: root)
let df = DateFormatter(); df.dateFormat = "HH:mm"
let df2 = DateFormatter(); df2.dateFormat = "d MMM"
func clock(_ t: Double) -> String { df.string(from: Date(timeIntervalSince1970: t)) }
print("hr rows \(rec.hr.count), beats \(rec.beats.count), acc \(rec.acc.count), skin \(rec.skin.count)")
if let s = rec.span { print("span \(clock(s.lowerBound))–\(clock(s.upperBound))") }
let ok = HRV.clean(rec.beats)
print("beats usable after cleaning: \(ok.filter { $0 }.count) of \(rec.beats.count)")
let w = HRV.windows(rec.beats)
print("hrv windows passing the 80% rule: \(w.count)")
for x in w { print("  \(clock(x.start)) rmssd \(Int(x.rmssd)) sdnn \(Int(x.sdnn)) hr \(Int(x.meanHR)) valid \(Int(x.validFraction * 100))%") }
let p = SleepEstimator.periods(rec)
print("still+calm periods ≥30 min: \(p.count)")
for x in p { print("  \(clock(x.start))–\(clock(x.end)) (\(x.minutes) min)") }
print("resting HR proxy:", SleepEstimator.restingHR(rec, within: p).map { Int($0) } ?? "n/a")

let w2 = HRV.windows(rec.beats)
let daily = DailyMetrics.compute(rec, periods: p, windows: w2)
for (m, pts) in daily.series.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
    print("daily \(m.rawValue): " + pts.map { "\(df2.string(from: $0.date))=\(String(format: "%.1f", $0.value))" }.joined(separator: ", "))
}
print("last night:", daily.lastNight.map { "\(clock($0.start))–\(clock($0.end))" } ?? "none (no qualifying night yet)")
print("steps today:", daily.stepsToday.map(String.init) ?? "n/a")
