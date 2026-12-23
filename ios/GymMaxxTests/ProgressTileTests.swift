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

private func at(_ month: Int, _ day: Int, _ hour: Int = 18) -> Date {
    calendar().date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
}

/// The mockup's moment: Sunday, Dec 6, 7:42 AM.
private let sunday = calendar().date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 7, minute: 42))!

/// The Bento tab's tiles: each headline from the log, and each quiet state
/// for a young log (no made-up number, no lone zero).
@MainActor
@Suite("Progress tiles")
struct ProgressTileTests {
    @Test func loggedWithoutAMaxStillOpens() {
        let bench = TrackedLift(name: MainLift.bench.exercise, last: .now, top: "80 × 12",
                                scheme: "1 × 12", record: false, muscles: "")
        let none = ProgressMax(lift: .bench, value: nil, gain: nil, line: [], sessions: 1)
        let known = ProgressMax(lift: .bench, value: 100, gain: nil, line: [], sessions: 2)
        #expect(AllLifts.remaining([bench], maxes: [none]) == [bench])
        #expect(AllLifts.remaining([bench], maxes: [known]).isEmpty)
    }

    @Test func volumeOpensItsOwnHistory() {
        let main = LiftPage.loggedLift(named: "Bench Press")
        let extra = LiftPage.loggedLift(named: "Bench Press, volume")
        #expect(main.keepsRecords)
        #expect(!extra.keepsRecords)
        #expect(main.exerciseID != nil)
        #expect(extra.exerciseID == main.exerciseID)
        #expect(extra.id != main.id)
        #expect(extra.name == "Bench Press, volume")
    }

    // MARK: The hero

    @Test func heroIsTheStreakWithTodaysMaths() {
        let h = ProgressTileRules.hero(streak: 11, done: 3, target: 4, workouts: 57, todayPending: true,
                                       todayName: "Pull", daysLeft: 1)
        #expect(h.number == "11")
        #expect(h.noun == "weeks")
        #expect(h.state == "on target")
        #expect(h.tick)
        #expect(h.first.string == "3 of 4 this week")
        #expect(h.second.string == "Pull today makes it 12")
    }

    @Test func heroSaysWhatTheWeekStillNeeds() {
        let two = ProgressTileRules.hero(streak: 5, done: 2, target: 4, workouts: 30, todayPending: true,
                                         todayName: "Push", daysLeft: 4)
        #expect(two.second.string == "Push today, 1 more by Sunday")
        let rest = ProgressTileRules.hero(streak: 5, done: 3, target: 4, workouts: 30, todayPending: false,
                                          todayName: "Push", daysLeft: 3)
        #expect(rest.second.string == "1 more by Sunday makes it 6")
        let done = ProgressTileRules.hero(streak: 6, done: 4, target: 4, workouts: 30, todayPending: false,
                                          todayName: "Push", daysLeft: 1)
        #expect(done.second.string == "This week is on target")
        let late = ProgressTileRules.hero(streak: 5, done: 1, target: 4, workouts: 30, todayPending: false,
                                          todayName: "Push", daysLeft: 2)
        #expect(late.second.string == "3 to go, 2 days left")
    }

    @Test func heroOnDayOneIsTheTarget() {
        let h = ProgressTileRules.hero(streak: 0, done: 0, target: 4, workouts: 0, todayPending: true,
                                       todayName: "Workout", daysLeft: 7)
        #expect(h.number == "4")
        #expect(h.noun == "a week")
        #expect(h.state == "your target")
        #expect(!h.tick)
        #expect(h.first.string == "Your first workout")
        #expect(h.second.string == "starts the streak")
    }

    @Test func heroInTheFirstWeekIsThisWeek() {
        let h = ProgressTileRules.hero(streak: 0, done: 3, target: 4, workouts: 3, todayPending: true,
                                       todayName: "Pull", daysLeft: 1)
        #expect(h.number == "3")
        #expect(h.noun == "of 4")
        #expect(h.state == "this week")
        #expect(!h.tick)
        #expect(h.first.string == "1 workout to go")
        #expect(h.second.string == "Pull today starts the streak")
    }

    // MARK: The calendar's window

