import SwiftUI

@main
struct PitLaneApp: App {
    @State private var store = Store.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(Theme.red)
                .onChange(of: phase) { if phase == .active { store.tick(); Reminders.reschedule(store.state) } }
                .task {
                    Reminders.requestPermission()
                    store.onChange = { Reminders.reschedule($0) }
                }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Pit", systemImage: "flag.checkered") { PitView() }
            Tab("Garage", systemImage: "wrench.and.screwdriver") { GarageView() }
            Tab("Goals", systemImage: "chart.bar") { GoalsView() }
            Tab("Log", systemImage: "list.bullet") { LogView() }
            Tab("Settings", systemImage: "gearshape") { SettingsView() }
        }
    }
}

enum Theme {
    static let red = Color(red: 0.90, green: 0.22, blue: 0.16)
    static let asphalt = Color(red: 0.07, green: 0.07, blue: 0.08)
    static func digits(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .monospaced) }
}
