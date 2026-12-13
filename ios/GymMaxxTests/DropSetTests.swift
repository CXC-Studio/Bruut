#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Drop sets: a set dragged onto the set above becomes a drop set of it,
/// for today only. It hangs off that set, goes when it goes, counts toward
/// volume, and is never a working set, a record or a last time, in the
/// workout, in history or in what Apple Health is told.
@MainActor
@Suite("Drop sets", .serialized)
struct DropSetTests {
    private func set(_ weight: Int, _ reps: Int, done: Bool = false, record: Bool = false) -> SetEntry {
        var s = SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
        s.done = done
        s.isRecord = record
        return s
    }

    /// The bench (4 sets) and the cable fly (3), nothing logged, saving nothing.
    private func session() -> WorkoutSession {
        WorkoutSession.persists = false
        let s = WorkoutSession()
        s.lifts = [Mock.lifts[0], Mock.lifts[2]]
        s.reset()
        s.isActive = true
        return s
    }

    // MARK: Rules

    @Test func onlyASetUnderAnotherCanDrop() {
        let three: [SetEntry] = [set(230, 6), set(230, 6), set(185, 8)]
        let one: [SetEntry] = [set(230, 6)]
        #expect(!DropSets.canMake(0, in: three))
        #expect(DropSets.canMake(1, in: three))
        #expect(DropSets.canMake(2, in: three))
        #expect(!DropSets.canMake(3, in: three))
        #expect(!DropSets.canMake(-1, in: three))
        #expect(!DropSets.canMake(0, in: one))
    }

    @Test func makingOneMovesTheSetUnderTheOneAbove() throws {
        let list: [SetEntry] = [set(230, 6), set(230, 6, done: true, record: true), set(185, 8, done: true)]
        let made = try #require(DropSets.make(2, in: list, drops: []))
        #expect(made.sets.map(\.id) == [list[0].id, list[1].id])
        #expect(made.drops.count == 1)
        let drop = made.drops[0]
        // Same id, so it stays the same row on screen; its numbers and tick
        // come with it.
        #expect(drop.id == list[2].id)
        #expect(drop.parent == list[1].id)
        #expect(drop.weight == 185)
        #expect(drop.reps == 8)
        #expect(drop.done)
    }

    @Test func itsOwnDropsComeWithIt() throws {
        let list: [SetEntry] = [set(230, 6), set(185, 8), set(135, 10)]
        let own = DropEntry(parent: list[2].id, weight: 95, reps: 12)
        let earlier = DropEntry(parent: list[1].id, weight: 165, reps: 8)
        let made = try #require(DropSets.make(2, in: list, drops: [earlier, own]))
        let children = DropSets.children(of: list[1].id, in: made.drops)
        // The set's existing drop first, then the new one, then what it carried.
        #expect(children.map(\.id) == [earlier.id, list[2].id, own.id])
        #expect(made.drops.allSatisfy { $0.parent == list[1].id })
        #expect(DropSets.make(0, in: list, drops: []) == nil)
    }

    @Test func dropsGoWithTheirSet() {
        let list: [SetEntry] = [set(230, 6), set(185, 8)]
        let kept = DropEntry(parent: list[0].id, weight: 185, reps: 8)
        let orphan = DropEntry(parent: UUID(), weight: 135, reps: 10)
        let pruned = DropSets.pruned([kept, orphan], keeping: list)
        #expect(pruned.map(\.id) == [kept.id])
        #expect(DropSets.label(0) == "D1")
        #expect(DropSets.label(2) == "D3")
    }

    @Test func historyGetsTickedDropsUnderTheirSetNeverAsRecords() {
        let list: [SetEntry] = [set(230, 6, done: true), set(230, 5, done: true)]
        let drops: [DropEntry] = [
            DropEntry(parent: list[0].id, weight: 185, reps: 8, done: true),
            DropEntry(parent: list[0].id, weight: 135, reps: 10, done: false),
            DropEntry(parent: list[1].id, weight: 185, reps: 6, done: true),
            DropEntry(parent: list[1].id, weight: 135, reps: 9, done: true),
        ]
        let logged = DropSets.logged(lift: "Bench Press", date: TestDay.one, sets: list, drops: drops)
        #expect(logged.count == 3)
        #expect(logged.map(\.dropOf) == [0, 1, 1])
        #expect(logged.map(\.position) == [0, 0, 1])
        #expect(logged.map(\.weight) == [185, 185, 135])
        #expect(logged.allSatisfy { !$0.record })
    }

    @Test func healthIsToldDropsApartFromWorkingSets() {
        let list: [SetEntry] = [set(230, 6, done: true, record: true), set(230, 5, done: true), set(230, 5)]
        let drops: [DropEntry] = [
            DropEntry(parent: list[0].id, weight: 185, reps: 8, done: true),
            DropEntry(parent: list[1].id, weight: 185, reps: 6, done: false),
        ]
        let export = WorkoutHealthExport.make(sets: list, drops: drops, volume: 4_000)
        #expect(export.workingSets == 2)
        #expect(export.dropSets == 1)
        #expect(export.records == 1)
        #expect(export.volume == 4_000)
        let metadata = export.metadata
        #expect(metadata[WorkoutHealthExport.dropSetsKey] == 1)
        #expect(metadata[WorkoutHealthExport.workingSetsKey] == 2)
        let none = WorkoutHealthExport.make(sets: list, drops: [], volume: 0)
        #expect(none.metadata[WorkoutHealthExport.dropSetsKey] == nil)
    }

