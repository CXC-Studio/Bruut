#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 30's look at every screen: the one page header's measures, and the
/// small rules behind Progress, History and Export.
@MainActor
@Suite("Build 30 page shell")
struct Build30VisualShellTests {
    private var cal: Calendar { TrainingLog.calendar }

    private func at(_ year: Int, _ month: Int, _ day: Int) -> Date {
        cal.startOfDay(for: cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!)
    }

    // MARK: The header

    @Test func theBackCircleSitsOnTheMarginAndJustUnderTheStatusBar() {
        #expect(BruutPageLayout.inset == 2)
        #expect(BruutPageLayout.side(gutter: 20) == 18)
        #expect(BruutPageLayout.side(gutter: 16) == 14)
        #expect(BruutPageLayout.height == 50)
        #expect(BruutPageLayout.titleTop == 62)
    }

    @Test func theNameShowsInTheHeaderOnceTheTitleIsUnderIt() {
        // The title starts 12 under the header, one line of it 32 or 28 tall.
        #expect(BruutPageLayout.titleGone(small: false) == BruutPageLayout.contentTop + 34)
        #expect(BruutPageLayout.titleGone(small: true) == BruutPageLayout.contentTop + 28)
    }

    @Test func thePageFactsAreOneLineOfWhatThereIsToSay() {
        #expect(BruutPageLayout.facts("Chest", "Barbell") == "Chest · Barbell")
        #expect(BruutPageLayout.facts(nil, "Barbell", "") == "Barbell")
        #expect(BruutPageLayout.facts(nil, "").isEmpty)
    }

    @Test func aDockedKeyIsOneHeight() {
        #expect(PrfMetrics(small: false).key == BruutButton.primaryHeight)
        #expect(PrfMetrics(small: true).key == BruutButton.secondaryHeight)
    }

    // MARK: Progress

    @Test func theStrengthNumberNamesItsDaysOnlyWhenTheRangeIsAnother() {
        #expect(!ProgressTab.strengthCaption(.quarter).contains("90"))
        #expect(ProgressTab.strengthCaption(.month).contains("90 days"))
        #expect(ProgressTab.strengthCaption(.all).contains("90 days"))
    }

    // MARK: History

    @Test func onlyAWeekWhollyToComeIsShort() {
        let today = at(2026, 12, 6)
        let this = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: at(2026, 11, 30)) }
        let next = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: at(2026, 12, 7)) }
        #expect(!WorkoutCalendarView.isAhead(this, today: today))
        #expect(WorkoutCalendarView.isAhead(next, today: today))
        // Its first day has come: the squares are back.
        #expect(!WorkoutCalendarView.isAhead(next, today: at(2026, 12, 7)))
        #expect(!WorkoutCalendarView.isAhead([], today: today))
    }

    // MARK: Export

    @Test func olderHealthDataShowsOnlyWhenThereIsSome() {
        #expect(!LegacyHealthArchive.isWorthShowing(files: [:], sleep: false, stepGoals: 0, restCredits: 0))
        #expect(LegacyHealthArchive.isWorthShowing(files: ["labs.json": Data()], sleep: false, stepGoals: 0, restCredits: 0))
        #expect(LegacyHealthArchive.isWorthShowing(files: [:], sleep: true, stepGoals: 0, restCredits: 0))
        #expect(LegacyHealthArchive.isWorthShowing(files: [:], sleep: false, stepGoals: 1, restCredits: 0))
        #expect(LegacyHealthArchive.isWorthShowing(files: [:], sleep: false, stepGoals: 0, restCredits: 1))
    }

    @Test func filesThatCantBeReadStillShow() {
        // Hiding them would take the way to erase them too.
        #expect(LegacyHealthArchive.isWorthShowing(files: nil, sleep: false, stepGoals: 0, restCredits: 0))
    }
}
#endif
