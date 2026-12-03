#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// A Monday-first Gregorian calendar in New York with an English locale,
/// so every run reads the same day names and numbers.
private func calendar() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.firstWeekday = 2
    c.timeZone = TimeZone(identifier: "America/New_York")!
    c.locale = Locale(identifier: "en_US")
    return c
}

private func day(_ cal: Calendar, _ y: Int, _ m: Int, _ d: Int) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d))!
}

private let english = Locale(identifier: "en_US")

/// The day rows (`DateStack`) and the goal charts' bar language: the words
/// each row shows and says, and how each bar is judged. Pure: fixed
/// calendars, locales and numbers.
@Suite("Day rows and goal bars")
struct DayRowsTests {
    // MARK: Date stack

    @Test func dateStackStacksTheDayLettersOverItsNumber() {
        let cal = calendar()
        let wed = day(cal, 2026, 12, 2)
        let letters: String = DateStackText.letters(wed, calendar: cal)
        let number: String = DateStackText.number(wed, calendar: cal)
        #expect(letters == "Wed")
        #expect(number == "2")
    }

    @Test func dateStackSaysTheRowAsOneSentence() {
        let cal = calendar()
        let wed = day(cal, 2026, 12, 2)
        let spoken: String = DateStackText.spoken(date: wed, state: "Goal met", detail: "8,421 steps · goal 8,000",
                                                  calendar: cal)
        #expect(spoken == "Wednesday, December 2. Goal met. 8,421 steps, goal 8,000.")
        let today: String = DateStackText.spoken(date: wed, state: "Rest", detail: nil, isToday: true, calendar: cal)
        #expect(today == "Today, Wednesday, December 2. Rest.")
    }

    // MARK: Goal bars

    @Test func barsAreGreenWhenMetWhiteWhenNotAndDashedWhileFillingIn() {
        #expect(GoalBarState.of(met: true, isCurrent: false) == .met)
        #expect(GoalBarState.of(met: false, isCurrent: false) == .missed)
        #expect(GoalBarState.of(met: false, isCurrent: true) == .today)
        #expect(GoalBarState.of(met: true, isCurrent: true) == .todayMet)
        #expect(GoalBarState.of(met: false, isCurrent: false, isFuture: true) == .future)
        let today = GoalBarState.today
        let todayMet = GoalBarState.todayMet
        let met = GoalBarState.met
        #expect(today.isDashed && !today.isGreen)
        #expect(todayMet.isDashed && todayMet.isGreen)
        #expect(!met.isDashed && met.isGreen)
    }

    @Test @MainActor func theLegendIsWords() {
        let both: String = GoalBars.legend()
        #expect(both == "Green met the goal · dashed is today so far")
        let past: String = GoalBars.legend(today: nil)
        #expect(past == "Green met the goal")
        let noTarget: String = GoalBars.legend(met: nil, today: "this hour so far")
        #expect(noTarget == "Dashed is this hour so far")
    }

    @Test @MainActor func toneSetsTheStateColour() {
        #expect(DateStackTone.met.kind == .trained)
        #expect(DateStackTone.rest.kind == .rest)
        #expect(DateStackTone.record.kind == .record)
        #expect(DateStackTone.open.kind == .open)
    }

    @Test func scrubStaysOnBarsThatHaveHappened() {
        let none: Int? = GoalScrub.index(nil, last: 6)
        let past: Int? = GoalScrub.index(9, last: 3)
        let before: Int? = GoalScrub.index(-2, last: 3)
        let empty: Int? = GoalScrub.index(1, last: nil)
        #expect(none == nil)
        #expect(past == 3)
        #expect(before == 0)
        #expect(empty == nil)
    }

    // MARK: Steps

