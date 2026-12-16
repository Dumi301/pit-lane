import Foundation
import UserNotifications

/// Local notifications only (no push entitlement needed). Rebuilt from scratch on every state
/// change, so message text is always computed from the latest data: the projection assumes no
/// more progress until the reminder fires, and any session in between triggers a reschedule.
/// Tapping a schedule reminder fills in the start controls.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationRouter()

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let id = (response.notification.request.content.userInfo["schedule"] as? String).flatMap(UUID.init(uuidString:)) else { return }
        await MainActor.run {
            let store = Store.shared
            store.prefill = store.state.schedules?.first { $0.id == id }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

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

        // "Open anyway" window: a heads-up a minute before, then the pings that pull you out (see endPings).
        for (key, until) in state.allowUntil ?? [:] where until > now {
            let name = state.intentions?.first { $0.key == key }?.app ?? key
            if until.addingTimeInterval(-60) > now {
                add(center, id: "timesup-\(key)", title: "1 min left on \(name)", body: "Box box. Close it and get back to work.", at: until.addingTimeInterval(-60), calendar: cal, seconds: true)
            }
            for (i, ping) in endPings(end: until, title: windowOverTitle(name), body: { _ in "Back to work." }).enumerated() where ping.0 > now {
                add(center, id: "timesover-\(key)-\(i)", title: ping.1, body: ping.2, at: ping.0, calendar: cal, seconds: true)
            }
        }

        // A break running out: heads-up 30 s before; with a session on, the 2-min overstay clock after.
        if let p = state.pass {
            let on = state.active != nil
            let pings: [(Date, String, String)] = [(p.end.addingTimeInterval(-30), "\(p.kind.label): 30 s left",
                          on ? "Box box. Get back in Pit Lane." : "Box box. Blocking comes back on.")]
                + endPings(end: p.end, title: breakOverTitle) { m in
                    !on ? "Blocking is back on." : m == 0 ? "Back in Pit Lane within 2 min or the session crashes."
                        : m == 1 ? "1 min or you crash. Open Pit Lane now." : "You stayed out. The session crashed."
                }
            for (i, ping) in pings.enumerated() where ping.0 > now {
                add(center, id: "pass-\(i)", title: ping.1, body: ping.2, at: ping.0, calendar: cal, seconds: true)
            }
        }

        // Scheduled sessions: weekly repeating, tapping opens the start controls prefilled.
        for s in state.schedules ?? [] {
            let goal = state.categories.first { $0.id == s.categoryID } ?? state.categories.first
            for (i, comps) in scheduleTriggers(s).enumerated() {
                let content = UNMutableNotificationContent()
                content.title = "\(s.emoji) \(s.name) starts now"
                content.body = "\(s.minutes) min of \(goal?.name ?? "focus") · \(payoutPreview(garage: state.garage, minutes: s.minutes))"
                content.sound = .default
                content.userInfo = ["schedule": s.id.uuidString]
                center.add(UNNotificationRequest(identifier: "sched-\(s.id)-\(i)", content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)))
            }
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
