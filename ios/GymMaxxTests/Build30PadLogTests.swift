#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 30: the pad's wide key logs the set on its last field, exactly as
/// the set's own tick would, for a set, a one-side set, a superset, a
/// warm-up and a drop set.
@MainActor
@Suite("Build 30: the pad logs the set", .serialized)
struct Build30PadLogTests {
    private func row(_ weight: Int, _ reps: Int, right: Int? = nil) -> SetEntry {
        var s = SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
        s.repsRight = right
        return s
    }

    /// The bench and the cable fly, two open sets each, saving nothing.
    private func session(oneSide: Bool = false) -> WorkoutSession {
        WorkoutSession.persists = false
        let s = WorkoutSession()
        var bench = Mock.lifts[0]
        bench.unilateral = oneSide
        s.lifts = [bench, Mock.lifts[2]]
        s.reset()
        s.isActive = true
        s.pairs = [:]
        s.pairRest = [:]
        let right: Int? = oneSide ? 5 : nil
        s.sets = [bench.id: [row(95, 5, right: right), row(95, 5, right: right)],
                  Mock.lifts[2].id: [row(30, 12), row(30, 12)]]
        s.liftIndex = 0
        s.activeSet = 0
        return s
    }

    private func done(_ s: WorkoutSession, _ lift: Int) -> [Bool] {
        (s.sets[s.lifts[lift].id] ?? []).map(\.done)
    }

    @Test func theWeightFieldMovesToRepsAndLogsNothing() {
        let s = session()
        s.focus(0, .weight)
        #expect(s.padAdvance() == .moved)
        #expect(s.field == .reps)
        #expect(s.activeSet == 0)
        #expect(s.setsDone == 0)
    }

    @Test func theLastFieldLogsTheSetAndStartsItsRest() {
        let s = session()
        s.focus(0, .reps)
        #expect(s.padAdvance() == .logged)
        #expect(done(s, 0) == [true, false])
        #expect(s.setsDone == 1)
        // Resting, or offering the rest when auto-start is off.
        #expect(s.restEndsAt != nil || s.restPending)
        #expect(s.openSet == 1)
    }

    @Test func aOneSideLiftLogsOnlyAfterTheRightReps() {
        let s = session(oneSide: true)
        s.focus(0, .weight)
        #expect(s.padAdvance() == .moved)
        #expect(s.padAdvance() == .moved)
        #expect(s.field == .repsRight)
        #expect(s.setsDone == 0)
        #expect(s.padAdvance() == .logged)
        #expect(done(s, 0) == [true, false])
    }

    @Test func aSupersetHandsOverToItsPartnerWithNoRest() {
        let s = session()
        s.pairs = [s.lifts[0].id: s.lifts[1].id]
        s.pairRest = [s.lifts[0].id: 90]
        s.focus(0, .reps)
        #expect(s.padAdvance() == .logged)
        #expect(done(s, 0) == [true, false])
        #expect(done(s, 1) == [false, false])
        // A2, the same round, straight away.
        #expect(s.liftIndex == 1)
        #expect(s.activeSet == 0)
        #expect(s.restEndsAt == nil && !s.restPending)
    }

    @Test func theTickStillTakesTheSetBack() async {
        let s = session()
        s.focus(0, .reps)
        #expect(s.padAdvance() == .logged)
        // A second tap of a double tap is ignored for a moment.
        for _ in 0..<60 where s.logLocked {
            try? await Task.sleep(for: .milliseconds(50))
        }
        #expect(!s.logLocked)
        _ = s.log(0)
        #expect(done(s, 0) == [false, false])
        #expect(s.setsDone == 0)
        #expect(s.restEndsAt == nil)
    }

    @Test func aDoubleTapLogsOnce() {
        let s = session()
        s.focus(0, .reps)
        #expect(s.padAdvance() == .logged)
        s.focus(1, .reps)
        #expect(s.padAdvance() == .waiting)
        #expect(done(s, 0) == [true, false])
    }

    @Test func aWarmUpIsTickedAndStartsNoRest() {
        let s = session()
        let id = s.lifts[0].id
        s.addWarmup(to: id)
        s.focusWarmup(0, .weight, lift: id)
        #expect(s.padAdvance() == .moved)
        #expect(s.warmupFocus?.field == .reps)
        #expect(s.warmupSets[id]?.first?.done == false)
        #expect(s.padAdvance() == .logged)
        #expect(s.warmupSets[id]?.first?.done == true)
        #expect(s.warmupFocus == nil)
        #expect(s.setsDone == 0)
        #expect(s.restEndsAt == nil && !s.restPending)
    }

    @Test func aDropSetIsTickedAndStartsNoRest() {
        let s = session()
        let id = s.lifts[0].id
        let parent = s.sets[id]![0]
        let drop = DropEntry(parent: parent.id, weight: 65, reps: 8)
        s.drops = [id: [drop]]
        s.focusDrop(drop.id, .weight, lift: id)
        #expect(s.padAdvance() == .moved)
        #expect(s.dropFocus?.field == .reps)
        #expect(s.padAdvance() == .logged)
        #expect(s.drops[id]?.first?.done == true)
        #expect(s.dropFocus == nil)
        #expect(s.setsDone == 0)
        #expect(s.restEndsAt == nil && !s.restPending)
    }
}
#endif
