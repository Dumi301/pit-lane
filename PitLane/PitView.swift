import SwiftUI
import UIKit

struct PitView: View {
    @Environment(Store.self) private var store
    @State private var minutes = 45.0
    @State private var categoryID: UUID?
    @State private var strict = false
    @State private var confirmGiveUp = false
    @State private var note = ""
    @State private var logging = false
    @State private var exploded = false
    @State private var heroWidth: CGFloat = 390
    @State private var heroPull: CGFloat = 0          // extra height the user left the bike box at, via the tab
    @GestureState private var tabDrag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var bigDigits: CGFloat = 84

    var body: some View {
        let g = store.state.garage
        ZStack(alignment: .top) {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let a = store.state.active
                    // Live progress = banked minutes + this session so far (banked when the session finishes).
                    let now = BuildPoint(minutes: Double(g.buildMinutes) + live(ctx.date))
                    VStack(alignment: .leading, spacing: 18) {
                        hero(g, building: a == nil ? 0 : now.chapterFraction, chapter: now.chapter.rawValue,
                             minutes: Double(g.buildMinutes) + live(ctx.date))
                        stageStrip(now).padding(.horizontal)
                        Group {
                            if let a {
                                if let p = store.state.pass { onBreak(p, a, now: ctx.date) } else { running(a, now: ctx.date) }
                            } else if let p = store.state.pass {
                                breakOnly(p, now: ctx.date)
                            } else if let o = store.state.overtime {
                                overtime(o, now: ctx.date)
                            } else {
                                VStack(alignment: .leading, spacing: 28) {
                                    setup                       // Start stays first: one thumb, three seconds
                                    QuestCard()
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                    .onChange(of: ctx.date) { store.tick() }
                }
                paceBoard.padding(.horizontal)
            }
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .top)
        // Status bar backdrop: the hero sits below it, scrolled text must not run under the clock.
        Color.clear.frame(height: 0).background(Theme.carbon.ignoresSafeArea(edges: .top))
        }
        .background(Theme.carbon.ignoresSafeArea())
        .alert("Warning", isPresented: Binding(get: { store.warning != nil }, set: { if !$0 { store.warning = nil } })) {
            Button("Back to work") { store.warning = nil }
        } message: { Text(store.warning ?? "") }
        .sheet(isPresented: Binding(get: { store.lastEndedID != nil }, set: { if !$0 { store.lastEndedID = nil; note = "" } })) { noteSheet }
        .sheet(isPresented: $logging) { LogTimeSheet() }
    }

    /// Minutes of the running session so far (0 when none runs).
    private func live(_ now: Date) -> Double {
        store.state.active.map { min(Double($0.minutes), Double($0.minutes) - store.remaining($0, now: now) / 60) } ?? 0
    }

    /// 40 build steps over the bike's minutes, fraction included.
    private func steps(_ minutes: Double) -> Double {
            min(1, minutes / Double(Garage.minutesPerBike)) * Double(Bike3D.stepCount)
    }

    private var building3D: Bool { store.state.active != nil && store.state.pass == nil }

    // MARK: hero

    /// Tallest the bike box gets: 4:5, room for the whole exploded bike.
    private var heroMaxExtra: CGFloat { heroWidth * (5 / 4 - 10 / 16) }
    private var heroExtra: CGFloat {
        let pulled = min(max(heroPull + tabDrag, 0), heroMaxExtra)
        return exploded ? max(pulled, heroMaxExtra) : pulled
    }
    private var heroSpring: Animation { reduceMotion ? .smooth(duration: 0.3) : .spring(duration: 0.55, bounce: 0.18) }

    /// Pull-down tab under the bike: drag to set the box height, let go and it springs to short or tall; tap flips.
    private var heroTab: some View {
        let tall = heroPull > heroMaxExtra / 2
        return Capsule()
            .fill(.secondary)
            .frame(width: 40, height: 5)
            .frame(maxWidth: .infinity, minHeight: 28)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .updating($tabDrag) { v, s, _ in s = v.translation.height }
                    .onEnded { v in
                        let end = abs(v.translation.height) < 4 ? (tall ? 0 : heroMaxExtra)        // a tap flips it
                            : heroPull + v.predictedEndTranslation.height > heroMaxExtra / 2 ? heroMaxExtra : 0
                        heroPull += v.translation.height           // hand over from the live drag without a jump
                        withAnimation(heroSpring) { heroPull = end }
                    }
            )
            .sensoryFeedback(.impact(weight: .light), trigger: tall)
            .accessibilityElement()
            .accessibilityLabel("Bike view size")
            .accessibilityValue(tall ? "Tall" : "Short")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { withAnimation(heroSpring) { heroPull = tall ? 0 : heroMaxExtra } }
    }

