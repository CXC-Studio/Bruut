#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The Health tab's verdict (DESIGN.md, "Health: A, the Verdict tab"): the
/// word, its colour and the sentence for each readiness band and each day,
/// the no-data block that leads with the plan, Readiness's why, and the
/// Sleep page's words and rows.
@MainActor
@Suite("Health verdict")
struct HealthVerdictTests {
    // MARK: The word and its colour

    @Test func readyIsAGreenWord() {
        #expect(HealthVerdict.word(.ready) == "Ready.")
        #expect(HealthVerdict.tone(.ready) == .green)
    }

    @Test func holdAndBackOffAreAmberWords() {
        #expect(HealthVerdict.word(.hold) == "Hold.")
        #expect(HealthVerdict.word(.backOff) == "Back off.")
        #expect(HealthVerdict.tone(.hold) == .amber)
        #expect(HealthVerdict.tone(.backOff) == .amber)
    }

    @Test func theTintIsNeverRed() {
        #expect(ReadinessBand.ready.tint == Sprint.green)
        #expect(ReadinessBand.hold.tint == Sprint.amber)
        #expect(ReadinessBand.backOff.tint == Sprint.amber)
    }

    // MARK: The sentence

    @Test func aTrainingDaySaysWhatReadinessDoesToTheWorkout() {
        #expect(HealthVerdict.sentence(band: .ready, day: .toDo, name: "Pull") == "Pull runs as written.")
        #expect(HealthVerdict.sentence(band: .hold, day: .toDo, name: "Pull") == "Pull keeps its weights and may trim sets.")
        #expect(HealthVerdict.sentence(band: .backOff, day: .toDo, name: "Pull") == "Rest, or a light technique day.")
    }

    /// Hold differs between programs (fewer sets) and routines (last time
    /// again), so no sentence promises "one set lighter".
    @Test func holdNeverPromisesOneSetLighter() {
        for day in [TrainToday.toDo, .underWay] {
            #expect(!HealthVerdict.sentence(band: .hold, day: day, name: "Pull").contains("one set"))
        }
    }

    @Test func aRestDaySaysSo() {
        #expect(HealthVerdict.sentence(band: .ready, day: .rest, name: "Pull") == "Rest day. Nothing to adjust.")
        #expect(HealthVerdict.sentence(band: .hold, day: .rest, name: "Pull") == "Rest day, and well timed.")
        #expect(HealthVerdict.sentence(band: .backOff, day: .rest, name: "Pull") == "Rest today, as readiness asks.")
    }

    @Test func aDayAlreadyTrainedSaysItIsDone() {
        for band in ReadinessBand.allCases {
            #expect(HealthVerdict.sentence(band: band, day: .done, name: "Pull") == "Pull is done for today.")
        }
    }

    @Test func aWorkoutUnderWaySaysSo() {
        #expect(HealthVerdict.sentence(band: .ready, day: .underWay, name: "Push") == "Push is under way.")
        #expect(HealthVerdict.sentence(band: .hold, day: .underWay, name: "Push") == "Push is under way, same weights.")
    }

    @Test func theChangeOnYesterdayHasItsArrow() {
        #expect(HealthVerdict.change(6) == "▲ 6")
        #expect(HealthVerdict.change(-4) == "▼ 4")
        #expect(HealthVerdict.change(0) == "=")
    }

    // MARK: No data

    @Test func noDataLeadsWithThePlan() {
        #expect(HealthVerdict.quietCaps(day: .toDo, name: "Pull") == "Today · Pull")
        #expect(HealthVerdict.quietTitle(day: .toDo, name: "Pull") == "Pull runs\nas written.")
        #expect(HealthVerdict.quietCaps(day: .rest, name: "Pull") == "Today · rest day")
        #expect(HealthVerdict.quietTitle(day: .rest, name: "Pull") == "Rest day.")
        #expect(HealthVerdict.quietTitle(day: .done, name: "Pull") == "Pull is done\nfor today.")
    }

    @Test func noDataSaysWhyInOneLine() {
        let notAsked = HealthVerdict.quietWhy(asked: false, nights: 0, lastNight: false, needed: 3, day: .toDo)
        #expect(notAsked == "Readiness can adjust it once a watch shares your sleep and heart rate with Apple Health.")
        let noNights = HealthVerdict.quietWhy(asked: true, nights: 0, lastNight: false, needed: 3, day: .rest)
        #expect(noNights == "Readiness can adjust your plan once a watch shares your sleep and heart rate with Apple Health.")
        let noLastNight = HealthVerdict.quietWhy(asked: true, nights: 9, lastNight: false, needed: 3, day: .toDo)
        #expect(noLastNight == "Nothing from last night in Apple Health, so readiness sits out today.")
        let learning = HealthVerdict.quietWhy(asked: true, nights: 2, lastNight: true, needed: 3, day: .toDo)
        #expect(learning == "Readiness starts after 3 nights of sleep in Apple Health. 2 so far.")
    }

    // MARK: Readiness's why

    @Test func everyReadingInsideSaysSo() {
        let items = [ReadinessWhy.Item(name: "sleep", side: 0), ReadinessWhy.Item(name: "HRV", side: 0),
                     ReadinessWhy.Item(name: "resting heart rate", side: 0)]
        #expect(ReadinessWhy.sentence(items) == "Sleep, HRV and resting heart rate all sit inside your normal.")
    }

