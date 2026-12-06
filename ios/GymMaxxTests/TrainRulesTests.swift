#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Train's AD1 rules (design/bruut-ahead/train-tab.html): which days have
/// a card and in what order, what the slot holds for every card in every
/// state of today, the program tile for the waves, a block, a program that
/// runs on and your own plan, a trained day's lifts, and the finish time.
@MainActor
@Suite("Train: the day cards, the slot and the program tile")
struct TrainRulesTests {
    /// The waves' week: Mon, Wed, Fri and Sat.
    private let waves: [Character] = Array("S-B-DP-")
    /// The mockup's week: Mon, Wed, Fri and Sun.
    private let mwfs: [Character] = Array("A-A-A-A")

    private func indices(_ days: [TrainDay]) -> [Int] { days.map(\.index) }

    // MARK: The days

    @Test func theDaysAreTrainedThenTodayThenTheProgramsDaysToCome() {
        // Sunday, Mon, Wed and Fri trained, today to do.
        let days = TrainDays.make(trained: [0, 2, 4], plan: mwfs, today: 6, state: .toDo)
        #expect(indices(days) == [0, 2, 4, 6, 7, 9, 11, 13])
        #expect(days[3].isToday)
        #expect(days[3].kind == .today)
        #expect(days[0].kind == .trained)
    }

    @Test func aDayGoneByWithoutAWorkoutHasNoCard() {
        // Wednesday; Monday trained, Tuesday not.
        let days = TrainDays.make(trained: [0], plan: waves, today: 2, state: .toDo)
        #expect(!indices(days).contains(1))
        #expect(indices(days).first == 0)
    }

    @Test func daysToComeCountWorkoutsAfterTodaysWhileTodayIsToDo() {
        let days = TrainDays.make(trained: [], plan: mwfs, today: 0, state: .toDo)
        let ahead = days.compactMap(\.ahead)
        #expect(ahead == [1, 2, 3, 4, 5, 6, 7])
    }

    @Test func onceTodayIsDoneTheNextDayIsTheWorkoutStartOpens() {
        let days = TrainDays.make(trained: [0], plan: mwfs, today: 0, state: .done)
        #expect(days.first?.kind == .trained)
        #expect(days.first?.isToday == true)
        #expect(TrainDays.next(in: days)?.ahead == 0)
        #expect(TrainDays.next(in: days)?.index == 2)
    }

    @Test func aRestDayLeavesTheNextWorkoutForTheNextDay() {
        let days = TrainDays.make(trained: [0, 2, 4], plan: mwfs, today: 5, state: .rest)
        #expect(days.first(where: \.isToday)?.kind == .rest)
        #expect(TrainDays.next(in: days)?.index == 6)
        #expect(TrainDays.next(in: days)?.ahead == 0)
    }

    @Test func aWorkoutUnderWayIsTodaysCard() {
        let days = TrainDays.make(trained: [], plan: mwfs, today: 2, state: .underWay)
        #expect(days.first(where: \.isToday)?.kind == .today)
        #expect(TrainDays.next(in: days)?.ahead == 1)
    }

    @Test func noProgramMeansTrainedDaysAndToday() {
        let days = TrainDays.make(trained: [1, 3], plan: nil, today: 4, state: .toDo)
        #expect(indices(days) == [1, 3, 4])
        #expect(TrainDays.next(in: days) == nil)
    }

    @Test func nextWeekRunsToItsSunday() {
        let days = TrainDays.make(trained: [], plan: Array("AAAAAAA"), today: 6, state: .toDo)
        #expect(indices(days).last == 13)
        #expect(days.count == 8)
    }

    // MARK: The slot

    private func slot(view index: Int, today: TrainToday, days: [TrainDay]) -> TrainSlot {
        let view = days.first { $0.index == index }!
        return TrainSlot.pick(view: view, today: today, days: days)
    }

    @Test func todayToDoStartsOnlyOnTodaysCard() {
        let days = TrainDays.make(trained: [0, 2, 4], plan: mwfs, today: 6, state: .toDo)
        #expect(slot(view: 6, today: .toDo, days: days) == .start)
        #expect(slot(view: 4, today: .toDo, days: days) == .backToToday(todayIsRight: true))
        #expect(slot(view: 7, today: .toDo, days: days) == .backToToday(todayIsRight: false))
        #expect(slot(view: 13, today: .toDo, days: days) == .backToToday(todayIsRight: false))
    }

