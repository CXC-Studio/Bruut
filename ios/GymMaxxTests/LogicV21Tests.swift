#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 21's four logic changes. Every expected value here was computed
/// first with the Python port of these rules (`bruut21/sim/expected_b21.py`,
/// `out_b21/expected.txt`), so the tests and the simulation agree.
@MainActor
@Suite("Build 21 logic", .serialized)
struct LogicV21Tests {
    private var today: Date { TestDay.one }

    private func ago(_ days: Int) throws -> Date {
        try #require(TrainingLog.calendar.date(byAdding: .day, value: -days, to: today))
    }

    private func program(_ id: String) throws -> TrainingProgram {
        try #require(TrainingProgram.all.first { $0.id == id })
    }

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

    private var poundsKit: [String: Any?] {
        [HomeKit.gymKey: 0, Units.key: WeightUnit.lb.rawValue, Loading.barKey: nil, Loading.platesKey: nil]
    }

    // MARK: 3. A break is measured from the last workout of any kind

    @Test func aBreakIsCountedFromTheLastWorkoutOfAnyKind() throws {
        let rule: [(lift: Int, other: Int?, holds: Bool)] = [
            (13, nil, false), (14, nil, true), (14, 2, false), (20, 13, false), (20, 14, true),
            (28, 1, false), (29, 1, true), (-1, 0, true), (14, 0, false),
        ]
        for c in rule {
            #expect(BreakRule.holds(liftGap: c.lift, sinceAnyWorkout: c.other) == c.holds, "\(c.lift) \(String(describing: c.other))")
        }
        let dated: [(since: Int, last: Int?, holds: Bool)] = [
            (20, 2, false), (20, 15, true), (20, nil, true), (30, 1, true), (5, nil, false), (29, 1, true), (28, 1, false),
        ]
        for c in dated {
            let since = try ago(c.since)
            let last = try c.last.map { try ago($0) }
            let holds = ProgramEngine.needsRecheck(since: since, now: today, lastWorkout: last)
            #expect(holds == c.holds, "\(c.since) \(String(describing: c.last))")
        }
        // A weekly lift that earned its step 20 days ago, while the lifter
        // trained two days ago, takes it; after 16 days off it repeats.
        let slot = ProgramSlot(lift: "Bench Press", sets: 2, scheme: .fixed(reps: 5), rest: 180, inc: 5)
        let plan = ProgramPlan(days: [ProgramDay(name: "Bench", slots: [slot])])
        var run = ProgramProgress(program: "novice", perWeek: 2, started: today)
        let earned = try ago(20)
        run.memory[slot.key(slot.lift)] = SlotMemory(weight: 100, reps: [5, 5], hit: true, planned: 2, loadUnit: .lb,
                                                     scoredAt: earned, targets: [5, 5], baseSets: 2)
        var inputs = ProgramEngine.Inputs.fresh
        inputs.now = today
        let recent = try ago(2)
        inputs.lastWorkout = { _ in recent }
        let kept = try #require(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first)
        #expect(kept.weight == 105)
        #expect(kept.recheck != true)
        #expect(kept.progressReason == "All targets met · 100 lb → 105 lb.")
        let away = try ago(16)
        inputs.lastWorkout = { _ in away }
        let held = try #require(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first)
        #expect(held.weight == 100)
        #expect(held.recheck == true)
        // Unknown last workout: the lift's own gap, as before build 21.
        inputs.lastWorkout = { _ in nil }
        #expect(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first?.weight == 100)
    }

    // MARK: 1. Programs start at the lifter's real weights

    private func bench(_ weight: Int = 45, reps: [Int] = [3, 3, 3, 3]) -> Prescribed {
        var p = Prescribed(slot: 0, key: "range 3-5|Bench Press", kind: .range, weight: weight, reps: reps)
        p.loadUnit = .lb
        return p
    }

    private func adopt(_ p: Prescribed, _ done: [DoneSet], before: SlotMemory? = nil,
                       equipment: Equipment = .barbell, loads: (Int) -> Bool = { $0 % 5 == 0 }) -> SlotMemory? {
        ProgramRules.adoption(p, done: done, before: before, scoredAt: TestDay.one, equipment: equipment, bar: 45, loads: loads)
    }

