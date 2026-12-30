#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32, the Progress tab's audit: one weekly goal and one estimated max
/// on every screen, first weeks counted from the first workout, and a lift's
/// pages that say what the log holds.
@MainActor
@Suite("Build 32 audit: Progress", .serialized)
struct Build32ProgressFixesTests {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func at(_ month: Int, _ day: Int, _ hour: Int = 18) -> Date {
        utc.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    /// Wednesday, Dec 16, 2026, 6 PM.
    private var now: Date { at(12, 16) }

    private func log(_ month: Int, _ day: Int, _ hour: Int = 18, volume: Int = 10_000) -> WorkoutLog {
        WorkoutLog(date: at(month, day, hour), volume: volume, records: [])
    }

    private func summary(_ range: PrgRange, _ logs: [WorkoutLog], target: Int = 4) -> PrgSummary {
        PrgSummary.make(range: range, now: now, logs: logs, plates: [], calendar: utc, streak: 0, target: target)
    }

    private func row(_ lift: String, _ date: Date, _ position: Int, _ weight: Int, _ reps: Int, record: Bool = false) -> LoggedSet {
        LoggedSet(lift: lift, date: date, position: position, weight: weight, reps: reps, repsRight: nil, rpe: nil, record: record)
    }

    private func days(_ n: Int, before date: Date) -> Date { date.addingTimeInterval(-Double(n) * 86_400) }

    // MARK: One weekly goal (P1 N1)

    @Test func theWeekReadsAsOnHome() {
        #expect(PrgWeekWords.done(3, of: 6) == "3 of 6 done")
        #expect(PrgWeekWords.done(3, of: 0) == "3 done")
        // Two workouts on Monday are one day done, as Home counts them.
        let s = summary(.month, [log(12, 9), log(12, 14, 8), log(12, 14, 18), log(12, 15)], target: 6)
        #expect(s.workouts == 4)
        #expect(s.daysThisWeek == 2)
        #expect(s.weekText == "2 of 6 done")
    }

    @Test func theProgramsOwnDaysAreTheGoal() throws {
        let program = try #require(TrainingProgram.all.first { ProgramRun.trainingDays($0.name) == 6 })
        try withTrainingLog { d in
            d.set(4, forKey: "daysPerWeek")
            #expect(PrgSummary.current(range: .quarter, now: now, program: program.name).target == 6)
            #expect(PrgSummary.current(range: .quarter, now: now, program: "").target == 4)
        }
    }

    @Test func lastWeekKeepsTheGoalItHad() {
        let week = at(12, 7, 0)
        // On the program for all of it, or from its Monday.
        #expect(TrainingLog.recapTarget(yours: 4, program: 6, since: at(11, 2), week: week) == 6)
        #expect(TrainingLog.recapTarget(yours: 4, program: 6, since: week, week: week) == 6)
        // Started on the Wednesday, or none.
        #expect(TrainingLog.recapTarget(yours: 4, program: 6, since: at(12, 9, 0), week: week) == 4)
        #expect(TrainingLog.recapTarget(yours: 4, program: nil, since: nil, week: week) == 4)
    }

    // MARK: The first weeks (P1 F4)

    @Test func aRangeNeverStartsBeforeTheFirstWorkout() {
        let s = summary(.quarter, [log(12, 14), log(12, 15)])
        #expect(s.from == at(12, 14, 0))
        #expect(s.weekCount == 1)
        #expect(s.workoutsText == "This week")
        #expect(s.volumeText == "This week")
        // The bars keep their places, so one week isn't one wide block.
        #expect(s.bars.count == 13)
        #expect(s.bars.last?.workouts == 2)
    }

    @Test func averagesCountOnlyWeeksSinceTheFirstWorkout() {
        let s = summary(.quarter, [log(12, 1, volume: 6_000), log(12, 3, volume: 6_000), log(12, 8, volume: 8_000), log(12, 15)])
        #expect(s.weekCount == 3)
        #expect(s.workoutsText == "1.5 a week")
        #expect(abs(s.volumePerWeek - 10_000) < 0.001)
        // A log older than the range is counted from the range's start.
        let old = summary(.month, [log(3, 2), log(12, 8)])
        #expect(old.from == at(11, 23, 0))
        #expect(old.weekCount == 4)
    }

    @Test func theFirstDaySaysItsYearWhenItIsAnother() {
        let far = utc.date(from: DateComponents(year: 2024, month: 5, day: 6, hour: 12))!
        #expect(LiftSeries.shortDay(far, now: now).contains("2024"))
        #expect(!summary(.month, [log(12, 8)]).fromText.contains("2026"))
    }

    @Test func oneWorkoutHasNothingToHoldAgainst() {
        let first = [row("Bench Press", days(3, before: now), 0, 185, 5), row("Bench Press", days(3, before: now), 1, 185, 4)]
        #expect(ProgressMax.stronger([first], now: now) == nil)
        let second = first + [row("Bench Press", days(1, before: now), 0, 205, 5)]
        #expect((ProgressMax.stronger([second], now: now) ?? 0) > 0)
    }

