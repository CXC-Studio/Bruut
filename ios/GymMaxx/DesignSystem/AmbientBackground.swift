import SwiftUI

/// The living backdrop every screen sits on: a slowly drifting mesh of the
/// brand colours over near-black. Liquid Glass bars and controls refract it,
/// which is what makes the glass read as glass.
struct AmbientBackground: View {
    /// Which colours lead. Screens pass the accent of their domain.
    var lead: Accent = .cyan
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            MeshGradient(width: 3, height: 3, points: points(at: t), colors: colors)
        }
        .overlay {
            // Fade to ink at the bottom so content stays legible and the
            // tab bar sits on a calmer field.
            LinearGradient(
                colors: [.clear, Palette.ink.opacity(0.35), Palette.ink.opacity(0.85)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }

    private var colors: [Color] {
        let lead = lead.color
        func dim(_ color: Color, _ amount: Double) -> Color { color.mix(with: Palette.ink, by: amount) }
        return [
            dim(lead, 0.45), dim(Palette.violet, 0.70), Palette.ink,
            dim(Palette.violet, 0.80), dim(lead, 0.82), dim(Palette.amber, 0.78),
            Palette.ink, dim(Palette.mint, 0.85), dim(Palette.violet, 0.88),
        ]
    }

    private func points(at t: TimeInterval) -> [SIMD2<Float>] {
        let a = Float(sin(t * 0.21)) * 0.10
        let b = Float(cos(t * 0.17)) * 0.10
        let c = Float(sin(t * 0.13 + 1.3)) * 0.08
        return [
            [0, 0], [0.5 + a, 0], [1, 0],
            [0, 0.42 + b], [0.5 + c, 0.48 + a], [1, 0.38 - c],
            [0, 1], [0.5 - b, 1], [1, 1],
        ]
    }
}

#Preview {
    AmbientBackground()
}
