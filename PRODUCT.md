# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users
One person, D: a student (BAC year) who also works and trains. Uses it on an iPhone (iOS 26) through the day: before a study block, mid-session when tempted by Instagram, and in the evening to check pace.

## Product Purpose
A focus timer with real stakes. Finished focus time builds a motorbike stage by stage; quitting or opening a blocked app crashes the session and costs build progress. Weekly hour goals per category (School / BAC, Work / money, Gym / body, editable) with reminders that get harsher the further behind D is. Success: D hits the weekly goals and spends less time scrolling.

## Positioning
Forest-style focus app, but free, with an allowlist via a Shortcuts automation, and the reward is a garage of photoreal superbikes built part by part (frame, engine, suspension, wheels, exhaust, bodywork).

## Operating Context
- Sideloaded through SideStore on a free Apple ID: no Screen Time API, no push. Blocking = Shortcuts "App is opened" automation calling the Blocked App Opened intent, "If Result is true → open Pit Lane".
- Built only in GitHub Actions (no Mac). Visual checks come from CI simulator screenshots.
- Breaks are real: a pit stop (20 min, 3 a day) pauses blocking and the session; a DM pass (5 min) lets D text on Instagram without crashing.
- D sometimes studies away from the timer and logs the time by hand afterwards.

## Capabilities and Constraints
- Timed sessions, manual time logging, pit stop + DM pass, weekly goals, local notifications, App Shortcuts, Live Activity + widget (planned in the original plan).
- Bike lineup: Yamaha R6, Kawasaki ZX-6R (stand-in for the ZX-4RR), Yamaha R1, BMW S1000RR, Ducati V4 SP, MV Agusta Brutale 1000 (stand-in for an F3/F4). Renders from Sketchfab models (CC BY / CC BY-NC-SA, credited in art/CREDITS.md) in a dark studio, each bike on a rear paddock stand.

## Brand Commitments
- Name: Pit Lane. Theme: motorbike garage. Copy voice: blunt, racing slang, escalates when behind ("Screentime is a sin").
- Direction chosen by D (2026-12-06): dark race telemetry, near-black, one racing red, big numerals, lap-timer feel, the bike render as the hero, an animation when a part bolts on.

## Evidence on Hand
Stage renders in ~/Pictures/pit-lane-renders/stages (shipped as JPEGs in PitLane/Renders). No other assets.

## Product Principles
- The bike is the score: every screen shows progress in parts, not abstract points.
- Stakes stay real, but breaks are honest: pausing beats cheating.
- One thumb, three seconds: start, log, or take a pit stop from the first screen.

*Inferred from the approved plan and D's answers on 2026-12-06; not a separate interview.*
