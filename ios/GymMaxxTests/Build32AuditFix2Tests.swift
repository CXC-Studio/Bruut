#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 32, audit fix 2: "Workout deleted · Undo" shows on whatever page is
/// on top, for ten seconds from when the deleted workout's page has closed,
/// and says so when Undo can't put it back.
@MainActor
@Suite("Build 32 audit: Undo after a delete", .serialized)
struct Build32AuditFix2Tests {
    private let deleted = Date(timeIntervalSince1970: 1_796_947_200)

    // MARK: The place

    @Test func onlyThePageOnTopDrawsIt() {
        #expect(DeletedToastPlace.top(profile: false, done: false) == .tabs)
        #expect(DeletedToastPlace.top(profile: true, done: false) == .profile)
        // Done covers Profile too, which is on its way out by then.
        #expect(DeletedToastPlace.top(profile: true, done: true) == .done)
        #expect(DeletedToastPlace.top(profile: false, done: true) == .done)
    }

    // MARK: The clock

    @Test func theTimeStartsWhenThePageHasClosed() {
        #expect(DeletedToastClock.stays == 10)
        let closed = deleted.addingTimeInterval(0.9)
        #expect(DeletedToastClock.ends(deleted: deleted, closed: closed) == closed.addingTimeInterval(10))
        // A slow page still gets its ten seconds.
        let late = deleted.addingTimeInterval(6)
        #expect(DeletedToastClock.ends(deleted: deleted, closed: late) == late.addingTimeInterval(10))
    }

    @Test func aPageThatNeverSaysSoDoesNotKeepItForGood() {
        #expect(DeletedToastClock.ends(deleted: deleted, closed: nil)
            == deleted.addingTimeInterval(DeletedToastClock.latestClose + 10))
        // The phone's clock set back in between.
        #expect(DeletedToastClock.ends(deleted: deleted, closed: deleted.addingTimeInterval(-3600))
            == deleted.addingTimeInterval(10))
    }

    // MARK: The words

    @Test func aFailedUndoSaysSoAndOffersNothing() {
        #expect(DeletedToastWords.message(failed: false) == "Workout deleted")
        #expect(DeletedToastWords.action(failed: false) == "Undo")
        #expect(DeletedToastWords.message(failed: true) == "Couldn’t put it back")
        #expect(DeletedToastWords.action(failed: true) == nil)
    }

    // MARK: The session

    /// A session on lists of its own, with one workout deleted.
    private func afterDelete(_ body: (WorkoutSession) throws -> Void) throws {
        try withTrainingLog { _ in
            try withLiftHistory { _ in
                let prior = WorkoutSession.persists
                let handler = WorkoutControl.handler
                WorkoutSession.persists = false
                defer {
                    WorkoutSession.persists = prior
                    WorkoutControl.handler = handler
                }
                for date in [TestDay.one, TestDay.two] {
                    LiftHistory.add([logged("Bench Press", date, 0, 200, 5)])
                    TrainingLog.add(WorkoutLog(date: date, volume: 1000, records: [], finished: date.addingTimeInterval(3600)))
                }
                let session = WorkoutSession()
                let undo = try WorkoutEdit.delete(try #require(WorkoutEdit.receipt(at: TestDay.two))).get()
                session.workoutDeleted(undo)
                try body(session)
            }
        }
    }

    @Test func undoPutsTheWorkoutBackAndTheToastGoes() throws {
        try afterDelete { s in
            #expect(s.deletedWorkout != nil)
            #expect(TrainingLog.logs.map(\.date) == [TestDay.one])
            s.deletedPageClosed()
            #expect(s.deletedWorkout != nil)
            s.undoDelete()
            #expect(s.deletedWorkout == nil)
            #expect(TrainingLog.logs.map(\.date) == [TestDay.one, TestDay.two])
        }
    }

    @Test func undoAfterTheLogMovedOnKeepsTheToastWithItsReason() throws {
        try afterDelete { s in
            let offered = s.deletedWorkout?.toastID
            TrainingLog.add(WorkoutLog(date: TestDay.three, volume: 100, records: [],
                                       finished: TestDay.three.addingTimeInterval(600)))
            s.undoDelete()
            #expect(s.deletedWorkout?.failed == true)
            // New words, so a new toast for VoiceOver.
            #expect(s.deletedWorkout?.toastID != offered)
            #expect(TrainingLog.logs.map(\.date) == [TestDay.one, TestDay.three])
            // Another tap changes nothing.
            s.undoDelete()
            #expect(s.deletedWorkout?.failed == true)
            #expect(TrainingLog.logs.map(\.date) == [TestDay.one, TestDay.three])
        }
    }
}
#endif
