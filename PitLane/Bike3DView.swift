import SwiftUI
import RealityKit

/// The bike on the stand, in 3D (Bike.usdz, built by art/sportbike.py).
/// Finished parts are solid, the part being built fades in, future parts are a ghost.
/// Falls back to the 2D BikeView if the model can't load.
struct Bike3DView: View {
    var buildMinutes: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var failed = false
    @State private var yaw: Float = -0.7
    @State private var drag: Float = 0

    private var done: Int { buildMinutes / Garage.minutesPerPart }
    private var partial: Float { Float(buildMinutes % Garage.minutesPerPart) / Float(Garage.minutesPerPart) }

    private func opacity(_ part: BikePart) -> Float {
        part.rawValue < done ? 1 : part.rawValue == done ? 0.2 + 0.6 * partial : 0.07
    }

    var body: some View {
        if failed {
            BikeView(buildMinutes: buildMinutes)
        } else {
            TimelineView(.animation(paused: reduceMotion)) { tl in
                let spin = reduceMotion ? 0 : Float(tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)) * 0.25
                RealityView { content in
                    content.camera = .virtual
                    guard let bike = try? await Entity(named: "Bike") else { failed = true; return }
                    // Center the model and fit its length to 1.6 m, so any bike file drops in.
                    let b = bike.visualBounds(relativeTo: nil)
                    let s = 1.6 / max(b.extents.x, 0.01)
                    bike.scale = .init(repeating: s)
                    bike.position = -b.center * s
                    let pivot = Entity()
                    pivot.name = "pivot"
                    pivot.addChild(bike)
                    content.add(pivot)

                    let cam = PerspectiveCamera()
                    cam.camera.fieldOfViewInDegrees = 28
                    cam.look(at: [0, -0.05, 0], from: [0, 0.55, 3.6], relativeTo: nil)
                    content.add(cam)
                    let lights: [(SIMD3<Float>, Float)] = [([2, 3, 2.5], 4000), ([-2.5, 1.5, -1], 1500)]
                    for (from, lux) in lights {
                        let light = DirectionalLight()
                        light.light.intensity = lux
                        light.look(at: .zero, from: from, relativeTo: nil)
                        content.add(light)
                    }
                } update: { content in
                    guard let pivot = content.entities.first(where: { $0.name == "pivot" }) else { return }
                    pivot.orientation = simd_quatf(angle: yaw + drag + spin, axis: [0, 1, 0])
                    for part in BikePart.allCases {
                        pivot.findEntity(named: String(describing: part))?.components.set(OpacityComponent(opacity: opacity(part)))
                    }
                }
            }
            .gesture(DragGesture()
                .onChanged { drag = Float($0.translation.width) * 0.012 }
                .onEnded { _ in yaw += drag; drag = 0 })
            .accessibilityElement()
            .accessibilityLabel("Bike build: \(done) of 4 parts")
        }
    }
}
