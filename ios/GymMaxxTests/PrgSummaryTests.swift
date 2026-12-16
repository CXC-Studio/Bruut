#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// A Monday-first Gregorian calendar in a fixed zone, so every run sees
/// the same weeks.
private func calendar() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.firstWeekday = 2
    c.timeZone = TimeZone(identifier: "America/New_York")!
    c.locale = Locale(identifier: "en_US_POSIX")
    return c
}

private func at(_ month: Int, _ day: Int, _ hour: Int = 18) -> Date {
    calendar().date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
}

private func log(_ month: Int, _ day: Int, volume: Int = 10_000) -> WorkoutLog {
    WorkoutLog(date: at(month, day), volume: volume, records: [])
}

/// Wednesday, Dec 16, 6 PM.
private let now = at(12, 16)

/// Progress counts every card from one log and one start date.
@MainActor
@Suite("Progress's range summary")
struct PrgSummaryTests {
    @Test func aMonthStartsOnTheMondayFourWeeksBack() {
        let logs = [log(11, 20), log(12, 9, volume: 12_000), log(12, 14, volume: 8_000)]
        let s = PrgSummary.make(range: .month, now: now, logs: logs, plates: [], calendar: calendar(), streak: 2, target: 4)
        #expect(s.from == calendar().startOfDay(for: at(11, 23)))
        #expect(s.bars.count == 4)
        #expect(s.weekCount == 4)
        #expect(s.workouts == 2)
        #expect(s.volume == 20_000)
        #expect(s.allWorkouts == 3)
        #expect(s.bars.last?.current == true)
        #expect(s.bars.last?.workouts == 1)
        #expect(s.bars.filter(\.current).count == 1)
    }

    @Test func barsAddUpToTheCards() {
        let logs = (0..<30).map { log(9 + $0 / 10, 1 + ($0 % 10) * 2, volume: 1_000 * ($0 + 1)) }
        for range in PrgRange.allCases {
            let s = PrgSummary.make(range: range, now: now, logs: logs, plates: [], calendar: calendar(), streak: 0, target: 3)
            #expect(s.bars.reduce(0) { $0 + $1.workouts } == s.workouts)
            #expect(s.bars.reduce(0) { $0 + $1.volume } == s.volume)
            #expect(s.bars.reduce(0) { $0 + $1.weeks } == s.weekCount)
        }
    }

    @Test func longHistoriesJoinWeeksButKeepThisWeekAlone() {
        let logs = [log(11, 16), log(11, 24), log(12, 1), log(12, 8), log(12, 15)]
        let s = PrgSummary.make(range: .all, now: now, logs: logs, plates: [], calendar: calendar(), streak: 0, target: 3,
                                maxBars: 2)
        #expect(s.weekCount == 5)
        #expect(s.bars.map(\.weeks) == [1, 3, 1])
        #expect(s.bars.last?.current == true)
        #expect(s.bars.last?.workouts == 1)
    }

    @Test func laterWorkoutsAndEmptyHistoriesCountNothing() {
        let s = PrgSummary.make(range: .quarter, now: now, logs: [log(12, 20)], plates: [], calendar: calendar(),
                                streak: 0, target: 3)
        #expect(s.workouts == 0)
        #expect(s.allWorkouts == 0)
        #expect(!s.hasHistory)
        #expect(s.bars.count == 13)
        let empty = PrgSummary.make(range: .all, now: now, logs: [], plates: [], calendar: calendar(), streak: 0, target: 3)
        #expect(empty.bars.count == 1)
        #expect(empty.volumePerWeek == 0)
    }

    @Test func weeklyAveragesLeaveThisWeekOut() {
        let logs = [log(12, 1, volume: 6_000), log(12, 8, volume: 4_000), log(12, 15, volume: 50_000)]
        let s = PrgSummary.make(range: .month, now: now, logs: logs, plates: [], calendar: calendar(), streak: 0, target: 3)
        // Three finished weeks (Nov 23, Nov 30, Dec 7): 10,000 between them.
        #expect(abs(s.volumePerWeek - 10_000.0 / 3) < 0.001)
        #expect(abs(s.workoutsPerWeek - 2.0 / 3) < 0.001)
    }

