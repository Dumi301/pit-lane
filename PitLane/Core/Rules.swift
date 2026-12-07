import Foundation

// Pure game rules. No UI, no storage — everything here is unit-tested in PitLaneTests.

/// Build order. Each part is one render stage (art/garage.py renders stage N = parts 1...N real).
enum BikePart: Int, CaseIterable, Codable {
    case frame, engine, suspension, wheels, exhaust, bodywork
    var name: String { ["Frame", "Engine", "Suspension", "Wheels", "Exhaust", "Bodywork"][rawValue] }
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
    case loseLastPart, wreckBuild
    var label: String { self == .loseLastPart ? "Lose last part" : "Wreck the whole build" }
}

enum Outcome: String, Codable { case finished, crashed }

struct Garage: Codable, Equatable {
    static let minutesPerPart = 30
    static let minutesPerBike = minutesPerPart * BikePart.allCases.count

    var buildMinutes = 0      // progress on the bike currently on the stand
    var bikesBuilt = 0
    var streak = 0            // consecutive finished sessions
    var bestStreak = 0

    var partsDone: Int { buildMinutes / Self.minutesPerPart }
    var nextPart: BikePart? { BikePart(rawValue: partsDone) }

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
        bikesBuilt += buildMinutes / Self.minutesPerBike
        buildMinutes %= Self.minutesPerBike
    }

    /// Crash: streak gone, and the build pays per the chosen fail cost.
    mutating func crash(cost: FailCost) {
        streak = 0
        switch cost {
        case .wreckBuild: buildMinutes = 0
        case .loseLastPart: buildMinutes = max(0, partsDone - 1) * Self.minutesPerPart
        }
    }
}

/// Grace rule: the first blocked-app open in a session only warns; any later one crashes.
enum Violation: Equatable { case warning, crash }
func violation(afterPrior count: Int) -> Violation { count == 0 ? .warning : .crash }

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

// MARK: - Breaks

enum PassKind: String, Codable {
    case pitStop, dm
    var label: String { self == .pitStop ? "Pit stop" : "DM pass" }
}

/// Pit stops are rationed per calendar day; DM passes are not, they are only short.
func pitStopsLeft(perDay: Int, startsToday: [Date], now: Date, calendar: Calendar = .current) -> Int {
    max(0, perDay - startsToday.filter { calendar.isDate($0, inSameDayAs: now) }.count)
}

func paceMessage(category: String, pace p: Pace) -> String? {
    let done = hours(p.doneMinutes), goal = hours(p.goalMinutes), left = hours(max(0, p.goalMinutes - p.doneMinutes))
    switch p.tone {
    case .onPace: return nil
    case .nudge: return "\(category): \(done)/\(goal) this week. A bit behind — one session tonight fixes it."
    case .firm: return "\(category): \(done)/\(goal). You're falling behind. \(left) left. Get in the pit lane."
    case .harsh: return "\(category): \(done)/\(goal). Screentime is a sin. \(left) owed. Stop scrolling and start a session."
    }
}

func hours(_ minutes: Int) -> String {
    minutes % 60 == 0 ? "\(minutes / 60)h" : String(format: "%.1fh", Double(minutes) / 60)
}

// MARK: - Accountability partner

/// What the partner gets pinged about. Category, minutes and outcome only: never notes, apps or places.
enum PartnerEvent: Equatable {
    case crashed(category: String, minutes: Int)               // opened a blocked app twice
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
    case let .crashed(c, m): ("Crashed", "Crashed a \(m)-min \(c) session. Opened a blocked app twice.", ["boom"])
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