    @Test func dropEntriesSaveAndRead() throws {
        let parent = UUID()
        let saved: [String: [DropEntry]] = ["bench": [DropEntry(parent: parent, weight: 185, reps: 8, done: true)]]
        let data = try JSONEncoder().encode(saved)
        let read = try JSONDecoder().decode([String: [DropEntry]].self, from: data)
        #expect(read == saved)
    }

    // MARK: History

    /// Drops are kept apart: a heavier drop (it can't happen, which is the
    /// point) moves no best, and the session shows it under its set.
    @Test func historyKeepsDropsApart() {
        withLiftHistory { _ in
            let working = LoggedSet(lift: "Bench Press", date: TestDay.one, position: 0, weight: 200, reps: 5,
                                    repsRight: nil, rpe: nil, record: false)
            let drop = LoggedSet(lift: "Bench Press", date: TestDay.one, position: 0, weight: 300, reps: 8,
                                 repsRight: nil, rpe: nil, record: false, dropOf: 0)
            LiftHistory.add([working, drop])
            #expect(LiftHistory.sets(for: "Bench Press") == [working])
            #expect(LiftHistory.drops(for: "Bench Press") == [drop])
            let applied = LiftHistory.apply(Mock.lifts[0])
            #expect(applied.best == 200)
            #expect(applied.history.first?.sets == ["200×5"])
            #expect(applied.history.first?.drops == [DropLine(after: 0, set: "300×8")])
            // Adding the same workout again adds nothing.
            LiftHistory.add([working, drop])
            #expect(LiftHistory.drops(for: "Bench Press").count == 1)
        }
    }

    // MARK: In the workout

    @Test func makeADropSetAndUndoIt() {
        withLiftHistory { _ in
            let s = session()
            let before = s.sets["bench"] ?? []
            let total = s.setsTotal
            #expect(before.count == 4)
            #expect(s.makeDrop(1, of: "bench"))
            #expect(s.sets["bench"]?.count == 3)
            #expect(s.drops["bench"]?.count == 1)
            #expect(s.drops["bench"]?.first?.parent == before[0].id)
            #expect(s.undoOffer?.message == "Drop set, just for today")
            // Not a working set: the set count and the sets to do drop by one.
            #expect(s.setsTotal == total - 1)
            s.undoChange()
            #expect((s.sets["bench"] ?? []).map(\.id) == before.map(\.id))
            #expect((s.drops["bench"] ?? []).isEmpty)
            #expect(s.undoOffer == nil)
            // The first set has no set above it.
            #expect(!s.makeDrop(0, of: "bench"))
            WorkoutSession.persists = true
        }
    }

    @Test func aTickedDropCountsTowardVolumeNotSets() throws {
        try withLiftHistory { _ in
            let s = session()
            var list = try #require(s.sets["bench"])
            list[0].done = true
            s.sets["bench"] = list
            #expect(s.makeDrop(1, of: "bench"))
            let drop = try #require(s.drops["bench"]?.first)
            let lift = s.lifts[0]
            let workingOnly = lift.volume(of: list[0])
            #expect(s.volume == workingOnly)
            s.toggleDrop(drop.id, lift: "bench")
            #expect(s.dropsDone == 1)
            #expect(s.setsDone == 1)
            var ticked = drop
            ticked.done = true
            let expected = workingOnly + lift.volume(of: ticked.asSet)
            #expect(s.volume == expected)
            WorkoutSession.persists = true
        }
    }

    @Test func removingASetTakesItsDrops() throws {
        try withLiftHistory { _ in
            let s = session()
            #expect(s.makeDrop(2, of: "bench"))
            let drop = try #require(s.drops["bench"]?.first)
            #expect(s.dropRows(of: drop.parent, lift: "bench").count == 1)
            #expect(s.removeSet(1, from: "bench"))
            #expect((s.drops["bench"] ?? []).isEmpty)
            WorkoutSession.persists = true
        }
    }

    @Test func aDropSwipedAwayComesBackWithUndo() throws {
        try withLiftHistory { _ in
            let s = session()
            #expect(s.makeDrop(1, of: "bench"))
            let drop = try #require(s.drops["bench"]?.first)
            s.removeDrop(drop.id, lift: "bench")
            #expect(s.drops["bench"] == nil)
            #expect(s.undoOffer?.message == "Drop set D1 removed")
            s.undoChange()
            #expect(s.drops["bench"]?.map(\.id) == [drop.id])
            WorkoutSession.persists = true
        }
    }

    @Test func thePadTypesIntoADrop() throws {
        try withLiftHistory { _ in
            let s = session()
            #expect(s.makeDrop(1, of: "bench"))
            let drop = try #require(s.drops["bench"]?.first)
            s.focusDrop(drop.id, .weight, lift: "bench")
            s.key("1")
            s.key("5")
            s.key("5")
            #expect(s.focusedDrop?.weight == 155)
            // Typing into a drop leaves the working set alone, and there's
            // no last-time line for it.
            #expect(s.editComparison == nil)
            s.endDropEdit()
            #expect(s.dropFocus == nil)
            WorkoutSession.persists = true
        }
    }
}
#endif
