import SwiftUI
import WidgetKit
import ActivityKit
import UIKit

private let carbon = Color(red: 0.035, green: 0.035, blue: 0.04)
private let red = Color(red: 0.91, green: 0.16, blue: 0.13)
private let amber = Color(red: 1.0, green: 0.72, blue: 0.18)

/// Small renders bundled with the extension: Thumbs/<bike>_<stage>.jpg.
private func thumb(_ bike: String, _ stage: Int) -> Image {
    let name = "\(bike)_\(min(6, max(0, stage)))"
    let url = Bundle.main.url(forResource: name, withExtension: "jpg")
        ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "Thumbs")
    if let url, let img = UIImage(contentsOfFile: url.path) { return Image(uiImage: img) }
    return Image(systemName: "wrench.and.screwdriver")
}

private struct StageBar: View {
    let stage: Int, partFraction: Double
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<6, id: \.self) { i in
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.12))
                        Capsule().fill(red).frame(width: g.size.width * (i < stage ? 1 : i == stage ? partFraction : 0))
                    }
                }
            }
        }
        .frame(height: 4)
    }
}

private let partNames = ["Frame", "Engine", "Suspension", "Wheels", "Exhaust", "Bodywork"]

// MARK: - Home screen

struct SnapshotEntry: TimelineEntry { let date: Date; let s: WidgetSnapshot }

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: .now, s: .init(stage: 2, partMinutes: 18, streak: 6)) }
    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: .now, s: WidgetSnapshot.read() ?? placeholder(in: context).s))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let s = WidgetSnapshot.read() ?? WidgetSnapshot()
        // The app reloads us on every change; refresh after a running session would end anyway.
        completion(Timeline(entries: [SnapshotEntry(date: .now, s: s)], policy: s.sessionEnd.map { .after($0) } ?? .never))
    }
}

struct PitWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let s: WidgetSnapshot
    var body: some View {
        let fraction = s.chapterFraction ?? Double(s.partMinutes) / 30
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                thumb(s.bikeID, s.stage).resizable().scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity).clipShape(.rect(cornerRadius: 8))
                StageBar(stage: s.stage, partFraction: fraction)
                HStack {
                    Text(s.stage < 6 ? partNames[s.stage] : "Finished").font(.caption.weight(.semibold))
                    Spacer()
                    Label("\(s.streak)", systemImage: "flame.fill").font(.caption.monospacedDigit()).labelStyle(.titleAndIcon)
                }
            }
            if family == .systemMedium {
                VStack(alignment: .leading, spacing: 8) {
                    if let b = s.onBreak {
                        Text(b).font(.caption.weight(.semibold)).foregroundStyle(amber)
                    } else if let end = s.sessionEnd, end > .now {
                        Text(timerInterval: Date.now...end, countsDown: true)
                            .font(.title2.weight(.bold).monospacedDigit().width(.condensed))
                    } else {
                        Text(s.bikeName).font(.headline.width(.expanded)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    ForEach(s.goals.prefix(3), id: \.name) { g in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(g.name).font(.caption2).lineLimit(1)
                                Spacer()
                                Text("\(g.done / 60)/\(g.goal / 60)h").font(.caption2.monospacedDigit())
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.white.opacity(0.12))
                                    Capsule().fill(g.behind ? red : .green).frame(width: geo.size.width * min(1, Double(g.done) / Double(max(1, g.goal))))
                                }
                            }
                            .frame(height: 3)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(.white)
        .containerBackground(carbon, for: .widget)
    }
}

struct PitWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PitWidget", provider: SnapshotProvider()) { PitWidgetView(s: $0.s) }
            .configurationDisplayName("Pit Lane")
            .description("The bike on the stand, your streak and this week's goals.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Live Activity

private struct ActivityTimer: View {
    let state: SessionActivity.ContentState
    var body: some View {
        if let left = state.pausedLeft {
            Text(String(format: "%02d:%02d", Int(left) / 60, Int(left) % 60))
        } else {
            Text(timerInterval: Date.now...max(.now, state.end), countsDown: true)
        }
    }
}

struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivity.self) { ctx in
            HStack(spacing: 14) {
                thumb(ctx.attributes.bikeID, ctx.state.stage).resizable().scaledToFill()
                    .frame(width: 112, height: 70).clipShape(.rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(ctx.state.breakLabel ?? "Building: \(ctx.state.partName)")
                        .font(.caption.weight(.semibold)).foregroundStyle(ctx.state.breakLabel == nil ? Color.secondary : amber)
                    ActivityTimer(state: ctx.state).font(.system(size: 36, weight: .bold).monospacedDigit().width(.condensed))
                    Text([ctx.attributes.goal, ctx.attributes.payout].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding()
            .foregroundStyle(.white)
            .activityBackgroundTint(carbon)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    thumb(ctx.attributes.bikeID, ctx.state.stage).resizable().scaledToFill()
                        .frame(width: 84, height: 52).clipShape(.rect(cornerRadius: 8))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ActivityTimer(state: ctx.state).font(.title.weight(.bold).monospacedDigit().width(.condensed))
                        .foregroundStyle(ctx.state.pausedLeft == nil ? .white : amber)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(ctx.state.breakLabel ?? ctx.attributes.payout ?? "\(ctx.attributes.bikeName) · \(ctx.state.partName)").font(.caption).foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: ctx.state.pausedLeft == nil ? "flag.checkered" : "pause.circle.fill").foregroundStyle(red)
            } compactTrailing: {
                ActivityTimer(state: ctx.state).monospacedDigit().frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "flag.checkered").foregroundStyle(red)
            }
            .keylineTint(red)
        }
    }
}

@main
struct PitLaneWidgetBundle: WidgetBundle {
    var body: some Widget {
        PitWidget()
        SessionLiveActivity()
    }
}
