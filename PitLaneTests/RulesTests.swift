import Testing
import Foundation
@testable import PitLane

struct GarageTests {
    @Test func partsAccumulateAndBikeCompletes() {
        var g = Garage()
        g.finish(minutes: 45)
        #expect(g.partsDone == 1 && g.nextPart == .engine && g.streak == 1)
        g.finish(minutes: 150)              // 195 → 1 bike (6 parts × 30) + 15 carry
        #expect(g.bikesBuilt == 1 && g.buildMinutes == 15 && g.streak == 2)
        #expect(g.bike == BikeModel.lineup[1] && g.nextPart == .frame)
    }

    @Test func manualTimeBuildsButKeepsStreak() {
        var g = Garage(); g.finish(minutes: 30)
        g.add(minutes: 100)                 // 130 → 4 parts + 10
        #expect(g.partsDone == 4 && g.nextPart == .exhaust && g.streak == 1)
        #expect(abs(g.partProgress - 10.0 / 30) < 1e-9)
    }

    @Test func lineupWrapsAround() {
        #expect(BikeModel.at(0).id == "r6" && BikeModel.at(6).id == "r6" && BikeModel.at(11).id == "brutale")
    }

    @Test func loseLastPartDropsOnePartAndPartial() {
        var g = Garage(); g.finish(minutes: 75)   // 2 parts + 15
        g.crash(cost: .loseLastPart)
        #expect(g.buildMinutes == 30 && g.streak == 0)
        g.crash(cost: .loseLastPart); g.crash(cost: .loseLastPart)
        #expect(g.buildMinutes == 0)               // never negative
    }

    @Test func wreckScrapsBuildButKeepsFinishedBikes() {
        var g = Garage(); g.finish(minutes: 200)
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
        #expect(!shouldBlock(inSession: true, paces: [firm], onPass: true))   // a break lets everything through
    }

    @Test func pitStopsRationedPerDay() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 21))!
        let today = [now.addingTimeInterval(-3600), now.addingTimeInterval(-7200)]
        let yesterday = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 23))!
        #expect(pitStopsLeft(perDay: 3, startsToday: today + [yesterday], now: now, calendar: cal) == 1)
        #expect(pitStopsLeft(perDay: 3, startsToday: today + today, now: now, calendar: cal) == 0)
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

@MainActor
struct StoreBreakTests {
    @Test func breakPausesSessionAndBlocksNothing() {
        let store = Store.shared
        let t0 = Date.now
        store.start(minutes: 30, categoryID: store.state.categories[0].id, strict: false)
        guard let a0 = store.state.active else { Issue.record("no session"); return }
        #expect(store.startPass(.dm, now: a0.start.addingTimeInterval(60)))
        let before = store.state.active!.violations
        store.blockedAppOpened()                                    // on a pass: no warning, no crash
        #expect(store.state.active?.violations == before)
        store.endPass(at: a0.start.addingTimeInterval(60 + 120))   // 2 min break
        #expect(abs(store.state.active!.end.timeIntervalSince(a0.end) - 120) < 0.001)
        store.giveUp()
        #expect(store.state.active == nil && store.state.pass == nil && t0 <= .now)
    }

    @Test func manualLogCountsForTheWeek() {
        let store = Store.shared
        let id = store.state.categories[0].id
        let before = store.doneMinutesThisWeek(id)
        store.logManual(minutes: 60, categoryID: id)
        #expect(store.doneMinutesThisWeek(id) == before + 60)
        #expect(store.state.sessions.contains { $0.manual == true && $0.minutes == 60 })
    }

    @Test func oldSavesStillDecode() throws {
        // v0.1 save: no pass/passes keys, no manual key on sessions.
        let json = #"{"categories":[{"id":"6F1C1B0E-8B1A-4C55-9C1E-2B8C1D1E1F10","name":"School","weeklyGoalMinutes":600}],"sessions":[{"id":"7F1C1B0E-8B1A-4C55-9C1E-2B8C1D1E1F10","start":0,"minutes":30,"categoryID":"6F1C1B0E-8B1A-4C55-9C1E-2B8C1D1E1F10","outcome":"finished","note":""}],"garage":{"buildMinutes":95,"bikesBuilt":0,"streak":3,"bestStreak":4},"settings":{"failCost":"loseLastPart","paceHour":19,"recapHour":20}}"#
        let s = try JSONDecoder().decode(AppState.self, from: Data(json.utf8))
        #expect(s.garage.partsDone == 3 && s.pass == nil && s.sessions[0].manual == nil)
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
