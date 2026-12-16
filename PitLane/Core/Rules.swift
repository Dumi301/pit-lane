import Foundation

// Pure game rules. No UI, no storage — everything here is unit-tested in PitLaneTests.

/// Build order: six chapters, 40 parts in all. Same split as art/garage.py STEPS, so part n is the 3D model's
/// step_(n+1); the still renders show whole chapters (stage N = chapters 1...N built).
enum BikePart: Int, CaseIterable, Codable {
    case frame, engine, suspension, wheels, exhaust, bodywork
    var name: String { ["Frame", "Engine", "Suspension", "Wheels", "Exhaust", "Bodywork"][rawValue] }
    var parts: Int { [6, 8, 6, 8, 4, 8][rawValue] }
    /// Parts before this chapter starts (0-based index of its first part).
    var firstPart: Int { Self.allCases.prefix(rawValue).reduce(0) { $0 + $1.parts } }
    var end: Int { firstPart + parts }
    /// The chapter that part n (0-based) belongs to.
    static func of(part n: Int) -> BikePart? { allCases.first { n >= 0 && n < $0.end } }
    static let partCount = allCases.reduce(0) { $0 + $1.parts }
}

/// Where a build stands at `minutes` into the bike (fractional, so a running session can move it live).
struct BuildPoint: Equatable {
    let part: Int                 // 0-based part being built, 0...39
    let chapter: BikePart
    let partMinutes: Double       // into that part, 0..<15
    let chapterFraction: Double   // into that chapter, 0..<1

    init(minutes m: Double) {
        let m = min(max(0, m), Double(Garage.minutesPerBike) - 0.001)
        part = Int(m) / Garage.minutesPerPart
        chapter = BikePart.of(part: part) ?? .bodywork
        partMinutes = m - Double(part * Garage.minutesPerPart)
        chapterFraction = (m / Double(Garage.minutesPerPart) - Double(chapter.firstPart)) / Double(chapter.parts)
    }
    var partInChapter: Int { part - chapter.firstPart + 1 }     // 1-based, for "part 3 of 8"
}

/// The lineup, built in this order and then round again. `id` matches the render file prefix.
struct BikeModel: Equatable {
    let id: String, make: String, model: String
    static let lineup = [
        BikeModel(id: "r6", make: "Yamaha", model: "YZF-R6"),
        BikeModel(id: "zx6r", make: "Kawasaki", model: "Ninja ZX-6R"),
        BikeModel(id: "r1", make: "Yamaha", model: "YZF-R1"),
        BikeModel(id: "s1000rr", make: "BMW", model: "S 1000 RR"),
        BikeModel(id: "v4sp", make: "Ducati", model: "Panigale V4 SP"),
        BikeModel(id: "brutale", make: "MV Agusta", model: "Brutale 1000"),
    ]
    /// Bike number n (0-based, counting finished ones) in the lineup.
    static func at(_ n: Int) -> BikeModel { lineup[n % lineup.count] }
}

enum FailCost: String, Codable, CaseIterable {
    case loseChapter = "loseLastPart", wreckBuild         // old raw value: saves from the 6-part game still load
    var label: String { self == .loseChapter ? "Lose the chapter" : "Wreck the whole build" }
}

enum Outcome: String, Codable { case finished, crashed }

struct Garage: Codable, Equatable {
    static let minutesPerPart = 15
    static let minutesPerBike = minutesPerPart * BikePart.partCount       // 40 parts = 10 h

    var buildMinutes = 0      // progress on the bike currently on the stand
    var bikesBuilt = 0
    var streak = 0            // consecutive finished sessions
    var bestStreak = 0
    // Streak forgiveness (optional: old saves have no keys).
    var repairKits: Int?      // 1 per finished bike, max 2
    var lastLostStreak: Int?  // what the last crash took, until a kit buys it back or 24 h pass
    var lostAt: Date?
    static let maxKits = 2, repairWindow: TimeInterval = 24 * 3600

