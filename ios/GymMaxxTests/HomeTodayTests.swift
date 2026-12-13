#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Home's hero state, today's trained totals and this week's strip: pure
/// rules over the log, so each state is checked without a screen.
@MainActor
@Suite("Home: today's state and this week")
struct HomeTodayTests {
    /// A fixed calendar: Gregorian, Monday first, UTC, so days don't move
    /// with the machine running the tests.
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// Wednesday noon of TestDay.three's week, and a day offset from it.
    private var wednesday: Date {
        let start = cal.dateInterval(of: .weekOfYear, for: TestDay.three)!.start
        return start.addingTimeInterval(2 * 86_400 + 12 * 3600)
    }

    private func at(_ days: Double, hour: Double) -> Date {
        cal.startOfDay(for: wednesday).addingTimeInterval(days * 86_400 + hour * 3600)
    }

    private func resolve(firstDone: Bool = true, active: Bool = false, trained: Bool = false, record: Bool = false,
                         lapsed: Bool = false, rest: Bool = false, deload: Bool = false) -> HomeDay {
        HomeDay.resolve(firstDone: firstDone, active: active, trainedToday: trained, recordToday: record,
                        lapsed: lapsed, restRecommended: rest, deload: deload)
    }

    // MARK: State

    @Test func aWorkoutUnderWayBeatsEverything() {
        #expect(resolve(firstDone: false, active: true) == .underWay)
        #expect(resolve(active: true, trained: true, lapsed: true, rest: true) == .underWay)
    }

    @Test func dayOneComesBeforeThePlan() {
        #expect(resolve(firstDone: false) == .dayOne)
        #expect(resolve(firstDone: false, rest: true) == .dayOne)
    }

    @Test func trainedTodayBeatsARestDayAndSaysRecord() {
        #expect(resolve(trained: true, rest: true) == .trained(record: false))
        #expect(resolve(trained: true, record: true) == .trained(record: true))
    }

    @Test func theComebackIsTheOnlyHeroAfterAWeekOff() {
        #expect(resolve(lapsed: true, rest: true) == .comeback)
    }

    @Test func restThenPlanWithDeload() {
        #expect(resolve(rest: true, deload: true) == .rest)
        #expect(resolve(deload: true) == .plan(deload: true))
        #expect(resolve() == .plan(deload: false))
    }

    @Test func startIsPrimaryOnlyWhenTrainingIsNext() {
        #expect(HomeDay.plan(deload: false).startIsPrimary)
        #expect(HomeDay.comeback.startIsPrimary)
        #expect(HomeDay.underWay.startIsPrimary)
        #expect(!HomeDay.rest.startIsPrimary)
        #expect(!HomeDay.trained(record: true).startIsPrimary)
    }

    // MARK: Trained today

    @Test func todaysWorkoutsAddUpAndYesterdayDoesNot() throws {
        let morning = at(0, hour: 7)
        let evening = at(0, hour: 9)
        let yesterday = at(-1, hour: 18)
        let logs = [
            WorkoutLog(date: yesterday, volume: 9_000, records: ["Deadlift"], finished: yesterday.addingTimeInterval(3000), name: "Pull"),
            WorkoutLog(date: morning, volume: 400, records: ["Bench Press"], finished: morning.addingTimeInterval(1800), name: "Push"),
            WorkoutLog(date: evening, volume: 550, records: ["Bench Press", "Dip"], finished: evening.addingTimeInterval(1920), name: "Arms"),
        ]
        let sets = (0..<4).map { logged("Bench Press", morning, $0, 100, 5) }
            + (0..<3).map { logged("Dip", evening, $0, 0, 10) }
            + (0..<5).map { logged("Deadlift", yesterday, $0, 300, 3) }
        let t = try #require(HomeTrained.today(logs: logs, sets: sets, now: wednesday, calendar: cal))
        #expect(t.name == "2 workouts")
        #expect(t.workouts == 2)
        #expect(t.sets == 7)
        #expect(t.volume == 950)
        #expect(t.records == ["Bench Press", "Dip"])
        let minutes: Int? = 62
        #expect(t.minutes == minutes)
        #expect(t.line == "2 workouts · 62 min · 7 sets · 950 lb")
    }

