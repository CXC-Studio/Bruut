#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Step consent, archived goals and reminder cancellation")
struct HealthV9Tests {
    @Test func neverInferOptIn() throws {
        let name = "stepTest." + UUID().uuidString
        let db = try #require(UserDefaults(suiteName: name))
        defer { db.removePersistentDomain(forName: name) }
        db.set(["2026-12-06": 5_500], forKey: StepLedger.legacyKey)
        db.set(Date.now, forKey: StepsStore.heavyLegsKey)
        #expect(!StepAdjustment.enabled(in: db))
        db.set("YES", forKey: StepAdjustment.key)
        #expect(!StepAdjustment.enabled(in: db))
        db.set(1, forKey: StepAdjustment.key)
        #expect(!StepAdjustment.enabled(in: db))
        StepAdjustment.setEnabled(true, in: db)
        #expect(StepAdjustment.enabled(in: db))
        #expect(StepGoal.goal(floor: 8_000, kind: .legDay).goal == 8_000)
        #expect(StepGoal.goal(floor: 8_000, kind: .legDay, adjustAfterLegs: true).goal == 5_500)
        #expect(StepGoal.goal(floor: 7_500, kind: .legDay, adjustAfterLegs: true).goal == 5_500)
        #expect(StepGoal.todayKind(sick: true, legsRecovering: true, adjustAfterLegs: true) == .sick)
        db.removeObject(forKey: StepAdjustment.key)
        #expect(!StepAdjustment.enabled(in: db))
    }

    @Test func migrationInJapanKeepsOldBytesAndCivilDay() throws {
        let name = "stepTest." + UUID().uuidString
        let db = try #require(UserDefaults(suiteName: name))
        defer { db.removePersistentDomain(forName: name) }
        let old = ["2026-12-06": 5_500, "2026-12-05": 0]
        db.set(old, forKey: StepLedger.legacyKey)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 8)))
        let today = StepTarget(goal: 8_000, kind: .normal, saved: true)
        let ledger = try #require(StepLedger.write(today, date: now, calendar: calendar, defaults: db))
        #expect(ledger.days["2026-12-07"]?.goal == 5_500)
        #expect(ledger.days["2026-12-06"]?.excused == true)
        #expect(ledger.savesLeft(on: now, calendar: calendar) == 1)
        #expect(db.dictionary(forKey: StepLedger.legacyKey) as? [String: Int] == old)
        let bytes = db.data(forKey: StepLedger.key)
        StepLedger.write(today, date: now, calendar: calendar, defaults: db)
        #expect(db.data(forKey: StepLedger.key) == bytes)
        let broken = Data("future".utf8)
        db.set(broken, forKey: StepLedger.key)
        #expect(StepLedger.write(today, date: now, calendar: calendar, defaults: db) == nil)
        #expect(db.data(forKey: StepLedger.key) == broken)
    }

    @Test func sixSurvivingRowsAndFinishTime() {
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let start = now.addingTimeInterval(-140_000)
        var rows = (0..<6).map {
            LoggedSet(lift: "Squat", date: start, position: $0, weight: 95, reps: 8,
                      repsRight: nil, rpe: nil, record: false, rowID: UUID())
        }
        var receipt = WorkoutLog(date: start, volume: 4_560, records: [], sleep: nil,
                                 topSet: nil, finished: now.addingTimeInterval(-129_540),
                                 stepLegRows: rows.compactMap(\.rowID))
        #expect(StepLegWork.latest(logs: [receipt], rows: rows, legacy: nil, now: now) == receipt.finished)
        #expect(StepLegWork.latest(logs: [], rows: rows, legacy: now, now: now) == nil)
        #expect(StepLegWork.latest(logs: [receipt], rows: Array(rows.prefix(5)), legacy: nil, now: now) == nil)
        #expect(StepLegWork.latest(logs: [receipt], rows: rows, legacy: nil, now: now.addingTimeInterval(60)) == nil)
        rows[0].dropOf = 0
        #expect(StepLegWork.latest(logs: [receipt], rows: rows, legacy: nil, now: now) == nil)
        rows[0].dropOf = nil
        receipt.finished = now.addingTimeInterval(1)
        #expect(StepLegWork.latest(logs: [receipt], rows: rows, legacy: nil, now: now) == nil)
    }

    @Test func widgetRequiresCurrentChoiceAndSnapshot() throws {
        let now = Date.now
        let cal = Calendar.current
        let day = cal.startOfDay(for: now)
        let hours = Array(repeating: 10, count: 24)
        let reading = TodaySteps.Reading(day: day, hours: hours, miles: nil)
        var snapshot = StepsSnapshot(asOf: now, day: day, steps: 0, goal: 5_500, hours: hours, week: [])
        func value(_ optedIn: Bool) -> StepsSnapshot? {
            TodaySteps.merged(reading, into: snapshot, now: now, calendar: cal, adjustAfterLegs: optedIn)
        }
        #expect(value(true) == nil)
        snapshot.floor = 8_000
        snapshot.legFinish = now
        #expect(value(true)?.goal == 8_000)
        snapshot.adjustAfterLegs = true
        #expect(value(true)?.goal == 5_500)
        #expect(value(false)?.goal == 8_000)
        #expect(value(false)?.steps == 240)
        snapshot.paused = true
        #expect(value(true)?.goal == 0)
    }

    @Test func durableStopRejectsSuspendedWork() throws {
        let name = "cueTest." + UUID().uuidString
        let db = try #require(UserDefaults(suiteName: name))
        defer { db.removePersistentDomain(forName: name) }
        var gate = TrainingCueGate(defaults: db)
        let ticket = gate.generation
        #expect(gate.permits(ticket))
        gate.pause()
        #expect(TrainingCueGate(defaults: db).paused)
        gate.resume()
        #expect(!gate.permits(ticket))
        #expect(gate.permits(gate.generation))
        let one = UUID()
        #expect(WorkoutSyncKey(one) == WorkoutSyncKey(one))
        #expect(WorkoutSyncKey(one) != WorkoutSyncKey(UUID()))
    }
}
#endif