    @Test func aProgramsFirstVisitsAdoptTheLiftersOwnWeight() throws {
        let heavy = (0..<4).map { DoneSet(position: $0, weight: 190, reps: 3) }
        let first = try #require(adopt(bench(), heavy))
        #expect(first.weight == 190 && first.adoptedFrom == 190 && first.visits == 1)
        #expect(first.reps.isEmpty && !first.hit && first.planned == 4 && first.scoredAt == TestDay.one)
        // The heaviest fully completed set, not a short one.
        let mixed = [DoneSet(position: 0, weight: 45, reps: 3), DoneSet(position: 1, weight: 135, reps: 3),
                     DoneSet(position: 2, weight: 185, reps: 3), DoneSet(position: 3, weight: 205, reps: 2)]
        #expect(adopt(bench(), mixed)?.weight == 185)
        // Lighter than asked counts too.
        var machine = Prescribed(slot: 0, key: "range 10-15|Leg Press", kind: .range, weight: 20, reps: [10, 10, 10])
        machine.loadUnit = .lb
        #expect(adopt(machine, (0..<3).map { DoneSet(position: $0, weight: 10, reps: 10) }, equipment: .machine)?.weight == 10)
        // Two visits, then the ordinary rules.
        #expect(adopt(bench(), heavy, before: SlotMemory(weight: 190, reps: [], hit: false, visits: 1))?.visits == 2)
        #expect(adopt(bench(), heavy, before: SlotMemory(weight: 190, reps: [], hit: false, visits: 2)) == nil)
        // A memory saved before build 21 is past the window.
        let legacy = Data(#"{"weight":100,"reps":[3,3,3,3],"hit":true,"planned":4,"misses":0,"stage":0,"scoreVersion":1}"#.utf8)
        let old = try JSONDecoder().decode(SlotMemory.self, from: legacy)
        #expect(old.visits == nil && old.adoptedFrom == nil)
        #expect(StartingWeights.visits(old) == StartingWeights.window)
        #expect(adopt(bench(), heavy, before: old) == nil)
        // Sanity: the kit must make it, nothing over 1,000 lb, every rep done.
        #expect(adopt(bench(), (0..<4).map { DoneSet(position: $0, weight: 137, reps: 3) }) == nil)
        #expect(adopt(bench(), (0..<4).map { DoneSet(position: $0, weight: 1005, reps: 3) }) == nil)
        #expect(adopt(bench(), (0..<4).map { DoneSet(position: $0, weight: 190, reps: 2) }) == nil)
        #expect(adopt(bench(), heavy, loads: { _ in false }) == nil)
        var eased = bench()
        eased.eased = true
        #expect(adopt(eased, heavy) == nil)
        var recheck = bench()
        recheck.recheck = true
        #expect(adopt(recheck, heavy) == nil)
        #expect(adopt(bench(), heavy, equipment: .bodyweight) == nil)
        // A training max: 90% of the best set's estimated max, only upward.
        var tm = Prescribed(slot: 0, key: "tm|Bench Press", kind: .trainingMax, weight: 45, reps: [5, 3, 1],
                            trainingMax: 45, testSet: 2, weights: [45, 45, 45])
        tm.loadUnit = .lb
        let ladder = [DoneSet(position: 0, weight: 135, reps: 5), DoneSet(position: 1, weight: 165, reps: 3),
                      DoneSet(position: 2, weight: 210, reps: 1)]
        let raised = try #require(adopt(tm, ladder))
        #expect(raised.weight == 190 && raised.adoptedFrom == 210 && raised.visits == 1)
        tm.trainingMax = 200
        #expect(adopt(tm, ladder) == nil)
        // An ordinary score counts a visit too.
        let scored = try #require(ProgramRules.remember(bench(), done: (0..<4).map { DoneSet(position: $0, weight: 45, reps: 3) },
                                                        before: nil, scoredAt: TestDay.one))
        #expect(scored.visits == 1)
    }

    @Test func anAdoptedWeightStartsTheNextVisitAndSaysWhy() throws {
        let range = ProgramSlot(lift: "Bench Press", sets: 4, scheme: .range(low: 3, high: 5), rest: 180)
        var run = ProgramProgress(program: "novice", perWeek: 2, started: today)
        run.memory[range.key(range.lift)] = SlotMemory(weight: 190, reps: [], hit: false, planned: 4, loadUnit: .lb,
                                                       scoredAt: today, baseSets: 4, visits: 1, adoptedFrom: 190)
        var inputs = ProgramEngine.Inputs.fresh
        inputs.now = today
        let plan = ProgramPlan(days: [ProgramDay(name: "Bench", slots: [range])])
        let day = try #require(ProgramEngine.day(plan, run: run, inputs: inputs))
        let asked = try #require(day.open.slots.first)
        #expect(day.items.first?.sets.map(\.weight) == [190, 190, 190, 190])
        #expect(asked.reps == [3, 3, 3, 3])
        #expect(asked.provisional == nil)
        #expect(asked.progressReason == "Starting from the 190 lb you lifted last time.")
        #expect(ProgramEngine.coachingLine(asked) == "Starting from the 190 lb you lifted last time.")

        let sets = [LadderSet(percent: 75, reps: 5), LadderSet(percent: 85, reps: 3), LadderSet(percent: 95, reps: 1, allOut: true)]
        let ladder = ProgramSlot(lift: "Bench Press", sets: 3, scheme: .ladder(of: "Bench Press", sets: sets), rest: 180)
        run.memory = [ladder.key(ladder.lift): SlotMemory(weight: 190, reps: [], hit: false, planned: 3, loadUnit: .lb,
                                                          scoredAt: today, baseSets: 3, visits: 1, adoptedFrom: 210)]
        let tmDay = try #require(ProgramEngine.day(ProgramPlan(days: [ProgramDay(name: "TM", slots: [ladder])]), run: run, inputs: inputs))
        let test = try #require(tmDay.open.slots.first)
        #expect(tmDay.items.first?.sets.map(\.weight) == [145, 160, 180])
        #expect(test.kind == .trainingMax && test.trainingMax == 190 && test.provisional == nil)
        #expect(test.progressReason == "Starting from the 210 lb you lifted last time: training max 190 lb.")

        // A weight set by hand is still a suggestion, as before.
        run.memory = [range.key(range.lift): SlotMemory(weight: 190, reps: [], hit: false, planned: 4, loadUnit: .lb)]
        let typed = try #require(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first)
        #expect(typed.weight == 190 && typed.provisional == true)
        #expect(ProgramEngine.coachingLine(typed) == "Try an easy set. Go lighter or skip if needed.")
    }

    @Test func aFinishedProgramVisitAdoptsTheWeightTheLifterDid() throws {
        try withDefaults(poundsKit) {
            try withTrainingLog { _ in
                try withLiftHistory { _ in
                    try withProgramRun { defaults in
                        let p = try program("novice")
                        defaults.set(p.name, forKey: ProgramRun.selectionKey)
                        let slot = ProgramSlot(lift: "Bench Press", sets: 2, scheme: .fixed(reps: 5), rest: 120)
                        var run = ProgramProgress(program: p.id, perWeek: 2, started: TestDay.one)
                        run.edits["0"] = ProgramDay(name: "A", slots: [slot])
                        run.edits["1"] = ProgramDay(name: "B", slots: [slot])
                        ProgramRun.save(run)
                        let live = ProgramEngine.Inputs.live(readiness: .green, comeback: 0)
                        let day = try #require(ProgramEngine.day(ProgramCatalog.novice, run: run, inputs: live))
                        let asked = try #require(day.open.slots.first)
                        #expect(asked.weight == 45)
                        _ = try #require(ProgramRun.open(p, day: day.open))
                        let did = (0..<2).map { DoneSet(position: $0, weight: 135, reps: 5) }
                        #expect(ProgramRun.finish(p, done: [asked.slot: did]))
                        let saved = try #require(ProgramRun.saved)
                        let score = try #require(saved.memory[asked.key])
                        #expect(score.weight == 135 && score.adoptedFrom == 135 && score.visits == 1 && !score.hit)
                        let next = try #require(ProgramEngine.day(ProgramCatalog.novice, run: saved,
                                                                  inputs: .live(readiness: .green, comeback: 0)))
                        let again = try #require(next.open.slots.first)
                        #expect(again.weight == 135)
                        #expect(ProgramEngine.coachingLine(again) == "Starting from the 135 lb you lifted last time.")
                    }
                }
            }
        }
    }

    @Test func workingWeightsTakeATypedWeight() throws {
        try withDefaults([HomeKit.gymKey: 0]) {
            try withProgramRun { defaults in
                let p = try program("novice")
                defaults.set(p.name, forKey: ProgramRun.selectionKey)
                ProgramRun.start(p, perWeek: 2)
                let kit = ProgramEngine.Inputs(kit: .gym, readiness: .green, estimate: { _ in nil }, rack: .standard,
                                               stack: { $0 == .machine ? 10 : 5 })
                let squat = try #require(ProgramEngine.weightChoices(p, run: ProgramRun.run(for: p), inputs: kit).first)
                #expect(squat.current == 45)
                let typed: [Int?] = [137, 135, 1000, 1005, 0, 44].map { ProgramEngine.typedWeight($0, for: squat, inputs: kit) }
                #expect(typed == [135, 135, 1000, nil, nil, 45])
                #expect(!ProgramRun.setWorkingWeight(137, for: squat, program: p, inputs: kit))
                #expect(ProgramRun.setWorkingWeight(135, for: squat, program: p, inputs: kit))
                let run = try #require(ProgramRun.saved)
                #expect(run.memory[squat.prescription.key]?.weight == 135)
                #expect(ProgramEngine.day(ProgramCatalog.novice, run: run, inputs: kit)?.open.slots.first?.weight == 135)

                // Build 22: High-Volume TM is retired; a training-max ladder kept in
                // an edited day still takes a typed max.
                let ladder = ProgramSlot(lift: "Bench Press", sets: 3, scheme: .ladder(of: "Bench Press", sets: [
                    LadderSet(percent: 75, reps: 5), LadderSet(percent: 85, reps: 3), LadderSet(percent: 95, reps: 1, allOut: true),
                ]), rest: 180)
                var edited = ProgramProgress(program: p.id, perWeek: 2, started: TestDay.one)
                edited.edits["0"] = ProgramDay(name: "TM", slots: [ladder])
                let choices = ProgramEngine.weightChoices(p, run: edited, inputs: kit)
                let trainingMax = try #require(choices.first { $0.prescription.trainingMax != nil })
                #expect(trainingMax.current == 45)
                let maxes = [212, 40, 45, 1003].map { ProgramEngine.typedWeight($0, for: trainingMax, inputs: kit) }
                #expect(maxes == [210, nil, 45, nil])
            }
        }
    }

    @Test func wavesLeaveTheEmptyBarFromAFirstWorkingSet() {
        let bar = Array(repeating: (weight: 45, reps: 5), count: 3)
        func start(_ tm: Int, _ asked: [(weight: Int, reps: Int)], _ logged: [(weight: Int, reps: Int)],
                   _ percent: Int = 90) -> [Int]? {
            ProgramMath.startingMax(tm: tm, bar: 45, asked: asked, logged: logged, percent: percent, unit: .lb)
                .map { [$0.from, $0.max] }
        }
        #expect(start(45, bar, [(135, 5), (155, 5), (185, 5)]) == [185, 195])
        #expect(start(45, bar, [(185, 5), (185, 5), (185, 4)], 85) == [185, 185])
        #expect(start(100, Array(repeating: (weight: 65, reps: 5), count: 3), Array(repeating: (weight: 185, reps: 5), count: 3)) == nil)
        #expect(start(45, bar, bar) == nil)
        #expect(start(45, bar, [(185, 3), (0, 0), (0, 0)]) == nil)
        #expect(start(45, bar, Array(repeating: (weight: 1005, reps: 5), count: 3)) == nil)
    }

    // MARK: 2 and 4. Routines: a way back after a big step, and a stall answer

    private var dumbbells: Progression.Kit { Progression.Kit(equipment: .dumbbell, step: 5, rack: .standard, bells: []) }
    private var barbell: Progression.Kit {
        Progression.Kit(equipment: .barbell, step: 5, rack: .standard, bells: [], plates: [45, 35, 25, 10, 5, 2.5])
    }
    private var bells: Progression.Kit { Progression.Kit(equipment: .kettlebell, step: 9, rack: .standard, bells: Loading.kettlebellsLb) }

    private func visit(_ weight: Int, _ asked: [Int], _ did: [Int]) -> RoutineStall.Visit {
        RoutineStall.Visit(requested: asked.map { Progression.Numbers(weight: weight, reps: $0) },
                           actual: did.map { Progression.Numbers(weight: weight, reps: $0) })
    }

    private func same(_ weight: Int, _ reps: Int) -> [Progression.Numbers] {
        Array(repeating: Progression.Numbers(weight: weight, reps: reps), count: 3)
    }

    @Test func stepsDownAndTenPercentOffLandOnTheKit() {
        let cable = Progression.Kit(equipment: .cable, step: 5, rack: .standard, bells: [])
        let machine = Progression.Kit(equipment: .machine, step: 10, rack: .standard, bells: [])
        let body = Progression.Kit(equipment: .bodyweight, step: 5, rack: .standard, bells: [])
        let down: [Int?] = [RoutineStall.stepDown(15, kit: dumbbells), RoutineStall.stepDown(5, kit: dumbbells),
                    RoutineStall.stepDown(65, kit: barbell), RoutineStall.stepDown(45, kit: barbell),
                    RoutineStall.stepDown(13, kit: bells), RoutineStall.stepDown(30, kit: cable),
                    RoutineStall.stepDown(20, kit: machine), RoutineStall.stepDown(10, kit: machine),
                    RoutineStall.stepDown(0, kit: body)]
        #expect(down == [10, nil, 60, nil, 9, 25, 10, nil, nil])
        let off: [Int?] = [RoutineStall.tenPercentOff(135, kit: barbell), RoutineStall.tenPercentOff(65, kit: barbell),
                   RoutineStall.tenPercentOff(50, kit: barbell), RoutineStall.tenPercentOff(45, kit: barbell),
                   RoutineStall.tenPercentOff(25, kit: dumbbells), RoutineStall.tenPercentOff(15, kit: dumbbells),
                   RoutineStall.tenPercentOff(26, kit: bells), RoutineStall.tenPercentOff(100, kit: machine)]
        #expect(off == [120, 60, 45, nil, 20, 10, 18, 90])
    }

    @Test func aBigStepInARoutineHasAWayBack() {
        let setup = ProgressionSetup(low: 12, high: 15).style
        let failed = visit(15, [12, 12, 12], [5, 3, 1])
        let plan = RoutineStall.stepBack(style: setup, kit: dumbbells, routineWeight: 10, visits: [failed, failed])
        #expect(plan?.sets == same(10, 12))
        #expect(plan?.choice == .lighter)
        #expect(plan?.reason == "15 lb was too big a jump from 10: back to 10 lb, building to 17 before the next step.")
        #expect(RoutineStall.stepBack(style: setup, kit: dumbbells, routineWeight: 10, visits: [failed]) == nil)
        #expect(RoutineStall.stepBack(style: setup, kit: dumbbells, routineWeight: 10,
                                      visits: [visit(15, [12, 12, 12], [12, 3, 1]), failed]) == nil)
        #expect(RoutineStall.stepBack(style: setup, kit: dumbbells, routineWeight: 15, visits: [failed, failed]) == nil)
        #expect(RoutineStall.stepBack(style: ProgressionSetup(low: 12, high: 12).style, kit: dumbbells, routineWeight: 10,
                                      visits: [failed, failed]) == nil)
        // Back at 10 lb the retry builds to 17; at most 20, never under the lifter's own top.
        let back = visit(10, [12, 12, 12], [12, 12, 12])
        #expect(RoutineStall.top(style: setup, kit: dumbbells, visits: [back, failed, failed]) == 17)
        #expect(RoutineStall.top(style: setup, kit: dumbbells, visits: [back, visit(10, [15, 15, 15], [15, 15, 15])]) == 15)
        let wide = ProgressionSetup(low: 15, high: 20).style
        let wideFail = visit(15, [15, 15, 15], [5, 3, 1])
        #expect(RoutineStall.top(style: wide, kit: dumbbells, visits: [visit(10, [15, 15, 15], [15, 15, 15]), wideFail, wideFail]) == 20)
        let nineteen = ProgressionSetup(low: 12, high: 19).style
        #expect(RoutineStall.top(style: nineteen, kit: dumbbells, visits: [back, failed, failed]) == 20)
    }

    @Test func aRoutineThatMissesThreeTimesGoesLighter() {
        #expect(RoutineStall.dropAfterMisses)
        let short = visit(65, [8, 8, 8], [8, 8, 7])
        let plan = RoutineStall.drop(kit: barbell, visits: [short, short, short])
        #expect(plan?.sets == same(60, 8))
        #expect(plan?.choice == .lighter)
        #expect(plan?.reason == "Three visits short of 65 lb × 8: down 8% to 60 lb. Repeat in Targets keeps 65 lb.")
        #expect(RoutineStall.drop(kit: barbell, visits: [short, short]) == nil)
        #expect(RoutineStall.drop(kit: barbell, visits: [short, short, visit(65, [9, 9, 9], [9, 9, 8])]) == nil)
        #expect(RoutineStall.drop(kit: barbell, visits: [short, visit(65, [8, 8, 8], [8, 8, 8]), short]) == nil)
        let pair = visit(15, [8, 8, 8], [8, 6, 4])
        #expect(RoutineStall.drop(kit: dumbbells, visits: [pair, pair, pair])?.reason ==
                "Three visits short of 15 lb × 8: down 33% to 10 lb. Repeat in Targets keeps 15 lb.")
        let bell = visit(26, [10, 10, 10], [10, 9, 8])
        #expect(RoutineStall.drop(kit: bells, visits: [bell, bell, bell])?.sets.first?.weight == 18)
        let floor = visit(45, [8, 8, 8], [8, 8, 7])
        #expect(RoutineStall.drop(kit: barbell, visits: [floor, floor, floor]) == nil)
    }

    /// A verified routine visit as the logger saves it: the frozen request,
    /// the workout receipt and the rows.
    private func logVisit(_ lift: Lift, at date: Date, weight: Int, target: Int, did: [Int]) {
        var rows = did.map { _ in entry(weight, target) }
        let frozen = LiftPrescription(lift: lift, rows: rows, temporary: false)
        for i in rows.indices { rows[i].reps = did[i] }
        let qualified = frozen.qualifies(rows)
        let attempt = LiftAttempt(name: lift.name, request: frozen, rows: rows, skipped: false)
        TrainingLog.add(WorkoutLog(date: date, volume: 0, records: [], attempts: [attempt], sessionID: UUID()))
        LiftHistory.add(rows.enumerated().map { index, row in
            LoggedSet(lift: lift.name, date: date, position: index, weight: row.weight, reps: row.reps,
                      record: false, prescription: index == 0 ? frozen : nil, qualified: qualified,
                      targetPosition: index, matchedTarget: true, rowID: row.id,
                      exerciseID: lift.exerciseID, equipment: lift.kit, hands: lift.hands,
                      unilateral: lift.unilateral, occurrence: lift.id)
        })
    }

    @Test func routineHistoryGivesTheStallAnswerAtStart() throws {
        try withDefaults(poundsKit) {
            try withLiftHistory { _ in
                try withTrainingLog { _ in
                    let e = try #require(ExerciseLibrary.named("Bench Press"))
                    let lift = Lift.planned(e, scheme: "3 × 8", weight: 65)
                    for days in [7, 4, 1] {
                        logVisit(lift, at: Date.now.addingTimeInterval(-Double(days) * 86_400), weight: 65, target: 8, did: [8, 8, 7])
                    }
                    let visits = LiftHistory.routineVisits(for: lift)
                    #expect(visits.count == 3)
                    #expect(visits.first?.actual.map(\.reps) == [8, 8, 7])
                    let plan = try #require(WorkoutSession.planned(lift, readiness: nil).plan)
                    #expect(plan.sets == same(60, 8))
                    #expect(plan.choice == .lighter)
                    #expect(plan.reason == "Three visits short of 65 lb × 8: down 8% to 60 lb. Repeat in Targets keeps 65 lb.")
                }
            }
        }
    }

    @Test func routineHistoryStepsBackAfterABigStepAtStart() throws {
        try withDefaults(poundsKit) {
            try withLiftHistory { _ in
                try withTrainingLog { _ in
                    let e = try #require(ExerciseLibrary.named("Bench Press"))
                    var lift = Lift.planned(e, scheme: "3 × 8", weight: 65)
                    lift.repStyle = ProgressionSetup(low: 8, high: 12).style
                    logVisit(lift, at: Date.now.addingTimeInterval(-7 * 86_400), weight: 65, target: 12, did: [12, 12, 12])
                    for days in [4, 1] {
                        logVisit(lift, at: Date.now.addingTimeInterval(-Double(days) * 86_400), weight: 70, target: 8, did: [5, 4, 3])
                    }
                    #expect(LiftHistory.routineVisits(for: lift).count == 3)
                    let plan = try #require(WorkoutSession.planned(lift, readiness: nil).plan)
                    #expect(plan.sets == same(65, 8))
                    #expect(plan.choice == .lighter)
                    #expect(plan.reason == "70 lb was too big a jump from 65: back to 65 lb, building to 14 before the next step.")
                }
            }
        }
    }
}
#endif