    @Test func theVolumePageShowsEightWeeksAndEveryWeek() {
        let logs = [log(9, 1), log(12, 8), log(12, 15)]
        let model = PrgVolumeModel.make(now: now, logs: logs, sets: [], calendar: calendar())
        #expect(model.recent.count == 8)
        #expect(model.recent.last?.current == true)
        #expect(model.all.first?.start == calendar().startOfDay(for: at(8, 31)))
        #expect(model.all.allSatisfy { $0.weeks == 1 })
        if let week = model.recent.last {
            #expect(model.workouts(in: week).map(\.start) == [at(12, 15)])
        }
    }
}

/// Health's estimates: rough ranges, never saved.
@MainActor
@Suite("Health's estimate pages")
struct HltEstimateTests {
    @Test func skippingSexWidensTheRangeToBoth() throws {
        let male = try #require(HltEnergy.estimate(age: 30, sex: .male, activity: .low, heightCm: 178, weightKg: 80))
        let female = try #require(HltEnergy.estimate(age: 30, sex: .female, activity: .low, heightCm: 178, weightKg: 80))
        let both = try #require(HltEnergy.estimate(age: 30, sex: .skip, activity: .low, heightCm: 178, weightKg: 80))
        #expect(both.range.lowerBound == min(male.range.lowerBound, female.range.lowerBound))
        #expect(both.range.upperBound == max(male.range.upperBound, female.range.upperBound))
        #expect(both.range.contains(both.middle))
        #expect(male.middle % 10 == 0)
    }

    @Test func outOfRangeInputsGiveNoEstimate() {
        #expect(HltEnergy.estimate(age: 18, sex: .male, activity: .low, heightCm: 178, weightKg: 80) == nil)
        #expect(HltEnergy.estimate(age: 30, sex: .male, activity: .low, heightCm: 100, weightKg: 80) == nil)
    }

    @Test func heightStepsAnInchOrACentimetreAndStaysInRange() {
        #expect(HltEnergy.heightText(177.8, units: .imperial) == "5′10″")
        #expect(HltEnergy.heightText(177.8, units: .metric) == "178 cm")
        #expect(HltEnergy.heightText(HltEnergy.step(177.8, by: 1, units: .imperial), units: .imperial) == "5′11″")
        #expect(HltEnergy.step(177.8, by: -1, units: .metric) == 177)
        #expect(HltEnergy.step(230, by: 1, units: .metric) == 230)
        #expect(HltEnergy.step(120, by: -1, units: .imperial) == 120)
    }

    @Test func weightStepsInTheShownUnit() {
        #expect(HltEnergy.stepWeight(80, by: 1, units: .metric) == 81)
        #expect(HltEnergy.stepWeight(35, by: -1, units: .metric) == 35)
        let lb = HltEnergy.stepWeight(80, by: 1, units: .imperial)
        #expect(abs(BodyUnits.imperial.mass(lb) - 177) < 0.001)
    }

    @Test func numbersNeedTrendAndHeight() throws {
        #expect(HltFacts(trendKg: nil, heightCm: 180, bodyFat: nil).bmi == nil)
        #expect(HltFacts(trendKg: 81, heightCm: nil, bodyFat: nil).protein == nil)
        let facts = HltFacts(trendKg: 81, heightCm: 180, bodyFat: nil)
        let bmi = try #require(facts.bmi)
        #expect(abs(bmi - 25) < 0.001)
        #expect(facts.protein != nil)
        #expect(facts.ffmi == nil)
        #expect(HltFacts(trendKg: 81, heightCm: 180, bodyFat: 15).ffmi != nil)
    }

    @Test func theStepsCardShowsSixDaysAndToday() {
        let cal = calendar()
        let history = [StepDay(date: cal.startOfDay(for: at(12, 14)), steps: 9_000, goal: 10_000),
                       StepDay(date: cal.startOfDay(for: at(12, 3)), steps: 4_000, goal: 10_000)]
        let week = HltSteps.week(history: history, today: 2_310, now: now, calendar: cal)
        #expect(week.count == 7)
        #expect(week.last?.steps == 2_310)
        #expect(week[4].steps == 9_000)
        #expect(week.map(\.steps).reduce(0, +) == 11_310)
        #expect(HltSteps.short(10_000) == "10k")
    }
}
#endif