    @Test func windowCountIsTheSquaresItDraws() {
        let cal = calendar()
        // Mon, Wed, Fri, Sat for five weeks, this week Mon, Wed, Fri; a
        // workout six weeks ago that the window doesn't draw.
        var trained: [Date] = [at(10, 19)]
        for week in 0..<4 {
            for d in [0, 2, 4, 5] { trained.append(cal.date(byAdding: .day, value: week * 7 + d, to: at(11, 2))!) }
        }
        trained += [at(11, 30), at(12, 2), at(12, 4)]
        let w = ProgressTileRules.window(trained: trained, records: [at(12, 4)], planned: [0, 2, 4, 6],
                                         first: at(10, 19), today: sunday, calendar: cal)
        #expect(w.weeks.count == 5)
        let full = w.weeks.allSatisfy { $0.count == 7 }
        #expect(full)
        let drawn = w.weeks.flatMap { $0 }.filter { $0.counts }.count
        #expect(w.count == drawn)
        #expect(w.count == 19)
        #expect(w.span == "in 5 weeks")
        let friday = w.weeks[4][4]
        #expect(friday.kind == .record)
        let today = w.weeks[4][6]
        #expect(today.isToday)
        #expect(today.kind == .planned)
    }

    @Test func windowCountsTwoWorkoutsOnADayOnce() {
        let cal = calendar()
        let w = ProgressTileRules.window(trained: [at(12, 2, 7), at(12, 2, 18)], records: [], planned: [],
                                         first: at(12, 2, 7), today: sunday, calendar: cal)
        #expect(w.count == 1)
        #expect(w.span == "this week")
    }

    @Test func windowOfAYoungLogSaysItsWeeks() {
        let cal = calendar()
        let w = ProgressTileRules.window(trained: [at(11, 25), at(12, 2)], records: [], planned: [],
                                         first: at(11, 25), today: sunday, calendar: cal)
        #expect(w.count == 2)
        #expect(w.span == "in 2 weeks")
    }

    @Test func windowWithNothingSaysSoInWords() {
        let cal = calendar()
        let none = ProgressTileRules.window(trained: [], records: [], planned: [], first: nil, today: sunday, calendar: cal)
        #expect(none.count == 0)
        #expect(none.span.isEmpty)
        #expect(none.quiet == "Your first lands here")
        let lapsed = ProgressTileRules.window(trained: [at(9, 1)], records: [], planned: [], first: at(9, 1),
                                              today: sunday, calendar: cal)
        #expect(lapsed.count == 0)
        #expect(lapsed.quiet == "None in 5 weeks")
    }

    @Test func windowAheadPlansTheProgramsDays() {
        let cal = calendar()
        let w = ProgressTileRules.window(trained: [at(12, 2)], records: [], planned: [0, 2], first: at(12, 2),
                                         today: sunday, weeksBack: 5, weeksAhead: 1, calendar: cal)
        #expect(w.weeks.count == 6)
        let next = w.weeks[5]
        #expect(next[0].kind == .planned)
        #expect(next[1].kind == .future)
        // Next week's planned days never add to the count.
        #expect(w.count == 1)
    }

    // MARK: Records

    @Test func recordsTileNamesTheNewestOnItsOwnDay() {
        let cal = calendar()
        let plates: [(date: Date, weight: Int, setText: String, lift: String)] = [
            (date: at(11, 25), weight: 275, setText: "275 × 5", lift: "Back Squat"),
            (date: at(12, 4), weight: 140, setText: "140 × 8", lift: "Seated OHP"),
        ]
        let r = ProgressTileRules.records(plates: plates, now: sunday, calendar: cal)
        #expect(r.count == 2)
        #expect(r.caps == "NEWEST · DEC 4")
        #expect(r.weight == "140")
        #expect(r.tail == " × 8 · seated OHP")
        #expect(!r.quiet)
    }

    @Test func recordsTileSaysTodayOnlyOnceTodaysWorkoutSetIt() {
        let cal = calendar()
        // Before today's workout: Friday's record is the newest.
        let morning = ProgressTileRules.records(plates: [(date: at(12, 4), weight: 140, setText: "140 × 8", lift: "Seated OHP")],
                                                now: sunday, calendar: cal)
        #expect(morning.caps == "NEWEST · DEC 4")
        // A record logged later today isn't on the wall yet at 7:42 AM.
        let later = ProgressTileRules.records(plates: [(date: at(12, 4), weight: 140, setText: "140 × 8", lift: "Seated OHP"),
                                                       (date: at(12, 6, 18), weight: 160, setText: "160 × 8", lift: "Barbell Row")],
                                              now: sunday, calendar: cal)
        #expect(later.caps == "NEWEST · DEC 4")
        #expect(later.count == 1)
        // Saved this morning: today.
        let saved = ProgressTileRules.records(plates: [(date: at(12, 6, 6), weight: 160, setText: "160 × 8", lift: "Barbell Row")],
                                              now: sunday, calendar: cal)
        #expect(saved.caps == "NEWEST · TODAY")
        #expect(ProgressTileRules.dayCaps(at(12, 5), now: sunday, calendar: cal) == "YESTERDAY")
    }

    @Test func recordsTileIsQuietWithNoPlates() {
        let r = ProgressTileRules.records(plates: [], now: sunday, calendar: calendar())
        #expect(r.quiet)
        #expect(r.caps.isEmpty)
    }

