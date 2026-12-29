#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// The third screenshot review of build 30, on both phones: where the
/// training sections rest against the nav, Home's superset bar, "each hand" and the
/// words and sizes that changed with them. The numbers are measured from
/// the iPhone 16 Pro and iPhone SE screenshots.
@MainActor
@Suite
struct Build30RoundThreeTests {

    // MARK: Against the nav

    private let floating: CGFloat = 62

    @Test func theNavsTopIsTheScreensLessItsInsets() {
        #expect(NavFold.navTop(screen: 874, top: 62, bottom: 34, floating: floating) == 716)
        #expect(NavFold.navTop(screen: 667, top: 20, bottom: 0, floating: floating) == 585)
        #expect(BottomNav.floating(workout: false) == floating)
    }

    /// Where Coming up's head rests, in the page's points, under a card that
    /// ends at `foot`. The column starts 4 pt down the page.
    private func head(foot: CGFloat, lead: CGFloat, navTop: CGFloat) -> CGFloat {
        let rest = TrnFold.rest(lead: lead, factor: 1)
        let tops = NavFold.places(heights: [foot - 4, 200], rests: [nil, rest], navTop: navTop - 4, solid: NavEdgeFade.solid).tops
        return tops[1] + lead + 4
    }

    @Test func comingUpIsNeverCutByTheNav() {
        // iPhone 16 Pro: the day card ends at 646, a finished day's at 638.
        // Head and row would end at 752 and 744, past the pill's top at 716,
        // so the section starts where the fade is solid.
        #expect(head(foot: 646, lead: 28, navTop: 716) == 742)
        #expect(head(foot: 638, lead: 28, navTop: 716) == 742)
        // iPhone SE: the card ends at 570, the pill starts at 585.
        #expect(head(foot: 570, lead: 24, navTop: 585) == 611)
    }

    @Test func aSectionThatFitsKeepsItsPlace() {
        // Room for the head and the first row, 8 clear of the pill.
        #expect(head(foot: 600, lead: 28, navTop: 716) == 628)
        // The first height at which it no longer fits.
        #expect(head(foot: 602, lead: 28, navTop: 716) == 630)
        #expect(head(foot: 603, lead: 28, navTop: 716) == 742)
        // Already under the fade.
        #expect(head(foot: 720, lead: 28, navTop: 716) == 748)
    }

    @Test func aPageWithNoNavIsAPlainColumn() {
        let rest = NavFoldRest(lead: 28, height: 78, clear: 8)
        let plain = NavFold.places(heights: [642, 90, 40], rests: [nil, rest, nil], navTop: nil, solid: 26)
        #expect(plain.tops == [0, 642, 732])
        #expect(plain.end == 772)
        // What follows a section that moved moves with it.
        let moved = NavFold.places(heights: [642, 90, 40], rests: [nil, rest, nil], navTop: 712, solid: 26)
        #expect(moved.tops == [0, 710, 800])
        #expect(moved.end == 840)
    }

    // MARK: The superset bar in a row of circles

    @Test func theSupersetBarIsInTheMiddleOfItsGap() {
        // The card's inside on the iPhone 16 Pro, the iPhone SE and between.
        for width in [315, 330, 338] as [CGFloat] {
            for count in 2...HomeLineupFit.columns {
                // Done's circles, on the small iPhone and the others.
                for circle in [40, 46] as [CGFloat] {
                    let gap = HomeLineupFit.gap(count: count, width: width, circle: circle)
                    for i in 0..<(count - 1) {
                        let left = CGFloat(i) * (circle + gap) + circle
                        let middle = HomeLineupFit.between(i, circle: circle, gap: gap)
                        #expect(abs((middle - left) - gap / 2) < 0.001)
                    }
                    #expect(HomeLineupFit.bar(gap: gap) <= max(4, gap - 6))
                }
            }
        }
        #expect(HomeLineupFit.bar(gap: 40) == 12)
        #expect(HomeLineupFit.bar(gap: 16) == 10)
        #expect(HomeLineupFit.bar(gap: 7) == 4)
    }