    @Test func stepDaysSayMetShortOrToGo() {
        let cal = calendar()
        let d = day(cal, 2026, 12, 1)
        let met = StepDayWords.row(StepDayValue(date: d, steps: 12_400, goal: 10_000), miles: 5.12, isToday: false, locale: english)
        #expect(met == StepDayWords.Row(state: "Goal met", tone: .met, detail: "12,400 steps · goal 10,000 · 5.1 mi"))

        let short = StepDayWords.row(StepDayValue(date: d, steps: 7_900, goal: 10_000), isToday: false, locale: english)
        #expect(short == StepDayWords.Row(state: "2,100 short", tone: .open, detail: "7,900 steps · goal 10,000"))

        let today = StepDayWords.row(StepDayValue(date: d, steps: 7_900, goal: 10_000), isToday: true, locale: english)
        #expect(today == StepDayWords.Row(state: "2,100 to go", tone: .open, detail: "7,900 so far · goal 10,000"))
    }

    @Test func stepDaysExcusedPausedAndEmpty() {
        let cal = calendar()
        let d = day(cal, 2026, 12, 1)
        let sick = StepDayWords.row(StepDayValue(date: d, steps: 1_200, goal: 10_000, excused: true), isToday: false, locale: english)
        #expect(sick.state == "Excused")
        #expect(sick.tone == .rest)

        let paused = StepDayWords.row(StepDayValue(date: d, steps: 3_000, goal: 0), isToday: false, locale: english)
        #expect(paused == StepDayWords.Row(state: "Goal paused", tone: .rest, detail: "3,000 steps"))

        let empty = StepDayWords.row(StepDayValue(date: d, steps: 0, goal: 10_000), isToday: false, locale: english)
        #expect(empty == StepDayWords.Row(state: "No steps recorded", tone: .rest, detail: "goal 10,000"))
    }

    // MARK: Water

    @Test func waterDaysSayMetShortOrToGo() {
        let oz = WaterUnit.ounces
        let goal = oz.inMilliliters(100)
        let met = WaterDayWords.row(milliliters: oz.inMilliliters(104), drinks: 8, goal: goal, unit: oz, isToday: false)
        #expect(met.state == "Goal met")
        #expect(met.tone == .met)
        #expect(met.detail == "104 oz · 8 drinks")

        let short = WaterDayWords.row(milliliters: oz.inMilliliters(64), drinks: 6, goal: goal, unit: oz, isToday: false)
        #expect(short.state == "36 oz short")
        #expect(short.tone == .open)
        #expect(short.spokenState == "36 ounces short")
        #expect(short.spokenDetail == "64 ounces, 6 drinks")

        let today = WaterDayWords.row(milliliters: oz.inMilliliters(64), drinks: 1, goal: goal, unit: oz, isToday: true)
        #expect(today.state == "36 oz to go")
        #expect(today.detail == "64 oz so far · 1 drink")
    }

    @Test func waterDayWithNothingIsNotJudged() {
        let oz = WaterUnit.ounces
        let none = WaterDayWords.row(milliliters: 0, drinks: 0, goal: oz.inMilliliters(100), unit: oz, isToday: false)
        #expect(none.state == "Nothing logged")
        #expect(none.tone == .rest)
        #expect(none.detail == "Goal 100 oz")
        #expect(WaterDayWords.met(oz.inMilliliters(100) - 0.4, goal: oz.inMilliliters(100)))
        #expect(!WaterDayWords.met(oz.inMilliliters(99), goal: oz.inMilliliters(100)))
    }

    // MARK: Eat

    @Test func eatDaysAreOnTargetWithinTenPercent() {
        let cal = calendar()
        let d = day(cal, 2026, 12, 1)
        let on = EatDay(date: d, eaten: 2_610, active: 520)
        #expect(EatDayWords.onTarget(on, target: 2_680))
        #expect(EatDayWords.row(on, target: 2_680, locale: english)
                == EatDayWords.Row(state: "On target", tone: .met, detail: "2,610 eaten · 520 active"))
        #expect(EatDayWords.bar(on, target: 2_680) == .met)

