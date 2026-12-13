#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Record ownership and Finish warnings", .serialized)
struct WorkoutSafetyTests {
    @Test func sameMarkStaysWithItsSource() throws {
        try withLiftHistory { _ in
            let handler = WorkoutControl.handler
            let persists = WorkoutSession.persists
            WorkoutSession.persists = false
            defer {
                WorkoutSession.persists = persists
                WorkoutControl.handler = handler
            }
            let names = ["Bench Press", "Deadlift"]
            let prior = Date(timeIntervalSince1970: 1_700_000_000)
            LiftHistory.add(names.map { logged($0, prior, 0, 405, 5) })
            let session = WorkoutSession()
            let lifts = try names.map { name in
                let exercise = try #require(ExerciseLibrary.named(name))
                return LiftHistory.apply(Lift.planned(exercise, scheme: "2 × 5", weight: 405, occurrenceID: name))
            }
            session.lifts = lifts
            session.reset()
            session.isActive = true
            session.showsLogger = false
            for (index, lift) in lifts.enumerated() {
                session.select(index)
                session.sets[lift.id] = [
                    SetEntry(weight: 425, reps: 1, prevWeight: 405, prevReps: 5),
                    SetEntry(weight: 405, reps: 5, prevWeight: 405, prevReps: 5)
                ]
                try #require(session.log(0))
            }
            session.select(0)
            #expect(session.debugActivityState.recordLift == "Deadlift")
            let bench = lifts[0].id
            let dead = lifts[1].id
            let original = try #require(session.sets[bench]?.first)
            let duplicate = try #require(session.sets[dead]?.first)
            session.sets[bench]?[0].id = duplicate.id
            #expect(session.debugActivityState.record == nil)
            #expect(session.debugActivityState.recordLift == nil)
            session.sets[bench]?[0] = original
            session.undoLast()
            session.undoLast()
            #expect(session.sets[bench]?.first == original)
            #expect(session.sets[dead]?.first?.done == false)
            #expect(session.debugActivityState.record == nil)
            #expect(session.setsDone == 1)
        }
    }
}
#endif
