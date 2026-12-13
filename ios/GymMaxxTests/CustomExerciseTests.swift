#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Runs `body` with your own lifts and saved routines kept in a suite of
/// their own, removed afterwards.
@MainActor
func withCustomExercises<T>(_ body: (UserDefaults) throws -> T) rethrows -> T {
    let scratch = scratchDefaults()
    let before = CustomExercises.defaults
    let routinesBefore = SavedRoutines.defaults
    CustomExercises.defaults = scratch.defaults
    SavedRoutines.defaults = scratch.defaults
    defer {
        CustomExercises.defaults = before
        SavedRoutines.defaults = routinesBefore
        scratch.defaults.removePersistentDomain(forName: scratch.name)
    }
    return try body(scratch.defaults)
}

/// Lifts you make yourself: made, changed and deleted, found everywhere a
/// library lift is, and never taking your history with them.
@MainActor
@Suite("Custom exercises", .serialized)
struct CustomExerciseTests {
    private func landmineRow() -> CustomExercise {
        CustomExercise(id: CustomExercise.newID(), name: "  Landmine   Row ", kit: Equipment.barbell.rawValue,
                       primary: [Muscle.upperback.rawValue, Muscle.lats.rawValue], secondary: [Muscle.biceps.rawValue])
    }

    @Test func aLiftIsMadeAndFoundLikeALibraryLift() throws {
        try withCustomExercises { _ in
            let made = try #require(CustomExercises.save(landmineRow()))
            #expect(made.name == "Landmine Row")
            #expect(CustomExercises.all.count == 1)
            let e = try #require(ExerciseLibrary.named("landmine row"))
            #expect(e.isCustom)
            #expect(e.equipment == .barbell)
            #expect(e.muscle == "Back")
            #expect(ExerciseLibrary.everything.contains { $0.id == made.id })
            #expect(!ExerciseLibrary.all.contains { $0.id == made.id })
            #expect(ExerciseLibrary.builtIn("Landmine Row") == nil)
            // It works the muscles you picked, nothing guessed.
            let targets = MuscleTargets.of(e)
            #expect(targets.primary == [.upperback, .lats])
            #expect(targets.secondary == [.biceps])
            // In a workout it's a lift like any other.
            let lift = Lift.fresh(e)
            #expect(lift.name == "Landmine Row")
            #expect(lift.equipment == .barbell)
            #expect(LiftKit.lift(named: "Landmine Row")?.name == "Landmine Row")
        }
    }

    @Test func asManyAsYouLike() {
        withCustomExercises { _ in
            for i in 0..<60 {
                var e = landmineRow()
                e.name = "Lift \(i)"
                #expect(CustomExercises.save(e) != nil)
            }
            #expect(CustomExercises.all.count == 60)
        }
    }

    @Test func badLiftsAreRefused() {
        withCustomExercises { _ in
            var noName = landmineRow()
            noName.name = "   "
            #expect(CustomExercises.problem(with: noName) == .noName)
            var library = landmineRow()
            library.name = "bench press"
            #expect(CustomExercises.problem(with: library) == .taken)
            var noMuscle = landmineRow()
            noMuscle.primary = []
            #expect(CustomExercises.problem(with: noMuscle) == .noMuscle)
            #expect(CustomExercises.save(noMuscle) == nil)
            _ = CustomExercises.save(landmineRow())
            #expect(CustomExercises.problem(with: landmineRow()) == .taken)
            #expect(CustomExercises.all.count == 1)
        }
    }

    @Test func editingKeepsItsIDAndHistory() throws {
        try withCustomExercises { _ in
            try withLiftHistory { _ in
                let made = try #require(CustomExercises.save(landmineRow()))
                LiftHistory.add([logged("Landmine Row", TestDay.one, 0, 95, 8), logged("Landmine Row", TestDay.one, 1, 95, 7)])
                var edited = made
                edited.name = "Meadows Row"
                edited.kit = Equipment.dumbbell.rawValue
                edited.unilateral = true
                let kept = try #require(CustomExercises.save(edited))
                #expect(kept.id == made.id)
                #expect(CustomExercises.all.count == 1)
                #expect(ExerciseLibrary.named("Landmine Row") == nil)
                #expect(ExerciseLibrary.named("Meadows Row")?.unilateral == true)
                // The history moved with the name, nothing lost.
                #expect(LiftHistory.sets(for: "Landmine Row").isEmpty)
                #expect(LiftHistory.sets(for: "Meadows Row").map(\.weight) == [95, 95])
            }
        }
    }

    /// Deleting takes it off the library; every set logged with it stays,
    /// under its name, and its lift page still reads them.
    @Test func deletingKeepsTheSetsLoggedWithIt() throws {
        try withCustomExercises { _ in
            try withLiftHistory { _ in
                let made = try #require(CustomExercises.save(landmineRow()))
                LiftHistory.add([logged("Landmine Row", TestDay.one, 0, 95, 8)])
                LiftHistory.add([logged("Landmine Row", TestDay.two, 0, 100, 8)])
                CustomExercises.delete(id: made.id)
                #expect(CustomExercises.all.isEmpty)
                #expect(ExerciseLibrary.named("Landmine Row") == nil)
                let sets = LiftHistory.sets(for: "Landmine Row")
                #expect(sets.count == 2)
                #expect(sets.map(\.lift) == ["Landmine Row", "Landmine Row"])
                // The page's series still builds from them.
                let series = LiftSeries.build(sets, lift: PlateWall.fallback("Landmine Row"))
                #expect(series.sessions.count == 2)
                // Export keeps them too.
                let csv = try #require(WorkoutExport.csv(sets: sets, logs: []))
                #expect(csv.contains("\"Landmine Row\""))
            }
        }
    }

