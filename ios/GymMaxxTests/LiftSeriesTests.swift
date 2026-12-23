#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The strength time machine's series: one point per workout, from the
/// sets saved on this phone, nothing made up between them.
@MainActor
@Suite("Strength history series")
struct LiftSeriesTests {
    private let day: TimeInterval = 86_400

    /// A UTC calendar, so spans land the same on every machine.
    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func set(_ lift: Lift, _ date: Date, _ position: Int, _ weight: Int, _ reps: Int,
                     right: Int? = nil, record: Bool = false) -> LoggedSet {
        LoggedSet(lift: lift.name, date: date, position: position, weight: weight, reps: reps,
                  repsRight: right, rpe: nil, record: record)
    }

    private var bench: Lift { newBench() }

    /// Incline DB Press: a pair of dumbbells, weight per hand.
    private var dumbbellPair: Lift { Mock.lifts[1] }

    /// Single-Arm DB Row: one dumbbell, left and right.
    private var oneArmRow: Lift { Lift.fresh(ExerciseLibrary.named("Single-Arm DB Row")!) }

    // MARK: Sessions

    @Test func setsAreGroupedByWorkoutOldestFirst() {
        let lift = bench
        let series = LiftSeries.build([
            set(lift, TestDay.two, 2, 235, 3),
            set(lift, TestDay.one, 0, 225, 5),
            set(lift, TestDay.two, 0, 230, 5),
            set(lift, TestDay.one, 1, 225, 5),
            set(lift, TestDay.two, 1, 230, 4),
        ], lift: lift)

        #expect(series.sessions.count == 2)
        #expect(series.sessions.map(\.date) == [TestDay.one, TestDay.two])
        #expect(series.sessions.map(\.setCount) == [2, 3])
        // Sets keep the order they were done in.
        #expect(series.sessions[1].sets.map(\.position) == [0, 1, 2])
        #expect(series.sessions[1].sets.map(\.weight) == [230, 230, 235])
    }

    @Test func topSetIsTheHeaviestThenTheMostReps() {
        let lift = bench
        let series = LiftSeries.build([
            set(lift, TestDay.one, 0, 225, 5),
            set(lift, TestDay.one, 1, 235, 3),
            set(lift, TestDay.one, 2, 235, 4),
            set(lift, TestDay.one, 3, 230, 8),
        ], lift: lift)

        let top = series.sessions.first?.top
        #expect(top?.weight == 235)
        #expect(top?.reps == 4)
        #expect(series.setText(LiftSeries.SetLine(weight: 235, reps: 4)) == "235 lb × 4")
    }

    @Test func aRecordSetMarksItsSession() {
        let lift = bench
        let series = LiftSeries.build([
            set(lift, TestDay.one, 0, 225, 5),
            set(lift, TestDay.two, 0, 235, 5, record: true),
            set(lift, TestDay.two, 1, 225, 5),
        ], lift: lift)

        #expect(series.sessions.map(\.record) == [false, true])
    }

    // MARK: Estimated max

    @Test func estimateIgnoresSetsOverTenReps() {
        let lift = bench
        let series = LiftSeries.build([
            // 135 × 15 would estimate higher than 185 × 8; it doesn't count.
            set(lift, TestDay.one, 0, 135, 15),
            set(lift, TestDay.one, 1, 185, 8),
            // A session of only high-rep sets has no estimate at all.
            set(lift, TestDay.two, 0, 135, 12),
        ], lift: lift)

        let first = series.sessions[0]
        #expect(first.estimate == SmartSets.estimatedMax(weight: 185, reps: 8))
        #expect(first.estimateFrom == LiftSeries.SetLine(weight: 185, reps: 8))
        #expect(series.sessions[1].estimate == nil)

        // The estimate chart skips that session instead of inventing a value.
        let points = series.points(.estimate, in: .all)
        #expect(points.count == 1)
        #expect(points.first?.date == TestDay.one)
        // Top set and volume still plot both.
        #expect(series.points(.topSet, in: .all).count == 2)
        #expect(series.points(.volume, in: .all).count == 2)
    }

