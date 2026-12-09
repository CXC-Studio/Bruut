#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The program engine: every program's first workout is real, the weeks
/// count and wrap, switching programs never touches the log, the dumbbell
/// programs keep to dumbbells, body weight and a bench, and the
/// progression rules do their sums.
@MainActor
@Suite("Program engine", .serialized)
struct ProgramEngineTests {
    private let kits: [ProgramKit] = [.gym, .dumbbellsOnly, .dumbbellsAndBench]
    private let dumbbellIDs: [String] = ["dbFull", "dbUL", "dbPPL"]

    /// Pairs 10 to 60 every 5, then 70 and 80: a gap at the top, like a real rack.
    private let rack = DumbbellRack(slots: [100, 150, 200, 250, 300, 350, 400, 450, 500, 550, 600, 700, 800])

    private func program(_ id: String) throws -> TrainingProgram {
        try #require(TrainingProgram.all.first { $0.id == id })
    }

    private func plan(_ id: String) throws -> ProgramPlan {
        try #require(ProgramCatalog.plan(id))
    }

    private func inputs(_ kit: ProgramKit, readiness: ProgramMath.Readiness = .green) -> ProgramEngine.Inputs {
        ProgramEngine.Inputs(kit: kit, readiness: readiness, estimate: { _ in nil }, rack: rack,
                             stack: { $0 == .machine ? 10 : 5 })
    }

    private func fresh(_ p: TrainingProgram, perWeek: Int? = nil, done: Int = 0) -> ProgramProgress {
        var run = ProgramProgress(program: p.id, perWeek: perWeek ?? p.days.lowerBound, started: TestDay.one)
        run.done = done
        return run
    }

    // MARK: Every program

    @Test func everyProgramButTheWavesHasDays() {
        for p in TrainingProgram.all {
            if p.kind == .waves {
                #expect(ProgramCatalog.plan(p.id) == nil)
            } else {
                #expect(ProgramCatalog.plan(p.id) != nil, "\(p.name) has no days")
            }
        }
    }

