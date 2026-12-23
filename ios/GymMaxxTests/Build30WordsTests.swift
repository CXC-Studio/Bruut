#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 30's small fixes: numbers and words that were wrong in kilograms,
/// without a month, or once a page had changed under the chart.
@MainActor
@Suite("Build 30 words and numbers")
struct Build30WordsTests {
    private var cal: Calendar { TrainingLog.calendar }

    private func at(_ year: Int, _ month: Int, _ day: Int) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func row(_ lift: Lift, _ date: Date, _ position: Int, _ weight: Int, _ reps: Int) -> LoggedSet {
        LoggedSet(lift: lift.name, date: date, position: position, weight: weight, reps: reps,
                  repsRight: nil, rpe: nil, record: false)
    }

    // MARK: This week, spoken

    @Test func theSpokenWeekIsTheNumberOnScreen() {
        // Already kilograms: never converted a second time.
        #expect(HomeWeekRow.spoken(volume: 25_000, unit: .kg, count: "3 of 6 done")
                == "\(25_000.formatted()) kilograms lifted, 3 of 6 done")
        #expect(HomeWeekRow.spoken(volume: 55_000, unit: .lb, count: "2 done")
                == "\(55_000.formatted()) pounds lifted, 2 done")
    }

    // MARK: Distance

    @Test func distanceFollowsTheUnit() {
        #expect(DistanceWords.symbol(.lb) == "mi")
        #expect(DistanceWords.symbol(.kg) == "km")
        #expect(abs(DistanceWords.value(26.2, .kg) - 42.1648) < 0.001)
        #expect(DistanceWords.value(26.2, .lb) == 26.2)
        #expect(DistanceWords.text(3.4, .lb) == "3.4 mi")
        #expect(DistanceWords.text(3.4, .kg) == "5.5 km")
        #expect(DistanceWords.spoken(3.4, .lb) == "3.4 miles")
        #expect(DistanceWords.spoken(3.4, .kg) == "5.5 kilometers")
        #expect(StepsTileWords.miles(3.4, .kg) == "5.5 km")
        #expect(StepsTileWords.miles(nil, .kg).hasSuffix(" km"))
        #expect(StepsTileWords.miles(nil, .lb).hasSuffix(" mi"))
    }

    @Test func aDistanceAwardAsksInYourUnit() {
        let miles = StepAwards.window([], id: "steps-marathon", name: "Marathon week", miles: 26.2, rung: 1, unit: .lb)
        #expect(miles.rule == "Cover 26.2 miles on foot in any seven days in a row.")
        let km = StepAwards.window([], id: "steps-marathon", name: "Marathon week", miles: 26.2, rung: 1, unit: .kg)
        #expect(km.rule == "Cover 42.2 kilometers (26.2 miles) on foot in any seven days in a row.")
        // The medal is the same one.
        #expect(km.mark == miles.mark)
        #expect(km.id == miles.id)
    }

    // MARK: All lifts

    @Test func anOlderLiftNamesItsMonth() {
        let now = at(2026, 12, 22)
        let spring = AllLifts.dayWord(at(2026, 3, 30), now: now, calendar: cal)
        #expect(spring == at(2026, 3, 30).formatted(.dateTime.month(.abbreviated).day()))
        let lastYear = AllLifts.dayWord(at(2025, 3, 30), now: now, calendar: cal)
        #expect(lastYear.contains("2025"))
        #expect(lastYear != spring)
        // This week's days too, as the other pages say them ("Dec 16", not
        // "Wed 16").
        let six = AllLifts.dayWord(at(2026, 12, 16), now: now, calendar: cal)
        #expect(six == at(2026, 12, 16).formatted(.dateTime.month(.abbreviated).day()))
        let seven = AllLifts.dayWord(at(2026, 12, 15), now: now, calendar: cal)
        #expect(seven == at(2026, 12, 15).formatted(.dateTime.month(.abbreviated).day()))
    }

    // MARK: The lift chart

    @Test func repsAtKeepsItsPointsWhenThePageReadsAgain() {
        let lift = newBench()
        let series = LiftSeries.build([
            row(lift, TestDay.one, 0, 225, 5), row(lift, TestDay.one, 1, 205, 8),
            row(lift, TestDay.two, 0, 225, 6), row(lift, TestDay.two, 1, 205, 9),
        ], lift: lift)
        let points = LiftPage.plotted(series, .repsAt, in: .all, now: TestDay.three)
        #expect(points.map(\.value) == [5.0, 6.0])
        let tops = LiftPage.plotted(series, .topSet, in: .all, now: TestDay.three)
        #expect(tops.count == 2)
    }

    // MARK: The weight chart

    @Test func theWeightScaleNeverRepeatsALabel() {
        let near = [82.5, 83.0, 83.5].map { WeightAxis.label($0, span: 1.5) }
        #expect(near == ["82.5", "83.0", "83.5"])
        let wide = [180.0, 185.0, 190.0].map { WeightAxis.label($0, span: 14) }
        #expect(wide == ["180", "185", "190"])
        #expect(WeightAxis.label(182.5, span: 8) == "182.5")
    }

    // MARK: The max calculator's goal

    @Test func aCalculatorGoalHasToBeatTheBest() throws {
        let made = try #require(LiftGoal.offered(lift: "Bench Press", best: 270, target: 285, date: TestDay.one))
        #expect(made == LiftGoal(name: "Bench Press", start: 270, target: 285, date: TestDay.one))
        // What it saves is what the lift's page reads.
        let data = try JSONEncoder().encode(made)
        #expect(LiftGoal.read(data) == made)
        #expect(LiftGoal.offered(lift: "Bench Press", best: 285, target: 285, date: TestDay.one) == nil)
        #expect(LiftGoal.offered(lift: "Bench Press", best: 0, target: 285, date: TestDay.one) == nil)
        #expect(LiftGoal.offered(lift: "Bench Press", best: 270, target: 100_001, date: TestDay.one) == nil)
    }

    // MARK: Edit profile

    @Test func theNameIsComparedAsSaveKeepsIt() {
        #expect(PrfEditProfilePage.kept("  Sam \n") == "Sam")
        #expect(PrfEditProfilePage.kept(String(repeating: "a", count: 60)).count == PrfEditProfilePage.nameLimit)
    }
}
#endif