    @Test func theSetTrackGroupsTodaysSetsByLiftInOrder() throws {
        let morning = at(0, hour: 7)
        let evening = at(0, hour: 9)
        let logs = [
            WorkoutLog(date: morning, volume: 400, records: ["Bench Press"], name: "Push"),
            WorkoutLog(date: evening, volume: 300, records: [], name: "Arms"),
        ]
        var record = logged("Bench Press", morning, 2, 105, 5)
        record.record = true
        // Out of order on purpose: the track follows position, not storage.
        let sets = [logged("Dip", evening, 0, 0, 10), logged("Bench Press", morning, 1, 100, 5),
                    logged("Bench Press", morning, 0, 100, 5), record, logged("Row", morning, 3, 120, 8),
                    logged("Dip", evening, 1, 0, 10)]
        let t = try #require(HomeTrained.today(logs: logs, sets: sets, now: wednesday, calendar: cal))
        let expected: [[Bool]] = [[false, false, true], [false], [false, false]]
        #expect(t.lifts == expected)
    }

    @Test func oneWorkoutKeepsItsNameAndAnOldLogHasNoMinutes() throws {
        let log = WorkoutLog(date: at(0, hour: 8), volume: 0, records: [], name: nil)
        let t = try #require(HomeTrained.today(logs: [log], sets: [], now: wednesday, calendar: cal))
        #expect(t.name == "Workout")
        #expect(t.minutes == nil)
        #expect(t.line == "Workout")
    }

    @Test func nothingTodayIsNil() {
        let later = WorkoutLog(date: at(0, hour: 20), volume: 100, records: [])
        #expect(HomeTrained.today(logs: [later], sets: [], now: wednesday, calendar: cal) == nil)
        #expect(HomeTrained.today(logs: [], sets: [], now: wednesday, calendar: cal) == nil)
    }

    // MARK: This week

    @Test func theWeekIsMondayFirstWithEachDaysState() {
        let logs = [
            WorkoutLog(date: at(-2, hour: 18), volume: 100, records: []),            // Monday
            WorkoutLog(date: at(-1, hour: 18), volume: 100, records: ["Squat"]),     // Tuesday, a record
            WorkoutLog(date: at(0, hour: 19), volume: 100, records: []),             // tonight: not yet
        ]
        let week = HomeWeekDay.week(logs: logs, restDays: [], now: wednesday, calendar: cal)
        #expect(week.count == 7)
        #expect(week.map(\.letter) == ["M", "T", "W", "T", "F", "S", "S"])
        #expect(week.map(\.kind) == [.trained, .record, .today, .future, .future, .future, .future])
        #expect(week.map(\.isToday) == [false, false, true, false, false, false, false])
    }

    @Test func aRecommendedRestDayAndAMissedDay() {
        let rest = [at(-1, hour: 9), at(2, hour: 9)]   // Tuesday, and Saturday to come
        let week = HomeWeekDay.week(logs: [], restDays: rest, now: wednesday, calendar: cal)
        #expect(week[0].kind == .open)
        #expect(week[1].kind == .rest)
        #expect(week[2].kind == .today)
        // A rest day in the future isn't one yet.
        #expect(week[5].kind == .future)
    }

    @Test func trainingTodayFillsTodaysSquare() {
        let logs = [WorkoutLog(date: at(0, hour: 7), volume: 100, records: [])]
        let week = HomeWeekDay.week(logs: logs, restDays: [at(0, hour: 6)], now: wednesday, calendar: cal)
        #expect(week[2].kind == .trained)
        #expect(week[2].isToday)
    }
}

