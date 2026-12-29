import Foundation
import UserNotifications

/// Manages optional local weekly reminders suggesting saved "Por probar" restaurants.
@MainActor
enum ReminderService {
    static let enabledKey = "paladares.weeklyReminderEnabled"
    private static let notificationID = "paladares.weeklyWantToTry"

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    static func setEnabled(_ enabled: Bool, restaurants: [Restaurant]) async -> Bool {
        if !enabled {
            UserDefaults.standard.set(false, forKey: enabledKey)
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID])
            return false
        }

        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else {
            UserDefaults.standard.set(false, forKey: enabledKey)
            return false
        }

        UserDefaults.standard.set(true, forKey: enabledKey)
        scheduleWeeklySuggestion(from: restaurants)
        return true
    }

    static func scheduleWeeklySuggestion(from restaurants: [Restaurant]) {
        guard isEnabled else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])

        let candidates = restaurants.filter { $0.verdict == .wantToTry }
        guard let pick = candidates.randomElement() else { return }

        let content = UNMutableNotificationContent()
        content.title = "¿Qué tal \(pick.name) este finde?"
        let place = pick.neighborhood.isEmpty ? pick.cuisine : "\(pick.cuisine) en \(pick.neighborhood)"
        content.body = "Lo tienes guardado en «Por probar» (\(place))."
        content.sound = .default

        var components = DateComponents()
        components.weekday = 6 // Friday
        components.hour = 13
        components.minute = 0

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: notificationID, content: content, trigger: trigger)
        center.add(request)
    }
}
