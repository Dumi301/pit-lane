import Testing
import Foundation
@testable import PitLane

struct GarageTests {
    @Test func partsAccumulateAndBikeCompletes() {
        var g = Garage()
        g.finish(minutes: 100)              // 6 parts (all of Frame) + 10
        #expect(g.partsDone == 6 && g.point.chapter == .engine && g.chaptersDone == 1 && g.streak == 1)
        g.finish(minutes: 515)              // 615 → 1 bike (40 parts × 15) + 15 carry
        #expect(g.bikesBuilt == 1 && g.buildMinutes == 15 && g.streak == 2)
        #expect(g.bike == BikeModel.lineup[1] && g.point.chapter == .frame && g.partsDone == 1)
    }

    @Test func manualTimeBuildsButKeepsStreak() {
        var g = Garage(); g.finish(minutes: 30)
        g.add(minutes: 100)                 // 130 → 8 parts + 10
        #expect(g.partsDone == 8 && g.point.chapter == .engine && g.point.partInChapter == 3 && g.streak == 1)
        #expect(abs(g.partProgress - 10.0 / 15) < 1e-9)
    }

    @Test func lineupWrapsAround() {
        #expect(BikeModel.at(0).id == "r6" && BikeModel.at(6).id == "r6" && BikeModel.at(11).id == "brutale")
    }

    @Test func loseChapterGoesBackToTheChapterStart() {
        var g = Garage(); g.finish(minutes: 140)  // Frame done (90) + Engine parts 1-3 + 5
        g.crash(cost: .loseChapter)
        #expect(g.buildMinutes == 90 && g.streak == 0 && g.point.chapter == .engine)
        g.crash(cost: .loseChapter)                // already at Engine's start: nothing more to lose
        #expect(g.buildMinutes == 90)
        var early = Garage(buildMinutes: 40); early.crash(cost: .loseChapter)
        #expect(early.buildMinutes == 0)
    }

    @Test func chaptersSplitFortyPartsLikeTheModel() {
        #expect(BikePart.partCount == 40 && Garage.minutesPerBike == 600)
        #expect(BikePart.allCases.map(\.parts) == [6, 8, 6, 8, 4, 8])
        #expect(BikePart.of(part: 0) == .frame && BikePart.of(part: 5) == .frame && BikePart.of(part: 6) == .engine)
        #expect(BikePart.of(part: 39) == .bodywork && BikePart.of(part: 40) == nil && BikePart.of(part: -1) == nil)
        let p = BuildPoint(minutes: 6 * 15 + 2 * 15 + 7.5)    // Engine part 3, half done
        #expect(p.part == 8 && p.chapter == .engine && p.partInChapter == 3 && p.partMinutes == 7.5)
        #expect(abs(p.chapterFraction - 2.5 / 8) < 1e-9)
        #expect(BuildPoint(minutes: 9999).part == 39)          // a session past the bike's end stays on the last part
    }

