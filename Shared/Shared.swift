import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Compiled into the app and the widget extension. Plain Foundation only.

/// SideStore/AltStore re-sign the app with renamed App Group IDs and list them under
/// `ALTAppGroups` in Info.plist; fall back to the ID in project.yml (simulator, Xcode).
enum AppGroup {
    static let declared = "group.com.dumi.pitlane"
    static var id: String {
        (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String])?.first { $0.contains("pitlane") } ?? declared
    }
    static var container: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) }
}

/// What the home-screen widget shows. The app rewrites it on every state change.
struct WidgetSnapshot: Codable, Equatable {
    struct Goal: Codable, Equatable { var name: String; var done: Int; var goal: Int; var behind: Bool }
    var bikeID = "r6"
    var bikeName = "YZF-R6"
    var stage = 0                 // chapters done, 0...6 (picks the still render)
    var partMinutes = 0           // minutes into the current part
    var chapterFraction: Double?  // 0..<1 into the current chapter (nil in snapshots from before 40 parts)
    var streak = 0
    var goals: [Goal] = []
    var sessionEnd: Date?         // running and not paused
    var onBreak: String?          // "Pit stop" / "DM pass"

    static let fileName = "widget.json"
    static func read() -> WidgetSnapshot? {
        guard let url = AppGroup.container?.appending(path: fileName) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: url))
    }
    func write() {
        guard let url = AppGroup.container?.appending(path: Self.fileName) else { return }
        try? JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

#if canImport(ActivityKit)
/// Lock screen / Dynamic Island while a session runs.
struct SessionActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var end: Date                 // when the session finishes if nothing changes
        var pausedLeft: Double?       // seconds left, frozen during a break
        var breakLabel: String?
        var stage: Int
        var partName: String
    }
    var bikeID: String
    var bikeName: String
    var goal: String
    var minutes: Int
    var payout: String?               // "Engine done + 15 min into Suspension", fixed at start
}
#endif
