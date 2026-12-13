#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// A synthetic second writer changes a single key after its first read.
/// Rolling back to the original bytes must never return the second value.
private final class SwapOnRead: UserDefaults {
    var replacement: (String, Data)?

    override func data(forKey key: String) -> Data? {
        let snapshot = super.data(forKey: key)
        if let (selected, bytes) = replacement, selected == key {
            replacement = nil
            super.set(bytes, forKey: key)
        }
        return snapshot
    }
}

@MainActor
@Suite("Receipt snapshots and evaluation time", .serialized)
struct ReceiptSnapshotTests {
    @Test func rollbackNeverBorrowsTheOtherWritersRowsOrReceipt() throws {
        let suite = UUID().uuidString
        let scratch = try #require(SwapOnRead(suiteName: suite))
        let history = LiftHistory.defaults
        let markers = TrainingLog.defaults
        defer {
            LiftHistory.defaults = history
            TrainingLog.defaults = markers
            scratch.removePersistentDomain(forName: suite)
        }
        let row = logged("Bench Press", TestDay.one, 0, 100, 10)
        var drop = row
        drop.dropOf = 0
        let log = WorkoutLog(date: TestDay.one, volume: 1000, records: [])
        for key in [LiftHistory.key, LiftHistory.dropsKey, TrainingLog.logKey] {
            LiftHistory.defaults = scratch
            TrainingLog.defaults = scratch
            let old = Data("[]".utf8)
            let fresh = key == TrainingLog.logKey
                ? try JSONEncoder().encode([log])
                : try JSONEncoder().encode([key == LiftHistory.key ? row : drop])
            scratch.set(old, forKey: key)
            scratch.replacement = (key, fresh)
            func count() -> Int {
                if key == TrainingLog.logKey { return TrainingLog.logs.count }
                return key == LiftHistory.key ? LiftHistory.all.count : LiftHistory.allDrops.count
            }
            let initial = count()
            #expect(initial == 0)
            #expect(scratch.replacement == nil)
            scratch.set(old, forKey: key)
            #expect(count() == 0)
            scratch.set(fresh, forKey: key)
            #expect(count() == 1)
        }
    }

    @Test func aRecordedFinishMustBeInsideTheEvidenceWindow() throws {
        let e = try #require(ExerciseLibrary.named("Push-Up"))
        let start = TestDay.one
        let now = TestDay.two
        for count in [3, 8, 9] {
            let lift = Lift.planned(e, scheme: "\(count) × 10", weight: 0)
            let rows = (0..<count).map { _ in entry(0, 10) }
            let request = LiftPrescription(lift: lift, rows: rows, temporary: false)
            let attempt = LiftAttempt(name: lift.name, request: request, rows: rows, skipped: false)
            let stored = rows.enumerated().map { index, row in
                LoggedSet(lift: lift.name, date: start, position: index, weight: 0, reps: 10,
                          record: false, prescription: index == 0 ? request : nil, qualified: true,
                          targetPosition: index, matchedTarget: true, rowID: row.id,
                          exerciseID: lift.exerciseID, equipment: lift.kit, hands: lift.hands,
                          unilateral: lift.unilateral, occurrence: lift.id)
            }
            withLiftHistory { _ in
                LiftHistory.add(stored)
                let cases: [(Date?, Bool)] = [
                    (nil, true), (start.addingTimeInterval(-1), false), (start, true),
                    (now, true), (now.addingTimeInterval(1), false)
                ]
                for (end, valid) in cases {
                    withTrainingLog { _ in
                        TrainingLog.add(WorkoutLog(date: start, volume: 0, records: [], finished: end, attempts: [attempt]))
                        let current = LiftHistory.verifiedReview(request, on: start, for: lift, now: now)
                        #expect((current?.qualified == true) == valid)
                        let early = LiftHistory.verifiedReview(request, on: start, for: lift, now: start.addingTimeInterval(-1))
                        #expect(early == nil)
                        #expect(LiftHistory.all.count == count)
                    }
                }
            }
        }
    }

    @Test func futureOrContradictoryMarkersCannotHideAReturnGap() {
        withTrainingLog { _ in
            let now = TestDay.one.addingTimeInterval(17 * 86_400)
            TrainingLog.add(WorkoutLog(date: now.addingTimeInterval(1), volume: 0, records: []))
            #expect(TrainingLog.daysSinceLast(now: now) == nil)
            TrainingLog.add(WorkoutLog(date: TestDay.one, volume: 0, records: []))
            TrainingLog.add(WorkoutLog(date: now.addingTimeInterval(-600), volume: 0, records: [],
                                       finished: now.addingTimeInterval(-601)))
            TrainingLog.add(WorkoutLog(date: now.addingTimeInterval(-300), volume: 0, records: [],
                                       finished: now.addingTimeInterval(1)))
            #expect(TrainingLog.daysSinceLast(now: now) == 17)
            TrainingLog.add(WorkoutLog(date: now.addingTimeInterval(-60), volume: 0, records: [], finished: now))
            #expect(TrainingLog.daysSinceLast(now: now) == 0)
        }
    }

    @Test func attendanceAndRecapCountOnlyCompletedDaysByEvaluation() throws {
        let calendar = TrainingLog.calendar
        let monday = try #require(calendar.dateInterval(of: .weekOfYear, for: TestDay.one)?.start)
        func instant(_ days: Int) throws -> Date {
            try #require(calendar.date(byAdding: .day, value: days, to: monday))
        }
        let now = try instant(2)
        let friday = try instant(4)
        let tuesday = try instant(1)
        let visits = [
            WorkoutLog(date: monday, volume: 100, records: []),
            WorkoutLog(date: friday, volume: 100, records: []),
            WorkoutLog(date: tuesday, volume: 100, records: [], finished: monday),
            WorkoutLog(date: now, volume: 100, records: [], finished: friday)
        ]
        let summary = TrainingLog.summary(logs: visits, restDays: [friday], target: 2, now: now, weeksBack: 2)
        #expect(summary.current?.sessions == 1)
        #expect(summary.current?.target == 2)
        #expect(summary.streak == 0)

        let next = try instant(7)
        let start = next.addingTimeInterval(-1800)
        let end = next.addingTimeInterval(1800)
        withTrainingLog { defaults in
            defaults.set(2, forKey: "daysPerWeek")
            TrainingLog.add(visits[0])
            TrainingLog.add(visits[2])
            TrainingLog.add(WorkoutLog(date: start, volume: 100, records: ["Sunday"], finished: end))
            let early = TrainingLog.recap(now: next)
            #expect(early.sessions == 1)
            #expect(early.streak == 0)
            let done = TrainingLog.recap(now: end)
            #expect(done.sessions == 2)
            #expect(done.streak == 1)
            #expect(done.records == ["Sunday"])
            #expect(TrainingLog.logs.count == 3)
        }
    }
}
#endif
