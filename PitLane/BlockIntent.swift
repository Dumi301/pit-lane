import AppIntents

/// Route B blocking (free Apple ID: no Screen Time API). A Shortcuts "App is opened"
/// automation runs this, then "If Result is true → Open Pit Lane".
/// Runs in the background in the app process, on the same Store the UI uses.
struct BlockedAppOpenedIntent: AppIntent {
    static let title: LocalizedStringResource = "Blocked App Opened"
    static let description = IntentDescription(
        "Tells Pit Lane a blocked app was opened. During a session: first time is a warning, after that you crash. Returns true during a session or when you are behind on a weekly goal, so the shortcut can bounce you back to Pit Lane."
    )
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        let store = Store.shared
        store.tick()
        let inSession = store.state.active != nil
        store.blockedAppOpened()   // counts warning/crash only during a session
        return .result(value: shouldBlock(inSession: inSession, paces: store.paces()))
    }
}
