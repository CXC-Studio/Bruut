#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// What counts as a record, and that a record set logged through the
/// session (in the logger or from the Lock Screen) is queued for its gold
/// drop. The rule: against a lift with history, a set is a record when it's
/// heavier than ever, or has more reps than ever at that weight or heavier. Beating only last time is not a record (it
/// gets the quiet "Up on last time" note). A lift's first workout is its
/// baseline: no records.
@MainActor
@Suite("Record rule and the record drop", .serialized)
struct RecordRuleTests {
    private func open(_ weight: Int, _ reps: Int) -> SetEntry {
        SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
    }

    /// The bench with these sessions saved, as the logger prepares it.
    private func benchWith(_ sessions: [[(Int, Int)]]) -> Lift {
        let days = [TestDay.one, TestDay.two, TestDay.three]
        var sets: [LoggedSet] = []
        for (d, session) in sessions.enumerated() {
            for (i, s) in session.enumerated() { sets.append(logged("Bench Press", days[d], i, s.0, s.1)) }
        }
        LiftHistory.add(sets)
        return LiftHistory.apply(newBench())
    }

    private func beats(_ s: SetEntry, _ lift: Lift) -> Bool {
        LiftHistory.beats(s, lift: lift, best: LiftHistory.seed(lift))
    }

    // MARK: The rule

    @Test func bothSidesCountWhenRestoringRepRecords() {
        withLiftHistory { _ in
            var old = logged("Bench Press", TestDay.one, 0, 50, 12)
            old.repsRight = 6
            LiftHistory.add([old])
            var lift = newBench()
            lift.unilateral = true
            let prepared = LiftHistory.apply(lift)
            var improved = entry(50, 8)
            improved.repsRight = 8
            #expect(beats(improved, prepared))
            improved.repsRight = 6
            #expect(!beats(improved, prepared))
        }
    }

    @Test func heavierThanEverIsARecord() {
        withLiftHistory { _ in
            let lift = benchWith([[(185, 5), (185, 5)]])
            #expect(beats(entry(190, 1), lift))
        }
    }

    @Test func moreRepsThanEverAtAWeightIsARecord() {
        withLiftHistory { _ in
            let lift = benchWith([[(185, 5)]])
            #expect(beats(entry(185, 6), lift))
            #expect(!beats(entry(185, 5), lift))
        }
    }

    /// Beyond ten reps there's no estimated max, so this only counts with
    /// the reps rule: the most ever at 135 or heavier was 10.
    @Test func moreRepsAtALighterWeightCountsPastTenReps() {
        withLiftHistory { _ in
            let lift = benchWith([[(185, 5), (135, 10)]])
            #expect(beats(entry(135, 12), lift))
            // A heavier set already had more reps: 155 × 4 doesn't beat 185 × 5.
            #expect(!beats(entry(155, 4), lift))
        }
    }

    @Test func estimateCannotOverrideABetterHighRepSet() {
        withLiftHistory { _ in
            let lift = benchWith([[(135, 5)], [(185, 12)]])
            #expect(!beats(entry(185, 10), lift))
        }
    }

    @Test func beatingOnlyLastTimeIsNotARecord() {
        withLiftHistory { _ in
            // Best 200 × 5, last time 185 × 5; today 190 × 5.
            let lift = benchWith([[(200, 5)], [(185, 5)]])
            #expect(!beats(entry(190, 5), lift))
        }
    }

    @Test func aLiftsFirstWorkoutIsItsBaseline() {
        withLiftHistory { _ in
            let lift = LiftHistory.apply(newBench())
            #expect(!beats(entry(300, 5), lift))
        }
    }

    @Test func theFrontierKeepsOnlyUnbeatenSets() {
        var f: [RepPoint] = []
        for p in [RepPoint(weight: 185, reps: 5), RepPoint(weight: 135, reps: 10),
                  RepPoint(weight: 185, reps: 3), RepPoint(weight: 155, reps: 10), RepPoint(weight: 200, reps: 1)] {
            f = LiftHistory.frontier(adding: p, to: f, rule: .load)
        }
        // 185 × 3 is beaten by 185 × 5; 135 × 10 by 155 × 10.
        #expect(f == [RepPoint(weight: 200, reps: 1), RepPoint(weight: 185, reps: 5), RepPoint(weight: 155, reps: 10)])
        let best = LiftBest(weight: 200, reps: 1, e1rm: 0, when: "", frontier: f)
        #expect(LiftHistory.mostReps(best, at: 160, rule: .load) == 5)
        #expect(LiftHistory.mostReps(best, at: 150, rule: .load) == 10)
    }

    /// A best saved before the frontier existed still works at its own
    /// weight, and never calls a lighter set a record it can't check.
    @Test func anOlderSavedBestStillWorks() {
        let old = LiftBest(weight: 185, reps: 5, e1rm: 0, when: "")
        let lift = newBench()
        #expect(LiftHistory.beats(entry(185, 6), lift: lift, best: old))
        #expect(!LiftHistory.beats(entry(135, 20), lift: lift, best: old))
    }