    @Test func oneReadingOutsideIsNamed() {
        let items = [ReadinessWhy.Item(name: "sleep", side: 0), ReadinessWhy.Item(name: "HRV", side: 0),
                     ReadinessWhy.Item(name: "resting heart rate", side: 1)]
        #expect(ReadinessWhy.sentence(items) == "Sleep and HRV sit inside your normal. Resting heart rate runs a touch high.")
    }

    @Test func twoReadingsOutsideAreNamedByWay() {
        let items = [ReadinessWhy.Item(name: "sleep", side: 0), ReadinessWhy.Item(name: "HRV", side: -1),
                     ReadinessWhy.Item(name: "resting heart rate", side: 1)]
        #expect(ReadinessWhy.sentence(items) == "Sleep sits inside your normal. Resting heart rate runs high. HRV runs low.")
    }

    // MARK: Labs on the row

    @Test func theLabsRowCountsWhatsOutOfRange() {
        #expect(LabWords.count(["High", "High", nil, nil]).text == "2 high")
        #expect(LabWords.count(["Low", nil]).text == "1 low")
        #expect(LabWords.count(["High", "Low"]).text == "1 high · 1 low")
        let clean = LabWords.count([nil, nil])
        #expect(clean.text == "All in range")
        #expect(clean.out == false)
    }

    // MARK: Sleep

    @Test func lastNightAgainstYourNormal() {
        let normal = 6.8333...7.6667
        let inside = SleepWords.verdict(lastNight: 7.4, normal: normal)
        #expect(inside.text == "Inside your normal.")
        #expect(inside.tone == .green)
        let under = SleepWords.verdict(lastNight: 5.9, normal: normal)
        #expect(under.text == "Under your normal.")
        #expect(under.tone == .amber)
        let none = SleepWords.verdict(lastNight: nil, normal: normal)
        #expect(none.text == "Nothing from last night.")
        #expect(none.tone == .grey)
    }

    @Test func theChangeIsAgainstTheMiddleOfYourNormal() {
        let change = SleepWords.change(7.4, normal: 6.8333...7.6667)
        #expect(change?.value == "▲ 9")
        #expect(change?.word == "min")
        #expect(SleepWords.range(6.8333...7.6667) == "6:50 – 7:40")
    }

    @Test func theRowsWithAndWithoutReadiness() {
        let withReadiness = SleepWords.rows(readiness: (score: 78, word: "Ready"), normal: "6:50 – 7:40")
        #expect(withReadiness.map(\.title) == ["Readiness", "Your normal", "Sleep goal"])
        #expect(withReadiness.first?.value == "78 Ready")
        let without = SleepWords.rows(readiness: nil, normal: nil)
        #expect(without.map(\.title) == ["Readiness", "Sleep goal"])
        #expect(without.first?.value == "Needs a watch")
    }

    @Test func stagesShowOnlyWhenAppleHealthHasThem() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let awakeOnly = [SleepStages.Span(stage: .awake, start: start, end: start.addingTimeInterval(600))]
        #expect(SleepStages.from(awakeOnly) == nil)
        let staged = awakeOnly + [SleepStages.Span(stage: .deep, start: start.addingTimeInterval(600), end: start.addingTimeInterval(4_200))]
        let stages = SleepStages.from(staged)
        #expect(stages != nil)
        #expect(stages?.seconds(.deep) == 3_600)
        #expect(SleepWords.blocks(hasStages: true).contains("stages"))
        #expect(!SleepWords.blocks(hasStages: false).contains("stages"))
    }

    @Test func theDemoNightsMatchTheMockup() {
        let board = SleepBoard.demo
        #expect(board.nights.count == 14)
        #expect(SleepWords.hm(board.latest?.sleep ?? 0) == "7:24")
        #expect(SleepWords.hm(board.average) == "7:06")
        #expect(board.stages != nil)
        #expect(board.normalText == "6:50 – 7:40")
    }

    /// Last night's deep, core and REM add up to the hero (finding 19: the
    /// demo read 7:24 over stages of 7:27), and a night whose Health total
    /// differs from its stages reads as the stages on the Sleep page.
    @Test func lastNightsStagesAddUpToTheHero() throws {
        let board = SleepBoard.demo
        let stages = try #require(board.stages)
        let minutes = [SleepStages.Stage.deep, .core, .rem].map { Int((stages.seconds($0) / 60).rounded()) }
        let hero = Int(((board.latest?.sleep ?? 0) * 60).rounded())
        #expect(minutes.reduce(0, +) == hero)
        #expect(SleepWords.hm(board.latest?.sleep ?? 0) == "7:24")

        let overlapping = Night(date: .now, sleep: 7.0, hrv: nil, stages: stages)
        let shown = SleepBoard.reconciled(overlapping)
        #expect(Int((shown.sleep * 60).rounded()) == minutes.reduce(0, +))
        // A night with no stages keeps Health's total.
        let plain = Night(date: .now, sleep: 6.5, hrv: nil)
        #expect(SleepBoard.reconciled(plain).sleep == 6.5)
    }
}
#endif
