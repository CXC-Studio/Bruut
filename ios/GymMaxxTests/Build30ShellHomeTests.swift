#if DEBUG
import SwiftUI
import Testing
import UIKit
@testable import GymMaxx

/// Build 30: Home's lineup words, the onboarding strip's facts and the
/// nav's fade over docked keys.
@MainActor
@Suite
struct Build30ShellHomeTests {
    private func lift(detail: String, scheme: String) -> HomeLineupLift {
        HomeLineupLift(id: 0, name: "Deadlift", icon: "bench", value: "285", big: "285", unit: "lb",
                       detail: detail, scheme: scheme)
    }

    @Test func equalPlatesAreCounted() {
        #expect(HomeLineupWords.plates([45, 45, 45]) == "3×45\u{A0}a\u{A0}side")
        #expect(HomeLineupWords.plates([45, 25, 2.5]) == "45 + 25 + 2.5\u{A0}a\u{A0}side")
    }

    @Test func thePlannedSetsSitBesideTheName() {
        let words = lift(detail: "1 × 5 · 2×45 + 25", scheme: "1 × 5").focusWords
        #expect(words.name == "Deadlift\u{A0}· 1\u{A0}×\u{A0}5")
        #expect(words.detail == "2×45 + 25")
        let alone = lift(detail: "3 × 8", scheme: "3 × 8").focusWords
        #expect(alone.detail.isEmpty)
    }

    @Test func otherFocusWordsStayUnderTheName() {
        // A lift under way, and day one's hint, keep the name clean.
        let live = lift(detail: "Set 2 of 3 · 5 reps", scheme: "3 × 5").focusWords
        #expect(live.name == "Deadlift")
        #expect(live.detail == "Set 2 of 3 · 5 reps")
        let done = lift(detail: "3 × 5", scheme: "").focusWords
        #expect(done.name == "Deadlift")
        #expect(done.detail == "3 × 5")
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