    /// Streak + bike number sit in their own row under the status bar; the bike starts below it,
    /// so nothing is drawn under the clock or the Dynamic Island. Renders fade into carbon, so no seam.
    private func hero(_ g: Garage, building: Double, chapter: Int, minutes: Double) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            HStack(spacing: 14) {
                Label("\(g.streak)", systemImage: "flame.fill").accessibilityLabel("Streak \(g.streak)")
                Label("\(g.bikesBuilt + 1)", systemImage: "number").accessibilityLabel("Bike number \(g.bikesBuilt + 1)")
            }
            .font(Theme.readout(.subheadline, weight: .semibold))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal).padding(.top, 60)
            Group {
                if Bike3D.available(g.bike.id) {
                    let built = steps(minutes)
                    // Exploded, the box grows to its tallest in place so no part flies out of frame;
                    // the tab under it sets how tall it sits the rest of the time.
                    Bike3D(bike: g.bike.id, steps: built, building: building3D) { out in
                        withAnimation(heroSpring) { exploded = out }
                    }
                        .frame(maxWidth: .infinity)
                        .frame(height: heroWidth * 10 / 16 + heroExtra)
                        .sensoryFeedback(.impact(weight: .heavy), trigger: Int(built))
                        .accessibilityElement()
                        .accessibilityLabel("\(g.bike.make) \(g.bike.model), \(Int(built)) of \(Bike3D.stepCount) parts built. Touch to explode and turn it.")
                } else {
                    BikeRender(bike: g.bike, stage: chapter, building: building)
                }
            }
                .overlay(alignment: .bottom) {
                    // Keeps the name legible over the floor, clear of the wheels.
                    LinearGradient(colors: [.clear, Theme.carbon.opacity(0.6), Theme.carbon], startPoint: .init(x: 0.5, y: 0.72), endPoint: .bottom)
                        .allowsHitTesting(false)       // touches go through to the 3D bike
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(g.bike.make).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        Text(g.bike.model).font(Theme.display(.title)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal).padding(.bottom, 4)
                    .allowsHitTesting(false)
                }
            if Bike3D.available(g.bike.id) { heroTab }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { heroWidth = $0 }
    }

    /// 40 ticks in six chapter groups: done = red, current = filling, ahead = rail.
    private func stageStrip(_ p: BuildPoint) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(BikePart.allCases, id: \.self) { ch in
                    HStack(spacing: 2) {
                        ForEach(ch.firstPart..<ch.end, id: \.self) { n in
                            Bar(value: n < p.part ? 1 : n == p.part ? p.partMinutes / Double(Garage.minutesPerPart) : 0, height: 6)
                        }
                    }
                }
            }
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Chapter \(p.chapter.rawValue + 1) of \(BikePart.allCases.count)").font(.caption).foregroundStyle(.secondary)
                    Text("\(p.chapter.name) · part \(p.partInChapter) of \(p.chapter.parts)").font(.headline)
                }
                Spacer()
                Text("\(Int(p.partMinutes))/\(Garage.minutesPerPart) min").font(Theme.readout(.subheadline, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chapter \(p.chapter.rawValue + 1) of \(BikePart.allCases.count), \(p.chapter.name), part \(p.partInChapter) of \(p.chapter.parts), \(Int(p.partMinutes)) of \(Garage.minutesPerPart) minutes")
    }

    // MARK: idle

    private var setup: some View {
        VStack(alignment: .leading, spacing: 20) {
            Picker("Goal", selection: $categoryID) {
                ForEach(store.state.categories) { Text($0.name).tag(Optional($0.id)) }
            }
            .pickerStyle(.segmented)
            .onAppear { if categoryID == nil { categoryID = store.state.categories.first?.id }; applyPrefill() }
            .onChange(of: store.prefill) { applyPrefill() }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(Int(minutes))").font(.system(size: bigDigits, weight: .bold).monospacedDigit().width(.condensed))
                    .contentTransition(.numericText(value: minutes))
                    .animation(.snappy, value: minutes)
                Text("min").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Toggle(isOn: $strict) { Image(systemName: strict ? "lock.fill" : "lock.open") }
                    .toggleStyle(.button).buttonBorderShape(.circle)
                    .accessibilityLabel("Strict mode, no give up")
            }
            Slider(value: $minutes, in: 10...120, step: 5) { Text("Minutes") }
                .sensoryFeedback(.selection, trigger: minutes)
            Label(payoutPreview(garage: store.state.garage, minutes: Int(minutes)), systemImage: "wrench.and.screwdriver.fill")
                .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .animation(.snappy, value: minutes)

            Button {
                if let id = categoryID { store.start(minutes: Int(minutes), categoryID: id, strict: strict) }
            } label: {
                Label("Start", systemImage: "flag.checkered").font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .disabled(categoryID == nil)
            .sensoryFeedback(.start, trigger: store.state.active != nil)

            HStack(spacing: 10) {
                Button { logging = true } label: { Label("Log time", systemImage: "plus").frame(maxWidth: .infinity) }
                breakButtons
            }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large)
            .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    /// A tapped schedule reminder fills in the goal and minutes; D still presses Start.
    private func applyPrefill() {
        guard let s = store.prefill else { return }
        minutes = Double(min(120, max(10, s.minutes)))
        categoryID = s.categoryID.flatMap { id in store.state.categories.first { $0.id == id }?.id } ?? store.state.categories.first?.id
        store.prefill = nil
    }

    @ViewBuilder private var breakButtons: some View {
        let left = store.pitStopsLeft()
        Button { store.startPass(.pitStop) } label: {
            Label("Pit · \(left)", systemImage: "pause.circle").frame(maxWidth: .infinity)
        }
        .disabled(left == 0)
        .accessibilityLabel("Pit stop, \(left) left today")
        let dms = store.dmPassesLeft()
        Button { if store.startPass(.dm), store.state.settings.focusShortcut != true { openInstagramInbox() } } label: {   // with Focus on, the shortcut lands in the inbox
            Label(dms.map { "DMs · \($0)" } ?? "DMs", systemImage: "bubble.left").frame(maxWidth: .infinity)
        }
        .disabled(dms == 0)
        .accessibilityLabel("DM pass, 5 minutes" + (dms.map { ", \($0) left this session" } ?? ""))
    }

    // MARK: running

    private func running(_ a: ActiveSession, now: Date) -> some View {
        let left = store.remaining(a, now: now)
        return VStack(alignment: .leading, spacing: 16) {
            Text(clock(left)).font(.system(size: bigDigits * 1.15, weight: .bold).monospacedDigit().width(.condensed))
                .contentTransition(.numericText(countsDown: true))
                .animation(.snappy, value: Int(left))
                .accessibilityLabel("\(Int(left / 60)) minutes left")
            HStack {
                Text(store.category(a.categoryID)?.name ?? "").font(.headline)
                Spacer()
                if a.strict { Label("Strict", systemImage: "lock.fill").font(.subheadline).foregroundStyle(.secondary) }
            }
            Bar(value: 1 - left / (Double(a.minutes) * 60), height: 4)
            HStack(spacing: 10) {
                breakButtons
                if !a.strict {
                    Button(role: .destructive) { confirmGiveUp = true } label: { Label("Give up", systemImage: "xmark").frame(maxWidth: .infinity) }
                        .confirmationDialog("Crash this session? Streak resets and the build pays.", isPresented: $confirmGiveUp, titleVisibility: .visible) {
                            Button("Crash it", role: .destructive) { store.giveUp() }
                        }
                }
            }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large)
            .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    // MARK: overtime

    private func overtime(_ o: Overtime, now: Date) -> some View {
        let m = overtimeMinutes(from: o.start, to: now, cap: o.cap)
        return VStack(alignment: .leading, spacing: 16) {
            Label("Overtime", systemImage: "stopwatch.fill").font(.headline).foregroundStyle(.green)
            Text("+" + clock(now.timeIntervalSince(o.start)))
                .font(.system(size: bigDigits * 1.15, weight: .bold).monospacedDigit().width(.condensed))
                .foregroundStyle(.green)
                .contentTransition(.numericText())
            Text("+\(m) min banked · max \(o.cap) · opening any app stops it").font(.headline).foregroundStyle(.secondary)
            Button { store.endOvertime() } label: {
                Label("Bank it", systemImage: "flag.checkered").font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        }
    }

    // MARK: on a break

    private func onBreak(_ p: Pass, _ a: ActiveSession, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            breakClock(p, now: now)
            Text("Session paused · \(clock(store.remaining(a, now: now))) left").font(.headline).foregroundStyle(.secondary)
            backToWork
        }
    }

    private func breakOnly(_ p: Pass, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            breakClock(p, now: now)
            Text("Blocking is off until the break ends.").font(.headline).foregroundStyle(.secondary)
            backToWork
        }
    }

    private func breakClock(_ p: Pass, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(p.kind.label, systemImage: p.kind == .dm ? "bubble.left.fill" : "pause.circle.fill")
                .font(.headline).foregroundStyle(Theme.amber)
            Text(clock(max(0, p.end.timeIntervalSince(now))))
                .font(.system(size: bigDigits * 1.15, weight: .bold).monospacedDigit().width(.condensed))
                .foregroundStyle(Theme.amber)
                .contentTransition(.numericText(countsDown: true))
        }
    }

    private var backToWork: some View {
        Button { store.endPass() } label: {
            Label("Back to work", systemImage: "flag.checkered").font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 10)
        }
        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
    }

    // MARK: this week

    /// Mon–Sun pills: filled = finished time that day, ring = today.
    private var weekStrip: some View {
        let cal = Calendar.current, now = Date.now
        let totals = dayTotals(store.state.sessions, week: now)
        let todayIndex = cal.dateComponents([.day], from: weekStart(of: now), to: cal.startOfDay(for: now)).day ?? 0
        let best = bestDay(store.state.sessions)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let day = cal.date(byAdding: .day, value: i, to: weekStart(of: now))!
                    VStack(spacing: 4) {
                        Text(day.formatted(.dateTime.weekday(.narrow))).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        Circle()
                            .fill(totals[i] > 0 ? Theme.red : .clear)
                            .overlay(Circle().strokeBorder(i == todayIndex ? Color.white : Theme.rail, lineWidth: i == todayIndex ? 2 : 1.5))
                            .frame(width: 26, height: 26)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))), \(totals[i] > 0 ? hours(totals[i]) : "nothing")")
                }
            }
            Text("Today \(hours(totals[min(6, max(0, todayIndex))])) · best day \(best > 0 ? hours(best) : "not set yet")")
                .font(Theme.readout(.subheadline, weight: .medium)).foregroundStyle(.secondary)
        }
    }

    private var paceBoard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("This week").font(Theme.display(.headline))
            weekStrip
            ForEach(store.state.categories) { c in
                let done = store.doneMinutesThisWeek(c.id)
                let p = pace(goalMinutes: c.weeklyGoalMinutes, doneMinutes: done, now: .now)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(c.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(hours(done)) / \(hours(c.weeklyGoalMinutes))").font(Theme.readout(.subheadline, weight: .semibold))
                    }
                    Bar(value: Double(done) / Double(max(1, c.weeklyGoalMinutes)), color: Theme.toneColor(p.tone))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: after a session

    private var noteSheet: some View {
        let rec = store.state.sessions.first { $0.id == store.lastEndedID }
        let ok = rec?.outcome == .finished
        return NavigationStack {
            Form {
                Section {
                    Label(ok ? "Finished. Part bolted on." : "Crashed. Streak reset.", systemImage: ok ? "checkmark.seal.fill" : "xmark.octagon.fill")
                        .font(.title3.bold()).foregroundStyle(ok ? .green : Theme.red)
                }
                Section("What did you get done?") { TextField("One line", text: $note) }
                if !ok, let n = store.state.garage.repairable(now: .now) {
                    Section {
                        Button("Use repair kit: keep streak \(n)", systemImage: "wrench.adjustable.fill") { store.useRepairKit() }
                    } footer: {
                        Text("\(store.state.garage.repairKits ?? 0) kit\((store.state.garage.repairKits ?? 0) == 1 ? "" : "s") in the box. Saves the streak, not the lost build. Good for 24 h.")
                    }
                }
                if !ok, let rec, let name = store.state.settings.partnerName {
                    // Fallback for a partner without ntfy: D sends it by hand, with any messenger.
                    ShareLink("Own up to \(name)", item: "Crashed a \(rec.minutes)-min \(store.category(rec.categoryID)?.name ?? "focus") session. Back on track next one.")
                }
            }
            .toolbar {
                Button("Save") {
                    if let id = store.lastEndedID { store.setNote(note, for: id) }
                    note = ""; store.lastEndedID = nil
                }
            }
        }
        .presentationDetents([.medium])
        .sensoryFeedback(ok ? .success : .error, trigger: store.lastEndedID)
    }

    private func clock(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.up)); return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
    }

    private func openInstagramInbox() {
        let inbox = URL(string: "instagram://direct-inbox")!, app = URL(string: "instagram://app")!
        UIApplication.shared.open(inbox) { ok in if !ok { UIApplication.shared.open(app) } }
    }
}

