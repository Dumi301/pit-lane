import SwiftUI
import UserNotifications

@main
struct PitLaneApp: App {
    @State private var store = Store.shared
    @Environment(\.scenePhase) private var phase

    init() { UNUserNotificationCenter.current().delegate = NotificationRouter.shared }   // before launch finishes, so taps aren't lost

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(Theme.red)
                .onChange(of: phase) { if phase == .active, !store.demo { store.tick(); Reminders.reschedule(store.state); Task { await store.flushPartner() } } }
                .task {
                    guard !store.demo else { return }      // no permission alert over CI screenshots
                    Reminders.requestPermission()
                    store.onChange = { [store] in Reminders.reschedule($0); LiveBridge.sync($0, store: store) }
                    LiveBridge.sync(store.state, store: store)
                }
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    /// `-tab N` launch arg picks the starting tab (CI screenshots).
    @State private var tab: Int = {
        let a = ProcessInfo.processInfo.arguments
        return a.firstIndex(of: "-tab").flatMap { a.indices.contains($0 + 1) ? Int(a[$0 + 1]) : nil } ?? 0
    }()

    var body: some View {
        TabView(selection: $tab) {
            Tab("Pit", systemImage: "flag.checkered", value: 0) { PitView() }
            Tab("Garage", systemImage: "wrench.and.screwdriver", value: 1) { GarageView() }
            Tab("Goals", systemImage: "chart.bar", value: 2) { GoalsView() }
            Tab("Log", systemImage: "list.bullet", value: 3) { LogView() }
            Tab("Settings", systemImage: "gearshape", value: 4) { SettingsView() }
        }
        .onChange(of: store.prefill) { if store.prefill != nil { tab = 0 } }
        .fullScreenCover(isPresented: Binding(get: { store.state.pendingShield != nil }, set: { _ in })) {
            ShieldView()
        }
    }
}

enum Theme {
    static let red = Color(red: 0.91, green: 0.16, blue: 0.13)
    static let carbon = Color(red: 0.035, green: 0.035, blue: 0.04)
    static let rail = Color.white.opacity(0.10)            // empty track of a bar, hairlines
    static let amber = Color(red: 1.0, green: 0.72, blue: 0.18)

    /// Telemetry numerals: SF, tabular, condensed so big times stay narrow.
    static func readout(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, weight: weight).monospacedDigit().width(.condensed)
    }
    /// Display voice for bike names and headings: SF Expanded, heavy.
    static func display(_ style: Font.TextStyle) -> Font { .system(style, weight: .heavy).width(.expanded) }

    static func toneColor(_ t: Tone) -> Color {
        switch t { case .onPace: .green; case .nudge: amber; case .firm, .harsh: red }
    }
}

/// A thin telemetry bar: rail + fill.
struct Bar: View {
    var value: Double           // 0...1
    var color: Color = Theme.red
    var height: CGFloat = 4
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.rail)
                Capsule().fill(color).frame(width: max(height, g.size.width * min(1, max(0, value))))
                    .opacity(value > 0 ? 1 : 0)
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int(min(1, max(0, value)) * 100)) percent")
    }
}
