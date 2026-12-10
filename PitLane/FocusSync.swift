import UIKit

/// iPhone Focus during sessions. An app can't switch Focus itself, so Pit Lane runs the user's
/// "Pit Lane Focus" shortcut (Focus Wanted → Set Focus on until Session End, or off) and comes back.
/// Only while the app is in front. A break ending in the background is caught on the next open (the
/// blocking automation bounces here anyway). The Focus runs to the session's end plus its overtime
/// cap; banking overtime turns it off (here, or the Any App Opened automation).
@MainActor enum FocusSync {
    static let shortcut = "Pit Lane Focus"
    private static let key = "focusSentUntil"

    /// True if it handed off to Shortcuts (which then opens `pitlane://`, or the Instagram inbox on a DM pass).
    @discardableResult
    static func sync(_ s: AppState, until want: Date?) -> Bool {
        guard s.settings.focusShortcut == true, UIApplication.shared.applicationState == .active else { return false }
        let d = UserDefaults.standard, now = Date.now.timeIntervalSince1970
        let sent = d.double(forKey: key) > now ? d.double(forKey: key) : 0     // a Focus past its end is off
        let w = want?.timeIntervalSince1970 ?? 0
        guard abs(w - sent) > 30 else { return false }
        d.set(w, forKey: key)
        let back = s.pass?.kind == .dm ? "instagram://direct-inbox" : "pitlane://"
        var c = URLComponents(string: "shortcuts://x-callback-url/run-shortcut")!
        c.queryItems = [.init(name: "name", value: shortcut), .init(name: "x-success", value: back), .init(name: "x-error", value: "pitlane://")]
        UIApplication.shared.open(c.url!)
        return true
    }
}
