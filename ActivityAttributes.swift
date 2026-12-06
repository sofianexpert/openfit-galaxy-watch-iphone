import ActivityKit
import Foundation

/// Live Activity for a workout or Gym Mode. Fixed facts live on the attributes, changing values in ContentState.
struct WorkoutAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var heartRate: Int
        var zone: Int          // 1...5
        var segment: String    // e.g. "Strength"
        var energyKcal: Int
    }
    var kindName: String       // "Run", "Gym" ...
    var symbol: String         // SF Symbol name
    var startDate: Date
}

/// Live Activity for Sleep Mode: bedtime to wake-up, deliberately quiet.
struct SleepAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Phase: String, Codable, Hashable { case settling, asleep, awake }
        var phase: Phase
        var heartRate: Int?
        var watchRecording: Bool
    }
    var bedtime: Date
}
