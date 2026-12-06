import SwiftUI

struct GarageView: View {
    @Environment(Store.self) private var store
    var body: some View {
        let g = store.state.garage
        NavigationStack {
            List {
                Section {
                    Bike3DView(buildMinutes: g.buildMinutes).frame(height: 160)
                    LabeledContent("On the stand", value: "\(g.partsDone)/4 parts")
                    LabeledContent("Next part", value: g.nextPart?.name ?? "—")
                }
                Section {
                    LabeledContent("Bikes built", value: "\(g.bikesBuilt)")
                    LabeledContent("Streak", value: "\(g.streak)")
                    LabeledContent("Best streak", value: "\(g.bestStreak)")
                }
                if g.bikesBuilt > 0 {
                    Section("Garage") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))]) {
                            ForEach(0..<g.bikesBuilt, id: \.self) { i in
                                VStack { BikeView(buildMinutes: Garage.minutesPerBike).frame(height: 50); Text("#\(i + 1)").font(.caption.monospaced()) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Garage")
        }
    }
}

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
                        VStack(alignment: .leading, spacing: 6) {
                            HStack { Text(c.name).bold(); Spacer(); Text("\(hours(done)) / \(hours(c.weeklyGoalMinutes))").font(.body.monospaced()) }
                            ProgressView(value: Double(min(done, c.weeklyGoalMinutes)), total: Double(max(1, c.weeklyGoalMinutes)))
                                .tint(p.tone == .onPace ? .green : p.tone == .nudge ? .yellow : Theme.red)
                            if let msg = paceMessage(category: c.name, pace: p) { Text(msg).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { store.deleteCategories(at: $0) }
            }
            .navigationTitle("Weekly goals")
            .toolbar { Button("Add", systemImage: "plus") { editing = FocusCategory(name: "", weeklyGoalMinutes: 5 * 60) } }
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
            .toolbar { Button("Save") { store.update(category); dismiss() }.disabled(category.name.isEmpty) }
        }
        .presentationDetents([.medium])
    }
}

struct LogView: View {
    @Environment(Store.self) private var store
    var body: some View {
        NavigationStack {
            List(store.state.sessions) { s in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: s.outcome == .finished ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .foregroundStyle(s.outcome == .finished ? .green : Theme.red)
                        Text(store.category(s.categoryID)?.name ?? "Deleted").bold()
                        Spacer()
                        Text("\(s.minutes) min").font(.body.monospaced())
                    }
                    if !s.note.isEmpty { Text(s.note) }
                    Text(s.start.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                }
            }
            .overlay { if store.state.sessions.isEmpty { ContentUnavailableView("No sessions yet", systemImage: "flag.checkered") } }
            .navigationTitle("Log")
        }
    }
}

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
                Section("Blocking") {
                    NavigationLink("Set up blocking") { BlockingSetupView() }
                    NavigationLink("Screen Time probe (needs paid account)") { ProbeView() }
                }
            }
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
                ForEach(steps.indices, id: \.self) { i in Text("\(i + 1). \(steps[i])") }
            }
            Section("How it works") {
                Text("During a session, opening a blocked app is a warning the first time, a crash after that. Blocked apps also bounce you back here whenever you are behind on a weekly goal. Catch up and they open normally.")
                Text("Want something stricter? The action returns true/false, so you can add your own steps after it.")
            }
        }
        .navigationTitle("Set up blocking")
    }
}
