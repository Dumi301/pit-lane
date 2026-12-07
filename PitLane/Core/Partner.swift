import Foundation

/// Partner alerts over ntfy.sh: free, no account, apps on Android and iPhone, so the partner's phone doesn't matter.
enum Partner {
    /// ntfy JSON publish body (https://docs.ntfy.sh/publish/#publish-as-json).
    private struct Body: Encodable { let topic, title, message: String; let tags: [String]; let priority: Int }

    /// Never throws. 5 s cap so the background intent can wait for it.
    static func send(_ a: PartnerAlert, topic: String) async -> Bool {
        var r = URLRequest(url: URL(string: "https://ntfy.sh/")!)
        r.httpMethod = "POST"
        r.timeoutInterval = 5
        r.httpBody = try? JSONEncoder().encode(Body(topic: topic, title: a.title, message: a.body, tags: a.tags, priority: 4))
        guard let (_, resp) = try? await URLSession.shared.data(for: r) else { return false }
        return (resp as? HTTPURLResponse)?.statusCode == 200
    }

    /// Secret topic: anyone who knows it can read the alerts, so it is long and random.
    static func newTopic() -> String {
        "pitlane-" + String((0..<24).map { _ in "abcdefghijklmnopqrstuvwxyz0123456789".randomElement()! })
    }

    static func invite(topic: String) -> String {
        """
        I'm using Pit Lane to stop scrolling. You'll get a ping when I crash a session or fall way behind.
        Install ntfy (Android: Play Store or F-Droid · iPhone: App Store) and subscribe to the topic \(topic)
        Or open https://ntfy.sh/\(topic) in any browser.
        """
    }
}
