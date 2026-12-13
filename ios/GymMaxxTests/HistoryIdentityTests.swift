#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("History identity and retry", .serialized)
struct HistoryIdentityTests {
    @Test func duplicateEvidenceCannotEarnCredit() throws {
        let first = entry(135, 8)
        let valid = LiftPrescription(lift: newBench(), rows: [first], temporary: false)
        let repeated = LiftPrescription(lift: newBench(), rows: [first, first], temporary: false)
        #expect(!valid.qualifies([first, first]))
        #expect(!repeated.qualifies([first]))
        let load = try #require(EnteredLoad("12,125", unit: .kg))
        #expect(load.scaledKilograms == 1_212_500_000_000)
        let restored = try JSONDecoder().decode(EnteredLoad.self, from: JSONEncoder().encode(load))
        #expect(restored == load)
    }

    @Test func untickingTheFirstRecordPromotesTheNext() {
        withTrainingLog { _ in
            withLiftHistory { _ in
                let save = WorkoutSession.persists
                WorkoutSession.persists = false
                defer { WorkoutSession.persists = save }
                LiftHistory.add([logged("Bench Press", TestDay.one, 0, 125, 8)])
                let session = WorkoutSession()
                let lift = newBench()
                session.lifts = [lift]
                session.reset()
                session.isActive = true
                var first = entry(150, 8)
                first.isRecord = true
                session.sets[lift.id] = [first, entry(145, 8)]
                _ = session.log(0)
                #expect(session.sets[lift.id]?[1].isRecord == true)
            }
        }
    }

    @Test func finishRetryAndChangedSnapshot() {
        withTrainingLog { _ in
            withLiftHistory { _ in
                let row = entry(135, 6)
                var finished = logged("Bench Press", TestDay.one, 0, 135, 6)
                finished.rowID = row.id
                let log = WorkoutLog(date: TestDay.one, volume: 810, records: [])
                #expect(HistoryCommit.finish(log, rows: [finished]) == .saved)
                #expect(HistoryCommit.finish(log, rows: [finished]) == .duplicate)
                var changed = row
                changed.reps = 5
                #expect(!HistoryCommit.alreadySaved(start: TestDay.one, sets: ["a": [changed]], drops: [:], note: nil))
                #expect(TrainingLog.logs.count == 1)
                #expect(LiftHistory.all == [finished])
            }
        }
    }
    @Test func movedRowsAndSessionsCannotBeCreditedTwice() {
        withTrainingLog { _ in
            withLiftHistory { _ in
                let id = UUID()
                var row = logged("Press", TestDay.one, 0, 135, 8)
                row.rowID = UUID()
                row.occurrence = "first"
                var log = WorkoutLog(date: TestDay.one, volume: 1080, records: [], sessionID: id)
                #expect(HistoryCommit.finish(log, rows: [row]) == .saved)
                row.weight = 136
                #expect(HistoryCommit.finish(log, rows: [row]) == .failed)
                row.date = TestDay.two
                log.date = TestDay.two
                log.sessionID = UUID()
                #expect(HistoryCommit.finish(log, rows: [row]) == .failed)
                row.rowID = UUID()
                log.sessionID = id
                #expect(HistoryCommit.finish(log, rows: [row]) == .failed)
                #expect(TrainingLog.logs.count == 1 && LiftHistory.all.count == 1)
            }
        }
    }

    @Test func projectedEqualityAloneCannotEarnTheTarget() throws {
        let source = try #require(EnteredLoad("61", unit: .kg))
        #expect(Units.pounds(61, .kg) == 134)
        #expect(!source.matchesTarget(pounds: 134, displayUnit: "lb"))
        #expect(source.matchesTarget(pounds: 134, displayUnit: "kg"))
        #expect(!source.matchesTarget(pounds: Int.max, displayUnit: "lb"))
        #expect(!source.matchesTarget(pounds: 134, displayUnit: nil))
    }

    @Test func aDropRetainsItsParentAndCanStandAloneInTheLog() throws {
        try withTrainingLog { _ in
            try withLiftHistory { _ in
                var work = entry(135, 8)
                work.done = false
                let drop = DropEntry(parent: work.id, weight: 95, reps: 8, done: true)
                let first = DropSets.logged(lift: "Press", date: TestDay.one, sets: [work], drops: [drop])
                var row = try #require(first.first)
                row.occurrence = "first"
                #expect(row.parentRowID == work.id)
                let log = WorkoutLog(date: TestDay.one, volume: 760, records: [], sessionID: UUID())
                #expect(HistoryCommit.finish(log, rows: [row]) == .saved)
                #expect(LiftHistory.all.isEmpty && LiftHistory.allDrops.count == 1)
                #expect(HistoryCommit.alreadySaved(start: TestDay.one, sets: ["first": [work]],
                                                  drops: ["first": [drop]], note: nil, sessionID: log.sessionID))
                var changed = drop
                changed.parent = UUID()
                #expect(!HistoryCommit.alreadySaved(start: TestDay.one, sets: ["first": [work]],
                                                   drops: ["first": [changed]], note: nil, sessionID: log.sessionID))
            }
        }
    }

    @Test func renamingOneCustomIdentityDoesNotRelabelAnother() {
        withLiftHistory { _ in
            var old = logged("Row", TestDay.one, 0, 75, 8)
            old.exerciseID = "deleted"
            var fresh = logged("Row", TestDay.two, 0, 100, 8)
            fresh.exerciseID = "active"
            LiftHistory.add([old, fresh])
            LiftHistory.rename("Row", to: "Cable row", exerciseID: "active")
            #expect(LiftHistory.sets(for: "Row") == [old])
            #expect(LiftHistory.sets(for: "Cable row").map(\.exerciseID) == ["active"])
        }
    }
}
#endif