    // MARK: Kit

    @Test func oneSideLiftsCountTheWeakerSide() {
        let lift = oneArmRow
        let series = LiftSeries.build([
            set(lift, TestDay.one, 0, 50, 10, right: 8),
            set(lift, TestDay.one, 1, 50, 9, right: 9),
            set(lift, TestDay.two, 0, 55, 10, right: 7),
        ], lift: lift)

        // 10 left and 8 right counts as 8, so 9 and 9 is the better set.
        #expect(series.sessions[0].top == LiftSeries.SetLine(weight: 50, reps: 9))
        #expect(series.sessions[1].top == LiftSeries.SetLine(weight: 55, reps: 7))
        #expect(series.sessions[1].estimate == SmartSets.estimatedMax(weight: 55, reps: 7))
        #expect(series.chipText(series.sessions[0].sets[0]) == "50×10/8")
    }

    @Test func dumbbellPairsStayPerHandAndVolumeCountsBoth() {
        let lift = dumbbellPair
        #expect(lift.isPair)
        let series = LiftSeries.build([
            set(lift, TestDay.one, 0, 75, 10),
            set(lift, TestDay.one, 1, 75, 8),
        ], lift: lift)

        let session = series.sessions[0]
        // The top set is the per-hand weight, labelled as such.
        #expect(session.top.weight == 75)
        #expect(series.setText(session.top) == "75 lb each hand × 10")
        #expect(series.unit(.topSet) == "lb each hand")
        // Volume counts both dumbbells, the same as the workout summary.
        #expect(session.volume == 75 * 2 * 18)
        let summary = [entry(75, 10), entry(75, 8)].reduce(0) { $0 + lift.volume(of: $1) }
        #expect(session.volume == summary)
        #expect(series.unit(.volume) == "lb")
    }

    @Test func oneSideDumbbellVolumeCountsOneBellBothSides() {
        let lift = oneArmRow
        let series = LiftSeries.build([set(lift, TestDay.one, 0, 50, 10, right: 8)], lift: lift)
        #expect(series.sessions[0].volume == 50 * 18)
        #expect(series.unit(.topSet) == "lb")
    }

    // MARK: Spans

    @Test func spansFilterFromToday() {
        let lift = bench
        let now = TestDay.three
        let series = LiftSeries.build([
            set(lift, now.addingTimeInterval(-400 * day), 0, 200, 5),
            set(lift, now.addingTimeInterval(-200 * day), 0, 210, 5),
            set(lift, now.addingTimeInterval(-30 * day), 0, 220, 5),
            set(lift, now.addingTimeInterval(-5 * day), 0, 225, 5),
        ], lift: lift)

        #expect(series.inSpan(.threeMonths, now: now, calendar: utc).count == 2)
        #expect(series.inSpan(.year, now: now, calendar: utc).count == 3)
        #expect(series.inSpan(.all, now: now, calendar: utc).count == 4)
        #expect(series.points(.topSet, in: .threeMonths, now: now, calendar: utc).map(\.value) == [220, 225])
        // Two sessions in the last 3 months is enough to open there.
        #expect(series.defaultSpan(now: now, calendar: utc) == .threeMonths)
    }

    @Test func aSparseHistoryOpensOnALongerSpan() {
        let lift = bench
        let now = TestDay.three
        let yearOnly = LiftSeries.build([
            set(lift, now.addingTimeInterval(-200 * day), 0, 210, 5),
            set(lift, now.addingTimeInterval(-20 * day), 0, 220, 5),
        ], lift: lift)
        #expect(yearOnly.defaultSpan(now: now, calendar: utc) == .year)

        let old = LiftSeries.build([
            set(lift, now.addingTimeInterval(-700 * day), 0, 200, 5),
            set(lift, now.addingTimeInterval(-500 * day), 0, 210, 5),
        ], lift: lift)
        #expect(old.defaultSpan(now: now, calendar: utc) == .all)
        #expect(old.points(.topSet, in: .threeMonths, now: now, calendar: utc).isEmpty)
    }

