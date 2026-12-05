import Foundation

/// The daily numbers, saved permanently, so raw recordings can be deleted after a while without losing history.
/// Raw files are kept for `rawDays` days. A day is only recomputed while all of its raw data is still here.
enum DailyStore {
    static let rawDays = 14
    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("daily-metrics.json")
    }

    private struct Row: Codable { let metric: String; let day: Date; let value: Double }

    static func load() -> [Metric: [MetricPoint]] {
        guard let data = try? Data(contentsOf: url), let rows = try? JSONDecoder().decode([Row].self, from: data) else { return [:] }
        var out: [Metric: [MetricPoint]] = [:]
        for r in rows { if let m = Metric(rawValue: r.metric) { out[m, default: []].append(MetricPoint(date: r.day, value: r.value)) } }
        return out.mapValues { $0.sorted { $0.date < $1.date } }
    }

    /// Merges freshly computed days over the saved ones, but only for days fully covered by the raw data now on the phone.
    static func merge(_ fresh: [Metric: [MetricPoint]], rawStart: Date?) -> [Metric: [MetricPoint]] {
        var merged = load()
        // The first raw day may be cut off (its earlier part already deleted), so trust the saved value for it.
        let cutoff = rawStart.map { Calendar.current.startOfDay(for: $0).addingTimeInterval(86_400) } ?? .distantFuture
        for (metric, points) in fresh {
            var byDay = Dictionary(uniqueKeysWithValues: (merged[metric] ?? []).map { ($0.date, $0.value) })
            for p in points where p.date >= cutoff || byDay[p.date] == nil { byDay[p.date] = p.value }
            merged[metric] = byDay.keys.sorted().map { MetricPoint(date: $0, value: byDay[$0]!) }
        }
        save(merged)
        return merged
    }

    private static func save(_ all: [Metric: [MetricPoint]]) {
        let rows = all.flatMap { m, pts in pts.map { Row(metric: m.rawValue, day: $0.date, value: $0.value) } }
        if let data = try? JSONEncoder().encode(rows) { try? data.write(to: url, options: .atomic) }
    }

    /// Deletes raw session folders older than `rawDays` days, remembering their names so the watch's old files are not downloaded again.
    static func pruneRaw(root: URL) {
        let limit = Date().addingTimeInterval(-Double(rawDays) * 86_400)
        let fmt = DateFormatter(); fmt.dateFormat = "yyyyMMdd-HHmmss"; fmt.locale = Locale(identifier: "en_US_POSIX")
        var retired = Set(UserDefaults.standard.stringArray(forKey: "retiredSessions") ?? [])
        for name in (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [] {
            guard let date = fmt.date(from: name), date < limit else { continue }
            try? FileManager.default.removeItem(at: root.appendingPathComponent(name))
            retired.insert(name)
        }
        UserDefaults.standard.set(Array(retired), forKey: "retiredSessions")
    }

    static var retired: Set<String> { Set(UserDefaults.standard.stringArray(forKey: "retiredSessions") ?? []) }
}
