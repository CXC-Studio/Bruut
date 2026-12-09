#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Readiness against your own normal: sleep judged against the sleep you
/// usually get, two weeks of nights before there's a score, and a Hold day
/// that can't freeze a program.
@MainActor
@Suite("Readiness")
struct ReadinessScoreTests {
    private func night(_ back: Int, sleep: Double, hrv: Double? = 60, resting: Double? = 58) -> Night {
        let day = Calendar.current.date(byAdding: .day, value: -back, to: Calendar.current.startOfDay(for: TestDay.three)) ?? TestDay.three
        return Night(date: day, sleep: sleep, hrv: hrv, restingHR: resting)
    }

    /// Someone who always sleeps six and a half hours, on a night like all
    /// the others, is Ready. Against a fixed 7 hours it was Hold, every day.
    @Test func sleepCountsAgainstYourOwnNormal() {
        let usual = (1...20).map { night($0, sleep: 6.5) }
        let score = Recovery.score(night(0, sleep: 6.5), baseline: usual)
        #expect(score == 73)
        #expect(ReadinessBand(score: score) == .ready)
        // An hour under your normal still counts against the day.
        #expect(Recovery.score(night(0, sleep: 5.5), baseline: usual) == 65)
        // And an hour over it for the day.
        #expect(Recovery.score(night(0, sleep: 7.5), baseline: usual) == 81)
    }

    @Test func aNormalNeedsTwoWeeksOfNights() {
        #expect(Recovery.baselineNeeded == 14)
        let nights = (0..<15).reversed().map { night($0, sleep: 7) }
        let scored = Recovery.scores(nights)
        // Only the night with two weeks before it gets a score.
        #expect(scored.count == 1)
        #expect(Recovery.scores(Array(nights.dropLast())).isEmpty)
    }

    /// A Hold day keeps the weights and drops sets. Every rep made still
    /// moves the lift on; a miss on it never counts.
    @Test func aHoldDayThatHitsCountsAndOneThatMissesDoesNot() throws {
        let hold = Prescribed(slot: 0, key: "fixed 5|Back Squat", kind: .linear, weight: 135, reps: [5, 5],
                              eased: true, amber: true)
        let made: [DoneSet] = (0..<2).map { DoneSet(position: $0, weight: 135, reps: 5) }
        let m = try #require(ProgramRules.remember(hold, done: made, before: nil))
        #expect(m.hit)
        #expect(ProgramRules.linear(m, inc: 10, limit: 3) == 145)
        let missed: [DoneSet] = [DoneSet(position: 0, weight: 135, reps: 5), DoneSet(position: 1, weight: 135, reps: 3)]
        #expect(ProgramRules.remember(hold, done: missed, before: nil) == nil)
        // A Back off day or a lighter week never counts, even made.
        let red = Prescribed(slot: 0, key: "fixed 5|Back Squat", kind: .linear, weight: 120, reps: [5, 5], eased: true)
        #expect(ProgramRules.remember(red, done: made, before: nil) == nil)
    }

    @Test func aProgramOnHoldStillMovesOn() throws {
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