    @Test func wreckScrapsBuildButKeepsFinishedBikes() {
        var g = Garage(); g.finish(minutes: Garage.minutesPerBike + 50)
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

    @Test func twoWarningShotsThenCrash() {
        #expect(violation(afterPrior: 0) == .warning)
        #expect(violation(afterPrior: 1) == .warning)
        #expect(violation(afterPrior: 2) == .crash)
    }

    @Test func overtimeRoundsDownToFiveAndCaps() {
        let s = Date(timeIntervalSince1970: 1_000_000)
        #expect(overtimeMinutes(from: s, to: s.addingTimeInterval(14 * 60), cap: 60) == 10)
        #expect(overtimeMinutes(from: s, to: s.addingTimeInterval(4 * 60 + 59), cap: 60) == 0)
        #expect(overtimeMinutes(from: s, to: s.addingTimeInterval(5 * 3600), cap: 60) == 60)
        #expect(overtimeMinutes(from: s, to: s.addingTimeInterval(-60), cap: 60) == 0)
    }

    @Test func endPingsSayOverAndKeepComing() {
        let end = Date(timeIntervalSince1970: 1_000_000)
        let p = endPings(end: end, title: breakOverTitle) { "\($0)" }
        #expect(p.count == overPingFollowUps + 1 && p.first?.0 == end && p[1].0 == end.addingTimeInterval(60) && p.last?.2 == "\(overPingFollowUps)")
        // The "Pit Lane Break Over" automation matches titles containing "over".
        #expect(breakOverTitle.contains("over") && windowOverTitle("Instagram").contains("over"))
    }

    @Test func overstayGraceIsTwoMinutes() {
        let end = Date(timeIntervalSince1970: 1_000_000)
        #expect(!overstayed(passEnd: end, now: end.addingTimeInterval(119)))
        #expect(overstayed(passEnd: end, now: end.addingTimeInterval(121)))
    }
}

@Test func hoursReadsLikeAClock() {
    #expect(hours(0) == "0h" && hours(45) == "45m" && hours(60) == "1h" && hours(90) == "1h 30m" && hours(600) == "10h")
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
    @Test func threeDMPassesASession() {
        let store = Store.shared
        store.start(minutes: 30, categoryID: store.state.categories[0].id, strict: false)
        guard let a = store.state.active else { Issue.record("no session"); return }
        for i in 0..<Pass.dmPerSession {
            let t = a.start.addingTimeInterval(Double(i) * 60)
            #expect(store.startPass(.dm, now: t))
            store.endPass(at: t.addingTimeInterval(30))
        }
        #expect(store.dmPassesLeft() == 0 && !store.startPass(.dm, now: a.start.addingTimeInterval(600)))   // 4th refused
        store.giveUp()
        #expect(store.dmPassesLeft() == nil)                                                                  // no cap outside a session
    }

    @Test func breakPausesSessionAndBlocksNothing() {
        let store = Store.shared
        let t0 = Date.now
        store.start(minutes: 30, categoryID: store.state.categories[0].id, strict: false)
        guard let a0 = store.state.active else { Issue.record("no session"); return }
        #expect(store.startPass(.dm, now: a0.start.addingTimeInterval(60)))
        let before = store.shots().count
        store.blockedAppOpened()                                    // on a pass: no warning, no crash
        #expect(store.shots().count == before)
        store.endPass(at: a0.start.addingTimeInterval(60 + 120))   // 2 min break
        #expect(abs(store.state.active!.end.timeIntervalSince(a0.end) - 120) < 0.001)
        store.giveUp()
        #expect(store.state.active == nil && store.state.pass == nil && t0 <= .now)
    }

    @Test func overtimeAddsToTheSessionUntilAnAppOpens() {
        let store = Store.shared
        store.endOvertime()
        store.start(minutes: 60, categoryID: store.state.categories[0].id, strict: false)
        guard let a = store.state.active else { Issue.record("no session"); return }
        store.tick(now: a.end.addingTimeInterval(14 * 60))
        #expect(store.state.active == nil && store.state.overtime != nil && store.lastEndedID == nil)
        #expect(store.focusUntil == a.end.addingTimeInterval(60 * 60))                // Focus stays on to the cap
        store.endOvertime(now: a.end.addingTimeInterval(14 * 60))
        #expect(store.focusUntil == nil)
        #expect(store.state.overtime == nil && store.state.sessions.first?.minutes == 70 && store.lastEndedID != nil)
        store.start(minutes: 30, categoryID: store.state.categories[0].id, strict: false)
        guard let b = store.state.active else { Issue.record("no session"); return }
        store.tick(now: b.end.addingTimeInterval(5 * 3600))
        store.tick(now: b.end.addingTimeInterval(5 * 3600))                          // past the cap: banks itself
        #expect(store.state.overtime == nil && store.state.sessions.first?.minutes == 60)
        store.lastEndedID = nil
    }

    @Test func thirdBlockedOpenCrashes() {
        let store = Store.shared
        store.start(minutes: 30, categoryID: store.state.categories[0].id, strict: false)
        let t = Date.now
        store.blockedAppOpened(now: t); store.blockedAppOpened(now: t.addingTimeInterval(60))
        #expect(store.shots(now: t.addingTimeInterval(60)).count == 2)
        store.blockedAppOpened(now: t.addingTimeInterval(120))
        #expect(store.state.active == nil && store.state.sessions.first?.outcome == .crashed)
    }

    @Test func shotsWearOffAfterTwentyMinutes() {
        let store = Store.shared
        store.start(minutes: 60, categoryID: store.state.categories[0].id, strict: false)
        let t = Date.now
        store.blockedAppOpened(now: t); store.blockedAppOpened(now: t.addingTimeInterval(5 * 60))
        store.blockedAppOpened(now: t.addingTimeInterval(55 * 60))       // both shots long gone: warning 1 again
        #expect(store.state.active != nil && store.shots(now: t.addingTimeInterval(55 * 60)).count == 1)
        store.giveUp()
    }

    @Test func backWithinGraceKeepsTheSessionOverstayCrashesIt() {
        let store = Store.shared
        for (late, survives) in [(60.0, true), (180.0, false)] {
            store.start(minutes: 30, categoryID: store.state.categories[0].id, strict: false)
            guard let a = store.state.active, store.startPass(.dm, now: a.start.addingTimeInterval(60)), let p = store.state.pass
            else { Issue.record("no session or pass"); return }
            store.tick(now: p.end.addingTimeInterval(late))
            #expect(store.state.pass == nil)
            #expect((store.state.active != nil) == survives)
            if survives { store.giveUp() } else { #expect(store.state.sessions.first?.outcome == .crashed) }
        }
    }

    @Test func manualLogCountsForTheWeek() {
        let store = Store.shared
        let id = store.state.categories[0].id
        let before = store.doneMinutesThisWeek(id)
        // Shared store: take the first free hour in the last 24 h, and count it only if it falls in this week.
        let end = (1...22).map { Date.now.addingTimeInterval(-Double($0) * 3600) }.first { store.logManual(minutes: 60, categoryID: id, endingAt: $0) }
        guard let end else { Issue.record("no free hour to log"); return }
        #expect(store.doneMinutesThisWeek(id) == before + (end.addingTimeInterval(-3600) >= weekStart(of: .now) ? 60 : 0))
        #expect(store.state.sessions.contains { $0.manual == true && $0.minutes == 60 })
        #expect(!store.logManual(minutes: 60, categoryID: id, endingAt: end))                      // same hour twice
        #expect(!store.logManual(minutes: 60, categoryID: id, endingAt: .now.addingTimeInterval(-24 * 3600)))  // too old
    }

    @Test func oldSavesStillDecode() throws {
        // v0.1 save: no pass/passes keys, no manual key on sessions.
        let json = #"{"categories":[{"id":"6F1C1B0E-8B1A-4C55-9C1E-2B8C1D1E1F10","name":"School","weeklyGoalMinutes":600}],"sessions":[{"id":"7F1C1B0E-8B1A-4C55-9C1E-2B8C1D1E1F10","start":0,"minutes":30,"categoryID":"6F1C1B0E-8B1A-4C55-9C1E-2B8C1D1E1F10","outcome":"finished","note":""}],"garage":{"buildMinutes":95,"bikesBuilt":0,"streak":3,"bestStreak":4},"settings":{"failCost":"loseLastPart","paceHour":19,"recapHour":20}}"#
        let s = try JSONDecoder().decode(AppState.self, from: Data(json.utf8))
        #expect(s.garage.partsDone == 6 && s.settings.failCost == .loseChapter && s.pass == nil && s.sessions[0].manual == nil)
        #expect(s.settings.partnerTopic == nil && s.settings.partnerAlerts == nil && s.partnerOutbox == nil && s.partnerSent == nil)
        #expect(s.intentions == nil && s.opens == nil && s.allowUntil == nil && s.pendingShield == nil)
        #expect(s.questDone == nil && s.schedules == nil && s.pledgedAt == nil && s.garage.repairKits == nil && s.garage.lastLostStreak == nil)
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

struct PartnerTests {
    @Test func messagesCarryCategoryAndMinutesOnly() {
        let crash = partnerMessage(.crashed(category: "School / BAC", minutes: 45))
        #expect(crash.body == "Crashed a 45-min School / BAC session. Opened a blocked app three times.")
        #expect(partnerMessage(.gaveUp(category: "Gym", minutes: 45, after: 12)).body == "Bailed on a 45-min Gym session at 12 min.")
        #expect(partnerMessage(.behind(category: "Work", owedMinutes: 360)).body.hasPrefix("6h behind on Work"))
    }

    @Test func outboxNeverQueuesTheSameIDTwice() {
        let a = PartnerAlert(id: "crash-1", title: "t", body: "b", tags: [])
        let once = enqueue(a, outbox: [], sent: [])
        #expect(enqueue(a, outbox: once, sent: []) == once)          // double tap / second crash call
        #expect(enqueue(a, outbox: [], sent: ["crash-1"]).isEmpty)   // already delivered
    }

    @Test func paceAlertOncePerWeekAcrossMondayRollover() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        let id = UUID()
        let mon = cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 9))!
        let sunLate = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 23, minute: 59))!
        let nextMon = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 0, minute: 1))!
        #expect(paceAlertID(category: id, now: mon, calendar: cal) == paceAlertID(category: id, now: sunLate, calendar: cal))
        #expect(paceAlertID(category: id, now: sunLate, calendar: cal) != paceAlertID(category: id, now: nextMon, calendar: cal))
        #expect(paceAlertID(category: id, now: mon, calendar: cal) != paceAlertID(category: UUID(), now: mon, calendar: cal))
    }
}

