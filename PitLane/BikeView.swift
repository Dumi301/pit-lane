import SwiftUI

/// Generic sportbike drawn from primitives. Parts light up as the build progresses.
struct BikeView: View {
    var buildMinutes: Int

    private var done: Int { buildMinutes / Garage.minutesPerPart }
    private var partial: Double { Double(buildMinutes % Garage.minutesPerPart) / Double(Garage.minutesPerPart) }

    private func style(_ part: BikePart) -> Color {
        part.rawValue < done ? Theme.red : part.rawValue == done ? .white.opacity(0.25 + 0.5 * partial) : .white.opacity(0.12)
    }

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let r = h * 0.22
            let rear = CGPoint(x: w * 0.22, y: h * 0.72), front = CGPoint(x: w * 0.78, y: h * 0.72)

            // wheels
            for c in [rear, front] {
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(style(.wheels)), lineWidth: r * 0.28)
            }
            // frame: swingarm + trellis + fork
            var frame = Path()
            frame.move(to: rear); frame.addLine(to: CGPoint(x: w * 0.45, y: h * 0.55))
            frame.addLine(to: CGPoint(x: w * 0.66, y: h * 0.30)); frame.addLine(to: front)
            frame.move(to: CGPoint(x: w * 0.45, y: h * 0.55)); frame.addLine(to: CGPoint(x: w * 0.36, y: h * 0.33))
            ctx.stroke(frame, with: .color(style(.frame)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            // engine block
            ctx.fill(Path(roundedRect: CGRect(x: w * 0.40, y: h * 0.48, width: w * 0.18, height: h * 0.20), cornerRadius: 6), with: .color(style(.engine)))
            // fairings: tank + tail + nose
            var body = Path()
            body.move(to: CGPoint(x: w * 0.20, y: h * 0.30)); body.addLine(to: CGPoint(x: w * 0.36, y: h * 0.33))
            body.addLine(to: CGPoint(x: w * 0.50, y: h * 0.22)); body.addLine(to: CGPoint(x: w * 0.66, y: h * 0.24))
            body.addLine(to: CGPoint(x: w * 0.80, y: h * 0.40)); body.addLine(to: CGPoint(x: w * 0.66, y: h * 0.46))
            body.addLine(to: CGPoint(x: w * 0.40, y: h * 0.42)); body.closeSubpath()
            ctx.fill(body, with: .color(style(.fairings)))
        }
        .accessibilityLabel("Bike build: \(done) of 4 parts")
    }
}