    var partsDone: Int { buildMinutes / Self.minutesPerPart }
    var point: BuildPoint { BuildPoint(minutes: Double(buildMinutes)) }
    /// Whole chapters built, 0...5 (6 only shows on finished bikes in the Garage): the still render to show.
    var chaptersDone: Int { point.chapter.rawValue }

    var bike: BikeModel { BikeModel.at(bikesBuilt) }
    /// 0...1 progress on the part being built now.
    var partProgress: Double { Double(buildMinutes % Self.minutesPerPart) / Double(Self.minutesPerPart) }

    /// Finished session: progress carries over into the next bike.
    mutating func finish(minutes: Int) {
        add(minutes: minutes)
        streak += 1
        bestStreak = max(bestStreak, streak)
    }

    /// Hand-logged time builds the bike but doesn't touch the streak (streak = timed sessions only).
    mutating func add(minutes: Int) {
        buildMinutes += max(0, minutes)
        let bikes = buildMinutes / Self.minutesPerBike
        bikesBuilt += bikes
        buildMinutes %= Self.minutesPerBike
        if bikes > 0 { repairKits = min(Self.maxKits, (repairKits ?? 0) + bikes) }
    }

    /// Crash: streak gone, and the build pays per the chosen fail cost.
    mutating func crash(cost: FailCost, at now: Date = .now) {
        lastLostStreak = streak > 0 ? streak : nil    // a crash on a zero streak has nothing to buy back
        lostAt = streak > 0 ? now : nil
        streak = 0
        switch cost {
        case .wreckBuild: buildMinutes = 0
        case .loseChapter: buildMinutes = point.chapter.firstPart * Self.minutesPerPart     // back to the chapter's start
        }
    }
}

extension Garage {
    /// The streak a kit would give back, if one can be used now.
    func repairable(now: Date) -> Int? {
        guard (repairKits ?? 0) > 0, let n = lastLostStreak, n > 0, let t = lostAt, now.timeIntervalSince(t) < Self.repairWindow else { return nil }
        return n
    }

    /// Gives back the streak, not the build minutes the crash cost. One kit, one crash.
    @discardableResult
    mutating func useRepairKit(now: Date) -> Bool {
        guard let n = repairable(now: now) else { return false }
        streak += n
        bestStreak = max(bestStreak, streak)
        repairKits = (repairKits ?? 1) - 1
        lastLostStreak = nil; lostAt = nil
        return true
    }
}

/// Three strikes: two live warning shots, the third open crashes. A shot wears off 20 min after it was
/// fired, so one forgetful open late in a clean session is a warning again, not a crash.
enum Violation: Equatable { case warning, crash }
let warningShots = 2
let shotCooldown: TimeInterval = 20 * 60
func violation(afterPrior count: Int) -> Violation { count < warningShots ? .warning : .crash }
func liveShots(_ shots: [Date], now: Date) -> [Date] { shots.filter { now.timeIntervalSince($0) < shotCooldown } }

/// What the block screen says after `shots` warning shots this session.
func strikeText(_ shots: Int) -> (title: String, body: String) {
    shots <= 1 ? ("You sure?", "Warning shot. Two more within 20 min and you crash.")
               : ("Last warning", "Second shot. One more and you crash.")
}

/// A break that ran out: back in Pit Lane within this, or the session crashes. Pit Lane can't close
/// Instagram, so not coming back is the only sign of staying in it.
let overstayGrace: TimeInterval = 120
func overstayed(passEnd: Date, now: Date) -> Bool { now > passEnd.addingTimeInterval(overstayGrace) }

/// What fires when a break or an "Open anyway" window runs out. Every title contains "over": the user's
/// "Pit Lane Break Over" automation (notification from Pit Lane, title contains "over" → Open Pit Lane)
/// keys on it, since Pit Lane can't close another app itself. A locked phone can't be pulled out, so it
/// keeps pinging each minute and the first ping after unlock does it. Opening Pit Lane cancels the rest.
/// ponytail: 5 follow-ups; a phone unlocked 6+ min late stays in the app until its next app switch.
let overPingFollowUps = 5
let breakOverTitle = "Break's over"
func windowOverTitle(_ app: String) -> String { "Time's over on \(app)" }
func endPings(end: Date, title: String, body: (Int) -> String) -> [(Date, String, String)] {
    (0...overPingFollowUps).map { m in (end.addingTimeInterval(Double(m) * 60), title, body(m)) }
}

