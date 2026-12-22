#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Supersets are kept with a routine and with today's plan, by the ids
/// their lifts are saved under. Plans saved before that read as they were.
@MainActor
@Suite("Saved supersets", .serialized)
struct PlanSupersetTests {
    private func lifts() throws -> [Lift] {
        try ["Bench Press", "Push-Up", "Pull-Up"].map { name in Lift.fresh(try #require(ExerciseLibrary.named(name))) }
    }

    /// Runs `body` with no plan saved, routines and history of its own, and
    /// nothing written for a workout in progress.
    private func isolated(_ body: (UserDefaults) throws -> Void) throws {
        try #require(!Motion.uiTesting)
        let prefs = UserDefaults.standard
        let plan = prefs.object(forKey: TodayPlan.key)
        let persists = WorkoutSession.persists
        let handler = WorkoutControl.handler
        defer {
            prefs.set(plan, forKey: TodayPlan.key)
            WorkoutSession.persists = persists
            WorkoutControl.handler = handler
        }
        prefs.removeObject(forKey: TodayPlan.key)
        WorkoutSession.persists = false
        try withCustomExercises { routines in
            try withLiftHistory { _ in
                try withTrainingLog { _ in try body(routines) }
            }
        }
    }

    @Test func aRoutineOpensWithItsSuperset() throws {
        try isolated { _ in
            let draft = try lifts()
            #expect(SavedRoutines.save(name: "Upper", lifts: draft, pairs: [draft[0].id: draft[1].id],
                                       pairRest: [draft[0].id: 120]))
            let saved = try #require(SavedRoutines.all.first)
            let slots = saved.liftList.map(\.id)
            #expect(slots.count == 3)
            #expect(saved.supersets.pairs == [slots[0]: slots[1]])
            #expect(saved.supersets.rest == [slots[0]: 120])

            let s = WorkoutSession()
            s.start(lifts: saved.liftList, name: saved.name)
            #expect(s.pairs == [slots[0]: slots[1]])
            #expect(s.partner(of: slots[1])?.other == slots[0])
            #expect(s.restAfter(slots[1]) == 120)
            #expect(s.partner(of: slots[2]) == nil)
            s.discard()

            // Lifts that aren't a routine's have none.
            s.start(lifts: draft, name: "Loose")
            #expect(s.pairs.isEmpty)
            #expect(s.pairRest.isEmpty)
            s.discard()
        }
    }

    @Test func editingARoutineCarriesItsSuperset() throws {
        try isolated { _ in
            let draft = try lifts()
            #expect(SavedRoutines.save(name: "Upper", lifts: draft, pairs: [draft[0].id: draft[1].id],
                                       pairRest: [draft[0].id: 105]))
            // An edit that says nothing about supersets keeps them.
            let first = try #require(SavedRoutines.all.first)
            #expect(SavedRoutines.edit(first, name: "Upper", lifts: first.liftList.map { $0.withSets(2) }))
            let second = try #require(SavedRoutines.all.first)
            let slots = second.liftList.map(\.id)
            #expect(second.supersets.pairs == [slots[0]: slots[1]])
            #expect(second.supersets.rest == [slots[0]: 105])

            // Moved, with the first lift swapped: its slot gets a new id
            // as it's saved, and the superset follows it.
            let old = second.liftList
            let swapped = Lift.fresh(try #require(ExerciseLibrary.named("Back Squat")))
            #expect(SavedRoutines.edit(second, name: "Upper", lifts: [old[2], swapped, old[1]], progression: nil,
                                       pairs: [swapped.id: old[1].id], pairRest: [swapped.id: 60]))
            let third = try #require(SavedRoutines.all.first)
            let now = third.liftList
            #expect(now.map(\.name) == ["Pull-Up", swapped.name, "Push-Up"])
            #expect(now[1].id != swapped.id)
            #expect(third.supersets.pairs == [now[1].id: now[2].id])
            #expect(third.supersets.rest == [now[1].id: 60])

            // One of the two removed: no superset is left behind.
            #expect(SavedRoutines.edit(third, name: "Upper", lifts: [now[0], now[1]]))
            let last = try #require(SavedRoutines.all.first)
            #expect(last.pairs == nil)
            #expect(last.pairRest == nil)
        }
    }

    @Test func todaysPlanBringsItsSupersetBack() throws {
        try isolated { _ in
            let plan = try lifts()
            #expect(TodayPlan.save(name: "Mine", lifts: plan, pairs: [plan[1].id: plan[2].id], pairRest: [plan[1].id: 75]))
            // The app opened again.
            let s = WorkoutSession()
            #expect(s.lifts.map(\.id) == plan.map(\.id))
            #expect(s.pairs == [plan[1].id: plan[2].id])
            #expect(s.pairRest == [plan[1].id: 75])

            // Another workout in between doesn't lose it.
            s.startEmpty()
            #expect(s.pairs.isEmpty)
            s.discard()
            #expect(s.pairs == [plan[1].id: plan[2].id])

            // Saved without one, the next launch has none.
            #expect(TodayPlan.save(name: "Mine", lifts: plan))
            #expect(WorkoutSession().pairs.isEmpty)
        }
    }

    @Test func plansSavedBeforeSupersetsStillRead() throws {
        try isolated { routines in
            let plan = SavedPlan(name: "Old", lifts: try lifts().map(\.saved))
            // With no superset the saved shape is the old one, key for key.
            let bytes = try JSONEncoder().encode([plan])
            let object = try JSONSerialization.jsonObject(with: bytes)
            let list = try #require(object as? [[String: Any]])
            #expect(list.first?["pairs"] == nil)
            #expect(list.first?["pairRest"] == nil)
            routines.set(bytes, forKey: SavedRoutines.key)
            let read = try #require(SavedRoutines.all.first)
            #expect(read.name == "Old")
            #expect(read.liftList.count == 3)
            #expect(read.supersets.pairs.isEmpty)
            #expect(SavedRoutines.supersets(for: read.liftList).pairs.isEmpty)
        }
    }

    @Test func onlySupersetsWithBothLiftsAreKept() {
        let ids = ["a", "b", "c", "d"]
        let kept = PlanPairs.renamed(["a": "b", "b": "c", "d": "gone", "x": "a"], rest: ["a": 5], from: ids,
                                     to: ["1", "2", "3", "4"])
        // One superset a lift, no partner that's gone, and a rest that
        // makes no sense falls back to 1:30.
        #expect(kept.pairs == ["1": "2"])
        #expect(kept.rest == ["1": 90])
        #expect(PlanPairs.renamed(["a": "a"], rest: [:], from: ids, to: ids).pairs.isEmpty)
        #expect(PlanPairs.renamed(["a": "b"], rest: [:], from: ids, to: ["1"]).pairs.isEmpty)
    }
}
#endif
