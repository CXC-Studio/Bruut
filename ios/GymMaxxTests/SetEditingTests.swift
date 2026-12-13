#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Adding and removing sets in the logger: where positions land once a set
/// is taken out, what an added set starts from, how records and the day's
/// best are counted again when a logged set is removed, and that a workout
/// with fewer sets saves and reads back that way. Pure: nothing here reads
/// settings or history.
@MainActor
@Suite("Adding and removing sets", .serialized)
struct SetEditingTests {
    /// The demo bench with a known best from before today.
    private func bench(best: Int = 225, reps: Int = 6) -> Lift {
        var l = Mock.lifts[0]
        l.best = best
        l.bestReps = reps
        l.bestWhen = "Nov 18"
        l.e1rm = SmartSets.estimatedMax(weight: best, reps: reps) ?? 0
        return l
    }

    /// A set left unticked.
    private func open(_ weight: Int, _ reps: Int) -> SetEntry {
        SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
    }

    // MARK: Positions

    @Test func positionsAfterARemovedSetMoveUpOne() {
        let before: Int? = WorkoutSession.shifted(0, removing: 2)
        let after: Int? = WorkoutSession.shifted(3, removing: 2)
        let itself: Int? = WorkoutSession.shifted(2, removing: 2)
        #expect(before == 0)
        #expect(after == 2)
        #expect(itself == nil)
    }

    @Test func aLiftAlwaysKeepsOneSet() {
        #expect(WorkoutSession.canRemove(from: [entry(100, 5), open(100, 5)]))
        #expect(!WorkoutSession.canRemove(from: [entry(100, 5)]))
        #expect(!WorkoutSession.canRemove(from: []))
    }

    // MARK: Adding

    @Test func anAddedSetStartsFromTheLastSetAndIsOpen() {
        var last = entry(185, 5)
        last.isRecord = true
        let added = WorkoutSession.addedSet(after: [entry(175, 5), last], lift: newBench())
        #expect(added.weight == 185)
        #expect(added.reps == 5)
        #expect(!added.done)
        #expect(!added.isRecord)
        #expect(added.id != last.id)
        // A lift never logged has no last time to show beside it.
        #expect(!added.hasLast)
    }

    @Test func anAddedSetShowsLastTimeOnlyWhereLastTimeHadThatSet() {
        // Last time: 225×6, 225×6, 225×5, 225×5.
        let lift = Mock.lifts[0]
        let three = [entry(230, 6), entry(230, 6), entry(230, 6)]
        let fourth = WorkoutSession.addedSet(after: three, lift: lift)
        #expect(fourth.hasLast)
        #expect(fourth.prevWeight == 225)
        #expect(fourth.prevReps == 5)
        let fifth = WorkoutSession.addedSet(after: three + [fourth], lift: lift)
        #expect(!fifth.hasLast)
        #expect(fifth.weight == 230)
    }

    @Test func anAddedSetToAnEmptyLiftStartsFromThePlan() {
        let lift = newBench()
        let first = WorkoutSession.addedSet(after: [], lift: lift)
        #expect(first.weight == lift.today)
        #expect(first.reps == lift.reps)
    }

    // MARK: Records after a removal

    @Test func removingTheRecordLetsTheNextBestSetBeTheRecord() {
        // 240 × 5 was today's record; 235 × 5 after it didn't beat 240, but
        // it does beat the 225 × 6 from before today. 240 × 5 is removed.
        let after = WorkoutSession.recounted([entry(235, 5)], lift: bench())
        #expect(after.sets[0].isRecord)
        #expect(after.best.weight == 235)
        #expect(after.best.reps == 5)
    }

    @Test func removingTheRecordLeavesNoneWhenNothingElseBeatsHistory() {
        // 240 × 5 was the record and is removed; what's left is lighter.
        let lift = bench()
        let after = WorkoutSession.recounted([entry(215, 6), entry(220, 6)], lift: lift)
        #expect(after.sets.allSatisfy { !$0.isRecord })
        #expect(after.best.weight == 225)
        #expect(after.best.e1rm == lift.e1rm)
    }

    @Test func onlyTheFirstOfTwoEqualSetsIsARecord() {
        let after = WorkoutSession.recounted([entry(235, 5), entry(235, 5)], lift: bench())
        #expect(after.sets[0].isRecord)
        #expect(!after.sets[1].isRecord)
    }

    @Test func openSetsAreNeverRecords() {
        let after = WorkoutSession.recounted([open(300, 5)], lift: bench())
        #expect(!after.sets[0].isRecord)
        #expect(after.best.weight == 225)
    }

    @Test func aNewLiftHasNoRecordsAfterARemoval() {
        let after = WorkoutSession.recounted([entry(300, 5)], lift: newBench())
        #expect(!after.sets[0].isRecord)
        #expect(after.best.isEmpty)
    }

    // MARK: Volume and saving

    @Test func aRemovedLoggedSetLeavesTheVolume() {
        let lift = bench()
        var list = [entry(200, 5), entry(210, 5), entry(220, 5)]
        let gone = list.remove(at: 1)
        let volume = list.filter(\.done).reduce(0) { $0 + lift.volume(of: $1) }
        let expected = lift.volume(of: entry(200, 5)) + lift.volume(of: entry(220, 5))
        #expect(volume == expected)
        #expect(!list.contains { $0.id == gone.id })
    }

    @Test func aWorkoutWithASetRemovedSavesAndReadsBackThatWay() throws {
        let lift = Mock.lifts[0]
        var sets = [entry(230, 6), open(230, 6), open(230, 5)]
        sets.remove(at: 1)
        let snapshot = WorkoutSnapshot(lifts: [lift.saved], sets: [lift.id: sets], liftIndex: 0, activeSet: 1,
                                       startedAt: TestDay.one, liftStarts: [:], pausedAt: nil, pausedTotal: 0,
                                       restEndsAt: nil, restTotal: 150, restLabel: "", restPending: false,
                                       newRecords: [], bests: [:], picks: [:], warmupsDone: [:], warmupsHidden: [],
                                       pairs: [:], pairRest: [:], fromProgram: false, title: "Push",
                                       targetNotes: nil, programLifts: nil, rampedLifts: nil)
        let back = try JSONDecoder().decode(WorkoutSnapshot.self, from: JSONEncoder().encode(snapshot))
        let saved: [SetEntry] = back.sets[lift.id] ?? []
        #expect(saved.count == 2)
        #expect(saved.map(\.id) == sets.map(\.id))
        #expect(saved[0].done)
        #expect(!saved[1].done)
    }
}
#endif