    @Test func aPastDayNeverStarts() {
        for state in [TrainToday.toDo, .underWay, .done, .rest] {
            let days = TrainDays.make(trained: [0, 2, 4], plan: mwfs, today: 6, state: state)
            let pick = slot(view: 2, today: state, days: days)
            #expect(!pick.starts)
        }
    }

    @Test func aDayToComeNeverStartsEarly() {
        for state in [TrainToday.toDo, .underWay, .done, .rest] {
            let days = TrainDays.make(trained: [0], plan: mwfs, today: 1, state: state)
            let pick = slot(view: 2, today: state, days: days)
            #expect(!pick.starts)
        }
    }

    @Test func underWayResumesOnTodayAndLeadsBackElsewhere() {
        let days = TrainDays.make(trained: [0], plan: mwfs, today: 2, state: .underWay)
        #expect(slot(view: 2, today: .underWay, days: days) == .resume)
        #expect(slot(view: 0, today: .underWay, days: days) == .backToToday(todayIsRight: true))
    }

    @Test func afterTrainingThereIsNoStartAnywhere() {
        let days = TrainDays.make(trained: [0, 2, 4, 6], plan: mwfs, today: 6, state: .done)
        for d in days {
            #expect(!slot(view: d.index, today: .done, days: days).starts)
        }
        #expect(slot(view: 6, today: .done, days: days) == .next(target: 7))
        #expect(slot(view: 4, today: .done, days: days) == .next(target: 7))
        // The next day itself: the strip has nowhere further to go.
        #expect(slot(view: 7, today: .done, days: days) == .next(target: nil))
    }

    @Test func aRestDayOffersTrainAnywayNeverTheWhiteButton() {
        let days = TrainDays.make(trained: [0, 2, 4], plan: mwfs, today: 5, state: .rest)
        #expect(slot(view: 5, today: .rest, days: days) == .trainAnyway)
        #expect(slot(view: 6, today: .rest, days: days) == .next(target: nil))
        #expect(slot(view: 0, today: .rest, days: days) == .next(target: 6))
    }

    @Test func doneWithNoProgramHasNoNextCard() {
        let days = TrainDays.make(trained: [3], plan: nil, today: 3, state: .done)
        #expect(slot(view: 3, today: .done, days: days) == .next(target: nil))
    }

    // MARK: The program tile

    @Test func theWavesBarsMarkTheWeek() {
        let bars = TrainTileRules.wavesBars(week: 2, weekDone: false)
        #expect(bars.map(\.state) == [.done, .done, .now, .toCome])
        #expect(bars.map(\.label) == ["WEEK 1", "WEEK 2", "WEEK 3", "LIGHTER"])
        #expect(TrainTileRules.wavesBars(week: 2, weekDone: true)[2].state == .done)
    }

    @Test func theHeavyWeekSaysWhatTheTopSetDoesToTheMax() {
        // A 405 deadlift max: the top set is 95% (385), 3 reps or more
        // raises it by 10 at the end of the wave.
        let line = TrainTileRules.wavesLine(week: 2, lift: "Deadlift", trainingMax: 405, lower: true,
                                            top: (weight: 385, reps: 1), eased: false, when: "today")
        #expect(line.string == "Hit 385 × 3+ today: deadlift max goes 405 → 415.")
        let bench = TrainTileRules.wavesLine(week: 2, lift: "Bench", trainingMax: 240, lower: false,
                                             top: (weight: 230, reps: 1), eased: false, when: "tomorrow")
        #expect(bench.string == "Hit 230 × 3+ tomorrow: bench max goes 240 → 245.")
    }

    @Test func anEasedTopSetNeverCountsAgainstTheMax() {
        let line = TrainTileRules.wavesLine(week: 2, lift: "Squat", trainingMax: 300, lower: true,
                                            top: (weight: 255, reps: 3), eased: true, when: "today")
        #expect(line.string.contains("won't count"))
    }

