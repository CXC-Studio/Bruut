#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Rules added with design review 04: the lift page's headline, the
/// strength card and its sparklines, bars that grow, and changed words.
@MainActor
@Suite("Progress and Profile review 04")
struct ProgressReviewTests {
    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func bench(_ date: Date, _ weight: Int, _ reps: Int) -> LoggedSet {
        LoggedSet(lift: newBench().name, date: date, position: 0, weight: weight, reps: reps,
                  repsRight: nil, rpe: nil, record: false)
    }

    // MARK: The lift page's headline

    @Test func headlineIsTheBestOfTheChosenMetric() throws {
        let series = LiftSeries.build([bench(TestDay.one, 225, 5), bench(TestDay.two, 245, 1), bench(TestDay.three, 235, 5)],
                                      lift: newBench())
        let top = try #require(LiftHeadline.make(series, .topSet, in: .all, now: TestDay.three, calendar: utc))
        #expect(top.date == TestDay.two)
        #expect(top.gain > 0)
        #expect(top.from == TestDay.one)
        #expect(top.count == 3)
        #expect(!top.newBest)
        let volume = try #require(LiftHeadline.make(series, .volume, in: .all, now: TestDay.three, calendar: utc))
        #expect(volume.date == TestDay.three)
        #expect(volume.newBest)
    }

    @Test func headlineFollowsTheRange() throws {
        let later = TestDay.one.addingTimeInterval(100 * 86_400)
        let series = LiftSeries.build([bench(TestDay.one, 245, 5), bench(later, 225, 5)], lift: newBench())
        let all = try #require(LiftHeadline.make(series, .topSet, in: .all, now: later, calendar: utc))
        #expect(all.date == TestDay.one)
        #expect(all.count == 2)
        let month = try #require(LiftHeadline.make(series, .topSet, in: .month, now: later, calendar: utc))
        #expect(month.date == later)
        #expect(month.count == 1)
        #expect(month.gain == 0)
        #expect(!month.newBest)
    }

    @Test func headlineIsNilWithNothingInTheRange() {
        let series = LiftSeries.build([bench(TestDay.one, 225, 5)], lift: newBench())
        let later = TestDay.one.addingTimeInterval(200 * 86_400)
        #expect(LiftHeadline.make(series, .topSet, in: .month, now: later, calendar: utc)?.count == nil)
    }

    // MARK: Strength

    @Test func strengthSaysHoldingWhenFlatOrDown() {
        #expect(ProgressMax.strengthWords(nil)?.value == nil)
        #expect(ProgressMax.strengthWords(5)?.value == "+5%")
        #expect(ProgressMax.strengthWords(5)?.up == true)
        #expect(ProgressMax.strengthWords(0)?.value == "Holding")
        #expect(ProgressMax.strengthWords(-3)?.value == "Holding")
        #expect(ProgressMax.strengthWords(-3)?.up == false)
    }

    @Test func runningBestNeverFalls() {
        #expect(PrgSparkRule.runningBest([200, 190, 210, 205]) == [200, 200, 210, 210])
        #expect(PrgSparkRule.runningBest([190, 205, 215], from: 210) == [210, 210, 215])
        #expect(PrgSparkRule.runningBest([]).isEmpty)
    }

    @Test func sparklineScaleSpansAtLeastFivePercent() throws {
        // 2 up on 200 is 1%: the scale opens to 10, the line in its middle.
        let small = try #require(PrgSparkRule.scale([198, 200]))
        #expect(abs(small.span - 10) < 0.001)
        #expect(abs(small.lo - 194) < 0.001)
        // 40 up on 200 already spans more.
        let large = try #require(PrgSparkRule.scale([160, 200]))
        #expect(large.lo == 160)
        #expect(large.span == 40)
        let flat = try #require(PrgSparkRule.scale([200, 200]))
        #expect(abs((200 - flat.lo) / flat.span - 0.5) < 0.001)
        #expect(PrgSparkRule.scale([])?.span == nil)
    }

    // MARK: Bars

    @Test func barsGrowFromTheBaseline() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 41)
        let none = PrgBarShape(values: [10, 20], bars: [0, 1], peak: 20, scale: 0)
        #expect(none.path(in: rect).isEmpty)
        let half = PrgBarShape(values: [10, 20], bars: [1], peak: 20, scale: 0.5).path(in: rect).boundingRect
        #expect(abs(half.maxY - 40) < 0.5)
        #expect(abs(half.height - 20) < 0.5)
    }

    // MARK: Words

    @Test func volumeComparesInPlainWords() throws {
        // Wednesday, Dec 16 2026, 6 PM.
        let now = try #require(utc.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 18)))
        let before = try #require(utc.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 9)))
        let after = try #require(utc.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 9)))
        let less = PrgVolumeModel.make(now: now, logs: [WorkoutLog(date: before, volume: 12_000, records: []),
                                                        WorkoutLog(date: after, volume: 10_000, records: [])],
                                       sets: [], calendar: utc)
        let week = try #require(less.recent.last)
        #expect(less.line(for: week) == "\(PrgVolume.short(2_000)) \(Units.current.symbol) less than last week by this point")
        let same = PrgVolumeModel.make(now: now, logs: [WorkoutLog(date: before, volume: 9_000, records: []),
                                                        WorkoutLog(date: after, volume: 9_000, records: [])],
                                       sets: [], calendar: utc)
        let flat = try #require(same.recent.last)
        #expect(same.line(for: flat) == "Same as last week by this point")
    }

    @Test func widgetVolumeDropsAnEmptyDecimal() {
        #expect(WidgetText.short(41_000) == "41K")
        #expect(WidgetText.short(41_200) == "41.2K")
    }

    @Test func iconStandingCountsTowardTheGoal() {
        let p = IconProgress(workouts: 57, records: 4)
        #expect(AppIconWords.standing(.workouts(100), p) == "57 of 100 workouts")
        #expect(AppIconWords.standing(.records(10), p) == "4 of 10 records")
        #expect(AppIconWords.standing(.workouts(50), p) == IconUnlock.workouts(50).earned)
    }

    @Test func eraseSaysWhatGoes() {
        #expect(EraseProfileData.what(workouts: 57)
            == "57 workouts, your records, plan, body and water data. This can’t be undone.")
        #expect(EraseProfileData.what(workouts: 0) == "Your plan, body and water data. This can’t be undone.")
    }

    @Test func musclesNameTwoLiftsThenCount() {
        #expect(MusclesView.madeBy([(name: "Bench Press", sets: 8)]) == "Bench Press 8")
        #expect(MusclesView.madeBy([(name: "Bench Press", sets: 8), (name: "Dip", sets: 6), (name: "Fly", sets: 3)])
            == "Bench Press 8 · Dip 6 · +1 more")
    }
}
#endif