        let over = EatDay(date: d, eaten: 3_120)
        #expect(EatDayWords.delta(over, target: 2_680) == 440)
        #expect(EatDayWords.row(over, target: 2_680, locale: english)
                == EatDayWords.Row(state: "440 over", tone: .open, detail: "3,120 eaten"))
        #expect(EatDayWords.bar(over, target: 2_680) == .missed)

        let under = EatDay(date: d, eaten: 1_900, active: 300)
        #expect(EatDayWords.row(under, target: 2_680, locale: english).state == "780 under")
    }

    @Test func eatTodayIsDashedAndCountsDown() {
        let cal = calendar()
        let d = day(cal, 2026, 12, 3)
        let today = EatDay(date: d, eaten: 1_842, active: 482, isToday: true)
        #expect(EatDayWords.bar(today, target: 2_680) == .today)
        #expect(EatDayWords.row(today, target: 2_680, locale: english)
                == EatDayWords.Row(state: "838 left", tone: .open, detail: "1,842 eaten so far · 482 active"))

        let nothing = EatDay(date: d, eaten: 0, isToday: true)
        #expect(EatDayWords.row(nothing, target: 2_680, locale: english)
                == EatDayWords.Row(state: "2,680 left", tone: .open, detail: "Nothing counted yet"))
    }

    @Test func eatDaysUnderTheFloorAreNotLogged() {
        let cal = calendar()
        let d = day(cal, 2026, 11, 30)
        let barely = EatDay(date: d, eaten: 250)
        #expect(!EatDayWords.logged(barely))
        #expect(EatDayWords.bar(barely, target: 2_680) == .future)
        #expect(EatDayWords.row(barely, target: 2_680, locale: english)
                == EatDayWords.Row(state: "Not logged", tone: .rest, detail: "Target 2,680"))
    }

    @Test func eatAxisReachesPastTheBiggestGap() {
        let cal = calendar()
        let d = day(cal, 2026, 12, 1)
        let days = [EatDay(date: d, eaten: 3_120), EatDay(date: d, eaten: 2_000), EatDay(date: d, eaten: 100)]
        // The biggest logged gap is 680 under; 100 kcal isn't logged.
        let reach: Int = EatDayWords.reach(days, target: 2_680)
        let expected = Int(Double(680) * 1.15)
        #expect(reach == expected)
        let quiet: Int = EatDayWords.reach([EatDay(date: d, eaten: 2_680)], target: 2_680)
        #expect(quiet == 536)
        #expect(EatDayWords.axis(400) == "+400")
        #expect(EatDayWords.axis(-400) == "−400")
        #expect(EatDayWords.axis(0) == "Goal")
    }

    // MARK: Calendar

    @Test func calendarListsTrainedDaysNewestFirst() {
        let cal = calendar()
        let a = day(cal, 2026, 11, 2), b = day(cal, 2026, 11, 4), c = day(cal, 2026, 11, 5)
        let days = [
            HeatmapDay(date: a, isToday: false, isFuture: false, workouts: [CalendarWorkout(start: a, volume: 9_000, sets: 12, name: "Pull Day")]),
            HeatmapDay(date: b, isToday: false, isFuture: false, workouts: []),
            HeatmapDay(date: c, isToday: false, isFuture: false, workouts: [CalendarWorkout(start: c, volume: 21_300, records: ["Bench Press"], sets: 18, name: "Push Day")]),
        ]
        let listed = CalendarDayWords.listed(days)
        #expect(listed.map(\.date) == [c, a])

        let record = CalendarDayWords.row(listed[0], locale: english)
        #expect(record == CalendarDayWords.Row(state: "New record", tone: .record, detail: "Push Day · 18 sets · 21,300 lb"))
        let trained = CalendarDayWords.row(listed[1], locale: english)
        #expect(trained == CalendarDayWords.Row(state: "Trained", tone: .met, detail: "Pull Day · 12 sets · 9,000 lb"))
    }
}
#endif
