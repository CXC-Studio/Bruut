#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// An empty workout started with lifts already picked opens on the first.
@MainActor
@Suite("Empty workout with lifts picked", .serialized)
struct EmptyWorkoutPicksTests {
    @Test func itOpensOnTheFirstLiftPicked() throws {
        let names = ["Bench Press", "Push-Up", "Pull-Up"]
        let picked = try names.map { name in try #require(ExerciseLibrary.named(name)) }
        withLiftHistory { _ in
            let persists = WorkoutSession.persists
            WorkoutSession.persists = false
            defer { WorkoutSession.persists = persists }
            let s = WorkoutSession()
            if s.isActive { s.discard() }
            s.startEmpty(adding: picked)
            #expect(s.isActive)
            #expect(s.showsLogger)
            #expect(s.keepsPlan)
            #expect(s.lifts.map(\.name) == names)
            #expect(s.liftIndex == 0)
            #expect(s.lift.name == "Bench Press")
            #expect(s.openSet == 0)
            #expect(s.lifts.allSatisfy { s.sets[$0.id]?.isEmpty == false })
            s.discard()
        }
    }
}
#endif