    @Test func liftNamesKeepTheirShortForms() {
        #expect(ProgressTileRules.liftInLine("Seated OHP") == "seated OHP")
        #expect(ProgressTileRules.liftInLine("Incline DB Press") == "incline DB press")
        #expect(ProgressTileRules.liftInLine("Bench Press") == "bench press")
    }

    // MARK: Badges

    @Test func badgesTileShowsTheNewestEarnedNeverOneToCome() {
        let logs = (0..<12).map { WorkoutLog(date: at(11, 1 + $0), volume: 10_000, records: []) }
        let all = (LiftBadgeRules.workouts(logs) + LiftBadgeRules.volume(logs)).map(\.info)
        let b = ProgressTileRules.badges(all, now: sunday)
        // First workout (Nov 1), 10 workouts (Nov 10) and 100,000 lb (Nov 10).
        #expect(b.earned == 3)
        #expect(b.total == all.count)
        let medal = all.first { $0.id == b.medal }
        #expect(medal != nil)
        #expect(medal?.locked == false)
        #expect(medal?.earnedOn == at(11, 10))
    }

    @Test func badgesTileWithNoneEarnedHasNoMedal() {
        let all = LiftBadgeRules.workouts([]).map(\.info)
        let b = ProgressTileRules.badges(all, now: sunday)
        #expect(b.quiet)
        #expect(b.medal == nil)
        #expect(b.fraction == 0)
    }

    // MARK: This month so far

    @Test func monthSoFarCountsOnlyThisMonthUpToNow() {
        let cal = calendar()
        let logs = [WorkoutLog(date: at(11, 29), volume: 17_000, records: []),
                    WorkoutLog(date: at(11, 30), volume: 14_000, records: []),
                    WorkoutLog(date: at(12, 2), volume: 21_400, records: []),
                    WorkoutLog(date: at(12, 4), volume: 12_480, records: []),
                    WorkoutLog(date: at(12, 6, 18), volume: 17_000, records: [])]
        let m = ProgressTileRules.monthSoFar(logs: logs, recordDates: [at(11, 25), at(12, 4)], now: sunday, calendar: cal)
        #expect(m.month == "December")
        #expect(m.workouts == 2)
        #expect(m.line.string == "2 workouts · 34k lb · 1 record")
    }

    @Test func monthSoFarWithNothingSaysSo() {
        let m = ProgressTileRules.monthSoFar(logs: [], recordDates: [], now: sunday, calendar: calendar())
        #expect(m.workouts == 0)
        #expect(m.line.string == "No workouts yet this month.")
    }

    @Test func poundsShorten() {
        #expect(ProgressTileRules.shortPounds(940) == "940")
        #expect(ProgressTileRules.shortPounds(52_300) == "52k")
        #expect(ProgressTileRules.shortPounds(1_010_000) == "1M")
        #expect(ProgressTileRules.shortPounds(1_260_000) == "1.3M")
    }

    // MARK: Maxes and stats

    @Test func maxCellSaysWhatTheLogCanBackUp() {
        #expect(ProgressTileRules.maxCell(value: 241, gain: 13, sessions: 13, points: 14).change == .up(13))
        #expect(ProgressTileRules.maxCell(value: 241, gain: 0, sessions: 13, points: 14).change == .held)
        let first = ProgressTileRules.maxCell(value: 200, gain: 0, sessions: 1, points: 1)
        #expect(first.change == .first)
        #expect(!first.line)
        let none = ProgressTileRules.maxCell(value: nil, gain: nil, sessions: 0, points: 0)
        #expect(none.value == nil)
        #expect(none.change == .missing)
    }

    @Test func statsLeaveOutWhatHasNothingToSay() {
        let full = ProgressTileRules.stats(workouts: 57, records: 13, stronger: 7)
        let values = full.map { $0.value }
        let golds = full.map { $0.gold }
        #expect(values == ["57", "13", "▲7%"])
        #expect(golds == [false, true, false])
        #expect(full.last?.word == "est. bests")
        let young = ProgressTileRules.stats(workouts: 3, records: 0, stronger: 0)
        let youngValues = young.map { $0.value }
        #expect(youngValues == ["3"])
        #expect(ProgressTileRules.stats(workouts: 0, records: 0, stronger: nil).isEmpty)
    }

    @Test func yearLineFollowsTheRule() {
        #expect(ProgressTileRules.yearLine(.ready(year: 2026)) == "Your year, page by page. It's ready.")
        #expect(ProgressTileRules.yearLine(.waiting(year: 2026, workouts: 5, needed: 3)) == "Your year, page by page. 3 more workouts open it.")
        #expect(ProgressTileRules.yearLine(.waiting(year: 2026, workouts: 7, needed: 1)) == "Your year, page by page. 1 more workout opens it.")
    }

