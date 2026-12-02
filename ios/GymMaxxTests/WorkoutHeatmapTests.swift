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
        #expect(day.workouts[0].title == "Bench Press + 1 more")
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