    // MARK: Change

    @Test func changeIsAgainstThePreviousSessionAndTheFirstInSpan() {
        let lift = bench
        let now = TestDay.three
        let series = LiftSeries.build([
            set(lift, now.addingTimeInterval(-200 * day), 0, 100, 5),
            set(lift, now.addingTimeInterval(-60 * day), 0, 110, 5),
            set(lift, now.addingTimeInterval(-30 * day), 0, 105, 5),
            set(lift, now.addingTimeInterval(-2 * day), 0, 120, 5),
        ], lift: lift)

        let all = series.points(.topSet, in: .all, now: now, calendar: utc)
        #expect(all.map(\.change) == [nil, 10, -5, 15])
        #expect(all.map(\.sinceFirst) == [0, 10, 5, 20])
        #expect(all.map(\.id) == [0, 1, 2, 3])
        // Gold on the chart: a new all-time best, never the first session.
        #expect(all.map(\.best) == [false, true, false, true])

        // In 3 months the first point still compares with the session before
        // it, which is outside the span; "since" starts from it.
        let recent = series.points(.topSet, in: .threeMonths, now: now, calendar: utc)
        #expect(recent.map(\.change) == [10, -5, 15])
        #expect(recent.map(\.sinceFirst) == [0, -5, 10])
        // A best is against every session before, in the span or not.
        #expect(recent.map(\.best) == [true, false, true])

        #expect(LiftSeries.delta(10) == "+10")
        #expect(LiftSeries.delta(-1250) == "−" + 1250.formatted())
        #expect(LiftSeries.delta(0.2) == nil)
    }

    // MARK: Empty and single

    @Test func noHistoryIsEmpty() {
        let series = LiftSeries.build([], lift: bench)
        #expect(series.isEmpty)
        #expect(series.points(.topSet, in: .all).isEmpty)
        #expect(series.bestSet == nil)
        #expect(series.bestEstimate == nil)
        #expect(series.mostVolume == nil)
        let board = LiftRecordBoard.build(series)
        #expect(board.isEmpty)
        #expect(board.reps.isEmpty)
        #expect(board.plates.isEmpty)
        #expect(board.topSet == nil)
        #expect(series.estimateChange() == nil)
        #expect(series.defaultSpan() == .all)
    }

    @Test func oneSessionIsOnePointWithNoChange() {
        let lift = bench
        let series = LiftSeries.build([set(lift, TestDay.one, 0, 225, 5), set(lift, TestDay.one, 1, 225, 4)], lift: lift)
        let points = series.points(.topSet, in: .all)
        #expect(points.count == 1)
        #expect(points.first?.change == nil)
        #expect(points.first?.sinceFirst == 0)
        #expect(series.bestSet?.date == TestDay.one)
        #expect(series.estimateChange(now: TestDay.one.addingTimeInterval(day)) == nil)
    }

    // MARK: Bests

    @Test func bestsComeFromTheRealSets() {
        let lift = bench
        let series = LiftSeries.build([
            set(lift, TestDay.one, 0, 225, 6),
            set(lift, TestDay.one, 1, 215, 6),
            set(lift, TestDay.two, 0, 245, 1),
            set(lift, TestDay.two, 1, 225, 5),
            set(lift, TestDay.three, 0, 185, 10),
        ], lift: lift)

        #expect(series.bestSet?.top == LiftSeries.SetLine(weight: 245, reps: 1))
        #expect(series.bestSet?.date == TestDay.two)
        // The rep records are the stored frontier: 225 × 5 and 215 × 6 are
        // covered by 225 × 6, so neither is listed on its own.
        let reps = LiftRecordBoard.build(series).reps
        #expect(reps.map(\.weight) == [245, 225, 185])
        #expect(reps.map(\.reps) == [1, 6, 10])
        #expect(reps.map(\.date) == [TestDay.two, TestDay.one, TestDay.three])
        #expect(reps.first?.estimate == SmartSets.estimatedMax(weight: 245, reps: 1))
        let best = [SmartSets.estimatedMax(weight: 225, reps: 6), SmartSets.estimatedMax(weight: 245, reps: 1),
                    SmartSets.estimatedMax(weight: 185, reps: 10)].compactMap { $0 }.max()
        #expect(series.bestEstimate?.estimate == best)
        #expect(series.mostVolume?.date == TestDay.one)
    }