    /// Day one in December: nothing logged, so the status is hidden, but it
    /// isn't "Opens in December" in December: the month's workouts can
    /// still open it. Outside December it opens in December.
    @Test func yearLineOnDayOneInDecember() {
        let cal = calendar()
        let status = YearInIron.status(logs: [], now: sunday, calendar: cal, uiTesting: false)
        #expect(status == .hidden)
        let december = cal.component(.month, from: sunday) == 12
        #expect(ProgressTileRules.yearLine(status, december: december)
                == "Your year, page by page. \(YearInIron.minimumWorkouts) workouts this month open it.")
        #expect(ProgressTileRules.yearLine(.hidden, december: false) == "Your year, page by page. Opens in December.")
        #expect(ProgressTileRules.yearLine(.hidden) == "Your year, page by page. Opens in December.")
    }
    // MARK: All lifts

    private func logged(_ lift: String, _ date: Date, _ position: Int, _ weight: Int, _ reps: Int, record: Bool = false) -> LoggedSet {
        LoggedSet(lift: lift, date: date, position: position, weight: weight, reps: reps, repsRight: nil, rpe: nil, record: record)
    }

    @Test func allLiftsListsEveryLiftLastTrainedFirst() {
        let sets = [logged("Bench Press", at(11, 30), 0, 205, 5), logged("Bench Press", at(11, 30), 1, 190, 3),
                    logged("Seated OHP", at(12, 4), 0, 140, 8, record: true), logged("Seated OHP", at(12, 4), 1, 140, 8),
                    logged("Seated OHP", at(12, 4), 2, 140, 8), logged("Deadlift", at(12, 6, 18), 0, 385, 3)]
        let list = AllLifts.tracked(sets, now: sunday) { _ in "" }
        let names = list.map { $0.name }
        // Today's deadlift isn't logged yet at 7:42 AM.
        #expect(names == ["Seated OHP", "Bench Press"])
        #expect(list[0].scheme == "3 × 8")
        #expect(list[0].top == "140 × 8")
        #expect(list[0].record)
        #expect(list[1].scheme == "2 sets")
        #expect(list[1].top == "205 × 5")
        #expect(!list[1].record)
    }

    @Test func allLiftsSaysTheDay() {
        let cal = calendar()
        #expect(AllLifts.dayWord(at(12, 6, 6), now: sunday, calendar: cal) == "Today")
        #expect(AllLifts.dayWord(at(12, 5), now: sunday, calendar: cal) == "Yesterday")
        #expect(AllLifts.dayWord(at(11, 30), now: sunday, calendar: cal)
            == at(11, 30).formatted(.dateTime.month(.abbreviated).day()))
    }

    @Test func allLiftsSearchesNamesAndMuscles() {
        let lift = TrackedLift(name: "Incline DB Press", last: sunday, top: "60 × 10", scheme: "3 × 10", record: false,
                               muscles: "Chest Shoulders")
        #expect(AllLifts.matches(lift, "incline"))
        #expect(AllLifts.matches(lift, "chest"))
        #expect(!AllLifts.matches(lift, "legs"))
        #expect(AllLifts.matches(lift, " "))
    }
    // MARK: Year in Iron

    @Test func longestRunIsTheWeeksOnTargetInARow() {
        let cal = calendar()
        var logs: [WorkoutLog] = []
        for week in 0..<5 {
            for d in [0, 2, 4] {
                logs.append(WorkoutLog(date: cal.date(byAdding: .day, value: week * 7 + d, to: at(11, 2))!, volume: 10_000, records: []))
            }
        }
        // A short week before them breaks nothing after it.
        logs.append(WorkoutLog(date: at(10, 20), volume: 10_000, records: []))
        let range = YearInIron.yearRange(2026, calendar: cal)!
        let run = YearInIron.longestRunWeeks(logs: logs, restDays: [], target: 3, range: range, now: sunday)
        #expect(run.count == 5)
        #expect(run.last?.state == .current)
        let total = run.reduce(0) { $0 + $1.sessions }
        #expect(total == 15)
    }

    @Test func poundsByLiftAreBiggestFirst() {
        let sets = [logged("Bench Press", at(11, 2), 0, 100, 5), logged("Bench Press", at(11, 4), 0, 100, 5),
                    logged("Back Squat", at(11, 3), 0, 200, 5), logged("Deadlift", at(11, 5), 0, 300, 5)]
        let lifts = YearInIron.liftVolumes(sets)
        let names = lifts.map { $0.name }
        #expect(names == ["Deadlift", "Back Squat", "Bench Press"])
        #expect(lifts.first?.pounds == 1_500)
    }
}
#endif
