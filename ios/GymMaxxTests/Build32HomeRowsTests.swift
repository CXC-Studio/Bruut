#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32: Home's card lists the day's lifts as named rows, today's weight
/// against last time's, in place of the lineup of icons.
@MainActor
@Suite("Build 32 Home's rows", .serialized)
struct Build32HomeRowsTests {
    private var cal: Calendar { TrainingLog.calendar }

    // MARK: A Thursday

    /// Monday December 7 to Sunday December 13, 2026.
    private func at(_ day: Int, _ hour: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func item(_ name: String, _ weight: Int, sets: Int = 3, reps: Int = 5) throws -> TodayWorkout.Item {
        let lift = try #require(LiftKit.lift(named: name))
        return TodayWorkout.Item(lift: lift, sets: Array(repeating: .init(weight: weight, reps: reps), count: sets))
    }

    private func workout(_ items: [TodayWorkout.Item], name: String = "Push") -> TodayWorkout {
        TodayWorkout(source: .plan, name: name, program: nil, week: nil, day: nil, deload: false, items: items,
                     readiness: .green, comeback: 0)
    }

    private func context(_ w: TodayWorkout, state: HomeDay, sets: [LoggedSet] = [], logs: [WorkoutLog] = [],
                         plates: [RecordPlate] = [], trainDays: [TrainDay] = []) -> HomeContext {
        let now = at(10, 15)
        let plan: [Character] = Array("AB-AB--")
        return ownDays(HomeContext(now: now, cal: cal, weekStart: HomeGlance.weekStart(now, calendar: cal), today: 3, logs: logs,
                           sets: sets, plates: plates,
                           week: HomeWeek.make(trained: [], plan: plan, today: 3, target: 4), plan: plan, state: state,
                           done: nil, workout: w, routine: nil, back: [], trainDays: trainDays, firstDone: true))
    }

    /// Bench up, press the same, row lighter, curl for the first time.
    private func pushDay() throws -> (workout: TodayWorkout, sets: [LoggedSet]) {
        let w = workout([try item("Bench Press", 165), try item("Lat Pulldown", 95, reps: 8),
                         try item("Barbell Row", 150, reps: 8), try item("Hammer Curl", 25, reps: 10)])
        let monday = at(7, 18)
        return (w, [logged("Bench Press", monday, 0, 160, 5), logged("Lat Pulldown", monday, 0, 95, 8),
                    logged("Barbell Row", monday, 0, 170, 8)])
    }

    private func planned(_ w: TodayWorkout, _ sets: [LoggedSet] = [], state: HomeDay = .plan(deload: false)) -> HomeCardModel {
        HomeBuild.day(3, context(w, state: state, sets: sets), session: WorkoutSession())
    }

    private func line(_ change: HomeLiftChange, last: String? = nil, reps: String? = "5", up: String? = nil) -> HomeLiftLine {
        var row = HomeLiftLine(id: 0, name: "Bench Press", icon: "bench", detail: "3 × 5", value: "165", unit: "lb", up: up)
        row.change = change
        row.last = last
        row.lastReps = last == nil ? nil : reps
        return row
    }

    // MARK: The line under the weight

    @Test func aRowSaysLastTimesBestSetUnlessItIsTheSame() {
        #expect(HomeRowWords.second(line(.up, last: "160", up: "5")) == "last 160 × 5")
        #expect(HomeRowWords.second(line(.reps, last: "95", reps: "8", up: "1 rep")) == "last 95 × 8")
        // Weight and reps both: one word, not the same numbers twice.
        #expect(HomeRowWords.second(line(.same, last: "165")) == "same")
        #expect(HomeRowWords.second(line(.sameWeight, last: "165", reps: "8")) == "last 165 × 8")
        #expect(HomeRowWords.second(line(.down, last: "170")) == "last 170 × 5")
    }

    @Test func aFirstTimeSaysSoAndNothingToCompareSaysNothing() {
        #expect(HomeRowWords.second(line(.first)) == "first time")
        #expect(HomeRowWords.second(line(.none)) == nil)
    }

    @Test func greenIsOnlyForGoingUp() {
        #expect(HomeRowWords.chip(line(.up, last: "160", up: "5")) == .up("+5"))
        #expect(HomeRowWords.chip(line(.reps, last: "160", up: "1 rep")) == .up("+1 rep"))
        #expect(HomeRowWords.chip(line(.sameWeight, last: "165", reps: "8")) == nil)
        #expect(HomeRowWords.chip(line(.down, last: "170")) == nil)
        #expect(HomeRowWords.chip(line(.same, last: "165")) == nil)
        #expect(HomeRowWords.chip(line(.first)) == nil)
        #expect(HomeRowWords.chip(line(.none)) == nil)
    }

    @Test func aRowReadsAsOneLine() {
        #expect(HomeRowWords.spoken(line(.up, last: "160", up: "5")) == "Bench Press, 3 × 5, 165 lb, up 5 from 160")
        #expect(HomeRowWords.spoken(line(.same, last: "165")) == "Bench Press, 3 × 5, 165 lb, same as last time")
        #expect(HomeRowWords.spoken(line(.down, last: "170")) == "Bench Press, 3 × 5, 165 lb, last time 170 × 5")
        #expect(HomeRowWords.spoken(line(.first)) == "Bench Press, 3 × 5, 165 lb, first time")
        #expect(HomeRowWords.spoken(line(.none)) == "Bench Press, 3 × 5, 165 lb")
    }

    // MARK: The day to do

    @Test func aPlannedDayListsEveryLiftAgainstLastTime() throws {
        let day = try pushDay()
        let card = planned(day.workout, day.sets)
        #expect(card.lifts.map(\.name) == ["Bench Press", "Lat Pulldown", "Barbell Row", "Hammer Curl"])
        let words = card.lifts.map { HomeRowWords.second($0) }
        #expect(words == ["last \(Units.number(160)) × 5", "same", "last \(Units.number(170)) × 8",
                          "first time"])
        let chips = card.lifts.map { HomeRowWords.chip($0) }
        #expect(chips == [.up("+" + Units.gap(165, 160)), nil, nil, nil])
        #expect(card.liftsDone == 0)
    }

    @Test func theCoachsLineAndWhyStandOverADayToDo() throws {
        let day = try pushDay()
        let card = planned(day.workout, day.sets)
        // The reason, never the weight: the row has that.
        #expect(card.coachLead == "Bench goes up today.")
        #expect(!card.coachWarns)
        #expect(HomeCardRules.showsCoach(card, small: false))
        #expect(card.why.count == 4)
        #expect(card.why.map(\.reason).last == "No earlier sets of this lift.")
        // A day to come says nothing about today.
        let ahead = withNoProgram {
            HomeBuild.day(4, context(day.workout, state: .plan(deload: false), sets: day.sets,
                                     trainDays: [TrainDay(index: 4, kind: .planned(ahead: 0), isToday: false)]),
                          session: WorkoutSession())
        }
        #expect(ahead.lifts.count == 4)
        #expect(!HomeCardRules.showsCoach(ahead, small: false))
    }

    /// The coach never says "Same weights" over a row that is lighter.
    @Test func aLighterDayIsNotTheSameWeights() throws {
        let monday = at(7, 18)
        let w = workout([try item("Bench Press", 150), try item("Barbell Row", 150)])
        let lighter = planned(w, [logged("Bench Press", monday, 0, 160, 5), logged("Barbell Row", monday, 0, 150, 5)])
        #expect(lighter.coachLead == nil)
        let same = planned(w, [logged("Bench Press", monday, 0, 150, 5), logged("Barbell Row", monday, 0, 150, 5)])
        #expect(same.coachLead == "Same weights as last time.")
    }

    /// A band is a level: no chip, no "last 2", and no pounds in Why.
    @Test func aBandIsNeverAWeight() throws {
        let w = workout([try item("Band Lateral Raise", 3, reps: 12)])
        let card = planned(w, [logged("Band Lateral Raise", at(7, 18), 0, 2, 12)])
        let row = try #require(card.lifts.first)
        #expect(row.value.isEmpty)
        #expect(row.detail.hasSuffix(BandLevel.text(3)))
        #expect(HomeRowWords.chip(row) == nil && HomeRowWords.second(row) == nil)
        #expect(card.coachLead == nil)
        #expect(card.why.first?.reason == "No weight to compare with last time.")
    }

    @Test func theFirstWorkoutHasNoWeightsYet() throws {
        let day = try pushDay()
        let card = planned(day.workout, state: .dayOne)
        #expect(card.lifts.allSatisfy { $0.value.isEmpty && HomeRowWords.second($0) == nil && HomeRowWords.chip($0) == nil })
        #expect(card.lifts.first?.detail == "Pick a weight you could lift 15 times")
        #expect(card.lifts.dropFirst().allSatisfy { !$0.detail.contains("Pick") })
        #expect(card.coachLead == "Your first workout. Start light." && !card.coachWarns)
        #expect(card.why.isEmpty)
        #expect(HomeCardRules.titleIsRed(card))
    }

    // MARK: The fold

    @Test func sixLiftsShowSix() {
        let fold = HomeLiftFold.fold(count: 6, open: false)
        #expect(fold.shown == 6 && fold.hidden == 0)
    }

    @Test func sevenLiftsShowFiveAndTwoMore() {
        let fold = HomeLiftFold.fold(count: 7, open: false)
        #expect(fold.shown == 5 && fold.hidden == 2)
        #expect(HomeLiftFold.words(hidden: fold.hidden) == "2 more lifts")
    }

    @Test func twelveLiftsShowFiveAndSevenMore() {
        let fold = HomeLiftFold.fold(count: 12, open: false)
        #expect(fold.shown == 5 && fold.hidden == 7)
        #expect(HomeLiftFold.words(hidden: fold.hidden) == "7 more lifts")
        // Opened in place, all of them.
        let open = HomeLiftFold.fold(count: 12, open: true)
        #expect(open.shown == 12 && open.hidden == 0)
    }

    // MARK: The small iPhone

    @Test func theSmallPhoneHasRowsOf44AndNoCoachsLine() throws {
        #expect(HomeGrid.small.row == 44)
        #expect(HomeGrid.tall.row == 48)
        let day = try pushDay()
        let card = planned(day.workout, day.sets)
        #expect(card.hasCoach)
        #expect(!HomeCardRules.showsCoach(card, small: true))
    }

    // MARK: A day done

    @Test func aFinishedDayTicksEveryLiftAndSaysWhatARecordBeat() throws {
        let monday = at(7, 18), today = at(10, 9)
        let sets = PlateWall.flagged([
            logged("Bench Press", monday, 0, 160, 5), logged("Barbell Row", monday, 1, 150, 8),
            logged("Bench Press", today, 0, 165, 5), logged("Barbell Row", today, 1, 150, 8),
        ], lift: PlateWall.resolve)
        let plates = PlateWall.plates(from: sets, lift: PlateWall.resolve)
        let logs = [WorkoutLog(date: monday, volume: 100, records: []), WorkoutLog(date: today, volume: 100, records: [])]
        let c = context(workout([]), state: .trained(record: true), sets: sets, logs: logs, plates: plates)
        let card = HomeBuild.day(3, c, session: WorkoutSession())
        #expect(card.lifts.count == 2)
        #expect(card.liftsDone == 2)
        let bench = try #require(card.lifts.first)
        #expect(HomeRowWords.chip(bench) == .best)
        let plate = try #require(plates.first)
        #expect(!plate.before.isEmpty)
        #expect(HomeRowWords.second(bench) == "beat " + plate.before)
        #expect(HomeRowWords.chip(card.lifts[1]) == nil)
        #expect(HomeRowWords.second(card.lifts[1]) == "same")
        // The key stays the grey one, and the coach is quiet.
        if case .see = card.key {} else { Issue.record("A finished day's key isn't See workout") }
        #expect(!HomeCardRules.showsCoach(card, small: false))
    }

    // MARK: A rest day

    @Test func aRestDayListsTheNextWorkoutsFirstThree() throws {
        let day = try pushDay()
        let c = context(day.workout, state: .rest, sets: day.sets,
                        trainDays: [TrainDay(index: 4, kind: .planned(ahead: 0), isToday: false)])
        let card = HomeBuild.day(3, c, session: WorkoutSession())
        #expect(card.homeTitle == "Rest")
        #expect(card.homeMeta?.hasPrefix("Push tomorrow") == true)
        #expect(card.lifts.map(\.name) == ["Bench Press", "Lat Pulldown", "Barbell Row"])
        #expect(card.lifts.allSatisfy { $0.quiet && !$0.done })
        if case .anyway = card.key {} else { Issue.record("A rest day's key isn't Train anyway") }
        #expect(!HomeCardRules.showsCoach(card, small: false))
    }

    // MARK: Under way

    @Test func aWorkoutUnderWayKeepsItsSetAndListsItsLifts() throws {
        let persists = WorkoutSession.persists
        let handler = WorkoutControl.handler
        WorkoutSession.persists = false
        defer { WorkoutSession.persists = persists; WorkoutControl.handler = handler }
        let s = WorkoutSession()
        defer { s.reset() }
        let first = try #require(LiftKit.lift(named: "Bench Press"))
        let second = try #require(LiftKit.lift(named: "Barbell Row"))
        s.lifts = [first, second]
        s.reset()
        s.isActive = true
        s.pairs = [:]
        let open = SetEntry(weight: 150, reps: 8, prevWeight: 0, prevReps: 0)
        s.sets = [first.id: [entry(165, 5), entry(165, 5)], second.id: [entry(150, 8), open]]
        let card = HomeBuild.day(3, context(workout([]), state: .underWay), session: s)
        // Build 31's card: the set you're on over Resume.
        #expect(card.workingSet?.name == "Barbell Row")
        if case .resume = card.key {} else { Issue.record("The key under way isn't Resume") }
        // The rows inside Exercises: a tick on what's done, dots on the rest.
        #expect(card.lifts.map(\.name) == ["Bench Press", "Barbell Row"])
        #expect(card.lifts.map(\.done) == [true, false])
        #expect(card.lifts[0].dots.isEmpty)
        #expect(card.lifts[1].dots == [true, false])
        #expect(card.liftsDone == 1)
        #expect(HomeCardRules.overKey(card, .tall) == HomeGrid.tall.block)
    }

    // MARK: The height

    /// A longer name with its quiet line under it, or a caution of two
    /// lines: Start still ends over the nav, long day or short.
    @Test func startStaysOverTheNavUnderLongerWords() {
        for phone in HomeStart.phones {
            for lifts in [1, 6, 7, 12] {
                for end in [HomeStart.end(screen: phone.screen, lifts: lifts, under: true),
                            HomeStart.end(screen: phone.screen, lifts: lifts, coach: 2)] {
                    #expect(end <= HomeStart.navTop(page: phone.page), "\(phone.screen): Start ends at \(end) with \(lifts) lifts")
                }
            }
        }
    }

    @Test func aLongDayLeavesStartWhereSixLiftsPutIt() {
        for phone in HomeStart.phones {
            let six = HomeStart.end(screen: phone.screen, lifts: 6)
            #expect(HomeStart.end(screen: phone.screen, lifts: 12) == six)
            #expect(HomeStart.end(screen: phone.screen, lifts: 5) < six)
        }
    }
}
#endif