@MainActor
struct PartnerStoreTests {
    @Test func failedSendStaysQueuedAndSuccessClearsIt() async {
        let store = Store.shared
        var s = store.state.settings; s.partnerTopic = "pitlane-test"; store.updateSettings(s)
        var deliver = false, calls: [String] = []
        store.sender = { a, _ in calls.append(a.id); return deliver }
        defer { store.sender = { await Partner.send($0, topic: $1) }; var s = store.state.settings; s.partnerTopic = nil; store.updateSettings(s) }

        store.queuePartner("t-1", .test)
        store.queuePartner("t-1", .test)                                  // double tap: queued once
        await store.flushPartner()
        #expect(store.state.partnerOutbox?.filter { $0.id == "t-1" }.count == 1)   // offline: kept
        deliver = true
        await store.flushPartner()
        #expect(store.state.partnerOutbox?.contains { $0.id == "t-1" } == false)
        #expect(store.state.partnerSent?.contains("t-1") == true)
        let sends = calls.filter { $0 == "t-1" }.count
        store.queuePartner("t-1", .test)                                  // delivered ids never go again
        await store.flushPartner()
        #expect(calls.filter { $0 == "t-1" }.count == sends)

        store.start(minutes: 30, categoryID: store.state.categories[0].id, strict: false)
        store.giveUp()
        await store.flushPartner()
        #expect(store.state.partnerSent?.contains { $0.hasPrefix("crash-") } == true)  // bailing pinged the partner
    }
}

