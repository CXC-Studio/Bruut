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
        #expect(series.setText(session.top) == "75 lb each × 10")
        #expect(series.unit(.topSet) == "lb each")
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

        #expect(series.sessions(in: .threeMonths, now: now, calendar: utc).count == 2)
        #expect(series.sessions(in: .year, now: now, calendar: utc).count == 3)
        #expect(series.sessions(in: .all, now: now, calendar: utc).count == 4)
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

        // In 3 months the first point still compares with the session before
        // it, which is outside the span; "since" starts from it.
        let recent = series.points(.topSet, in: .threeMonths, now: now, calendar: utc)
        #expect(recent.map(\.change) == [10, -5, 15])
        #expect(recent.map(\.sinceFirst) == [0, -5, 10])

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
        #expect(series.repBests.isEmpty)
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
        // 225 × 5 is covered by 225 × 6, so 5 isn't listed on its own.
        #expect(series.repBests == [LiftSeries.SetLine(weight: 245, reps: 1),
                                    LiftSeries.SetLine(weight: 225, reps: 6),
                                    LiftSeries.SetLine(weight: 185, reps: 10)])
        let best = [SmartSets.estimatedMax(weight: 225, reps: 6), SmartSets.estimatedMax(weight: 245, reps: 1),
                    SmartSets.estimatedMax(weight: 185, reps: 10)].compactMap { $0 }.max()
        #expect(series.bestEstimate?.estimate == best)
        #expect(series.mostVolume?.date == TestDay.one)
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
