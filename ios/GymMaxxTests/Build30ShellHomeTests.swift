#if DEBUG
import SwiftUI
import Testing
import UIKit
@testable import GymMaxx

/// Build 30: Home's card words, the onboarding strip's facts and the
/// nav's fade over docked keys.
@MainActor
@Suite
struct Build30ShellHomeTests {
    /// The set a workout under way is on, and the payoff's first set.
    @Test func theSetsPlatesAreForOneSide() {
        let set = HomeWorkingSet(lift: newBench(), weight: 225, reps: 5, ordinal: 1, count: 3)
        #expect(set.instructions == "Set 1 of 3 · 5 reps")
        #expect(set.big == Units.number(225))
        #expect(set.unit == Units.current.symbol)
        #expect(set.plates?.hasSuffix(" per side") == true)
    }

    @Test func aPlannedRowsSetsStandUnderItsName() {
        let row = HomeLiftLine(id: 0, name: "Deadlift", icon: "bench", detail: "1 × 5", value: "285", unit: "lb")
        #expect(HomeRowWords.spoken(row) == "Deadlift, 1 × 5, 285 lb")
        // A hold's sets are in seconds.
        let plank = LiftKit.lift(named: "Plank")
        let hold = HomeLiftLine(id: 0, name: "Plank", icon: "bench", detail: "3 × 40", value: "BW", unit: nil)
        #expect(plank.map { HomeBuild.homeLine(hold, lift: $0, top: 0, hold: (sets: 3, seconds: 40)).detail } == "3 × 40 s")
    }

    @Test func aSetSaysItsLoadTheWayItIsDone() throws {
        let bench = newBench()
        #expect(HomeWorkingSet.load(bench, weight: 0, reps: 5).big == "–")
        let pull = try #require(LiftKit.lift(named: "Pull-Up"))
        #expect(HomeWorkingSet.load(pull, weight: 0, reps: 8).big == "BW")
        let plank = try #require(LiftKit.lift(named: "Plank"))
        #expect(HomeWorkingSet.load(plank, weight: 0, reps: 40).big == "40")
        #expect(HomeWorkingSet.load(plank, weight: 0, reps: 40).unit == "s")
    }

    @Test func aRestDaySaysWhatIsNext() {
        #expect(HomeLineupWords.restNote(name: "Pull", when: "tomorrow", minutes: 29) == "Next: Pull tomorrow, 29 min.")
        #expect(HomeLineupWords.restNote(name: "Push", when: "Thursday", minutes: nil) == "Next: Push Thursday.")
    }

    @Test func theStripLeavesOutTheLiftsName() {
        let rows = [HomeCardRow(value: "29", word: "min"), HomeCardRow(value: "6", word: "exercises"),
                    HomeCardRow(value: "Barbell Bench Press", lift: true)]
        #expect(HomeCardStrip.facts(rows).map(\.value) == ["29", "6"])
    }

    @Test func theLastLitSegmentPartFills() {
        #expect(BruutSegments.part(3, filled: 4.5) == 1)
        #expect(BruutSegments.part(4, filled: 4.5) == 0.5)
        #expect(BruutSegments.part(5, filled: 4.5) == 0)
        // Past the goal every segment is full; a whole number has no part.
        #expect(BruutSegments.part(7, filled: 9.6) == 1)
        #expect(BruutSegments(count: 5, filled: 3).filled == 3)
        #expect(BruutSegments.part(3, filled: 3) == 0)
    }

    @Test func aRoundVolumeHasNoZeroDecimal() {
        #expect(HomeGlance.shortVolume(55_000) == "55k")
        #expect(HomeGlance.shortVolume(55_040) == "55k")
        #expect(HomeGlance.shortVolume(55_100) == "55.1k")
        #expect(HomeGlance.shortVolume(100_000) == "100k")
        #expect(HomeGlance.shortVolume(999) == "999")
        #expect(HomeGlance.shortVolume(2_000_000) == "2M")
    }

    /// The bar is one width on every tab, and a small iPhone still fits it
    /// beside the rest pill, the two from margin to margin.
    @Test func theNavKeepsOneWidth() {
        let bar = BottomNav.wideCell + 3 * BottomNav.cell + 3 * 2 + 2 * 7
        #expect(bar == 288)
        #expect(bar + BottomNav.pillGap(small: true) + BottomNav.pill(small: true) == 375 - 2 * BruutMetrics.compact.gutter)
        #expect(bar + BottomNav.pillGap(small: false) + BottomNav.pill(small: false) <= 402 - 2 * BruutMetrics.phone.gutter)
        // The longest name, with its 22 pt icon and the 7 between them.
        let font = UIFont.systemFont(ofSize: 14, weight: .bold)
        for tab in AppTab.allCases {
            let word = NSAttributedString(string: tab.title, attributes: [.font: font]).size().width
            #expect(22 + 7 + word <= BottomNav.wideCell - 16)
        }
    }

    @Test func aLongNameTakesItsOwnLine() {
        #expect(OnboardingPayoff.titleLines(name: " Sam ") == ["You\u{2019}re set, Sam."])
        #expect(OnboardingPayoff.titleLines(name: "Alexandria") == ["You\u{2019}re set,", "Alexandria."])
        #expect(OnboardingPayoff.titleLines(name: "") == ["You\u{2019}re set."])
    }

    @Test func aDockedPageCountsOnceAndLeaves() {
        let keys = DockedKeys()
        let page = UUID()
        #expect(!keys.up)
        keys.set(page, docked: true)
        keys.set(page, docked: true)
        #expect(keys.up)
        keys.set(page, docked: false)
        #expect(!keys.up)
    }
}
#endif
