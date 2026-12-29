#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Home's refined layout: one margin, one set of spaces, today's white tile,
/// the card's six places and the receipt's equal circles.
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

    // MARK: The circles, on Done's first receipt

    /// Four lifts and more run from margin to margin; fewer keep together on
    /// the left.
    @Test func theCirclesFillTheWidth() {
        for inside in [303, 311, 314] as [CGFloat] {
            for count in 4...HomeLineupFit.columns {
                let circle: CGFloat = 46
                let gap = HomeLineupFit.gap(count: count, width: inside, circle: circle)
                #expect(abs(circle * CGFloat(count) + gap * CGFloat(count - 1) - inside) < 0.01)
                #expect(gap >= 5)
            }
            #expect(HomeLineupFit.gap(count: 2, width: inside, circle: 46) == 40)
        }
        #expect(HomeLineupFit.gap(count: 5, width: 314, circle: 50) == 16)
        #expect(HomeLineupFit.gap(count: 1, width: 314, circle: 50) == 16)
    }

    // MARK: The card's places

    /// A long day takes the same six places as a six-lift day, folded.
    @Test func aLongDayKeepsItsPlaces() {
        for count in 1...12 {
            let fold = HomeLiftFold.fold(count: count, open: false)
            let places = fold.shown + (fold.hidden > 0 ? 1 : 0)
            #expect(places == min(count, HomeLiftFold.places))
            #expect(fold.shown + fold.hidden == count)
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
            #expect(less.lead <= more.lead)
            #expect(less.list <= more.list)
            #expect(less.row <= more.row)
            #expect(less.foot <= more.foot)
            // A row is never under the 44 pt a tap needs.
            #expect(less.row >= 44)
        }
        // The small layout begins where the metrics' does.
        #expect(BruutMetrics.pick(height: 699).small)
        #expect(HomeGrid.pick(height: 699) == .small)
        #expect(!BruutMetrics.pick(height: 700).small)
        #expect(HomeGrid.pick(height: 700) == .short)
    }

    /// The day with a workout to do, added up at the standard type size: its
    /// Start ends clear of the nav on each iPhone, at rest, for any number
    /// of lifts. What stands under the card, This week among it, rests
    /// readable above the nav or wholly under it
    /// (`Build32HomeSectionsTests`).
    @Test func startEndsAboveTheNav() {
        for phone in HomeStart.phones {
            var ends: [CGFloat] = []
            for lifts in 1...12 {
                let end = HomeStart.end(screen: phone.screen, lifts: lifts)
                let clear = HomeStart.navTop(page: phone.page) - end
                // Above the nav's fade too, so the key isn't dimmed.
                #expect(clear >= NavEdgeFade.reach, "\(phone.screen): Start ends \(clear) above the nav with \(lifts) lifts")
                ends.append(end)
            }
            // From six lifts Start stands still.
            #expect(Set(ends.suffix(7)).count == 1)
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
