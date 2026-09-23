import Foundation
import MinuteGlassCore
@preconcurrency import UserNotifications

@MainActor
final class ReminderService {
    static let shared = ReminderService()

    private let center = UNUserNotificationCenter.current()
    private let focusIdentifier = "MinuteGlass.focus.complete"

    private init() {}

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func enable(configuration: CountdownConfiguration) async -> Bool {
        do {
            let approved = try await center.requestAuthorization(options: [.alert, .sound])
            if approved { await rescheduleDailyReminders(configuration: configuration) }
            return approved
        } catch {
            return false
        }
    }

    func rescheduleDailyReminders(configuration: CountdownConfiguration) async {
        let identifiers = (0..<7).flatMap { day in configuration.reminderThresholds.map { "MinuteGlass.daily.\(day).\($0)" } }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        guard configuration.remindersEnabled else { return }

        let calendar = Calendar.autoupdatingCurrent
        let start = calendar.startOfDay(for: .now)
        for dayOffset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: start) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            let targetMinute = configuration.targetMinute(for: weekday)
            for threshold in configuration.reminderThresholds {
                guard let triggerDate = calendar.date(byAdding: .minute, value: targetMinute - threshold, to: day), triggerDate > .now else { continue }
                let content = UNMutableNotificationContent()
                content.title = "MinuteGlass"
                content.body = "\(threshold) minutes remain before your selected time."
                content.sound = .default
                let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: triggerDate)
                let request = UNNotificationRequest(
                    identifier: "MinuteGlass.daily.\(dayOffset).\(threshold)",
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                )
                try? await center.add(request)
            }
        }
    }

    func scheduleFocusCompletion(for session: FocusSession) async {
        center.removePendingNotificationRequests(withIdentifiers: [focusIdentifier])
        guard session.endsAt > .now else { return }
        let content = UNMutableNotificationContent()
        content.title = "Focus session complete"
        content.body = "Your selected focus block has ended."
        content.sound = .default
        let interval = max(1, session.endsAt.timeIntervalSinceNow)
        let request = UNNotificationRequest(
            identifier: focusIdentifier,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        )
        try? await center.add(request)
    }

    func removeFocusReminder() {
        center.removePendingNotificationRequests(withIdentifiers: [focusIdentifier])
    }

    func removeAllPending() {
        center.removeAllPendingNotificationRequests()
    }
}