    // MARK: Spans and thinning

    @Test func oneMonthIsOfferedButNeverOpenedOn() {
        let lift = bench
        let now = TestDay.three
        #expect(LiftSeries.Span.allCases.first == .month)
        let series = LiftSeries.build([
            set(lift, now.addingTimeInterval(-20 * day), 0, 220, 5),
            set(lift, now.addingTimeInterval(-5 * day), 0, 225, 5),
        ], lift: lift)
        #expect(series.inSpan(.month, now: now, calendar: utc).count == 2)
        #expect(series.defaultSpan(now: now, calendar: utc) == .threeMonths)
    }

    @Test func aLongYearThinsToTheBestSessionOfEachWeek() {
        let lift = bench
        let now = TestDay.three
        // 70 daily sessions, weights cycling so each week has one best.
        var sets: [LoggedSet] = []
        for i in 0..<70 {
            sets.append(set(lift, now.addingTimeInterval(-Double(70 - i) * day), 0, 200 + (i % 7) * 5, 5))
        }
        let series = LiftSeries.build(sets, lift: lift)
        let plot = series.plot(.topSet, in: .year, now: now, calendar: utc)
        #expect(plot.thinned == .week)
        #expect(plot.points.count < 70)
        #expect(plot.points.count >= 10)
        // Every kept point is a real session, in order, renumbered.
        let dates = Set(series.sessions.map(\.date))
        #expect(plot.points.allSatisfy { dates.contains($0.date) })
        #expect(plot.points.map(\.id) == Array(0..<plot.points.count))
        #expect(zip(plot.points, plot.points.dropFirst()).allSatisfy { $0.date < $1.date })
        // Short spans never thin.
        let recent = series.plot(.topSet, in: .threeMonths, now: now, calendar: utc)
        #expect(recent.thinned == nil)
        #expect(recent.points.count == 70)
    }

    @Test func thinningKeepsTheBestOfEachMonth() {
        let lift = bench
        func on(_ m: Int, _ d: Int) -> Date {
            utc.date(from: DateComponents(year: 2026, month: m, day: d, hour: 18))!
        }
        let series = LiftSeries.build([
            set(lift, on(1, 2), 0, 100, 5), set(lift, on(1, 10), 0, 120, 5),
            set(lift, on(1, 20), 0, 110, 5), set(lift, on(2, 3), 0, 105, 5),
        ], lift: lift)
        let all = series.points(.topSet, in: .all)
        let best = LiftSeries.thin(all, by: .month, calendar: utc, higherIsBetter: true)
        #expect(best.map(\.value) == [120.0, 105.0])
        #expect(best.map(\.sinceFirst) == [0.0, -15.0])
        // A kept point keeps its own change against the session before it.
        #expect(best.last?.change == -5.0)
        let least = LiftSeries.thin(all, by: .month, calendar: utc, higherIsBetter: false)
        #expect(least.map(\.value) == [100.0, 105.0])
    }

    // MARK: Reps at a weight