// MARK: - Cheat guards

/// How far the iPhone's clock was moved by hand since the anchor: wall time against a clock that ignores
/// Settings → Date & Time. 0 for normal drift, or after a reboot reset the monotonic clock.
/// ponytail: reboot, then change the clock, still slips through; closing that needs a server's time.
let clockTolerance: TimeInterval = 60
func clockSkew(anchorWall: Date, anchorMono: TimeInterval, now: Date, mono: TimeInterval) -> TimeInterval {
    let monoElapsed = mono - anchorMono
    guard monoElapsed >= 0 else { return 0 }
    let skew = now.timeIntervalSince(anchorWall) - monoElapsed
    return abs(skew) > clockTolerance ? skew : 0
}

/// Hand-logged time has to fit in the last 24 h and not overlap time already logged or being timed,
/// so you can't log more hours than actually passed.
func canLog(minutes: Int, end: Date, taken: [Range<Date>], now: Date) -> Bool {
    let start = end.addingTimeInterval(-Double(minutes) * 60)
    return minutes > 0 && end <= now.addingTimeInterval(60) && start >= now.addingTimeInterval(-24 * 3600)
        && !taken.contains { $0.overlaps(start..<end) }
}

// MARK: - Weekly pace

/// Week = Monday 00:00 → next Monday 00:00 (local time).
func weekStart(of date: Date, calendar: Calendar = .current) -> Date {
    var cal = calendar
    cal.firstWeekday = 2
    return cal.dateInterval(of: .weekOfYear, for: date)!.start
}

enum Tone: Int, Comparable {
    case onPace, nudge, firm, harsh
    static func < (a: Tone, b: Tone) -> Bool { a.rawValue < b.rawValue }
}

struct Pace: Equatable {
    let doneMinutes: Int
    let expectedMinutes: Int
    let goalMinutes: Int
    var tone: Tone {
        // Deficit as a share of the whole week's goal, so one lazy Monday is a nudge, not a scream.
        guard goalMinutes > 0, doneMinutes < expectedMinutes else { return .onPace }
        let deficit = Double(expectedMinutes - doneMinutes) / Double(goalMinutes)
        return deficit < 0.15 ? .nudge : deficit < 0.35 ? .firm : .harsh
    }
}

/// Expected progress grows linearly through the week.
func pace(goalMinutes: Int, doneMinutes: Int, now: Date, calendar: Calendar = .current) -> Pace {
    let start = weekStart(of: now, calendar: calendar)
    let fraction = min(1, max(0, now.timeIntervalSince(start) / (7 * 86_400)))
    return Pace(doneMinutes: doneMinutes, expectedMinutes: Int(Double(goalMinutes) * fraction), goalMinutes: goalMinutes)
}

/// Shortcuts blocking: bounce out of blocked apps during a session, or any time a goal is
/// "firm"-behind (deficit >= 15% of the week's goal). A nudge-level lag doesn't block.
/// A running pit stop or DM pass lets everything through.
func shouldBlock(inSession: Bool, paces: [Pace], onPass: Bool = false) -> Bool {
    !onPass && (inSession || paces.contains { $0.tone >= .firm })
}

// MARK: - Overtime

/// After a session's time is up the clock keeps running until any app opens. Pays in whole 5 min,
/// at most the session's own length (a phone left on the desk overnight doesn't build a bike).
func overtimeMinutes(from start: Date, to now: Date, cap: Int) -> Int {
    min(cap, Int(max(0, now.timeIntervalSince(start)) / 60) / 5 * 5)
}

// MARK: - Breaks

enum PassKind: String, Codable {
    case pitStop, dm
    var label: String { self == .pitStop ? "Pit stop" : "DM pass" }
}

