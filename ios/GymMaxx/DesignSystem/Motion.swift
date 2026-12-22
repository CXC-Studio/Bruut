import SwiftUI
import UIKit

// MARK: - The motion vocabulary
//
// The app's one set of springs and timings. Pick by what the thing is
// doing, not by how it looks:
//
// | Token       | Value                  | For                                             |
// |-------------|------------------------|-------------------------------------------------|
// | `press`     | spring 0.20 s          | A finger going down on a control and lifting.   |
// | `change`    | spring 0.30 s          | Something changing in place: a row, a chip, a   |
// |             |                        | toggle, a switch's pick.                        |
// | `travel`    | spring 0.35 s          | Something crossing the screen: a page, a pad,   |
// |             |                        | the rest bar, a list scrolled to its place.     |
// | `roll`      | spring 0.32 s          | A number rolling to its new value.              |
// | `rollFast`  | spring 0.14 s          | A number stepped by a key, a rest's last three. |
// | `sweep`     | spring 0.26 s          | The green band across a set as it's logged.     |
// | `fill`      | spring 0.40 s          | Meters, bars and segments filling.              |
// | `land`      | spring 0.30 s, 0.25    | A plate or a medal set down: one small settle.  |
// | `celebrate` | spring 0.60 s, 0.30    | A record or a goal met. Never for UI.           |
// | `swing`     | response 0.62,         | The hanging medal, and nothing else.            |
// |             | damping 0.30           |                                                 |
// | `draw`      | ease out, 0.60 s       | One-time draws: a chart line, a count-up.       |
// | `fade`      | ease out, 0.20 s       | Small appear and disappear, and the Reduce      |
// |             |                        | Motion stand-in for every token above.          |
// | `drain`     | linear, 1 s            | A rest's line and ring, one second at a time.   |
//
// The second figure is the bounce; a spring without one doesn't overshoot.
// The springs can be interrupted: retargeting one mid-flight keeps its
// velocity, so a quick second tap never jumps.
//
// Not here, because each is one sequence timed as a whole: the record
// moment, the medal's fall, the pull-to-refresh pulley, the water bottle,
// the exercise demo and the set tick's swell. They keep their own timings.
//
// Reduce Motion: a view runs tokens through
// `Motion.animation(_:reduceMotion:)`, `Motion.perform(_:reduceMotion:_:)`
// or `.sprintAnimation(_:value:)`; the model, and a view without the
// environment value, through `Motion.run(_:_:)`. All four swap the token
// for `fade` and give UI tests (-uiTesting) no animation.
//
// The older names (here, `BruutSpring` and `EquipmentMotion`) forward to
// these. New code uses the names in the table.

/// The app's named springs and timings. See the table above.
enum Motion {
    /// A finger going down on a control, and lifting.
    static let press = Animation.spring(duration: 0.20, bounce: 0)
    /// Something changing in place: a row, a chip, a toggle, a pick.
    static let change = Animation.spring(duration: 0.30, bounce: 0)
    /// Something crossing the screen: a page, a pad, the rest bar.
    static let travel = Animation.spring(duration: 0.35, bounce: 0)
    /// A number rolling to its new value.
    static let roll = Animation.spring(duration: 0.32, bounce: 0)
    /// A number stepped by a key, and a rest's last three seconds.
    static let rollFast = Animation.spring(duration: 0.14, bounce: 0)
    /// The green band across a set as it's logged.
    static let sweep = Animation.spring(duration: 0.26, bounce: 0)
    /// Meters, bars and segments filling.
    static let fill = Animation.spring(duration: 0.40, bounce: 0)
    /// A plate or a medal set down: quick, with one small settle.
    static let land = Animation.spring(duration: 0.30, bounce: 0.25)
    /// A record or a goal met. Never for UI.
    static let celebrate = Animation.spring(duration: 0.60, bounce: 0.30)
    /// The hanging medal, and nothing else.
    static let swing = Animation.spring(response: 0.62, dampingFraction: 0.30)

    /// One-time draws that must not overshoot.
    static let draw = Animation.easeOut(duration: 0.60)
    /// Small appear and disappear; the Reduce Motion stand-in for everything.
    static let fade = Animation.easeOut(duration: 0.20)
    /// A rest's line and ring, one second at a time.
    static let drain = Animation.linear(duration: 1)
    /// A loader's breathing, while work runs. Never decorative.
    static let pulse = Animation.easeInOut(duration: 0.45).repeatForever(autoreverses: true)

    /// Gap in seconds between items that arrive together.
    static let stagger: Double = 0.04

    // MARK: Older names

    /// Same as `change`.
    static let snap = change
    /// Same as `change`.
    static let settle = change
    /// Same as `change`.
    static let brisk = change
    /// Same as `travel`.
    static let glide = travel
    /// Same as `travel`.
    static let calm = travel
    /// Same as `land`.
    static let drop = land
    /// Same as `celebrate`.
    static let bounce = celebrate
    /// Same as `draw`.
    static let reveal = draw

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

    /// `perform` for code with no environment: the workout's model, a store,
    /// or a view that doesn't read Reduce Motion for anything else. It asks
    /// the system at the moment it runs.
    @discardableResult
    static func run<Result>(_ base: Animation, _ body: () throws -> Result) rethrows -> Result {
        try perform(base, reduceMotion: UIAccessibility.isReduceMotionEnabled, body)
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
    ///     .sprintAnimation(Motion.change, value: isOn)
    func sprintAnimation<Value: Equatable>(_ token: Animation, value: Value) -> some View {
        modifier(SprintAnimation(base: token, value: value))
    }
}