    // MARK: Each hand

    @Test func aPairsWeightHasOneWording() throws {
        let e = try #require(ExerciseLibrary.named("Hammer Curl"))
        let lift = Lift.planned(e, scheme: "3 × 8", weight: 20)
        #expect(lift.weightText(20, unit: .lb) == "20 lb each hand")
        #expect(DumbbellSelector.unit(hands: 2) == "lb each hand")
        #expect(DumbbellSelector.unit(hands: 1) == "lb")
    }

    @Test func aRecordsNumberLeavesEachHandToTheLineBesideIt() {
        #expect(DoneView.bare("75 lb each hand × 10") == "75 × 10")
        #expect(DoneView.eachHand("75 lb each hand × 10"))
        #expect(DoneView.bare("250 lb × 6") == "250 × 6")
        #expect(!DoneView.eachHand("250 lb × 6"))
    }

    @Test func allLiftsSaysEachHandUnderTheName() {
        var row = TrackedLift(name: "Incline DB Press", last: .distantPast, top: "65 × 8", scheme: "3 × 8",
                              record: false, muscles: "", pair: true)
        #expect(AllLifts.line(row, day: "Dec 4") == "Dec 4 · 3 × 8 · each hand")
        row.pair = false
        #expect(AllLifts.line(row, day: "Dec 4") == "Dec 4 · 3 × 8")
        let set = LoggedSet(lift: "Incline DB Press", date: .distantPast, position: 0, weight: 65, reps: 8, repsRight: nil, rpe: nil,
                            record: false)
        #expect(AllLifts.savedLine(set, style: .pair, hands: false) == "65 lb × 8")
        #expect(AllLifts.savedLine(set, style: .pair) == "65 lb each hand × 8")
    }

    // MARK: The calendar's list

    @Test func theListLeavesThePickedDayToTheMonth() {
        func words(_ total: Int, _ listed: Int) -> [String] {
            let head = WorkoutCalendarView.listHead(total: total, listed: listed, month: "December")
            return [head.label, head.note]
        }
        #expect(words(2, 2) == ["Workouts", "2 in December"])
        #expect(words(2, 1) == ["Also in December", "1"])
        #expect(words(1, 0) == ["Also in December", ""])
        #expect(words(0, 0) == ["Workouts", "0 in December"])
    }

    // MARK: Programs

    @Test func aProgramsFactsAreOneLine() throws {
        let split = try #require(TrainingProgram.all.first { $0.id == "ppl" })
        #expect(ProgramDetailView.facts(split, current: false, wave: 1) == "Some experience · 6 days a week · 65 min")
        #expect(ProgramDetailView.facts(split, current: true, wave: 1) == "Your program · 6 days · 65 min")
        let waves = try #require(TrainingProgram.all.first { $0.kind == .waves })
        #expect(ProgramDetailView.facts(waves, current: true, wave: 3) == "Your program · wave 3 · 4 days · 60 min")
        #expect(!TrainingProgram.all.contains { $0.level.contains("+") })
    }

    @Test func theDayFilterNamesEveryChoice() {
        #expect(ProgramsView.dayFilters == ["Any days", "2 days", "3 days", "4 days", "5+ days"])
    }

    // MARK: Sizes

    @Test func sixPlatesFitOneRow() {
        // The page's width between its margins on the SE and the 16 Pro.
        for width in [343, 362] as [CGFloat] {
            let columns = ((width + PrfOwnTile.gap) / (PrfOwnTile.narrow + PrfOwnTile.gap)).rounded(.down)
            #expect(columns == 6)
        }
    }

    @Test func theEraseSheetIsAsTallAsItsWords() {
        #expect(PrfConfirmSheet.keyGap == 24)
        // It was 360 and 280 whatever it said.
        #expect(PrfConfirmSheet.height(keys: 2) == 294)
        #expect(PrfConfirmSheet.height(keys: 1) == 230)
    }
}
#endif
