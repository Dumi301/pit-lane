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
    static let pitStopMinutes = 20, pitStopsPerDay = 3, dmMinutes = 5, dmPerSession = 3
}

struct ActiveSession: Codable {
    var start: Date
    var minutes: Int
    var categoryID: UUID
    var strict: Bool
    var shots: [Date]?          // warning shots fired (optional: saves from before the cool-off have none)
    var dmPasses: Int?          // DM passes taken (optional: older saves have none)
    var end: Date { start.addingTimeInterval(Double(minutes) * 60) }
}

/// A finished session still counting (see overtimeMinutes). `record` is the session it adds to.
struct Overtime: Codable {
    var start: Date
    var cap: Int
    var record: UUID
}

struct Settings: Codable {
    var failCost = FailCost.loseChapter
    var paceHour = 19
    var recapHour = 20
    // Accountability partner (optional: old saves have no keys).
    var partnerName: String?
    var partnerTopic: String?
    var partnerAlerts: PartnerAlerts?
    var focusShortcut: Bool?              // run the "Pit Lane Focus" shortcut on session changes
}

/// Which events ping the partner.
struct PartnerAlerts: Codable, Equatable {
    var crash = true, giveUp = true, harshPace = true, bikeDone = false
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
    var partnerOutbox: [PartnerAlert]?    // alerts not delivered yet (offline, killed mid-send)
    var partnerSent: [String]?            // ids already delivered, newest last, capped
    var intentions: [Intention]?
    var opens: [String: [Date]]?          // app key -> "Open anyway" times, last 60 days
    var allowUntil: [String: Date]?       // app key -> end of the current open window
    var pendingShield: String?            // app key the shield screen is up for
    var stayRewards: [Date]?              // "Stay on track" payouts, capped per day
    var questDone: [String: [Int]]?       // day key -> ticked QuestTask raw values (lap, board), last 7 days
    var questPaid: [String]?              // day keys the +10 was paid on, last 7 days
    var schedules: [Schedule]?
    var pledgedAt: Date?                  // first-launch hold-to-commit
    var overtime: Overtime?
    var clock: ClockAnchor?               // wall time vs monotonic time at the last save (see syncClock)
}

struct ClockAnchor: Codable {
    var wall: Date
    var mono: TimeInterval
}

@MainActor @Observable
final class Store {
    /// One instance per process: the app UI and BlockedAppOpenedIntent must share it.
    static let shared = Store()

    private(set) var state: AppState
    /// Set when a session just ended, so the UI can ask for the one-line note.
    var lastEndedID: UUID?
    /// A blocked app bounced here (Shortcuts automation): the app's name, or "" if unknown. Not saved.
    var bounce: String?
    var warning: String?
    /// Set when a schedule reminder is tapped: the start controls fill in from it. Not saved.
    var prefill: Schedule?

    static let fileURL = URL.documentsDirectory.appending(path: "pitlane.json")

    /// Demo mode (`-demo`, `-demoRunning`, `-demoPass` launch args) is for CI screenshots: fixed state, never saved.
    let demo: Bool

    init() {
        let args = ProcessInfo.processInfo.arguments
        demo = args.contains { $0.hasPrefix("-demo") }
        if demo {
            state = .demo(running: args.contains("-demoRunning"), pass: args.contains("-demoPass"), shield: args.contains("-demoShield"),
                          bike3D: args.contains("-demo3D"))
            // `-demoBike N` (read by UserDefaults from the launch args): screenshot bike N of the six.
            if args.contains("-demoBike") { state.garage.bikesBuilt = UserDefaults.standard.integer(forKey: "demoBike") }
        } else if let saved = try? JSONDecoder().decode(AppState.self, from: Data(contentsOf: Self.fileURL)) {
            state = saved
            // A save from before the pledge shipped: this rider already committed, skip the first-launch screen.
            if state.pledgedAt == nil { state.pledgedAt = .distantPast }
        } else {
            state = AppState()
        }
    }

    private func save() {
        state.clock = ClockAnchor(wall: .now, mono: Self.mono())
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
        endOvertime()
        if state.pass != nil { endPass() }
        state.active = ActiveSession(start: .now, minutes: minutes, categoryID: categoryID, strict: strict)
        save()
    }

