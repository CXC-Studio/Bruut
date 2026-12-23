#if DEBUG
import CoreGraphics
import Foundation
import Testing
@testable import GymMaxx

/// Build 30's follow-up fixes: the newest tap on Home's week strip wins,
/// Progress' Training head doesn't rest half behind the nav, and lengths
/// are said in American English.
@MainActor
@Suite("Build 30 fixes")
struct Build30FixesTests {

    // MARK: Home's week strip

    @Test func aSecondTapDropsTheDayStillWaiting() async {
        let change = LatestChange()
        var shown: [Int] = []
        change.after(.milliseconds(20)) { shown.append(1) }
        let first = change.waiting
        change.after(.milliseconds(20)) { shown.append(2) }
        await first?.value
        await change.waiting?.value
        #expect(shown == [2])
    }

    @Test func aDayShownAtOnceIsNotUndoneByOneWaiting() async {
        let change = LatestChange()
        var shown: [Int] = []
        change.after(.milliseconds(20)) { shown.append(1) }
        let first = change.waiting
        change.cancel()
        shown.append(2)
        await first?.value
        #expect(shown == [2])
        #expect(change.waiting == nil)
    }

    @Test func oneTapStillChangesTheDay() async {
        let change = LatestChange()
        var shown: [Int] = []
        change.after(.milliseconds(1)) { shown.append(3) }
        await change.waiting?.value
        #expect(shown == [3])
    }

    // MARK: Progress' Training head

    /// A 402 × 874 iPhone: the page is 778 tall between the status bar (62)
    /// and the home indicator (34), so the pill's top is 716 down it. With
    /// the strength line showing, the head would rest at about 660, 670, 714
    /// and 758 with 0, 1, 2 and 3 records.
    @Test func trainingClearsTheNavForAnyNumberOfRecords() {
        let navTop = 778 - BottomNav.floating(workout: false)
        #expect(navTop == 716)
        var extras: [CGFloat] = []
        for top in [660, 670, 714, 758] as [CGFloat] {
            let extra = NavFold.extra(top: top, height: 22, navTop: navTop, solid: NavEdgeFade.solid)
            let rests = top + extra
            #expect(rests + 22 <= navTop || rests >= navTop + NavEdgeFade.solid)
            extras.append(extra)
        }
        // Only two records move it, and by about a section's gap.
        #expect(extras == [0, 0, 28, 0])
    }

    @Test func theFoldLeavesAHeadThatIsClearAlone() {
        #expect(NavFold.extra(top: 694, height: 22, navTop: 716, solid: 26) == 0)
        #expect(NavFold.extra(top: 742, height: 22, navTop: 716, solid: 26) == 0)
        #expect(NavFold.extra(top: 695, height: 22, navTop: 716, solid: 26) == 47)
        // Not measured yet.
        #expect(NavFold.extra(top: 700, height: 22, navTop: 0, solid: 26) == 0)
    }

    /// The fade's stops are in order, and it is solid from `solid` down.
    @Test func theSolidPartOfTheFadeMatchesItsStops() {
        #expect(NavEdgeFade.stop(-NavEdgeFade.reach) == 0)
        #expect(NavEdgeFade.stop(1.5) > 0)
        #expect(NavEdgeFade.stop(NavEdgeFade.solid) > NavEdgeFade.stop(1.5))
        #expect(NavEdgeFade.stop(NavEdgeFade.solid) < 1)
        #expect(abs(NavEdgeFade.stop(NavEdgeFade.solid) * NavEdgeFade.height - 44) < 0.01)
    }

    // MARK: Words

    @Test func lengthsAreSaidTheAmericanWay() {
        #expect(BodyUnits.metric.lengthSpoken == "centimeters")
        #expect(BodyUnits.imperial.lengthSpoken == "inches")
        #expect(WaterUnit.milliliters.presetNames.last == "Liter")
    }
}
#endif
