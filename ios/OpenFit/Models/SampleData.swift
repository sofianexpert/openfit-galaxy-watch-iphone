import SwiftUI

// Types shared by Apple Health writing and Live Activities.

enum SleepStage: Int, CaseIterable, Identifiable {
    case awake, rem, light, deep
    var id: Int { rawValue }
    var name: String { ["Awake", "REM", "Light", "Deep"][rawValue] }
    var color: Color { [Color.orange, .cyan, .indigo.opacity(0.7), .indigo][rawValue] }
}

struct SleepSegment: Identifiable {
    let id = UUID()
    let stage: SleepStage
    let start: Int   // minutes from bedtime
    let end: Int
}

enum WorkoutKind: String {
    case run = "Run", gym = "Gym", walk = "Walk", cycling = "Cycling"
    var symbol: String {
        switch self {
        case .run: "figure.run"
        case .gym: "dumbbell.fill"
        case .walk: "figure.walk"
        case .cycling: "figure.outdoor.cycle"
        }
    }
    var tint: Color {
        switch self {
        case .run: .orange
        case .gym: .indigo
        case .walk: .green
        case .cycling: .cyan
        }
    }
}