    /// Seconds since boot, counting sleep (CLOCK_MONOTONIC_RAW = mach_continuous_time). Changing the iPhone's time doesn't move it.
    nonisolated static func mono() -> TimeInterval { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }

    /// The iPhone's time was changed by hand: move what's running by the same amount, so a session, break,
    /// overtime or open window still runs on real time. save() re-anchors after every change.
    /// ponytail: day and week counters (pit stops left, weekly pace) still follow the changed clock.
    func syncClock(now: Date = .now, mono: TimeInterval = Store.mono()) {
        guard let c = state.clock else { return }
        let d = clockSkew(anchorWall: c.wall, anchorMono: c.mono, now: now, mono: mono)
        guard d != 0 else { return }
        if var a = state.active { a.start += d; a.shots = a.shots?.map { $0 + d }; state.active = a }
        if var p = state.pass {
            p.start += d; p.end += d; state.pass = p
            if var list = state.passes, !list.isEmpty { list[list.count - 1] = p; state.passes = list }
        }
        state.overtime?.start += d
        state.allowUntil = state.allowUntil?.mapValues { $0 + d }
        save()
    }

    /// Call on every foreground / tick: expires a pass, then finishes the session once its time is up.
    /// No `now` = real time, so it first undoes a hand-changed clock (tests pass their own `now`).
    func tick(now: Date? = nil) {
        if now == nil { syncClock() }
        let now = now ?? .now
        if let p = state.pass, now >= p.end {
            endPass(at: p.end)
            if overstayed(passEnd: p.end, now: now), let a = state.active {
                if state.settings.partnerAlerts?.crash ?? true {
                    queuePartner("crash-\(Int(a.start.timeIntervalSince1970))",
                                 .overstayed(category: category(a.categoryID)?.name ?? "focus", minutes: a.minutes, kind: p.kind.label))
                }
                end(a, outcome: .crashed)
            }
        }
        if state.settings.partnerTopic != nil, state.settings.partnerAlerts?.harshPace ?? true {
            for (c, p) in zip(state.categories, paces(now: now)) where p.tone == .harsh {
                queuePartner(paceAlertID(category: c.id, now: now), .behind(category: c.name, owedMinutes: p.expectedMinutes - p.doneMinutes))
            }
        }
        if let o = state.overtime, now >= o.start.addingTimeInterval(Double(o.cap) * 60) { endOvertime(now: now) }
        guard state.pass == nil, let a = state.active, now >= a.end else { return }
        end(a, outcome: .finished)
        // Time's up, but the clock keeps going until an app opens; the "what did you get done" sheet waits for it.
        if let id = lastEndedID {
            state.overtime = Overtime(start: a.end, cap: a.minutes, record: id)
            lastEndedID = nil
            save()
        }
    }

    /// Any app opened (Pit Lane included), Bank it, a new session or the cap: overtime goes on the session it followed.
    func endOvertime(now: Date = .now) {
        guard let o = state.overtime else { return }
        state.overtime = nil
        let m = overtimeMinutes(from: o.start, to: now, cap: o.cap)
        if m > 0, let i = state.sessions.firstIndex(where: { $0.id == o.record }) {
            state.sessions[i].minutes += m
            let bikes = state.garage.bikesBuilt
            state.garage.add(minutes: m)          // builds the bike, not the streak
            bikeCheck(bikes)
        }
        lastEndedID = o.record
        save()
    }

    /// Time left on the session; frozen while a pass is running.
    func remaining(_ a: ActiveSession, now: Date = .now) -> TimeInterval {
        max(0, a.end.timeIntervalSince(state.pass?.start ?? now))
    }

    /// When the iPhone Focus should end: on through a session and its longest overtime, off on a break.
    /// Banking overtime turns it off (Pit Lane in front, or the Any App Opened automation).
    var focusUntil: Date? {
        guard state.pass == nil else { return nil }
        if let a = state.active { return a.end.addingTimeInterval(Double(a.minutes) * 60) }
        return state.overtime.map { $0.start.addingTimeInterval(Double($0.cap) * 60) }
    }

    // MARK: breaks

    func pitStopsLeft(now: Date = .now) -> Int {
        PitLane.pitStopsLeft(perDay: Pass.pitStopsPerDay,
                             startsToday: (state.passes ?? []).filter { $0.kind == .pitStop }.map(\.start), now: now)
    }

