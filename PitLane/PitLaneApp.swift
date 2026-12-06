import SwiftUI
import FamilyControls
import ManagedSettings

// Phase 1 probe: does Screen Time blocking survive a free-Apple-ID SideStore signature?
@main
struct PitLaneApp: App {
    var body: some Scene { WindowGroup { ProbeView() } }
}

struct ProbeView: View {
    @State private var log: [String] = []
    @State private var selection = FamilyActivitySelection()
    @State private var picking = false
    private let store = ManagedSettingsStore()

    var body: some View {
        NavigationStack {
            List {
                Section("Steps") {
                    Button("1. Request Screen Time access") { Task { await authorize() } }
                    Button("2. Pick an app to block") { picking = true }
                    Button("3. Block it") { block() }
                    Button("4. Unblock everything") { store.clearAllSettings(); add("cleared shield") }
                }
                Section("Result (screenshot this)") {
                    Text("entitlement in profile: \(profileHasFamilyControls)")
                    Text("auth status: \(String(describing: AuthorizationCenter.shared.authorizationStatus))")
                    ForEach(log.indices, id: \.self) { Text(log[$0]).font(.caption.monospaced()) }
                }
            }
            .navigationTitle("Pit Lane probe")
            .familyActivityPicker(isPresented: $picking, selection: $selection)
        }
    }

    private var profileHasFamilyControls: String {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return "no profile" }
        let text = String(decoding: data, as: UTF8.self)
        return text.contains("com.apple.developer.family-controls") ? "YES" : "NO"
    }

    private func authorize() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            add("auth OK")
        } catch {
            add("auth FAILED: \(error)")
        }
    }

    private func block() {
        let apps = selection.applicationTokens
        guard !apps.isEmpty else { add("pick an app first"); return }
        store.shield.applications = apps
        add("shield set on \(apps.count) app(s): now try opening it")
    }

    private func add(_ s: String) { log.append("\(Date.now.formatted(date: .omitted, time: .standard)) \(s)") }
}
