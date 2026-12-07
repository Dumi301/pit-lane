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
    var manual: Bool?          // logged by hand (optional: old saves have no key)
}

/// A break from blocking. Pauses a running session for as long as it lasts.
struct Pass: Codable, Equatable {
    var kind: PassKind
    var start: Date
    var end: Date
    static let pitStopMinutes = 20, pitStopsPerDay = 3, dmMinutes = 5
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
    // Added after v0.1: optional so existing saves still decode (a failed decode would reset everything).
    var pass: Pass?
    var passes: [Pass]?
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

    /// Demo mode (`-demo`, `-demoRunning`, `-demoPass` launch args) is for CI screenshots: fixed state, never saved.
    let demo: Bool

    init() {
        let args = ProcessInfo.processInfo.arguments
        demo = args.contains { $0.hasPrefix("-demo") }
        if demo {
            state = .demo(running: args.contains("-demoRunning"), pass: args.contains("-demoPass"))
        } else {
            state = (try? JSONDecoder().decode(AppState.self, from: Data(contentsOf: Self.fileURL))) ?? AppState()
        }
    }

    private func save() {
        if !demo { try? JSONEncoder().encode(state).write(to: Self.fileURL, options: .atomic) }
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
        if state.pass != nil { endPass() }
        state.active = ActiveSession(start: .now, minutes: minutes, categoryID: categoryID, strict: strict)
        save()
    }

    /// Call on every foreground / tick: expires a pass, then finishes the session once its time is up.
    func tick(now: Date = .now) {
        if let p = state.pass, now >= p.end { endPass(at: p.end) }
        guard state.pass == nil, let a = state.active, now >= a.end else { return }
        end(a, outcome: .finished)
    }

    /// Time left on the session; frozen while a pass is running.
    func remaining(_ a: ActiveSession, now: Date = .now) -> TimeInterval {
        max(0, a.end.timeIntervalSince(state.pass?.start ?? now))
    }

    // MARK: breaks

    func pitStopsLeft(now: Date = .now) -> Int {
        PitLane.pitStopsLeft(perDay: Pass.pitStopsPerDay,
                             startsToday: (state.passes ?? []).filter { $0.kind == .pitStop }.map(\.start), now: now)
    }

    @discardableResult
    func startPass(_ kind: PassKind, now: Date = .now) -> Bool {
        guard state.pass == nil, kind == .dm || pitStopsLeft(now: now) > 0 else { return false }
        let p = Pass(kind: kind, start: now, end: now.addingTimeInterval(Double(kind == .dm ? Pass.dmMinutes : Pass.pitStopMinutes) * 60))
        state.pass = p
        state.passes = (state.passes ?? []) + [p]
        save()
        return true
    }

    /// Back to work: the session's clock moves on by however long the break really lasted.
    func endPass(at now: Date = .now) {
        guard let p = state.pass else { return }
        let paused = max(0, min(now, p.end).timeIntervalSince(p.start))
        if var a = state.active { a.start.addTimeInterval(paused); state.active = a }
        if var list = state.passes, !list.isEmpty { list[list.count - 1].end = min(now, p.end); state.passes = list }
        state.pass = nil
        save()
    }

    // MARK: manual time

    /// Time done away from the timer. Counts toward goals and the build, not the streak.
    func logManual(minutes: Int, categoryID: UUID, endingAt end: Date = .now, note: String = "") {
        guard minutes > 0 else { return }
        let rec = SessionRecord(start: end.addingTimeInterval(-Double(minutes) * 60), minutes: minutes,
                                categoryID: categoryID, outcome: .finished, note: note, manual: true)
        state.sessions.append(rec)
        state.sessions.sort { $0.start > $1.start }
        state.garage.add(minutes: minutes)
        save()
    }

    func giveUp() {
        guard let a = state.active, !a.strict else { return }
        end(a, outcome: .crashed)
    }

    /// A blocked app was opened during the session (shield action or Shortcuts intent).
    func blockedAppOpened() {
        guard state.pass == nil, var a = state.active else { return }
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

extension AppState {
    static func demo(running: Bool, pass: Bool, now: Date = .now) -> AppState {
        var s = AppState()
        let cats = s.categories.map(\.id)
        s.garage = Garage(buildMinutes: 2 * Garage.minutesPerPart + 18, bikesBuilt: 2, streak: 6, bestStreak: 11)
        let h: Double = 3600
        s.sessions = [
            SessionRecord(start: now.addingTimeInterval(-3 * h), minutes: 50, categoryID: cats[0], outcome: .finished, note: "Mate: integrale, 12 exercitii"),
            SessionRecord(start: now.addingTimeInterval(-26 * h), minutes: 60, categoryID: cats[0], outcome: .finished, note: "Romana: eseu", manual: true),
            SessionRecord(start: now.addingTimeInterval(-28 * h), minutes: 45, categoryID: cats[2], outcome: .finished),
            SessionRecord(start: now.addingTimeInterval(-50 * h), minutes: 25, categoryID: cats[1], outcome: .crashed),
        ]
        if running || pass {
            s.active = ActiveSession(start: now.addingTimeInterval(-14 * 60), minutes: 45, categoryID: cats[0], strict: false)
        }
        if pass {
            s.pass = Pass(kind: .pitStop, start: now.addingTimeInterval(-4 * 60), end: now.addingTimeInterval(16 * 60))
            s.passes = [s.pass!]
        }
        return s
    }
}
