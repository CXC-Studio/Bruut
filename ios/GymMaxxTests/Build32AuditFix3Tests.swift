#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 32, audit fix 3: what the training widgets show on the days after
/// the app was last open. Each entry of a timeline works out its own date
/// from what was saved: the plan or a rest day for seven days, the streak and
/// the week by the calendar, and records for as long as they are true.
@MainActor
@Suite("Build 32 audit: widgets on later days")
struct Build32AuditFix3Tests {
    /// Sunday first, as an American phone has it. The app's week is Monday's.
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 1
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }

    private func at(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, year: Int = 2026) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// Wednesday December 2, 2026, trained at 5 PM. Thursday and Sunday rest.
    private var written: Date { at(12, 2, 18) }

    private func plan(days: Bool = true) -> TodaySnapshot {
        TodaySnapshot(day: at(12, 2), name: "Pull Day", programWeek: 4, deload: false,
                      lifts: [.init(name: "Barbell Row", sets: 4, reps: 6, top: "185", glyph: LiftGlyph.barbell)],
                      trained: .init(name: "Push Day", seconds: 3_720, sets: 18, volume: 41_250, records: 1),
                      record: "Bench Press · 235 × 5", restDay: false,
                      days: days ? (2...8).map { .init(day: at(12, $0), rest: [3, 6].contains($0)) } : nil)
    }

    private func summary(streak: Int = 6, week: [Bool] = [true, true, false], weeks: [WidgetSnapshot.WeekAhead]? = nil,
                         day: Date? = nil) -> WidgetSnapshot {
        WidgetSnapshot(day: day ?? at(12, 2), streak: streak, week: week, workoutName: "Pull Day",
                       workoutDetail: "Row · 1 lift · 4 sets", programWeek: 4, weeks: weeks)
    }

    /// What the app would have saved with one freeze in hand.
    private var ahead: [WidgetSnapshot.WeekAhead] {
        [.init(start: at(12, 7), streak: 5, week: [false, false, false]),
         .init(start: at(12, 14), streak: 0, week: [false, false, false])]
    }

    private func progress(day: Date? = nil, weeklyTarget: Int? = 4) -> ProgressSnapshot {
        let days = (0..<7).map { i -> ProgressSnapshot.WeekDay in
            .init(day: cal.date(byAdding: .day, value: i, to: at(11, 30))!, code: i == 0 || i == 2 ? "PUS" : nil, record: i == 2)
        }
        return ProgressSnapshot(
            day: day ?? at(12, 2), against: "Nov",
            board: [.init(lift: "Bench Press", code: "BEN", best: "235 × 5", change: 5, thisMonth: true),
                    .init(lift: "Deadlift", code: "DL", best: "405 × 3", change: nil, thisMonth: true, repGain: 1)],
            battle: .init(lift: "Bench Press", code: "BEN", before: at(11, 25), beforeWeight: 230, beforeReps: 5,
                          latest: at(12, 2, 17), latestWeight: 235, latestReps: 5),
            next: .init(lift: "Bench Press", code: "BEN", best: 235, target: 240),
            week: .init(start: at(11, 30), number: 49, days: days, done: 2, target: 3, volume: 30_000, lastVolume: 28_000,
                        sets: 36, lastSets: 30, records: 1),
            month: .init(start: at(12, 1), marks: "r", goal: 18), weeklyTarget: weeklyTarget)
    }

    private func entry(_ date: Date, _ plan: TodaySnapshot?, _ summary: WidgetSnapshot) -> (plan: TodaySnapshot?, summary: WidgetSnapshot, live: SessionSnapshot?) {
        SessionSnapshot.entry(at: date, today: plan, widget: summary, session: nil, calendar: cal)
    }

    // MARK: The timeline

    @Test func aTimelineTurnsEveryMidnightTheAppSaved() {
        let marks = DayClock.marks(after: written, calendar: cal)
        #expect(marks.first == written)
        #expect(marks == marks.sorted())
        // Seven midnights, the last of them the first day with nothing saved.
        for day in 3...9 { #expect(marks.contains(at(12, day))) }
        #expect(marks.contains(at(12, 3, 7)))
        #expect(marks.count == 9)
        // The clocks go forward on March 14, 2027.
        let spring = DayClock.marks(after: at(3, 12, 20, year: 2027), calendar: cal)
        #expect(spring.contains(at(3, 15, year: 2027)))
    }

    // MARK: Across midnight

    @Test func midnightEndsTodaysStatesAndKeepsThePlan() throws {
        let late = try #require(entry(at(12, 2, 23, 59), plan(), summary()).plan)
        #expect(late.todaysTrained(on: at(12, 2, 23, 59), calendar: cal) != nil)
        #expect(late.todaysRecord(on: at(12, 2, 23, 59), calendar: cal) != nil)
        // Friday, 7 AM, the app not opened since Wednesday.
        let friday = entry(at(12, 4, 7), plan(), summary())
        let next = try #require(friday.plan)
        #expect(next.isToday(at(12, 4, 7), calendar: cal))
        #expect(next.trained == nil && next.record == nil)
        #expect(next.name == "Pull Day" && next.lifts.count == 1)
        #expect(!next.rests(on: at(12, 4, 7), calendar: cal))
        #expect(friday.summary.workoutName == "Pull Day")
        #expect(friday.summary.streak == 6)
        #expect(friday.summary.week == [true, true, false])
    }

    @Test func aRestDayIsRestAndNotEmpty() throws {
        let thursday = try #require(entry(at(12, 3), plan(), summary()).plan)
        #expect(thursday.rests(on: at(12, 3), calendar: cal))
        // What comes after it is still named.
        #expect(thursday.name == "Pull Day")
        #expect(try #require(entry(at(12, 6, 12), plan(), summary()).plan).rests(on: at(12, 6, 12), calendar: cal))
        #expect(!plan().rests(on: written, calendar: cal))
    }

    @Test func theEighthDayHasNothingSaved() {
        #expect(entry(at(12, 8, 23), plan(), summary(weeks: ahead)).plan != nil)
        let eighth = entry(at(12, 9), plan(), summary(weeks: ahead))
        #expect(eighth.plan == nil)
        #expect(eighth.summary.workoutName.isEmpty && eighth.summary.workoutDetail.isEmpty)
        // The streak goes on: the calendar alone decides it.
        #expect(eighth.summary.streak == 5)
        #expect(plan().on(at(12, 1, 12), calendar: cal) == nil)
    }

    @Test func aChangeOfTimeZoneKeepsTheDay() throws {
        for zone in ["America/Los_Angeles", "Europe/London"] {
            var there = cal
            there.timeZone = try #require(TimeZone(identifier: zone))
            let noon = there.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 12))!
            let same = SessionSnapshot.entry(at: noon, today: plan(), widget: summary(weeks: ahead), session: nil, calendar: there)
            #expect(same.plan?.trained != nil, "\(zone)")
            #expect(same.summary.week == [true, true, false], "\(zone)")
            let monday = there.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 12))!
            #expect(summary(weeks: ahead).current(on: monday, calendar: there).streak == 5, "\(zone)")
            // A snapshot written on the 1st, a Tuesday, is still December's.
            let first = there.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12))!
            #expect(progress(day: at(12, 1)).current(on: first, calendar: there)?.month?.marks == "r", "\(zone)")
            #expect(progress().current(on: noon, calendar: there)?.week?.done == 2, "\(zone)")
        }
    }

    // MARK: The streak and the week

    @Test func theStreakFollowsTheWeeksTheAppWorkedOut() {
        let s = summary(weeks: ahead)
        // Sunday the 6th is still this week, on a phone whose week starts that day.
        #expect(s.current(on: at(12, 6), calendar: cal).week == [true, true, false])
        #expect(s.current(on: at(12, 6), calendar: cal).streak == 6)
        let monday = s.current(on: at(12, 7), calendar: cal)
        #expect(monday.streak == 5)
        #expect(monday.week == [false, false, false])
        #expect(monday.knowsWeek)
        // Two weeks away with nothing logged: it has ended, and stays ended.
        #expect(s.current(on: at(12, 14), calendar: cal).streak == 0)
        let later = s.current(on: at(3, 1, year: 2027), calendar: cal)
        #expect(later.streak == 0 && later.knowsWeek)
    }

    @Test func theAppsWeeksComeFromTheLogsOwnRule() {
        let log = TrainingLog.calendar
        func day(_ month: Int, _ d: Int) -> Date { log.date(from: DateComponents(year: 2026, month: month, day: d, hour: 17))! }
        // Four full weeks of two days, which earn one freeze, then this one.
        let logs = [day(11, 2), day(11, 4), day(11, 9), day(11, 11), day(11, 16), day(11, 18), day(11, 23), day(11, 25),
                    day(11, 30), day(12, 2)].map { WorkoutLog(date: $0, volume: 100, records: []) }
        let now = day(12, 3)
        let weeks = HomeWidgets.weeksAhead(now: now) {
            TrainingLog.summary(logs: logs, restDays: [], target: 2, now: $0, weeksBack: 12)
        }
        #expect(TrainingLog.summary(logs: logs, restDays: [], target: 2, now: now, weeksBack: 12).streak == 5)
        // This week was hit; the freeze covers the next; then it ends.
        #expect(weeks.map(\.streak) == [5, 6, 0])
        #expect(weeks.allSatisfy { $0.week == [false, false] })
        #expect(weeks.first?.start == log.startOfDay(for: day(12, 7)))
        // No streak: one week says so for all of them.
        let none = HomeWidgets.weeksAhead(now: now) {
            TrainingLog.summary(logs: [], restDays: [], target: 4, now: $0, weeksBack: 12)
        }
        #expect(none.map(\.streak) == [0])
        #expect(none.first?.week.count == 4)
    }

    @Test func nothingKnownIsNotAZero() {
        #expect(!WidgetSnapshot.empty.knowsWeek)
        #expect(WidgetSnapshot.empty.current(on: .now.addingTimeInterval(86_400 * 3)) .week.isEmpty)
        // An open workout's own lines go when it expires; the streak doesn't.
        var open = summary()
        open.activeStart = at(12, 2, 17)
        let after = entry(at(12, 2, 23), nil, open).summary
        #expect(after.workoutName.isEmpty)
        #expect(after.streak == 6 && after.week == [true, true, false])
    }

    // MARK: The rest days the app saves

    @Test func restDaysAreHomesOwnIfNothingMoreIsLogged() {
        let log = TrainingLog.calendar
        func day(_ d: Int, _ hour: Int = 12) -> Date { log.date(from: DateComponents(year: 2026, month: 12, day: d, hour: hour))! }
        // Monday, Wednesday, Friday. On Wednesday the 2nd, both days done.
        let plan: [Character] = Array("A-B-A--")
        let days = HomeWidgets.planDays(now: day(2, 20), trained: [day(2, 17), log.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 17))!],
                                        plan: plan)
        #expect(days.count == TodaySnapshot.daysSaved)
        #expect(days.map(\.day) == (2...8).map { log.startOfDay(for: day($0)) })
        // Thursday rests. Friday trains; with Friday missed, the weekend is
        // for catching up. Monday trains, and Tuesday catches up on it.
        #expect(days.map(\.rest) == [false, true, false, false, false, false, false])
        // No program, or no workout yet: Home never says Rest.
        #expect(HomeWidgets.planDays(now: day(2), trained: [day(1)], plan: nil).allSatisfy { !$0.rest })
        #expect(HomeWidgets.planDays(now: day(3), trained: [], plan: plan).allSatisfy { !$0.rest })
        // Two weeks away is Comeback, not a rest day.
        let away = HomeWidgets.planDays(now: day(15), trained: [day(2, 17)], plan: Array("-------"))
        #expect(away.map(\.rest) == [true, false, false, false, false, false, false])
    }

    // MARK: Records and the month

    @Test func recordsBattleAndMilestoneOutliveMidnight() throws {
        let p = progress()
        let next = try #require(p.current(on: at(12, 3, 7), calendar: cal))
        #expect(next.board == p.board && next.battle == p.battle && next.next == p.next)
        #expect(next.month == p.month && next.week == p.week)
        #expect(next.against == "Nov")
        // Three weeks on they still are, and the week has turned.
        let later = try #require(p.current(on: at(12, 23), calendar: cal))
        #expect(later.board == p.board && later.battle == p.battle && later.next == p.next)
        #expect(later.month == p.month)
        #expect(later.week?.done == 0)
        #expect(p.current(on: at(12, 1), calendar: cal) == nil)
    }

    @Test func aNewWeekStartsAtATrueZero() throws {
        let sunday = try #require(progress().current(on: at(12, 6), calendar: cal)?.week)
        #expect(sunday.done == 2)
        let week = try #require(progress().current(on: at(12, 7), calendar: cal)?.week)
        #expect(week.start == at(12, 7))
        #expect(week.number == 50)
        #expect(week.days.map(\.day) == (7...13).map { at(12, $0) })
        #expect(week.days.allSatisfy { $0.code == nil && !$0.record })
        #expect(week.done == 0 && week.volume == 0 && week.sets == 0 && week.records == 0)
        // This week's rest credit isn't next week's.
        #expect(week.target == 4)
        #expect(week.lastVolume == 30_000 && week.lastSets == 36)
        #expect(progress().current(on: at(12, 14), calendar: cal)?.week?.lastVolume == 0)
    }

    @Test func aNewMonthStartsItsDotsAndLetsTheGoldGo() throws {
        let last = try #require(progress().current(on: at(12, 31, 23), calendar: cal))
        #expect(last.month?.marks == "r")
        #expect(last.board[0].thisMonth)
        let january = try #require(progress().current(on: at(1, 1, year: 2027), calendar: cal))
        #expect(january.month == .init(start: at(1, 1, year: 2027), marks: "", goal: ProgressSnapshot.monthGoal(target: 4, daysInMonth: 31)))
        #expect(january.against == "Dec")
        // The bests stand; none of them is this month's.
        #expect(january.board.map(\.best) == ["235 × 5", "405 × 3"])
        #expect(january.board.allSatisfy { !$0.thisMonth && $0.changeText == "0" })
        #expect(january.battle == progress().battle && january.next == progress().next)
    }

    @Test func anotherUnitsRowsAreNotShown() {
        var p = progress()
        p.displayUnit = Units.current == .kg ? .lb : .kg
        #expect(p.current(on: written, calendar: cal) == nil)
    }

    // MARK: What the build before saved

    /// The same value without the fields this build added.
    private func old<T: Codable>(_ value: T, without keys: [String]) throws -> T {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
        for key in keys { json.removeValue(forKey: key) }
        return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func anOlderBuildsDataStillReads() throws {
        let plan = try old(plan(), without: ["days"])
        #expect(plan.days == nil)
        #expect(plan.on(at(12, 5), calendar: cal)?.name == "Pull Day")
        // It never said which days rest, so none is claimed.
        #expect(plan.on(at(12, 3), calendar: cal)?.rests(on: at(12, 3), calendar: cal) == false)
        #expect(plan.on(at(12, 9), calendar: cal) == nil)

        let open = try old(summary(), without: ["weeks"])
        #expect(open.current(on: at(12, 6), calendar: cal).streak == 6)
        // A week that wasn't finished: the streak may have ended, so no number.
        #expect(!open.current(on: at(12, 7), calendar: cal).knowsWeek)
        let full = try old(summary(week: [true, true, true]), without: ["weeks"])
        #expect(full.current(on: at(12, 7), calendar: cal).streak == 6)
        #expect(full.current(on: at(12, 7), calendar: cal).week == [false, false, false])
        #expect(!full.current(on: at(12, 14), calendar: cal).knowsWeek)

        let figures = try old(progress(), without: ["weeklyTarget"])
        #expect(figures.current(on: at(12, 20), calendar: cal)?.board == progress().board)
        #expect(figures.current(on: at(12, 7), calendar: cal)?.week?.target == 3)
        #expect(figures.current(on: at(1, 2, year: 2027), calendar: cal)?.month?.marks == "")
    }

    @Test func aWeekOfDaysStaysSmall() throws {
        #expect(try JSONEncoder().encode(plan()).count < 2_000)
        let back = try JSONDecoder().decode(TodaySnapshot.self, from: JSONEncoder().encode(plan()))
        #expect(back == plan())
    }
}
#endif