struct OpenLimitTests {
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Bucharest")!; return c }
    func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))! }
    // Dec 7 2026 is a Monday (weekday 2).
    var insta: Intention { Intention(app: "Instagram", plan: IntentionPlan(opensPerDay: 3, minutesPerOpen: 5, days: IntentionPlan.everyDay), since: at(1, 9)) }

    @Test func everyShieldBranch() {
        let now = at(7, 12)
        #expect(shield(intention: insta, opensToday: 0, allowUntil: nil, onPass: true, now: now, calendar: cal) == .allow)
        #expect(shield(intention: insta, opensToday: 3, allowUntil: now.addingTimeInterval(60), onPass: false, now: now, calendar: cal) == .allow)
        #expect(shield(intention: nil, opensToday: 9, allowUntil: nil, onPass: false, now: now, calendar: cal) == .allow)
        #expect(shield(intention: insta, opensToday: 2, allowUntil: nil, onPass: false, now: now, calendar: cal) == .ask(used: 2, cap: 3))
        #expect(shield(intention: insta, opensToday: 3, allowUntil: now.addingTimeInterval(-1), onPass: false, now: now, calendar: cal) == .block(cap: 3))
        var gone = insta; gone.removeFrom = at(7, 0)
        #expect(shield(intention: gone, opensToday: 3, allowUntil: nil, onPass: false, now: now, calendar: cal) == .allow)
    }

    @Test func dayOffAllowsEvenAfterYesterdaysCap() {
        var weekdays = insta; weekdays.plan.days = [2, 3, 4, 5, 6]
        #expect(shield(intention: weekdays, opensToday: 0, allowUntil: nil, onPass: false, now: at(6, 12), calendar: cal) == .allow)   // Sunday
        #expect(shield(intention: weekdays, opensToday: 0, allowUntil: nil, onPass: false, now: at(7, 12), calendar: cal) == .ask(used: 0, cap: 3))
    }

    @Test func midnightSplitsTheDays() {
        let times = [at(6, 23, 59), at(7, 0, 1)]
        #expect(opens(on: at(6, 12), times, calendar: cal) == 1 && opens(on: at(7, 12), times, calendar: cal) == 1)
    }

    @Test func appNamesMatchWhateverTheCase() {
        #expect(appKey(" instagram ") == insta.key && appURL("INSTAGRAM") != nil && appURL("Some Game") == nil)
    }

    @Test func looserWaitsForTomorrowTighterIsNow() {
        let now = at(7, 15)
        var more = insta.plan; more.opensPerDay = 10
        let loose = edit(insta, to: more, now: now, calendar: cal)
        #expect(effectivePlan(loose, now: now).opensPerDay == 3)
        #expect(effectivePlan(loose, now: at(7, 23, 59)).opensPerDay == 3 && effectivePlan(loose, now: at(8, 0, 0)).opensPerDay == 10)
        var dayOff = insta.plan; dayOff.days.remove(2)
        #expect(isLooser(dayOff, than: insta.plan))
        var fewer = insta.plan; fewer.opensPerDay = 1
        let tight = edit(loose, to: fewer, now: now, calendar: cal)      // tightening drops the pending looser plan
        #expect(effectivePlan(tight, now: now).opensPerDay == 1 && tight.next == nil)
    }

    @Test func streakBreaksOnADayOverTheCap() {
        // Under the cap Dec 1–4, over on Dec 5, under Dec 6–7.
        var times: [Date] = []
        for d in 1...7 { times += Array(repeating: at(d, 10), count: d == 5 ? 4 : 2) }
        #expect(intentionStreak(insta, opens: times, now: at(7, 20), calendar: cal) == 2)
        #expect(intentionStreak(insta, opens: times, now: at(4, 20), calendar: cal) == 4)   // never counts days before `since`
    }
}

