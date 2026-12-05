import ActivityKit
import Foundation

/// Starts, updates and ends OpenFit's Live Activities. Today the values come from sample data; the same
/// calls will be driven by the watch link once it exists.
@MainActor
@Observable
final class LiveActivityController {
    private var workout: Activity<WorkoutAttributes>?
    private var sleep: Activity<SleepAttributes>?

    private(set) var lastProblem: String?
    var isSleepActive: Bool { sleep != nil }
    var isWorkoutActive: Bool { workout != nil }

    private var enabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    // MARK: Workout

    func startWorkout(kind: WorkoutKind, start: Date, state: WorkoutAttributes.ContentState) {
        guard workout == nil else { return }
        guard enabled else { lastProblem = "Live Activities are turned off for OpenFit in Settings."; return }
        do {
            workout = try Activity.request(
                attributes: WorkoutAttributes(kindName: kind.rawValue, symbol: kind.symbol, startDate: start),
                content: .init(state: state, staleDate: nil))
            lastProblem = nil
        } catch {
            lastProblem = "Could not start the workout Live Activity: \(error.localizedDescription)"
        }
    }

    func updateWorkout(_ state: WorkoutAttributes.ContentState) async {
        await workout?.update(.init(state: state, staleDate: nil))
    }

    func endWorkout() async {
        await workout?.end(nil, dismissalPolicy: .immediate)
        workout = nil
    }

    // MARK: Sleep

    func startSleep(bedtime: Date = Date(), watchRecording: Bool) {
        guard sleep == nil else { return }
        guard enabled else { lastProblem = "Live Activities are turned off for OpenFit in Settings."; return }
        do {
            sleep = try Activity.request(
                attributes: SleepAttributes(bedtime: bedtime),
                content: .init(state: .init(phase: .settling, heartRate: nil, watchRecording: watchRecording), staleDate: nil))
            lastProblem = nil
        } catch {
            lastProblem = "Could not start Sleep Mode: \(error.localizedDescription)"
        }
    }

    func updateSleep(_ state: SleepAttributes.ContentState) async {
        await sleep?.update(.init(state: state, staleDate: nil))
    }

    func endSleep() async {
        await sleep?.end(nil, dismissalPolicy: .immediate)
        sleep = nil
    }
}
