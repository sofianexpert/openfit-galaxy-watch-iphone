import Foundation

/// One heart-rate row as the watch recorded it. `status == 1` means the watch trusted the reading.
struct HRSample { let time: Double; let bpm: Int; let status: Int }   // time = unix seconds

/// One beat-to-beat interval. `good` is the watch's own quality flag; our cleaning is applied on top.
struct Beat { let time: Double; let ms: Int; let good: Bool }

struct AccSample { let time: Double; let magnitude: Double }          // magnitude in g

/// Everything recorded by the watch, merged across sessions and sorted by time.
struct Recording {
    var hr: [HRSample] = []
    var beats: [Beat] = []
    var acc: [AccSample] = []
    var skin: [(time: Double, object: Double, ambient: Double)] = []
    var activity: [(time: Double, value: Double)] = []   // summed acceleration change (g) per 10 s, from the watch
    var steps: [(time: Double, count: Int)] = []   // running total from the watch's step counter

    var isEmpty: Bool { hr.isEmpty && acc.isEmpty && activity.isEmpty }
    var span: ClosedRange<Double>? {
        let times = [hr.first?.time, acc.first?.time, activity.first?.time].compactMap { $0 }
        let ends = [hr.last?.time, acc.last?.time, activity.last?.time].compactMap { $0 }
        guard let a = times.min(), let b = ends.max() else { return nil }
        return a...b
    }

    /// Reads `<root>/<session>/{hr,acc,skin}.csv` for every session folder.
    static func load(root: URL) -> Recording {
        var rec = Recording()
        let sessions = (try? FileManager.default.contentsOfDirectory(atPath: root.path))?.sorted() ?? []
        for s in sessions {
            let dir = root.appendingPathComponent(s)
            rec.readHR(dir.appendingPathComponent("hr.csv"))
            rec.readAcc(dir.appendingPathComponent("acc.csv"))
            rec.readSkin(dir.appendingPathComponent("skin.csv"))
            rec.readSteps(dir.appendingPathComponent("steps.csv"))
            rec.readActivity(dir.appendingPathComponent("act.csv"))
        }
        rec.hr.sort { $0.time < $1.time }
        rec.beats.sort { $0.time < $1.time }
        rec.acc.sort { $0.time < $1.time }
        rec.steps.sort { $0.time < $1.time }
        rec.activity.sort { $0.time < $1.time }
        return rec
    }

    private static func lines(_ url: URL) -> [Substring] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Array(text.split(whereSeparator: \.isNewline).dropFirst())   // header
    }

    // ts,hr,status,ibi,ibiStatus — ibi lists are ';'-joined and may be empty.
    private mutating func readHR(_ url: URL) {
        for line in Recording.lines(url) {
            let f = line.split(separator: ",", omittingEmptySubsequences: false)
            guard f.count >= 3, let ms = Double(f[0]), let bpm = Int(f[1]), let st = Int(f[2]) else { continue }
            let t = ms / 1000
            hr.append(HRSample(time: t, bpm: bpm, status: st))
            if f.count >= 5, !f[3].isEmpty {
                let v = f[3].split(separator: ";"), q = f[4].split(separator: ";")
                for (a, b) in zip(v, q) {
                    if let ibi = Int(a), let flag = Int(b) { beats.append(Beat(time: t, ms: ibi, good: flag == 0)) }
                }
            }
        }
    }

    // ts,x,y,z — raw units where 1 g is about 4096.
    private mutating func readAcc(_ url: URL) {
        for line in Recording.lines(url) {
            let f = line.split(separator: ",")
            guard f.count >= 4, let ms = Double(f[0]), let x = Double(f[1]), let y = Double(f[2]), let z = Double(f[3]) else { continue }
            acc.append(AccSample(time: ms / 1000, magnitude: (x * x + y * y + z * z).squareRoot() / 4096))
        }
    }

    private mutating func readActivity(_ url: URL) {
        for line in Recording.lines(url) {
            let f = line.split(separator: ",")
            guard f.count >= 3, let ms = Double(f[0]), let v = Double(f[1]) else { continue }
            activity.append((ms / 1000, v))
        }
    }

    private mutating func readSteps(_ url: URL) {
        for line in Recording.lines(url) {
            let f = line.split(separator: ",")
            guard f.count >= 2, let ms = Double(f[0]), let n = Int(f[1]) else { continue }
            steps.append((ms / 1000, n))
        }
    }

    private mutating func readSkin(_ url: URL) {
        for line in Recording.lines(url) {
            let f = line.split(separator: ",")
            guard f.count >= 3, let ms = Double(f[0]), let o = Double(f[1]), let a = Double(f[2]) else { continue }
            skin.append((ms / 1000, o, a))
        }
    }
}