    @Test func savedLiftsReadBack() throws {
        try withCustomExercises { d in
            let made = try #require(CustomExercises.save(landmineRow()))
            CustomExercises.defaults = d
            #expect(CustomExercises.with(id: made.id)?.secondary == [Muscle.biceps.rawValue])
            // Saved with the store's version marker, so a bad byte is kept aside.
            let raw = try #require(d.data(forKey: CustomExercises.key))
            let json = try #require(try JSONSerialization.jsonObject(with: raw) as? [String: Any])
            #expect(json["version"] as? Int == CustomExercises.version)
        }
    }
}

/// Saved routines: no cap, nothing deleted behind your back.
@MainActor
@Suite("Saved routines", .serialized)
struct SavedRoutineTests {
    private func lifts() -> [Lift] {
        guard let bench = ExerciseLibrary.named("Bench Press") else { return [] }
        return [Lift.planned(bench, scheme: "5 × 5", weight: 185)]
    }

    /// Until 9 Dec 2026 a 21st routine silently deleted the oldest.
    @Test func manyRoutinesAreAllKept() {
        withCustomExercises { _ in
            for i in 1...45 { SavedRoutines.save(name: "Routine \(i)", lifts: lifts()) }
            let all = SavedRoutines.all
            #expect(all.count == 45)
            #expect(all.first?.name == "Routine 45")
            #expect(all.last?.name == "Routine 1")
            // A case variant cannot silently replace the original.
            #expect(!SavedRoutines.save(name: "routine 1", lifts: lifts()))
            #expect(SavedRoutines.all.count == 45)
            SavedRoutines.delete("Routine 2")
            #expect(SavedRoutines.all.count == 44)
        }
    }

    @Test func duplicateNeedsTheExactSavedSnapshot() throws {
        try withCustomExercises { defaults in
            let draft = lifts()
            #expect(SavedRoutines.save(name: "Bench Press", lifts: draft))
            let original = try #require(SavedRoutines.all.first)
            let bytes = try #require(defaults.data(forKey: SavedRoutines.key))
            #expect(!SavedRoutines.save(name: "", lifts: draft))
            #expect(!SavedRoutines.save(name: " bench   PRESS ", lifts: draft))
            #expect(defaults.data(forKey: SavedRoutines.key) == bytes)
            let edited = original.liftList.map { $0.withSets(3) }
            #expect(SavedRoutines.edit(original, name: original.name, lifts: edited))
            let changed = try #require(SavedRoutines.all.first)
            #expect(changed.routineID == original.routineID)
            #expect(changed.liftList.map(\.id) == original.liftList.map(\.id))
            #expect(!SavedRoutines.edit(original, name: original.name, lifts: draft))
            #expect(SavedRoutines.all.first?.setCount == 3)
            #expect(SavedRoutines.edit(changed, name: original.name, lifts: draft))
            #expect(SavedRoutines.all.first?.routineID == original.routineID)
        }
    }

    /// A list saved by older builds (a bare JSON array) reads.
    @Test func anOldRoutineListReads() throws {
        try withCustomExercises { d in
            let old = [SavedPlan(name: "Upper", lifts: lifts().map(\.saved)), SavedPlan(name: "Lower", lifts: lifts().map(\.saved))]
            d.set(try JSONEncoder().encode(old), forKey: SavedRoutines.key)
            #expect(SavedRoutines.all.map(\.name) == ["Upper", "Lower"])
            SavedRoutines.save(name: "Push", lifts: lifts())
            #expect(SavedRoutines.all.map(\.name) == ["Push", "Upper", "Lower"])
        }
    }

    /// Bytes that don't read are kept aside, never written over.
    @Test func anUnreadableListIsKept() {
        withCustomExercises { d in
            let junk = Data("not json".utf8)
            d.set(junk, forKey: SavedRoutines.key)
            #expect(!SavedRoutines.save(name: "Push", lifts: lifts()))
            #expect(keptUnreadable(in: d, key: SavedRoutines.key) == [junk])
            #expect(d.data(forKey: SavedRoutines.key) == junk)
            #expect(SavedRoutines.all.isEmpty)
        }
    }

    @Test func newerRoutineInsideOldEnvelopeStaysUntouched() throws {
        try withCustomExercises { d in
            var newer = SavedPlan(name: "Future", lifts: lifts().map(\.saved))
            newer.version += 1
            newer.routineID = nil
            let raw = try JSONEncoder().encode(StoredList(version: 1, items: [newer]))
            d.set(raw, forKey: SavedRoutines.key)
            #expect(SavedRoutines.all.isEmpty)
            #expect(!SavedRoutines.save(name: "Push", lifts: lifts()))
            SavedRoutines.delete("Future")
            SavedRoutines.rename("x", to: "y")
            #expect(d.data(forKey: SavedRoutines.key) == raw)
        }
    }

    /// A lift you made, renamed: the routines with it follow.
    @Test func routinesFollowARenamedLift() throws {
        try withCustomExercises { _ in
            try withLiftHistory { _ in
                var e = CustomExercise(id: CustomExercise.newID(), name: "Landmine Row", kit: Equipment.barbell.rawValue,
                                       primary: [Muscle.upperback.rawValue])
                e = try #require(CustomExercises.save(e))
                let lift = Lift.fresh(e.exercise)
                SavedRoutines.save(name: "Back", lifts: [lift])
                e.name = "Meadows Row"
                _ = CustomExercises.save(e)
                #expect(SavedRoutines.all.first?.lifts.map(\.name) == ["Meadows Row"])
            }
        }
    }
}
#endif
