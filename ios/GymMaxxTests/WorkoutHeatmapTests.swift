#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// A Gregorian calendar in a fixed zone, so every run sees the same days
/// whatever the machine's own zone and week start.
private func gregorian(firstWeekday: Int, zone: String = "America/New_York") -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.firstWeekday = firstWeekday
    c.timeZone = TimeZone(identifier: zone)!
    c.locale = Locale(identifier: "en_US_POSIX")
    return c
}

/// A wall-clock time in the calendar's zone.
private func at(_ cal: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func workout(_ date: Date, records: [String] = [], finished: Date? = nil) -> WorkoutLog {
    WorkoutLog(date: date, volume: 10_000, records: records, finished: finished)
}

/// The Profile heatmap's five weeks and the calendar's months, from logs,
/// a calendar and a fixed "now". Pure: nothing is read from or saved to
/// the phone.
@MainActor
@Suite("Workout heatmap")
struct WorkoutHeatmapTests {
    // MARK: Shape and week alignment

    @Test func mondayFirstGridEndsWithThisWeek() {
        let cal = gregorian(firstWeekday: 2)
        // Wednesday 2 December 2026.
        let now = at(cal, 2026, 12, 2, 15)
        let map = WorkoutHeatmap.make(logs: [], sets: [], calendar: cal, now: now)

        #expect(map.weeks.count == 5)
        #expect(map.weeks.allSatisfy { $0.count == 7 })
        #expect(map.days.count == 35)
        // Monday 2 Nov to Sunday 6 Dec.
        #expect(map.days.first?.date == at(cal, 2026, 11, 2, 0))
        #expect(map.days.last?.date == at(cal, 2026, 12, 6, 0))
        // Every column starts on a Monday.
        #expect(map.weeks.allSatisfy { cal.component(.weekday, from: $0[0].date) == 2 })
        // Today is in the last column, third row.
        #expect(map.weeks[4][2].isToday)
        #expect(map.today?.date == at(cal, 2026, 12, 2, 0))
        #expect(map.days.filter(\.isToday).count == 1)
        expectConsecutive(map.days, cal)
    }

    @Test func sundayFirstGridEndsWithThisWeek() {
        let cal = gregorian(firstWeekday: 1)
        let now = at(cal, 2026, 12, 2, 15)
        let map = WorkoutHeatmap.make(logs: [], sets: [], calendar: cal, now: now)

        #expect(map.weeks.count == 5)
        #expect(map.weeks.allSatisfy { $0.count == 7 })
        // Sunday 1 Nov to Saturday 5 Dec.
        #expect(map.days.first?.date == at(cal, 2026, 11, 1, 0))
        #expect(map.days.last?.date == at(cal, 2026, 12, 5, 0))
        #expect(map.weeks.allSatisfy { cal.component(.weekday, from: $0[0].date) == 1 })
        // Wednesday is the fourth row when weeks start on Sunday.
        #expect(map.weeks[4][3].isToday)
        expectConsecutive(map.days, cal)
    }

    @Test func daysAfterTodayAreFlaggedAndStayEmpty() {
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 12, 2, 15)
        // A log dated tomorrow, as a phone with its clock set wrong might save.
        let logs = [workout(at(cal, 2026, 12, 3, 9)), workout(at(cal, 2026, 12, 2, 7))]
        let map = WorkoutHeatmap.make(logs: logs, sets: [], calendar: cal, now: now)

        let future = map.days.filter(\.isFuture)
        #expect(future.map(\.date) == (3...6).map { at(cal, 2026, 12, $0, 0) })
        #expect(future.allSatisfy { $0.workouts.isEmpty && $0.level == .future })
        #expect(map.today?.isFuture == false)
        #expect(map.today?.trained == true)
        #expect(map.workouts == 1)
    }

    // MARK: Which day a workout counts on

    @Test func aLateWorkoutCountsOnTheDayItStarted() {
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 12, 2, 15)
        let start = at(cal, 2026, 11, 24, 23, 30)
        let end = at(cal, 2026, 11, 25, 0, 40)
        let map = WorkoutHeatmap.make(logs: [workout(start, finished: end)], sets: [], calendar: cal, now: now)

        let tuesday = map.days.first { $0.date == at(cal, 2026, 11, 24, 0) }
        let wednesday = map.days.first { $0.date == at(cal, 2026, 11, 25, 0) }
        #expect(tuesday?.workouts.count == 1)
        #expect(wednesday?.trained == false)
        #expect(tuesday?.duration == TimeInterval(70 * 60))
    }

    @Test func twoWorkoutsOnOneDayBothShow() throws {
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 12, 2, 15)
        let morning = at(cal, 2026, 11, 24, 7)
        let evening = at(cal, 2026, 11, 24, 18)
        let sets = [
            logged("Bench Press", morning, 0, 185, 5), logged("Bench Press", morning, 1, 185, 5),
            logged("Bent-Over Row", morning, 0, 135, 8),
            logged("Back Squat", evening, 0, 225, 5), logged("Back Squat", evening, 1, 225, 5),
            logged("bench press", evening, 0, 155, 10),
        ]
        // Saved out of order: the day still lists them earliest first.
        let logs = [workout(evening, records: ["Back Squat"]), workout(morning)]
        let map = WorkoutHeatmap.make(logs: logs, sets: sets, calendar: cal, now: now)

        let day = try #require(map.days.first { $0.date == at(cal, 2026, 11, 24, 0) })
        #expect(day.workouts.map(\.start) == [morning, evening])
        #expect(day.workouts.map(\.sets) == [3, 3])
        #expect(day.workouts[0].lifts == ["Bench Press", "Bent-Over Row"])
        #expect(day.workouts[0].title == "Bench Press & Bent-Over Row")
        #expect(day.liftNames == ["Bench Press", "Bent-Over Row", "Back Squat"])
        #expect(day.liftLine(showing: 2) == "Bench Press, Bent-Over Row + 1 more")
        #expect(day.showsLiftLine)
        #expect(day.sets == 6)
        // Bench counted once across the two.
        #expect(day.lifts == 3)
        #expect(day.title == "2 workouts")
        #expect(day.level == .record)
        #expect(map.workouts == 2)
        #expect(map.daysTrained == 1)
    }

    @Test func threeLooksOnlyAndARecordIsADot() {
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 12, 2, 15)
        let logs = [workout(at(cal, 2026, 11, 30, 18)), workout(at(cal, 2026, 12, 1, 18), records: ["Deadlift"])]
        let map = WorkoutHeatmap.make(logs: logs, sets: [], calendar: cal, now: now)

        let week = map.weeks[4]
        let looks: [HeatmapDay.Level] = [.trained, .record, .rest, .future, .future, .future, .future]
        #expect(week.map(\.level) == looks)
        // No sets saved (as in UI test runs): named plainly, counts left out.
        #expect(week[0].title == "Workout")
        #expect(week[0].lifts == 0)
        #expect(week[2].title == "Nothing logged yet")
        #expect(map.weeks[3][0].title == "Rest day")
    }

    // MARK: Daylight saving

    @Test func theWeekClocksFallBackStillHasSevenDays() {
        // New York leaves daylight time at 2:00 on Sunday 1 November 2026.
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 11, 4, 15)
        let logs = [workout(at(cal, 2026, 11, 1, 0, 30)),   // still daylight time
                    workout(at(cal, 2026, 11, 1, 23, 30)),  // standard time
                    workout(at(cal, 2026, 11, 2, 0, 30))]
        let map = WorkoutHeatmap.make(logs: logs, sets: [], calendar: cal, now: now)

        #expect(map.days.count == 35)
        #expect(map.days.first?.date == at(cal, 2026, 10, 5, 0))
        #expect(map.days.last?.date == at(cal, 2026, 11, 8, 0))
        expectConsecutive(map.days, cal)
        // The week of 26 Oct is an hour longer, and still seven days.
        let longWeek = map.weeks[3]
        #expect(longWeek.first?.date == at(cal, 2026, 10, 26, 0))
        #expect(map.weeks[4][0].date.timeIntervalSince(longWeek[0].date) == TimeInterval(7 * 86_400 + 3_600))
        let sunday = map.days.first { $0.date == at(cal, 2026, 11, 1, 0) }
        let monday = map.days.first { $0.date == at(cal, 2026, 11, 2, 0) }
        #expect(sunday?.workouts.count == 2)
        #expect(monday?.workouts.count == 1)
    }

    @Test func theWeekClocksSpringForwardStillHasSevenDays() throws {
        // London moves to summer time at 1:00 on Sunday 29 March 2026.
        let cal = gregorian(firstWeekday: 2, zone: "Europe/London")
        let now = at(cal, 2026, 4, 1, 15)
        let map = WorkoutHeatmap.make(logs: [workout(at(cal, 2026, 3, 29, 23, 30))], sets: [], calendar: cal, now: now)

        #expect(map.days.count == 35)
        expectConsecutive(map.days, cal)
        let shortWeek = try #require(map.weeks.first { $0[0].date == at(cal, 2026, 3, 23, 0) })
        let next = try #require(map.weeks.first { $0[0].date == at(cal, 2026, 3, 30, 0) })
        #expect(next[0].date.timeIntervalSince(shortWeek[0].date) == TimeInterval(7 * 86_400 - 3_600))
        #expect(shortWeek[6].trained)
    }

    // MARK: No history

    @Test func anEmptyHistoryShowsRestAndNoMonths() {
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 12, 2, 15)
        let map = WorkoutHeatmap.make(logs: [], sets: [], calendar: cal, now: now)

        #expect(map.days.count == 35)
        #expect(map.days.allSatisfy { !$0.trained })
        #expect(map.days.filter { !$0.isFuture }.allSatisfy { $0.level == .rest })
        #expect(map.workouts == 0)
        #expect(map.records == 0)
        #expect(map.daysThisWeek == 0)
        #expect(map.latestTrained == nil)
        #expect(map.today != nil)
        #expect(map.summary == "Finished workouts fill in their day")
        #expect(CalendarMonth.months(logs: [], sets: [], calendar: cal, now: now).isEmpty)
    }

    // MARK: Summary counts

    @Test func theSummaryCountsWorkoutsAndDaysThisWeek() {
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 12, 2, 15)
        let logs = [
            // This week: Monday, and twice on Tuesday with a record.
            workout(at(cal, 2026, 11, 30, 18)),
            workout(at(cal, 2026, 12, 1, 7)),
            workout(at(cal, 2026, 12, 1, 18), records: ["Bench Press", "Back Squat"]),
            // Earlier in the five weeks.
            workout(at(cal, 2026, 11, 3, 18)),
            workout(at(cal, 2026, 11, 17, 18), records: ["Deadlift"]),
            // Before the grid: not counted.
            workout(at(cal, 2026, 10, 20, 18)),
        ]
        let map = WorkoutHeatmap.make(logs: logs, sets: [], calendar: cal, now: now)

        #expect(map.workouts == 5)
        #expect(map.daysTrained == 4)
        #expect(map.daysThisWeek == 2)
        #expect(map.records == 3)
        #expect(map.latestTrained?.date == at(cal, 2026, 12, 1, 0))
        #expect(map.summary == "5 workouts · 2 days this week")
        #expect(map.spokenSummary == "Workout calendar, last 5 weeks. 5 workouts on 4 days, 3 records. 2 days this week.")

        let one = WorkoutHeatmap.make(logs: [workout(at(cal, 2026, 12, 2, 7))], sets: [], calendar: cal, now: now)
        #expect(one.summary == "1 workout · 1 day this week")

        let earlier = WorkoutHeatmap.make(logs: [workout(at(cal, 2026, 11, 10, 7))], sets: [], calendar: cal, now: now)
        #expect(earlier.summary == "1 workout")
    }

    // MARK: Months

    @Test func monthsRunFromTheFirstWorkoutToNowNewestFirst() {
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 12, 2, 15)
        let logs = [workout(at(cal, 2026, 10, 15, 18)),
                    workout(at(cal, 2026, 11, 24, 18), records: ["Bench Press"]),
                    workout(at(cal, 2026, 12, 1, 18))]
        let months = CalendarMonth.months(logs: logs, sets: [], calendar: cal, now: now)

        #expect(months.map(\.start) == [at(cal, 2026, 12, 1, 0), at(cal, 2026, 11, 1, 0), at(cal, 2026, 10, 1, 0)])
        let november = months[1]
        // 1 November 2026 is a Sunday: six blanks before it with Monday first.
        #expect(november.rows.count == 6)
        #expect(november.rows.allSatisfy { $0.count == 7 })
        #expect(november.rows[0].prefix(6).allSatisfy { $0 == nil })
        #expect(november.rows[0][6]?.date == at(cal, 2026, 11, 1, 0))
        #expect(november.days.count == 30)
        #expect(november.summary == "1 workout · 1 record")
        #expect(months[0].days.filter(\.isFuture).count == 29)
        #expect(months[2].summary == "1 workout")

        // Sunday first: November starts the first row and fills five.
        let sundayFirst = CalendarMonth.months(logs: logs, sets: [], calendar: gregorian(firstWeekday: 1), now: now)
        #expect(sundayFirst[1].rows.count == 5)
        #expect(sundayFirst[1].rows[0][0]?.date == at(cal, 2026, 11, 1, 0))
    }

    @Test func browsableMonthsRunOldestFirstAndAlwaysHaveThisMonth() {
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 12, 2, 15)
        let logs = [workout(at(cal, 2026, 10, 15, 18)), workout(at(cal, 2026, 12, 1, 18))]
        let months = CalendarMonth.browsable(logs: logs, sets: [], calendar: cal, now: now)
        #expect(months.map(\.start) == [at(cal, 2026, 10, 1, 0), at(cal, 2026, 11, 1, 0), at(cal, 2026, 12, 1, 0)])
        // November had no workouts: it's still there to page through.
        #expect(months[1].workoutCount == 0)
        #expect(months[1].defaultDay(today: at(cal, 2026, 12, 2, 0)) == nil)
        #expect(months[2].defaultDay(today: at(cal, 2026, 12, 2, 0)) == at(cal, 2026, 12, 2, 0))
        #expect(months[0].defaultDay(today: at(cal, 2026, 12, 2, 0)) == at(cal, 2026, 10, 15, 0))

        // No history: this month alone, every day rest or still to come.
        let empty = CalendarMonth.browsable(logs: [], sets: [], calendar: cal, now: now)
        #expect(empty.map(\.start) == [at(cal, 2026, 12, 1, 0)])
        #expect(empty[0].days.allSatisfy { !$0.trained })
    }

    @Test func theCalendarOpensOnTheAskedDayElseTheLatestTrained() {
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 12, 2, 15)
        let today = at(cal, 2026, 12, 2, 0)
        let logs = [workout(at(cal, 2026, 11, 20, 18)), workout(at(cal, 2026, 12, 1, 18))]
        let months = CalendarMonth.browsable(logs: logs, sets: [], calendar: cal, now: now)

        // The heatmap's picked day, any time of it.
        #expect(CalendarMonth.initialDay(focus: at(cal, 2026, 11, 20, 9), in: months, today: today, calendar: cal)
                == at(cal, 2026, 11, 20, 0))
        // No day asked for, nothing today: the latest day trained.
        #expect(CalendarMonth.initialDay(focus: nil, in: months, today: today, calendar: cal) == at(cal, 2026, 12, 1, 0))
        // A day off the calendar falls back the same way.
        #expect(CalendarMonth.initialDay(focus: at(cal, 2025, 1, 1), in: months, today: today, calendar: cal)
                == at(cal, 2026, 12, 1, 0))
        // Trained today: today.
        let withToday = CalendarMonth.browsable(logs: logs + [workout(at(cal, 2026, 12, 2, 7))], sets: [], calendar: cal, now: now)
        #expect(CalendarMonth.initialDay(focus: nil, in: withToday, today: today, calendar: cal) == today)
        // Nothing at all: today.
        let none = CalendarMonth.browsable(logs: [], sets: [], calendar: cal, now: now)
        #expect(CalendarMonth.initialDay(focus: nil, in: none, today: today, calendar: cal) == today)
    }

    @Test func theMonthTotalsFitFourShortNumbers() {
        let cal = gregorian(firstWeekday: 2)
        let now = at(cal, 2026, 12, 2, 15)
        let day = at(cal, 2026, 12, 1, 18)
        let logs = [WorkoutLog(date: day, volume: 11_550, records: ["Bench Press"]),
                    WorkoutLog(date: at(cal, 2026, 12, 1, 7), volume: 19_470, records: [])]
        let sets = [logged("Bench Press", day, 0, 185, 5), logged("Bench Press", day, 1, 185, 5)]
        let month = CalendarMonth.browsable(logs: logs, sets: sets, calendar: cal, now: now).last!
        let stats = month.stats(locale: Locale(identifier: "en_US"))

        #expect(stats.map(\.value) == ["2", "2", "31,020", "1"])
        #expect(stats.map(\.label) == ["Workouts", "Sets", "Lb lifted", "Record"])
        #expect(stats.map(\.isRecord) == [false, false, false, true])
        #expect(stats[2].spoken == "31,020 pounds lifted")
        #expect(month.daysTrained == 1)
        #expect(month.peakVolume == 31_020)

        // Workouts with no saved sets leave the sets column out.
        let bare = CalendarMonth.browsable(logs: [workout(day)], sets: [], calendar: cal, now: now).last!
        #expect(bare.stats(locale: Locale(identifier: "en_US")).map(\.label) == ["Workout", "Lb lifted", "Records"])
    }

    @Test func compactNumbersStayShort() {
        let us = Locale(identifier: "en_US")
        #expect(WorkoutText.compact(850, locale: us) == "850")
        #expect(WorkoutText.compact(31_020, locale: us) == "31,020")
        #expect(WorkoutText.compact(99_999, locale: us) == "99,999")
        #expect(WorkoutText.compact(125_300, locale: us) == "125k")
        #expect(WorkoutText.compact(999_600, locale: us) == "1M")
        #expect(WorkoutText.compact(1_250_300, locale: us) == "1.3M")
    }

    // MARK: Intensity

    @Test func greensDeepenWithVolumeAgainstTheBusiestDay() {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        func day(_ volume: Int) -> HeatmapDay {
            HeatmapDay(date: date, isToday: false, isFuture: false,
                       workouts: volume < 0 ? [] : [CalendarWorkout(start: date, volume: volume)])
        }
        #expect(day(-1).tier(peak: 30_000) == 0)
        #expect(day(5_000).tier(peak: 30_000) == 1)
        #expect(day(10_000).tier(peak: 30_000) == 1)
        #expect(day(15_000).tier(peak: 30_000) == 2)
        #expect(day(25_000).tier(peak: 30_000) == 3)
        #expect(day(30_000).tier(peak: 30_000) == 3)
        // Nothing to compare: the middle green.
        #expect(day(0).tier(peak: 30_000) == 2)
        #expect(day(5_000).tier(peak: 0) == 2)
    }

    // MARK: A workout's title and time

    @Test func placeholderNamesGiveWayToTheLifts() {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let two = [LiftSets(name: "Bench Press", sets: []), LiftSets(name: "Back Squat", sets: [])]
        let three = two + [LiftSets(name: "Deadlift", sets: [])]

        #expect(CalendarWorkout(start: date, liftSets: two, name: "Your workout").title == "Bench Press & Back Squat")
        #expect(CalendarWorkout(start: date, liftSets: three, name: nil).title == "Bench Press + 2 more")
        #expect(CalendarWorkout(start: date, liftSets: [two[0]], name: "").title == "Bench Press")
        #expect(CalendarWorkout(start: date, name: "Your workout").title == "Workout")
        // A real name is kept, and the lifts get a line of their own.
        let named = CalendarWorkout(start: date, liftSets: two, name: "Push Day")
        #expect(named.title == "Push Day")
        #expect(!named.isNamedByLifts)
        #expect(named.lifts == ["Bench Press", "Back Squat"])
        let day = HeatmapDay(date: date, isToday: false, isFuture: false, workouts: [named])
        #expect(day.showsLiftLine)
        let byLifts = HeatmapDay(date: date, isToday: false, isFuture: false,
                                 workouts: [CalendarWorkout(start: date, liftSets: two)])
        #expect(!byLifts.showsLiftLine)
        #expect(HeatmapDay(date: date, isToday: false, isFuture: true, workouts: []).title == "Still to come")
    }

    @Test func aQuickTestSessionStillHasATime() {
        let start = Date(timeIntervalSinceReferenceDate: 10_000)
        let quick = CalendarWorkout(start: start, finished: start.addingTimeInterval(25))
        #expect(quick.elapsed == TimeInterval(25))
        #expect(quick.duration == nil)
        #expect(quick.durationText == "Under 1 min")

        let hour = CalendarWorkout(start: start, finished: start.addingTimeInterval(65 * 60))
        #expect(hour.durationText == "1 h 5 min")
        #expect(CalendarWorkout(start: start, finished: start.addingTimeInterval(42 * 60)).durationText == "42 min")
        // Older logs and a clock that jumped back say nothing.
        #expect(CalendarWorkout(start: start).durationText == nil)
        #expect(CalendarWorkout(start: start, finished: start.addingTimeInterval(-60)).elapsed == nil)

        #expect(WorkoutText.duration(TimeInterval(120 * 60)) == "2 h")
        #expect(WorkoutText.spokenDuration(TimeInterval(30)) == "under a minute")
        #expect(WorkoutText.spokenDuration(TimeInterval(61 * 60)) == "1 hour 1 minute")
        #expect(WorkoutText.rpe(8) == "8")
        #expect(WorkoutText.rpe(8.5) == "8.5")
    }

    // MARK: What was done

    @Test func setsGroupByLiftInTheOrderDone() {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let sets = [logged("Bench Press", date, 1, 185, 5), logged("Bench Press", date, 0, 185, 5),
                    logged("Barbell Row", date, 0, 135, 8), logged("bench press", date, 2, 185, 4)]
        let groups = LiftSets.group(sets)
        #expect(groups.map(\.name) == ["Bench Press", "Barbell Row"])
        #expect(groups[0].sets.map(\.position) == [0, 1, 2])

        let log = WorkoutLog(date: date, volume: 3_000, records: ["barbell row"])
        let w = CalendarWorkout(log: log, sets: sets)
        #expect(w.lifts == ["Bench Press", "Barbell Row"])
        #expect(w.sets == 4)
        #expect(w.isRecord("Barbell Row"))
        #expect(!w.isRecord("Bench Press"))
    }

    @Test func aLiftIsWrittenCompactly() {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        func lift(_ style: SetStyle = .load, _ sets: [(Int, Int)]) -> LiftSummary {
            let list: [LoggedSet] = sets.enumerated().map { pair in
                logged("Lift", date, pair.offset, pair.element.0, pair.element.1)
            }
            return LiftSummary(LiftSets(name: "Lift", sets: list), style: style)
        }
        #expect(lift(.load, [(185, 5)]).compact == "185 lb × 5")
        #expect(lift(.load, [(185, 5), (185, 5), (185, 5), (185, 5)]).compact == "4 × 5 · 185 lb")
        #expect(lift(.load, [(185, 5), (185, 5), (185, 4)]).compact == "185 lb × 5, 5, 4")
        #expect(lift(.load, [(135, 8), (155, 6), (185, 5), (205, 3)]).compact == "4 sets · top 205 lb × 3")
        #expect(lift(.pair, [(50, 10), (50, 10)]).compact == "2 × 10 · 50 lb each")
        #expect(lift(.weighted, [(25, 8)]).compact == "+25 lb × 8")
        #expect(lift(.bodyweight, [(0, 12), (0, 12), (0, 12)]).compact == "3 × 12 reps")
        #expect(lift(.bodyweight, [(0, 12), (0, 10), (0, 8)]).compact == "12, 10, 8 reps")
        // Less help is the better assisted set.
        #expect(lift(.assisted, [(60, 8), (40, 6), (50, 8)]).compact == "3 sets · top 40 lb assist × 6")
        // The heaviest, then the most reps.
        #expect(lift(.load, [(185, 3), (185, 5), (135, 10)]).top?.reps == 5)
    }

    @Test func everySetIsListedWithTheTopAndRecordMarked() throws {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let sets = [
            logged("Bench Press", date, 0, 135, 8),
            LoggedSet(lift: "Bench Press", date: date, position: 1, weight: 185, reps: 5, repsRight: nil, rpe: 8.5, record: true),
            logged("Bench Press", date, 2, 185, 5),
        ]
        let lift = LiftSummary(LiftSets(name: "Bench Press", sets: sets))
        #expect(lift.record)
        let rows = lift.rows
        #expect(rows.map(\.number) == [1, 2, 3])
        #expect(rows.map(\.text) == ["135 lb × 8", "185 lb × 5", "185 lb × 5"])
        #expect(rows.map(\.isTop) == [false, true, false])
        #expect(rows.map(\.record) == [false, true, false])
        #expect(rows[1].rpe == "8.5")
        #expect(rows[1].spoken == "Set 2, 185 pounds, 5 reps, RPE 8.5, record")
        #expect(lift.spoken == "Bench Press, 3 sets, top set 185 pounds, 5 reps, record")

        // One set has no "top" to point at.
        let single = LiftSummary(LiftSets(name: "Deadlift", sets: [logged("Deadlift", date, 0, 315, 1)]))
        #expect(single.rows.map(\.isTop) == [false])
        #expect(single.spoken == "Deadlift, 1 set, 315 pounds, 1 rep")
        let same = LiftSummary(LiftSets(name: "Squat", sets: (0..<3).map { logged("Squat", date, $0, 225, 5) }))
        #expect(same.spoken == "Squat, 3 sets of 5 at 225 pounds")
    }

    @Test func oneSideLiftsShowBothSides() {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let s = LoggedSet(lift: "Single-Arm DB Row", date: date, position: 0, weight: 60, reps: 10,
                          repsRight: 9, rpe: nil, record: false)
        let lift = LiftSummary(LiftSets(name: "Single-Arm DB Row", sets: [s]))
        #expect(lift.compact == "60 lb × 10/9")
        #expect(LiftSummary.countedReps(s) == 9)
        #expect(lift.spokenSet(s) == "60 pounds, 10 and 9 reps")
    }

    // MARK: Helpers

    /// Each day is a local midnight, one calendar day after the one before.
    private func expectConsecutive(_ days: [HeatmapDay], _ cal: Calendar) {
        for (i, day) in days.enumerated() {
            #expect(cal.startOfDay(for: day.date) == day.date)
            #expect(cal.component(.hour, from: day.date) == 0)
            if i > 0 {
                #expect(cal.dateComponents([.day], from: days[i - 1].date, to: day.date).day == 1)
            }
        }
    }
}
#endif
