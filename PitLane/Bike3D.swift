import SwiftUI
import SceneKit

/// Live 3D bike from PitLane/Models/<bike>.usdz (art/garage.py export: step_00 = stand, step_01...step_40).
/// At rest every step still to come is a ghost. Touch explodes it and the camera orbits; after a few idle
/// seconds it snaps back. The step being built fills in block by block with a soft red glow.
struct Bike3D: UIViewRepresentable {
    let bike: String
    /// Built steps, fraction included: 12.4 = steps 1...12 done, step 13 at 40 %.
    let steps: Double
    /// A session is running: only then does the part being built glow and pulse (and keep the GPU awake).
    var building = false
    /// Told when the bike flies apart or snaps back, so the page can give it room.
    var onExplode: (Bool) -> Void = { _ in }

    static let stepCount = 40

    static func url(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext)
            ?? Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Models")
    }
    static func available(_ bike: String) -> Bool { url(bike, "usdz") != nil }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let c = context.coordinator
        let v = SCNView()
        v.backgroundColor = UIColor(Theme.carbon)
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 30                   // a showroom, not a game: half the battery
        v.allowsCameraControl = true
        v.defaultCameraController.interactionMode = .orbitTurntable
        v.defaultCameraController.target = Coordinator.centre
        // One finger turns it (SceneKit's own pan, capped at one finger); two fingers move it (ours, below).
        v.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.forEach { $0.maximumNumberOfTouches = 1 }
        let move = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.move(_:)))
        move.minimumNumberOfTouches = 2
        move.delegate = c
        v.addGestureRecognizer(move)
        let touch = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.touch(_:)))
        touch.minimumPressDuration = 0
        touch.cancelsTouchesInView = false
        touch.delegate = c
        v.addGestureRecognizer(touch)
        c.view = v
        c.onExplode = onExplode
        c.apply(steps, building: building)
        // The 17 MB model parses off the main thread, so the screen never freezes on launch.
        let url = Bike3D.url(bike, "usdz")
        Task {
            let box = await Task.detached(priority: .userInitiated) { SceneBox(url.flatMap { try? SCNScene(url: $0) }) }.value
            c.attach(box.scene ?? SCNScene(), to: v)
        }
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        context.coordinator.onExplode = onExplode
        context.coordinator.apply(steps, building: building)
    }

    /// Carries a freshly parsed scene from the loader thread to the main actor; nothing else touches it meanwhile.
    final class SceneBox: @unchecked Sendable {
        let scene: SCNScene?
        init(_ scene: SCNScene?) { self.scene = scene }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        static let centre = SCNVector3(0, 0.55, 0)
        weak var view: SCNView?
        var onExplode: (Bool) -> Void = { _ in }
        let camera = SCNNode()
        private var home = SCNMatrix4Identity
        private var parts: [SCNNode] = []                 // index 0 = step 1
        private var rest: [SCNVector3] = [], out: [SCNVector3] = []
        private var real: [ObjectIdentifier: [SCNMaterial]] = [:]
        private var dissolve: [ObjectIdentifier: [SCNMaterial]] = [:]
        private var ghostCopy: SCNNode?
        private var shown = -1                            // built count the materials were last set for
        private var latest: (steps: Double, building: Bool) = (0, false)
        private var lastFill: (built: Int, frac: Float, building: Bool)?   // what the shader was last given
        private var exploded = false
        private var idle: Task<Void, Never>?

        private lazy var ghost: SCNMaterial = {
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.blendMode = .add
            m.writesToDepthBuffer = false
            m.isDoubleSided = true
            m.shaderModifiers = [.fragment: """
                #pragma body
                float f = 1.0 - abs(dot(normalize(_surface.normal), normalize(_surface.view)));
                _output.color = float4(float3(0.75, 0.85, 1.0) * (0.03 + 0.35 * f * f), 1.0);
                """]
            return m
        }()

        func attach(_ scene: SCNScene, to v: SCNView) {
            scene.background.contents = UIColor(Theme.carbon)
            scene.lightingEnvironment.contents = Bike3D.url("garage_env", "jpg").flatMap { UIImage(contentsOfFile: $0.path) }
            scene.lightingEnvironment.intensity = 1.2
            let key = SCNNode(); key.light = SCNLight(); key.light!.type = .directional; key.light!.intensity = 900
            key.eulerAngles = SCNVector3(-Float.pi / 2.4, 0.3, 0)
            scene.rootNode.addChildNode(key)

            // Same shot as the stills: front three-quarter, 52° off the nose, hip height, 70 mm lens.
            camera.camera = SCNCamera()
            camera.camera!.projectionDirection = .horizontal
            camera.camera!.fieldOfView = 28.8
            camera.camera!.zNear = 0.05
            let az = Float(52 * Double.pi / 180), d: Float = 5.2
            camera.position = SCNVector3(cos(az) * d, 0.95, sin(az) * d)
            camera.look(at: Self.centre)
            home = camera.transform
            scene.rootNode.addChildNode(camera)

            parts = (1...Bike3D.stepCount).compactMap { scene.rootNode.childNode(withName: String(format: "step_%02d", $0), recursively: true) }
            rest = parts.map(\.position)
            out = parts.map(Self.explodedPosition)
            for p in parts {
                p.enumerateHierarchy { n, _ in
                    guard let g = n.geometry else { return }
                    real[ObjectIdentifier(g)] = g.materials
                    dissolve[ObjectIdentifier(g)] = g.materials.map(Self.dissolving)
                }
            }
            v.scene = scene
            v.pointOfView = camera
            apply(latest.steps, building: latest.building)
        }

        /// Fragments appear in ~1.7 cm blocks (model space, so they hold still while you orbit), in random
        /// order as `fill` goes 0 -> 1. Fresh blocks glow red, and the whole part breathes while it builds.
        private static func dissolving(_ m: SCNMaterial) -> SCNMaterial {
            let d = m.copy() as! SCNMaterial
            d.shaderModifiers = [.fragment: """
                #pragma arguments
                float fill;
                float glow;
                #pragma body
                float3 p = (scn_node.inverseModelViewTransform * float4(_surface.position, 1.0)).xyz;
                float n = fract(sin(dot(floor(p * 60.0), float3(12.9898, 78.233, 37.719))) * 43758.5453);
                if (n > fill) { discard_fragment(); }
                float pulse = 0.6 + 0.4 * sin(scn_frame.time * 3.0);
                float fresh = 1.0 - smoothstep(0.0, 0.1, fill - n);
                _output.color.rgb += float3(1.0, 0.25, 0.15) * (fresh * 1.2 + 0.15) * pulse * glow;
                """]
            d.setValue(NSNumber(value: Float(0)), forKey: "fill")   // always Float: SceneKit drops a uniform whose type changes
            d.setValue(NSNumber(value: Float(0)), forKey: "glow")
            return d
        }

        func apply(_ steps: Double, building: Bool) {
            latest = (steps, building)
            guard !parts.isEmpty else { return }
            let built = min(parts.count, max(0, Int(steps)))
            let frac = built < parts.count ? steps - Double(built) : 0
            if built != shown {
                shown = built
                ghostCopy?.removeFromParentNode(); ghostCopy = nil
                for (i, p) in parts.enumerated() {
                    p.enumerateHierarchy { n, _ in
                        guard let g = n.geometry else { return }
                        let id = ObjectIdentifier(g)
                        g.materials = i < built ? real[id] ?? [] : i == built ? dissolve[id] ?? [] : [ghost]
                    }
                }
                if built < parts.count {                      // the building step's unbuilt blocks stay ghost
                    let copy = parts[built].clone()
                    copy.enumerateHierarchy { n, _ in
                        guard let g = n.geometry?.copy() as? SCNGeometry else { return }
                        g.materials = [ghost]; n.geometry = g
                    }
                    copy.transform = SCNMatrix4Identity
                    parts[built].addChildNode(copy)
                    ghostCopy = copy
                }
            }
            // SwiftUI calls this every tick (the onExplode closure makes every Bike3D look new); touching a
            // material, even with the same value, makes SceneKit redraw, so only touch it on a real change.
            let fill = (built: built, frac: Float(frac), building: building)
            if let last = lastFill, last == fill { return }
            lastFill = fill
            if built < parts.count {
                parts[built].enumerateHierarchy { n, _ in
                    n.geometry?.materials.forEach {
                        $0.setValue(NSNumber(value: Float(frac)), forKey: "fill")
                        $0.setValue(NSNumber(value: Float(building ? 1 : 0)), forKey: "glow")
                    }
                }
            }
            view?.rendersContinuously = building && frac > 0  // the glow pulses only while a session builds
        }

        // MARK: touch -> explode, idle -> snap back

        @objc func touch(_ g: UILongPressGestureRecognizer) {
            switch g.state {
            case .began:
                idle?.cancel()
                if !exploded { explode(true) }
            case .ended, .cancelled, .failed:
                idle?.cancel()
                idle = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled else { return }
                    self?.explode(false)
                }
            default: break
            }
        }

        /// Two-finger drag slides the bike across the screen (the camera moves the other way), pinch still zooms.
        @objc func move(_ g: UIPanGestureRecognizer) {
            guard let v = view, g.state == .changed, let fov = camera.camera?.fieldOfView else { return }
            let d = g.translation(in: v); g.setTranslation(.zero, in: v)
            let dist = simd_distance(SIMD3<Float>(camera.worldPosition), SIMD3<Float>(v.defaultCameraController.target))
            let perPoint = 2 * dist * Float(tan(fov * .pi / 360)) / Float(max(v.bounds.width, 1))   // metres per point at the bike
            v.defaultCameraController.translateInCameraSpaceBy(x: -Float(d.x) * perPoint, y: Float(d.y) * perPoint, z: 0)
        }

        // The touch-to-explode press rides along with everything; the move pan only with SceneKit's own pinch,
        // so a two-finger drag on the bike moves the bike and not the page.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            g is UILongPressGestureRecognizer || other.view === g.view
        }

        private func explode(_ out: Bool) {
            exploded = out
            onExplode(out)
            SCNTransaction.begin()
            SCNTransaction.animationDuration = out ? 0.6 : 0.9
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            for (i, p) in parts.enumerated() { p.position = out ? self.out[i] : rest[i] }
            camera.camera?.fieldOfView = out ? 62 : 28.8          // zoom out so the flying parts stay in frame, side-on too
            if !out {
                view?.defaultCameraController.stopInertia()
                view?.defaultCameraController.target = Self.centre     // undo a two-finger move too
                view?.pointOfView?.transform = home
            }
            SCNTransaction.commit()
        }

        /// Exploded position in the part's parent space: 0.6 m up and out from the bike's middle, never into
        /// the floor (same rule as the stills). Worked out in world space, so the file's up-axis fix can't skew it.
        private static func explodedPosition(_ p: SCNNode) -> SCNVector3 {
            var lo = SIMD3<Float>(repeating: .greatestFiniteMagnitude), hi = -lo
            p.enumerateHierarchy { n, _ in
                guard n.geometry != nil else { return }
                let (a, b) = n.boundingBox
                for c in [a, b] {
                    let w = n.convertPosition(c, to: nil)
                    lo = simd_min(lo, SIMD3(w.x, w.y, w.z)); hi = simd_max(hi, SIMD3(w.x, w.y, w.z))
                }
            }
            let mid = (lo + hi) / 2
            var d = mid - SIMD3(centre.x, centre.y, centre.z)
            let len = simd_length(d)
            d = len > 1e-4 ? SIMD3(d.x, abs(d.y) + 0.35 * len, d.z) : SIMD3(0, 1, 0)
            let to = mid + simd_normalize(d) * 0.6
            guard let parent = p.parent else { return p.position }
            let a = parent.convertPosition(SCNVector3(mid.x, mid.y, mid.z), from: nil)
            let b = parent.convertPosition(SCNVector3(to.x, to.y, to.z), from: nil)
            return SCNVector3(p.position.x + b.x - a.x, p.position.y + b.y - a.y, p.position.z + b.z - a.z)
        }
    }
}
