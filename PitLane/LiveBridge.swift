import ActivityKit
import WidgetKit

/// Mirrors app state to the home-screen widget (App Group file) and the session Live Activity.
@MainActor
enum LiveBridge {
    static func sync(_ s: AppState, store: Store) {
        writeSnapshot(s, store: store)
        syncActivity(s, store: store)
    }

    private static func writeSnapshot(_ s: AppState, store: Store) {
        let g = s.garage
        let now = Date.now
        WidgetSnapshot(
            bikeID: g.bike.id, bikeName: g.bike.model, stage: g.chaptersDone,
            partMinutes: g.buildMinutes % Garage.minutesPerPart, chapterFraction: g.point.chapterFraction, streak: g.streak,
            goals: s.categories.map { c in
                let done = store.doneMinutesThisWeek(c.id, now: now)
                return .init(name: c.name, done: done, goal: c.weeklyGoalMinutes,
                             behind: pace(goalMinutes: c.weeklyGoalMinutes, doneMinutes: done, now: now).tone >= .firm)
            },
            sessionEnd: s.pass == nil ? s.active?.end : nil,
            onBreak: s.pass?.kind.label
        ).write()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func syncActivity(_ s: AppState, store: Store) {
        guard let a = s.active else {
            Task { await endAll() }
            return
        }
        let g = s.garage
        let state = SessionActivity.ContentState(
            end: a.end, pausedLeft: s.pass != nil ? store.remaining(a) : nil, breakLabel: s.pass?.kind.label,
            stage: g.chaptersDone, partName: g.point.chapter.name)
        let content = ActivityContent(state: state, staleDate: s.pass == nil ? a.end : nil)
        if !Activity<SessionActivity>.activities.isEmpty {
            Task { await updateAll(content) }
        } else {
            let attrs = SessionActivity(bikeID: g.bike.id, bikeName: g.bike.model,
                                        goal: store.category(a.categoryID)?.name ?? "", minutes: a.minutes,
                                        payout: payoutPreview(garage: g, minutes: a.minutes))
            _ = try? Activity.request(attributes: attrs, content: content)
        }
    }

    // Activity isn't Sendable: look it up and drive it off the main actor instead of capturing it.
    nonisolated private static func endAll() async {
        for act in Activity<SessionActivity>.activities { await act.end(nil, dismissalPolicy: .immediate) }
    }

    nonisolated private static func updateAll(_ content: ActivityContent<SessionActivity.ContentState>) async {
        for act in Activity<SessionActivity>.activities { await act.update(content) }
    }
}
