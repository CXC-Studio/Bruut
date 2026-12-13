#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Earlier histories remain readable without restoring retired advice.
@MainActor
@Suite("Legacy training and step records")
struct ReadinessScoreTests {
    @Test func stepGoalsDoNotChangeFromLegacySleepFlags() {
        #expect(StepGoal.goal(floor: 8_000, kind: .lowSleep).goal == 8_000)
        #expect(StepGoal.todayKind(sick: false, legsRecovering: false) == .normal)
        #expect(StepGoal.todayKind(sick: false, legsRecovering: true) == .normal)
        #expect(StepGoal.todayKind(sick: false, legsRecovering: true, adjustAfterLegs: true) == .legDay)
        #expect(StepGoal.todayKind(sick: true, legsRecovering: true) == .sick)
    }

    @Test func aHoldDayIsNeutralEvenWhenComplete() {
        let hold = Prescribed(slot: 0, key: "fixed 5|Back Squat", kind: .linear, weight: 135, reps: [5, 5],
                              eased: true, amber: true)
        let made: [DoneSet] = (0..<2).map { DoneSet(position: $0, weight: 135, reps: 5) }
        #expect(ProgramRules.remember(hold, done: made, before: nil) == nil)
        let missed: [DoneSet] = [DoneSet(position: 0, weight: 135, reps: 5), DoneSet(position: 1, weight: 135, reps: 3)]
        #expect(ProgramRules.remember(hold, done: missed, before: nil) == nil)
        // A Back off day or a lighter week never counts, even made.
        let red = Prescribed(slot: 0, key: "fixed 5|Back Squat", kind: .linear, weight: 120, reps: [5, 5], eased: true)
        #expect(ProgramRules.remember(red, done: made, before: nil) == nil)
    }

    @Test func aProgramOnHoldIsMarkedTemporary() throws {
        let p = try #require(TrainingProgram.all.first { $0.id == "dbFull" })
        let plan = try #require(ProgramCatalog.plan(p.id))
        let inputs = ProgramEngine.Inputs(kit: .dumbbellsOnly, readiness: .amber, estimate: { _ in nil }, rack: .standard,
                                          stack: { $0 == .machine ? 10 : 5 })
        let run = ProgramProgress(program: p.id, perWeek: 3, started: TestDay.one)
        let day = try #require(ProgramEngine.day(plan, run: run, inputs: inputs))
        let first = try #require(day.open.slots.first)
        #expect(first.eased)
        #expect(first.amber == true)
    }

    /// A program day saved before Hold days could count reads as it did.
    @Test func aRunSavedBeforeHoldDaysCountedStillReads() throws {
        let old = """
        {"program":"dbFull","done":2,"perWeek":3,"started":800000000,
         "memory":{"range 8-12|Goblet Squat":{"weight":20,"reps":[10,9,9],"hit":false,"planned":3,"misses":0,"stage":0}},
         "edits":{},
         "open":{"session":2,"slots":[{"slot":0,"key":"range 8-12|Goblet Squat","kind":"range","weight":20,"reps":[8,8],
                 "stage":0,"eased":true,"lower":true}]}}
        """
        let run = try JSONDecoder().decode(ProgramProgress.self, from: Data(old.utf8))
        #expect(run.done == 2)
        #expect(run.memory["range 8-12|Goblet Squat"]?.weight == 20)
        let slot = try #require(run.open?.slots.first)
        #expect(slot.amber == nil)
        // An old eased day still never counts.
        let made: [DoneSet] = (0..<2).map { DoneSet(position: $0, weight: 20, reps: 12) }
        #expect(ProgramRules.remember(slot, done: made, before: nil) == nil)
    }
}
#endif