/// Pit stops are rationed per calendar day; DM passes are not, they are only short.
func pitStopsLeft(perDay: Int, startsToday: [Date], now: Date, calendar: Calendar = .current) -> Int {
    max(0, perDay - startsToday.filter { calendar.isDate($0, inSameDayAs: now) }.count)
}

/// `inRow`: shown under the goal's own name and hours (Goals tab), so it leaves those out.
func paceMessage(category: String, pace p: Pace, inRow: Bool = false) -> String? {
    let done = hours(p.doneMinutes), goal = hours(p.goalMinutes), left = hours(max(0, p.goalMinutes - p.doneMinutes))
    let head = inRow ? "" : "\(category): \(done)/\(goal)\(p.tone == .nudge ? " this week" : ""). "
    switch p.tone {
    case .onPace: return nil
    case .nudge: return head + "A bit behind — one session tonight fixes it."
    case .firm: return head + "You're falling behind. \(left) left. Get in the pit lane."
    case .harsh: return head + "Screentime is a sin. \(left) owed. Stop scrolling and start a session."
    }
}

func hours(_ minutes: Int) -> String {
    let h = minutes / 60, m = minutes % 60
    return m == 0 ? "\(h)h" : h == 0 ? "\(m)m" : "\(h)h \(m)m"
}

// MARK: - Accountability partner

/// What the partner gets pinged about. Category, minutes and outcome only: never notes, apps or places.
enum PartnerEvent: Equatable {
    case crashed(category: String, minutes: Int)               // opened a blocked app three times
    case overstayed(category: String, minutes: Int, kind: String)  // not back 2 min after a break ran out
    case gaveUp(category: String, minutes: Int, after: Int)
    case behind(category: String, owedMinutes: Int)            // pace hit .harsh
    case bikeDone(String)
    case test
}

struct PartnerAlert: Codable, Equatable {
    var id: String          // dedupe key: one alert per crash / per category per week / per bike
    var title: String
    var body: String
    var tags: [String]      // ntfy emoji shortcodes
}

func partnerMessage(_ e: PartnerEvent) -> (title: String, body: String, tags: [String]) {
    switch e {
    case let .crashed(c, m): ("Crashed", "Crashed a \(m)-min \(c) session. Opened a blocked app three times.", ["boom"])
    case let .overstayed(c, m, k): ("Crashed", "Crashed a \(m)-min \(c) session. Stayed out past a \(k.lowercased()).", ["boom"])
    case let .gaveUp(c, m, a): ("Bailed", "Bailed on a \(m)-min \(c) session at \(a) min.", ["checkered_flag"])
    case let .behind(c, o): ("Way off pace", "\(hours(o)) behind on \(c) this week. Time to chase.", ["warning"])
    case let .bikeDone(b): ("Bike finished", "Finished a \(b). 🏁", ["trophy"])
    case .test: ("Test from Pit Lane", "If you can read this, the link works. 🏁", ["checkered_flag"])
    }
}

/// Queue an alert unless the same id is already queued or was already sent.
func enqueue(_ a: PartnerAlert, outbox: [PartnerAlert], sent: [String]) -> [PartnerAlert] {
    outbox.contains { $0.id == a.id } || sent.contains(a.id) ? outbox : outbox + [a]
}

/// One "way off pace" alert per category per week (the week key rolls over Monday 00:00).
func paceAlertID(category: UUID, now: Date, calendar: Calendar = .current) -> String {
    let d = calendar.dateComponents([.year, .month, .day], from: weekStart(of: now, calendar: calendar))
    return "pace-\(category.uuidString)-\(d.year!)-\(d.month!)-\(d.day!)"
}

// MARK: - Open limits ("N pit stops a day, M min each" per app, outside sessions)

struct IntentionPlan: Codable, Equatable {
    var opensPerDay: Int
    var minutesPerOpen: Int
    var days: Set<Int>          // Calendar weekdays: 1 = Sunday … 7 = Saturday
    static let everyDay: Set<Int> = Set(1...7)
}

struct Intention: Codable, Identifiable, Equatable {
    var id = UUID()
    var app: String             // as D typed it in the automation ("Instagram")
    var plan: IntentionPlan
    var since: Date             // days before this never count for the streak
    var next: IntentionPlan?    // a looser plan waits until nextFrom (tomorrow 00:00)
    var nextFrom: Date?
    var removeFrom: Date?       // deleting is loosening too: it waits until tomorrow

