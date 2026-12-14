#if DEBUG
import CoreGraphics
import Testing
@testable import GymMaxx

/// Layout rules that can be checked without a screen: Train's hero name
/// ladder (owner, 2026-12-11) and the rest chosen when a page appears so no
/// line of text sits on the nav's top edge (shared rules §7, §10).
@MainActor
struct LayoutRules18Tests {
    /// A stand-in face: every character 0.62 of the size wide.
    private static func measure(_ name: String, _ size: CGFloat) -> CGFloat { CGFloat(name.count) * size * 0.62 }

    private static func check(_ fit: (size: CGFloat, withBar: Bool), _ size: CGFloat, _ withBar: Bool) -> Bool {
        fit.size == size && fit.withBar == withBar
    }

    @Test func heroNameStepsDownForTheWholeProgramBeforeWrapping() {
        let ppl = ["Push Day", "Pull Day", "Legs Day"]
        #expect(Self.check(TrainKit.heroFit(name: "Push Day", names: ppl, beside: 200, small: false, measure: Self.measure), 40, true))
        let upper = ["Upper Body", "Lower Body"]
        // 10 letters: 248 at 40, 211 at 34, 174 at 28 beside 200.
        #expect(Self.check(TrainKit.heroFit(name: "Lower Body", names: upper, beside: 200, small: false, measure: Self.measure), 28, true))
    }

    @Test func aLongNameRunsFullWidthWithoutResizingTheOtherDays() {
        let names = ["Push Day", "Pull · deadlift", "Legs Day"]
        #expect(Self.check(TrainKit.heroFit(name: "Pull · deadlift", names: names, beside: 200, small: false, measure: Self.measure), 26, false))
        #expect(Self.check(TrainKit.heroFit(name: "Pull · deadlift", names: names, beside: 200, small: true, measure: Self.measure), 24, false))
        #expect(Self.check(TrainKit.heroFit(name: "Push Day", names: names, beside: 200, small: false, measure: Self.measure), 40, true))
    }

    @Test func restClearsALineOffTheNavTopEdge() {
        let navTop: CGFloat = 777
        let line = CGRect(x: 16, y: 770, width: 120, height: 16)
        let delta = HomeGlance.adjustment(lines: [line], top: navTop, indicator: nil, bottom: 866, gap: 20)
        let moved = line.offsetBy(dx: 0, dy: delta)
        #expect(moved.maxY <= navTop - 4 || moved.minY >= navTop + 2)
        #expect(abs(delta) <= 12)
    }

    @Test func restStaysAtZeroWhenNothingTouchesTheNav() {
        let lines = [CGRect(x: 16, y: 600, width: 120, height: 16), CGRect(x: 16, y: 800, width: 120, height: 16)]
        #expect(HomeGlance.adjustment(lines: lines, top: 777, indicator: nil, bottom: 866, gap: 20) == 0)
    }
}
#endif