    /// DM passes left in the running session; nil outside a session (no cap there).
    /// ponytail: outside a session DM passes stay unlimited; cap them if behind-on-goal blocking gets dodged that way.
    func dmPassesLeft() -> Int? { state.active.map { max(0, Pass.dmPerSession - ($0.dmPasses ?? 0)) } }

    @discardableResult
    func startPass(_ kind: PassKind, now: Date = .now) -> Bool {
        guard state.pass == nil, kind == .dm ? (dmPassesLeft() ?? 1) > 0 : pitStopsLeft(now: now) > 0 else { return false }
        if kind == .dm, var a = state.active { a.dmPasses = (a.dmPasses ?? 0) + 1; state.active = a }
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
    @discardableResult
    func logManual(minutes: Int, categoryID: UUID, endingAt end: Date = .now, note: String = "", now: Date = .now) -> Bool {
        let taken = state.sessions.filter { $0.outcome == .finished }.map { $0.start..<$0.start.addingTimeInterval(Double($0.minutes) * 60) }
            + (state.active.map { [$0.start..<max($0.start, now)] } ?? [])
        guard canLog(minutes: minutes, end: end, taken: taken, now: now) else { return false }
        let rec = SessionRecord(start: end.addingTimeInterval(-Double(minutes) * 60), minutes: minutes,
                                categoryID: categoryID, outcome: .finished, note: note, manual: true)
        state.sessions.append(rec)
        state.sessions.sort { $0.start > $1.start }
        let bikes = state.garage.bikesBuilt
        state.garage.add(minutes: minutes)
        bikeCheck(bikes)
        save()
        return true
    }

    func giveUp() {
        guard let a = state.active, !a.strict else { return }
        if state.settings.partnerAlerts?.giveUp ?? true {
            let after = a.minutes - Int(remaining(a) / 60)
            queuePartner("crash-\(Int(a.start.timeIntervalSince1970))",
                         .gaveUp(category: category(a.categoryID)?.name ?? "focus", minutes: a.minutes, after: after))
        }
        end(a, outcome: .crashed)
    }

    /// A blocked app was opened during the session (shield action or Shortcuts intent).
    /// Warning shots still live in the running session.
    func shots(now: Date = .now) -> [Date] { liveShots(state.active?.shots ?? [], now: now) }

    func blockedAppOpened(now: Date = .now) {
        guard state.pass == nil, var a = state.active else { return }
        let live = shots(now: now)
        switch violation(afterPrior: live.count) {
        case .warning:
            a.shots = live + [now]
            state.active = a
            warning = strikeText(live.count + 1).body
            save()
        case .crash:
            if state.settings.partnerAlerts?.crash ?? true {
                queuePartner("crash-\(Int(a.start.timeIntervalSince1970))",
                             .crashed(category: category(a.categoryID)?.name ?? "focus", minutes: a.minutes))
            }
            end(a, outcome: .crashed)
        }
    }

    private func end(_ a: ActiveSession, outcome: Outcome) {
        let rec = SessionRecord(start: a.start, minutes: a.minutes, categoryID: a.categoryID, outcome: outcome)
        state.sessions.insert(rec, at: 0)
        let bikes = state.garage.bikesBuilt
        if outcome == .finished { state.garage.finish(minutes: a.minutes) } else { state.garage.crash(cost: state.settings.failCost) }
        bikeCheck(bikes)
        state.active = nil
        lastEndedID = rec.id
        payQuest()
        save()
    }

    // MARK: accountability partner

    private func bikeCheck(_ before: Int) {
        guard state.garage.bikesBuilt > before, state.settings.partnerAlerts?.bikeDone ?? false else { return }
        let b = BikeModel.at(state.garage.bikesBuilt - 1)
        queuePartner("bike-\(state.garage.bikesBuilt)", .bikeDone("\(b.make) \(b.model)"))
    }

    /// Saved before any network call, so a kill mid-send never loses the alert. No partner set → nothing queued.
    func queuePartner(_ id: String, _ e: PartnerEvent) {
        guard state.settings.partnerTopic != nil else { return }
        let m = partnerMessage(e), old = state.partnerOutbox ?? []
        let new = enqueue(PartnerAlert(id: id, title: m.title, body: m.body, tags: m.tags), outbox: old, sent: state.partnerSent ?? [])
        guard new != old else { return }
        state.partnerOutbox = new
        save()
        Task { await flushPartner() }
    }

    @ObservationIgnored private var flushTask: Task<Void, Never>?
    /// Swappable for tests, so a failed send can be faked without the network.
    @ObservationIgnored var sender: @MainActor (PartnerAlert, String) async -> Bool = { await Partner.send($0, topic: $1) }

    /// Sends the outbox; a second caller joins the send in flight instead of sending twice.
    func flushPartner() async {
        if let t = flushTask { return await t.value }
        let t = Task { await sendOutbox() }
        flushTask = t
        await t.value
        flushTask = nil
    }

    private func sendOutbox() async {
        guard !demo, let topic = state.settings.partnerTopic else { return }
        for a in state.partnerOutbox ?? [] {
            guard await sender(a, topic) else { continue }   // stays queued for the next foreground
            state.partnerOutbox?.removeAll { $0.id == a.id }
            state.partnerSent = Array(((state.partnerSent ?? []) + [a.id]).suffix(200))
            save()
        }
    }

    /// New secret link: the old partner stops getting alerts. Pending alerts were for the old link, so they go.
    func resetPartnerLink() {
        state.settings.partnerTopic = Partner.newTopic()
        state.partnerOutbox = nil
        save()
    }

    /// Turn partner pings off: no topic means nothing is queued or sent.
    func removePartner() {
        state.settings.partnerTopic = nil
        state.partnerOutbox = nil
        save()
    }

    func useRepairKit(now: Date = .now) {
        guard state.garage.useRepairKit(now: now) else { return }
        save()
    }

    var needsPledge: Bool { state.pledgedAt == nil && !demo }
    func pledge(now: Date = .now) { guard state.pledgedAt == nil else { return }; state.pledgedAt = now; save() }

    // MARK: schedules

    func saveSchedule(_ s: Schedule) {
        var list = state.schedules ?? []
        if let i = list.firstIndex(where: { $0.id == s.id }) { list[i] = s } else if list.count < Schedule.maxCount { list.append(s) }
        state.schedules = list
        save()
    }
    func deleteSchedules(_ ids: [UUID]) { state.schedules?.removeAll { ids.contains($0.id) }; save() }

    // MARK: daily quest

    func questTicked(now: Date = .now) -> Set<Int> { Set(state.questDone?[dayKey(now)] ?? []) }
    func questPaidToday(now: Date = .now) -> Bool { state.questPaid?.contains(dayKey(now)) ?? false }

    func tickQuest(_ t: QuestTask, now: Date = .now) {
        let key = dayKey(now)
        var days = recentDays(state.questDone ?? [:], now: now)
        guard !(days[key] ?? []).contains(t.rawValue) else { return }    // double tap / second open
        days[key, default: []].append(t.rawValue)
        state.questDone = days
        payQuest(now: now)
        save()
    }

    /// Pays once a day, and only when all three are done. Called by the caller's save().
    private func payQuest(now: Date = .now) {
        let key = dayKey(now)
        guard !questPaidToday(now: now), questComplete(ticked: questTicked(now: now), onTrack: onTrack(state.sessions, now: now)) else { return }
        let bikes = state.garage.bikesBuilt
        state.garage.add(minutes: questReward)
        bikeCheck(bikes)
        state.questPaid = (state.questPaid ?? []).filter { $0 >= dayKey(Calendar.current.date(byAdding: .day, value: -6, to: now)!) } + [key]
    }

    // MARK: open limits

    static let stayRewardsPerDay = 10

    func intention(for key: String, now: Date = .now) -> Intention? {
        liveIntentions(now: now).first { $0.key == key }
    }

    /// Deleted ones drop out at their removeFrom (tomorrow 00:00).
    func liveIntentions(now: Date = .now) -> [Intention] {
        (state.intentions ?? []).filter { $0.removeFrom.map { now < $0 } ?? true }
    }

    func decision(for key: String, now: Date = .now) -> ShieldDecision {
        shield(intention: intention(for: key, now: now), opensToday: opens(on: now, state.opens?[key] ?? []),
               allowUntil: state.allowUntil?[key], onPass: state.pass != nil, now: now)
    }

    /// Shortcuts automation for a named app, outside a session. True = bounce to Pit Lane.
    func appOpened(_ app: String, now: Date = .now) -> Bool {
        let key = appKey(app)
        if state.pass != nil { return false }
        if let u = state.allowUntil?[key], now < u { return false }      // its own "Open anyway" window
        switch decision(for: key, now: now) {
        case .allow:
            return shouldBlock(inSession: false, paces: paces(now: now))  // behind on a goal still bounces
        case .ask, .block:
            state.pendingShield = key
            save()
            return true
        }
    }

    /// Didn't open it. Pays one build minute, up to 10 a day; a second tap finds no shield and pays nothing.
    func stayOnTrack(now: Date = .now) {
        guard state.pendingShield != nil else { return }
        state.pendingShield = nil
        let today = (state.stayRewards ?? []).filter { Calendar.current.isDate($0, inSameDayAs: now) }
        if today.count < Self.stayRewardsPerDay {
            state.garage.add(minutes: 1)
            state.stayRewards = today + [now]
        }
        save()
    }

    /// Counts the open and starts its window. Nil when it can't open (no stops left, or a double tap).
    func openAnyway(now: Date = .now) -> Intention? {
        guard let key = state.pendingShield, case .ask = decision(for: key, now: now), let i = intention(for: key, now: now) else { return nil }
        let cutoff = now.addingTimeInterval(-60 * 86_400)
        state.opens = (state.opens ?? [:]).mapValues { $0.filter { $0 > cutoff } }
        state.opens![key, default: []].append(now)
        state.allowUntil = (state.allowUntil ?? [:]).filter { $0.value > now }
        state.allowUntil![key] = now.addingTimeInterval(Double(effectivePlan(i, now: now).minutesPerOpen) * 60)
        state.pendingShield = nil
        save()
        return i
    }

    func saveIntention(app: String, plan: IntentionPlan, now: Date = .now) {
        var list = liveIntentions(now: now)
        if let idx = list.firstIndex(where: { $0.key == appKey(app) }) {
            list[idx] = edit(list[idx], to: plan, now: now)
            list[idx].removeFrom = nil                                  // editing it again cancels a pending delete
        } else {
            list.append(Intention(app: app.trimmingCharacters(in: .whitespacesAndNewlines), plan: plan, since: now))   // new = tighter: applies now
        }
        state.intentions = list
        save()
    }

    /// Deleting loosens, so it waits until tomorrow too.
    func removeIntention(_ id: UUID, now: Date = .now) {
        guard let idx = state.intentions?.firstIndex(where: { $0.id == id }) else { return }
        state.intentions![idx].removeFrom = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))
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
    /// `bike3D`: first bike (the R6, the only one with a live 3D model) instead of bike #3, for CI shots of the 3D view.
    static func demo(running: Bool, pass: Bool, shield: Bool = false, bike3D: Bool = false, now: Date = .now) -> AppState {
        var s = AppState()
        let cats = s.categories.map(\.id)
        s.garage = Garage(buildMinutes: 8 * Garage.minutesPerPart + 9,     // Engine, part 3 of 8
                          bikesBuilt: bike3D ? 0 : 2, streak: 6, bestStreak: 11)
        let h: Double = 3600
        s.sessions = [
            SessionRecord(start: now.addingTimeInterval(-3 * h), minutes: 50, categoryID: cats[0], outcome: .finished, note: "Mate: integrale, 12 exercitii"),
            SessionRecord(start: now.addingTimeInterval(-26 * h), minutes: 60, categoryID: cats[0], outcome: .finished, note: "Romana: eseu", manual: true),
            SessionRecord(start: now.addingTimeInterval(-28 * h), minutes: 45, categoryID: cats[2], outcome: .finished),
            SessionRecord(start: now.addingTimeInterval(-50 * h), minutes: 25, categoryID: cats[1], outcome: .crashed),
        ]
        s.intentions = [
            Intention(app: "Instagram", plan: IntentionPlan(opensPerDay: 10, minutesPerOpen: 5, days: IntentionPlan.everyDay), since: now.addingTimeInterval(-4 * 86_400)),
            Intention(app: "TikTok", plan: IntentionPlan(opensPerDay: 3, minutesPerOpen: 10, days: [2, 3, 4, 5, 6]), since: now.addingTimeInterval(-86_400)),
        ]
        let today = Calendar.current.startOfDay(for: now)
        s.opens = ["instagram": (0..<7).map { today.addingTimeInterval(Double($0) * 60) }]
        if shield { s.pendingShield = "instagram" }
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