/// The muscle map's taps: a plate under the finger, else the nearest muscle
/// within a slack that grows as the figure shrinks, the smaller muscle on a
/// tie.
@MainActor
@Suite("Muscle map: what a tap picks")
struct MuscleHitTests {
    @Test func theSlackGrowsAsTheFigureShrinks() {
        #expect(MuscleHit.tolerance(height: 176) == 16)
        #expect(MuscleHit.tolerance(height: 440) == 12)
        #expect(MuscleHit.tolerance(height: 100) == 20)
        #expect(MuscleHit.tolerance(height: 0) == 12)
    }

    @Test func theNearestBoxWinsWithinTheSlack() {
        let boxes: [(muscle: Muscle, rect: CGRect)] = [
            (muscle: .chest, rect: CGRect(x: 0, y: 0, width: 100, height: 100)),
            (muscle: .sidedelts, rect: CGRect(x: 105, y: 0, width: 10, height: 10)),
        ]
        #expect(MuscleHit.nearest(to: CGPoint(x: 50, y: 50), boxes: boxes, within: 12) == .chest)
        // 3 pt from the chest's edge, 2 from the delt's: the delt.
        #expect(MuscleHit.nearest(to: CGPoint(x: 103, y: 5), boxes: boxes, within: 12) == .sidedelts)
        // 10 pt right of the delt: still in the slack.
        #expect(MuscleHit.nearest(to: CGPoint(x: 125, y: 5), boxes: boxes, within: 12) == .sidedelts)
        #expect(MuscleHit.nearest(to: CGPoint(x: 300, y: 300), boxes: boxes, within: 12) == nil)
    }

    @Test func insideTwoBoxesTheSmallerMuscleWins() {
        let boxes: [(muscle: Muscle, rect: CGRect)] = [
            (muscle: .abs, rect: CGRect(x: 0, y: 0, width: 100, height: 100)),
            (muscle: .obliques, rect: CGRect(x: 40, y: 40, width: 10, height: 10)),
        ]
        #expect(MuscleHit.nearest(to: CGPoint(x: 45, y: 45), boxes: boxes, within: 12) == .obliques)
        let reversed = Array(boxes.reversed())
        #expect(MuscleHit.nearest(to: CGPoint(x: 45, y: 45), boxes: reversed, within: 12) == .obliques)
    }

    @Test func aTapOnAPlatePicksItsMuscleOnTheRealFigure() throws {
        let height: CGFloat = 400
        let fit = MuscleFit(CGSize(width: CGFloat(MuscleArt.aspect) * height, height: height))
        let pec = try #require(MuscleShapes.front.first { $0.muscle == .chest })
        let r = fit.rect(pec.path.boundingRect)
        #expect(MuscleHit.pick(CGPoint(x: r.midX, y: r.midY), side: .front, fit: fit, height: height) == .chest)
    }

    @Test func aNearMissBesideASmallMuscleOnHomesFigureStillPicksIt() throws {
        let height: CGFloat = MusclesTile.figureHeight
        let fit = MuscleFit(CGSize(width: CGFloat(MuscleArt.aspect) * height, height: height))
        let side = try #require(MuscleShapes.sides(of: .calves).first)
        let calf = try #require(MuscleShapes.boxes(side).first { $0.muscle == .calves })
        let r = fit.rect(calf.rect)
        // 6 pt outside the calves, level with their middle.
        #expect(MuscleHit.pick(CGPoint(x: r.minX - 6, y: r.midY), side: side, fit: fit, height: height) == .calves)
    }