    @Test func repsAtFollowsOneWeight() {
        let lift = bench
        let series = LiftSeries.build([
            set(lift, TestDay.one, 0, 225, 5), set(lift, TestDay.one, 1, 225, 4), set(lift, TestDay.one, 2, 205, 8),
            set(lift, TestDay.two, 0, 225, 6), set(lift, TestDay.two, 1, 205, 9),
            set(lift, TestDay.three, 0, 230, 3),
        ], lift: lift)
        // 230 was done once, so it isn't a key weight.
        #expect(series.keyWeights() == [225, 205])
        #expect(series.metrics.contains(.repsAt))
        let at225 = series.points(.repsAt, in: .all, at: 225)
        #expect(at225.map(\.value) == [5.0, 6.0])
        #expect(at225.map(\.change) == [nil, 1.0])
        // No weight, no points; never a made-up one.
        #expect(series.points(.repsAt, in: .all).isEmpty)
        #expect(series.unit(.repsAt) == "reps")
    }

    @Test func bodyweightLiftsHaveNoRepsAt() {
        let lift = Lift.fresh(ExerciseLibrary.named("Push-Up")!)
        let series = LiftSeries.build([set(lift, TestDay.one, 0, 0, 12), set(lift, TestDay.two, 0, 0, 14)], lift: lift)
        #expect(series.keyWeights().isEmpty)
        #expect(series.metrics == [.topSet])
        #expect(!series.countsVolume)
        #expect(series.heroMetric == .topSet)
    }

    // MARK: Hero

    @Test func heroChangeIsTheBestNowAgainstTheBestThen() {
        let lift = bench
        let now = TestDay.three
        let series = LiftSeries.build([
            set(lift, now.addingTimeInterval(-100 * day), 0, 200, 5),
            set(lift, now.addingTimeInterval(-60 * day), 0, 210, 5),
            // A bad day: the best stays where it was.
            set(lift, now.addingTimeInterval(-20 * day), 0, 190, 5),
            set(lift, now.addingTimeInterval(-10 * day), 0, 220, 5),
        ], lift: lift)
        let e = { (w: Int) -> Double in Double(SmartSets.estimatedMax(weight: w, reps: 5) ?? 0) }
        #expect(series.heroMetric == .estimate)
        #expect(series.best(.estimate)?.value == e(220))
        #expect(series.improvement(.estimate, days: 30, now: now, calendar: utc) == e(220) - e(210))
        #expect(series.improvement(.estimate, days: 90, now: now, calendar: utc) == e(220) - e(200))
        // Nothing logged 200 days ago: nothing honest to compare with.
        #expect(series.improvement(.estimate, days: 200, now: now, calendar: utc) == nil)
        // Held: 0, not a drop, when the best didn't move.
        #expect(series.improvement(.estimate, days: 5, now: now, calendar: utc) == 0.0)
    }

    @Test func lessHelpCountsAsProgress() {
        let lift = Lift.fresh(ExerciseLibrary.named("Assisted Pull-Up")!)
        let now = TestDay.three
        let series = LiftSeries.build([
            set(lift, now.addingTimeInterval(-60 * day), 0, 50, 6),
            set(lift, now.addingTimeInterval(-10 * day), 0, 40, 6),
        ], lift: lift)
        #expect(!series.higherIsBetter(.topSet))
        #expect(series.best(.topSet)?.value == 40.0)
        #expect(series.improvement(.topSet, days: 30, now: now, calendar: utc) == 10.0)
    }

    // MARK: Session against session

    @Test func topSetsCompareTheWayTheRuleReads() {
        typealias L = LiftSeries.SetLine
        #expect(LiftSeries.compare(L(weight: 230, reps: 5), to: L(weight: 225, reps: 5), rule: .load, unit: "lb") == .up("+5 lb"))
        #expect(LiftSeries.compare(L(weight: 225, reps: 7), to: L(weight: 225, reps: 5), rule: .load, unit: "lb") == .up("+2 reps"))
        #expect(LiftSeries.compare(L(weight: 225, reps: 6), to: L(weight: 225, reps: 5), rule: .load, unit: "lb") == .up("+1 rep"))
        #expect(LiftSeries.compare(L(weight: 225, reps: 5), to: L(weight: 225, reps: 5), rule: .load, unit: "lb") == .same)
        #expect(LiftSeries.compare(L(weight: 220, reps: 8), to: L(weight: 225, reps: 5), rule: .load, unit: "lb each hand") == .down("−5 lb each hand"))
        #expect(LiftSeries.compare(L(weight: 40, reps: 6), to: L(weight: 50, reps: 6), rule: .assist, unit: "lb assist") == .up("10 lb less help"))
        #expect(LiftSeries.compare(L(weight: 0, reps: 12), to: L(weight: 0, reps: 10), rule: .reps, unit: "reps") == .up("+2 reps"))

        let lift = bench
        let series = LiftSeries.build([set(lift, TestDay.one, 0, 225, 5), set(lift, TestDay.two, 0, 230, 5)], lift: lift)
        #expect(series.change(of: series.sessions[0]) == .first)
        #expect(series.change(of: series.sessions[1]) == .up("+5 lb"))
    }

