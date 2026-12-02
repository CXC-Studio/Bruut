#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// A Monday-first Gregorian calendar in a fixed zone, so every run sees
/// the same days.
private func calendar() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.firstWeekday = 2
    c.timeZone = TimeZone(identifier: "America/New_York")!
    c.locale = Locale(identifier: "en_US_POSIX")
    return c
}

private func at(_ cal: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

private func workout(_ date: Date, volume: Int = 10_000, records: [String] = []) -> WorkoutLog {
    WorkoutLog(date: date, volume: volume, records: records)
}

private func set(_ lift: String, _ date: Date, _ position: Int, _ weight: Int, _ reps: Int) -> LoggedSet {
    LoggedSet(lift: lift, date: date, position: position, weight: weight, reps: reps, repsRight: nil, rpe: nil, record: false)
}

@MainActor
private func year(_ logs: [WorkoutLog], sets: [LoggedSet] = [], now: Date, cal: Calendar = calendar()) -> YearInIron? {
    YearInIron.make(year: 2026, logs: logs, sets: sets, restDays: [], target: 3, calendar: cal, now: now, lift: PlateWall.resolve)
}

/// Year in Iron's numbers, from logs and sets handed in. Pure.
@MainActor
@Suite("Year in Iron")
struct YearInIronTests {
    // MARK: When it shows

    @Test func itsForDecemberAndJanuary() {
        let cal = calendar()
        #expect(YearInIron.recapYear(now: at(cal, 2026, 12, 2), calendar: cal, uiTesting: false) == 2026)
        #expect(YearInIron.recapYear(now: at(cal, 2027, 1, 20), calendar: cal, uiTesting: false) == 2026)
        #expect(YearInIron.recapYear(now: at(cal, 2026, 6, 1), calendar: cal, uiTesting: false) == nil)
        #expect(YearInIron.recapYear(now: at(cal, 2026, 6, 1), calendar: cal, uiTesting: true) == 2026)
    }

    @Test func itNeedsEightWorkouts() {
        let cal = calendar()
        let dec = at(cal, 2026, 12, 2)
        let seven = (1...7).map { workout(at(cal, 2026, 3, $0)) }
        let eight = (1...8).map { workout(at(cal, 2026, 3, $0)) }
        #expect(YearInIron.status(logs: [], now: dec, calendar: cal, uiTesting: false) == .hidden)
        #expect(YearInIron.status(logs: seven, now: dec, calendar: cal, uiTesting: false)
                == .waiting(year: 2026, workouts: 7, needed: 1))
        #expect(YearInIron.status(logs: eight, now: dec, calendar: cal, uiTesting: false) == .ready(year: 2026))
        // January after a short year: next time.
        #expect(YearInIron.status(logs: seven, now: at(cal, 2027, 1, 5), calendar: cal, uiTesting: false) == .nextYear)
        #expect(YearInIron.status(logs: eight, now: at(cal, 2027, 1, 5), calendar: cal, uiTesting: false) == .ready(year: 2026))
        // The rest of the year: nothing.
        #expect(YearInIron.status(logs: eight, now: at(cal, 2026, 6, 1), calendar: cal, uiTesting: false) == .hidden)
        // Last year's workouts don't count toward this one.
        let lastYear = (1...9).map { workout(at(cal, 2025, 3, $0)) }
        #expect(YearInIron.status(logs: lastYear, now: dec, calendar: cal, uiTesting: false) == .hidden)
    }

    // MARK: Totals

    @Test func totalsCountOnlyTheYear() throws {
        let cal = calendar()
        let logs = [
            workout(at(cal, 2025, 12, 31), volume: 99_000, records: ["Deadlift"]),  // last year
            workout(at(cal, 2026, 1, 1, 7), volume: 10_000, records: ["Bench Press"]),
            workout(at(cal, 2026, 1, 1, 18), volume: 5_000),                        // same day
            workout(at(cal, 2026, 5, 4), volume: 12_000, records: ["Back Squat", "Deadlift"]),
            workout(at(cal, 2026, 12, 20), volume: 50_000),                         // after "now"
        ]
        let recap = try #require(year(logs, now: at(cal, 2026, 12, 2)))
        #expect(recap.workouts == 3)
        #expect(recap.daysTrained == 2)
        #expect(recap.volume == 27_000)
        #expect(recap.records == 3)
    }

    @Test func noWorkoutsNoRecap() {
        let cal = calendar()
        #expect(year([], now: at(cal, 2026, 12, 2))?.workouts == nil)
    }

    @Test func busiestMonthDayAndTime() throws {
        let cal = calendar()
        // 2 Mar 2026 is a Monday.
        let logs = [
            workout(at(cal, 2026, 3, 2, 18)), workout(at(cal, 2026, 3, 9, 18)), workout(at(cal, 2026, 3, 16, 7)),
            workout(at(cal, 2026, 4, 7, 18)), workout(at(cal, 2026, 4, 8, 19)),
        ]
        let recap = try #require(year(logs, now: at(cal, 2026, 12, 2)))
        #expect(recap.months[2] == 3)
        #expect(recap.months[3] == 2)
        #expect(recap.busiestMonth == 3)
        #expect(recap.busiestMonthName == "March")
        #expect(recap.favouriteWeekday == 2)
        #expect(recap.favouriteWeekdayName == "Monday")
        // Monday first, as the calendar orders its week.
        #expect(recap.weekdays.map(\.weekday) == [2, 3, 4, 5, 6, 7, 1])
        #expect(recap.weekdays.first?.workouts == 3)
        #expect(recap.favouriteSlot == .evening)
        #expect(recap.favouriteHour == 18)
        #expect(recap.favouriteHourText == "around 6 pm")
    }

    @Test func aTieGoesToTheBiggerMonthThenTheEarlier() {
        #expect(YearInIron.busiestIndex([0, 2, 2, 1], tieBreak: [0, 5, 9, 0]) == 2)
        #expect(YearInIron.busiestIndex([0, 2, 2, 1], tieBreak: nil) == 1)
        #expect(YearInIron.busiestIndex([0, 0, 0], tieBreak: nil) == nil)
    }

    @Test func timeSlots() {
        #expect(TrainingSlot(hour: 6) == .morning)
        #expect(TrainingSlot(hour: 12) == .midday)
        #expect(TrainingSlot(hour: 15) == .afternoon)
        #expect(TrainingSlot(hour: 19) == .evening)
        #expect(TrainingSlot(hour: 23) == .night)
        #expect(TrainingSlot(hour: 2) == .night)
        #expect(YearInIron.hourText(0) == "12 am")
        #expect(YearInIron.hourText(12) == "12 pm")
        #expect(YearInIron.hourText(7) == "7 am")
    }

    // MARK: The comparison

    @Test func theComparisonIsHonestAndReadable() throws {
        #expect(IronComparison.pick(volume: 500) == nil)

        let piano = try #require(IronComparison.pick(volume: 1_000))
        #expect(piano.phrase == "1 grand piano")

        let pianos = try #require(IronComparison.pick(volume: 1_500))
        #expect(pianos.phrase == "1.5 grand pianos")

        // 10,000 lb is two and a half cars, not ten pianos.
        let cars = try #require(IronComparison.pick(volume: 10_000))
        #expect(cars.reference.pounds == 4_000)
        #expect(cars.phrase == "2.5 family cars")

        let statues = try #require(IronComparison.pick(volume: 1_000_000))
        #expect(statues.reference.one == "Statue of Liberty")
        #expect(statues.countText == "2.2")

        // Big counts are whole numbers.
        let trucks = try #require(IronComparison.pick(volume: 880_000))
        #expect(trucks.phrase == "11 fully loaded semi trucks")

        // The count is the total over the reference's weight, nothing else.
        let elephants = try #require(IronComparison.pick(volume: 39_000))
        #expect(elephants.reference.pounds == 13_000)
        #expect(elephants.countText == "3")
    }

    // MARK: Lifts

    @Test func mostTrainedLiftBySets() throws {
        let cal = calendar()
        let d1 = at(cal, 2026, 2, 2), d2 = at(cal, 2026, 2, 4)
        let sets = [
            set("Bench Press", d1, 0, 200, 5), set("Bench Press", d1, 1, 200, 5),
            set("Bench Press, volume", d2, 4, 150, 10),
            set("Back Squat", d1, 2, 250, 5), set("Back Squat", d2, 0, 250, 5),
        ]
        let top = try #require(YearInIron.mostTrained(sets))
        #expect(top.name == "Bench Press")
        #expect(top.sets == 3)
        #expect(top.workouts == 2)
    }

    @Test func improvementsRunFromTheBestBeforeToTheBestAtTheEnd() throws {
        let cal = calendar()
        let sets = PlateWall.flagged([
            set("Bench Press", at(cal, 2025, 11, 3), 0, 225, 5),   // last year's best
            set("Bench Press", at(cal, 2026, 2, 2), 0, 235, 5),    // record
            set("Bench Press", at(cal, 2026, 6, 1), 0, 245, 3),    // record
            set("Back Squat", at(cal, 2026, 1, 5), 0, 300, 5),     // baseline
            set("Back Squat", at(cal, 2026, 3, 2), 0, 305, 5),     // record
        ], lift: PlateWall.resolve)
        guard let range = YearInIron.yearRange(2026, calendar: cal) else {
            Issue.record("No range for 2026")
            return
        }
        let plates = PlateWall.plates(from: sets, lift: PlateWall.resolve).filter { range.contains($0.date) }
        #expect(plates.count == 3)
        let list = YearInIron.biggestJumps(plates: plates, sets: sets, lift: PlateWall.resolve)
        #expect(list.map(\.lift) == ["Bench Press", "Back Squat"])
        let bench = try #require(list.first)
        #expect(bench.from == "225 × 5")
        #expect(bench.to == "245 × 3")
        #expect(bench.gain == "+20 lb")
        let squat = try #require(list.last)
        #expect(squat.from == "300 × 5")
        #expect(squat.gain == "+5 lb")
    }

    @Test func improvementSaysWhatMoved() throws {
        let bench = try #require(PlateWall.resolve("Bench Press"))
        let a = LiftBest(weight: 200, reps: 5, e1rm: 233, when: "")
        // Same weight, more reps: the estimated max moved.
        let b = LiftBest(weight: 200, reps: 8, e1rm: 253, when: "")
        let more = try #require(YearInIron.improvement(lift: bench, from: a, to: b))
        #expect(more.gain == "+20 lb est. max")
        #expect(YearInIron.improvement(lift: bench, from: a, to: a)?.gain == nil)

        let pullUp = try #require(PlateWall.resolve("Pull-Up"))
        let reps = try #require(YearInIron.improvement(lift: pullUp, from: LiftBest(weight: 0, reps: 8, e1rm: 0, when: ""),
                                                       to: LiftBest(weight: 0, reps: 11, e1rm: 0, when: "")))
        #expect(reps.gain == "+3 reps")
        #expect(reps.from == "8 reps")
    }

    // MARK: Streak

    /// The longest run, by the app's own weekly streak.
    @Test func longestStreakUsesTheAppsWeeks() throws {
        let cal = TrainingLog.calendar
        let monday = try #require(cal.dateInterval(of: .weekOfYear, for: at(cal, 2026, 3, 4))?.start)
        func day(_ week: Int, _ d: Int) -> Date {
            cal.date(byAdding: .hour, value: 12, to: cal.date(byAdding: .day, value: week * 7 + d, to: monday)!)!
        }
        // Three weeks on a target of two, two weeks off, then one more.
        var logs: [WorkoutLog] = []
        for w in 0..<3 { logs += [workout(day(w, 0)), workout(day(w, 2))] }
        logs += [workout(day(5, 0)), workout(day(5, 2))]
        let range = try #require(YearInIron.yearRange(2026, calendar: cal))
        let now = at(cal, 2026, 12, 20)
        #expect(YearInIron.longestRun(logs: logs, restDays: [], target: 2, range: range, now: now) == 3)
        // A higher target: no week on target at all.
        #expect(YearInIron.longestRun(logs: logs, restDays: [], target: 3, range: range, now: now) == 0)
    }

    // MARK: Heatmap and pages

    @Test func heatmapIsTwelveMonthsOfDays() throws {
        let cal = calendar()
        let logs = [workout(at(cal, 2026, 2, 3), volume: 10_000), workout(at(cal, 2026, 2, 4), volume: 2_000, records: ["Bench Press"])]
        let recap = try #require(year(logs, now: at(cal, 2026, 12, 2)))
        #expect(recap.heatmap.count == 12)
        #expect(recap.heatmap.map(\.count) == [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        #expect(recap.heatmap[1][2].level == .trained)
        #expect(recap.heatmap[1][2].tier == 3)
        #expect(recap.heatmap[1][3].level == .record)
        #expect(recap.heatmap[1][3].tier == 1)
        #expect(recap.heatmap[1][0].level == .rest)
        // After "now" is still to come.
        #expect(recap.heatmap[11][2].level == .future)
        #expect(recap.heatmap[11][0].level == .rest)
    }

    @Test func pagesOnlyForWhatThereIs() throws {
        let cal = calendar()
        let logs = (1...8).map { workout(at(cal, 2026, 3, $0, 18)) }
        let bare = try #require(year(logs, now: at(cal, 2026, 12, 2)))
        // No sets saved: no most-trained lift, no records page.
        #expect(!bare.pages.contains(.topLift))
        #expect(!bare.pages.contains(.records))
        #expect(bare.pages.first == .cover)
        #expect(bare.pages.last == .share)
        #expect(bare.pages.contains(.heatmap))
        #expect(bare.pages.contains(.volume))

        let sets = (1...8).map { set("Bench Press", at(cal, 2026, 3, $0, 18), 0, 200 + $0 * 5, 5) }
        let full = try #require(year(logs.map { WorkoutLog(date: $0.date, volume: $0.volume, records: ["Bench Press"]) },
                                     sets: PlateWall.flagged(sets, lift: PlateWall.resolve), now: at(cal, 2026, 12, 2)))
        #expect(full.pages.contains(.topLift))
        #expect(full.pages.contains(.records))
        #expect(full.topLift?.name == "Bench Press")
        // The first workout is the baseline; the other seven are records.
        #expect(full.plates.count == 7)
    }
}
#endif
