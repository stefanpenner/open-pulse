import SwiftUI

struct IntensityWaveView: View {
    let strength: Int
    let effectiveStrength: Int?
    let accentColor: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var waveHeight: CGFloat = 48

    private var amplitude: Double {
        Double(effectiveStrength ?? strength) / 9.0
    }

    var body: some View {
        Group {
            if reduceMotion {
                // Static curve — no continuous TimelineView animation
                waveCanvas(phaseOffset: 0)
            } else {
                // Calm motion budget (R46): slower than gadget UI — still.softStart feel
                TimelineView(.animation) { timeline in
                    let date = timeline.date.timeIntervalSinceReferenceDate
                    waveCanvas(phaseOffset: date * 1.15)
                }
            }
        }
        .frame(height: waveHeight)
        // Soft horizontal edge fade so the wave dissolves cleanly into the background.
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .white, location: 0.14),
                    .init(color: .white, location: 0.86),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        // Decorative wave — StrengthCardView owns intensity VoiceOver announcements.
        .accessibilityHidden(true)
    }

    private func waveCanvas(phaseOffset: Double) -> some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let midY = size.height / 2
            let amp = amplitude * midY * 0.78

            // Secondary harmonic wave for calm organic depth
            var secondary = Path()
            for x in stride(from: 0, through: size.width, by: 2) {
                let nx = x / size.width
                let y = midY + amp * 0.58 * sin(nx * Double.pi * 3.0 - phaseOffset * 0.75 + 1.1)
                if x == 0 {
                    secondary.move(to: CGPoint(x: x, y: y))
                } else {
                    secondary.addLine(to: CGPoint(x: x, y: y))
                }
            }
            context.stroke(secondary, with: .color(accentColor.opacity(0.24)), lineWidth: 1.25)

            // Primary wave
            var path = Path()
            for x in stride(from: 0, through: size.width, by: 1) {
                let normalizedX = x / size.width
                let angle = normalizedX * Double.pi * 4.0 + phaseOffset
                let y = midY + amp * sin(angle)
                if x == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }

            var fillPath = path
            fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
            fillPath.addLine(to: CGPoint(x: 0, y: size.height))
            fillPath.closeSubpath()
            context.fill(
                fillPath,
                with: .linearGradient(
                    Gradient(colors: [accentColor.opacity(0.18), Theme.accentCerulean.opacity(0.06), .clear]),
                    startPoint: CGPoint(x: size.width / 2, y: midY - amp),
                    endPoint: CGPoint(x: size.width / 2, y: size.height)
                )
            )
            context.stroke(
                path,
                with: .linearGradient(
                    Gradient(colors: [Theme.accentCerulean.opacity(0.75), accentColor.opacity(0.92), Theme.accentCerulean.opacity(0.75)]),
                    startPoint: CGPoint(x: 0, y: midY),
                    endPoint: CGPoint(x: size.width, y: midY)
                ),
                lineWidth: 1.9
            )
        }
    }
}