    @Test func theRecordSetIsTheOneThePlateWallHangs() {
        let lift = bench
        let series = LiftSeries.build([
            set(lift, TestDay.one, 0, 225, 5),
            set(lift, TestDay.one, 1, 235, 3, record: true),
            set(lift, TestDay.one, 2, 235, 2, record: true),
            set(lift, TestDay.one, 3, 240, 1),
        ], lift: lift)
        let s = series.sessions[0]
        #expect(series.recordIndex(in: s) == 1)
        #expect(series.topIndex(in: s) == 3)
        let plain = LiftSeries.build([set(lift, TestDay.one, 0, 225, 5)], lift: lift)
        #expect(plain.recordIndex(in: plain.sessions[0]) == nil)
    }

    // MARK: Record board

    @Test func theBoardSaysWhatEachBestBeat() {
        let lift = bench
        let series = LiftSeries.build([
            set(lift, TestDay.one, 0, 225, 5),
            set(lift, TestDay.two, 0, 235, 3, record: true),
            set(lift, TestDay.three, 0, 230, 8, record: true),
        ], lift: lift)
        let board = LiftRecordBoard.build(series, calendar: utc)

        #expect(board.topSet?.value == 235)
        #expect(board.topSet?.set == LiftSeries.SetLine(weight: 235, reps: 3))
        #expect(board.topSet?.date == TestDay.two)
        #expect(board.topSet?.beat == 225)
        #expect(board.topSet?.beatSet == LiftSeries.SetLine(weight: 225, reps: 5))
        #expect(board.topSet?.beatDate == TestDay.one)

        #expect(board.estimate?.value == SmartSets.estimatedMax(weight: 230, reps: 8))
        #expect(board.estimate?.set == LiftSeries.SetLine(weight: 230, reps: 8))
        #expect(board.estimate?.beat == SmartSets.estimatedMax(weight: 225, reps: 5))

        #expect(board.setVolume?.value == 230 * 8)
        #expect(board.setVolume?.beat == 225 * 5)
        #expect(board.sessionVolume?.value == 230 * 8)
        #expect(board.sessionVolume?.date == TestDay.three)

        // The timeline is the Plate Wall's: one plate per flagged workout.
        #expect(board.plates.count == 2)
        #expect(board.plates.map(\.date) == [TestDay.three, TestDay.two])
        let wall = PlateWall.plates(from: series.allSets, lift: { _ in lift })
        #expect(board.plates.map(\.id) == wall.map(\.id))
        #expect(board.bestPlate?.date == TestDay.two)
    }

    @Test func aFirstWorkoutBestIsABaselineNotARecord() {
        let lift = bench
        let series = LiftSeries.build([set(lift, TestDay.one, 0, 225, 5), set(lift, TestDay.two, 0, 215, 5)], lift: lift)
        let board = LiftRecordBoard.build(series)
        #expect(board.topSet?.date == TestDay.one)
        #expect(board.topSet?.beat == nil)
        #expect(board.plates.isEmpty)
        #expect(board.bestPlate == nil)
    }

    @Test func volumeSetsNeverCountRecords() {
        var lift = bench
        lift.keepsRecords = false
        let series = LiftSeries.build([set(lift, TestDay.one, 0, 225, 5), set(lift, TestDay.two, 0, 235, 5, record: true)], lift: lift)
        #expect(LiftRecordBoard.build(series).plates.isEmpty)
    }