// MARK: - Daily quest

struct QuestCard: View {
    @Environment(Store.self) private var store
    @State private var sheet: QuestTask?

    var body: some View {
        let ticked = store.questTicked()
        let track = onTrack(store.state.sessions, now: .now)
        let done = ticked.count + (track ? 1 : 0)
        let paid = store.questPaidToday()
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Daily quest").font(Theme.display(.headline))
                Spacer()
                Text(paid ? "+\(questReward) min bolted on" : "\(done)/3 · +\(questReward) min").font(Theme.readout(.subheadline, weight: .semibold))
                    .foregroundStyle(paid ? .green : .secondary)
            }
            Bar(value: Double(done) / 3, color: paid ? .green : Theme.red, height: 4)
            row("Yesterday's lap", "How the last day went", done: ticked.contains(QuestTask.lap.rawValue)) { sheet = .lap }
            row("Pit board", "Today's line from the crew", done: ticked.contains(QuestTask.board.rawValue)) { sheet = .board }
            row("Get on track", "Finish a \(onTrackMinutes)+ min session", done: track, action: nil)
        }
        .sheet(item: $sheet, onDismiss: nil) { t in
            NavigationStack { t == .lap ? AnyView(lapSheet) : AnyView(boardSheet) }
                .presentationDetents([.medium])
                .onDisappear { store.tickQuest(t) }         // done when the sheet is dismissed
        }
    }

    private func row(_ title: String, _ sub: String, done: Bool, action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(done ? .green : .secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.weight(.semibold)).strikethrough(done)
                    Text(sub).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if action != nil, !done { Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .accessibilityValue(done ? "done" : "not done")
    }

    private var lapSheet: some View {
        let y = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        let r = lapReport(categories: store.state.categories, sessions: store.state.sessions, day: y)
        let opened = (store.state.opens ?? [:]).values.reduce(0) { $0 + opens(on: y, $1) }
        return List {
            Section {
                ForEach(r.lines, id: \.name) { l in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(l.name).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(hours(l.minutes)) / \(hours(l.target))").font(Theme.readout(.subheadline))
                        }
                        Bar(value: Double(l.minutes) / Double(max(1, l.target)), color: l.minutes >= l.target ? .green : Theme.red)
                    }
                }
            } footer: { Text("Target is a seventh of each weekly goal.") }
            Section {
                LabeledContent("Crashes", value: "\(r.crashes)")
                LabeledContent("Open-limit stops used", value: "\(opened)")
            }
        }
        .navigationTitle("Yesterday's lap")
    }

    private var boardSheet: some View {
        Text(pitBoardLine(.now))
            .font(Theme.display(.title2)).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(24)
            .navigationTitle("Pit board")
    }
}

extension QuestTask: Identifiable { var id: Int { rawValue } }
