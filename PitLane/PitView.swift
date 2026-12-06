import SwiftUI

struct PitView: View {
    @Environment(Store.self) private var store
    @State private var minutes = 25.0
    @State private var categoryID: UUID?
    @State private var strict = false
    @State private var confirmGiveUp = false
    @State private var note = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Bike3DView(buildMinutes: store.state.garage.buildMinutes)
                    .frame(height: 180)
                if let a = store.state.active { running(a) } else { setup }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.asphalt)
            .navigationTitle("Pit Lane")
            .toolbar { ToolbarItem { Label("\(store.state.garage.streak)", systemImage: "flame.fill").labelStyle(.titleAndIcon) } }
            .alert("Warning", isPresented: Binding(get: { store.warning != nil }, set: { if !$0 { store.warning = nil } })) {
                Button("Back to work") { store.warning = nil }
            } message: { Text(store.warning ?? "") }
            .sheet(isPresented: Binding(get: { store.lastEndedID != nil }, set: { if !$0 { store.lastEndedID = nil; note = "" } })) { noteSheet }
        }
    }

    private var setup: some View {
        VStack(spacing: 20) {
            Picker("Category", selection: $categoryID) {
                ForEach(store.state.categories) { Text($0.name).tag(Optional($0.id)) }
            }
            .pickerStyle(.segmented)
            .onAppear { if categoryID == nil { categoryID = store.state.categories.first?.id } }

            Text("\(Int(minutes)) min").font(Theme.digits(56))
            Slider(value: $minutes, in: 10...120, step: 5)
            Toggle("Strict mode (no give up)", isOn: $strict)

            Button {
                if let id = categoryID { store.start(minutes: Int(minutes), categoryID: id, strict: strict) }
            } label: {
                Text("Start").font(.title2.bold()).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .disabled(categoryID == nil)
        }
    }

    private func running(_ a: ActiveSession) -> some View {
        VStack(spacing: 16) {
            Text(store.category(a.categoryID)?.name ?? "").font(.headline).foregroundStyle(.secondary)
            Text(timerInterval: Date.now...a.end, countsDown: true)
                .font(Theme.digits(64)).monospacedDigit()
            if let part = store.state.garage.nextPart { Text("Building: \(part.name)").foregroundStyle(.secondary) }
            if !a.strict {
                Button("Give up (crash)", role: .destructive) { confirmGiveUp = true }
                    .confirmationDialog("Crash this session? Streak resets and the build pays.", isPresented: $confirmGiveUp, titleVisibility: .visible) {
                        Button("Crash it", role: .destructive) { store.giveUp() }
                    }
            } else {
                Label("Strict mode", systemImage: "lock.fill").foregroundStyle(.secondary)
            }
        }
        // Re-check each second so the session finishes while the app is open.
        .background(TimelineView(.periodic(from: .now, by: 1)) { ctx in Color.clear.onChange(of: ctx.date) { store.tick() } })
    }

    private var noteSheet: some View {
        let rec = store.state.sessions.first { $0.id == store.lastEndedID }
        return NavigationStack {
            Form {
                Section {
                    Text(rec?.outcome == .finished ? "Finished. Part bolted on." : "Crashed. Streak reset.")
                        .font(.title3.bold())
                        .foregroundStyle(rec?.outcome == .finished ? .green : Theme.red)
                }
                Section("What did you get done?") { TextField("One line", text: $note) }
            }
            .toolbar {
                Button("Save") {
                    if let id = store.lastEndedID { store.setNote(note, for: id) }
                    note = ""; store.lastEndedID = nil
                }
            }
        }
        .presentationDetents([.medium])
    }
}
