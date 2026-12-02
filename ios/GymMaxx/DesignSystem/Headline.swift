import SwiftUI
import UIKit

// MARK: - Stamped headlines
//
// The heavy condensed caps titles land like a stamp in steel: they appear a
// little too big, drop to size in about a third of a second with one tiny
// damped settle (`Motion.drop`, about a pixel), and one soft haptic plays
// as they make contact. Once per appearance of the screen: the modifier
// remembers it has played, so scrolling the title away and back (which
// fires onAppear again in lazy stacks and lists) never replays it. Opening
// the screen again builds a fresh view and plays it again; change `trigger`
// to replay on purpose (like the record moment's Replay).
//
// Use it on a few big moments only (the record moment, the Done title, a
// milestone), or it turns into a gimmick. For a letter-by-letter build use
// `LetterReveal`.
//
// Reduce Motion: no scale and no haptic; the title is simply there. UI tests
// (-uiTesting) show it at once. VoiceOver reads the text as usual: only its
// drawing is scaled.

/// Timings and feel of the stamp.
enum Stamp {
    /// How big the title starts, as a scale of its final size.
    static let startScale: CGFloat = 1.12
    /// How long after the drop starts the title reaches its size, when the
    /// haptic plays.
    static let contact: Duration = .milliseconds(140)
    /// The quick fade-in that runs alongside the drop, so it never flashes
    /// at full size first.
    static let appear = Animation.easeOut(duration: 0.08)

    private static let soft = UIImpactFeedbackGenerator(style: .soft)

    /// One soft tap as the title lands. Follows the Haptics setting.
    static func thud() {
        guard Feel.hapticsOn, !Motion.uiTesting else { return }
        soft.impactOccurred(intensity: 0.55)
        soft.prepare()
    }
}

/// Lands its content like a stamp, once per appearance. See `stampIn`.
struct StampIn: ViewModifier {
    var enabled: Bool
    var delay: Duration
    var anchor: UnitPoint
    var haptic: Bool
    var trigger: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The trigger value that has already played; nil until the first run.
    @State private var played: Int?
    @State private var visible = false
    @State private var landed = false

    private var still: Bool { !enabled || reduceMotion || Motion.uiTesting }

    func body(content: Content) -> some View {
        content
            .scaleEffect(still || landed ? 1 : Stamp.startScale, anchor: anchor)
            .opacity(still || visible ? 1 : 0)
            .task(id: trigger) { await play() }
    }

    private func play() async {
        guard !still else {
            played = trigger
            visible = true
            landed = true
            return
        }
        // Already played for this trigger: a scroll re-entry, or the screen
        // coming back from a pushed one. Stay put.
        if played == trigger { return }
        let replay: Bool = played != nil
        played = trigger
        if replay {
            // Hide it and let that frame land before stamping again.
            visible = false
            landed = false
            try? await Task.sleep(for: .milliseconds(20))
        }
        if delay > .zero { try? await Task.sleep(for: delay) }
        if Task.isCancelled {
            // Left before it landed: show it in place, never leave it hidden.
            visible = true
            landed = true
            return
        }
        withAnimation(Stamp.appear) { visible = true }
        withAnimation(Motion.drop) { landed = true }
        guard haptic else { return }
        try? await Task.sleep(for: Stamp.contact)
        if !Task.isCancelled { Stamp.thud() }
    }
}

extension View {
    /// Lands a display title like a stamp: a quick scale-down settle and one
    /// soft haptic, once per appearance, never on scroll re-entry, off under
    /// Reduce Motion.
    /// - Parameters:
    ///   - enabled: false leaves the view untouched (for shared headers
    ///     that stamp only on some screens).
    ///   - delay: wait this long after appearing, to land after other motion.
    ///   - anchor: the point that stays put while it shrinks; `.leading` for
    ///     a left-aligned title, `.center` for a centred one.
    ///   - haptic: false for a silent stamp, when another haptic plays at
    ///     the same moment (a record already has its own pattern).
    ///   - trigger: change it to play again.
    func stampIn(enabled: Bool = true,
                 delay: Duration = .zero,
                 anchor: UnitPoint = .leading,
                 haptic: Bool = true,
                 trigger: Int = 0) -> some View {
        modifier(StampIn(enabled: enabled, delay: delay, anchor: anchor, haptic: haptic, trigger: trigger))
    }
}