    @Test func theLongestRunCountsWeeksInARow() {
        let base = TestDay.one
        let run = LiftRecordBoard.weekRun([0, 7, 14, 35, 42].map { base.addingTimeInterval(Double($0) * day) }, calendar: utc)
        #expect(run?.weeks == 3)
        // Two runs of two: the newer one.
        let tie = LiftRecordBoard.weekRun([0, 7, 21, 28].map { base.addingTimeInterval(Double($0) * day) }, calendar: utc)
        #expect(tie?.weeks == 2)
        #expect(tie?.end == utc.dateInterval(of: .weekOfYear, for: base.addingTimeInterval(28 * day))?.start)
        #expect(LiftRecordBoard.weekRun([], calendar: utc) == nil)
    }

    // MARK: How to

    @Test func everyWrittenGuideIsALibraryLiftWithRealContent() {
        for name in LiftHowTo.written {
            #expect(ExerciseLibrary.named(name) != nil, "\(name) isn't in the library")
        }
        for (_, alias) in LiftHowTo.aliases {
            #expect(LiftHowTo.written.contains(alias.base))
        }
        for g in LiftHowTo.allGuides {
            #expect(!g.steps.isEmpty)
            #expect(!g.cues.isEmpty)
            #expect(!g.mistakes.isEmpty)
            #expect((g.steps + g.cues + g.mistakes + g.setup).allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
            #expect(!Muscle.named(in: g.main ?? "").isEmpty || g.main == nil)
        }
    }

    /// No library lift ships without coaching: its own entry, or a declared
    /// base lift that is the same movement.
    @Test func everyLibraryLiftHasAGuide() {
        for e in ExerciseLibrary.all {
            #expect(LiftHowTo.hasGuide(e.name), "\(e.name) has no How to entry or base lift")
            let guide = LiftHowTo.guide(for: Lift.fresh(e))
            #expect(guide != nil, "\(e.name) has no How to guide")
            #expect((3...5).contains(guide?.steps.count ?? 0), "\(e.name) needs 3 to 5 steps")
        }
        // Coaching that's hard to describe briefly says to learn it first.
        for name in ["Turkish Get-Up", "DB Snatch", "KB Clean", "Pistol Squat"] {
            let safety = LiftHowTo.guide(for: Lift.fresh(ExerciseLibrary.named(name)!))?.safety ?? ""
            #expect(safety.contains("Learn this one with a coach or a light weight first."), "\(name)")
        }
    }

    @Test func libraryLiftsGetTheirGuideAndVariantsTheirBase() {
        // A library pick carries no steps of its own; the guide still finds it.
        let fresh = Lift.fresh(ExerciseLibrary.named("Bench Press")!)
        #expect(fresh.steps.isEmpty)
        #expect(LiftHowTo.guide(for: fresh)?.steps.count == 4)

        let weighted = LiftHowTo.guide(for: Lift.fresh(ExerciseLibrary.named("Weighted Pull-Up")!))
        let base = LiftHowTo.guide(for: Lift.fresh(ExerciseLibrary.named("Pull-Up")!))
        #expect(weighted?.steps == base?.steps)
        #expect((weighted?.setup.count ?? 0) == (base?.setup.count ?? 0) + 1)

        // A lift outside the library with no plan steps: nil, never another lift's steps.
        #expect(LiftHowTo.guide(for: PlateWall.fallback("Sled Push")) == nil)
    }

    @Test func theUITestDemoFollowsTheDemoTrend() {
        let lift = Mock.lifts[0]
        let series = LiftSeries.build(LiftSeries.demoSets(for: lift), lift: lift)
        #expect(series.sessions.count == lift.trend.count)
        #expect(series.sessions.allSatisfy { $0.setCount == lift.sets })
        #expect(series.sessions.first?.record == false)
    }
}
#endif
