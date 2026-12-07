import Foundation
import UserNotifications

/// Local notifications only (no push entitlement needed). Rebuilt from scratch on every state
/// change, so message text is always computed from the latest data: the projection assumes no
/// more progress until the reminder fires, and any session in between triggers a reschedule.
enum Reminders {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func reschedule(_ state: AppState, now: Date = .now, calendar cal: Calendar = .current) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        for day in 0..<7 {
            guard let date = cal.date(byAdding: .day, value: day, to: cal.startOfDay(for: now)),
                  let fire = cal.date(bySettingHour: state.settings.paceHour, minute: 0, second: 0, of: date),
                  fire > now,
                  let body = paceBody(state, at: fire, calendar: cal) else { continue }
            add(center, id: "pace-\(day)", title: "Pit Lane", body: body, at: fire, calendar: cal)
        }

        // One minute left on an "Open anyway" window. Pit Lane can't close the app, so a heads-up is all it can do.
        for (key, until) in state.allowUntil ?? [:] where until.addingTimeInterval(-60) > now {
            let name = state.intentions?.first { $0.key == key }?.app ?? key
            add(center, id: "timesup-\(key)", title: "1 min left on \(name)", body: "Box box. Close it and get back to work.", at: until.addingTimeInterval(-60), calendar: cal, seconds: true)
        }

        // Sunday recap for the current week.
        let sunday = cal.date(byAdding: .day, value: 6, to: weekStart(of: now, calendar: cal))!
        if let fire = cal.date(bySettingHour: state.settings.recapHour, minute: 0, second: 0, of: sunday), fire > now {
            add(center, id: "recap", title: "Week recap", body: recapBody(state, now: now, calendar: cal), at: fire, calendar: cal)
        }
    }

    /// Worst tone wins, ties go to the most minutes owed; nil when everything is on pace.
    static func paceBody(_ state: AppState, at date: Date, calendar: Calendar) -> String? {
        state.categories
            .map { c in (c, pace(goalMinutes: c.weeklyGoalMinutes, doneMinutes: done(state, c.id, weekOf: date, calendar), now: date, calendar: calendar)) }
            .filter { $0.1.tone != .onPace }
            .max { ($0.1.tone, $0.1.expectedMinutes - $0.1.doneMinutes) < ($1.1.tone, $1.1.expectedMinutes - $1.1.doneMinutes) }
            .flatMap { paceMessage(category: $0.0.name, pace: $0.1) }
    }

    static func recapBody(_ state: AppState, now: Date, calendar: Calendar) -> String {
        let lines = state.categories.map { c in
            let d = done(state, c.id, weekOf: now, calendar)
            return "\(d >= c.weeklyGoalMinutes ? "✓" : "✗") \(c.name) \(hours(d))/\(hours(c.weeklyGoalMinutes))"
        }
        return (lines + ["Streak \(state.garage.streak) · Bikes \(state.garage.bikesBuilt)"]).joined(separator: "\n")
    }

    static func done(_ state: AppState, _ id: UUID, weekOf date: Date, _ calendar: Calendar) -> Int {
        let start = weekStart(of: date, calendar: calendar)
        return state.sessions.filter { $0.categoryID == id && $0.outcome == .finished && $0.start >= start && $0.start < date }
            .reduce(0) { $0 + $1.minutes }
    }

    private static func add(_ center: UNUserNotificationCenter, id: String, title: String, body: String, at date: Date, calendar: Calendar, seconds: Bool = false) {
        let content = UNMutableNotificationContent()
        content.title = title; content.body = body; content.sound = .default
        let comps = calendar.dateComponents(seconds ? [.year, .month, .day, .hour, .minute, .second] : [.year, .month, .day, .hour, .minute], from: date)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }
}
