# HANDOFF: BePresent → Pit Lane (full research + build spec)

Self-contained brief for the implementing agent. Three parts:
- **Part A:** what BePresent is and how every screen works (gathered 2026-12-07 on D's iPhone).
- **Part B:** a primer on the Pit Lane codebase.
- **Part C:** the build spec, eight features with exact steps, data shapes, tests and when each counts as done.

Screenshots (32 PNGs): `~/vault/Claude/AI outputs/bepresent-research/shots/`, numbered in the order they were taken (index at the end of Part A).

---

# PART A: BePresent teardown

Source: live walk-through of BePresent v0.18.116 on D's iPhone (screenshots in `~/vault/Claude/AI outputs/bepresent-research/shots/`) + web sources at the bottom.
Bundle `com.getpresentapp.Present`. Makers: Jack & Charles Winston (brothers). Launched Apr 2024.
Est. revenue (third-party, conflicting): ~$400–715K/mo, 200K+ downloads/mo, 4.8★ / ~70K ratings.

### App map (5 tabs)
| Tab | What's there |
|---|---|
| **Home** | Week day-carousel with ✓ per day · "Time Blocked today" flip-clock + personal record · quick block (Specific apps / duration → **Block Now**) · **App Intentions** cards · **Daily Quest** (3 tasks) · **Rewards** · header: avatar, 🔥 streak, ⚡ XP |
| **Schedules** | Active scheduled sessions (name, emoji, time range, XP badge) · Blocked Apps list · "New Scheduled Session" · **Ideas** templates |
| **Leaderboard** | Weekly leagues (Bronze → 4 more trophies), 30 people, top 20 promote, "7 days left" |
| **Screen Time** | Today's gauge (6h47m vs 3h goal, "0% left") + per-app bars · settings: daily goal, exclude up to 2 categories |
| **Social** | Accountability partners (texted when you break a blocking goal) · Group leaderboards (suggested: Frens, Study Buds, Family) |

### Core mechanics
1. **Present Session** (manual block) — duration picker, Specific Apps / All Apps, block list, **Beast Mode** (Pro: can't end early). Shows the XP you'll earn *before* you start.
2. **App Intentions** — "I'll only open Instagram **10 times a day** for **5 min** each time", per weekday. Opening the app shows a shield: *"Open Instagram? Don't open this app more than 10 times today · 10/10 Opens Today · 1 Day Streak 🔥"* → **Nevermind** (primary, blue) / Open Instagram (secondary, grey).
3. **Scheduled sessions** — recurring blocks with days of week. Templates: Morning Ninja 6:00–8:30 (+25 XP), Night Mode 22:00–5:00 (+25), Dinner Time (+10), Weekend Warrior (+25), Workout Sesh (+10), Daily Meditation 15 min (+1).
4. **Streaks** — global 🔥 + **per-intention streaks** ("Under 10 opens"). Streak on Screen Time = staying under daily goal. "Restore Streak" request flow in settings. "Reset Daily Record".
5. **Daily Quest** — 3 tasks: Yesterday's Review (screen-time recap, unlocks after day 1), Tip of the Day (1 short habit card, e.g. "Get 1% better every day"), Present Session. Progress bar "2/3 complete".
6. **Economy** — XP scales with block length (15 min = 1, 1 h = 10, 7.5 h = 25). XP resets weekly (feeds league). **100 XP = 1 point**; points buy sponsored perks (5 pts each: BetterHelp, Audiobooks.com, Headspace, ClassPass, Whoop, SiriusXM…). Shop / Unlocked tabs.
7. **Social pressure** — SMS to a real contact on failure; private group leaderboards with emoji + name + description.

### Monetization
- Hard paywall early in a **44-step onboarding**, 7-day trial. Onboarding hooks: projects your usage into a lifetime figure, **long-press pledge**, choose apps to block.
- Pro annual ~$25–60 (A/B tested trial lengths: 3d/1w/2w/30d), monthly $3.99–14.99.
- Family Plan upsell from profile: 6 people 699.99 lei/yr ("80% OFF", "37,000 families"), Partner Plan 2 people 499.99 lei/yr. "Upgrades your current plan — not a second charge".
- Pro gates: Beast Mode (others unconfirmed).

### Design language
Saturated royal blue (#1a3cff-ish) hero gradient that curves into a light grey page; white rounded cards; chunky 3D-ish buttons with a darker bottom edge; emoji as icons everywhere; bold grotesk headings; bottom sheets for every edit; flip-clock digits; trophy/flame/bolt illustrations; pastel full-screen detail pages (cream for XP/streak).

### Ideas worth taking (ranked by value / effort)
1. **Intentions over hard blocks** — limit opens/day + minutes/open, a shield where *not* opening the app is the primary button. Cheapest high-impact idea.
2. **Per-habit streaks + streak restore** — forgiveness keeps people from quitting after one miss.
3. **Daily Quest of 3** — review yesterday · one tip · one action. Gives a reason to open the app daily.
4. **Show the reward before the action** ("You'll earn 10 XP") and scale reward with effort.
5. **Schedule templates with emoji + XP** — one tap setup beats an empty form.
6. **Accountability partner via SMS on failure** — strong, cheap social pressure.
7. **Weekly league (30 people, top 20 promote)** — only worth it once there are enough users; fake-ish names suggest seeded bots.
8. **Points → sponsored rewards** — skip until there's a user base; needs partners.
9. **Onboarding: lifetime-usage projection + long-press pledge** before the paywall.

### What BePresent's users say (review evidence)
**Sample:** 1,668 App Store reviews (US 500, GB 500, CA 446, AU 223, dated 2023-01-30 to 2026-12-05), pulled from Apple's official review RSS feed on 2026-12-07 and ranked with replica-skill's `reviews.py` plus screen-time themes. **One source type only:** Reddit and Trustpilot were not read, so treat 2–3-review themes as thin. Data: `~/vault/Claude/AI outputs/bepresent-research/reviews.csv` and `feedback.md`. Quotes are verbatim, with the App Store review id.

- **Ignore the biggest complaints:** price and paywalls (211 reviews) and billing or trial renewals (133). Pit Lane is free for D, so they don't apply. Most of the "notifications" reviews are also about trial-renewal reminders, not nagging.
- **Open limits work (supports §2):**
  - "with the limited number of opens, I question whether I really need to" (AU 5★, #14105641348)
  - "adding steps to get there makes it too hard if I really don't need it" (AU 5★, #12180878334)
- **Loosening a limit on the spot defeats it (new fix in §2):** 2 reviews from 2 countries, so thin, but it is the exact loophole in the §2 spec.
  - "You can change your intentions there and then, which allows you to reopen the app." (GB 2★, #14654262105)
  - "change the number of times from the app or even remove that app from intention for that day!" (CA 1★, #14320713766)
  - A third says a later update let users "'beg' to use it again" (CA 1★, #13627307589).
- **Endless breaks are a loophole (Pit Lane already avoids it):** "a 'Take a Break' option that you can use endlessly" (GB 2★, #14654262105), and "Infinite breaks in a scheduled focus also seems odd" (GB 3★, #14092172195). Pit Lane already caps pit stops at 3 a day. Keep that cap and never add an uncapped break.
- **XP and leagues feel empty (supports Rule 1, the bike is the score):** 37 mention XP, points or leagues, 13 of them rated 1–3.
  - "the league doesn't mean or do anything, there is nothing behind" (CA 1★, #14088722200)
  - "the points thing is useless" (CA 3★, #13708933419)
  - Also, BePresent caps XP at a 2 h block (AU 3★, #12433853574). Pit Lane pays every minute, so never cap the payout.
- **Users want a warning before time runs out (new in §2, thin: 1 review):** "I wish there was an option for how long of a warning it gives you before it kicks you out" (CA 4★, #14605739518). Another praises "a 30 second warning" (AU 5★, #12201253328).
- **Accountability partner is loved:** 35 reviews mention it, only 1 rated 1–3, and nobody complains about it. The cross-platform gap behind §1 is D's own finding, not from the reviews.
- **Blocks that stay after you delete the app:** 5 reviews from 3 countries. Pit Lane can't have this bug, because blocking is a Shortcuts automation that D can delete at any time. Spell that out in `BlockingSetupView`.

Gaps (not seen): onboarding itself (D is already past it), Yesterday's Review content (needs a full day), Beast Mode in action, group leaderboard internals.

### Sources
- [ScreensDesign showcase](https://screensdesign.com/showcase/bepresent-screen-time-control)
- [Adapty paywall library](https://adapty.io/paywall-library/bepresent/)
- [BePresent mission](https://www.bepresentapp.com/our-mission)
- [Starter Story breakdown](https://www.starterstory.com/be-present-breakdown)
- [ARR Club](https://www.arr.club/bepresent)
- [Product Hunt](https://www.producthunt.com/posts/bepresent)
- [Trustpilot reviews](https://ca.trustpilot.com/review/www.bepresentapp.com)

#### Screenshot index
01 home top · 02 home bottom (intentions + daily quest) · 03 daily review (locked until day 2) · 04 tip of the day · 05 quest progress 2/3 · 06 present-session sheet · 07 beast mode explainer · 08 blocking type menu · 09 duration picker · 10–11 rewards shop · 12 points explainer (100 XP = 1 pt) · 13 edit app intention · 14 schedules · 15 schedule ideas · 16 new scheduled session · 17 edit scheduled session · 18–20 weekly league · 21–22 screen time today · 23 screen time settings · 24 social (accountability partners + groups) · 25 new group leaderboard · 26–27 profile settings · 28 restore streak · 29 family plan paywall · 30 streak detail · 31 XP detail · 32 Instagram shield.

**Screen IDs:** a screen's ID is its screenshot number (S01 = `01`, … S32 = `32`). Part C refers to them that way.

#### Flows
Each flow is a goal and the screens it passes through. The tap counts are Pit Lane's targets to beat. BePresent's own counts were not measured on device, so none are claimed here.

| ID | Goal | BePresent screens | Pit Lane feature | Pit Lane target |
|---|---|---|---|---|
| F01 | Start a manual block | S01 → S06 → S08 → S09 → start | already built (start sheet) + §4 payout preview | ≤ 3 taps from launch |
| F02 | Set a per-app open limit | S02 → S13 → save | §2 | ≤ 5 taps, one sentence editor |
| F03 | Open a limited app | S32 → leave or open | §2 shield | 1 tap to stay, 2 to open |
| F04 | Finish the daily quest | S02 → S03 / S04 → session → S05 | §3 | each task 1 tap from home |
| F05 | Set up a scheduled session | S14 → S15 → S16 / S17 | §5 | ≤ 4 taps from a template |
| F06 | Save a streak after a slip | S26 → S27 → S28 (request) | §6 repair kit | 1 tap on the crash screen |
| F07 | Add an accountability partner | S24 → add contact | §1 | invite + test ping in ≤ 4 taps |
| F08 | Check progress this week | S01 (day strip, record) · S30 · S31 | §7 | visible on launch, 0 taps |

32 is the shield screen BePresent shows when Instagram is opened. Text copied exactly: dark blurred background, BePresent logo, **"Open Instagram?"** / "Don't open this app more than 10 times today" / "10/10 Opens Today" / "1 Day Streak 🔥". Buttons: **Nevermind** (blue, primary) and **Open Instagram** (grey, secondary).

---

# PART B: Pit Lane codebase primer
Repo: `~/repos/pit-lane` (GitHub `Dumi301/pit-lane`). iOS 26, Swift 6, SwiftUI + AppIntents, XcodeGen (`project.yml`), about 1,700 lines.

**What it is:** a focus timer with real stakes. Finished focus time builds a photoreal superbike part by part: frame → engine → suspension → wheels → exhaust → bodywork, 30 min per part, 6 bikes in the lineup. Crashing a session costs build progress and resets the streak. It has weekly hour goals per category (School / BAC, Work / money, Gym / body), with reminders that get harsher the further behind D is. The design direction is dark race telemetry: near-black, one racing red, big numbers. The copy voice is blunt racing slang.

**Hard constraints:**
- Sideloaded with SideStore on a **free Apple ID**:
  - no Screen Time API (FamilyControls / DeviceActivity / ManagedSettings)
  - no APNs push
  - no reliable background tasks
- Blocking works through a Shortcuts personal automation, "When <app> is opened → run *Blocked App Opened* → If Result is true → Open Pit Lane".
- **Builds run only in GitHub Actions** (there is no Mac). A change is done when `gh run list -L1` is green on `main`. Visual checks come from CI simulator screenshots.
- The marketing version lives only in `MARKETING` in `.github/workflows/ci.yml`.
- `Support/` (entitlements) is generated from `project.yml`. Edit `project.yml`, never `Support/`.

**File map:**
| File | What's in it |
|---|---|
| `PitLane/Core/Rules.swift` | Pure game rules, no UI, no storage: `BikePart`, `BikeModel.lineup`, `FailCost`, `Garage` (`buildMinutes`, `bikesBuilt`, `streak`, `bestStreak`, `finish(minutes:)`, `add(minutes:)`, `crash(cost:)`), `violation(afterPrior:)` (first blocked-app open warns, the second crashes), `weekStart`, `Tone`/`Pace`/`pace(...)`, `shouldBlock(...)`, `PassKind`, `pitStopsLeft`, `paceMessage`, `hours()`. |
| `PitLane/Core/Store.swift` | `@MainActor @Observable final class Store` (`Store.shared`, the one instance the UI and intents share). `AppState` (`categories`, `sessions`, `active`, `garage`, `settings`, optional `pass` / `passes`), `ActiveSession` (`strict` = can't give up = BePresent's "Beast Mode"), `Pass` (pit stop 20 min ×3 a day, DM pass 5 min), `Settings` (`failCost`, `paceHour`, `recapHour`). Methods: `start`, `tick`, `startPass`, `endPass`, `logManual`, `giveUp`, `blockedAppOpened`, private `end(_:outcome:)`, `save()`. |
| `PitLane/Core/Reminders.swift` | Local notifications: pace nudges and the evening recap, with an `add(...)` helper. |
| `PitLane/BlockIntent.swift` | `BlockedAppOpenedIntent` (runs in the background) and the App Shortcuts: `StartSessionIntent`, `LogTimeIntent`, `PitStopIntent`, `DMPassIntent`, plus `CategoryEntity`. |
| `PitLane/PitView.swift` | Main screen: bike hero, streak row, stage strip, running session clock, break views, finished/crashed result, `openInstagramInbox()`. |
| `PitLane/Screens.swift` | `GarageView`, `GoalsView`, `CategoryEditor`, `LogView`, `LogTimeSheet`, `SettingsView`, `BlockingSetupView`, `CreditsView`. |
| `PitLane/LiveBridge.swift`, `Shared/Shared.swift`, `PitLaneWidgets/` | Live Activity, the widget snapshot through the App Group `group.com.dumi.pitlane`, and the widget extension. |
| `PitLaneTests/RulesTests.swift` | Swift Testing `@Test`s for the rules, plus a decode test that loads an old JSON save (around line 114). |

**A proven pattern to reuse:** `~/repos/days-without-a-fight/worker.js`, `notify()`. It sends cross-platform push alerts by POSTing JSON to `https://ntfy.sh/` (`{topic, title, message, tags, click}`), fire-and-forget, so a failed push never breaks the action.

---

# PART C: Build spec
## 0. Read first: the rules for whoever builds this

- **Read `CLAUDE.md` and `PRODUCT.md` first.**
  - Builds run only in GitHub Actions. There is no Mac.
  - A feature counts as done when `gh run list -L1` is green on `main`.
  - Visual checks come from the CI simulator screenshots.
- **Free Apple ID, sideloaded with SideStore.** That means:
  - No Screen Time API (FamilyControls / DeviceActivity).
  - No push notifications from Apple.
  - No background tasks you can rely on.
  - Blocking only works through the Shortcuts "App is opened" automation, which calls `BlockedAppOpenedIntent` (`PitLane/BlockIntent.swift`).
- **Rule 1: the bike is the score.** Do **not** copy BePresent's XP, points or coins. Every reward is paid in **build minutes**:
  - Add them with `Garage.add(minutes:)` when the reward should not touch the streak.
  - Use `Garage.finish(minutes:)` only for timed sessions.
  - Wherever BePresent shows "+10 XP", Pit Lane shows the part that will bolt on.
- **Game logic stays pure.** Put it in `PitLane/Core/Rules.swift`, with no UI and no storage, and add a `@Test` for it in `PitLaneTests/RulesTests.swift`. Each feature below names its test.
- **Saved data must keep loading.** Every new field in `AppState` must be **optional**, the same way `pass` and `passes` already are. A failed decode wipes D's whole save.
  - Extend the existing decode test (`RulesTests.swift`, around line 114) so an old JSON save still decodes.
- **No new dependencies.** Use URLSession, SwiftUI and AppIntents only.
- **Copy voice:** blunt racing slang (see `paceMessage` in `Rules.swift`).
- **Clean room: copy what BePresent does, never what it says.** Every label, button and sentence is written fresh in Pit Lane's voice. Part A quotes BePresent's text only so you know what the screen does: do not paste it. Before each commit, `grep -rni "bepresent\|nevermind\|i'll only open" PitLane PitLaneWidgets Shared` must print nothing. Screenshots in the vault are reference only and never go into the app.
- **Edge cases every feature tests** (on top of the tests each section names):
  - **Midnight and DST:** day keys come from `Calendar.current.startOfDay(for:)`, never from adding 86 400 s. Test an event at 23:59 and 00:01, and a day that is 23 h or 25 h long.
  - **Time zone change:** a day key written in one zone must not double-count or drop a day when the phone moves zone. Test one day across a zone change.
  - **Double tap:** every button that pays build minutes or sends an alert is idempotent. Test two calls in a row pay or send once.
  - **Offline and killed mid-action:** state is saved before any network call, so a crash or kill never loses a reward or an alert.
  - **Old save:** the decode test in `RulesTests.swift` still loads a save with none of the new fields.
- **Already in Pit Lane, so don't rebuild these:**
  - BePresent's "Beast Mode" is `ActiveSession.strict`.
  - BePresent's flame streak is `Garage.streak` / `bestStreak`.
  - Breaks are the pit stop and the DM pass.
  - The widget and Live Activity already exist.

## Feature table (the checklist)
Priority: must / should / could / skip. Size: S (an evening), M (a few evenings), L (a week or more). Set **Status** to `yes`, `partial: <what's missing>` or `no` in the same commit that builds the feature.

| # | Feature | Flow | Priority | Size | Status |
|---|---|---|---|---|---|
| 1 | Accountability partner over ntfy (iOS + Android) | F07 | must | M | no |
| 2 | Per-app open limits + shield screen | F02, F03 | must | L | no |
| 4 | Payout preview on the start sheet + Live Activity | F01 | should | S | no |
| 3 | Daily quest of three | F04 | should | M | no |
| 7 | Week strip + best day on home | F08 | should | S | no |
| 6 | Streak repair kit | F06 | should | S | no |
| 5 | Session templates + scheduled reminders | F05 | could | M | no |
| 8 | Hold-to-commit first launch | — | could | S | no |
| — | Strict session (BePresent "Beast Mode") | F01 | — | — | yes (`ActiveSession.strict`) |
| — | Global streak | F08 | — | — | yes (`Garage.streak`) |
| — | Weekly league, group boards, rewards shop, screen-time gauge, paywall | — | skip | — | skip (see Parked) |

---

## 1. Accountability partner that works on iOS and Android (must have, fix the cross-platform gap)

**What BePresent does:** it texts a contact when you break a blocking goal.

**The problem:** a partner on a different platform doesn't reliably get the alert. Pit Lane also can't send SMS silently: a sideloaded app has no SMS API, and `MFMessageComposeViewController` needs D to press Send every time. That defeats the point.

**The fix:** use **ntfy.sh**, which is free, needs no account and no server, and has apps for Android (Play Store / F-Droid) and iOS, plus a web app at ntfy.sh/app.
- Pit Lane POSTs to `https://ntfy.sh/`.
- The partner subscribes to a secret topic.
- It works the same whatever phone the partner has.
- The pattern is already proven in `~/repos/days-without-a-fight/worker.js` (`notify()`, around line 81). Pit Lane can call ntfy directly, so no Worker is needed.

### Data
Add to `Settings` (optional fields):
```swift
var partnerName: String?        // "Dragos"
var partnerTopic: String?       // "pitlane-" + 24 random [a-z0-9]; generated once and never shown in plain logs
var partnerAlerts: PartnerAlerts? // which events to send, default: crash + harsh pace
```
Add to `AppState` (optional): `var partnerOutbox: [PartnerAlert]?`, a queue for alerts that failed to send.

### Events to send
| Event | Where it happens | Message (racing voice, no private details) |
|---|---|---|
| Session crashed from a blocked app | `Store.blockedAppOpened()` → `.crash` | "D crashed a 45-min School session. Opened a blocked app twice." |
| Gave up on a session | `Store.giveUp()` | "D bailed on a 45-min session at 12 min." |
| Pace hits `.harsh` | Checked in `tick()`, **at most once per category per week** | "D is 6h behind on School this week." |
| (optional, off by default) Bike finished | `Garage.add` crosses a bike boundary | "D finished a Yamaha R1. 🏁" |

Put the event-to-text mapping in `Rules.swift` as `func partnerMessage(_ e: PartnerEvent) -> (title: String, body: String, tags: [String])`. That keeps it pure and testable.

### Sending
New file `PitLane/Core/Partner.swift` (~50 lines):
```swift
struct PartnerAlert: Codable, Equatable { var id: String; var title: String; var body: String; var tags: [String] }

enum Partner {
    /// ntfy JSON publish body (https://docs.ntfy.sh/publish/#publish-as-json).
    private struct Body: Encodable { let topic, title, message: String; let tags: [String]; let priority: Int }

    /// Never throws, never blocks a crash. 5 s cap so a background intent can await it.
    static func send(_ a: PartnerAlert, topic: String) async -> Bool {
        var r = URLRequest(url: URL(string: "https://ntfy.sh/")!)
        r.httpMethod = "POST"; r.timeoutInterval = 5
        r.httpBody = try? JSONEncoder().encode(Body(topic: topic, title: a.title, message: a.body, tags: a.tags, priority: 4))
        guard let (_, resp) = try? await URLSession.shared.data(for: r) else { return false }
        return (resp as? HTTPURLResponse)?.statusCode == 200
    }
}
```
- `Store` appends the alert to `partnerOutbox`, saves, then calls `flushPartner()`. That sends each queued alert and removes it once sending succeeds.
- Also call `flushPartner()` from `tick()`, so offline crashes go out the next time the app or intent runs.
- **Background case:** `BlockedAppOpenedIntent.perform()` runs in the background. After `store.blockedAppOpened()`, `await store.flushPartner()` before returning, with the 5 s timeout above. Otherwise the process can be suspended before the request leaves.
- Dedupe: give each alert an `id` (the session record id, or `"pace-<category>-<weekStart>"`) and never queue the same id twice.

### Setup screen (in `SettingsView` → new "Accountability partner" section)
1. A name field.
2. A **"Invite partner"** button. If no topic exists it generates one, then opens a `ShareLink` with this text:
   > "I'm using Pit Lane to stop scrolling. You'll get a ping when I crash a session. Install **ntfy** (Android: Play Store/F-Droid · iPhone: App Store) and subscribe to topic **pitlane-xxxx**. Or open https://ntfy.sh/pitlane-xxxx in any browser."

   D sends it once with any messenger. The partner's platform doesn't matter.
3. **"Send test ping"**: sends "Test from Pit Lane 🏁" and shows ✓ or ✗ with the HTTP result.
4. Toggles for each event type.
5. **"Reset link"**: makes a new topic, so the old partner stops getting alerts.
6. Fallback for a partner who won't install anything: a **"Confess by SMS"** button on the crash result screen (`PitView`, the "Crashed. Streak reset." state). It opens `sms:<number>&body=<message>` for D to send by hand. That works to Android and iPhone alike, but it is manual, so it is not the main path.

### Privacy
Anyone who knows the topic can read the alerts. Keep messages to category, minutes and outcome. Never include notes, app lists or locations.

### Done when
- `partnerMessage` has a unit test.
- The outbox dedupe has a unit test, including: the same crash queued twice sends once, and a failed send stays queued while a successful one is removed.
- A test that the harsh-pace alert fires once per category per week, also across the Monday rollover.
- The old-save decode test still passes.
- A CI build is green.
- D presses "Send test ping" and the partner receives it on an **Android** phone and on an iPhone.

---

## 2. App Intentions: "only open Instagram N times a day" (high value)

**What BePresent does:** "I'll only open Instagram **10× a day** for **5 min** each time", for chosen days. Opening the app shows: *"Open Instagram? Don't open this app more than 10 times today · 7/10 opens today · 3 day streak 🔥"* with **Nevermind** as the main (blue) button and **Open Instagram** as the grey one.

**How to do it in Pit Lane (outside sessions; inside a session the existing crash rules still apply):**
1. Add an optional parameter `@Parameter(title: "App") var app: String?` to `BlockedAppOpenedIntent`.
   - D makes one Shortcuts automation per app and types its name ("Instagram").
   - Update the steps in `BlockingSetupView`.
2. Data, optional fields in `AppState`:
   ```swift
   struct Intention: Codable, Identifiable { var id = UUID(); var app: String; var opensPerDay: Int; var minutesPerOpen: Int; var days: Set<Int> /*1...7*/ }
   var intentions: [Intention]?
   var opens: [String: [Date]]?          // app -> open timestamps (keep only last 8 days)
   var allowUntil: [String: Date]?       // app -> end of the current allowed window
   var pendingShield: String?            // app the shield should show for
   ```
3. Logic, pure, in `Rules.swift`:
   ```swift
   enum ShieldDecision { case allow, ask(used: Int, cap: Int), block }
   func shield(app: String, intention: Intention?, opensToday: Int, allowUntil: Date?, now: Date, onPass: Bool, inSession: Bool) -> ShieldDecision
   ```
   - In a session → current behaviour, unchanged.
   - On a pass, or inside `allowUntil` → `.allow`. This also stops the loop that would start when Pit Lane opens Instagram again.
   - Intention not active today → `.allow`.
   - Opens used ≥ cap → `.block` (the shield shows "0 left today", and only the stay button works).
   - Otherwise → `.ask`.
4. The intent returns `true` for `.ask` and `.block` and sets `pendingShield = app`. The shortcut then opens Pit Lane.
5. When Pit Lane opens with `pendingShield` set, it shows a full-screen **ShieldView**:
   - Dark, with the bike render behind it.
   - Text, in Pit Lane's voice: "Instagram again? 7 of 10 stops used · clean run 3 days".
   - **"Stay on track"** is the big red primary button. It clears `pendingShield` and pays **+1 build minute** as a small reward for resisting. Rate-limit that reward to 10 a day, and pay it once per shield even on a double tap.
   - "Open anyway" is small and grey. It records the open, sets `allowUntil = now + minutesPerOpen`, and opens the app through its URL scheme. A double tap records one open, not two. Keep a small map (`instagram://`, `tiktok://`, `youtube://`, `twitter://`, `fb://`, `snapchat://`) and reuse the approach in `PitView.openInstagramInbox()`. If an app is missing from the map, show "Go open it yourself, you have 5 min".
6. Per-intention streak: the number of consecutive active days with opens ≤ cap. Compute it from `opens` with a pure function. No stored counter, so it can't drift.
7. **No loosening on the spot** (the review loophole, see Part A). When an edit **raises** a cap, adds minutes, switches a day off or deletes an intention, it only takes effect **tomorrow**. Store it as `var pendingEdit: Intention?` plus `var editFrom: Date?` on the intention. Edits that **tighten** apply right away. The sheet says so: "Looser plan starts tomorrow. Today you race what you set." Pure function `effectiveIntention(_:now:) -> Intention`, with tests for both directions and the midnight switch.
8. **Time's-up warning.** When "Open anyway" sets `allowUntil`, schedule one local notification 1 min before it ends ("1 min left on Instagram. Box box."), using the `add(...)` helper in `Reminders.swift`. Pit Lane can't close another app, so the warning is all it can do. Replace the pending warning if a new window starts.
9. UI: an "Intentions" section in `GoalsView`. It holds cards (app name, "7 of 10 stops") and an edit sheet. Keep the idea of an editor that reads as one sentence with tappable blanks, but write Pit Lane's own sentence: "**[app]** gets **[N]** pit stops a day, **[M]** min each", plus M–S day toggles.

**Tests:** every branch of `shield(...)`; the intention streak across a missed day; old-save decode. Edge cases:
- **The loop:** Pit Lane opening Instagram fires the automation again. The second call inside `allowUntil` must return `.allow` and must not count a second open.
- **Midnight:** an open at 23:59 counts for that day, one at 00:01 for the next, and the count resets at midnight, not 24 h after the first open.
- **Day toggles:** an intention that is off today returns `.allow` even if yesterday's cap was hit.
- **Unknown app name:** an automation sending an app with no intention returns `.allow`, and a name differing only in case ("instagram") matches.

---

## 3. Daily Quest: three small tasks a day (medium value, cheap)

**What BePresent does:** a "Daily Quest 0/3" card with a progress bar and three rows that turn green and get struck through when done: Yesterday's Review · Tip of the Day · Present Session.

**Pit Lane version:** a card on `PitView` under the hero. Paying in **build minutes** fits the bike principle.
1. **Yesterday's lap**: a sheet showing yesterday's focus minutes per category against the daily share of each weekly goal, crashes, and intention opens. Done when the sheet is dismissed.
2. **Pit board** (tip of the day): about 30 one-screen tips in racing voice. Store them as a static array in `Rules.swift` and pick one with `dayOfYear % count`. Example: "1% faster every lap. Don't cut scrolling 90% on day one. Beat yesterday."
3. **Get on track**: finish one timed session of at least 25 minutes today.
- All three done → **+10 build minutes** (`Garage.add`), once per day.
- Data: `var questDone: [String: Set<Int>]?`, keyed by `yyyy-MM-dd`. Keep only the last 7 days.
- Test: the reward pays once per day, and not until all three are done. Also: a task finished at 23:59 and the last one at 00:01 does not complete either day's quest, and the 7-day cleanup never deletes today.

---

## 4. Show the payout before you start (cheap, high impact)

BePresent shows "You'll earn ⚡10 XP for this session" on the start sheet and in the duration picker, and the reward grows with length. Pit Lane's start sheet should show **what will bolt on**, for example "45 min → Engine done + 15 min into Suspension", and update it live as the minutes change.
- Pure function `payoutPreview(garage:minutes:) -> String` in `Rules.swift`, with a test.
- Also show it in the Live Activity's expanded view.

---

## 5. Session templates and scheduled sessions (medium)

**What BePresent does:** a list of one-tap "Ideas", each with emoji, name, time range and reward: Morning Ninja 06:00–08:30, Night Mode 22:00–05:00, Dinner Time 18:30–19:30, Weekend Warrior 12:30–18:00, Workout Sesh 07:30–08:30, Daily Meditation 09:00–09:15.

**Pit Lane version.** There's no Screen Time API, so a schedule means one of two things:
- **(a)** A Shortcuts **Time of Day** personal automation set to "Run Immediately", running the existing `StartSessionIntent` with minutes and a goal. This is the only way that starts a session without a tap.
- **(b)** A local notification at the start time, "🏁 Morning grind starts now", that deep-links into the start sheet with the values filled in.

Build it like this:
- `struct Schedule: Codable { emoji, name, startHour, startMinute, minutes, categoryID, weekdays }`, stored as `var schedules: [Schedule]?`.
- `Reminders.reschedule` adds one repeating notification per schedule weekday, using the `add(...)` helper that already exists.
- A templates list with racing names and the bolt-on preview from §4: "Quali (06:00 · 2h30)", "Night garage lock (22:00)", "Gym lap (07:30 · 1h)".
- `BlockingSetupView` gets a short section on how to set up option (a).

---

## 6. Streak forgiveness (cheap)

BePresent has "Restore Streak" (you request it per intention) and "Reset Daily Record". Losing a long streak to one slip is the moment people quit.
- Earn **1 repair kit** per finished bike, up to 2. Store it as `var repairKits: Int?` on `Garage`.
- For **24 h** after a crash, the crash screen offers "Use repair kit: keep streak N".
  - Store the streak from before the crash as `var lastLostStreak: Int?` and `var lostAt: Date?` on `Garage`.
  - The kit does **not** give back the lost build minutes. Stakes stay real.
- Test: the kit only works within 24 h, never twice for the same crash, and never goes negative.

---

## 7. Week strip and daily record on the home screen (cheap, visual)

BePresent's home screen opens with a sliding row of day pills (Sat 05 · Sun 06 · **Mon 07** · Tue 08 …), each with a ✓ circle, plus a "Time Blocked today" flip clock with "No record set yet" / your best day.
- On `PitView`: 7 small day pills for Mon–Sun. A pill is filled red if that day had at least one finished session and outlined if not. Today is highlighted.
- Under it: "Today 1h 40m · best day 4h 10m". Best day is computed from `sessions` plus manual logs.
- Pure function `dayTotals(sessions:week:) -> [Int]`, with a test.

---

## 8. First-launch pledge (optional, low effort)

BePresent's sign-up shows your usage projected over a lifetime, then asks you to **press and hold to pledge**. For a single user, only the pledge is worth building:
- On first launch, show "Hold to commit: I race, I don't scroll" with a 2 s `onLongPressGesture` ring and haptic, then the goals screen.
- Store `pledgedAt` (optional).
- Skip the lifetime-projection screen, because Pit Lane can't read Screen Time data.

---

## Parked: reviewed and left out on purpose

| BePresent feature | Why not now |
|---|---|
| Weekly league (30 people, top 20 promoted, Bronze → …) | Needs a server and other users. If friends join later, reuse the days-without-a-fight Cloudflare Worker + Durable Object pattern. |
| Group leaderboards (Frens / Study Buds / Family) | Same reason as the league. |
| Points → sponsored rewards shop (Headspace, Whoop…) | No sponsors. The garage of bikes already is the rewards shelf. |
| Today's screen-time gauge vs a daily goal, category exclusions | Needs the Screen Time API, which a free Apple ID doesn't get. Intention open counts (§2) are the stand-in. |
| Family plan / paywall | Free app for D. |
| Block "All apps" vs "Specific apps" | Shortcuts automations are per-app anyway. |

## Build order
1 → 2 → 4 → 3 → 7 → 6 → 5 → 8. Feature 1 is the one D asked to have fixed. One commit per feature, CI green before starting the next.
