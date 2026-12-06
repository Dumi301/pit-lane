import Foundation
import Observation

struct FocusCategory: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var weeklyGoalMinutes: Int
}

struct SessionRecord: Codable, Identifiable {
    var id = UUID()
    var start: Date
    var minutes: Int
    var categoryID: UUID
    var outcome: Outcome
    var note = ""
}

struct ActiveSession: Codable {
    var start: Date
    var minutes: Int
    var categoryID: UUID
    var strict: Bool
    var violations = 0
    var end: Date { start.addingTimeInterval(Double(minutes) * 60) }
}

struct Settings: Codable {
    var failCost = FailCost.loseLastPart
    var paceHour = 19
    var recapHour = 20
}

struct AppState: Codable {
    var categories = [
        FocusCategory(name: "School / BAC", weeklyGoalMinutes: 10 * 60),
        FocusCategory(name: "Work / money", weeklyGoalMinutes: 8 * 60),
        FocusCategory(name: "Gym / body", weeklyGoalMinutes: 4 * 60),
    ]
    var sessions: [SessionRecord] = []
    var active: ActiveSession?
    var garage = Garage()
    var settings = Settings()
}

@MainActor @Observable
final class Store {
    /// One instance per process: the app UI and BlockedAppOpenedIntent must share it.
    static let shared = Store()

    private(set) var state: AppState
    /// Set when a session just ended, so the UI can ask for the one-line note.
    var lastEndedID: UUID?
    var warning: String?

    static let fileURL = URL.documentsDirectory.appending(path: "pitlane.json")

    init() {
        state = (try? JSONDecoder().decode(AppState.self, from: Data(contentsOf: Self.fileURL))) ?? AppState()
    }

    private func save() {
        try? JSONEncoder().encode(state).write(to: Self.fileURL, options: .atomic)
        onChange?(state)
    }
    /// Hook for side effects (notifications, widget, blocking) wired in PitLaneApp.
    var onChange: ((AppState) -> Void)?

    func category(_ id: UUID) -> FocusCategory? { state.categories.first { $0.id == id } }

    func doneMinutesThisWeek(_ id: UUID, now: Date = .now) -> Int {
        let start = weekStart(of: now)
        return state.sessions.filter { $0.categoryID == id && $0.outcome == .finished && $0.start >= start }
            .reduce(0) { $0 + $1.minutes }
    }

    func paces(now: Date = .now) -> [Pace] {
        state.categories.map { pace(goalMinutes: $0.weeklyGoalMinutes, doneMinutes: doneMinutesThisWeek($0.id, now: now), now: now) }
    }

    // MARK: session lifecycle

    func start(minutes: Int, categoryID: UUID, strict: Bool) {
        guard state.active == nil else { return }
        state.active = ActiveSession(start: .now, minutes: minutes, categoryID: categoryID, strict: strict)
        save()
    }

    /// Call on every foreground / tick: finishes the session once its time is up.
    func tick(now: Date = .now) {
        guard let a = state.active, now >= a.end else { return }
        end(a, outcome: .finished)
    }

    func giveUp() {
        guard let a = state.active, !a.strict else { return }
        end(a, outcome: .crashed)
    }

    /// A blocked app was opened during the session (shield action or Shortcuts intent).
    func blockedAppOpened() {
        guard var a = state.active else { return }
        switch violation(afterPrior: a.violations) {
        case .warning:
            a.violations += 1
            state.active = a
            warning = "That's your one free pass. Open a blocked app again and you crash."
            save()
        case .crash:
            end(a, outcome: .crashed)
        }
    }

    private func end(_ a: ActiveSession, outcome: Outcome) {
        let rec = SessionRecord(start: a.start, minutes: a.minutes, categoryID: a.categoryID, outcome: outcome)
        state.sessions.insert(rec, at: 0)
        if outcome == .finished { state.garage.finish(minutes: a.minutes) } else { state.garage.crash(cost: state.settings.failCost) }
        state.active = nil
        lastEndedID = rec.id
        save()
    }

    // MARK: edits

    func setNote(_ note: String, for id: UUID) {
        guard let i = state.sessions.firstIndex(where: { $0.id == id }) else { return }
        state.sessions[i].note = note
        save()
    }
    func update(_ c: FocusCategory) {
        if let i = state.categories.firstIndex(where: { $0.id == c.id }) { state.categories[i] = c } else { state.categories.append(c) }
        save()
    }
    func deleteCategories(at offsets: IndexSet) { state.categories.remove(atOffsets: offsets); save() }
    func updateSettings(_ s: Settings) { state.settings = s; save() }
}