    var key: String { appKey(app) }
}

func appKey(_ app: String) -> String { app.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

/// Looser = more opens, longer opens, or any day switched off.
func isLooser(_ new: IntentionPlan, than old: IntentionPlan) -> Bool {
    new.opensPerDay > old.opensPerDay || new.minutesPerOpen > old.minutesPerOpen || !new.days.isSuperset(of: old.days)
}

/// The plan in force at `now`.
func effectivePlan(_ i: Intention, now: Date) -> IntentionPlan {
    if let n = i.next, let from = i.nextFrom, now >= from { return n }
    return i.plan
}

/// Tighter edits apply now. Looser ones wait for tomorrow, so the limit can't be raised to get one more open.
func edit(_ i: Intention, to new: IntentionPlan, now: Date, calendar: Calendar = .current) -> Intention {
    var i = i
    let current = effectivePlan(i, now: now)
    i.plan = current
    if isLooser(new, than: current) {
        i.next = new
        i.nextFrom = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
    } else {
        i.plan = new
        i.next = nil; i.nextFrom = nil
    }
    return i
}

/// The plan if the intention is live and switched on for `now`'s weekday, else nil.
func activePlan(_ i: Intention?, now: Date, calendar: Calendar = .current) -> IntentionPlan? {
    guard let i else { return nil }
    if let r = i.removeFrom, now >= r { return nil }
    let p = effectivePlan(i, now: now)
    return p.days.contains(calendar.component(.weekday, from: now)) ? p : nil
}

func opens(on day: Date, _ times: [Date], calendar: Calendar = .current) -> Int {
    times.filter { calendar.isDate($0, inSameDayAs: day) }.count
}

enum ShieldDecision: Equatable { case allow, ask(used: Int, cap: Int), block(cap: Int) }

/// Outside a session (sessions keep the warn-then-crash rule).
func shield(intention: Intention?, opensToday: Int, allowUntil: Date?, onPass: Bool, now: Date, calendar: Calendar = .current) -> ShieldDecision {
    if onPass { return .allow }
    if let u = allowUntil, now < u { return .allow }        // inside an "Open anyway" window: also stops the reopen loop
    guard let p = activePlan(intention, now: now, calendar: calendar) else { return .allow }
    return opensToday >= p.opensPerDay ? .block(cap: p.opensPerDay) : .ask(used: opensToday, cap: p.opensPerDay)
}

/// Consecutive switched-on days (today included if still under the cap) with opens ≤ cap. Computed, never stored, so it can't drift.
func intentionStreak(_ i: Intention, opens times: [Date], now: Date, calendar: Calendar = .current) -> Int {
    var streak = 0
    var day = calendar.startOfDay(for: now)
    let first = calendar.startOfDay(for: i.since)
    while day >= first {
        if let p = activePlan(i, now: day.addingTimeInterval(12 * 3600), calendar: calendar) {
            guard opens(on: day, times, calendar: calendar) <= p.opensPerDay else { break }
            streak += 1
        }
        guard let prev = calendar.date(byAdding: .day, value: -1, to: day) else { break }
        day = prev
    }
    return streak
}

/// URL schemes for "Open anyway". Unknown apps: D opens it by hand.
func appURL(_ app: String) -> URL? {
    let schemes = ["instagram": "instagram://app", "tiktok": "tiktok://", "youtube": "youtube://", "x": "twitter://",
                   "twitter": "twitter://", "facebook": "fb://", "snapchat": "snapchat://", "reddit": "reddit://"]
    return schemes[appKey(app)].flatMap(URL.init(string:))
}

// MARK: - Payout preview

/// What a session of `minutes` bolts on, shown before it starts: "+5 parts · Frame done, Engine 2/8".
func payoutPreview(garage g: Garage, minutes: Int) -> String {
    let total = g.buildMinutes + max(0, minutes)
    if total >= Garage.minutesPerBike {
        let over = total - Garage.minutesPerBike
        return "Finishes the \(g.bike.model)" + (over > 0 ? " + \(over) min on the next bike" : "")
    }
    let doneNow = g.partsDone, doneAfter = total / Garage.minutesPerPart, into = total % Garage.minutesPerPart
    let landing = BuildPoint(minutes: Double(total)).chapter
    guard doneAfter > doneNow else { return "\(minutes) min into \(landing.name) · \(into)/\(Garage.minutesPerPart)" }
    let finished = BikePart.allCases.filter { $0.end > doneNow && $0.end <= doneAfter }.map(\.name)
    var news = finished.isEmpty ? [] : [finished.joined(separator: ", ") + " done"]
    if doneAfter > landing.firstPart { news.append("\(landing.name) \(doneAfter - landing.firstPart)/\(landing.parts)") }
    let gained = doneAfter - doneNow
    return "+\(gained) part\(gained == 1 ? "" : "s") · " + news.joined(separator: ", ")
}

// MARK: - Daily quest (yesterday's lap · pit board · get on track) → +10 build minutes once a day

enum QuestTask: Int, CaseIterable, Codable { case lap = 1, board, track }
let questReward = 10, onTrackMinutes = 25

/// "2026-12-07" in local time. Zero-padded, so keys sort as strings.
func dayKey(_ d: Date, calendar: Calendar = .current) -> String {
    let c = calendar.dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}

/// A timed (not hand-logged) session of 25+ min finished today.
func onTrack(_ sessions: [SessionRecord], now: Date, calendar: Calendar = .current) -> Bool {
    sessions.contains { $0.outcome == .finished && $0.manual != true && $0.minutes >= onTrackMinutes && calendar.isDate($0.start, inSameDayAs: now) }
}

func questComplete(ticked: Set<Int>, onTrack: Bool) -> Bool {
    ticked.isSuperset(of: [QuestTask.lap.rawValue, QuestTask.board.rawValue]) && onTrack
}

/// Keeps the last 7 days' keys (today included) so the save doesn't grow forever.
func recentDays<V>(_ d: [String: V], now: Date, calendar: Calendar = .current) -> [String: V] {
    let oldest = dayKey(calendar.date(byAdding: .day, value: -6, to: now)!, calendar: calendar)
    return d.filter { $0.key >= oldest }
}

struct LapLine: Equatable { var name: String; var minutes: Int; var target: Int }

/// Yesterday per goal: minutes done against a seventh of the weekly goal.
func lapReport(categories: [FocusCategory], sessions: [SessionRecord], day: Date, calendar: Calendar = .current) -> (lines: [LapLine], crashes: Int) {
    let onDay = sessions.filter { calendar.isDate($0.start, inSameDayAs: day) }
    let lines = categories.map { c in
        LapLine(name: c.name, minutes: onDay.filter { $0.categoryID == c.id && $0.outcome == .finished }.reduce(0) { $0 + $1.minutes },
                target: c.weeklyGoalMinutes / 7)
    }
    return (lines, onDay.filter { $0.outcome == .crashed }.count)
}

/// Pit board: one line a day, picked by day of year.
let pitBoard = [
    "One percent faster every lap. Don't cut scrolling to zero on day one. Beat yesterday.",
    "Phone in another room. Lap times drop when the distraction isn't in the garage.",
    "First session is the hardest. Start with 25 minutes and let the engine warm up.",
    "Every scroll is a lap you didn't run. Count the laps instead.",
    "Racers review the data after every session. Write one line on what you got done.",
    "Bored? Good. Boredom is where the next idea comes from. Don't fill it with a feed.",
    "Plan tomorrow's first session tonight. Grid position is decided before the race.",
    "Notifications off during a session. The pit wall talks, the rider drives.",
    "Tired brain wants a feed. Take a pit stop and walk instead. Feet over thumbs.",
    "Hard task first, while the tyres are fresh.",
    "Missed a day? Don't chase it twice as hard. Just get back on track today.",
    "Small sessions add up. Six 30-minute laps build a whole bike.",
    "Put the scrolling apps off the first screen. Make them a pit lane away.",
    "If it takes under two minutes, do it now. Then get back in the session.",
    "Sleep is the best upgrade. No phone in bed, faster lap tomorrow.",
    "You don't need motivation, you need a start time. Pick one.",
    "Racers don't check messages mid-corner. Messages wait for the DM pass.",
    "The urge to open the app peaks and fades in about a minute. Ride it out.",
    "Clean desk, clean lap. Move the clutter before you start.",
    "Three focused hours beat eight distracted ones. Quality laps.",
    "Done is a podium. Perfect is a DNF.",
    "Water, light, air. Check the basics before blaming yourself for a slow lap.",
    "Write the one thing that matters today. Everything else is a backmarker.",
    "Scroll at the finish, never at the start. Earn it.",
    "Your streak is a habit, not a score. Protect it with a short session on bad days.",
    "Break the big task into parts. You build the frame before the bodywork.",
    "When you crash, say what happened in one line and go again. No sulking in the gravel.",
    "Mornings are qualifying. Get one session in before the phone gets you.",
    "Compare yourself to last week's lap, not someone else's highlight reel.",
    "The garage doesn't care how you feel. It cares if you showed up.",
]

func pitBoardLine(_ now: Date, calendar: Calendar = .current) -> String {
    pitBoard[(calendar.ordinality(of: .day, in: .year, for: now) ?? 1) % pitBoard.count]
}

// MARK: - Week strip

/// Finished minutes (timed + hand-logged) per day, Monday first. Days step by calendar, so DST weeks still have 7.
func dayTotals(_ sessions: [SessionRecord], week now: Date, calendar: Calendar = .current) -> [Int] {
    let start = weekStart(of: now, calendar: calendar)
    return (0..<7).map { i in
        let day = calendar.date(byAdding: .day, value: i, to: start)!
        return sessions.filter { $0.outcome == .finished && calendar.isDate($0.start, inSameDayAs: day) }.reduce(0) { $0 + $1.minutes }
    }
}

/// Best single day ever, in finished minutes.
func bestDay(_ sessions: [SessionRecord], calendar: Calendar = .current) -> Int {
    Dictionary(grouping: sessions.filter { $0.outcome == .finished }) { calendar.startOfDay(for: $0.start) }
        .values.map { $0.reduce(0) { $0 + $1.minutes } }.max() ?? 0
}

// MARK: - Scheduled sessions

/// A recurring session. No Screen Time API, so it's a reminder that opens a prefilled start sheet,
/// or a Shortcuts "Time of Day" automation running Start Focus Session.
struct Schedule: Codable, Identifiable, Equatable {
    var id = UUID()
    var emoji: String
    var name: String
    var hour: Int
    var minute: Int
    var minutes: Int
    var categoryID: UUID?       // nil = the first goal
    var weekdays: Set<Int>      // Calendar weekdays: 1 = Sunday … 7 = Saturday

    static let maxCount = 6     // iOS keeps 64 pending notifications; 6 × 7 days leaves room for the rest
    static let templates = [
        Schedule(emoji: "🌅", name: "Quali", hour: 6, minute: 0, minutes: 120, weekdays: [2, 3, 4, 5, 6]),
        Schedule(emoji: "📚", name: "School stint", hour: 16, minute: 0, minutes: 90, weekdays: [2, 3, 4, 5, 6]),
        Schedule(emoji: "🏋️", name: "Gym lap", hour: 7, minute: 30, minutes: 60, weekdays: [2, 4, 6]),
        Schedule(emoji: "🔒", name: "Night garage lock", hour: 22, minute: 0, minutes: 45, weekdays: IntentionPlan.everyDay),
        Schedule(emoji: "🏁", name: "Weekend race", hour: 12, minute: 30, minutes: 120, weekdays: [1, 7]),
    ]
}

/// One weekly repeating trigger per weekday.
func scheduleTriggers(_ s: Schedule) -> [DateComponents] {
    s.weekdays.sorted().map { DateComponents(hour: s.hour, minute: s.minute, weekday: $0) }
}