    @Test func everyMuscleIsOnASideAndAListPickTurnsToIt() {
        for m in Muscle.allCases {
            let sides = MuscleShapes.sides(of: m)
            #expect(!sides.isEmpty, "\(m.name) isn't drawn")
            for current in [MuscleSide.front, .back] {
                let shown = MuscleShapes.side(showing: m, current: current)
                #expect(sides.contains(shown))
                if sides.contains(current) { #expect(shown == current) }
            }
        }
    }

    // MARK: The day's name, the main lift, the body

    @Test func homeShowsTheDaysNameUpToTheSeparator() {
        #expect(HomeName.short("Pull · deadlift") == "Pull")
        #expect(HomeName.short("Legs · squat and RDL") == "Legs")
        #expect(HomeName.short("Full body · A") == "Full body")
        #expect(HomeName.short("Workout A · bench") == "Workout A")
        // No separator, or nothing before it: as it is.
        #expect(HomeName.short("Push Day") == "Push Day")
        #expect(HomeName.short("Bench and squat") == "Bench and squat")
        #expect(HomeName.short(" · deadlift") == " · deadlift")
        #expect(HomeName.short("") == "")
        // A dot without the spaces round it isn't the separator.
        #expect(HomeName.short("Pull·deadlift") == "Pull·deadlift")
    }

    @Test func aLongMainLiftHasShorterFormsDownToTwoWords() {
        #expect(HomeLiftName.forms("Deadlift") == ["Deadlift"])
        #expect(HomeLiftName.forms("Seated Overhead Press") == ["Seated Overhead Press", "Seated OHP"])
        #expect(HomeLiftName.forms("Bulgarian Split Squat") == ["Bulgarian Split Squat", "Split Squat"])
        #expect(HomeLiftName.forms("Romanian Deadlift") == ["Romanian Deadlift", "RDL"])
        // The kit stays: "DB Calf Raise" is as short as it gets (it used to
        // go on to "Calf Raise", which no longer says dumbbells).
        let calf = HomeLiftName.forms("Single-Leg DB Calf Raise")
        #expect(calf == ["Single-Leg DB Calf Raise", "DB Calf Raise"])
        let row = HomeLiftName.forms("Chest-Supported DB Row")
        #expect(row == ["Chest-Supported DB Row", "DB Row"])
    }

    /// Finding 27: a dumbbell lift never loses its kit to fit (the payoff
    /// showed "DB Bench Press" as "Bench Press" on the regular iPhone), and
    /// a program's volume sets read as a lift, not as the log's key.
    @Test func liftNamesKeepTheirKitAndHideTheVolumeKey() {
        #expect(HomeLiftName.forms("DB Bench Press") == ["DB Bench Press"])
        #expect(HomeLiftName.forms("Dumbbell Bench Press") == ["Dumbbell Bench Press", "DB Bench Press"])
        #expect(HomeLiftName.forms("KB Goblet Squat") == ["KB Goblet Squat"])
        #expect(HomeLiftName.forms("Incline DB Press") == ["Incline DB Press", "DB Press"])
        #expect(HomeLiftName.shown("Back Squat, volume") == "Back Squat · volume")
        #expect(HomeLiftName.shown("Bench Press") == "Bench Press")
    }

    @Test func aLegDayShowsTheWholeFigureAndAnUpperDayTheUpperBody() {
        // Pull · deadlift: the deadlift's hamstrings and glutes are legs.
        let pull: Set<Muscle> = [.hamstrings, .glutes, .lats, .upperback, .reardelts, .biceps]
        #expect(HalftonePick.region(for: pull) == .full)
        let legs: Set<Muscle> = [.quads, .calves]
        #expect(HalftonePick.region(for: legs) == .full)
        // Push · bench: chest, shoulders, triceps only.
        let push: Set<Muscle> = [.chest, .frontdelts, .sidedelts, .triceps]
        #expect(HalftonePick.region(for: push) == .upper)
        #expect(HalftonePick.region(for: []) == .upper)
    }
}

/// Home's workout card (home.html, CE2): the week along its foot, the
/// eyebrow and "Nth of N", what sits under the tiles in each state, the
/// title's fit and the sizes at each height.
@MainActor
@Suite("Home: the workout card")
struct HomeCardTests {
    /// "x-x-x-p": x trained, p planned, - neither, Monday first.
    private func week(_ pattern: String, today: Int, target: Int = 4, plan: Bool = true) -> HomeWeek {
        let chars = Array(pattern)
        let trained = Set(chars.indices.filter { chars[$0] == "x" })
        let days: [Character] = chars.map { c -> Character in c == "-" ? "-" : "A" }
        return HomeWeek.make(trained: trained, plan: plan ? days : nil, today: today, target: target)
    }

