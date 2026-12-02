import SwiftUI
import UIKit

/// Everything gives a little under your thumb: the moment a finger lands
/// the control dips to about 97% with the lightest soft tick, and springs
/// back when it lifts. Feedback on press-down, not release, is what makes a
/// control feel physical. The tick follows the Haptics setting and never
/// fires for a disabled control; under Reduce Motion the dip goes and the
/// tick stays. Inside a scroll view the system only presses a button once
/// the touch isn't a scroll, so scrolling past never ticks.
///
/// Use it on plain tappable rows, cards, chips and tiles. Number-pad keys
/// and the primary (`.sprint`) buttons keep their own feel.
struct PressFeel: ButtonStyle {
    /// How far it dips: small controls less, big cards more.
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        PressFeelBody(configuration: configuration, scale: scale)
    }

    private static let soft = UIImpactFeedbackGenerator(style: .soft)

    /// The lightest tap there is.
    static func tick() {
        guard Feel.hapticsOn, !Motion.uiTesting else { return }
        soft.impactOccurred(intensity: 0.35)
        soft.prepare()
    }
}

private struct PressFeelBody: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    let scale: CGFloat

    private var dips: Bool { configuration.isPressed && !reduceMotion && !Motion.uiTesting }

    var body: some View {
        configuration.label
            .scaleEffect(dips ? scale : 1)
            .animation(.spring(duration: 0.22, bounce: 0.25), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed, isEnabled { PressFeel.tick() }
            }
    }
}

extension View {
    /// Gives the buttons in this view the press-down dip and tick.
    func pressFeel() -> some View {
        buttonStyle(PressFeel())
    }
}
