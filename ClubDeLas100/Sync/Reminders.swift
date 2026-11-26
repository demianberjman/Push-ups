import Foundation
import UserNotifications

/// Recordatorios locales: solo suenan los días que todavía no completaste.
@MainActor
enum Reminders {
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func reschedule(_ store: AppStore) {
        let center = UNUserNotificationCenter.current()
        // Los únicos avisos programados son estos recordatorios; los de gol salen en el momento.
        center.removeAllPendingNotificationRequests()
        guard store.local.onboarded, store.team != nil else { return }
        let me = store.me
        let now = Date()
        let cal = Calendar.current
        let first = max(0, store.today)
        for day in first..<(first + 7) {
            if store.isRest(day) { continue }
            let target = store.target(me, day)
            let done = store.total(me, day)
            if day == store.today && done >= target { continue }
            for minutes in store.local.reminders {
                guard let fire = cal.date(byAdding: .minute, value: minutes, to: store.date(of: day)), fire > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Club de las 100"
                if day == store.today {
                    content.body = "Te faltan \(target - done) push-ups. El partido cierra a medianoche."
                } else {
                    content.body = "Todavía no completaste los \(target) de hoy. El partido cierra a medianoche."
                }
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: "rem-\(day)-\(minutes)", content: content, trigger: trigger))
            }
        }
    }

    static func notifyNow(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "gol-\(UUID().uuidString)", content: content, trigger: nil))
    }
}