    @Test func theOtherWavesWeeks() {
        let early = TrainTileRules.wavesLine(week: 0, lift: "Press", trainingMax: 150, lower: false,
                                             top: (weight: 130, reps: 5), eased: false, when: "on Mon")
        #expect(early.string == "Top set on Mon: 130 × 5+ on a 150 press max.")
        let lighter = TrainTileRules.wavesLine(week: 3, lift: "Press", trainingMax: 150, lower: false,
                                               top: nil, eased: false, when: "today")
        #expect(lighter.string == "Lighter week. Maxes go up when it's done.")
    }

    @Test func aHeavyDaysResultSaysTheNewMax() {
        let up = ProgramMath.endWave(lift: "Deadlift", lower: true, tm: 405, topReps: 4)
        #expect(TrainTileRules.wavesResult(up, weekDone: true, week: 2).string == "Week 3 done. Deadlift max: 405 → 415 next wave.")
        let reset = ProgramMath.endWave(lift: "Press", lower: false, tm: 150, topReps: 1)
        #expect(TrainTileRules.wavesResult(reset, weekDone: false, week: 2).string.contains("resets to"))
    }

    @Test func aBlockShowsItsWeeksTheLastLighter() {
        let bars = TrainTileRules.blockBars(week: 1, weeks: 5, lighterLast: true)
        #expect(bars.count == 5)
        #expect(bars.map(\.state) == [.done, .now, .toCome, .toCome, .toCome])
        #expect(bars.last?.label == "LIGHTER")
    }

    @Test func aProgramThatRunsOnShowsThisWeeksDays() {
        // PPL, Mon to Sat; Mon and Tue trained, today Wednesday to do.
        let bars = TrainTileRules.dayBars(plan: Array("PPLPPL-"), trained: [0, 1], today: 2, todayDone: false)
        #expect(bars.map(\.label) == ["MON", "TUE", "WED", "THU", "FRI", "SAT"])
        #expect(bars.map(\.state) == [.done, .done, .now, .toCome, .toCome, .toCome])
        let after = TrainTileRules.dayBars(plan: Array("PPLPPL-"), trained: [0, 1, 2], today: 2, todayDone: true)
        #expect(after[3].state == .now)
    }

    @Test func yourOwnPlanCountsTheWeeksWorkouts() {
        let bars = TrainTileRules.targetBars(done: 2, target: 4)
        #expect(bars.map(\.state) == [.done, .done, .now, .toCome])
        #expect(TrainTileRules.planLine(done: 2, target: 4).string == "2 of 4 this week. Weights from your log.")
        // Past the target, each workout still gets its bar.
        #expect(TrainTileRules.targetBars(done: 5, target: 4).count == 5)
    }

    @Test func theNextLineFollowsToday() {
        let next = (name: "Legs", when: "on Mon")
        #expect(TrainTileRules.nextLine(today: .toDo, todayName: "Pull", next: next).string == "Pull today, then Legs on Mon.")
        #expect(TrainTileRules.nextLine(today: .done, todayName: "Pull", next: next).string == "Done today. Next: Legs on Mon.")
        #expect(TrainTileRules.nextLine(today: .rest, todayName: "Pull", next: nil).string == "Rest today.")
    }

    @Test func theRestDaySentenceSaysWhatClosesTheWeek() {
        let line = TrainTileRules.restLine(done: 3, target: 4, next: (name: "Pull", when: "tomorrow"))
        #expect(line.string == "3 of 4 this week. Pull tomorrow closes it.")
        let early = TrainTileRules.restLine(done: 1, target: 4, next: (name: "Pull", when: "on Wed"))
        #expect(early.string == "1 of 4 this week. Next: Pull on Wed.")
    }

    @Test func whenADayIsSaid() {
        #expect(TrainTileRules.when(dayIndex: 6, today: 6) == "today")
        #expect(TrainTileRules.when(dayIndex: 7, today: 6) == "tomorrow")
        #expect(TrainTileRules.when(dayIndex: 9, today: 6) == "on Wed")
    }

    // MARK: The cards' words

    @Test func aPlannedLiftsScheme() {
        #expect(TrainCardWords.scheme(reps: [8, 8, 8, 8], allOut: false) == "4 × 8")
        #expect(TrainCardWords.scheme(reps: [5, 3, 1], allOut: true) == "3 sets · top set 1+")
        #expect(TrainCardWords.scheme(reps: [5, 5, 5], allOut: true) == "3 sets · top set 5+")
    }