    // MARK: The week

    @Test func theMockupsSundayIsThreeOfFourWithTodayPlanned() {
        let w = week("x-x-x-p", today: 6)
        #expect(w.days.map(\.letter) == ["M", "T", "W", "T", "F", "S", "S"])
        #expect(w.days.map(\.kind) == [.trained, .quiet, .trained, .quiet, .trained, .quiet, .planned])
        #expect(w.days.map(\.isToday) == [false, false, false, false, false, false, true])
        #expect(w.count == "3 of 4")
        #expect(!w.met)
        #expect(w.todayPlanned)
    }

    @Test func trainedTodayMakesItFourOfFourAndGreen() {
        let w = week("x-x-x-x", today: 6)
        #expect(w.days[6].kind == .trained)
        #expect(w.days[6].isToday)
        #expect(w.count == "4 of 4")
        #expect(w.met)
    }

    @Test func anEarlyWeekWithNothingTrained() {
        let w = week("p-p-pp-", today: 0)
        #expect(w.count == "0 of 4")
        #expect(w.days.map(\.kind) == [.planned, .quiet, .planned, .quiet, .planned, .planned, .quiet])
        #expect(w.plannedAhead == 3)
    }

    @Test func aPlannedDayGoneByWithoutAWorkoutIsQuiet() {
        // Monday planned, not trained, and it's Wednesday.
        let w = week("p-p-p--", today: 2)
        #expect(w.days[0].kind == .quiet)
        #expect(w.days[2].kind == .planned)
        #expect(w.days[4].kind == .planned)
    }

    @Test func withoutAProgramNoDayIsPlanned() {
        let w = week("x-x-x-p", today: 6, plan: false)
        #expect(w.days.map(\.kind) == [.trained, .quiet, .trained, .quiet, .trained, .quiet, .quiet])
        #expect(!w.hasPlan)
        #expect(!w.todayPlanned)
        #expect(!w.restsToday)
        #expect(w.nextDay == nil)
        #expect(w.count == "3 of 4")
    }

    @Test func aRestDayThePlanLeavesWhenTheWeekIsOnTrack() {
        // Tuesday off Training Max Waves, Monday done, three planned to come.
        #expect(week("x-p-pp-", today: 1).restsToday)
        // The week already done before Sunday.
        let done = week("x-x-xx-", today: 6)
        #expect(done.restsToday)
        #expect(done.met)
        // A planned day is never a rest day.
        #expect(!week("x-x-x-p", today: 6).restsToday)
    }

    @Test func aDayOffThePlanTheWeekNeedsIsATrainingDay() {
        // Thursday, one done, two planned to come, three to go: catch up.
        #expect(!week("x-p-pp-", today: 3).restsToday)
        // Sunday, three of four, nothing left on the plan.
        #expect(!week("x-x-x--", today: 6).restsToday)
    }

    @Test func theNextPlannedDay() {
        #expect(week("x-p-pp-", today: 1).nextDay == "tomorrow")
        #expect(week("x---pp-", today: 1).nextDay == "Fri")
        // Sunday: the plan's Monday is tomorrow, next week.
        #expect(week("x-x-xx-", today: 6).nextDay == "tomorrow")
        #expect(week("--x-xx-", today: 6).nextDay == "Wed")
    }

    // MARK: Words

    @Test func ordinals() {
        let got = [1, 2, 3, 4, 10, 11, 12, 13, 21, 22, 23, 101, 111, 112].map(HomeCardWords.ordinal)
        #expect(got == ["1st", "2nd", "3rd", "4th", "10th", "11th", "12th", "13th", "21st", "22nd", "23rd", "101st", "111th", "112th"])
    }

