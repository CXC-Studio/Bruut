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
        let calf = HomeLiftName.forms("Single-Leg DB Calf Raise")
        #expect(calf == ["Single-Leg DB Calf Raise", "DB Calf Raise", "Calf Raise"])
        let row = HomeLiftName.forms("Chest-Supported DB Row")
        #expect(row == ["Chest-Supported DB Row", "DB Row"])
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
#endif
