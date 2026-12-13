import SwiftUI

// MARK: - The motion vocabulary
//
// Every animation in the app should be one of these, so the whole app moves
// with one hand. Pick by what the thing is doing, not by how it looks:
//
// | Token    | Spring (duration, bounce) | For                                                        |
// |----------|---------------------------|------------------------------------------------------------|
// | `snap`   | 0.25 s, 0.12              | Taps and toggles: press states, chips, ticks, scrubbing.   |
// | `settle` | 0.35 s, 0.15              | Something changing in place: a row growing, a value, a set |
// |          |                           | turning done, plates on the bar, a card reflowing.         |
// | `glide`  | 0.45 s, 0                 | Something travelling: pages, panels, a tray, a screen-     |
// |          |                           | level reveal, a staggered launch rise.                     |
// | `drop`   | 0.34 s, 0.22              | A heavy thing landing: a stamped headline, a weight or a   |
// |          |                           | plate set down. One small settle, about a pixel.           |
// | `bounce` | 0.6 s, 0.3                | Celebrations only: a record, a goal met. Never for UI.     |
//
// Not springs, because a fill or a draw must never overshoot:
//
// | `reveal` | ease out, 0.9 s           | One-time draws: a chart line, a ring filling, a count-up.  |
// | `fade`   | ease out, 0.2 s           | Small appear and disappear, and the Reduce Motion stand-in |
// |          |                           | for every token above.                                     |
// | `pulse`  | ease in-out 0.45 s, loops | Loaders only, while work is running. Stops under Reduce    |
// |          |                           | Motion.                                                    |
//
// All the springs can be interrupted: retargeting one mid-flight keeps its
// velocity, so a quick second tap never jumps.
//
// Reduce Motion: run tokens through `Motion.animation(_:reduceMotion:)`,
// `Motion.perform(_:reduceMotion:_:)` or `.sprintAnimation(_:value:)`, which
// swap any travel for `fade` and give UI tests (-uiTesting) no animation.
//
// The older names stay as exact aliases: `calm` is `glide`, `brisk` is
// `settle`, `celebrate` is `bounce`. EquipmentMotion keeps its own, slightly
// heavier, physical timings for the rendered gear.

/// The app's named springs and timings. See the table above.
enum Motion {
    /// Taps and toggles. 0.25 s, a touch of bounce.
    static let snap = Animation.spring(duration: 0.25, bounce: 0.12)
    /// Something changing in place. 0.35 s, a little bounce.
    static let settle = Animation.spring(duration: 0.35, bounce: 0.15)
    /// Something travelling across the screen. 0.45 s, no bounce.
    static let glide = Animation.spring(duration: 0.45, bounce: 0)
    /// A heavy thing landing: quick, with one tiny damped settle.
    static let drop = Animation.spring(duration: 0.34, bounce: 0.22)
    /// Celebrations only (a record, a goal met).
    static let bounce = Animation.spring(duration: 0.6, bounce: 0.3)

    /// One-time draws and fills that must not overshoot.
    static let reveal = Animation.easeOut(duration: 0.9)
    /// Small appear and disappear; the Reduce Motion stand-in for everything.
    static let fade = Animation.easeOut(duration: 0.2)
    /// A loader's breathing, while work runs. Never decorative.
    static let pulse = Animation.easeInOut(duration: 0.45).repeatForever(autoreverses: true)

    /// Gap between items in a staggered entrance (the launch rise).
    static let stagger: Double = 0.055

    /// The press-down dip on anything tappable (`PressFeel`): quicker and a
    /// touch springier than `snap`.
    static let press = Animation.spring(duration: 0.22, bounce: 0.25)

    // MARK: Older names, kept as exact aliases

    /// Same as `glide`.
    static let calm = glide
    /// Same as `settle`.
    static let brisk = settle
    /// Same as `bounce`.
    static let celebrate = bounce

    /// UI tests pass -uiTesting so nothing animates while queries run.
    #if DEBUG || targetEnvironment(simulator)
    static let uiTesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")
    #else
    static let uiTesting = false
    #endif

    // MARK: Accessibility

    /// The animation to run: none under UI tests, `fade` under Reduce Motion,
    /// otherwise `base`.
    static func animation(_ base: Animation, reduceMotion: Bool) -> Animation? {
        if uiTesting { return nil }
        return reduceMotion ? fade : base
    }

    /// `withAnimation` with the Reduce Motion and UI-test rules applied.
    /// Read `reduceMotion` from `@Environment(\.accessibilityReduceMotion)`.
    @discardableResult
    static func perform<Result>(_ base: Animation, reduceMotion: Bool, _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(animation(base, reduceMotion: reduceMotion), body)
    }
}

/// Applies a motion token to changes of `value`, reading Reduce Motion
/// from the environment.
struct SprintAnimation<Value: Equatable>: ViewModifier {
    let base: Animation
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(Motion.animation(base, reduceMotion: reduceMotion), value: value)
    }
}

extension View {
    /// `.animation(_:value:)` with a motion token, swapped for a fade under
    /// Reduce Motion and dropped under UI tests.
    ///
    ///     .sprintAnimation(Motion.snap, value: isOn)
    func sprintAnimation<Value: Equatable>(_ token: Animation, value: Value) -> some View {
        modifier(SprintAnimation(base: token, value: value))
    }
}
