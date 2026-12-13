#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Simulate an observed replacement between two synchronous store operations.
private final class HistoryInterference: UserDefaults {
    var afterRead: (String, Data)?
    var afterBackup: (String, Data)?
    var clearWorkOnMarkerRead = false
    var clearWorkOnMarkerWrite = false

    override func data(forKey key: String) -> Data? {
        let old = super.data(forKey: key)
        if clearWorkOnMarkerRead, key == "workoutLog" {
            clearWorkOnMarkerRead = false
            super.set(Data("[]".utf8), forKey: "liftSets")
        }
        if let (target, bytes) = afterRead, target == key {
            afterRead = nil
            super.set(bytes, forKey: key)
        }
        return old
    }

    override func set(_ value: Any?, forKey key: String) {
        super.set(value, forKey: key)
        if clearWorkOnMarkerWrite, key == "workoutLog" {
            clearWorkOnMarkerWrite = false
            super.set(Data("[]".utf8), forKey: "liftSets")
        }
        if let (target, bytes) = afterBackup, key == target + "-backup" {
            afterBackup = nil
            super.set(bytes, forKey: target)
        }
    }
}

@MainActor
@Suite("History safety", .serialized)
struct HistorySafetyTests {
    private func isolated(_ run: (HistoryInterference) throws -> Void) throws {
        let suite = UUID().uuidString
        let db = try #require(HistoryInterference(suiteName: suite))
        let sets = LiftHistory.defaults, logs = TrainingLog.defaults
        defer {
            LiftHistory.defaults = sets
            TrainingLog.defaults = logs
            db.removePersistentDomain(forName: suite)
        }
        LiftHistory.defaults = db
        TrainingLog.defaults = db
        try run(db)
    }

    @Test func aChangedWorkingListInvalidatesFinishAndRetry() throws {
        try isolated { db in
            var row = logged("Bench Press", TestDay.one, 0, 100, 10)
            row.rowID = UUID()
            row.occurrence = "A"
            let log = WorkoutLog(date: row.date, volume: 1000, records: [], sessionID: UUID())
            db.clearWorkOnMarkerWrite = true
            #expect(HistoryCommit.finish(log, rows: [row]) == .failed)
            #expect(db.data(forKey: LiftHistory.key) == Data("[]".utf8))
            #expect(TrainingLog.logs.isEmpty)
            #expect(HistoryCommit.finish(log, rows: [row]) == .saved)
            db.clearWorkOnMarkerRead = true
            #expect(HistoryCommit.finish(log, rows: [row]) == .failed)
            #expect(LiftHistory.all.isEmpty)
            #expect(TrainingLog.logs == [log])
        }
    }

    @Test func legacyMigrationCannotResurrectADeletedRoutine() throws {
        try isolated { db in
            let prior = SavedRoutines.defaults
            SavedRoutines.defaults = db
            defer { SavedRoutines.defaults = prior }
            let exercise = try #require(ExerciseLibrary.named("Bench Press"))
            let lift = Lift.planned(exercise, scheme: "5 × 5", weight: 185)
            var old = SavedPlan(name: "Five", lifts: [lift.saved])
            old.routineID = nil
            let bytes = try JSONEncoder().encode([old])
            let key = SavedRoutines.key
            db.set(bytes, forKey: key)
            db.afterRead = (key, Data("[]".utf8))
            #expect(SavedRoutines.all.isEmpty)
            #expect(db.data(forKey: key) == Data("[]".utf8))
            db.set(bytes, forKey: key)
            let assigned = try #require(SavedRoutines.all.first?.routineID)
            #expect(SavedRoutines.all.first?.routineID == assigned)
            #expect(db.data(forKey: key + "-backup") == bytes)
        }
    }

    @Test func duplicatedSessionCannotEarnAttendance() {
        let id = UUID()
        let a = WorkoutLog(date: TestDay.one, volume: 1000, records: [], sessionID: id)
        let b = WorkoutLog(date: TestDay.two, volume: 1000, records: [], sessionID: id)
        let valid = WorkoutLog(date: TestDay.three, volume: 1000, records: [])
        #expect(TrainingLog.verifiedVisits([a, b, valid], now: TestDay.three) == [valid])
        #expect(TrainingLog.verifiedVisits([a, b], now: TestDay.one).isEmpty)
    }