    @Test func todaysPlaceInTheWeek() {
        // Plain words (owner, 10 Dec 2026): the one that meets the target
        // is the last one, the first is the first, the rest count.
        #expect(HomeCardWords.place(done: 3, target: 4) == "Last one this week")
        #expect(HomeCardWords.place(done: 0, target: 4) == "First of the week")
        #expect(HomeCardWords.place(done: 1, target: 4) == "2 of 4 this week")
        #expect(HomeCardWords.place(done: 2, target: 4) == "3 of 4 this week")
        // A one-a-week target: the first is also the last.
        #expect(HomeCardWords.place(done: 0, target: 1) == "Last one this week")
        // Past the target it says so.
        #expect(HomeCardWords.place(done: 4, target: 4) == "Extra one this week")
        #expect(HomeCardWords.place(done: 2, target: 0) == nil)
    }

    @Test func theEyebrowInEachState() {
        let w = week("x-x-x-p", today: 6)
        func eyebrow(_ day: HomeDay, trained: Bool = false, at: String? = nil, off: Int? = nil) -> String {
            HomeCardWords.eyebrow(day, week: w, trainedToday: trained, doneAt: at, daysOff: off)
        }
        #expect(eyebrow(.plan(deload: false)) == "Today · Last one this week")
        #expect(eyebrow(.plan(deload: true)) == "Lighter week · Last one this week")
        #expect(eyebrow(.trained(record: true), trained: true, at: "8:31 AM") == "Today · Done 8:31 AM")
        #expect(eyebrow(.trained(record: false), trained: true) == "Today · Done")
        #expect(eyebrow(.underWay) == "Under way · Last one this week")
        // A second workout under way on a trained day has no place to count.
        #expect(eyebrow(.underWay, trained: true) == "Under way")
        #expect(eyebrow(.rest) == "Today · Rest day")
        #expect(eyebrow(.dayOne) == "Day one")
        #expect(eyebrow(.comeback, off: 12) == "Welcome back · 12 days off")
        #expect(eyebrow(.comeback) == "Welcome back")
        // Earlier in the week the count says where today is.
        let wednesday = week("x-p-pp-", today: 2)
        #expect(HomeCardWords.eyebrow(.plan(deload: false), week: wednesday, trainedToday: false, doneAt: nil, daysOff: nil)
                == "Today · 2 of 4 this week")
        let monday = week("p-p-pp-", today: 0)
        #expect(HomeCardWords.eyebrow(.plan(deload: false), week: monday, trainedToday: false, doneAt: nil, daysOff: nil)
                == "Today · First of the week")
    }

    @Test func aRestDaySaysWhenTheNextWorkoutIs() {
        #expect(HomeCardWords.next(week("x-p-pp-", today: 1).nextDay) == "Next · tomorrow")
        #expect(HomeCardWords.next(week("x---pp-", today: 1).nextDay) == "Next · Fri")
        #expect(HomeCardWords.next(week("x-x-x-p", today: 6, plan: false).nextDay) == "Next")
    }

    // MARK: The slot under the tiles

    @Test func theSlotInEachState() {
        #expect(HomeSlot.pick(.plan(deload: false)) == .start)
        #expect(HomeSlot.pick(.plan(deload: true)) == .start)
        #expect(HomeSlot.pick(.underWay) == .start)
        #expect(HomeSlot.pick(.comeback) == .start)
        #expect(HomeSlot.pick(.dayOne) == .startWithPrograms)
        #expect(HomeSlot.pick(.rest) == .trainAnyway)
        // Trained: the record strip, or nothing.
        #expect(HomeSlot.pick(.trained(record: true)) == .record)
        #expect(HomeSlot.pick(.trained(record: false)) == .empty)
    }

    @Test func onceTrainedNothingUnderTheTilesStartsAWorkout() {
        #expect(!HomeSlot.pick(.trained(record: true)).starts)
        #expect(!HomeSlot.pick(.trained(record: false)).starts)
        for day in [HomeDay.plan(deload: false), .underWay, .comeback, .dayOne, .rest] {
            #expect(HomeSlot.pick(day).starts)
        }
    }

    @Test func aPlannedRestDayIsARestDayUnlessSomethingBeatsIt() {
        func resolve(firstDone: Bool = true, active: Bool = false, trained: Bool = false, lapsed: Bool = false) -> HomeDay {
            HomeDay.resolve(firstDone: firstDone, active: active, trainedToday: trained, recordToday: false,
                            lapsed: lapsed, restRecommended: false, deload: false, restPlanned: true)
        }
        #expect(resolve() == .rest)
        #expect(resolve(trained: true) == .trained(record: false))
        #expect(resolve(active: true) == .underWay)
        #expect(resolve(firstDone: false) == .dayOne)
        #expect(resolve(lapsed: true) == .comeback)
    }

    // MARK: Trained

    @Test func aTrainedDaysRowsAreTimeWeightAndRecords() {
        let full = HomeTrainedRows.rows(minutes: 52, volume: 17_790, sets: 18, records: 1)
        #expect(full.map(\.value) == ["52", "17,790", "1"])
        #expect(full.map(\.word) == ["min", "lb", "record"])
        #expect(full.map(\.gold) == [false, false, true])
        // No record: the sets fill in.
        let none = HomeTrainedRows.rows(minutes: 52, volume: 17_790, sets: 18, records: 0)
        #expect(none.map(\.word) == ["min", "lb", "sets"])
        // An old log with no finish time, two records.
        let old = HomeTrainedRows.rows(minutes: nil, volume: 9_000, sets: 1, records: 2)
        #expect(old.map(\.word) == ["lb", "set", "records"])
    }

    @Test func theDaysFinishTimeAndItsFirstRecordSet() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        cal.timeZone = TimeZone(identifier: "UTC")!
        let day = cal.startOfDay(for: TestDay.three)
        let morning = day.addingTimeInterval(7 * 3600)
        let noon = day.addingTimeInterval(12 * 3600)
        let logs = [
            WorkoutLog(date: morning, volume: 4_000, records: ["Barbell Row"], finished: morning.addingTimeInterval(3_100), name: "Pull · deadlift"),
            WorkoutLog(date: noon, volume: 500, records: [], finished: noon.addingTimeInterval(600), name: "Arms"),
        ]
        var row = logged("Barbell Row", morning, 1, 160, 8)
        row.record = true
        let sets = [logged("Deadlift", morning, 0, 385, 3), row, logged("Curl", noon, 0, 35, 10)]
        let t = try #require(HomeTrained.today(logs: logs, sets: sets, now: day.addingTimeInterval(20 * 3600), calendar: cal))
        #expect(t.finished == noon.addingTimeInterval(600))
        #expect(t.best == HomeRecordSet(lift: "Barbell Row", weight: 160, reps: 8))
        #expect(t.names == ["Deadlift", "Barbell Row", "Curl"])
        #expect(t.best?.weightText == "160")
        #expect(t.best?.repsText == "× 8")
        #expect(HomeRecordSet(lift: "Pull-up", weight: 0, reps: 9).weightText == "BW")
    }

    // MARK: The title

    /// A stand-in face: every character 0.7 em wide.
    private nonisolated static func measure(_ text: String, _ size: CGFloat) -> CGFloat { CGFloat(text.count) * 0.7 * size }

    @Test func aShortTitleKeepsTheFullSize() {
        // "Pull" at 86 is 241 wide in the stand-in face.
        let fit = HomeTitleFit.fit("Pull", width: 250, maximum: 86, minimum: 26, measure: Self.measure)
        #expect(fit.lines == ["Pull"])
        #expect(fit.size == 86)
        // A touch too wide: one line, a touch smaller.
        let tight = HomeTitleFit.fit("Pull", width: 200, maximum: 86, minimum: 26, measure: Self.measure)
        #expect(tight.lines == ["Pull"])
        #expect(tight.size < 86)
        #expect(tight.size > 86 * HomeTitleFit.oneLineShare)
    }

    @Test func aLittleTooLongShrinksOnOneLine() {
        // "Upper" at 86 is 301 wide; 188 / 301 of 86 is about 54, under 72%
        // of 86, so one word that long still stays on one line, smaller.
        let fit = HomeTitleFit.fit("Upper", width: 188, maximum: 86, minimum: 26, measure: Self.measure)
        #expect(fit.lines == ["Upper"])
        #expect(fit.size < 86)
        #expect(Self.measure("Upper", fit.size) <= 188.5)
    }

    @Test func aLongNameWrapsToTwoBalancedLines() {
        let fit = HomeTitleFit.fit("Press and deadlift", width: 188, maximum: 86, minimum: 26, measure: Self.measure)
        #expect(fit.lines == ["Press and", "deadlift"])
        #expect(fit.lines.allSatisfy { Self.measure($0, fit.size) <= 188.5 })
        let one = HomeTitleFit.fit("First workout", width: 188, maximum: 86, minimum: 26, measure: Self.measure)
        #expect(one.lines == ["First", "workout"])
    }

    @Test func neverUnderTheFloor() {
        let fit = HomeTitleFit.fit("Supercalifragilistic", width: 120, maximum: 86, minimum: 26, measure: Self.measure)
        #expect(fit.size == 26)
    }

    // MARK: Sizes

    private func height(_ m: HomeCardMetrics, rows: Int = 3, status: Bool = false) -> CGFloat {
        m.height(rows: rows, status: status) { HomeCardMetrics.titleBlock(size: $0, lines: 1) }
    }

    private func fit(_ h: CGFloat, rows: Int = 3, status: Bool = false) -> HomeCardMetrics {
        HomeCardMetrics.fit(height: h, rows: rows, status: status) { HomeCardMetrics.titleBlock(size: $0, lines: 1) }
    }

    @Test func theMockupsCardIs366Tall() {
        #expect(abs(height(HomeCardMetrics.natural(status: false)) - 366) < 0.01)
        #expect(abs(height(HomeCardMetrics.natural(status: true), status: true) - 366) < 0.01)
        #expect(fit(366) == HomeCardMetrics.natural(status: false))
    }

    @Test func aTallerCardGivesTheRoomToTheFigure() {
        let m = fit(400)
        #expect(m.title == 86)
        #expect(m.row == 46)
        #expect(abs(m.slack - 48) < 0.01)
        // Never more than the extra room.
        #expect(abs(fit(600).slack - (14 + HomeCardMetrics.extraRoom)) < 0.01)
    }

    @Test func theFigureGivesFirstThenTheTitleThenThePadding() {
        // A little short: only the room under the rows (the figure's).
        let a = fit(360)
        #expect(a.title == 86)
        #expect(a.row == 46)
        #expect(a.slack < 14)
        // Shorter: the title, the rows still 46 apart.
        let b = fit(340)
        #expect(b.title < 86)
        #expect(b.title > 60)
        #expect(b.row == 46)
        // Shorter still: the title at 60, then the rows and padding.
        let c = fit(280)
        #expect(abs(c.title - 60) < 0.01)
        #expect(c.row < 46)
        for h: CGFloat in [360, 340, 280, 250, 240] {
            #expect(height(fit(h)) <= h + 0.01, "\(h)")
        }
    }

    @Test func aniPhoneSEsCardStillFits() {
        // The SE's room for the card, morning and trained with a record.
        let morning = fit(249)
        #expect(height(morning) <= 249.01)
        #expect(morning.title >= 44)
        #expect(morning.row >= 30)
        let trained = fit(249, status: true)
        #expect(height(trained, status: true) <= 249.01)
        #expect(trained.title >= 44)
    }
}
#endif
