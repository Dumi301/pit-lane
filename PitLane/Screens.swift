import SwiftUI
import UIKit

// MARK: - Garage

struct GarageView: View {
    @Environment(Store.self) private var store
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        let g = store.state.garage
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 10) {
                        BikeRender(bike: g.bike, stage: g.chaptersDone)
                            .clipShape(.rect(cornerRadius: 14))
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(g.bike.make) \(g.bike.model)").font(.headline)
                            Spacer()
                            Text("\(g.partsDone)/\(BikePart.partCount) parts").font(Theme.readout(.subheadline, weight: .semibold)).foregroundStyle(.secondary)
                        }
                    }

                    VStack(spacing: 0) {
                        stat("Bikes built", "\(g.bikesBuilt)")
                        stat("Streak", "\(g.streak)")
                        stat("Best streak", "\(g.bestStreak)")
                        stat("Repair kits", "\(g.repairKits ?? 0) of \(Garage.maxKits)")
                        stat("Hours on the clock", hours(store.state.sessions.filter { $0.outcome == .finished }.reduce(0) { $0 + $1.minutes }))
                    }

                    if g.bikesBuilt > 0 {
                        section("Built") {
                            LazyVGrid(columns: columns, spacing: 16) {
                                ForEach((0..<g.bikesBuilt).reversed(), id: \.self) { i in
                                    tile(BikeModel.at(i), stage: 6, number: i + 1)
                                }
                            }
                        }
                    }

                    section("Up next") {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(1..<BikeModel.lineup.count, id: \.self) { k in
                                tile(BikeModel.at(g.bikesBuilt + k), stage: 0, number: g.bikesBuilt + k + 1).opacity(0.75)
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Theme.carbon.ignoresSafeArea())
            .navigationTitle("Garage")
        }
    }

    private func stat(_ name: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(name).foregroundStyle(.secondary)
                Spacer()
                Text(value).font(Theme.readout(.title3))
            }
            .padding(.vertical, 10)
            Rectangle().fill(Theme.rail).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(Theme.display(.headline))
            content()
        }
    }

    private func tile(_ bike: BikeModel, stage: Int, number: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            BikeRender(bike: bike, stage: stage).clipShape(.rect(cornerRadius: 10))
            HStack(alignment: .firstTextBaseline) {
                Text(bike.model).font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 4)
                Text("#\(number)").font(Theme.readout(.caption)).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Goals

struct GoalsView: View {
    @Environment(Store.self) private var store
    @State private var editing: FocusCategory?
    var body: some View {
        NavigationStack {
            List {
                ForEach(store.state.categories) { c in
                    let done = store.doneMinutesThisWeek(c.id)
                    let p = pace(goalMinutes: c.weeklyGoalMinutes, doneMinutes: done, now: .now)
                    Button { editing = c } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(c.name).font(.headline)
                                Spacer()
                                Text("\(hours(done)) / \(hours(c.weeklyGoalMinutes))").font(Theme.readout(.title3))
                            }
                            Bar(value: Double(done) / Double(max(1, c.weeklyGoalMinutes)), color: Theme.toneColor(p.tone), height: 6)
                            if let msg = paceMessage(category: c.name, pace: p, inRow: true) {
                                Text(msg).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { store.deleteCategories(at: $0) }
                IntentionsSection()
                SchedulesSection()
            }
            .scrollContentBackground(.hidden)
            .background(Theme.carbon.ignoresSafeArea())
            .navigationTitle("Weekly goals")
            .toolbar { Button("Add goal", systemImage: "plus") { editing = FocusCategory(name: "", weeklyGoalMinutes: 5 * 60) } }
            .sheet(item: $editing) { CategoryEditor(category: $0) }
        }
    }
}

struct CategoryEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var category: FocusCategory
    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $category.name)
                Stepper("Weekly goal: \(hours(category.weeklyGoalMinutes))", value: $category.weeklyGoalMinutes, in: 30...(60 * 60), step: 30)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { store.update(category); dismiss() }.disabled(category.name.isEmpty) }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Log

