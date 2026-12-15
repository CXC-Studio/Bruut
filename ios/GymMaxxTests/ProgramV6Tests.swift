#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Program choices, dose and comparable work")
struct ProgramV6Tests {
    private func program(_ id: String) throws -> TrainingProgram {
        try #require(TrainingProgram.all.first { $0.id == id })
    }

    @Test func twoDaysKeepTheRotationAndCountRowsOnce() throws {
        let novice = try program("novice")
        let run = ProgramProgress(program: "novice", perWeek: 2, started: .now)
        let week = ProgramWeekPlan(program: novice, run: run, inputs: .fresh)
        #expect(week.total == 12)
        #expect(week.days.map(\.sets) == [6, 6])
        let chest = try #require(week.exposures.first { $0.muscle == .chest })
        let triceps = try #require(week.exposures.first { $0.muscle == .triceps })
        #expect(chest.direct == 2)
        #expect(triceps.direct == 0)
        #expect(triceps.secondary == 4)
        let bells = try program("dbFull")
        var cursor = ProgramProgress(program: "dbFull", perWeek: 2, started: .now)
        var totals: [Int] = []
        for i in 0..<3 {
            cursor.done = i * 2
            let pair = ProgramWeekPlan(program: bells, run: cursor, inputs: .fresh)
            totals.append(pair.total)
        }
        #expect(totals == [37, 36, 37])
        #expect(bells.calendar(perWeek: 2) == Array("A--B---"))
    }

    @Test func noMatchKeepsAnEditableStarter() throws {
        let floor = ProgramKit(barbell: false, stations: [], machines: false, dumbbells: false)
        #expect(TrainingProgram.all.allSatisfy { !floor.fits($0) })
        let starter = ProgramEngine.starterLifts(kit: floor)
        #expect(starter.map(\.name) == ["Push-Up"])
        #expect(starter.first?.today == 0)
        let home = ProgramKit(barbell: true, stations: [.rack, .bench], machines: false)
        // Build 22: Volume and Intensity Week is retired; Hypertrophy Block also has chin-ups.
        let plan = try program("meso")
        #expect(!home.fits(plan))
        var hanging = home
        hanging.pullUpBar = true
        #expect(hanging.fits(plan))
        let match = ProgramChoice.pick(goal: 0, experience: 0, days: 5, fits: hanging.fits)
        #expect(match == nil)
        let option = ProgramChoice.alternative(goal: 0, experience: 0, days: 5, fits: hanging.fits)
        #expect(option?.id == "dbUL")
        let upperLower = try program("dbUL")
        #expect(ProgramChoice.needsReview(upperLower, experience: 0))
        #expect(!ProgramChoice.needsReview(upperLower, experience: 1))
        let run = ProgramProgress(program: upperLower.id, perWeek: 4, started: .now)
        let workload = ProgramWeekPlan(program: upperLower, run: run, inputs: .fresh)
        #expect(workload.total == 70)
    }

    @Test func aGapHoldsUndatedAndFutureScoresButAllowsRequalification() throws {
        let slot = ProgramSlot(lift: "Bench Press", sets: 2, scheme: .fixed(reps: 5), rest: 180, inc: 5)
        let key = slot.key(slot.lift)
        let plan = ProgramPlan(days: [ProgramDay(name: "Bench", slots: [slot])])
        var inputs = ProgramEngine.Inputs.fresh
        let today = Date(timeIntervalSince1970: 1_790_000_000)
        inputs.now = today
        var run = ProgramProgress(program: "novice", perWeek: 2, started: today)
        let undated = SlotMemory(weight: 100, reps: [5, 5], hit: true, planned: 2, loadUnit: .lb)
        run.memory[key] = undated
        let old = try #require(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first)
        #expect(old.weight == 100)
        #expect(old.recheck == true)
        for age in [-1, 0, 13, 14, 17] {
            run.memory[key]?.scoredAt = TrainingLog.calendar.date(byAdding: .day, value: -age, to: today)
            let ask = try #require(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first)
            let expected = (0..<14).contains(age) ? 105 : 100
            #expect(ask.weight == expected)
        }
        let rows = (0..<2).map { DoneSet(position: $0, weight: 100, reps: 5) }
        run.memory[key] = ProgramRules.remember(old, done: rows, before: undated, scoredAt: today)
        let earned = try #require(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first)
        #expect(earned.weight == 105)
        #expect(earned.progressReason?.contains("All targets met") == true)
    }

    @Test func trialWeightsAndTopSetsNeedSeparateEvidence() throws {
        let e = try #require(ExerciseLibrary.named("Bench Press"))
        var inputs = ProgramEngine.Inputs.fresh
        inputs.estimate = { _ in 120 }
        #expect(ProgramEngine.start(e, reps: 6, inputs) == 95)
        inputs.estimate = { _ in 20 }
        inputs.returnCeiling = { _ in 135 }
        #expect(ProgramEngine.start(e, reps: 6, inputs) == 0)
        // Build 22: High-Volume TM is retired. Its heavy and second ladders,
        // as a run's edited days can still hold them.
        func steps(_ list: [(Int, Int)], allOut: Set<Int> = []) -> [LadderSet] {
            list.enumerated().map { i, s in LadderSet(percent: s.0, reps: s.1, allOut: allOut.contains(i)) }
        }
        let heavy = steps([(75, 5), (85, 3), (95, 1), (90, 3), (85, 3), (80, 3), (75, 5), (70, 5), (65, 5)], allOut: [2, 8])
        let second70 = steps([(50, 6), (60, 5), (70, 3), (70, 5), (70, 7), (70, 4), (70, 6), (70, 8)])
        let second60 = steps([(40, 6), (50, 5), (60, 3), (60, 5), (60, 7), (60, 4), (60, 6), (60, 8)])
        let plan = ProgramPlan(days: [
            ProgramDay(name: "Bench · heavy", slots: [
                ProgramSlot(lift: "Bench Press", sets: heavy.count, scheme: .ladder(of: "Bench Press", sets: heavy), rest: 150),
                ProgramSlot(lift: "Standing OHP", sets: second70.count, scheme: .ladder(of: "Standing OHP", sets: second70), rest: 90),
            ]),
            ProgramDay(name: "Squat · heavy", slots: [
                ProgramSlot(lift: "Back Squat", sets: heavy.count, scheme: .ladder(of: "Back Squat", sets: heavy), rest: 180),
            ]),
            ProgramDay(name: "Press · heavy", slots: [
                ProgramSlot(lift: "Standing OHP", sets: heavy.count, scheme: .ladder(of: "Standing OHP", sets: heavy), rest: 150),
                ProgramSlot(lift: "Close-Grip Bench", sets: second60.count, scheme: .ladder(of: "Bench Press", sets: second60), rest: 90),
            ]),
        ], trims: true)
        var run = ProgramProgress(program: "custom", perWeek: 3, started: .now)
        let day = try #require(ProgramEngine.day(plan, run: run, inputs: .fresh))
        #expect(day.items.first?.topRow?.reps == 1)
        #expect(day.items.first?.sets.contains(where: \.allOut) == false)
        run.done = 2
        run.memory["tm|Bench Press"] = SlotMemory(weight: 300, reps: [], hit: false)
        let next = try #require(ProgramEngine.day(plan, run: run, inputs: .fresh))
        let secondary = next.open.slots[1]
        #expect(secondary.key == "tm|Close-Grip Bench")
        #expect(secondary.trainingMax == 45)
        #expect(secondary.testSet == nil)
    }
}
#endif
