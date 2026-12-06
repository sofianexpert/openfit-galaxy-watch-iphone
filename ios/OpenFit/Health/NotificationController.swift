import Foundation
import UserNotifications

/// Morning summary: a daily reminder at a time you choose, plus a real summary the moment last night's data arrives.
@MainActor
@Observable
final class NotificationController {
    enum Access: Equatable { case unknown, allowed, denied }

    private(set) var access: Access = .unknown
    private let center = UNUserNotificationCenter.current()
    private static let reminderID = "morning-reminder"
    private static let summaryID = "morning-summary"

    var morningEnabled: Bool = UserDefaults.standard.bool(forKey: "morning.enabled")
    var morningTime: Date = {
        let t = UserDefaults.standard.object(forKey: "morning.time") as? Date
        return t ?? Calendar.current.date(from: DateComponents(hour: 7, minute: 30)) ?? Date()
    }()

    init() { Task { await refresh() } }

    func refresh() async {
        let s = await center.notificationSettings()
        switch s.authorizationStatus {
        case .authorized, .provisional, .ephemeral: access = .allowed
        case .denied: access = .denied
        default: access = .unknown
        }
    }

    /// Call after the person flips the switch or changes the time.
    func apply(enabled: Bool, time: Date) async {
        morningEnabled = enabled
        morningTime = time
        UserDefaults.standard.set(enabled, forKey: "morning.enabled")
        UserDefaults.standard.set(time, forKey: "morning.time")
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
        guard enabled else { return }
        if access == .unknown {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            await refresh()
        }
        guard access == .allowed else { return }
        let content = UNMutableNotificationContent()
        content.title = "Good morning"
        content.body = "Your sleep and recovery are ready."
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)
        try? await center.add(UNNotificationRequest(identifier: Self.reminderID, content: content, trigger: trigger))
    }

    /// Posts the real numbers right away; replaces any earlier summary instead of stacking.
    func postSummary(_ s: DailySnapshot) async {
        guard morningEnabled, access == .allowed, s.hasData else { return }
        let content = UNMutableNotificationContent()
        content.title = s.sleepText.map { "You slept \($0)" } ?? "Your watch summary"
        content.body = [s.hrv.map { "HRV \($0) ms" }, s.restingHR.map { "resting heart rate \($0) bpm" }, s.steps.map { "\($0.formatted()) steps" }]
            .compactMap { $0 }.joined(separator: ", ")
        try? await center.add(UNNotificationRequest(identifier: Self.summaryID, content: content, trigger: nil))
    }
}