@MainActor
struct OpenLimitStoreTests {
    @Test func shieldStayAndOpenAreIdempotentAndTheLoopIsClosed() {
        let store = Store.shared
        store.saveIntention(app: "LoopTestApp", plan: IntentionPlan(opensPerDay: 2, minutesPerOpen: 5, days: IntentionPlan.everyDay))
        guard store.state.active == nil, store.state.pass == nil else { return }   // another test's session: nothing to check here

        #expect(store.appOpened("looptestapp"))                // shield up
        let built = store.state.garage
        store.stayOnTrack(); store.stayOnTrack()                // double tap pays once
        var once = built; once.add(minutes: 1)
        #expect(store.state.garage == once && store.state.pendingShield == nil)

        #expect(store.appOpened("LoopTestApp"))
        #expect(store.openAnyway() != nil && store.openAnyway() == nil)      // double tap: one open
        #expect(store.state.opens?["looptestapp"]?.count == 1)
        #expect(!store.appOpened("LoopTestApp"))               // Pit Lane opening it fires the automation: allowed, not counted
        #expect(store.state.opens?["looptestapp"]?.count == 1 && store.state.pendingShield == nil)
    }
}

struct PayoutTests {
    @Test func previewNamesWhatBoltsOn() {
        let g = Garage(buildMinutes: 20)                    // Frame part 2, 5/15
        #expect(payoutPreview(garage: g, minutes: 5) == "5 min into Frame · 10/15")
        #expect(payoutPreview(garage: g, minutes: 10) == "+1 part · Frame 2/6")
        #expect(payoutPreview(garage: g, minutes: 70) == "+5 parts · Frame done")
        #expect(payoutPreview(garage: g, minutes: 100) == "+7 parts · Frame done, Engine 2/8")
        #expect(payoutPreview(garage: g, minutes: 300) == "+20 parts · Frame, Engine, Suspension done, Wheels 1/8")
    }

