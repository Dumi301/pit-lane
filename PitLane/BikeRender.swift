import SwiftUI
import UIKit

/// Stage renders shipped in PitLane/Renders: `<bike>_<stage>.jpg`, one per chapter: 0 = all ghost, 6 = finished.
@MainActor
enum Renders {
    private static var cache: [String: UIImage] = [:]

    static func image(_ bike: String, _ stage: Int) -> UIImage? {
        let name = "\(bike)_\(min(6, max(0, stage)))"
        if let hit = cache[name] { return hit }
        let url = Bundle.main.url(forResource: name, withExtension: "jpg")
            ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "Renders")
        guard let url, let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache[name] = img
        return img
    }
}

/// The bike on the stand. `building` (0...1) fades in the part being worked on, so a running
/// session visibly puts the next part on. A new stage arrives with a bolt-on punch + haptic.
struct BikeRender: View {
    let bike: BikeModel
    let stage: Int
    var building: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flash = false

    var body: some View {
        ZStack {
            layer(stage)
                .id(stage)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .scale(scale: 1.05).combined(with: .opacity), removal: .opacity))
            if stage < 6, building > 0 {
                layer(stage + 1).opacity(building * 0.9)
            }
            // Bolt-on flash: a quick white wash that falls off.
            Color.white.opacity(flash ? 0.35 : 0).blendMode(.plusLighter).allowsHitTesting(false)
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipped()
        .animation(.spring(duration: 0.8, bounce: 0.25), value: stage)
        .sensoryFeedback(.impact(weight: .heavy), trigger: stage)
        .onChange(of: stage) { old, new in
            guard new > old || (old == 6 && new == 0), !reduceMotion else { return }
            flash = true
            withAnimation(.easeOut(duration: 0.6)) { flash = false }
        }
        .accessibilityElement()
        .accessibilityLabel("\(bike.make) \(bike.model), \(stage) of 6 chapters built")
    }

    @ViewBuilder private func layer(_ s: Int) -> some View {
        if let img = Renders.image(bike.id, s) {
            Image(uiImage: img).resizable().scaledToFill()
        } else {
            Theme.carbon
        }
    }
}
