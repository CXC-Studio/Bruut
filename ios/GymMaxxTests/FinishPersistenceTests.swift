#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Unlike the demo UI walk, use the normal Finish writer. Keep the two lists in
/// one disposable preferences suite. Invalidating caches is not a process kill.
@MainActor
@Suite("Finish persistence", .serialized)
struct FinishPersistenceTests {
    @Test func finishMigratesLegacyRowsAndRetriesAfterCacheReset() throws {
        try #require(!Motion.uiTesting)
        let scratch = scratchDefaults()
        let previousLifts = LiftHistory.defaults
        let previousLog = TrainingLog.defaults
        defer {
            LiftHistory.defaults = previousLifts
            TrainingLog.defaults = previousLog
            scratch.defaults.removePersistentDomain(forName: scratch.name)
        }
        let old = logged("Bench Press", TestDay.one, 0, 95, 8)
        let prior = try JSONEncoder().encode([old])
        scratch.defaults.set(prior, forKey: LiftHistory.key)
        LiftHistory.defaults = scratch.defaults
        TrainingLog.defaults = scratch.defaults
        var work = logged("Bench Press", TestDay.two, 0, 100, 8)
        work.rowID = UUID()
        work.occurrence = "bench"
        let receipt = WorkoutLog(date: TestDay.two, volume: 800, records: [], sessionID: UUID())
        #expect(HistoryCommit.finish(receipt, rows: [work]) == .saved)
        let reopened = try #require(UserDefaults(suiteName: scratch.name))
        LiftHistory.defaults = reopened
        TrainingLog.defaults = reopened
        #expect(reopened.data(forKey: LiftHistory.key + "-backup") == prior)
        #expect(LiftHistory.all == [old, work])
        #expect(TrainingLog.logs == [receipt])
        #expect(HistoryCommit.finish(receipt, rows: [work]) == .duplicate)
        var changed = work
        changed.reps = 9
        #expect(HistoryCommit.finish(receipt, rows: [changed]) == .failed)
        #expect(LiftHistory.all == [old, work])
        #expect(TrainingLog.logs == [receipt])
    }
}
#endif
