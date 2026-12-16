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
    private func estimate(_ sex: CalcSex, age: Double = 30, cm: Double = 178) -> TDEE? {
        var i = CalcInput(units: .metric)
        i.values[.age] = age
        i.values[.height] = cm
        i.values[.weight] = 80
        i.sex = sex
        i.activity = .light
        return i.energy
    }

    @Test func skippingSexLandsBetweenBoth() throws {
        let male = try #require(estimate(.male))
        let female = try #require(estimate(.female))
        let both = try #require(estimate(.skip))
        #expect(abs(both.maintenance - (male.maintenance + female.maintenance) / 2) < 0.001)
        #expect(both.kcal(.maintain) % 10 == 0)
    }

    @Test func outOfRangeInputsGiveNoEstimate() {
        #expect(estimate(.male, age: 17) == nil)
        #expect(estimate(.male, cm: 100) == nil)
    }

    @Test func heightStepsAnInchOrACentimetreAndStaysInRange() {
        var feet = CalcInput(units: .imperial)
        feet.values[.height] = 70
        #expect(feet.text(.height) == "5′10″")
        feet.move(.height, up: true)
        #expect(feet.text(.height) == "5′11″")
        var cm = CalcInput(units: .metric)
        cm.values[.height] = 177.8
        cm.move(.height, up: false)
        #expect(cm.values[.height] == 177)
        cm.values[.height] = 230
        cm.move(.height, up: true)
        #expect(cm.values[.height] == 230)
        feet.values[.height] = feet.range(.height).lowerBound
        #expect(!feet.canStep(.height, up: false))
    }

    @Test func weightStepsInTheShownUnit() {
        var kg = CalcInput(units: .metric)
        kg.values[.weight] = 80
        kg.move(.weight, up: true)
        #expect(kg.values[.weight] == 80.5)
        kg.values[.weight] = 35
        kg.move(.weight, up: false)
        #expect(kg.values[.weight] == 35)
        var lb = CalcInput(units: .imperial)
        lb.values[.weight] = 176.4
        lb.move(.weight, up: true)
        #expect(lb.values[.weight] == 177)
    }

    @Test func numbersNeedWeightAndHeight() throws {
        var i = CalcInput(units: .metric)
        i.values[.height] = 180
        #expect(i.bmi == nil)
        #expect(i.protein(losing: false) == nil)
        i.values[.weight] = 81
        let bmi = try #require(i.bmi)
        #expect(abs(bmi - 25) < 0.001)
        #expect(i.protein(losing: false) != nil)
        #expect(i.lean == nil)
        i.values[.bodyFat] = 15
        #expect(i.lean != nil)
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