    // MARK: One estimated max (P1 F1, F2)

    private func benchLift(_ sets: [LoggedSet], from: Date) -> PrgLift {
        PrgLift.make(.bench, series: LiftSeries.build(sets, lift: newBench()), from: from, now: now)
    }

    @Test func aLiftNeverVanishesAfterTwoWeeksOff() {
        let last = days(60, before: now)
        let bench = benchLift([row("Bench Press", days(67, before: now), 0, 205, 5), row("Bench Press", last, 0, 225, 5)],
                              from: days(28, before: now))
        #expect(bench.value == SmartSets.estimatedMax(weight: 225, reps: 5))
        #expect(bench.line == "\(Units.number(225)) × 5 · \(LiftSeries.shortDay(last, now: now))")
        // Nothing in the range moved it, so there is no change to print.
        #expect(bench.change == nil)
    }

    @Test func theRowIsTheBestAndHowFarItRose() {
        // Three lighter sessions after an old best of 236: never "228, −8".
        let sets = [row("Bench Press", days(50, before: now), 0, 236, 1), row("Bench Press", days(9, before: now), 0, 225, 1),
                    row("Bench Press", days(6, before: now), 0, 231, 1), row("Bench Press", days(2, before: now), 0, 228, 1)]
        let held = benchLift(sets, from: days(28, before: now))
        #expect(held.value == 236)
        #expect(held.change == 0)
        #expect(!held.rose)
        let up = benchLift(sets + [row("Bench Press", days(1, before: now), 0, 246, 1)], from: days(28, before: now))
        #expect(up.value == 246)
        #expect(up.change == 10)
        #expect(up.rose)
        #expect(up.line == "\(Units.number(246)) × 1")
    }

    @Test func oneSessionHasNoChangeAndNoneSaysSo() {
        let one = benchLift([row("Bench Press", days(2, before: now), 0, 185, 5)], from: days(28, before: now))
        #expect(one.value != nil)
        #expect(one.change == nil)
        let none = benchLift([], from: days(28, before: now))
        #expect(none.value == nil)
        #expect(none.line == "No set yet")
        // Sets of more than ten reps make no estimate, and are still sets.
        let high = benchLift([row("Bench Press", days(2, before: now), 0, 135, 15)], from: days(28, before: now))
        #expect(high.value == nil)
        #expect(high.line == "\(Units.number(135)) × 15")
        let asked = PrgLift.make(.bench, series: LiftSeries.build([], lift: newBench()), from: now, now: now, setup: 200)
        #expect(asked.value == 200)
        #expect(asked.line == "From your setup answer")
    }

    /// From the saved log, through the readers the tab and the page use.
    @Test func theRowAndTheLiftsPageAgree() throws {
        try withLiftHistory { _ in
            LiftHistory.add([logged("Bench Press", TestDay.one, 0, 225, 5), logged("Bench Press", TestDay.two, 0, 205, 5),
                             logged("Bench Press", TestDay.three, 0, 215, 5)])
            let later = TestDay.three.addingTimeInterval(20 * 86_400)
            let series = LiftPage.sessions(of: "Bench Press", now: later)
            let page = try #require(LiftHeadline.make(series, .estimate, in: .all, now: later))
            let tab = try #require(PrgLift.current(from: TestDay.two.addingTimeInterval(-3_600), now: later).first { $0.lift == .bench })
            #expect(tab.value.map { Units.value($0) } == page.value)
            #expect(tab.value == SmartSets.estimatedMax(weight: 225, reps: 5))
        }
    }

    // MARK: Bands (P2 N2)

