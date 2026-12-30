import Foundation
import KulvarStats
import UserNotifications

/// Puts the reminders of the races into the system's hands, which shows them whether Kulvar runs or not.
@MainActor
final class RaceReminders: NSObject, UNUserNotificationCenterDelegate {
    /// Called with the race whose reminder was tapped.
    var onOpen: (Race.ID) -> Void = { _ in }
    private var task: Task<Void, Never>?

    private static let prefix = "race/"
    /// iOS keeps 64 for each app and drops the rest without a word.
    private static let limit = 60

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    /// Asks when nobody has asked before. False when the answer was no.
    func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Replaces everything planned before.
    func schedule(_ reminders: [RaceReminder]) {
        let earlier = task
        task = Task {
            await earlier?.value
            let center = UNUserNotificationCenter.current()
            let planned = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
            center.removePendingNotificationRequests(withIdentifiers: planned)
            for reminder in reminders.prefix(Self.limit) { try? await center.add(Self.request(reminder)) }
        }
    }

    private static func request(_ reminder: RaceReminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        let race = reminder.race
        let left = race.countdown(now: reminder.day)
        switch reminder.subject {
        case .task(let task):
            content.title = task.title
            content.body = "\(race.title) · \(left)"
        case .race:
            content.title = race.title
            let open = race.tasks.filter { !$0.isDone }.map(\.title)
            content.body = open.isEmpty ? left : String(localized: "\(left). Still to do: \(open.joined(separator: ", "))")
        }
        content.sound = .default
        content.userInfo = ["race": race.id.uuidString]
        // The day is kept in UTC. The morning meant is the one where the person is.
        var date = Calendar.training.dateComponents([.year, .month, .day], from: reminder.day)
        date.hour = RaceReminder.hour
        return UNNotificationRequest(
            identifier: prefix + reminder.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: false))
    }

    // With the handlers, not as async functions: those answer off the main thread, which UIKit ends the app for.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping @Sendable () -> Void
    ) {
        let race = (response.notification.request.content.userInfo["race"] as? String).flatMap(UUID.init)
        Task { @MainActor in
            if let race { onOpen(race) }
            completionHandler()
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void
    ) { completionHandler([.banner, .list, .sound]) }
}
