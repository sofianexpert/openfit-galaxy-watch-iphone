import Foundation

/// The few numbers widgets and notifications show. The app writes it, the widget extension reads it.
/// Every field is optional: a number the watch has not supplied is absent, never invented.
struct DailySnapshot: Codable, Equatable {
    var sleepMinutes: Int?
    var hrv: Int?
    var restingHR: Int?
    var steps: Int?
    var latestHR: Int?
    var updated: Date

    static let empty = DailySnapshot(updated: Date())

    var sleepText: String? { sleepMinutes.map { "\($0 / 60) h \($0 % 60) min" } }
    var hasData: Bool { sleepMinutes != nil || hrv != nil || restingHR != nil || steps != nil || latestHR != nil }
}

enum SnapshotStore {
    static let group = "group.app.openfit.OpenFit"
    private static let key = "dailySnapshot.v2"
    private static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }

    static func save(_ snapshot: DailySnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) { defaults.set(data, forKey: key) }
    }

    static func load() -> DailySnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(DailySnapshot.self, from: data)
    }
}