    @Test func previewCrossesIntoTheNextBike() {
        let g = Garage(buildMinutes: 590)                   // last part, 5/15 → needs 10
        #expect(payoutPreview(garage: g, minutes: 10) == "Finishes the YZF-R6")
        #expect(payoutPreview(garage: g, minutes: 45) == "Finishes the YZF-R6 + 35 min on the next bike")
        // The preview must agree with what finish() actually does.
        var after = g; after.finish(minutes: 45)
        #expect(after.bikesBuilt == 1 && after.buildMinutes == 35)
    }
}

struct QuestTests {
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Bucharest")!; return c }
    func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))! }

    @Test func needsAllThree() {
        #expect(!questComplete(ticked: [1, 2], onTrack: false))
        #expect(!questComplete(ticked: [1], onTrack: true))
        #expect(questComplete(ticked: [2, 1], onTrack: true))
    }

    @Test func onTrackIsATimedSessionTodayOf25Plus() {
        let id = UUID()
        let s = [SessionRecord(start: at(7, 9), minutes: 25, categoryID: id, outcome: .finished)]
        #expect(onTrack(s, now: at(7, 20), calendar: cal))
        #expect(!onTrack(s, now: at(8, 0, 1), calendar: cal))                                   // midnight: new day
        #expect(!onTrack([SessionRecord(start: at(7, 9), minutes: 60, categoryID: id, outcome: .finished, manual: true)], now: at(7, 20), calendar: cal))
        #expect(!onTrack([SessionRecord(start: at(7, 9), minutes: 20, categoryID: id, outcome: .finished)], now: at(7, 20), calendar: cal))
        #expect(!onTrack([SessionRecord(start: at(7, 9), minutes: 45, categoryID: id, outcome: .crashed)], now: at(7, 20), calendar: cal))
    }

    @Test func dayKeysSplitAtMidnightAndCleanupKeepsToday() {
        #expect(dayKey(at(6, 23, 59), calendar: cal) == "2026-12-06" && dayKey(at(7, 0, 1), calendar: cal) == "2026-12-07")
        let d = ["2026-11-30": 1, "2026-12-01": 2, "2026-12-07": 3]
        #expect(recentDays(d, now: at(7, 0, 1), calendar: cal) == ["2026-12-01": 2, "2026-12-07": 3])
    }

    @Test func lapReportCountsOnlyThatDay() {
        let c = FocusCategory(name: "School", weeklyGoalMinutes: 700)
        let s = [SessionRecord(start: at(6, 10), minutes: 50, categoryID: c.id, outcome: .finished),
                 SessionRecord(start: at(6, 23, 30), minutes: 20, categoryID: c.id, outcome: .crashed),
                 SessionRecord(start: at(7, 0, 5), minutes: 40, categoryID: c.id, outcome: .finished)]
        let r = lapReport(categories: [c], sessions: s, day: at(6, 12), calendar: cal)
        #expect(r.lines == [LapLine(name: "School", minutes: 50, target: 100)] && r.crashes == 1)
    }

    @Test func pitBoardHasAFreshLineEachDay() {
        #expect(pitBoard.count == 30 && pitBoardLine(at(6, 9), calendar: cal) != pitBoardLine(at(7, 9), calendar: cal))
    }
}