    @Test func aNoteCannotReplaceTheOtherWritersVisit() throws {
        try isolated { db in
            let id = UUID()
            let log = WorkoutLog(date: TestDay.one, volume: 1000, records: [], sessionID: id)
            var external = log
            external.note = "Other copy"
            let incoming = try JSONEncoder().encode([external])
            let key = TrainingLog.logKey
            for duringBackup in [false, true] {
                db.set(try JSONEncoder().encode([log]), forKey: key)
                if duringBackup { db.afterBackup = (key, incoming) }
                else { db.afterRead = (key, incoming) }
                #expect(!TrainingLog.setNote("Draft edit", forWorkoutAt: log.date))
                #expect(db.data(forKey: key) == incoming)
            }
            #expect(!TrainingLog.setNote("New", forWorkoutAt: log.date, sessionID: id))
            #expect(!TrainingLog.setNote("New", forWorkoutAt: log.date, sessionID: UUID(), previousNote: external.note))
            #expect(TrainingLog.setNote("New", forWorkoutAt: log.date, sessionID: id, previousNote: external.note))
            #expect(TrainingLog.logs.first?.note == "New")
        }
    }

    @Test func changedPreviewRetriesOnceAndDeletionStaysDeleted() throws {
        try isolated { db in
            let key = LiftHistory.key
            let one = try JSONEncoder().encode([logged("Bench Press", TestDay.one, 0, 100, 10)])
            let none = Data("[]".utf8)
            db.set(one, forKey: key)
            db.afterRead = (key, none)
            let removed = LiftHistory.withSnapshot { LiftHistory.all }
            #expect(removed.isEmpty)
            db.set(one, forKey: key)
            let restored = LiftHistory.withSnapshot { LiftHistory.all }
            #expect(restored.count == 1)
            db.removeObject(forKey: key)
            #expect(LiftHistory.all.isEmpty)
        }
    }

    @Test func unsupportedStoresAreNeverReplaced() throws {
        try isolated { db in
            let key = LiftHistory.key
            db.set("wrong type", forKey: key)
            #expect(!LiftHistory.store.save([]))
            #expect(db.string(forKey: key) == "wrong type")
            let future = Data(#"{"version":99,"items":[]}"#.utf8)
            db.set(future, forKey: key)
            #expect(!LiftHistory.store.save([]))
            #expect(db.data(forKey: key) == future)
        }
    }

    @Test func workingAndDropIdentityMustBeDistinctAndReadable() throws {
        try isolated { db in
            let exercise = try #require(ExerciseLibrary.named("Bench Press"))
            let lift = Lift.planned(exercise, scheme: "3 × 10", weight: 100)
            let rows = (0..<3).map { _ in entry(100, 10) }
            let request = LiftPrescription(lift: lift, rows: rows, temporary: false)
            let attempt = LiftAttempt(name: lift.name, request: request, rows: rows, skipped: false)
            let work = rows.enumerated().map { index, row in
                LoggedSet(lift: lift.name, date: TestDay.one, position: index, weight: 100, reps: 10,
                          record: false, prescription: index == 0 ? request : nil, qualified: true,
                          targetPosition: index, matchedTarget: true, rowID: row.id,
                          exerciseID: lift.exerciseID, equipment: lift.kit, hands: lift.hands,
                          unilateral: lift.unilateral, occurrence: lift.id)
            }
            LiftHistory.add(work)
            #expect(LiftHistory.committedSets(now: TestDay.two).isEmpty)
            let log = WorkoutLog(date: TestDay.one, volume: 3000, records: [], finished: TestDay.one,
                                 attempts: [attempt], sessionID: UUID())
            TrainingLog.add(log)
            @MainActor func earned() -> Bool {
                LiftHistory.verifiedReview(request, on: TestDay.one, for: lift, now: TestDay.two)?.qualified == true
            }
            #expect(earned())
            let key = LiftHistory.dropsKey
            var other = work[0]
            other.lift = "Back Squat"
            other.dropOf = 0
            db.set(try JSONEncoder().encode([other]), forKey: key)
            #expect(!earned())
            db.removeObject(forKey: key)
            #expect(earned())
            db.set("unreadable", forKey: key)
            #expect(!earned())
            db.set(Data("{".utf8), forKey: key)
            #expect(!earned())
            #expect(LiftHistory.committedSets(now: TestDay.two).isEmpty)
            #expect(db.data(forKey: key) == Data("{".utf8))
            #expect(LiftHistory.all == work)
            db.removeObject(forKey: key)
            #expect(earned())
            #expect(LiftHistory.committedSets(now: TestDay.two) == work)
        }
    }

    @Test func aRestoredLabelCannotClaimAnotherLiftsBest() throws {
        try isolated { _ in
            let exercise = try #require(ExerciseLibrary.named("Bench Press"))
            let bench = Lift.planned(exercise, scheme: "3 × 10", weight: 100)
            var saved = bench.saved
            saved.name = "Back Squat"
            var row = logged(saved.name, TestDay.one, 0, 185, 10)
            row.exerciseID = bench.exerciseID
            LiftHistory.add([row])
            #expect(LiftHistory.apply(Lift(saved: saved)).best == 0)
            #expect(LiftHistory.all == [row])
        }
    }
}
#endif
