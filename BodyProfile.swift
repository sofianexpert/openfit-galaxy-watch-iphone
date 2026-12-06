import Foundation

enum Sex: String, Codable, CaseIterable, Identifiable {
    case female, male
    var id: String { rawValue }
    var label: String { self == .female ? "Female" : "Male" }
}

/// Inputs the watch needs for body composition. Stored on this device only.
struct BodyProfile: Codable, Equatable {
    var heightCm: Double?
    var weightKg: Double?
    var birthDate: Date?
    var sex: Sex?

    var ageYears: Int? {
        guard let birthDate else { return nil }
        return Calendar.current.dateComponents([.year], from: birthDate, to: Date()).year
    }

    var isComplete: Bool { heightCm != nil && weightKg != nil && birthDate != nil && sex != nil }

    private static let key = "bodyProfile.v1"

    static func load() -> BodyProfile {
        guard let data = UserDefaults.standard.data(forKey: key),
              let profile = try? JSONDecoder().decode(BodyProfile.self, from: data) else { return BodyProfile() }
        return profile
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
