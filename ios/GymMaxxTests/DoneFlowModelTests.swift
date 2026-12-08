#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Finishing a workout puts Done up with its numbers ready: the logger goes,
/// Done shows, and what Done draws was worked out once by finish(), after
/// the workout went into the log, so its first frame has nothing log-wide
/// left to do. The same flow through the real covers is a UI test
/// (GymMaxxUITests/DoneFlowTests) that every push runs on two iPhones.
@MainActor
@Suite("Finishing shows Done", .serialized)
struct DoneFlowModelTests {
    /// The bench (4 sets) and the cable fly (3) in the logger, started half
    /// an hour ago, saving nothing outside the test's own suites.
    private func session() -> WorkoutSession {
        WorkoutSession.persists = false
        let s = WorkoutSession()
        s.lifts = [Mock.lifts[0], Mock.lifts[2]]
        s.reset()
        s.isActive = true
        s.startedAt = Date.now.addingTimeInterval(-30 * 60)
        s.showsLogger = true
        return s
    }

    @Test func finishingPutsDoneUpWithItsSummaryWorkedOut() throws {
        try withTrainingLog { _ in
            try withLiftHistory { _ in
                let s = session()
                #expect(s.doneSummary == nil)
                _ = s.log(0)
                _ = s.log(1)
                _ = s.log(2)
                s.finish()
                #expect(s.showsDone)
                #expect(!s.showsLogger)
                let done = try #require(s.doneSummary)
                // The same summary the log and the share card read.
                #expect(done.summary.sets == 3)
                #expect(done.summary.sets == s.summary?.sets)
                // A key per lift, the bench three sets of four in.
                #expect(done.glyphs.count == 2)
                #expect(done.shares == [0.75, 0])
                #expect(done.done.count == 1)
                #expect(done.week.target >= 1)
                // The workout is in the log before Done shows.
                #expect(TrainingLog.logs.contains { $0.volume == done.summary.volume && $0.name == done.summary.name })
                s.close()
                #expect(!s.showsDone)
                WorkoutSession.persists = true
            }
        }
    }

    /// Done drawn without finish()'s summary (a screen shown some other way)
    /// still works it out, from the same session.
    @Test func theSummaryCanBeWorkedOutFromTheSession() throws {
        try withTrainingLog { _ in
            try withLiftHistory { _ in
                let s = session()
                _ = s.log(0)
                s.finish()
                let again = DoneSummary.make(session: s)
                let kept = try #require(s.doneSummary)
                #expect(again.summary.sets == kept.summary.sets)
                #expect(again.shares == kept.shares)
                #expect(again.week.done == kept.week.done)
                s.close()
                WorkoutSession.persists = true
            }
        }
    }
}
#endif
