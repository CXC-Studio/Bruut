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
    @Test func equalRepsWithBackOffsDescribeOneTopSet() {
        #expect(TrainCardWords.scheme(reps: [10, 10, 10], allOut: false, topReps: 10, weights: [185, 155, 155]) == "3 sets · top set 10")
        #expect(TrainCardWords.scheme(reps: [10, 10, 10], allOut: false, topReps: 10, weights: [185, 185, 185]) == "3 × 10")
    }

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
        #expect(line.string.contains("won’t count"))
        for week in 0...2 {
            let temporary = TrainTileRules.wavesLine(week: week, lift: "Bench", trainingMax: 200, lower: false,
                                                     top: (weight: 155, reps: 5), eased: true, when: "today")
            #expect(!temporary.string.contains("+"))
            #expect(temporary.string.contains("max holds"))
        }
    }

    @Test func theOtherWavesWeeks() {
        let early = TrainTileRules.wavesLine(week: 0, lift: "Press", trainingMax: 150, lower: false,
                                             top: (weight: 130, reps: 5), eased: false, when: "on Mon")
        #expect(early.string == "Top set on Mon: 130 × 5+ on a 150 press max.")
        let lighter = TrainTileRules.wavesLine(week: 3, lift: "Press", trainingMax: 150, lower: false,
                                               top: nil, eased: false, when: "today")
        #expect(lighter.string == "Lighter week. Only completed test days can raise a max.")
    }

    @Test func aHeavyDaysResultSaysTheNewMax() {
        let up = ProgramMath.endWave(lift: "Deadlift", lower: true, tm: 405, topReps: 4)
        #expect(TrainTileRules.wavesResult(up, weekDone: true, week: 2).string == "Week 3 done. Deadlift max: 405 → 415 next wave.")
        let reset = ProgramMath.endWave(lift: "Press", lower: false, tm: 150, topReps: 1)
        #expect(TrainTileRules.wavesResult(reset, weekDone: false, week: 2).string.contains("max holds"))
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
        #expect(lifts[2].tail(pair: true) == "× 10 each hand")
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

    @Test func aShortDayOnATallCardGrowsItsRowsNotAHole() {
        // Train's pager lets rows grow up to 58; the Calendar doesn't.
        let short = TrainRowFit.fit(available: 222, count: 4, natural: 44, most: 58)
        #expect(short.shown == 4)
        #expect(short.height == 55.5)
        let three = TrainRowFit.fit(available: 222, count: 3, natural: 44, most: 58)
        #expect(three.height == 58)
        let long = TrainRowFit.fit(available: 222, count: 6, natural: 44, most: 58)
        #expect(long.height == 37)
        #expect(TrainRowFit.fit(available: 222, count: 4, natural: 44).height == 44)
    }

    /// Finding 12: a two-lift day's rows grow to 84 with each set shown,
    /// instead of 58 between a band above and below them; a tight card tries
    /// 32 pt rows before dropping any, and the rows left after "+ n more"
    /// share its room.
    @Test func shortDaysFillTheCardAndTightDaysKeepTheirRows() {
        let most = TrainRowFit.most(count: 2, natural: 44, available: 242)
        #expect(most == TrainLook.rowTall)
        let two = TrainRowFit.fit(available: 242, count: 2, natural: 44, most: most)
        #expect(two.shown == 2)
        #expect(two.height == 84)
        #expect(two.height >= TrainLook.rowSets)
        // Three lifts share what's there, up to 84 each.
        #expect(TrainRowFit.fit(available: 222, count: 3, natural: 44,
                                most: TrainRowFit.most(count: 3, natural: 44, available: 222)).height == 74)
        // A long day keeps the old growth.
        #expect(TrainRowFit.most(count: 5, natural: 44, available: 242) == 58)
        // Five lifts in 162: 32 each, none dropped.
        let tight = TrainRowFit.fit(available: 162, count: 5, natural: 44)
        #expect(tight.shown == 5)
        #expect(tight.more == 0)
        #expect(tight.height == 32.4)
        // The SE's plan card (154 for five): three rows share what "+ 2
        // more" leaves, tall enough for their schemes again.
        let se = TrainRowFit.fit(available: 154, count: 5, natural: 44)
        #expect(se.shown == 3)
        #expect(se.more == 2)
        #expect(se.height == 40)
        #expect(CGFloat(se.shown) * se.height + TrainLook.rowMin <= 154)
    }

    @Test func aClimbingLiftShowsEachSet() {
        let waves = TrainCardWords.sets([(weight: 160, reps: 5, allOut: false), (weight: 185, reps: 5, allOut: false),
                                         (weight: 235, reps: 1, allOut: true)])
        #expect(waves == "160 × 5 · 185 × 5 · 235 × 1+")
        // Five sets of ten at one weight: the row's weight already says it.
        #expect(TrainCardWords.sets(Array(repeating: (weight: 125, reps: 10, allOut: false), count: 5)) == nil)
        #expect(TrainCardWords.sets([(weight: 0, reps: 8, allOut: false), (weight: 0, reps: 8, allOut: false)]) == nil)
    }

    // MARK: The program page's week

    @Test func theProgramsWeekIsTheLogThenTodayThenTheDaysToCome() {
        // The mockup's Sunday on the waves' days as the walk plans them
        // (Mon, Wed, Fri, Sun): Mon, Wed and Fri trained, today to do.
        let trained: [Int: ProgramWeekRows.Day] = [
            0: .init(name: "Push", top: "Bench Press · top 220 × 3"),
            2: .init(name: "Squat", top: "Back Squat · top 300 × 3"),
            4: .init(name: "Upper", top: nil),
        ]
        var asked: [Int] = []
        let rows = ProgramWeekRows.make(plan: Array("x-x-x-x"), trained: trained, today: 6, state: .toDo,
                                        todayWorkout: .init(name: "Pull", top: "Deadlift · top 385 × 3+"),
                                        ahead: { k in asked.append(k); return nil })
        #expect(rows.map(\.caps) == ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"])
        #expect(rows.map(\.kind) == [.trained, .rest, .trained, .rest, .trained, .rest, .today])
        #expect(rows[0].name == "Push")
        #expect(rows[1].quiet)
        #expect(rows[6].isToday)
        #expect(rows[6].top == "Deadlift · top 385 × 3+")
        #expect(asked.isEmpty)
    }

    @Test func daysToComeAreCountedAsTrainsCardsCountThem() {
        // Wednesday on Mon, Wed, Fri, Sat; Monday trained, today to do:
        // Friday is one after today's workout, Saturday two.
        var asked: [Int] = []
        let rows = ProgramWeekRows.make(plan: Array("S-B-DP-"), trained: [0: .init(name: "Squat", top: nil)], today: 2,
                                        state: .toDo, todayWorkout: .init(name: "Bench", top: nil),
                                        ahead: { k in asked.append(k); return .init(name: "Day \(k)", top: nil) })
        #expect(asked == [1, 2])
        #expect(rows[4].kind == .toCome)
        #expect(rows[4].name == "Day 1")
        #expect(rows[5].name == "Day 2")
        #expect(rows[6].kind == .rest)
        // Today done: the next workout is the one Start opens (0 on).
        asked = []
        _ = ProgramWeekRows.make(plan: Array("S-B-DP-"), trained: [2: .init(name: "Bench", top: nil)], today: 2,
                                 state: .done, todayWorkout: nil, ahead: { k in asked.append(k); return nil })
        #expect(asked == [0, 1])
    }

    @Test func aProgramDayGoneByWithNothingLoggedSaysSo() {
        let rows = ProgramWeekRows.make(plan: Array("S-B-DP-"), trained: [:], today: 2, state: .rest,
                                        todayWorkout: nil, ahead: { _ in nil })
        #expect(rows[0].kind == .notTrained)
        #expect(rows[0].quiet)
        #expect(rows[1].kind == .rest)
        #expect(rows[2].kind == .rest)
        #expect(rows[2].isToday)
    }

    @Test func aDaysTopSetReadsLikeTheMockup() {
        #expect(ProgramWeekRows.top(lift: "Bench Press", weight: 220, reps: 3, allOut: true, pair: false)
                == "Bench Press · top 220 × 3+")
        #expect(ProgramWeekRows.top(lift: "DB Press", weight: 65, reps: 10, allOut: false, pair: true)
                == "DB Press · top 65 × 10 each hand")
        #expect(ProgramWeekRows.top(lift: "Pull-Up", weight: 0, reps: 8, allOut: false, pair: false) == "Pull-Up · 8 reps")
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