    private func band() throws -> Lift { try #require(LiftKit.lift(named: "Band Row")) }

    @Test func aBandHasALevelAndNoMax() throws {
        let lift = try band()
        let series = LiftSeries.build([row(lift.name, days(9, before: now), 0, 2, 12), row(lift.name, days(2, before: now), 0, 3, 10)], lift: lift)
        #expect(!series.hasEstimate)
        #expect(!series.metrics.contains(.estimate))
        #expect(!series.metrics.contains(.volume))
        #expect(series.heroMetric == .topSet)
        #expect(series.sessions.allSatisfy { $0.estimate == nil })
        #expect(series.compactSet(series.sessions[1].top) == "Band 3 × 10")
        #expect(series.amountText(.topSet, 3) == "Band 3")
        #expect(series.gapText(.topSet, 1) == "1 band")
        #expect(series.gapText(.topSet, -2) == "2 bands")
        #expect(series.change(of: series.sessions[1]) == .up("+1 band"))
        // A level is no weight to turn into kilograms.
        #expect(series.shown(.topSet, 3, .kg) == 3)
    }

    @Test func aWeightKeepsItsWords() {
        let series = LiftSeries.build([row("Bench Press", now, 0, 225, 5)], lift: newBench())
        #expect(series.amountText(.estimate, 241) == "241 \(Units.current.symbol)")
        #expect(series.gapText(.topSet, -10) == "10 \(Units.current.symbol)")
    }

    // MARK: All lifts (P2 N3)

    @Test func allLiftsShowsTheTopSetNotTheLastOne() throws {
        let sets = [row("Bench Press", now, 0, 185, 5, record: true), row("Bench Press", now, 1, 135, 12)]
        let bench = try #require(AllLifts.tracked(sets, now: now) { _ in "" }.first)
        #expect(bench.top == "\(Units.number(185)) × 5")
        #expect(bench.record)
        // A record on a lighter set doesn't turn the top one gold.
        let light = [row("Bench Press", now, 0, 185, 5), row("Bench Press", now, 1, 135, 15, record: true)]
        #expect(AllLifts.tracked(light, now: now) { _ in "" }.first?.record == false)
    }

    @Test func aSetSaysWhatItsNumberIs() {
        #expect(AllLifts.setWords(row("Dip", now, 0, 25, 8), style: .weighted) == "+\(Units.number(25)) × 8")
        #expect(AllLifts.setWords(row("Assisted Pull-Up", now, 0, 40, 6), style: .assisted) == "\(Units.number(40)) assist × 6")
        #expect(AllLifts.setWords(row("Push-Up", now, 0, 0, 12), style: .bodyweight) == "12 reps")
        #expect(AllLifts.setWords(row("Band Row", now, 0, 3, 10), style: .load) == "Band 3 × 10")
    }

    // MARK: Gold (P2 F8)

    @Test func goldIsForASavedRecordOnly() throws {
        let first = row("Bench Press", days(9, before: now), 0, 205, 5)
        // More volume and a higher number, saved as no record.
        let more = LiftSeries.build([first, row("Bench Press", days(2, before: now), 0, 206, 5), row("Bench Press", days(2, before: now), 1, 206, 5)],
                                    lift: newBench())
        let volume = try #require(LiftHeadline.make(more, .volume, in: .all, now: now, calendar: utc))
        #expect(volume.newBest && !volume.record)
        let beat = LiftSeries.build([first, row("Bench Press", days(2, before: now), 0, 225, 5, record: true)], lift: newBench())
        let max = try #require(LiftHeadline.make(beat, .estimate, in: .all, now: now, calendar: utc))
        #expect(max.newBest && max.record)
        #expect(LiftHeadline.make(beat, .volume, in: .all, now: now, calendar: utc)?.record == false)
    }

    @Test func aFirstSessionIsABaselineInBests() throws {
        let only = LiftRecordBoard.build(LiftSeries.build([row("Bench Press", now, 0, 205, 5)], lift: newBench()), calendar: utc)
        #expect(!only.isRecord(try #require(only.topSet)))
        #expect(!only.isRecord(try #require(only.estimate)))
        let beat = LiftRecordBoard.build(LiftSeries.build([row("Bench Press", days(9, before: now), 0, 205, 5),
                                                           row("Bench Press", now, 0, 225, 5, record: true)], lift: newBench()), calendar: utc)
        #expect(beat.isRecord(try #require(beat.topSet)))
        #expect(beat.isRecord(try #require(beat.estimate)))
    }

    // MARK: The chart and the page (P2 F5, F6, F18, N1, N4)

    @Test func everyMainLiftCanHaveAGoal() {
        for lift in MainLift.allCases { #expect(LiftGoal.offers(lift.exercise)) }
        #expect(LiftGoal.offers("Barbell Row"))
        #expect(!LiftGoal.offers("Cable Fly"))
    }

    @Test func noScaleNumberPrintsUnderTheGoals() {
        #expect(PrgLiftScale.named([100, 74, 48, 22], goal: nil, factor: 1) == [0, 1, 2, 3])
        #expect(PrgLiftScale.named([100, 74, 48, 22], goal: 60, factor: 1) == [0, 1, 3])
        // Text more than twice as tall: every other line at most.
        #expect(PrgLiftScale.named([100, 74, 48, 22], goal: nil, factor: 2) == [0, 2])
        #expect(PrgLiftScale.gutter([220, 240], goal: nil, factor: 1) == 32)
        #expect(PrgLiftScale.gutter([220, 240], goal: nil, factor: 2.35) > 50)
    }

    @Test func aLiftWithSetsIsNeverSaidToHaveNone() {
        #expect(LiftPage.emptyWords(saved: 0, needsMachine: true, picked: false).title == "No sets yet")
        #expect(LiftPage.emptyWords(saved: 9, needsMachine: true, picked: false).title == "9 sets logged, no machine picked")
        #expect(LiftPage.emptyWords(saved: 1, needsMachine: true, picked: true).line == "1 set logged without it stays in your log.")
    }

    @Test func aLongHistoryScrollsAndAShortOneFits() {
        #expect(PrgVolumeModel.chartWidth(weeks: 8, in: 330) == nil)
        #expect(PrgVolumeModel.chartWidth(weeks: 41, in: 330) == nil)
        #expect(PrgVolumeModel.chartWidth(weeks: 156, in: 330) == 156 * PrgVolumeModel.barPitch)
        // Not measured yet.
        #expect(PrgVolumeModel.chartWidth(weeks: 156, in: 1) == nil)
    }
}
#endif
