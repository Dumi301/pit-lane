import SwiftUI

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
                        BikeRender(bike: g.bike, stage: g.partsDone)
                            .clipShape(.rect(cornerRadius: 14))
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(g.bike.make) \(g.bike.model)").font(.headline)
                            Spacer()
                            Text("\(g.partsDone)/6 parts").font(Theme.readout(.subheadline, weight: .semibold)).foregroundStyle(.secondary)
                        }
                    }

                    VStack(spacing: 0) {
                        stat("Bikes built", "\(g.bikesBuilt)")
                        stat("Streak", "\(g.streak)")
                        stat("Best streak", "\(g.bestStreak)")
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
                            if let msg = paceMessage(category: c.name, pace: p) {
                                Text(msg).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { store.deleteCategories(at: $0) }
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
                DatePicker("Finished", selection: $end, in: ...Date.now)
                TextField("What did you do?", text: $note)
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
                        if let id = categoryID { store.logManual(minutes: minutes, categoryID: id, endingAt: end, note: note) }
                        dismiss()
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
                    LabeledContent("DM pass", value: "\(Pass.dmMinutes) min · any time")
                } header: { Text("Breaks") } footer: {
                    Text("A break turns blocking off and pauses the session clock. The DM pass opens your Instagram inbox. Every break shows in the Log.")
                }
                Section("Blocking") {
                    NavigationLink("Set up blocking") { BlockingSetupView() }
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
        "Add action: Pit Lane → Blocked App Opened.",
        "Add action: If → Result is true.",
        "Inside the If, add: Open App → Pit Lane. Done.",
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
            Section("How it works") {
                Text("During a session, opening a blocked app is a warning the first time, a crash after that. Blocked apps also bounce you back here whenever you are behind on a weekly goal. Catch up and they open normally.")
                Text("Need the bathroom or to answer a message? Take a pit stop or a DM pass first: the automation lets everything through while a break runs. Leave the automation on.")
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
            } header: { Text("3D models, Sketchfab") } footer: { Text("Rendered in Blender. Renders are adaptations of the originals.") }
            Section("Workshop") { LabeledContent("Auto Shop 01", value: "Poly Haven · CC0") }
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
            } else {
                Button("Create partner link") { store.resetPartnerLink() }
            }
        } header: { Text("Accountability partner") } footer: {
            Text("Your partner gets a ping on Android or iPhone through the free ntfy app. Pings say the goal, the minutes and what happened. Never your notes or apps. Anyone with the link can read them, so only send it to your partner.")
        }
    }
}
