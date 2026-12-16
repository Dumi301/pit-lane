import AppIntents

/// Route B blocking (free Apple ID: no Screen Time API). A Shortcuts "App is opened"
/// automation runs this; when it blocks, it brings Pit Lane forward itself.
/// Runs in the background in the app process, on the same Store the UI uses.
struct BlockedAppOpenedIntent: AppIntent {
    static let title: LocalizedStringResource = "Blocked App Opened"
    static let description = IntentDescription(
        "Tells Pit Lane a blocked app was opened. During a session: the first two opens are warnings, the third crashes. Returns true during a session or when you are behind on a weekly goal, so the shortcut can bounce you back to Pit Lane. Returns false during a pit stop or DM pass. With App set, outside a session it applies that app's open limit from Goals."
    )
    /// Background by default; brings Pit Lane forward itself when it blocks, so the automation needs no If.
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    /// Optional, so automations made before open limits keep working. Same name as in Goals → Open limits.
    @Parameter(title: "App") var app: String?

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        let store = Store.shared
        store.tick()
        store.endOvertime()
        let inSession = store.state.active != nil
        if let app, !app.isEmpty, !inSession { return .result(value: store.appOpened(app)) }   // open limits
        store.blockedAppOpened()   // counts warning/crash only during a session, never on a pass
        let block = shouldBlock(inSession: inSession, paces: store.paces(), onPass: store.state.pass != nil)
        // Land on the block screen, not the plain Pit tab. A crash has its own result sheet instead.
        // Before any await: a warning left set across one starts its alert, and the cover never shows.
        if block, !inSession || store.state.active != nil { store.bounce = app ?? ""; store.warning = nil }
        await store.flushPartner() // send before iOS suspends the background process (5 s cap per alert)
        if block { try await continueInForeground(alwaysConfirm: false) }   // old If → Open App automations still work
        return .result(value: block)
    }
}

/// The "any app" automation: every app ticked (Instagram can stay in its own). Ends overtime, nothing else.
struct AnyAppOpenedIntent: AppIntent {
    static let title: LocalizedStringResource = "Any App Opened"
    static let description = IntentDescription("After a session's time is up, Pit Lane keeps counting overtime until you open any app. Run this from an App automation with every app ticked. Returns true when it just ended overtime: then turn the Pit Lane Focus off.")
    static let openAppWhenRun = false
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        let store = Store.shared
        store.tick()
        let running = store.state.overtime != nil
        store.endOvertime()
        return .result(value: running)
    }
}

// MARK: - iPhone Focus (the "Pit Lane Focus" shortcut, see FocusSync)

struct FocusWantedIntent: AppIntent {
    static let title: LocalizedStringResource = "Focus Wanted"
    static let description = IntentDescription("True while a session runs. False between sessions and during a pit stop or DM pass. Use it in the Pit Lane Focus shortcut: If true, turn the Focus on until Session End, otherwise turn it off.")
    static let openAppWhenRun = false
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        Store.shared.tick()
        return .result(value: Store.shared.focusUntil != nil)
    }
}

struct SessionEndIntent: AppIntent {
    static let title: LocalizedStringResource = "Session End"
    static let description = IntentDescription("When the running session ends. Now if no session is running.")
    static let openAppWhenRun = false
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Date> {
        Store.shared.tick()
        return .result(value: Store.shared.focusUntil ?? .now)
    }
}

// MARK: - App Shortcuts (Siri, Spotlight, Action button)

struct CategoryEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Goal"
    static let defaultQuery = CategoryQuery()
    let id: UUID
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct CategoryQuery: EntityQuery {
    @MainActor func entities(for identifiers: [UUID]) async throws -> [CategoryEntity] {
        Store.shared.state.categories.filter { identifiers.contains($0.id) }.map { CategoryEntity(id: $0.id, name: $0.name) }
    }
    @MainActor func suggestedEntities() async throws -> [CategoryEntity] {
        Store.shared.state.categories.map { CategoryEntity(id: $0.id, name: $0.name) }
    }
}

struct StartSessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Focus Session"
    static let openAppWhenRun = true
    @Parameter(title: "Minutes", default: 45, inclusiveRange: (10, 180)) var minutes: Int
    @Parameter(title: "Goal") var goal: CategoryEntity?

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        store.tick()
        guard store.state.active == nil else { return .result(dialog: "A session is already running.") }
        guard let id = goal?.id ?? store.state.categories.first?.id else { return .result(dialog: "Add a goal first.") }
        store.start(minutes: minutes, categoryID: id, strict: false)
        return .result(dialog: "\(minutes) minutes. Go.")
    }
}

struct LogTimeIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Focus Time"
    static let description = IntentDescription("Log time you spent working away from the timer.")
    @Parameter(title: "Minutes", inclusiveRange: (5, 600)) var minutes: Int
    @Parameter(title: "Goal") var goal: CategoryEntity

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        guard Store.shared.logManual(minutes: minutes, categoryID: goal.id) else {
            return .result(dialog: "That overlaps time already logged or timed, or reaches back more than 24 hours.")
        }
        return .result(dialog: "Logged \(hours(minutes)) of \(goal.name).")
    }
}

struct PitStopIntent: AppIntent {
    static let title: LocalizedStringResource = "Take a Pit Stop"
    static let description = IntentDescription("Pauses blocking and the session for 20 minutes. Three a day.")
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        store.tick()
        guard store.startPass(.pitStop) else {
            return .result(dialog: store.state.pass != nil ? "You're already on a break." : "No pit stops left today.")
        }
        return .result(dialog: "Pit stop: 20 minutes. \(store.pitStopsLeft()) left today.")
    }
}

struct DMPassIntent: AppIntent {
    static let title: LocalizedStringResource = "DM Pass"
    static let description = IntentDescription("Five minutes to answer messages without crashing the session. Three a session.")
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        store.tick()
        guard store.startPass(.dm) else {
            return .result(dialog: store.state.pass != nil ? "You're already on a break." : "No DM passes left this session.")
        }
        return .result(dialog: "5 minutes for DMs.")
    }
}

struct PitLaneShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartSessionIntent(), phrases: ["Start a session in \(.applicationName)", "Focus with \(.applicationName)"],
                    shortTitle: "Start Session", systemImageName: "flag.checkered")
        AppShortcut(intent: LogTimeIntent(), phrases: ["Log time in \(.applicationName)"],
                    shortTitle: "Log Time", systemImageName: "plus.circle")
        AppShortcut(intent: PitStopIntent(), phrases: ["Pit stop in \(.applicationName)", "Take a pit stop in \(.applicationName)"],
                    shortTitle: "Pit Stop", systemImageName: "pause.circle")
        AppShortcut(intent: DMPassIntent(), phrases: ["DM pass in \(.applicationName)"],
                    shortTitle: "DM Pass", systemImageName: "bubble.left")
    }
}