struct LogView: View {
    @Environment(Store.self) private var store
    @State private var logging = false
    var body: some View {
        let weekAgo = Date.now.addingTimeInterval(-7 * 86_400)
        let breaks = (store.state.passes ?? []).filter { $0.start > weekAgo }.reversed()
        NavigationStack {
            List {
                Section {
                    ForEach(store.state.sessions) { s in row(s) }
                }
                if !breaks.isEmpty {
                    Section("Breaks, last 7 days") {
                        ForEach(Array(breaks.enumerated()), id: \.offset) { _, p in
                            HStack {
                                Label(p.kind.label, systemImage: p.kind == .dm ? "bubble.left" : "pause.circle").foregroundStyle(Theme.amber)
                                Spacer()
                                Text("\(Int(p.end.timeIntervalSince(p.start) / 60)) min · \(p.start.formatted(.dateTime.weekday(.abbreviated).hour().minute()))")
                                    .font(Theme.readout(.subheadline, weight: .regular)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.carbon.ignoresSafeArea())
            .overlay {
                if store.state.sessions.isEmpty {
                    ContentUnavailableView {
                        Label("No sessions yet", systemImage: "flag.checkered")
                    } description: {
                        Text("Finish a session, or log time you did away from the timer.")
                    } actions: {
                        Button("Log time") { logging = true }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Log")
            .toolbar { Button("Log time", systemImage: "plus") { logging = true } }
            .sheet(isPresented: $logging) { LogTimeSheet() }
        }
    }

    private func row(_ s: SessionRecord) -> some View {
        let ok = s.outcome == .finished
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: s.manual == true ? "pencil.circle.fill" : ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .foregroundStyle(s.manual == true ? .secondary : ok ? Color.green : Theme.red)
                Text(store.category(s.categoryID)?.name ?? "Deleted goal").font(.headline)
                Spacer()
                Text("\(s.minutes) min").font(Theme.readout(.body))
            }
            if !s.note.isEmpty { Text(s.note) }
            Text((s.manual == true ? "Logged by hand · " : "") + s.start.formatted(date: .abbreviated, time: .shortened))
                .font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Time done away from the timer: counts for goals and the build, not the streak.
struct LogTimeSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var categoryID: UUID?
    @State private var minutes = 60
    @State private var end = Date.now
    @State private var note = ""
    @State private var refused = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("Goal", selection: $categoryID) {
                    ForEach(store.state.categories) { Text($0.name).tag(Optional($0.id)) }
                }
                Stepper(value: $minutes, in: 5...600, step: 5) {
                    HStack {
                        Text("Time")
                        Spacer()
                        Text(minutes >= 60 ? "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m" : "\(minutes)m").font(Theme.readout(.body))
                    }
                }
                DatePicker("Finished", selection: $end, in: Date.now.addingTimeInterval(-24 * 3600)...Date.now)
                TextField("What did you do?", text: $note)
                if refused {
                    Text("That overlaps time already logged or timed, or reaches back more than 24 h.").foregroundStyle(Theme.red)
                }
                Section {
                    Text("Counts toward your weekly goal and the bike. The streak only counts timed sessions.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Log time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log") {
                        guard let id = categoryID else { return }
                        if store.logManual(minutes: minutes, categoryID: id, endingAt: end, note: note) { dismiss() } else { refused = true }
                    }
                    .disabled(categoryID == nil)
                }
            }
            .onAppear { if categoryID == nil { categoryID = store.state.categories.first?.id } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Settings

struct SettingsView: View {
    @Environment(Store.self) private var store
    var body: some View {
        let s = Binding(get: { store.state.settings }, set: { store.updateSettings($0) })
        NavigationStack {
            Form {
                Picker("When you crash", selection: s.failCost) {
                    ForEach(FailCost.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Section("Reminders") {
                    Stepper("Pace check at \(s.wrappedValue.paceHour):00", value: s.paceHour, in: 6...23)
                    Stepper("Sunday recap at \(s.wrappedValue.recapHour):00", value: s.recapHour, in: 6...23)
                }
                Section {
                    LabeledContent("Pit stop", value: "\(Pass.pitStopMinutes) min · \(Pass.pitStopsPerDay) a day")
                    LabeledContent("DM pass", value: "\(Pass.dmMinutes) min · \(Pass.dmPerSession) a session")
                } header: { Text("Breaks") } footer: {
                    Text("A break turns blocking off and pauses the session clock. The DM pass opens your Instagram inbox. 30 s before a break ends you get a heads-up. Not back in Pit Lane 2 min after it ends, and the session crashes. Every break shows in the Log.")
                }
                Section {
                    NavigationLink("Set up blocking") { BlockingSetupView() }
                    Toggle("Silence notifications", isOn: Binding(get: { s.wrappedValue.focusShortcut ?? false }, set: { s.wrappedValue.focusShortcut = $0 }))
                } header: { Text("Blocking") } footer: {
                    Text("Turns your Pit Lane Focus on for each session and off for breaks, through the Pit Lane Focus shortcut. Set it up first: Set up blocking → Silence notifications.")
                }
                PartnerSection()
                Section {
                    Text("Say \"Pit stop in Pit Lane\", \"Log time in Pit Lane\" or \"Start a session in Pit Lane\" to Siri, or put them on the Action button.")
                        .font(.footnote).foregroundStyle(.secondary)
                } header: { Text("Shortcuts") }
                Section { NavigationLink("Credits") { CreditsView() } }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.carbon.ignoresSafeArea())
            .navigationTitle("Settings")
        }
    }
}

/// Free-account blocking = a Shortcuts automation. Screen Time API needs a paid team.
struct BlockingSetupView: View {
    private let steps = [
        "Open Shortcuts → Automation → + → App.",
        "Choose the apps to block (Instagram, TikTok…). Leave \"Is Opened\" ticked. Never pick Pit Lane.",
        "Pick \"Run Immediately\" and turn off \"Notify When Run\". Tap Next → New Blank Automation.",
        "Add action: Pit Lane → Blocked App Opened. For an open limit, make one automation per app and type its name in App, the same as in Goals → Open limits.",
        "Done. Pit Lane opens itself when it blocks, no If needed.",
    ]
    var body: some View {
        List {
            Section("Steps") {
                ForEach(steps.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(i + 1)").font(Theme.readout(.headline)).foregroundStyle(Theme.red)
                        Text(steps[i])
                    }
                }
            }
            Section("Silence notifications") {
                Text("Settings → Focus → + → Custom. Name it Pit Lane. Under People, allow only who may reach you. Under Apps, allow none.")
                Text("Shortcuts → + → name it exactly Pit Lane Focus. Add Pit Lane → Focus Wanted. Add If → Focus Wanted is true. Inside the If: Pit Lane → Session End, then Set Focus → Pit Lane, On, Until Time → Session End. In Otherwise: Set Focus → Pit Lane, Off. Last, after End If, add Nothing, so the shortcut never asks to share a date.")
                Text("Then turn on Settings → Blocking → Silence notifications. Starting a session flicks to Shortcuts for a second and back.")
            }
            Section("Overtime") {
                Text("When a session's time is up, Pit Lane keeps counting until you open any app, up to the session's length again, rounded down to 5 min. For that it needs a second automation: Shortcuts → Automation → + → App, tick every app except the blocked ones, Run Immediately, Notify off, action Pit Lane → Any App Opened, then If Result is true → Set Focus → Pit Lane, Off.")
            }
            Section("End of a break") {
                Text("Pit Lane can't close Instagram when a pit stop, DM pass or Open anyway runs out. This automation pulls you back: Shortcuts → Automation → + → Notification, app Pit Lane, Add Filter → Title contains over. Action: Open App → Pit Lane.")
            }
            Section("Auto-start a schedule") {
                Text("Shortcuts → Automation → + → Time of Day. Pick the time and days, choose Run Immediately, then add Pit Lane → Start Focus Session with the minutes and goal. The session starts with no tap.")
            }
            Section("How it works") {
                Text("During a session, opening a blocked app is a warning shot the first two times and a crash the third. A shot wears off after 20 min. Blocked apps also bounce you back here whenever you are behind on a weekly goal. Catch up and they open normally.")
                Text("Need the bathroom or to answer a message? Take a pit stop or a DM pass first: the automation lets everything through while a break runs. Leave the automation on.")
                Text("Open limits: outside a session, an app with a limit shows the shield. Stay on track pays a build minute. Open anyway uses one of the day's stops.")
                Text("To stop blocking, delete the automation in Shortcuts. Deleting Pit Lane never locks an app.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.carbon.ignoresSafeArea())
        .navigationTitle("Set up blocking")
    }
}

struct CreditsView: View {
    private let models = [
        ("Yamaha YZF-R1", "dragos12_", "CC BY 4.0"),
        ("Yamaha YZF-R6", "dragos12_", "CC BY 4.0"),
        ("Ducati Panigale V4 SP", "Carlito", "CC BY 4.0"),
        ("Kawasaki Ninja ZX-6R", "valvetin", "CC BY 4.0"),
        ("BMW S1000RR 2019", "VTX", "CC BY-NC-SA 4.0"),
        ("MV Agusta Brutale 1000 Serie Oro", "VTX", "CC BY-NC-SA 4.0"),
    ]
    var body: some View {
        List {
            Section {
                ForEach(models, id: \.0) { m in
                    LabeledContent(m.0) { Text("\(m.1) · \(m.2)").foregroundStyle(.secondary) }
                }
            } header: { Text("3D models, Sketchfab") } footer: { Text("Rendered and simplified in Blender. The renders and the live 3D bikes are adaptations of the originals.") }
            Section("Workshop") {
                LabeledContent("Auto Shop 01", value: "Poly Haven · CC0")
                LabeledContent("Garage (3D lighting)", value: "Poly Haven · CC0")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.carbon.ignoresSafeArea())
        .navigationTitle("Credits")
    }
}

/// Accountability partner: alerts go through ntfy.sh, so it works whatever phone the partner has.
struct PartnerSection: View {
    @Environment(Store.self) private var store
    @State private var ping: Bool?          // last test result: nil = not sent yet
    @State private var sending = false
    @State private var confirmReset = false
    @State private var confirmRemove = false

    var body: some View {
        let s = Binding(get: { store.state.settings }, set: { store.updateSettings($0) })
        let alerts = Binding(get: { s.wrappedValue.partnerAlerts ?? PartnerAlerts() }, set: { s.wrappedValue.partnerAlerts = $0 })
        Section {
            TextField("Partner's name", text: Binding(get: { s.wrappedValue.partnerName ?? "" },
                                                      set: { s.wrappedValue.partnerName = $0.isEmpty ? nil : $0 }))
            if let topic = s.wrappedValue.partnerTopic {
                ShareLink("Invite \(s.wrappedValue.partnerName ?? "partner")", item: Partner.invite(topic: topic))
                Button {
                    sending = true
                    Task {
                        let m = partnerMessage(.test)
                        ping = await Partner.send(PartnerAlert(id: "test", title: m.title, body: m.body, tags: m.tags), topic: topic)
                        sending = false
                    }
                } label: {
                    LabeledContent("Send test ping") {
                        if sending { ProgressView() } else if let ok = ping {
                            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(ok ? .green : Theme.red)
                        }
                    }
                }
                .disabled(sending)
                Toggle("Crash", isOn: alerts.crash)
                Toggle("Bail on a session", isOn: alerts.giveUp)
                Toggle("Way off pace (once a week per goal)", isOn: alerts.harshPace)
                Toggle("Bike finished", isOn: alerts.bikeDone)
                Button("Reset link", role: .destructive) { confirmReset = true }
                    .confirmationDialog("New link? Whoever has the old one stops getting pings.", isPresented: $confirmReset, titleVisibility: .visible) {
                        Button("Reset link", role: .destructive) { store.resetPartnerLink(); ping = nil }
                    }
                Button("Remove partner", role: .destructive) { confirmRemove = true }
                    .confirmationDialog("Stop all partner pings?", isPresented: $confirmRemove, titleVisibility: .visible) {
                        Button("Remove partner", role: .destructive) { store.removePartner(); ping = nil }
                    }
            } else {
                Button("Create partner link") { store.resetPartnerLink() }
            }
        } header: { Text("Accountability partner") } footer: {
            Text("Your partner gets a ping on Android or iPhone through the free ntfy app. Pings say the goal, the minutes and what happened. Never your notes or apps. Anyone with the link can read them, so only send it to your partner.")
        }
    }
}

// MARK: - Open limits

struct IntentionsSection: View {
    @Environment(Store.self) private var store
    @State private var editing: Intention?
    private static let blank = Intention(app: "", plan: IntentionPlan(opensPerDay: 10, minutesPerOpen: 5, days: IntentionPlan.everyDay), since: .now)

    var body: some View {
        let now = Date.now
        let live = store.liveIntentions(now: now)
        Section {
            ForEach(live) { i in
                let p = effectivePlan(i, now: now)
                let used = opens(on: now, store.state.opens?[i.key] ?? [])
                Button { editing = i } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(i.app).font(.headline)
                            Spacer()
                            Text("\(used) of \(p.opensPerDay) stops").font(Theme.readout(.title3))
                        }
                        Bar(value: Double(used) / Double(max(1, p.opensPerDay)), color: used >= p.opensPerDay ? Theme.red : Theme.amber, height: 6)
                        Text("\(p.minutesPerOpen) min each · clean run \(intentionStreak(i, opens: store.state.opens?[i.key] ?? [], now: now)) days")
                            .font(.subheadline).foregroundStyle(.secondary)
                        if i.removeFrom != nil {
                            Text("Off from tomorrow.").font(.footnote).foregroundStyle(Theme.amber)
                        } else if let n = i.next {
                            Text("From tomorrow: \(n.opensPerDay) stops, \(n.minutesPerOpen) min.").font(.footnote).foregroundStyle(Theme.amber)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .foregroundStyle(.primary)
            }
            .onDelete { idx in idx.map { live[$0].id }.forEach { store.removeIntention($0) } }
            Button("Add open limit", systemImage: "plus") { editing = Self.blank }
                .sheet(item: $editing) { IntentionEditor(intention: $0, isNew: $0.app.isEmpty) }   // one presenter, not one per row
        } header: { Text("Open limits") } footer: {
            Text("Outside a session, the app shows a shield before it opens. Tighter limits start now, looser ones tomorrow.")
        }
    }
}

struct IntentionEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var intention: Intention
    let isNew: Bool
    var body: some View {
        let current = intention.next ?? intention.plan
        NavigationStack {
            Form {
                if isNew {
                    TextField("App name, e.g. Instagram", text: $intention.app).textInputAutocapitalization(.words)
                } else {
                    Text(intention.app).font(.headline)
                }
                Section {
                    Stepper("**\(current.opensPerDay)** pit stops a day", value: plan(\.opensPerDay), in: 1...50)
                    Stepper("**\(current.minutesPerOpen)** min each", value: plan(\.minutesPerOpen), in: 1...60)
                    WeekdayPicker(days: Binding(get: { current.days }, set: { var p = current; p.days = $0; set(p) }))
                } header: { Text("\(intention.app.isEmpty ? "The app" : intention.app) gets") } footer: {
                    Text(isNew ? "Starts now." : "Tighter starts now. Looser starts tomorrow. Today you race what you set.")
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { store.saveIntention(app: intention.app, plan: current); dismiss() }
                        .disabled(intention.app.trimmingCharacters(in: .whitespaces).isEmpty || current.days.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// Edits go into a draft (`next`); the store decides on save whether it applies now or tomorrow.
    private func set(_ p: IntentionPlan) { intention.next = p }
    private func plan(_ k: WritableKeyPath<IntentionPlan, Int>) -> Binding<Int> {
        Binding(get: { (intention.next ?? intention.plan)[keyPath: k] }, set: { var p = intention.next ?? intention.plan; p[keyPath: k] = $0; set(p) })
    }
}

// MARK: - Shield

/// Where the blocking automation lands: a block screen instead of the plain Pit tab.
struct BounceView: View {
    @Environment(Store.self) private var store

    var body: some View {
        let g = store.state.garage
        let name = store.bounce.flatMap { $0.isEmpty ? nil : $0 }
        let behind = zip(store.state.categories, store.paces()).first { $0.1.tone >= .firm }
        ZStack {
            Theme.carbon.ignoresSafeArea()
            BikeRender(bike: g.bike, stage: g.chaptersDone, building: 0).opacity(0.35).blur(radius: 6)
            VStack(spacing: 18) {
                Spacer()
                Image(systemName: "hand.raised.fill").font(.system(size: 56)).foregroundStyle(Theme.red)
                let live = store.shots(), shots = live.count
                Text(shots > 0 ? strikeText(shots).title : name.map { "\($0) is blocked" } ?? "Blocked")
                    .font(Theme.display(.largeTitle)).multilineTextAlignment(.center)
                if let a = store.state.active {
                    Text("\(Int(store.remaining(a) / 60) + 1) min left in this session").font(Theme.readout(.title2))
                    if shots > 0 {
                        Text(strikeText(shots).body).multilineTextAlignment(.center).foregroundStyle(.secondary)
                        if let first = live.first {
                            Text("\(shots == 1 ? "It clears" : "One clears") in \(Int(first.addingTimeInterval(shotCooldown).timeIntervalSinceNow / 60) + 1) min")
                                .font(Theme.readout(.subheadline)).foregroundStyle(.secondary)
                        }
                    }
                } else if let b = behind {
                    Text(paceMessage(category: b.0.name, pace: b.1) ?? "You're behind on \(b.0.name).")
                        .font(.headline).multilineTextAlignment(.center).foregroundStyle(.secondary)
                }
                Spacer()
                Button { store.bounce = nil } label: {
                    Text("Back to work").font(.title3.bold()).frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                if store.state.active != nil, store.pitStopsLeft() > 0 {
                    Button("Pit stop · \(store.pitStopsLeft()) left") { store.startPass(.pitStop); store.bounce = nil }
                        .font(.subheadline).foregroundStyle(.secondary).padding(.bottom, 4)
                }
            }
            .padding(24)
        }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.warning, trigger: store.bounce)
    }
}

/// Shown when an app with an open limit is opened outside a session.
struct ShieldView: View {
    @Environment(Store.self) private var store

    var body: some View {
        let g = store.state.garage
        let key = store.state.pendingShield ?? ""
        let i = store.intention(for: key)
        let name = i?.app ?? key.capitalized
        let d = store.decision(for: key)
        let streak = i.map { intentionStreak($0, opens: store.state.opens?[key] ?? [], now: .now) } ?? 0
        ZStack {
            Theme.carbon.ignoresSafeArea()
            BikeRender(bike: g.bike, stage: g.chaptersDone, building: 0).opacity(0.35).blur(radius: 6)
            VStack(spacing: 18) {
                Spacer()
                Text("\(name) again?").font(Theme.display(.largeTitle)).multilineTextAlignment(.center)
                switch d {
                case let .ask(used, cap):
                    Text("\(used) of \(cap) stops used today").font(Theme.readout(.title2))
                case let .block(cap):
                    Text("\(cap) of \(cap) stops used. Pit lane's closed till tomorrow.").font(Theme.readout(.title3)).multilineTextAlignment(.center)
                case .allow:
                    EmptyView()
                }
                Label("Clean run \(streak) days", systemImage: "flame.fill").font(.headline).foregroundStyle(.secondary)
                Spacer()
                Button { store.stayOnTrack() } label: {
                    Text("Stay on track").font(.title3.bold()).frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                .sensoryFeedback(.success, trigger: store.state.pendingShield == nil)
                if case .ask = d {
                    Button("Open anyway") {
                        guard let i = store.openAnyway() else { return }
                        let mins = effectivePlan(i, now: .now).minutesPerOpen
                        if let url = appURL(i.app) {
                            UIApplication.shared.open(url) { ok in if !ok { store.warning = "Open \(i.app) yourself. You've got \(mins) min." } }
                        } else {
                            store.warning = "Open \(i.app) yourself. You've got \(mins) min."
                        }
                    }
                    .font(.subheadline).foregroundStyle(.secondary).padding(.bottom, 4)
                }
            }
            .padding(24)
        }
        .preferredColorScheme(.dark)
    }
}

/// M T W T F S S toggles over Calendar weekdays (1 = Sunday).
struct WeekdayPicker: View {
    @Binding var days: Set<Int>
    private let week = [(2, "M"), (3, "T"), (4, "W"), (5, "T"), (6, "F"), (7, "S"), (1, "S")]
    var body: some View {
        HStack {
            ForEach(week, id: \.0) { d in
                let on = days.contains(d.0)
                Button(d.1) { if on { days.remove(d.0) } else { days.insert(d.0) } }
                    .font(.headline).frame(maxWidth: .infinity)
                    .buttonStyle(.bordered).tint(on ? Theme.red : .gray)
                    .accessibilityLabel(Calendar.current.weekdaySymbols[d.0 - 1] + (on ? ", on" : ", off"))
            }
        }
    }
}

// MARK: - Schedules

struct SchedulesSection: View {
    @Environment(Store.self) private var store
    @State private var editing: Schedule?

    var body: some View {
        let list = store.state.schedules ?? []
        Section {
            ForEach(list) { s in
                Button { editing = s } label: {
                    HStack(spacing: 12) {
                        Text(s.emoji).font(.title2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name).font(.headline)
                            Text("\(String(format: "%02d:%02d", s.hour, s.minute)) · \(hours(s.minutes)) · \(days(s.weekdays))")
                                .font(Theme.readout(.subheadline, weight: .regular)).foregroundStyle(.secondary)
                        }
                    }
                }
                .foregroundStyle(.primary)
            }
            .onDelete { idx in store.deleteSchedules(idx.map { list[$0].id }) }
            if list.count < Schedule.maxCount {
                Menu {
                    ForEach(Schedule.templates, id: \.name) { t in
                        Button("\(t.emoji) \(t.name) · \(String(format: "%02d:%02d", t.hour, t.minute)) · \(hours(t.minutes))") { var n = t; n.id = UUID(); editing = n }
                    }
                    Button("Blank") { editing = Schedule(emoji: "🏁", name: "", hour: 18, minute: 0, minutes: 45, weekdays: IntentionPlan.everyDay) }
                } label: { Label("Add schedule", systemImage: "plus") }
            }
        } header: {
            Text("Schedules").sheet(item: $editing) { ScheduleEditor(schedule: $0) }   // header is always there, even at the cap
        } footer: {
            Text("A reminder at the start time opens Pit Lane with the session filled in. To start it with no tap, see Settings → Set up blocking.")
        }
    }

    private func days(_ d: Set<Int>) -> String {
        d == IntentionPlan.everyDay ? "every day" : d == [2, 3, 4, 5, 6] ? "weekdays" : d == [1, 7] ? "weekends"
            : [2, 3, 4, 5, 6, 7, 1].filter(d.contains).map { Calendar.current.shortWeekdaySymbols[$0 - 1] }.joined(separator: " ")
    }
}

struct ScheduleEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var schedule: Schedule

    var body: some View {
        let time = Binding(
            get: { Calendar.current.date(bySettingHour: schedule.hour, minute: schedule.minute, second: 0, of: .now) ?? .now },
            set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); schedule.hour = c.hour ?? 0; schedule.minute = c.minute ?? 0 })
        NavigationStack {
            Form {
                HStack {
                    TextField("🏁", text: $schedule.emoji).frame(width: 44)
                    TextField("Name", text: $schedule.name)
                }
                DatePicker("Starts", selection: time, displayedComponents: .hourAndMinute)
                Stepper("\(schedule.minutes) min", value: $schedule.minutes, in: 10...120, step: 5)
                Picker("Goal", selection: Binding(get: { schedule.categoryID ?? store.state.categories.first?.id }, set: { schedule.categoryID = $0 })) {
                    ForEach(store.state.categories) { Text($0.name).tag(Optional($0.id)) }
                }
                Section { WeekdayPicker(days: $schedule.weekdays) } footer: {
                    Text(payoutPreview(garage: store.state.garage, minutes: schedule.minutes))
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { store.saveSchedule(schedule); dismiss() }
                        .disabled(schedule.name.trimmingCharacters(in: .whitespaces).isEmpty || schedule.weekdays.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
