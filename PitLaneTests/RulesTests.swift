import Testing
import Foundation
@testable import PitLane

struct GarageTests {
    @Test func partsAccumulateAndBikeCompletes() {
        var g = Garage()
        g.finish(minutes: 45)
        #expect(g.partsDone == 1 && g.nextPart == .engine && g.streak == 1)
        g.finish(minutes: 90)               // 135 → 1 bike + 15 carry
        #expect(g.bikesBuilt == 1 && g.buildMinutes == 15 && g.streak == 2)
    }

    @Test func loseLastPartDropsOnePartAndPartial() {
        var g = Garage(); g.finish(minutes: 75)   // 2 parts + 15
        g.crash(cost: .loseLastPart)
        #expect(g.buildMinutes == 30 && g.streak == 0)
        g.crash(cost: .loseLastPart); g.crash(cost: .loseLastPart)
        #expect(g.buildMinutes == 0)               // never negative
    }

    @Test func wreckScrapsBuildButKeepsFinishedBikes() {
        var g = Garage(); g.finish(minutes: 130)
        g.crash(cost: .wreckBuild)
        #expect(g.buildMinutes == 0 && g.bikesBuilt == 1 && g.bestStreak == 1)
    }

    @Test func blocksInSessionOrWhenFirmBehind() {
        let onPace = Pace(doneMinutes: 300, expectedMinutes: 300, goalMinutes: 600)
        let nudge = Pace(doneMinutes: 250, expectedMinutes: 300, goalMinutes: 600)   // 8% behind
        let firm = Pace(doneMinutes: 150, expectedMinutes: 300, goalMinutes: 600)    // 25% behind
        #expect(!shouldBlock(inSession: false, paces: [onPace, nudge]))
        #expect(shouldBlock(inSession: false, paces: [onPace, firm]))
        #expect(shouldBlock(inSession: true, paces: [onPace]))
    }

    @Test func graceWarnsOnceThenCrashes() {
        #expect(violation(afterPrior: 0) == .warning)
        #expect(violation(afterPrior: 1) == .crash)
    }
}

struct PaceTests {
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Bucharest")!; return c }
    func date(_ s: String) -> Date { let f = ISO8601DateFormatter(); f.timeZone = cal.timeZone; f.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime]; return f.date(from: s)! }

    @Test func weekStartsMonday() {
        #expect(weekStart(of: date("2026-12-06T15:00:00"), calendar: cal) == date("2026-11-30T00:00:00"))
    }

    @Test func toneEscalatesWithDeficit() {
        let thursday = date("2026-12-03T12:00:00")     // 3.5 days in → expect half the goal
        let goal = 600
        #expect(pace(goalMinutes: goal, doneMinutes: 300, now: thursday, calendar: cal).tone == .onPace)
        #expect(pace(goalMinutes: goal, doneMinutes: 220, now: thursday, calendar: cal).tone == .nudge)
        #expect(pace(goalMinutes: goal, doneMinutes: 120, now: thursday, calendar: cal).tone == .firm)
        #expect(pace(goalMinutes: goal, doneMinutes: 30, now: thursday, calendar: cal).tone == .harsh)
        // Monday evening with nothing done is only a nudge.
        #expect(pace(goalMinutes: goal, doneMinutes: 0, now: date("2026-11-30T19:00:00"), calendar: cal).tone == .nudge)
        #expect(paceMessage(category: "School", pace: pace(goalMinutes: goal, doneMinutes: 300, now: thursday, calendar: cal)) == nil)
    }
}

struct ReminderTests {
    @Test func recapAndPaceUseThisWeekOnly() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        var s = AppState()
        let school = s.categories[0].id
        let thu = cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 19))!
        let lastWeek = cal.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 10))!
        s.sessions = [SessionRecord(start: lastWeek, minutes: 600, categoryID: school, outcome: .finished),
                      SessionRecord(start: thu.addingTimeInterval(-3600), minutes: 60, categoryID: school, outcome: .crashed)]
        #expect(Reminders.done(s, school, weekOf: thu, cal) == 0)          // last week + crashed don't count
        #expect(Reminders.paceBody(s, at: thu, calendar: cal)?.hasPrefix("School / BAC") == true)  // worst category named
        #expect(Reminders.recapBody(s, now: thu, calendar: cal).contains("✗ School / BAC 0h/10h"))
    }
}
