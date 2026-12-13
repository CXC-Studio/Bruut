#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Finish after clock rollback")
struct ClockRollbackTests {
    @Test func finishBeforeStartLeavesWorkoutOpen() throws {
        try #require(!Motion.uiTesting)
        let name = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: name))
        let priorWork = LiftHistory.defaults
        let priorLog = TrainingLog.defaults
        let persists = WorkoutSession.persists
        defer {
            LiftHistory.defaults = priorWork
            TrainingLog.defaults = priorLog
            WorkoutSession.persists = persists
            db.removePersistentDomain(forName: name)
        }
        LiftHistory.defaults = db
        TrainingLog.defaults = db
        WorkoutSession.persists = false
        let session = WorkoutSession()
        let bench = try #require(ExerciseLibrary.named("Bench Press"))
        let lift = Lift.planned(bench, scheme: "2 × 5", weight: 100)
        session.lifts = [lift]
        session.reset()
        session.isActive = true
        session.startedAt = Date.distantFuture
        let rows = try #require(session.sets[lift.id])
        session.sets[lift.id] = rows.map { row in
            var done = row
            done.done = true
            return done
        }
        let original = session.sets
        session.finish()
        #expect(session.isActive)
        #expect(session.finishedAt == nil)
        #expect(session.historySaveFailed)
        #expect(session.sets == original)
        #expect(TrainingLog.logs.isEmpty)
        #expect(LiftHistory.all.isEmpty)
        // Start is in the past, but Pause is still in the future.
        session.startedAt = Date.distantPast
        session.pausedAt = Date.distantFuture
        session.historySaveFailed = false
        session.finish()
        #expect(session.historySaveFailed)
        #expect(session.isActive && session.finishedAt == nil)
        #expect(session.sets == original)
        #expect(session.pausedAt == Date.distantFuture)
        #expect(session.pausedTotal == 0)
        #expect(TrainingLog.logs.isEmpty)
        #expect(LiftHistory.all.isEmpty)
    }
}
#endif
