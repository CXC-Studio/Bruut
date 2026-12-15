#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 22's logic changes. Every expected value here was computed first
/// with the Python port of these rules (`bruut22/sim/expected_b22.py`,
/// `out_b22/expected.txt`), so the tests and the simulation agree.
@MainActor
@Suite("Build 22 logic", .serialized)
struct LogicV22Tests {
    private var today: Date { TestDay.one }

    private func ago(_ days: Int) throws -> Date {
        try #require(TrainingLog.calendar.date(byAdding: .day, value: -days, to: today))
    }

    private func later(_ days: Int) throws -> Date {
        try #require(TrainingLog.calendar.date(byAdding: .day, value: days, to: today))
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

    // MARK: A1. A set tried with no reps is a miss; a skipped lift is not

    private func lateral() -> Prescribed {
        var p = Prescribed(slot: 0, key: "range 12-15|Lateral Raise", kind: .range, weight: 15, reps: [12, 12, 12])
        p.loadUnit = .lb
        p.rangeLow = 12
        return p
    }

    @Test func aProgramSetTriedWithNoRepsScoresAsAMiss() throws {
        let zeros = (0..<3).map { DoneSet(position: $0, weight: 15, reps: 0) }
        let sixAgo = try ago(6), threeAgo = try ago(3), threeOn = try later(3), tenAgo = try ago(10)
        let first = try #require(ProgramRules.remember(lateral(), done: zeros, before: nil, scoredAt: sixAgo))
        #expect(first.weight == 15 && first.reps == [0, 0, 0] && !first.hit)
        #expect(first.misses == 1 && first.belowRange == 1 && first.retry == [12, 12, 12])
        let second = try #require(ProgramRules.remember(lateral(), done: zeros, before: first, scoredAt: threeAgo))
        let one = [DoneSet(position: 0, weight: 15, reps: 1), DoneSet(position: 1, weight: 15, reps: 0),
                   DoneSet(position: 2, weight: 15, reps: 0)]
        let third = try #require(ProgramRules.remember(lateral(), done: one, before: second, scoredAt: today))
        let secondCounts: [Int?] = [second.misses, second.belowRange]
        let thirdCounts: [Int?] = [third.misses, third.belowRange]
        #expect(secondCounts == [2, 2])
        #expect(thirdCounts == [3, 3])
        // Skipped: nothing ticked, or a planned set left unticked. Not scored.
        #expect(ProgramRules.remember(lateral(), done: [], before: nil, scoredAt: today) == nil)
        #expect(ProgramRules.remember(lateral(), done: Array(zeros.prefix(2)), before: nil, scoredAt: today) == nil)
        // Three visits under the range: one step lighter, the stall rule as written.
        let slot = ProgramSlot(lift: "Lateral Raise", sets: 3, scheme: .range(low: 12, high: 15), rest: 60)
        var run = ProgramProgress(program: "custom", perWeek: 3, started: tenAgo)
        run.memory[slot.key(slot.lift)] = third
        var inputs = ProgramEngine.Inputs.fresh
        inputs.now = threeOn
        let last = today
        inputs.lastWorkout = { _ in last }
        let day = try #require(ProgramEngine.day(ProgramPlan(days: [ProgramDay(name: "Raise", slots: [slot])]), run: run, inputs: inputs))
        let asked = try #require(day.open.slots.first)
        #expect(day.items.first?.sets.map(\.weight) == [10, 10, 10])
        #expect(asked.reps == [12, 12, 12])
        #expect(asked.progressReason == "After 3 misses, try 15 lb → 10 lb.")
        // A linear lift: one failed set is a miss.
        var bench = Prescribed(slot: 0, key: "fixed 5|Bench Press", kind: .linear, weight: 100, reps: [5, 5])
        bench.loadUnit = .lb
        let miss = try #require(ProgramRules.remember(bench, done: [DoneSet(position: 0, weight: 100, reps: 0),
                                                                     DoneSet(position: 1, weight: 100, reps: 5)],
                                                      before: nil, scoredAt: today))
        #expect(!miss.hit && miss.misses == 1 && miss.reps == [0, 5] && miss.retry == [5, 5])
    }

    private var dumbbells: Progression.Kit { Progression.Kit(equipment: .dumbbell, step: 5, rack: .standard, bells: []) }
    private var barbell: Progression.Kit {
        Progression.Kit(equipment: .barbell, step: 5, rack: .standard, bells: [], plates: [45, 35, 25, 10, 5, 2.5])
    }

    private func visit(_ weight: Int, _ asked: [Int], _ did: [Int]) -> RoutineStall.Visit {
        RoutineStall.Visit(requested: asked.map { Progression.Numbers(weight: weight, reps: $0) },
                           actual: did.map { Progression.Numbers(weight: weight, reps: $0) })
    }

    private func same(_ weight: Int, _ reps: Int) -> [Progression.Numbers] {
        Array(repeating: Progression.Numbers(weight: weight, reps: reps), count: 3)
    }

    @Test func aRoutineVisitWithFailedSetsIsAMissedVisit() {
        let failed = visit(15, [12, 12, 12], [0, 0, 0])
        #expect(failed.complete && failed.underLow(12) && failed.missed)
        let setup = ProgressionSetup(low: 12, high: 15).style
        let back = RoutineStall.stepBack(style: setup, kit: dumbbells, routineWeight: 10, visits: [failed, failed])
        #expect(back?.sets == same(10, 12))
        #expect(back?.reason == "15 lb was too big a jump from 10: back to 10 lb, building to 17 before the next step.")
        let short = visit(65, [8, 8, 8], [8, 0, 0])
        let drop = RoutineStall.drop(kit: barbell, visits: [short, short, short])
        #expect(drop?.sets == same(60, 8))
        #expect(drop?.reason == "Three visits short of 65 lb × 8: down 8% to 60 lb. Repeat in Targets keeps 65 lb.")
    }

    /// A verified routine visit as the logger saves it: the frozen request,
    /// the workout receipt and the rows. `skipped` ticks nothing.
    private func logVisit(_ lift: Lift, at date: Date, weight: Int, target: Int, did: [Int], skipped: Bool = false) {
        var rows = did.map { _ in entry(weight, target) }
        let frozen = LiftPrescription(lift: lift, rows: rows, temporary: false)
        for i in rows.indices {
            rows[i].reps = did[i]
            if skipped { rows[i].done = false }
        }
        let qualified = frozen.qualifies(rows)
        let attempt = LiftAttempt(name: lift.name, request: frozen, rows: rows, skipped: skipped)
        TrainingLog.add(WorkoutLog(date: date, volume: 0, records: [], attempts: [attempt], sessionID: UUID()))
        guard !skipped else { return }
        LiftHistory.add(rows.enumerated().map { index, row in
            LoggedSet(lift: lift.name, date: date, position: index, weight: row.weight, reps: row.reps,
                      record: false, prescription: index == 0 ? frozen : nil, qualified: qualified,
                      targetPosition: index, matchedTarget: true, rowID: row.id,
                      exerciseID: lift.exerciseID, equipment: lift.kit, hands: lift.hands,
                      unilateral: lift.unilateral, occurrence: lift.id)
        })
    }

    @Test func routineVisitsWithNoRepsStepBackAndSkippedOnesDoNotCount() throws {
        try withDefaults(poundsKit) {
            try withLiftHistory { _ in
                try withTrainingLog { _ in
                    let e = try #require(ExerciseLibrary.named("Bench Press"))
                    var lift = Lift.planned(e, scheme: "3 × 8", weight: 65)
                    lift.repStyle = ProgressionSetup(low: 8, high: 12).style
                    logVisit(lift, at: Date.now.addingTimeInterval(-7 * 86_400), weight: 65, target: 12, did: [12, 12, 12])
                    for days in [4, 1] {
                        logVisit(lift, at: Date.now.addingTimeInterval(-Double(days) * 86_400), weight: 70, target: 8, did: [0, 0, 0])
                    }
                    let visits = LiftHistory.routineVisits(for: lift)
                    #expect(visits.count == 3)
                    #expect(visits.first?.actual.map(\.reps) == [0, 0, 0])
                    let plan = try #require(WorkoutSession.planned(lift, readiness: nil).plan)
                    #expect(plan.sets == same(65, 8))
                    #expect(plan.choice == .lighter)
                    #expect(plan.reason == "70 lb was too big a jump from 65: back to 65 lb, building to 14 before the next step.")
                    // A newer visit where the lift was skipped is not a scored visit.
                    logVisit(lift, at: Date.now.addingTimeInterval(-3_600), weight: 70, target: 8, did: [0, 0, 0], skipped: true)
                    #expect(LiftHistory.routineVisits(for: lift).isEmpty)
                }
            }
        }
    }

    // MARK: A2. A floor under the routine stall answer

    @Test func twoCutsWithoutAFullVisitHoldAndSuggestAChange() {
        #expect(RoutineStall.cutLimit == 2 && RoutineStall.fewerReps == 2)
        let m65 = visit(65, [8, 8, 8], [8, 7, 6]), m60 = visit(60, [8, 8, 8], [8, 7, 6]), m55 = visit(55, [8, 8, 8], [8, 7, 6])
        let full60 = visit(60, [8, 8, 8], [8, 8, 8])
        let twice = Array(repeating: m55, count: 3) + Array(repeating: m60, count: 3) + Array(repeating: m65, count: 3)
        let once = Array(repeating: m60, count: 3) + Array(repeating: m65, count: 3)
        let between = Array(repeating: m55, count: 3) + [full60] + Array(repeating: m60, count: 3) + Array(repeating: m65, count: 3)
        let cuts: [Int] = [RoutineStall.cuts(in: twice), RoutineStall.cuts(in: once), RoutineStall.cuts(in: between)]
        #expect(cuts == [2, 1, 0])
        // One cut so far: the second still happens.
        let second = RoutineStall.drop(kit: barbell, visits: once)
        #expect(second?.sets == same(55, 8) && second?.choice == .lighter)
        #expect(second?.reason == "Three visits short of 60 lb × 8: down 8% to 55 lb. Repeat in Targets keeps 60 lb.")
        // Two cuts: hold the weight and say what to change.
        let held = RoutineStall.drop(kit: barbell, visits: twice)
        #expect(held?.sets == same(55, 8) && held?.choice == .repeatLast)
        #expect(held?.reason == "Cut twice since your last full visit: staying at 55 lb. Try 3 × 6, or swap the exercise in Edit.")
        // A full visit in between starts the count again.
        let after = RoutineStall.drop(kit: barbell, visits: between)
        #expect(after?.sets == same(50, 8))
        #expect(after?.reason == "Three visits short of 55 lb × 8: down 9% to 50 lb. Repeat in Targets keeps 55 lb.")
        // A whole history window of misses holds too, so the floor cannot
        // lapse once the earlier cuts are out of reach.
        #expect(RoutineStall.historyLimit == 24)
        let window = Array(repeating: m55, count: 21) + Array(repeating: m60, count: 3)
        #expect(RoutineStall.drop(kit: barbell, visits: window)?.reason ==
                "24 visits short of the targets: staying at 55 lb. Try 3 × 6, or swap the exercise in Edit.")
        #expect(RoutineStall.drop(kit: barbell, visits: Array(window.dropFirst()))?.sets == same(50, 8))
        let pairs = Array(repeating: visit(10, [12, 12, 12], [9, 8, 7]), count: 3) +
            Array(repeating: visit(15, [12, 12, 12], [10, 9, 8]), count: 3) + Array(repeating: visit(20, [12, 12, 12], [10, 9, 8]), count: 3)
        #expect(RoutineStall.drop(kit: dumbbells, visits: pairs)?.reason ==
                "Cut twice since your last full visit: staying at 10 lb. Try 3 × 10, or swap the exercise in Edit.")
    }

    @Test func routineHistoryHoldsAfterTwoCutsAtStart() throws {
        try withDefaults(poundsKit) {
            try withLiftHistory { _ in
                try withTrainingLog { _ in
                    let e = try #require(ExerciseLibrary.named("Bench Press"))
                    let lift = Lift.planned(e, scheme: "3 × 8", weight: 65)
                    var days = 27
                    for weight in [65, 60, 55] {
                        for _ in 0..<3 {
                            logVisit(lift, at: Date.now.addingTimeInterval(-Double(days) * 86_400), weight: weight, target: 8, did: [8, 7, 6])
                            days -= 3
                        }
                    }
                    #expect(LiftHistory.routineVisits(for: lift).count == 9)
                    let plan = try #require(WorkoutSession.planned(lift, readiness: nil).plan)
                    #expect(plan.sets == same(55, 8))
                    #expect(plan.choice == .repeatLast)
                    #expect(plan.reason == "Cut twice since your last full visit: staying at 55 lb. Try 3 × 6, or swap the exercise in Edit.")
                }
            }
        }
    }

    // MARK: B. Hypertrophy Block moves the weight

    @Test func aBlockDayIsCappedAtTwentySets() throws {
        #expect(ProgramEngine.blockDayCap == 20)
        let meso = try #require(ProgramCatalog.plan("meso"))
        let upper = meso.days[0].slots
        #expect(upper.map(\.lift) == ["Bench Press", "Barbell Row", "Incline DB Press", "Pull-Up", "Lateral Raise", "DB Curl"])
        #expect(upper[2].alt == "DB Bench Press")
        let weeks = (0..<4).map { ProgramEngine.blockDaySets(upper, week: $0, deload: false) }
        #expect(weeks == [[2, 2, 2, 2, 2, 2], [3, 3, 3, 3, 3, 3], [3, 3, 3, 3, 3, 3], [4, 4, 3, 3, 3, 3]])
        #expect(ProgramEngine.blockDaySets(upper, week: 4, deload: true) == [2, 2, 2, 2, 2, 2])
        #expect(ProgramEngine.blockDaySets(meso.days[1].slots, week: 3, deload: false) == [4, 4, 4, 4])
        let p = try #require(TrainingProgram.all.first { $0.id == "meso" })
        let run = ProgramProgress(program: p.id, perWeek: 4, started: TestDay.one)
        var hard = run
        hard.done = 12
        let day = try #require(ProgramEngine.day(meso, run: hard, inputs: .fresh))
        #expect(day.items.map(\.sets.count) == [4, 4, 3, 3, 3, 3])
    }

    private func blockRun(_ memory: SlotMemory, done: Int) -> (ProgramPlan, ProgramProgress, ProgramSlot) {
        let slot = ProgramSlot(lift: "Bench Press", sets: 2, scheme: .range(low: 6, high: 10), rest: 150)
        let plan = ProgramPlan(days: [ProgramDay(name: "Upper", slots: [slot])], weeks: 5, block: true)
        var run = ProgramProgress(program: "meso", perWeek: 1, started: TestDay.one)
        run.done = done
        run.memory[slot.key(slot.lift)] = memory
        return (plan, run, slot)
    }

    @Test func aSetTheBlockAddsStartsAtTheCurrentTarget() throws {
        var inputs = ProgramEngine.Inputs.fresh
        inputs.now = today
        let recent = try ago(2)
        inputs.lastWorkout = { _ in recent }
        let weekAgo = try ago(7)
        let two = SlotMemory(weight: 185, reps: [10, 10], hit: true, planned: 2, loadUnit: .lb, scoredAt: weekAgo,
                             targets: [10, 10], baseSets: 2)
        let added = blockRun(two, done: 1)
        let week2 = try #require(ProgramEngine.day(added.0, run: added.1, inputs: inputs))
        #expect(week2.items.first?.sets.map(\.weight) == [185, 185, 185])
        #expect(week2.items.first?.sets.map(\.reps) == [10, 10, 10])
        #expect(week2.open.slots.first?.progressReason == "The block adds sets · 2 → 3. Keep the same weight.")
        // Every set at the top of the range: the next weight, inside the block.
        let three = SlotMemory(weight: 185, reps: [10, 10, 10], hit: true, planned: 3, loadUnit: .lb, scoredAt: weekAgo,
                               targets: [10, 10, 10], baseSets: 2)
        let top = blockRun(three, done: 2)
        let week3 = try #require(ProgramEngine.day(top.0, run: top.1, inputs: inputs))
        #expect(week3.items.first?.sets.map(\.weight) == [190, 190, 190])
        #expect(week3.items.first?.sets.map(\.reps) == [6, 6, 6])
        #expect(week3.open.slots.first?.progressReason == "All targets met · 185 lb → 190 lb.")
    }

    @Test func theLighterWeekIsNotABreak() throws {
        let twoWeeks = try ago(14), weekOn = try later(7)
        let four = SlotMemory(weight: 185, reps: [10, 10, 10, 10], hit: true, planned: 4, loadUnit: .lb,
                              scoredAt: twoWeeks, targets: [10, 10, 10, 10], baseSets: 2)
        let next = blockRun(four, done: 5)
        #expect(ProgramCursor(done: 5, perWeek: 1, dayCount: 1, weeks: 5).cycle == 2)
        var inputs = ProgramEngine.Inputs.fresh
        inputs.now = today
        let day = try #require(ProgramEngine.day(next.0, run: next.1, inputs: inputs))
        let asked = try #require(day.open.slots.first)
        #expect(day.items.first?.sets.map(\.weight) == [190, 190])
        #expect(asked.reps == [6, 6])
        #expect(asked.recheck != true)
        #expect(asked.progressReason == "All targets met · 185 lb → 190 lb.")
        // Three weeks with no training at all is still a break.
        inputs.now = weekOn
        let away = try #require(ProgramEngine.day(next.0, run: next.1, inputs: inputs)?.open.slots.first)
        #expect(away.weight == 185 && away.reps == [10, 10] && away.recheck == true)
    }

    // MARK: D. Full Body, bands and body-weight ladders

    private let bandsKit = ProgramKit(barbell: false, stations: [], machines: false, dumbbells: false, bands: true)

    private func fullBody() throws -> TrainingProgram {
        try #require(TrainingProgram.all.first { $0.id == "fullBody" })
    }

    private func fullBodyDay(_ kit: ProgramKit, done: Int, goal: Int? = nil, gentle: Bool = false,
                             memory: [String: SlotMemory] = [:], perWeek: Int = 3,
                             now: Date? = nil, last: Date? = nil) throws -> ProgramDayPlan {
        let plan = try #require(ProgramCatalog.plan("fullBody"))
        var run = ProgramProgress(program: "fullBody", perWeek: perWeek, started: TestDay.one)
        run.done = done
        run.gentle = gentle ? true : nil
        run.memory = memory
        var inputs = ProgramEngine.Inputs.fresh
        inputs.kit = kit
        inputs.goal = goal
        if let now { inputs.now = now }
        inputs.lastWorkout = { _ in last }
        return try #require(ProgramEngine.day(plan, run: run, inputs: inputs))
    }

    private func described(_ day: ProgramDayPlan) -> [String] {
        day.items.map { "\($0.lift.name) \($0.sets.count)×\($0.sets.first?.reps ?? 0)@\($0.sets.first?.weight ?? -1)" }
    }

    @Test func aBandIsLoggedByLevel() throws {
        #expect(Equipment(kit: "Band") == .band && !Equipment.band.hasWeight)
        #expect(Equipment.band.filterGroup == .bodyweight && Equipment.band.glyph == .bands)
        #expect(BandLevel.text(2) == "Band 2 · light" && BandLevel.instruction(3) == "Use band 3 (medium).")
        let clamped: [Int] = [BandLevel.clamp(0), BandLevel.clamp(9)]
        #expect(clamped == [1, 5])
        let nudged: [Int] = [Loading.nudge(2, up: true, .band), Loading.nudge(5, up: true, .band), Loading.nudge(1, up: false, .band)]
        #expect(nudged == [3, 5, 1])
        #expect(Loading.step(.band) == 1)
        let row = try #require(ExerciseLibrary.named("Band Row"))
        #expect(row.equipment == .band && Loading.start(row) == 1 && row.startWeight == 1)
        let lift = Lift.fresh(row)
        #expect(lift.today == 1 && lift.weightText(3) == "Band 3 · medium")
        #expect(lift.load(of: entry(3, 12)) == 0)
        let inputs = ProgramEngine.Inputs.fresh
        let steps: [Int?] = [ProgramEngine.snap(7, row, inputs), ProgramEngine.heavier(2, row, inc: 0, inputs),
                             ProgramEngine.heavier(5, row, inc: 0, inputs), ProgramEngine.lighterStep(3, row, inputs),
                             ProgramEngine.lighterStep(1, row, inputs), ProgramEngine.start(row, reps: 10, inputs)]
        #expect(steps == [5, 3, nil, 2, nil, 1])
        #expect(!ProgramKit.dumbbellsOnly.allows(row) && bandsKit.allows(row) && ProgramKit.gym.allows(row))
        // A band lift has no routine progression yet: in a routine it repeats.
        #expect(!Progression.supportsRoutine(lift))
    }

    @Test func theNewLiftsAreInTheLibraryWithGuidesMusclesAndFigures() throws {
        let added: [(String, Equipment)] = [
            ("Bodyweight Squat", .bodyweight), ("Split Squat", .bodyweight), ("Reverse Lunge", .bodyweight),
            ("Glute Bridge", .bodyweight), ("Couch Hip Thrust", .bodyweight), ("Single-Leg Glute Bridge", .bodyweight),
            ("Incline Push-Up", .bodyweight), ("Decline Push-Up", .bodyweight), ("Close-Grip Push-Up", .bodyweight),
            ("Pike Push-Up", .bodyweight), ("Negative Pull-Up", .bodyweight), ("Plank", .bodyweight), ("Calf Raise", .bodyweight),
            ("Band Row", .band), ("Band Pulldown", .band), ("Band Overhead Press", .band), ("Band Curl", .band),
            ("Band Lateral Raise", .band), ("Band Pull-Apart", .band),
        ]
        for (name, kit) in added {
            let e = try #require(ExerciseLibrary.named(name), "\(name)")
            #expect(e.equipment == kit, "\(name)")
            #expect(LiftHowTo.hasGuide(name), "\(name)")
            #expect(LiftFigures.byName[name] != nil, "\(name)")
            #expect(MuscleTargets.of(lift: name)?.primary.isEmpty == false, "\(name)")
        }
        // A hanging lift needs a bar; the rest need no station.
        let negative = try #require(ExerciseLibrary.named("Negative Pull-Up"))
        #expect(!ProgramKit.dumbbellsOnly.allows(negative) && ProgramKit.gym.allows(negative))
        #expect(ProgramLadders.next(after: "Incline Push-Up") == "Push-Up" && ProgramLadders.next(after: "Decline Push-Up") == nil)
        #expect(ProgramLadders.next(after: "Glute Bridge") == "Couch Hip Thrust")
        #expect(ProgramLadders.next(after: "Assisted Pull-Up") == "Negative Pull-Up")
        #expect(ProgramLadders.next(after: "Bodyweight Squat") == "Split Squat")
    }

    @Test func fullBodyNamesItsLiftForEveryKit() throws {
        let p = try fullBody()
        #expect(p.level == "Beginner" && p.days == 2...3 && p.needs == .anyKit)
        #expect(p.calendar(perWeek: 2) == Array("A--B---") && p.calendar(perWeek: 3) == Array("A-B-C--"))
        let expected: [(ProgramKit, [[String]])] = [
            (.gym, [["Leg Press 3×8@20", "Machine Chest Press 3×8@20", "Seated Cable Row 3×8@10", "DB Romanian Deadlift 2×10@5",
                     "Cable Curl 2×12@10", "Tricep Pushdown 2×12@10"],
                    ["DB Romanian Deadlift 3×8@5", "Machine Shoulder Press 3×8@20", "Lat Pulldown 3×8@10", "DB Reverse Lunge 2×8@5",
                     "Lateral Raise 2×12@5", "Face Pull 2×12@10"],
                    ["Goblet Squat 3×10@5", "Incline DB Press 3×8@5", "Machine Row 3×10@20", "DB Hip Thrust 2×10@5",
                     "Machine Calf Raise 2×12@20", "Cable Crunch 2×12@10"]]),
            (.dumbbellsOnly, [["Goblet Squat 3×8@5", "DB Floor Press 3×8@5", "Bent-Over DB Row 3×8@5", "DB Romanian Deadlift 2×10@5",
                               "DB Curl 2×12@5", "Overhead DB Extension 2×12@5"],
                              ["DB Romanian Deadlift 3×8@5", "Standing DB Press 3×8@5", "Bent-Over DB Row 3×8@5",
                               "DB Reverse Lunge 2×8@5", "Lateral Raise 2×12@5", "Rear Delt Fly 2×12@5"],
                              ["Goblet Squat 3×10@5", "Incline Push-Up 3×6@0", "Bent-Over DB Row 3×10@5", "Single-Leg DB RDL 2×10@5",
                               "DB Calf Raise 2×12@5", "Plank 2×20@0"]]),
            (.dumbbellsAndBench, [["Goblet Squat 3×8@5", "DB Bench Press 3×8@5", "Single-Arm DB Row 3×8@5",
                                   "DB Romanian Deadlift 2×10@5", "DB Curl 2×12@5", "Overhead DB Extension 2×12@5"],
                                  ["DB Romanian Deadlift 3×8@5", "Seated DB Press 3×8@5", "Bent-Over DB Row 3×8@5",
                                   "DB Reverse Lunge 2×8@5", "Lateral Raise 2×12@5", "Rear Delt Fly 2×12@5"],
                                  ["Bulgarian Split Squat 3×10@5", "Incline Push-Up 3×6@0", "Bent-Over DB Row 3×10@5",
                                   "DB Hip Thrust 2×10@5", "DB Calf Raise 2×12@5", "Plank 2×20@0"]]),
            (bandsKit, [["Bodyweight Squat 3×10@0", "Incline Push-Up 3×6@0", "Band Row 3×8@1", "Glute Bridge 2×10@0",
                         "Band Curl 2×12@1", "Close-Grip Push-Up 2×6@0"],
                        ["Single-Leg Glute Bridge 3×10@0", "Band Overhead Press 3×8@1", "Band Pulldown 3×8@1",
                         "Reverse Lunge 2×10@0", "Band Lateral Raise 2×12@1", "Band Pull-Apart 2×12@1"],
                        ["Split Squat 3×10@0", "Incline Push-Up 3×6@0", "Band Row 3×10@1", "Couch Hip Thrust 2×10@0",
                         "Calf Raise 2×10@0", "Plank 2×20@0"]]),
        ]
        for (kit, days) in expected {
            #expect(kit.fits(p))
            for (i, names) in days.enumerated() {
                let day = try fullBodyDay(kit, done: i)
                #expect(described(day) == names, "\(day.name)")
                // A kit-column stand-in is the slot's own lift, not a replacement.
                #expect(day.note?.contains("replaces") != true)
            }
        }
        // No bands, no dumbbells, no gym: nothing to row with.
        #expect(!ProgramKit(barbell: false, stations: [], machines: false, dumbbells: false).fits(p))
        // Two days a week: A and B.
        let two = try (0..<3).map { try fullBodyDay(.gym, done: $0, perWeek: 2).name }
        #expect(two == ["Full body · A", "Full body · B", "Full body · A"])
        let plan = try #require(ProgramCatalog.plan("fullBody"))
        for day in plan.days {
            for slot in day.slots {
                for name in slot.kits?.all ?? [] { #expect(ExerciseLibrary.named(name) != nil, "\(name)") }
            }
        }
    }

    @Test func fullBodyRepsFollowTheGoalAndTheGentleStart() throws {
        let byGoal: [Int?: [String]] = [
            0: ["Leg Press 3×5@20", "Machine Chest Press 3×5@20", "Seated Cable Row 3×5@10"],
            1: ["Leg Press 3×6@20", "Machine Chest Press 3×6@20", "Seated Cable Row 3×6@10"],
            2: ["Leg Press 3×8@20", "Machine Chest Press 3×8@20", "Seated Cable Row 3×8@10"],
            3: ["Leg Press 3×8@20", "Machine Chest Press 3×8@20", "Seated Cable Row 3×8@10"],
        ]
        for (goal, names) in byGoal {
            let shown = described(try fullBodyDay(.gym, done: 0, goal: goal))
            #expect(Array(shown.prefix(3)) == names, "\(String(describing: goal))")
        }
        // Body-weight lifts keep their own ranges; a band main lift follows the goal.
        let strength = described(try fullBodyDay(bandsKit, done: 0, goal: 0))
        #expect(strength == ["Bodyweight Squat 3×10@0", "Incline Push-Up 3×6@0", "Band Row 3×5@1", "Glute Bridge 2×10@0",
                             "Band Curl 2×12@1", "Close-Grip Push-Up 2×6@0"])
        // The gentle start: 2 sets of 10 to 15 for six weeks, then as written.
        #expect(FullBodyRules.gentleSets == 2 && FullBodyRules.gentleWeeks == 6)
        let gentleA = described(try fullBodyDay(.gym, done: 0, gentle: true))
        let gentleC = described(try fullBodyDay(.gym, done: 2, gentle: true))
        let weekSeven = described(try fullBodyDay(.gym, done: 18, gentle: true))
        #expect(gentleA == ["Leg Press 2×10@20", "Machine Chest Press 2×10@20", "Seated Cable Row 2×10@10",
                            "DB Romanian Deadlift 2×10@5", "Cable Curl 2×10@10", "Tricep Pushdown 2×10@10"])
        #expect(gentleC == ["Goblet Squat 2×10@5", "Incline DB Press 2×10@5", "Machine Row 2×10@20", "DB Hip Thrust 2×10@5",
                            "Machine Calf Raise 2×10@20", "Cable Crunch 2×10@10"])
        #expect(weekSeven == ["Leg Press 3×8@20", "Machine Chest Press 3×8@20", "Seated Cable Row 3×8@10",
                              "DB Romanian Deadlift 2×10@5", "Cable Curl 2×12@10", "Tricep Pushdown 2×12@10"])
        // The switch, on the program you are on, between workouts.
        try withProgramRun { defaults in
            let p = try fullBody()
            defaults.set(p.name, forKey: ProgramRun.selectionKey)
            ProgramRun.start(p, perWeek: 3)
            #expect(ProgramRun.setGentle(true, for: p))
            #expect(ProgramRun.saved?.gentle == true)
            #expect(ProgramRun.setGentle(false, for: p))
            #expect(ProgramRun.saved?.gentle == nil)
            let other = try #require(TrainingProgram.all.first { $0.id == "dbFull" })
            #expect(!ProgramRun.setGentle(true, for: other))
        }
    }

    @Test func bodyWeightLiftsClimbTheirLadderAndBandsTheirLevels() throws {
        let twoAgo = try ago(2), oneAgo = try ago(1)
        let incline = SlotMemory(weight: 0, reps: [12, 12, 12], hit: true, planned: 3, loadUnit: .lb, scoredAt: twoAgo,
                                 targets: [12, 12, 12], baseSets: 3)
        let up = try fullBodyDay(bandsKit, done: 0, memory: ["range 6-12|Incline Push-Up": incline], now: today, last: twoAgo)
        let push = up.open.slots[1]
        #expect(push.key == "range 6-12|Push-Up")
        #expect(up.items[1].lift.name == "Push-Up" && up.items[1].sets.map(\.reps) == [6, 6, 6])
        #expect(push.ladder == "Every set reached the top on Incline Push-Up. Now Push-Up.")
        #expect(ProgramEngine.coachingLine(push) ==
                "Every set reached the top on Incline Push-Up. Now Push-Up. Try an easy set. Go lighter or skip if needed.")
        // Two visits under the range on the next rung: back one.
        let failed = SlotMemory(weight: 0, reps: [3, 2, 1], hit: false, planned: 3, misses: 2, retry: [6, 6, 6], loadUnit: .lb,
                                scoredAt: oneAgo, targets: [6, 6, 6], baseSets: 3, belowRange: 2)
        let back = try fullBodyDay(bandsKit, done: 0, memory: ["range 6-12|Incline Push-Up": incline, "range 6-12|Push-Up": failed],
                                   now: today, last: oneAgo)
        #expect(back.items[1].lift.name == "Incline Push-Up" && back.items[1].sets.map(\.reps) == [12, 12, 12])
        #expect(ProgramEngine.coachingLine(back.open.slots[1]) ==
                "Back to Incline Push-Up: 2 visits under the range on Push-Up. All targets met. Repeat within the available steps and rep range.")
        // A band: reps to the top, then the next band.
        let row = SlotMemory(weight: 1, reps: [12, 12, 12], hit: true, planned: 3, loadUnit: .lb, scoredAt: twoAgo,
                             targets: [12, 12, 12], baseSets: 3)
        let next = try fullBodyDay(bandsKit, done: 0, memory: ["range 8-12|Band Row": row], now: today, last: twoAgo)
        let band = next.open.slots[2]
        #expect(next.items[2].sets.map(\.weight) == [2, 2, 2] && next.items[2].sets.map(\.reps) == [8, 8, 8])
        #expect(band.band == 2)
        #expect(band.progressReason == "All targets met · Band 1 · extra light → Band 2 · light.")
        #expect(ProgramEngine.coachingLine(band) == "Use band 2 (light). All targets met · Band 1 · extra light → Band 2 · light.")
        var top = row
        top.weight = 5
        let strongest = try fullBodyDay(bandsKit, done: 0, memory: ["range 8-12|Band Row": top], now: today, last: twoAgo)
        #expect(strongest.items[2].sets.map(\.weight) == [5, 5, 5] && strongest.items[2].sets.map(\.reps) == [12, 12, 12])
        // A timed hold: seconds in the reps.
        let c = try fullBodyDay(bandsKit, done: 2)
        let plank = c.open.slots[5]
        #expect(c.items[5].lift.name == "Plank" && c.items[5].sets.map(\.reps) == [20, 20] && plank.timed == true)
        #expect(ProgramEngine.coachingLine(plank) ==
                "Hold for the seconds shown and log the seconds as reps. Try an easy set. Go lighter or skip if needed.")
    }

    // MARK: C. Retired programs

    @Test func retiredProgramsAreGoneAndTheirSavedRunsStillRead() throws {
        #expect(TrainingProgram.all.map(\.id) == ["waves", "powerUL", "novice", "ppl", "meso", "dbFull", "dbUL", "dbPPL", "fullBody"])
        for (id, name) in TrainingProgram.retired {
            #expect(TrainingProgram.named(name) == nil, "\(name)")
            #expect(ProgramCatalog.plan(id) == nil, "\(id)")
        }
        // A run saved under a retired program, with tier, weekly and ladder slots in an edited day.
        let old = #"""
        {"program":"tiered","done":7,"perWeek":3,"started":800000000,
         "memory":{"tier 1|Back Squat":{"weight":135,"reps":[3,3,3,3,3],"hit":true,"planned":5,"misses":0,"stage":0,"scoreVersion":1}},
         "edits":{"0":{"name":"Squat and bench","slots":[
           {"lift":"Back Squat","sets":5,"scheme":{"tier":{"_0":1}},"rest":180,"inc":10},
           {"lift":"Bench Press","sets":5,"scheme":{"week":{"_0":"volume"}},"rest":180,"inc":5},
           {"lift":"Bench Press","sets":3,"scheme":{"ladder":{"of":"Bench Press","sets":[{"percent":95,"reps":1,"allOut":true}]}},"rest":150,"inc":0}]}}}
        """#
        let run = try JSONDecoder().decode(ProgramProgress.self, from: Data(old.utf8))
        #expect(run.program == "tiered" && run.done == 7 && run.memory.count == 1 && run.edits["0"]?.slots.count == 3)
        #expect(run.gentle == nil)
        try withProgramRun { defaults in
            defaults.set(Data(old.utf8), forKey: ProgramRun.key)
            defaults.set("Tiered LP", forKey: ProgramRun.selectionKey)
            #expect(ProgramRun.saved?.program == "tiered")
            // The selection reads as no program (your own plan).
            #expect(TrainingProgram.named(defaults.string(forKey: ProgramRun.selectionKey) ?? "") == nil)
            // Choosing a program shelves the old run, intact.
            let p = try fullBody()
            ProgramRun.choose(p)
            #expect(ProgramRun.saved?.program == "fullBody")
            #expect(ProgramRun.shelf["tiered"]?.done == 7)
        }
        try withDefaults([TodayWorkout.programKey: "Volume and Intensity Week"]) {
            #expect(TodayWorkout.chosenProgram == nil)
        }
    }

    // MARK: E. The picker and F. catalogue minutes

    @Test func thePickerGivesFullBodyAtTwoOrThreeDays() throws {
        let gym = ProgramKit.gym
        let picks: [(Int, Int, Int, String?)] = [
            (0, 0, 3, "novice"), (1, 0, 3, "fullBody"), (2, 0, 2, "fullBody"), (1, 1, 3, "fullBody"), (2, 2, 2, "fullBody"),
            (3, 1, 3, "fullBody"), (0, 1, 3, "novice"), (0, 2, 3, "novice"), (0, 2, 5, "meso"), (0, 2, 2, "novice"),
        ]
        for (goal, experience, days, id) in picks {
            #expect(ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: gym.fits)?.id == id,
                    "\(goal) \(experience) \(days)")
        }
        // Bands and body weight: Full Body at 2 or 3 days for every goal and experience, a shorter option otherwise.
        for goal in 0...3 {
            for experience in 0...2 {
                for days in 2...6 {
                    let p = ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: bandsKit.fits)
                    if days <= 3 {
                        #expect(p?.id == "fullBody", "\(goal) \(experience) \(days)")
                    } else {
                        #expect(p == nil)
                        #expect(ProgramChoice.alternative(goal: goal, experience: experience, days: days, fits: bandsKit.fits)?.id == "fullBody")
                    }
                }
            }
        }
        #expect(ProgramChoice.beginnerPrograms.contains("fullBody"))
    }

    @Test func catalogueMinutesAreTheComputedEstimate() throws {
        for id in ["fullBody", "meso"] {
            let p = try #require(TrainingProgram.all.first { $0.id == id })
            #expect(p.minutes == 45, "\(id)")
            #expect(ProgramMinutes.estimate(p) == p.minutes, "\(id)")
        }
    }
}
#endif
