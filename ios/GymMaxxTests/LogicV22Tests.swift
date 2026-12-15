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
        #expect([second.misses, second.belowRange] == [2, 2])
        #expect([third.misses, third.belowRange] == [3, 3])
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
        #expect([RoutineStall.cuts(in: twice), RoutineStall.cuts(in: once), RoutineStall.cuts(in: between)] == [2, 1, 0])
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
}
#endif