    @Test func aRepsRecordBelowTheHeaviestIsWordedAsReps() {
        withLiftHistory { _ in
            let lift = benchWith([[(185, 5), (135, 10)]])
            let beat = RecordWording.describe(set: entry(135, 12), lift: lift, over: LiftHistory.seed(lift))
            #expect(beat.kind == .moreReps)
            #expect(beat.gain == "+2")
            #expect(beat.was == "was 135 × 10")
        }
    }

    // MARK: Through the session

    /// A session on the bench with this history and these sets, as the
    /// logger would have it, saving nothing.
    private func session(_ history: [[(Int, Int)]], sets: [SetEntry]) -> WorkoutSession {
        WorkoutSession.persists = false
        _ = benchWith(history)
        let s = WorkoutSession()
        s.lifts = [newBench()]
        s.reset()
        s.isActive = true
        s.sets = [s.lifts[0].id: sets]
        s.activeSet = 0
        return s
    }

    @Test func confirmAnUnusualWeightBeforeAnyRecord() {
        withLiftHistory { _ in
            let row = SetEntry(weight: 315, reps: 5, prevWeight: 135, prevReps: 5)
            let s = session([[(135, 5)]], sets: [row])
            #expect(!WorkoutSession.needsLoadCheck(130, reference: 100))
            #expect(WorkoutSession.needsLoadCheck(131, reference: 100))
            #expect(!s.log(0))
            #expect(s.setsDone == 0)
            #expect(s.newRecords.isEmpty)
            guard let check = s.pendingLoadCheck else { Issue.record("Missing confirmation"); return }
            s.sets[s.lift.id] = [open(140, 5)]
            s.confirmLoad(check)
            #expect(s.setsDone == 0)
            s.sets[s.lift.id] = [row]
            s.performLive(.log)
            #expect(s.setsDone == 0)
            if let current = s.pendingLoadCheck { s.confirmLoad(current) }
            #expect(s.setsDone == 1)
        }
    }

    @Test func aHeavierSetQueuesTheDrop() {
        withLiftHistory { _ in
            let s = session([[(185, 5)]], sets: [open(190, 5), open(190, 5)])
            #expect(s.log(0))
            #expect(s.recordsWaiting.count == 1)
            #expect(s.recordsWaiting.first?.kind == .heaviest)
            #expect(s.currentSets[0].isRecord)
            WorkoutSession.persists = true
        }
    }

    @Test func moreRepsAtTheSameWeightQueuesTheDrop() {
        withLiftHistory { _ in
            let s = session([[(185, 5)]], sets: [open(185, 7), open(185, 5)])
            #expect(s.log(0))
            #expect(s.recordsWaiting.count == 1)
            WorkoutSession.persists = true
        }
    }

    @Test func aFirstEverLiftQueuesNothing() {
        withLiftHistory { _ in
            let s = session([], sets: [open(300, 5), open(300, 5)])
            #expect(!s.log(0))
            #expect(s.recordsWaiting.isEmpty)
            WorkoutSession.persists = true
        }
    }

    /// The Lock Screen's LOG goes through the same log: the record is
    /// queued, and with nobody looking it waits instead of timing out.
    @Test func aRecordLoggedFromTheLockScreenWaitsForTheLogger() {
        withLiftHistory { _ in
            let s = session([[(185, 5)]], sets: [open(195, 3), open(185, 5)])
            s.showsLogger = false
            s.performLive(.log)
            #expect(s.currentSets[0].done)
            #expect(s.currentSets[0].isRecord)
            #expect(s.recordBanner == nil)
            #expect(s.recordQueue.count == 1)
            // The logger comes up: it's still there to drop (banner or queue).
            s.showsLogger = true
            s.resumeRecords()
            #expect(s.recordsWaiting.count == 1)
            WorkoutSession.persists = true
        }
    }

    @Test func beatingLastTimeGetsTheQuietNoteNotTheDrop() {
        withLiftHistory { _ in
            // Keep the prescribed row IDs. Substituting fresh SetEntry values
            // after reset would correctly suppress the progress note.
            let before = WorkoutSession.persists
            WorkoutSession.persists = false
            defer { WorkoutSession.persists = before }
            var plan = benchWith([[(200, 5)], [(185, 5)]]).saved
            plan.today = 190
            plan.reps = 5
            plan.sets = 2
            let s = WorkoutSession()
            s.lifts = [Lift(saved: plan)]
            s.reset()
            s.isActive = true
            #expect(s.currentSets.first?.weight == 190)
            #expect(s.currentSets.first?.reps == 5)
            #expect(!s.log(0))
            #expect(s.recordsWaiting.isEmpty)
            #expect(s.upNote?.text == "Up on last time · +5 lb")
        }
    }

    @Test func aRestoredRecordIsWordedAgainstTheBestBeforeIt() {
        let lift = Mock.lifts[0]
        var first = entry(250, 1)
        first.isRecord = true
        let list = [entry(240, 1), first]
        let best = WorkoutSession.bestBefore(1, in: list, lift: lift)
        // History's best of 245 × 1; 240 × 1 before it doesn't raise it.
        #expect(best.weight == 245)
        let raised = WorkoutSession.bestBefore(2, in: [entry(250, 1), entry(240, 1), first], lift: lift)
        #expect(raised.weight == 250)
    }
}
#endif
