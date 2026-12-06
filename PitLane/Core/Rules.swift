import Foundation

// Pure game rules. No UI, no storage — everything here is unit-tested in PitLaneTests.

enum BikePart: Int, CaseIterable, Codable {
    case frame, engine, wheels, fairings
    var name: String { ["Frame", "Engine", "Wheels", "Fairings"][rawValue] }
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

    /// Finished session: progress carries over into the next bike.
    mutating func finish(minutes: Int) {
        buildMinutes += max(0, minutes)
        bikesBuilt += buildMinutes / Self.minutesPerBike
        buildMinutes %= Self.minutesPerBike
        streak += 1
        bestStreak = max(bestStreak, streak)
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
func shouldBlock(inSession: Bool, paces: [Pace]) -> Bool {
    inSession || paces.contains { $0.tone >= .firm }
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