@MainActor
struct QuestStoreTests {
    @Test func paysOnceAndOnlyWhenAllThreeAreDone() {
        let store = Store.shared
        guard store.state.active == nil, !store.questPaidToday() else { return }
        let before = store.state.garage
        store.tickQuest(.lap); store.tickQuest(.lap); store.tickQuest(.board)
        if !onTrack(store.state.sessions, now: .now) { #expect(store.state.garage == before) }   // two of three: nothing yet
        store.start(minutes: 30, categoryID: store.state.categories[0].id, strict: false)
        store.tick(now: .now.addingTimeInterval(31 * 60))                                      // session finishes → quest complete
        #expect(store.questPaidToday())
        let paid = store.state.garage
        store.tickQuest(.board)
        store.start(minutes: 30, categoryID: store.state.categories[0].id, strict: false)
        store.tick(now: .now.addingTimeInterval(31 * 60))
        var expect = paid; expect.finish(minutes: 30)
        #expect(store.state.garage.buildMinutes == expect.buildMinutes)                        // no second +10
    }
}

struct WeekStripTests {
    @Test func totalsPerDayMondayFirstAcrossDST() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        func at(_ m: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: d, hour: h, minute: mi))! }
        let id = UUID()
        // Week of Mon Oct 19 – Sun Oct 25 2026; clocks go back on Sun Oct 25 (a 25 h day).
        let s = [SessionRecord(start: at(10, 19, 9), minutes: 50, categoryID: id, outcome: .finished),
                 SessionRecord(start: at(10, 19, 23, 59), minutes: 10, categoryID: id, outcome: .finished, manual: true),
                 SessionRecord(start: at(10, 20, 0, 1), minutes: 30, categoryID: id, outcome: .finished),
                 SessionRecord(start: at(10, 21, 10), minutes: 45, categoryID: id, outcome: .crashed),
                 SessionRecord(start: at(10, 25, 23, 30), minutes: 25, categoryID: id, outcome: .finished)]
        #expect(dayTotals(s, week: at(10, 22, 12), calendar: cal) == [60, 30, 0, 0, 0, 0, 25])
        #expect(bestDay(s, calendar: cal) == 60)
        #expect(bestDay([], calendar: cal) == 0)
    }
}

struct RepairKitTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func earnOnePerBikeUpToTwo() {
        var g = Garage()
        g.add(minutes: Garage.minutesPerBike)
        #expect(g.repairKits == 1)
        g.add(minutes: 3 * Garage.minutesPerBike)
        #expect(g.repairKits == 2 && g.bikesBuilt == 4)
    }

    @Test func kitGivesBackTheStreakNotTheBuildWithin24h() {
        var g = Garage(buildMinutes: 140, streak: 5, bestStreak: 5, repairKits: 1)
        g.crash(cost: .loseChapter, at: t0)
        #expect(g.streak == 0 && g.buildMinutes == 90 && g.repairable(now: t0) == 5)
        let first = g.useRepairKit(now: t0.addingTimeInterval(23 * 3600))
        #expect(first)
        #expect(g.streak == 5 && g.buildMinutes == 90 && g.repairKits == 0)
        let again = g.useRepairKit(now: t0.addingTimeInterval(23 * 3600))
        #expect(!again)      // never twice for one crash
    }

    @Test func kitExpiresAfter24hAndNeverGoesNegative() {
        var g = Garage(streak: 3, repairKits: 2)
        g.crash(cost: .wreckBuild, at: t0)
        #expect(g.repairable(now: t0.addingTimeInterval(24 * 3600)) == nil)
        var empty = Garage(streak: 3, repairKits: 0)
        empty.crash(cost: .wreckBuild, at: t0)
        let used = empty.useRepairKit(now: t0)
        #expect(!used && empty.repairKits == 0)
        var noStreak = Garage(repairKits: 1)
        noStreak.crash(cost: .wreckBuild, at: t0)
        #expect(noStreak.repairable(now: t0) == nil)
    }

    @Test func sessionsAfterTheCrashStack() {
        var g = Garage(streak: 4, repairKits: 1)
        g.crash(cost: .loseChapter, at: t0)
        g.finish(minutes: 30)                                                  // back on track before using the kit
        let repaired = g.useRepairKit(now: t0.addingTimeInterval(3600))
        #expect(repaired && g.streak == 5 && g.bestStreak == 5)
    }
}