    @Test func theEyebrow() {
        #expect(TrainCardWords.eyebrow(weekday: 6, day: 6, tail: "Today") == "Sun 6 · Today")
        #expect(TrainCardWords.eyebrow(weekday: 0, day: 7, tail: nil) == "Mon 7")
    }

    @Test func aTrainedDayShowsWhatWasLifted() {
        let date = TestDay.three
        func logged(_ lift: String, _ i: Int, _ w: Int, _ r: Int, record: Bool = false, drop: Int? = nil) -> LoggedSet {
            LoggedSet(lift: lift, date: date, position: i, weight: w, reps: r, repsRight: nil, rpe: nil, record: record, dropOf: drop)
        }
        let sets = [logged("Deadlift", 0, 345, 5), logged("Deadlift", 1, 365, 3), logged("Deadlift", 2, 385, 5),
                    logged("Barbell Row", 3, 155, 8), logged("Barbell Row", 4, 160, 8, record: true),
                    logged("Barbell Row", 0, 135, 10, drop: 4),
                    logged("Lat Pulldown", 5, 140, 10), logged("Lat Pulldown", 6, 140, 10)]
        let lifts = TrainDoneLift.lifts(sets)
        #expect(lifts.map(\.name) == ["Deadlift", "Barbell Row", "Lat Pulldown"])
        #expect(lifts[0].scheme == "3 sets · top set")
        #expect(lifts[0].value == "385")
        #expect(lifts[0].tail(pair: false) == "× 5")
        #expect(lifts[1].record)
        #expect(lifts[1].value == "160")
        // The drop set isn't a working set.
        #expect(lifts[1].sets == 2)
        #expect(lifts[2].scheme == "2 × 10")
        #expect(lifts[2].tail(pair: true) == "× 10 ea")
    }

    @Test func aBodyWeightLiftShowsItsReps() {
        let s = LoggedSet(lift: "Pull-up", date: TestDay.three, position: 0, weight: 0, reps: 9, repsRight: nil, rpe: nil, record: false)
        let lift = TrainDoneLift.lifts([s])[0]
        #expect(lift.value == "9")
        #expect(lift.tail(pair: false) == "reps")
    }

    // MARK: Fitting the rows

    @Test func rowsTightenThenTheLastSaysMore() {
        let roomy = TrainRowFit.fit(available: 230, count: 5, natural: 44)
        #expect(roomy.shown == 5)
        #expect(roomy.height == 44)
        #expect(roomy.more == 0)
        let tight = TrainRowFit.fit(available: 180, count: 5, natural: 44)
        #expect(tight.shown == 5)
        #expect(tight.height == 36)
        let full = TrainRowFit.fit(available: 150, count: 6, natural: 44)
        #expect(full.shown == 3)
        #expect(full.more == 3)
    }

    // MARK: Finish time and the waves ahead

    @Test func doneByIsNowPlusTheMinutes() {
        let now = TestDay.three
        #expect(TrainFinish.doneBy(now: now, minutes: 49) == now.addingTimeInterval(49 * 60))
        #expect(TrainFinish.doneBy(now: now, minutes: -3) == now)
    }

    @Test func theWavesComeRoundFourDaysAWeek() {
        let next = TodayWorkout.wavesAhead(week: 2, day: 1, by: 1)
        #expect(next.week == 2)
        #expect(next.day == 2)
        let newWeek = TodayWorkout.wavesAhead(week: 2, day: 3, by: 1)
        #expect(newWeek.week == 3)
        #expect(newWeek.day == 0)
        let newWave = TodayWorkout.wavesAhead(week: 3, day: 2, by: 3)
        #expect(newWave.week == 0)
        #expect(newWave.day == 1)
    }

    @Test func homeStatesBecomeTrainStates() {
        #expect(TrainToday.from(.plan(deload: false)) == .toDo)
        #expect(TrainToday.from(.comeback) == .toDo)
        #expect(TrainToday.from(.dayOne) == .toDo)
        #expect(TrainToday.from(.underWay) == .underWay)
        #expect(TrainToday.from(.trained(record: true)) == .done)
        #expect(TrainToday.from(.rest) == .rest)
    }
}
#endif
