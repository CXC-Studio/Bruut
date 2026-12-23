#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Home's refined layout: one margin, one set of spaces, today's white tile
/// and the lineup's equal circles.
@MainActor
@Suite
struct Build30HomeRefinedTests {

    /// The page inside its margins.
    private let widths: [CGFloat] = [343, 335, 350, 353, 362, 390, 400]

    // MARK: The week

    @Test func theWeeksTilesStandOnTheMargins() {
        for width in widths {
            for side in [34, 38] as [CGFloat] {
                let first = HomeWeekFit.middle(0, width: width, side: side) - side / 2
                let last = HomeWeekFit.middle(6, width: width, side: side) + side / 2
                #expect(first == 0)
                #expect(abs(last - width) < 0.01, "the last tile ends at \(last) of \(width)")
                let column = HomeWeekFit.column(width: width, side: side)
                #expect(column >= 44, "a day takes a tap \(column) wide")
            }
        }
    }

    @Test func theColumnIsTheDrawings() {
        #expect(HomeWeekFit.column(width: 362, side: 38) == 54)
    }

    @Test func todayIsWhiteUntilItIsDone() {
        #expect(TrnDayStrip.look(day(.today, today: true)) == .today)
        #expect(TrnDayStrip.look(day(.rest, today: true)) == .today)
        #expect(TrnDayStrip.look(day(.done, today: true)) == .done)
        #expect(TrnDayStrip.look(day(.rest, today: false)) == .rest)
        #expect(TrnDayStrip.look(day(.missed, today: false)) == .missed)
        #expect(TrnDayStrip.look(day(.planned, today: false)) == .planned)
    }

    private func day(_ look: BruutWeekTile.Look, today: Bool) -> HomeRowDay {
        HomeRowDay(index: 2, date: Date(timeIntervalSince1970: 1_796_500_000), look: look, icon: "push", record: false,
                   isToday: today, spoken: "")
    }

    // MARK: The lineup

    /// Four lifts and more run from margin to margin; fewer keep together on
    /// the left.
    @Test func theCirclesFillTheCard() {
        for inside in [303, 311, 314] as [CGFloat] {
            for count in 4...HomeLineupFit.columns {
                let circle = HomeLineupFit.circle(count: count, small: false)
                let gap = HomeLineupFit.gap(count: count, width: inside, circle: circle)
                #expect(abs(circle * CGFloat(count) + gap * CGFloat(count - 1) - inside) < 0.01)
                #expect(gap >= 7)
            }
            #expect(HomeLineupFit.gap(count: 2, width: inside, circle: 50) == 40)
        }
        #expect(HomeLineupFit.gap(count: 5, width: 314, circle: 50) == 16)
        #expect(HomeLineupFit.gap(count: 1, width: 314, circle: 50) == 16)
    }

    @Test func aLongRowNeverRunsTogether() {
        for inside in [303, 311, 314, 352] as [CGFloat] {
            let circle = HomeLineupFit.circle(count: 8, small: false)
            #expect(HomeLineupFit.column(width: inside, circle: circle) >= circle + 4)
        }
    }

    // MARK: The grid

    @Test func aShorterPhoneTakesLessSpace() {
        let grids = [667, 812, 844, 874].map { HomeGrid.pick(height: $0) }
        #expect(grids == [.small, .short, .medium, .tall])
        for (less, more) in zip(grids, grids.dropFirst()) {
            #expect(less.strip <= more.strip)
            #expect(less.section <= more.section)
            #expect(less.rule <= more.rule)
            #expect(less.pad <= more.pad)
            #expect(less.block <= more.block)
            #expect(less.line <= more.line)
        }
        // The small layout begins where the metrics' does.
        #expect(BruutMetrics.pick(height: 699).small)
        #expect(HomeGrid.pick(height: 699) == .small)
        #expect(!BruutMetrics.pick(height: 700).small)
        #expect(HomeGrid.pick(height: 700) == .short)
    }

    /// The day with a workout to do, added up at the standard type size, ends
    /// clear of the nav on each iPhone (its page's height, at rest).
    @Test func thisWeekEndsAboveTheNav() {
        for (screen, page) in [(667, 647), (812, 728), (844, 763), (852, 759), (874, 778)] as [(CGFloat, CGFloat)] {
            let g = HomeGrid.pick(height: screen)
            let m = BruutMetrics.pick(height: screen)
            let header = 4 + m.header + 8
            let week = g.strip + 16 + g.day + m.weekTile + g.day + 16
            let circle = HomeLineupFit.circle(count: 5, small: m.small)
            let card = g.pad + (m.small ? 28 : 32) + g.block + circle + g.value + 12 + g.line + 1 + g.line + 44
                + g.block + 56 + g.pad
            let numbers = 16 + g.label + 16 + g.bar + 4 + g.rule + 1
            let thisWeek = g.rule + 24 + g.week + 24
            let end = header + week + g.section + card + g.section + numbers + thisWeek
            let clear = page - BottomNav.floating(workout: false) - end
            // Above the nav's fade too, so the numbers aren't dimmed.
            #expect(clear >= NavEdgeFade.reach, "\(screen): This week ends \(clear) above the nav")
            #expect(clear <= 60, "\(screen): This week ends \(clear) above the nav")
        }
    }

    // MARK: The type's own space

    @Test func aTitlesLettersStandOnTheMargin() {
        #expect(abs(HomeInk.lead("Push") * 40 - 2.8) < 0.01)
        #expect(HomeInk.lead("") == 0)
        #expect(HomeInk.lead("–") == 0)
        // 40 pt Unbounded in the drawing's 32 pt line.
        #expect(abs(40 * HomeInk.line - 2 * HomeInk.trim(HomeInk.title, size: 40) - 32) < 0.01)
        #expect(HomeInk.trim(2, size: 40) == 0)
    }

    // MARK: Names

    @Test func theOverheadPressesAreWrittenOut() {
        #expect(HomeLiftName.shown("Standing OHP") == "Standing Overhead Press")
        #expect(HomeLiftName.shown("Seated OHP") == "Seated Overhead Press")
        #expect(HomeLiftName.shown("Seated OHP, volume") == "Seated Overhead Press · volume")
        #expect(HomeLiftName.shown("Bench Press") == "Bench Press")
        #expect(HomeLiftName.brief("Seated Overhead Press") == "Seated OHP")
        #expect(HomeLiftName.brief("Standing Overhead Press · volume") == "Standing OHP · volume")
        #expect(HomeLiftName.brief("Landmine Press") == "Landmine Press")
        // The library, the log and the icons keep the short name.
        for stored in HomeLiftName.written.keys {
            #expect(ExerciseLibrary.all.contains { $0.name == stored })
        }
    }
}
#endif