struct ScheduleTests {
    @Test func oneWeeklyTriggerPerDay() {
        let s = Schedule(emoji: "🏁", name: "Race", hour: 12, minute: 30, minutes: 120, weekdays: [7, 1])
        #expect(scheduleTriggers(s) == [DateComponents(hour: 12, minute: 30, weekday: 1), DateComponents(hour: 12, minute: 30, weekday: 7)])
    }

    @Test func templatesFitTheStartSlider() {
        #expect(Schedule.templates.allSatisfy { (10...120).contains($0.minutes) && !$0.weekdays.isEmpty })
        // Pace 7 + recap 1 + every schedule on every day must stay under iOS's 64 pending notifications.
        #expect(8 + Schedule.maxCount * 7 < 64)
    }
}

@MainActor
struct ScheduleStoreTests {
    @Test func capsAtSixAndEditsInPlace() {
        let store = Store.shared
        for t in Schedule.templates + Schedule.templates { var n = t; n.id = UUID(); store.saveSchedule(n) }
        #expect(store.state.schedules?.count == Schedule.maxCount)
        var first = store.state.schedules![0]; first.minutes = 30
        store.saveSchedule(first)
        #expect(store.state.schedules?.count == Schedule.maxCount && store.state.schedules?[0].minutes == 30)
        store.deleteSchedules(store.state.schedules!.map(\.id))
        #expect(store.state.schedules?.isEmpty == true)
    }
}

@Test func clockChangedByHandIsCaughtDriftIsNot() {
    let t = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(clockSkew(anchorWall: t, anchorMono: 100, now: t.addingTimeInterval(600 + 7200), mono: 700) == 7200)   // clock +2 h
    #expect(clockSkew(anchorWall: t, anchorMono: 100, now: t.addingTimeInterval(600 - 3600), mono: 700) == -3600)  // clock -1 h
    #expect(clockSkew(anchorWall: t, anchorMono: 100, now: t.addingTimeInterval(630), mono: 700) == 0)             // NTP drift
    #expect(clockSkew(anchorWall: t, anchorMono: 100, now: t.addingTimeInterval(9000), mono: 5) == 0)              // rebooted
}

@Test func handLoggedTimeFitsInTheLastDayWithoutOverlap() {
    let now = Date(timeIntervalSince1970: 1_800_000_000), h: TimeInterval = 3600
    let timed = [now.addingTimeInterval(-3 * h)..<now.addingTimeInterval(-2 * h)]
    #expect(canLog(minutes: 60, end: now, taken: timed, now: now))
    #expect(canLog(minutes: 60, end: now.addingTimeInterval(-3 * h), taken: timed, now: now))           // touches, doesn't overlap
    #expect(!canLog(minutes: 90, end: now.addingTimeInterval(-h), taken: timed, now: now))              // overlaps the timed hour
    #expect(!canLog(minutes: 600, end: now.addingTimeInterval(-15 * h), taken: [], now: now))           // starts 25 h back
    #expect(!canLog(minutes: 60, end: now.addingTimeInterval(2 * h), taken: [], now: now))              // in the future
    #expect(!canLog(minutes: 0, end: now, taken: [], now: now))
}

@Test func paceMessageDropsTheHeadInARow() {
    let firm = Pace(doneMinutes: 0, expectedMinutes: 200, goalMinutes: 600)
    #expect(paceMessage(category: "School", pace: firm) == "School: 0h/10h. You're falling behind. 10h left. Get in the pit lane.")
    #expect(paceMessage(category: "School", pace: firm, inRow: true) == "You're falling behind. 10h left. Get in the pit lane.")
}