    @Test func everyDayHasARealNameAndLibraryLifts() throws {
        for (id, plan) in ProgramCatalog.plans {
            let names: [String] = plan.days.map(\.name)
            #expect(Set(names).count == names.count, "\(id) repeats a day name")
            for day in plan.days {
                #expect(!day.name.trimmingCharacters(in: .whitespaces).isEmpty)
                #expect(!day.slots.isEmpty)
                for slot in day.slots {
                    #expect(ExerciseLibrary.named(slot.lift) != nil, "\(slot.lift) isn't in the library")
                    if let alt = slot.alt { #expect(ExerciseLibrary.named(alt) != nil, "\(alt) isn't in the library") }
                    if case .ladder(let of, _) = slot.scheme { #expect(ExerciseLibrary.named(of) != nil) }
                    #expect(slot.sets > 0)
                    #expect(slot.rest > 0)
                    if case .range(let low, let high) = slot.scheme { #expect((low > 0) && (low <= high)) }
                }
            }
        }
    }

    /// Every program's first workout, and each of its days, on every kit
    /// it fits: library lifts the kit allows, sets with reps, weights the
    /// kit can make.
    @Test func everyProgramResolvesAValidFirstWorkout() throws {
        for p in TrainingProgram.all where p.kind != .waves {
            let plan = try self.plan(p.id)
            for kit in kits where kit.fits(p) {
                for perWeek in [p.days.lowerBound, p.days.upperBound] {
                    let count = plan.rotation(perWeek: perWeek).count
                    for done in 0..<count {
                        let day = try #require(ProgramEngine.day(plan, run: fresh(p, perWeek: perWeek, done: done),
                                                                 inputs: inputs(kit)))
                        #expect(!day.name.isEmpty)
                        #expect(day.cursor.day == done)
                        #expect(day.items.count >= 3, "\(p.name) · \(day.name) has \(day.items.count) lifts")
                        #expect(day.open.slots.count == day.items.count)
                        #expect(Set(day.items.map(\.lift.id)).count == day.items.count)
                        for item in day.items {
                            let e = try #require(ExerciseLibrary.named(item.lift.name))
                            #expect(kit.allows(e), "\(e.name) on \(p.name)")
                            #expect(!item.sets.isEmpty)
                            #expect(item.sets.allSatisfy { $0.reps > 0 })
                            switch e.equipment {
                            case .bodyweight:
                                #expect(item.sets.allSatisfy { $0.weight == 0 })
                            case .dumbbell:
                                #expect(item.sets.allSatisfy { rack.owns($0.weight) }, "\(e.name) off the rack")
                            default:
                                #expect(item.sets.allSatisfy { $0.weight > 0 }, "\(e.name) has no weight")
                            }
                        }
                    }
                }
            }
        }
    }

    @Test func theWavesStillResolveTheirOwnWay() throws {
        let waves = try program("waves")
        let wave = TodayWorkout.Wave(week: 0, day: 0, trainingMax: 300, readiness: .green, comeback: 0)
        let t = TodayWorkout.resolve(program: waves, kitFits: true, wave: wave, base: { TodayWorkout.baseLift($0) },
                                     planName: "Push Day", plan: [])
        #expect(t.isWaves)
        #expect(!t.ownDays)
        #expect(t.name == "Squat day")
        #expect(t.weekText == "Week 1 of 4")
        #expect(t.open == nil)
    }

    @Test func aProgramDayCarriesItsDayNameAndSupersets() throws {
        let p = try program("dbFull")
        let t = TodayWorkout.resolve(program: p, kitFits: true,
                                     wave: TodayWorkout.Wave(week: 0, day: 0, trainingMax: 0, readiness: .green, comeback: 0),
                                     base: { TodayWorkout.baseLift($0) }, planName: "Push Day", plan: [],
                                     days: { ProgramEngine.day(ProgramCatalog.plan($0.id)!, run: fresh($0),
                                                               inputs: inputs(.dumbbellsOnly)) })
        #expect(t.ownDays)
        #expect(t.editable)
        #expect(t.name == "Full body · A")
        #expect(t.program == "Dumbbell Full Body")
        #expect(t.weekText == "Week 1")
        #expect(t.weeks == nil)
        // Lateral raise and curl, back to back.
        let ids: [String] = t.items.map(\.lift.id)
        let lateral = try #require(ids.first { $0.hasPrefix("db-lateral") })
        let curl = try #require(ids.first { $0.hasPrefix("db-curl") })
        #expect(t.pairs[lateral] == curl)
        #expect(t.pairRest[lateral] == 60)
    }

    // MARK: Weeks

    @Test func aBlockWrapsIntoTheNextBlock() {
        let last = ProgramCursor(done: 19, perWeek: 4, dayCount: 4, weeks: 5)
        #expect(last.day == 3)
        #expect(last.week == 4)
        #expect(last.cycle == 1)
        #expect(last.weekText == "Week 5 of 5")
        let next = ProgramCursor(done: 20, perWeek: 4, dayCount: 4, weeks: 5)
        #expect(next.day == 0)
        #expect(next.week == 0)
        #expect(next.cycle == 2)
        #expect(next.totalWeek == 5)
        #expect(next.weekText == "Week 1 of 5")
    }

    @Test func aProgramWithNoLengthJustCountsWeeks() {
        let c = ProgramCursor(done: 7, perWeek: 3, dayCount: 3, weeks: nil)
        #expect(c.day == 1)
        #expect(c.week == 2)
        #expect(c.weeks == nil)
        #expect(c.cycle == 1)
        #expect(c.weekText == "Week 3")
        // Six days a week of a six-day rotation: a new week each time round.
        let ppl = ProgramCursor(done: 6, perWeek: 6, dayCount: 6, weeks: nil)
        #expect(ppl.day == 0)
        #expect(ppl.week == 1)
    }

    @Test func aShorterWeekTrimsTheRotation() throws {
        let meso = try plan("meso")
        #expect(meso.rotation(perWeek: 4).map(\.name) == ["Upper · A", "Lower · A", "Upper · B", "Lower · B"])
        #expect(meso.rotation(perWeek: 5).count == 5)
        let ppl = try plan("ppl")
        #expect(ppl.rotation(perWeek: 3).count == 6)
    }

    @Test func theBlockClimbsThenGoesLight() throws {
        let p = try program("meso")
        let plan = try self.plan(p.id)
        let first = try #require(ProgramEngine.day(plan, run: fresh(p, perWeek: 4, done: 0), inputs: inputs(.gym)))
        #expect(first.items.first?.sets.count == 2)
        #expect(first.note == "Leave 4 reps in the tank")
        #expect(!first.deload)
        let hard = try #require(ProgramEngine.day(plan, run: fresh(p, perWeek: 4, done: 12), inputs: inputs(.gym)))
        #expect(hard.cursor.week == 3)
        #expect(hard.items.first?.sets.count == 4)
        #expect(hard.note == "Leave 1 rep in the tank")
        let light = try #require(ProgramEngine.day(plan, run: fresh(p, perWeek: 4, done: 16), inputs: inputs(.gym)))
        #expect(light.deload)
        #expect(light.items.first?.sets.count == 2)
        #expect(light.note == "Lighter week, easy sets")
        let allEased: Bool = light.open.slots.allSatisfy { $0.eased }
        #expect(allEased)
        #expect(ProgramEngine.blockSets(5, week: 2, deload: false) == 8)
    }

    @Test func finishingMovesTheRunAndTheStatusSaysWhere() throws {
        try withProgramRun { _ in
            let meso = try program("meso")
            ProgramRun.start(meso, perWeek: 4, now: TestDay.one)
            #expect(ProgramRun.status(meso) == "Week 1 of 5 · next: Upper · A")
            let moved = ProgramRun.finish(meso, done: [:])
            #expect(moved)
            #expect(ProgramRun.status(meso) == "Week 1 of 5 · next: Lower · A")
            for _ in 0..<19 { ProgramRun.finish(meso, done: [:]) }
            let run = try #require(ProgramRun.saved)
            #expect(run.done == 20)
            #expect(ProgramRun.status(meso) == "Block 2 · week 1 of 5 · next: Upper · A")

            let ppl = try program("ppl")
            ProgramRun.start(ppl)
            #expect(ProgramRun.status(ppl) == "Week 1, no fixed length · next: Push · bench")

            let waves = try program("waves")
            let wavesMoved = ProgramRun.finish(waves, done: [:])
            let noneMoved = ProgramRun.finish(nil, done: [:])
            #expect(!wavesMoved)
            #expect(!noneMoved)
            // The waves never touched the run.
            #expect(ProgramRun.saved?.program == "ppl")
            #expect(ProgramRun.saved?.done == 0)
        }
    }

    // MARK: Switching

    @Test func switchingProgramsLeavesTheLogAlone() throws {
        try withLiftHistory { _ in
            try withTrainingLog { _ in
                try withProgramRun { _ in
                    LiftHistory.add([logged("Goblet Squat", TestDay.one, 0, 40, 10),
                                     logged("Goblet Squat", TestDay.one, 1, 40, 9)])
                    TrainingLog.add(WorkoutLog(date: TestDay.one, volume: 780, records: [], sleep: nil, topSet: nil))
                    let sets: [LoggedSet] = LiftHistory.all
                    let logs: [WorkoutLog] = TrainingLog.logs
                    let plan: Data? = UserDefaults.standard.data(forKey: TodayPlan.key)
                    #expect(sets.count == 2)
                    #expect(logs.count == 1)

                    let full = try program("dbFull")
                    ProgramRun.start(full)
                    let fullPlan = try self.plan(full.id)
                    let day = try #require(ProgramEngine.day(fullPlan, run: ProgramRun.run(for: full),
                                                             inputs: inputs(.dumbbellsOnly)))
                    ProgramRun.open(full, day: day.open)
                    let done: [DoneSet] = [DoneSet(position: 0, weight: 40, reps: 12), DoneSet(position: 1, weight: 40, reps: 12),
                                           DoneSet(position: 2, weight: 40, reps: 12)]
                    ProgramRun.finish(full, done: [0: done])
                    let before = try #require(ProgramRun.saved)
                    #expect(before.done == 1)
                    #expect(!before.memory.isEmpty)

                    let upper = try program("dbUL")
                    ProgramRun.start(upper)
                    let after = try #require(ProgramRun.saved)
                    #expect(after.program == "dbUL")
                    #expect(after.done == 0)
                    #expect(after.memory.isEmpty)
                    #expect(after.edits.isEmpty)
                    #expect(after.open == nil)

                    let setsAfter: [LoggedSet] = LiftHistory.all
                    let logsAfter: [WorkoutLog] = TrainingLog.logs
                    let planAfter: Data? = UserDefaults.standard.data(forKey: TodayPlan.key)
                    #expect(setsAfter == sets)
                    #expect(logsAfter == logs)
                    #expect(planAfter == plan)
                }
            }
        }
    }

    // MARK: Resume and restart

    @Test func choosingAProgramAgainResumesWhereYouLeftOff() throws {
        try withProgramRun { _ in
            let meso = try program("meso")
            let ppl = try program("ppl")
            let never = try program("dbFull")

            ProgramRun.choose(meso, perWeek: 4, now: TestDay.one)
            let first = try #require(ProgramRun.saved)
            #expect(first.program == "meso")
            #expect(first.done == 0)
            let movedBefore: Bool = ProgramRun.hasProgress(meso)
            #expect(!movedBefore)

            for _ in 0..<3 { ProgramRun.finish(meso, done: [:]) }
            let mesoStatus = ProgramRun.status(meso)
            let moved: Bool = ProgramRun.hasProgress(meso)
            #expect(moved)

            // Switching away shelves the run; a new program starts at day 1.
            ProgramRun.choose(ppl)
            let onPPL = try #require(ProgramRun.saved)
            #expect(onPPL.program == "ppl")
            #expect(onPPL.done == 0)
            let shelvedMeso: Int? = ProgramRun.shelf["meso"]?.done
            #expect(shelvedMeso == 3)
            // The shelved program still says where it was.
            let shelvedStatus = ProgramRun.status(meso)
            #expect(shelvedStatus == mesoStatus)
            ProgramRun.finish(ppl, done: [:])

            // Choosing it again picks up where it left off.
            ProgramRun.choose(meso)
            let back = try #require(ProgramRun.saved)
            #expect(back.program == "meso")
            #expect(back.done == 3)
            #expect(back.perWeek == 4)
            #expect(back.started == TestDay.one)
            let backStatus = ProgramRun.status(meso)
            #expect(backStatus == mesoStatus)
            let shelf: [String: ProgramProgress] = ProgramRun.shelf
            #expect(shelf["meso"] == nil)
            #expect(shelf["ppl"]?.done == 1)

            // Choosing the program you're on changes nothing.
            ProgramRun.choose(meso)
            let same: Int? = ProgramRun.saved?.done
            #expect(same == 3)

            let neverMoved: Bool = ProgramRun.hasProgress(never)
            #expect(!neverMoved)
            let resume = Voice.programResume(status: "Week 1 of 5 · next: Upper · B", current: "PPL")
            #expect(resume == "Picks up where you left off: week 1 of 5 · next: Upper · B. Replaces PPL from your next workout. Your log stays as it is.")
        }
    }

    @Test func restartFromDayOneResetsTheRunAndLeavesTheLogAlone() throws {
        try withLiftHistory { _ in
            try withTrainingLog { _ in
                try withProgramRun { _ in
                    LiftHistory.add([logged("Goblet Squat", TestDay.one, 0, 40, 10)])
                    TrainingLog.add(WorkoutLog(date: TestDay.one, volume: 400, records: [], sleep: nil, topSet: nil))
                    let sets: [LoggedSet] = LiftHistory.all
                    let logs: [WorkoutLog] = TrainingLog.logs

                    let full = try program("dbFull")
                    ProgramRun.choose(full, perWeek: 3, now: TestDay.one)
                    let fullPlan = try plan(full.id)
                    let day = try #require(ProgramEngine.day(fullPlan, run: ProgramRun.run(for: full),
                                                             inputs: inputs(.dumbbellsOnly)))
                    ProgramRun.open(full, day: day.open)
                    let done: [DoneSet] = [DoneSet(position: 0, weight: 40, reps: 12), DoneSet(position: 1, weight: 40, reps: 12),
                                           DoneSet(position: 2, weight: 40, reps: 12)]
                    ProgramRun.finish(full, done: [0: done])
                    ProgramRun.finish(full, done: [:])
                    let before = try #require(ProgramRun.saved)
                    #expect(before.done == 2)
                    #expect(!before.memory.isEmpty)

                    // The program you're on: back to day 1, still yours.
                    ProgramRun.restart(full, now: TestDay.one)
                    let after = try #require(ProgramRun.saved)
                    #expect(after.program == "dbFull")
                    #expect(after.done == 0)
                    #expect(after.perWeek == 3)
                    #expect(after.memory.isEmpty)
                    #expect(after.edits.isEmpty)
                    #expect(after.open == nil)
                    let movedAfter: Bool = ProgramRun.hasProgress(full)
                    #expect(!movedAfter)

                    // A shelved program: restarting it drops its run and
                    // leaves the one you're on alone.
                    ProgramRun.finish(full, done: [:])
                    let upper = try program("dbUL")
                    ProgramRun.choose(upper)
                    ProgramRun.finish(upper, done: [:])
                    let shelvedBefore: Int? = ProgramRun.shelf["dbFull"]?.done
                    #expect(shelvedBefore == 1)
                    ProgramRun.restart(full)
                    let shelvedAfter: ProgramProgress? = ProgramRun.shelf["dbFull"]
                    #expect(shelvedAfter == nil)
                    let current = try #require(ProgramRun.saved)
                    #expect(current.program == "dbUL")
                    #expect(current.done == 1)
                    ProgramRun.choose(full)
                    let restarted: Int? = ProgramRun.saved?.done
                    #expect(restarted == 0)

                    let setsAfter: [LoggedSet] = LiftHistory.all
                    let logsAfter: [WorkoutLog] = TrainingLog.logs
                    #expect(setsAfter == sets)
                    #expect(logsAfter == logs)
                }
            }
        }
    }

    @Test func theWavesKeepTheirPlaceUntilRestarted() {
        withProgramState { _ in
            let fresh: Bool = ProgramState.hasProgress
            #expect(!fresh)
            for _ in 0..<5 { ProgramState.advance() }
            let day = ProgramState.day
            let week = ProgramState.week
            #expect(day == 1)
            #expect(week == 1)
            let moved: Bool = ProgramState.hasProgress
            #expect(moved)

            ProgramState.restart()
            let dayAfter = ProgramState.day
            let weekAfter = ProgramState.week
            let waveAfter = ProgramState.wave
            #expect(dayAfter == 0)
            #expect(weekAfter == 0)
            #expect(waveAfter == 1)
            let movedAfter: Bool = ProgramState.hasProgress
            #expect(!movedAfter)
        }
    }

    // MARK: The waves' heavy week: one rule

    @Test func theHeavyWeekAsksForThreeOrMore() {
        let top = ProgramMath.waveWeek(2).last
        #expect(top?.percent == 95)
        #expect(top?.reps == 3)
        #expect(top?.allOut == true)
        // Under 3 resets, 3 or more raises: the same 3 the day asks for.
        #expect(ProgramMath.endWave(lift: "Bench", lower: false, tm: 200, topReps: 3).reset == false)
        #expect(ProgramMath.endWave(lift: "Bench", lower: false, tm: 200, topReps: 2).reset)
    }

    @Test func onlyTheHeavyDaysSetAsWrittenCounts() {
        // 95% of 300 is 285.
        let asWritten: [(weight: Int, reps: Int)] = [(weight: 225, reps: 5), (weight: 255, reps: 3), (weight: 285, reps: 4)]
        #expect(ProgramMath.waveTest(sets: asWritten, tm: 300, eased: false) == 4)
        // Five pounds of grace, no more: a lighter set proves nothing.
        #expect(ProgramMath.waveTest(sets: [(weight: 280, reps: 2)], tm: 300, eased: false) == 2)
        #expect(ProgramMath.waveTest(sets: [(weight: 275, reps: 6)], tm: 300, eased: false) == nil)
        // A day readiness or Welcome back lightened never counts, either way.
        #expect(ProgramMath.waveTest(sets: [(weight: 285, reps: 1)], tm: 300, eased: true) == nil)
        #expect(ProgramMath.waveTest(sets: [], tm: 300, eased: false) == nil)
    }

    /// The wave's end reads only the tests kept on its heavy days; a lift
    /// with none (not trained that day, lightened, or another wave's) keeps
    /// its max instead of going up unearned.
    @Test func aWaveEndsOnTheTestsItKept() {
        withProgramState { _ in
            ProgramState.recordTest(.squat, reps: 5, wave: 2)
            ProgramState.recordTest(.press, reps: 2, wave: 2)
            #expect(ProgramState.test(.squat, wave: 2) == 5)
            #expect(ProgramState.test(.squat, wave: 1) == nil)
            #expect(ProgramState.test(.bench, wave: 2) == nil)
            let results = WaveDoneCard.counted(wave: 2)
            #expect(results.map(\.lift) == ["Squat", "Press"])
            #expect(results.first { $0.lift == "Squat" }?.reset == false)
            #expect(results.first { $0.lift == "Press" }?.reset == true)
            #expect(WaveDoneCard.counted(wave: 3).isEmpty)
            // Restarting the waves drops the old run's tests.
            ProgramState.restart()
            #expect(ProgramState.test(.squat, wave: 2) == nil)
        }
    }

    @Test func finishingTheHeavyDayKeepsItsTestOnlyWhenItRanAsWritten() {
        withLiftHistory { _ in
            withProgramState { d in
                // Wave 1, the heavy week, bench day.
                d.set(2, forKey: "waveWeek")
                d.set(1, forKey: "waveDay")
                d.set(1, forKey: "waveNumber")
                let top = ProgramMath.round(Double(MainLift.bench.trainingMax) * 0.95)
                ProgramState.finishDay(sets: [(weight: top, reps: 4)])
                #expect(ProgramState.test(.bench, wave: 1) == 4)
                // The same day lightened by readiness: nothing new is kept,
                // and the flag is used up.
                d.set(true, forKey: ProgramState.easedKey)
                ProgramState.finishDay(sets: [(weight: top, reps: 1)])
                #expect(ProgramState.test(.bench, wave: 1) == 4)
                #expect(d.object(forKey: ProgramState.easedKey) == nil)
                // Another week of the wave is never a test.
                d.set(0, forKey: "waveWeek")
                ProgramState.finishDay(sets: [(weight: top, reps: 1)])
                #expect(ProgramState.test(.bench, wave: 1) == 4)
            }
        }
    }

    // MARK: Dumbbell programs

    @Test func dumbbellProgramsUseOnlyDumbbellsBodyWeightAndABench() throws {
        for id in dumbbellIDs {
            let p = try program(id)
            #expect(p.needs == .dumbbells)
            for day in try plan(id).days {
                for slot in day.slots {
                    for name in [slot.lift] + (slot.alt.map { [$0] } ?? []) {
                        let e = try #require(ExerciseLibrary.named(name), "\(name) isn't in the library")
                        #expect([Equipment.dumbbell, .bodyweight].contains(e.equipment), "\(name) on \(p.name)")
                        #expect(e.stations.allSatisfy { [Station.bench, .incline].contains($0) }, "\(name) needs a station")
                        if e.equipment == .bodyweight { #expect(e.stations.isEmpty) }
                    }
                    // Every slot runs with a bench as written or by its stand-in.
                    let lift = try #require(ExerciseLibrary.named(slot.lift))
                    let flat = lift.stations.allSatisfy { $0 == .bench }
                    #expect(flat || slot.alt != nil, "\(slot.lift) has no stand-in without an incline")
                }
            }
        }
    }

    @Test func withoutABenchEveryDumbbellDayStillRuns() throws {
        for id in dumbbellIDs {
            let p = try program(id)
            let plan = try self.plan(id)
            for kit in [ProgramKit.dumbbellsOnly, .dumbbellsAndBench] {
                for done in 0..<plan.days.count {
                    let day = try #require(ProgramEngine.day(plan, run: fresh(p, done: done), inputs: inputs(kit)))
                    #expect(day.items.count >= 4, "\(day.name) has \(day.items.count) lifts")
                    let names: [String] = day.items.map(\.lift.name)
                    #expect(Set(names).count == names.count, "\(day.name) repeats a lift")
                    for name in names {
                        let e = try #require(ExerciseLibrary.named(name))
                        if kit.stations.isEmpty {
                            #expect(e.stations.isEmpty, "\(name) needs a station")
                        } else {
                            #expect(e.stations.allSatisfy { $0 == .bench }, "\(name) needs more than a bench")
                        }
                    }
                }
            }
        }
    }

    @Test func benchLiftsSwapForFloorOnesWithoutABench() throws {
        let slot = ProgramSlot(lift: "DB Bench Press", sets: 3, scheme: .range(low: 8, high: 12), rest: 120, alt: "DB Floor Press")
        #expect(ProgramEngine.exercise(for: slot, kit: .dumbbellsOnly)?.name == "DB Floor Press")
        #expect(ProgramEngine.exercise(for: slot, kit: .dumbbellsAndBench)?.name == "DB Bench Press")
        let pullover = ProgramSlot(lift: "DB Pullover", sets: 2, scheme: .range(low: 10, high: 15), rest: 75)
        #expect(ProgramEngine.exercise(for: pullover, kit: .dumbbellsOnly) == nil)
    }

    /// Roughly 6 to 24 direct sets a week for each big muscle, counting a
    /// week's days with a bench. Compound lifts add more for the small ones.
    @Test func dumbbellVolumeIsSensible() throws {
        for id in dumbbellIDs {
            let p = try program(id)
            let plan = try self.plan(id)
            var sets: [String: Int] = [:]
            for done in 0..<plan.rotation(perWeek: p.days.lowerBound).count {
                let day = try #require(ProgramEngine.day(plan, run: fresh(p, done: done), inputs: inputs(.dumbbellsAndBench)))
                for item in day.items {
                    let muscle = ExerciseLibrary.named(item.lift.name)?.muscle ?? ""
                    sets[muscle, default: 0] += item.sets.count
                }
            }
            for muscle in ["Chest", "Back", "Quads", "Hamstrings", "Shoulders"] {
                let n = sets[muscle] ?? 0
                #expect((6...24).contains(n), "\(p.name): \(n) sets for \(muscle)")
            }
        }
    }

    // MARK: Equipment

    @Test func theKitDecidesWhichProgramsFit() throws {
        let barbell = try program("novice")
        let dumbbell = try program("dbPPL")
        #expect(!ProgramKit.dumbbellsOnly.fits(barbell))
        #expect(!ProgramKit.dumbbellsAndBench.fits(barbell))
        #expect(ProgramKit.dumbbellsOnly.fits(dumbbell))
        #expect(ProgramKit.gym.fits(barbell))
        #expect(ProgramKit.gym.fits(dumbbell))
        let ordered: [String] = ProgramKit.dumbbellsOnly.ordered(TrainingProgram.all).map(\.id)
        #expect(Array(ordered.prefix(3)) == dumbbellIDs)
        #expect(ordered.count == TrainingProgram.all.count)
        // Everything fits a gym, in the list's own order.
        #expect(ProgramKit.gym.ordered(TrainingProgram.all).map(\.id) == TrainingProgram.all.map(\.id))
    }

    @Test func theKitDecidesWhichLiftsFit() throws {
        let bench = try #require(ExerciseLibrary.named("Bench Press"))
        let dbBench = try #require(ExerciseLibrary.named("DB Bench Press"))
        let floor = try #require(ExerciseLibrary.named("DB Floor Press"))
        let pushUp = try #require(ExerciseLibrary.named("Push-Up"))
        let incline = try #require(ExerciseLibrary.named("Incline DB Press"))
        let pulldown = try #require(ExerciseLibrary.named("Lat Pulldown"))
        #expect(!ProgramKit.dumbbellsOnly.allows(bench))
        #expect(!ProgramKit.dumbbellsOnly.allows(dbBench))
        #expect(ProgramKit.dumbbellsOnly.allows(floor))
        #expect(ProgramKit.dumbbellsOnly.allows(pushUp))
        #expect(ProgramKit.dumbbellsAndBench.allows(dbBench))
        #expect(!ProgramKit.dumbbellsAndBench.allows(incline))
        #expect(!ProgramKit.dumbbellsAndBench.allows(pulldown))
        #expect(ProgramKit.gym.allows(pulldown))
        #expect(ProgramKit.gym.allows(bench))
    }

    @Test func bandsOnlyIsDumbbellKit() throws {
        try withLiftHistory { _ in
            let d = UserDefaults.standard
            let before = d.object(forKey: HomeKit.gymKey)
            d.set(2, forKey: HomeKit.gymKey)
            defer { if let before { d.set(before, forKey: HomeKit.gymKey) } else { d.removeObject(forKey: HomeKit.gymKey) } }
            let kit = KitFit.kit
            let barbell = try program("powerUL")
            let dumbbell = try program("dbFull")
            #expect(!kit.barbell)
            #expect(kit.stations.isEmpty)
            #expect(!KitFit.fits(barbell))
            #expect(KitFit.fits(dumbbell))
            #expect(KitFit.needs(dumbbell) == "Dumbbells")
            #expect(KitFit.needs(barbell) == "Barbell, rack and bench")
        }
    }

    // MARK: Double progression

    @Test func topOfTheRangeOnEverySetMovesUpAPair() {
        let r = ProgramRules.doubleProgression(weight: 30, reps: [12, 12, 12], planned: 3, sets: 3, low: 8, high: 12,
                                               heavier: 35, lighter: 25)
        #expect(r.weight == 35)
        #expect(r.reps == [8, 8, 8])
    }

    @Test func insideTheRangeAddsARepASet() {
        let r = ProgramRules.doubleProgression(weight: 30, reps: [12, 10, 9], planned: 3, sets: 3, low: 8, high: 12,
                                               heavier: 35, lighter: 25)
        #expect(r.weight == 30)
        #expect(r.reps == [12, 11, 10])
    }

    @Test func aSkippedSetDoesNotEarnThePair() {
        let r = ProgramRules.doubleProgression(weight: 30, reps: [12, 12], planned: 3, sets: 3, low: 8, high: 12,
                                               heavier: 35, lighter: 25)
        #expect(r.weight == 30)
        #expect(r.reps == [12, 12, 12])
    }

    @Test func underTheRangeOnEverySetDropsAPair() {
        let r = ProgramRules.doubleProgression(weight: 30, reps: [7, 6, 6], planned: 3, sets: 3, low: 8, high: 12,
                                               heavier: 35, lighter: 25)
        #expect(r.weight == 25)
        #expect(r.reps == [8, 8, 8])
    }

    @Test func theTopOfTheRackHoldsAtTheTopOfTheRange() {
        let r = ProgramRules.doubleProgression(weight: 80, reps: [12, 12, 12], planned: 3, sets: 4, low: 8, high: 12,
                                               heavier: nil, lighter: 70)
        #expect(r.weight == 80)
        #expect(r.reps == [12, 12, 12, 12])
    }

    @Test func theNextPairIsTheNextOneYouOwn() throws {
        let p = try program("dbPPL")
        var run = fresh(p, done: 2)
        run.memory["range 8-12|Goblet Squat"] = SlotMemory(weight: 60, reps: [12, 12, 12, 12], hit: true, planned: 4)
        let ppl = try plan(p.id)
        let day = try #require(ProgramEngine.day(ppl, run: run, inputs: inputs(.dumbbellsOnly)))
        #expect(day.name == "Legs · squat")
        let goblet = try #require(day.items.first)
        #expect(goblet.lift.name == "Goblet Squat")
        // 65 isn't on this rack: 60 goes to 70.
        #expect(goblet.sets.map(\.weight) == [70, 70, 70, 70])
        #expect(goblet.sets.map(\.reps) == [8, 8, 8, 8])
        let e = try #require(ExerciseLibrary.named("Goblet Squat"))
        #expect(ProgramEngine.heavier(60, e, inc: 0, inputs(.dumbbellsOnly)) == 70)
    }

    @Test func aFinishedWorkoutIsRememberedAndAnEasedOneIsNot() throws {
        try withProgramRun { _ in
            let p = try program("dbFull")
            let plan = try self.plan(p.id)
            ProgramRun.start(p)
            let day = try #require(ProgramEngine.day(plan, run: ProgramRun.run(for: p), inputs: inputs(.dumbbellsOnly)))
            let goblet = try #require(day.items.first)
            let w = goblet.top
            ProgramRun.open(p, day: day.open)
            let all12: [DoneSet] = (0..<3).map { DoneSet(position: $0, weight: w, reps: 12) }
            ProgramRun.finish(p, done: [0: all12])
            var run = try #require(ProgramRun.saved)
            #expect(run.done == 1)
            #expect(run.open == nil)
            #expect(run.memory["range 8-12|Goblet Squat"]?.reps == [12, 12, 12])

            // Day A again: the next pair, back at 8.
            run.done = 3
            let again = try #require(ProgramEngine.day(plan, run: run, inputs: inputs(.dumbbellsOnly)))
            #expect(again.name == "Full body · A")
            #expect(again.items.first?.sets.map(\.weight) == Array(repeating: rack.next(after: w) ?? w, count: 3))
            #expect(again.items.first?.sets.map(\.reps) == [8, 8, 8])

            // An amber day: a third of the sets off, and it never counts.
            let amber = try #require(ProgramEngine.day(plan, run: ProgramRun.run(for: p), inputs: inputs(.dumbbellsOnly, readiness: .amber)))
            #expect(amber.items.first?.sets.count == 2)
            ProgramRun.open(p, day: amber.open)
            let memory = ProgramRun.saved?.memory
            ProgramRun.finish(p, done: [0: [DoneSet(position: 0, weight: 10, reps: 3)]])
            #expect(ProgramRun.saved?.memory == memory)
            #expect(ProgramRun.saved?.done == 2)
        }
    }

    // MARK: First weights

    /// Runs `body` with these settings, then puts back what was there.
    private func withDefaults(_ values: [String: Any?], _ body: () throws -> Void) rethrows {
        let d = UserDefaults.standard
        let before: [String: Any?] = Dictionary(uniqueKeysWithValues: values.keys.map { ($0, d.object(forKey: $0)) })
        for (k, v) in values {
            if let v { d.set(v, forKey: k) } else { d.removeObject(forKey: k) }
        }
        defer {
            for (k, v) in before {
                if let v { d.set(v, forKey: k) } else { d.removeObject(forKey: k) }
            }
        }
        try body()
    }

    /// Nothing logged: the lightest the kit makes, never a guess. The
    /// empty bar, the lightest pair you own, two pins on a stack.
    @Test func aLiftWithNoHistoryStartsAtTheLightestTheKitMakes() throws {
        let kit = inputs(.gym)
        let lightest = try #require(rack.pounds.first)
        for name in ["Back Squat", "Deadlift", "Bench Press", "Standing OHP", "Barbell Row"] {
            let e = try #require(ExerciseLibrary.named(name))
            #expect(ProgramEngine.start(e, reps: 9, kit) == 45, "\(name)")
        }
        for name in ["Goblet Squat", "DB Bench Press", "Single-Arm DB Row"] {
            let e = try #require(ExerciseLibrary.named(name))
            #expect(ProgramEngine.start(e, reps: 10, kit) == lightest, "\(name)")
        }
        let pulldown = try #require(ExerciseLibrary.named("Lat Pulldown"))
        let legPress = try #require(ExerciseLibrary.named("Leg Press"))
        #expect(ProgramEngine.start(pulldown, reps: 10, kit) == 10)
        #expect(ProgramEngine.start(legPress, reps: 10, kit) == 20)
    }

    @Test func inKilogramsANewLiftStartsOnTheTwentyKiloBar() throws {
        var kilos = inputs(.gym)
        kilos.unit = .kg
        kilos.rack = .standardKg
        let squat = try #require(ExerciseLibrary.named("Back Squat"))
        let bench = try #require(ExerciseLibrary.named("Bench Press"))
        let pulldown = try #require(ExerciseLibrary.named("Lat Pulldown"))
        let legPress = try #require(ExerciseLibrary.named("Leg Press"))
        let goblet = try #require(ExerciseLibrary.named("Goblet Squat"))
        #expect(Units.value(ProgramEngine.start(squat, reps: 9, kilos), .kg) == 20)
        #expect(Units.value(ProgramEngine.start(bench, reps: 9, kilos), .kg) == 20)
        // Two pins: 2.5 kg cable pins, 5 kg machine pins.
        #expect(Units.value(ProgramEngine.start(pulldown, reps: 10, kilos), .kg) == 5)
        #expect(Units.value(ProgramEngine.start(legPress, reps: 10, kilos), .kg) == 10)
        // A pair from the kilogram rack, a light one.
        let pair = ProgramEngine.start(goblet, reps: 10, kilos)
        #expect(DumbbellRack.standardKg.owns(pair))
        #expect(Units.value(pair, .kg) <= 2.5)
    }

    /// Every program's first days with nothing logged, at a gym: every
    /// barbell set on the empty bar, every pair the lightest, no stack past
    /// two pins. Before, a beginner's first squat was 240 lb.
    @Test func everyProgramsFirstDaysStartLightWithNothingLogged() throws {
        let lightest = try #require(rack.pounds.first)
        for p in TrainingProgram.all where p.kind != .waves {
            let plan = try self.plan(p.id)
            for done in 0..<plan.rotation(perWeek: p.days.lowerBound).count {
                let day = try #require(ProgramEngine.day(plan, run: fresh(p, done: done), inputs: inputs(.gym)))
                for item in day.items {
                    let e = try #require(ExerciseLibrary.named(item.lift.name))
                    let weights: [Int] = item.sets.map(\.weight)
                    switch e.equipment {
                    case .barbell: #expect(weights.allSatisfy { $0 == 45 }, "\(p.name) · \(e.name): \(weights)")
                    case .dumbbell: #expect(weights.allSatisfy { $0 == lightest }, "\(p.name) · \(e.name): \(weights)")
                    case .cable: #expect(weights.allSatisfy { $0 <= 10 }, "\(p.name) · \(e.name): \(weights)")
                    case .machine: #expect(weights.allSatisfy { $0 <= 20 }, "\(p.name) · \(e.name): \(weights)")
                    default: break
                    }
                }
            }
        }
    }

    /// The waves with nothing logged and no max set: the empty bar, never a
    /// made-up 265 lb squat. A logged set is where the estimate comes from.
    @Test func theWavesHaveNoEstimateWithoutYourOwnNumbers() throws {
        try withLiftHistory { _ in
            try withDefaults(["start-squat": nil, "start-bench": nil, "start-deadlift": nil,
                              "tm.squat": nil, "tm.bench": nil, "tm.press": nil]) {
                let known: Int? = MainLift.squat.known.map { $0.value }
                #expect(known == nil)
                #expect(MainLift.squat.estimated == nil)
                #expect(MainLift.press.estimated == nil)
                #expect(ProgramEngine.estimate("Back Squat") == nil)
                #expect(MainLift.squat.trainingMax == Loading.barPounds)
                #expect(MainLift.press.trainingMax == Loading.barPounds)
                LiftHistory.add([logged("Bench Press", TestDay.one, 0, 135, 5)])
                let bench = try #require(SmartSets.estimatedMax(weight: 135, reps: 5))
                #expect(MainLift.bench.estimated == bench)
                #expect(ProgramEngine.estimate("Bench Press") == bench)
                // Press, never logged, from two thirds of your bench.
                #expect(MainLift.press.estimated == ProgramMath.round(Double(bench) * 0.65))
            }
        }
    }

    @Test func aWavesSetNeverGoesUnderTheBar() throws {
        let waves = try program("waves")
        for week in 0...3 {
            let wave = TodayWorkout.Wave(week: week, day: 3, trainingMax: 45, readiness: .green, comeback: 0, bar: 45)
            let t = TodayWorkout.resolve(program: waves, kitFits: true, wave: wave, base: { TodayWorkout.baseLift($0) },
                                         planName: "", plan: [])
            #expect(t.items.count == 2)
            #expect(t.items.allSatisfy { $0.sets.allSatisfy { $0.weight == 45 } })
        }
        let red = ProgramMath.day(ProgramMath.waveWeek(0), tm: 50, readiness: .red, bar: 45)
        #expect(red.allSatisfy { $0.weight == 45 })
        #expect(ProgramMath.bigVolume(tm: 50, readiness: .red, bar: 45).weight == 45)
    }

    /// The first session done heavier than asked, every rep made: the next
    /// one goes on from there, not from the empty bar.
    @Test func aSessionDoneHeavierThanAskedIsWhereTheLiftIs() throws {
        let asked = Prescribed(slot: 0, key: "fixed 5|Back Squat", kind: .linear, weight: 45, reps: [5, 5, 5])
        let heavier: [DoneSet] = (0..<3).map { DoneSet(position: $0, weight: 135, reps: 5) }
        let m = try #require(ProgramRules.remember(asked, done: heavier, before: nil))
        #expect(m.weight == 135)
        #expect(m.hit)
        #expect(ProgramRules.linear(m, inc: 10, limit: 3) == 145)
        // A miss at a heavier weight proves nothing: the asked weight stays.
        let short: [DoneSet] = [DoneSet(position: 0, weight: 135, reps: 5), DoneSet(position: 1, weight: 135, reps: 5),
                                DoneSet(position: 2, weight: 135, reps: 3)]
        #expect(ProgramRules.remember(asked, done: short, before: nil)?.weight == 45)
        // A tiered lift moves on from the weight it was done at.
        let tier = Prescribed(slot: 0, key: "tier 1|Back Squat", kind: .tier, weight: 45, reps: [3, 3, 3, 3, 3])
        let tierDone: [DoneSet] = (0..<5).map { DoneSet(position: $0, weight: 185, reps: 3) }
        #expect(ProgramRules.remember(tier, done: tierDone, before: nil)?.weight == 185)
        // A training max's all-out set done heavier: the max starts from it.
        let ladder = Prescribed(slot: 0, key: "tm|Bench Press", kind: .trainingMax, weight: 45, reps: [5, 3, 1],
                                trainingMax: 45, testSet: 2)
        let ladderDone: [DoneSet] = [DoneSet(position: 0, weight: 45, reps: 5), DoneSet(position: 1, weight: 45, reps: 3),
                                     DoneSet(position: 2, weight: 185, reps: 5)]
        let e = try #require(SmartSets.estimatedMax(weight: 185, reps: 5))
        #expect(ProgramRules.remember(ladder, done: ladderDone, before: nil)?.weight == ProgramMath.round(Double(e) * 0.9))
    }

    @Test func aNewLiftFromTheLibraryStartsLight() throws {
        let squat = try #require(ExerciseLibrary.named("Back Squat"))
        let curl = try #require(ExerciseLibrary.named("DB Curl"))
        #expect(Lift.fresh(squat).today == Loading.barPounds)
        #expect(Lift.fresh(curl).today == Loading.dumbbellRack.nearest(5))
        for e in ExerciseLibrary.all where e.equipment == .barbell {
            #expect(e.startWeight == 45, "\(e.name)")
        }
    }

    // MARK: The other rules

    @Test func linearAddsOnASuccessAndBacksOffAfterThreeMisses() {
        #expect(ProgramRules.linear(SlotMemory(weight: 135, reps: [5, 5, 5], hit: true), inc: 5, limit: 3) == 140)
        #expect(ProgramRules.linear(SlotMemory(weight: 135, reps: [5, 5, 4], hit: false, misses: 1), inc: 5, limit: 3) == 135)
        #expect(ProgramRules.linear(SlotMemory(weight: 135, reps: [5, 4, 4], hit: false, misses: 3), inc: 5, limit: 3) == 120)
        let asked = Prescribed(slot: 0, key: "fixed 5|Back Squat", kind: .linear, weight: 135, reps: [5, 5, 5])
        let short: [DoneSet] = [DoneSet(position: 0, weight: 135, reps: 5), DoneSet(position: 1, weight: 135, reps: 5),
                                DoneSet(position: 2, weight: 135, reps: 4)]
        let miss = ProgramRules.remember(asked, done: short, before: SlotMemory(weight: 135, reps: [], hit: false, misses: 2))
        #expect(miss?.misses == 3)
        #expect(miss?.hit == false)
        let full: [DoneSet] = (0..<3).map { DoneSet(position: $0, weight: 135, reps: 5) }
        #expect(ProgramRules.remember(asked, done: full, before: nil)?.hit == true)
    }

    @Test func tiersMoveStageOnAMissAndResetAfterTheLast() {
        let first = ProgramRules.tier(SlotMemory(weight: 200, reps: [], hit: false, stage: 0), count: 3, inc: 10)
        #expect(first.stage == 1)
        #expect(first.weight == 200)
        let hit = ProgramRules.tier(SlotMemory(weight: 200, reps: [], hit: true, stage: 1), count: 3, inc: 10)
        #expect(hit.stage == 1)
        #expect(hit.weight == 210)
        let reset = ProgramRules.tier(SlotMemory(weight: 200, reps: [], hit: false, stage: 2), count: 3, inc: 10)
        #expect(reset.stage == 0)
        #expect(reset.weight == 170)
    }

    @Test func theAllOutSetMovesTheTrainingMax() {
        #expect(ProgramRules.trainingMaxBump(reps: 1, lower: false) == 0)
        #expect(ProgramRules.trainingMaxBump(reps: 3, lower: true) == 5)
        #expect(ProgramRules.trainingMaxBump(reps: 5, lower: false) == 5)
        #expect(ProgramRules.trainingMaxBump(reps: 5, lower: true) == 10)
        #expect(ProgramRules.trainingMaxBump(reps: 8, lower: false) == 10)
        #expect(ProgramRules.trainingMaxBump(reps: 8, lower: true) == 15)
        let asked = Prescribed(slot: 0, key: "tm|Bench Press", kind: .trainingMax, weight: 190, reps: [5, 3, 1],
                               trainingMax: 200, testSet: 2)
        let done: [DoneSet] = [DoneSet(position: 0, weight: 150, reps: 5), DoneSet(position: 1, weight: 170, reps: 3),
                               DoneSet(position: 2, weight: 190, reps: 5)]
        #expect(ProgramRules.remember(asked, done: done, before: nil)?.weight == 205)
    }

    // MARK: Edits

    @Test func anEditedDayKeepsEachTimeItComesRound() throws {
        try withProgramRun { _ in
            let p = try program("dbFull")
            let plan = try self.plan(p.id)
            ProgramRun.start(p)
            let day = try #require(ProgramEngine.day(plan, run: ProgramRun.run(for: p), inputs: inputs(.dumbbellsOnly)))
            var lifts: [Lift] = day.items.map(\.shown)
            lifts.removeLast()
            // The row swapped for a renegade row, in the same place.
            let renegade = try #require(ExerciseLibrary.named("Renegade Row"))
            let old = lifts[2]
            lifts[2] = Lift.fresh(renegade).programmed(id: old.id, name: renegade.name, sets: old.sets, reps: old.reps,
                                                       today: 20, rest: old.restSeconds)
            ProgramRun.edit(p, lifts: lifts, name: "My A", kit: .dumbbellsOnly)
            let saved = try #require(ProgramRun.saved?.edits["0"])
            #expect(saved.name == "My A")
            #expect(saved.slots.count == 5)
            // The floor press was the bench press's stand-in, not a swap.
            #expect(saved.slots[1].lift == "DB Bench Press")
            #expect(saved.slots[2].lift == "Renegade Row")
            #expect(saved.slots[2].scheme == .range(low: 8, high: 12))
            #expect(saved.slots[2].rest == 90)

            var run = try #require(ProgramRun.saved)
            run.done = 3
            let again = try #require(ProgramEngine.day(plan, run: run, inputs: inputs(.dumbbellsOnly)))
            #expect(again.name == "My A")
            #expect(again.items.map(\.lift.name) == ["Goblet Squat", "DB Floor Press", "Renegade Row", "DB Romanian Deadlift",
                                                     "Lateral Raise"])
            // Day B is the program's own.
            run.done = 1
            let b = try #require(ProgramEngine.day(plan, run: run, inputs: inputs(.dumbbellsOnly)))
            #expect(b.name == "Full body · B")
        }
    }
}
#endif
