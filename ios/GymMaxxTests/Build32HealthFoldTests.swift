#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32: where Health's last three parts rest against the nav. Build
/// 31's shorter cards left Measurements' first line ("Body fat") cut by the
/// nav's top edge on the iPhone 16 Pro (`testNothingIsCutByTheNavAtRest`).
@MainActor
@Suite("Build 32 Health against the nav")
struct Build32HealthFoldTests {
    private let m = BruutMetrics.phone
    /// The nav's top edge on the iPhone 16 Pro, in the page's column.
    private let navTop: CGFloat = 716 - 4

    /// Where a part rests, in the column's points, under parts that end at
    /// `foot`: the top of the part itself, under its lead.
    private func top(foot: CGFloat, _ rest: NavFoldRest) -> CGFloat {
        let tops = NavFold.places(heights: [foot, rest.lead + rest.height], rests: [nil, rest],
                                  navTop: navTop, solid: NavEdgeFade.solid).tops
        return tops[1] + rest.lead
    }

    @Test func measurementsIsItsWholeCard() {
        let rest = HealthFold.measurements(m, factor: 1)
        #expect(rest.lead == m.gap)
        // The card's top and bottom padding, the 14 over its row, the figure.
        #expect(rest.height == (m.pad - 2) + 14 + 80 + m.pad)
        #expect(rest.clear == 8)
    }

    @Test func aCardTheNavWouldCutRestsUnderIt() {
        let rest = HealthFold.measurements(m, factor: 1)
        // Build 31 on the iPhone 16 Pro: the card began 40 pt above the nav.
        let cut = top(foot: navTop - 40 - rest.lead, rest)
        #expect(cut == navTop + NavEdgeFade.solid)
        // Ending less than its clear space above the nav is cut too.
        let close = top(foot: navTop - rest.height - rest.lead - 7, rest)
        #expect(close == navTop + NavEdgeFade.solid)
    }

    @Test func aCardThatFitsStaysWhereItIs() {
        let rest = HealthFold.measurements(m, factor: 1)
        let foot = navTop - rest.height - rest.lead - rest.clear
        #expect(top(foot: foot, rest) == foot + rest.lead)
        // And one already wholly under the fade.
        let under = navTop + NavEdgeFade.solid + 10
        #expect(top(foot: under, rest) == under + rest.lead)
    }

    @Test func bodyWeightAndCalculatorsAreWholeRows() {
        let body = HealthFold.body(gap: m.gap, factor: 1)
        #expect(body.lead == m.gap)
        // Its 8 above and below, and the 44 pt of its touch target.
        let row: CGFloat = 60
        #expect(body.height == row)
        let calculators = HealthFold.calculators(m, factor: 1)
        #expect(calculators.lead == HealthFold.calculatorsLead)
        #expect(calculators.height == m.prgRow1)
    }

    @Test func largerTextAsksForMoreRoom() {
        let factor = HomeType.factor(.accessibility3)
        #expect(factor > 1)
        #expect(HealthFold.measurements(m, factor: factor).height > HealthFold.measurements(m, factor: 1).height)
        #expect(HealthFold.body(gap: m.gap, factor: factor).height > HealthFold.body(gap: m.gap, factor: 1).height)
        #expect(HealthFold.calculators(m, factor: factor).height > HealthFold.calculators(m, factor: 1).height)
    }
}
#endif
