#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// "Up on last time" from a finished, saved workout: the rows carry no
/// trend there, so the list comes from the coach's verified facts: more
/// reps at the same weight, a heavier weight, or less help.
@MainActor
@Suite("Up on last time after Finish", .serialized)
struct FinishedReceiptUpsTests {
    /// Saves a visit the way Finish does, then builds its report and receipt.
    private func finish(_ lift: Lift, at weight: Int = 0, _ reps: [Int], daysAgo: Int, number: Int) -> (report: CompletionReport, receipt: DoneReceipt) {
        let start = Date.now.addingTimeInterval(-Double(daysAgo * 86400 + 600))
        var rows = reps.map { _ in entry(weight, 10) }
        let request = LiftPrescription(lift: lift, rows: rows, temporary: false)
        for i in reps.indices { rows[i].reps = reps[i] }
        let met = request.qualifies(rows)
        let attempt = LiftAttempt(name: lift.name, request: request, rows: rows, skipped: false)
        let saved = rows.enumerated().map { i, row in
            LoggedSet(lift: lift.name, date: start, position: i, weight: weight, reps: row.reps,
                      record: false, prescription: i == 0 ? request : nil, qualified: met,
                      targetPosition: i, matchedTarget: true, rowID: row.id, exerciseID: lift.exerciseID,
                      equipment: lift.kit, hands: lift.hands, unilateral: lift.unilateral,
                      gymKind: request.gymKind, occurrence: lift.id, stationID: request.stationID)
        }
        LiftHistory.add(saved)
        TrainingLog.add(WorkoutLog(date: start, volume: 0, records: [], finished: start.addingTimeInterval(500),
                                   attempts: [attempt], sessionID: UUID()))
        let report = CompletionReport.make(lifts: [lift], sets: [lift.id: rows],
                                           prescriptions: [lift.id: request], finishedStart: start)
        return (report: report, receipt: DoneReceipt.make(report: report, volume: 0, lastVolume: nil, number: number))
    }

    @Test func moreRepsThanTheLastVerifiedVisitAreListed() throws {
        let lift = Lift.planned(try #require(ExerciseLibrary.named("Push-Up")), scheme: "3 × 10",
                                weight: 0, occurrenceID: "ups-A")
        withLiftHistory { _ in
            withTrainingLog { _ in
                // Nothing to compare with yet.
                let first = finish(lift, [10, 9, 8], daysAgo: 14, number: 2)
                #expect(first.receipt.ups.isEmpty)

                // Up one rep. The saved visit still shows no unverified trend.
                let second = finish(lift, [10, 9, 9], daysAgo: 7, number: 3)
                #expect(second.report.rows.first?.trend == nil)
                #expect(second.receipt.ups.map(\.lift) == ["Push-Up"])
                #expect(second.receipt.ups.first?.line == "28 reps · was 27")
                #expect(second.receipt.ups.first?.gain == "1 rep")
                #expect(second.receipt.ups.first?.spoken == "Push-Up, 1 rep more than last time")

                // Down on last time: not listed.
                let third = finish(lift, [9, 9, 9], daysAgo: 0, number: 4)
                #expect(third.report.rows.first?.coach?.previous != nil)
                #expect(third.receipt.ups.isEmpty)
            }
        }
    }

    @Test func aHeavierWeightIsListedAndTheSameVisitIsNot() throws {
        let lift = Lift.planned(try #require(ExerciseLibrary.named("Bench Press")), scheme: "3 × 10",
                                weight: 60, occurrenceID: "ups-B")
        withLiftHistory { _ in
            withTrainingLog { _ in
                #expect(finish(lift, at: 60, [10, 10, 10], daysAgo: 21, number: 2).receipt.ups.isEmpty)

                // The same weight for the same reps: nothing went up.
                let same = finish(lift, at: 60, [10, 10, 10], daysAgo: 14, number: 3)
                #expect(same.report.rows.first?.coach?.last != nil)
                #expect(same.receipt.ups.isEmpty)

                // 60 to 65 lb for the same reps.
                let heavier = finish(lift, at: 65, [10, 10, 10], daysAgo: 7, number: 4)
                #expect(heavier.report.rows.first?.trend == nil)
                #expect(heavier.report.rows.first?.coach?.previous == nil)
                #expect(heavier.receipt.ups.map(\.lift) == ["Bench Press"])
                #expect(heavier.receipt.ups.first?.line == "65 × 10 · was 60 × 10")
                #expect(heavier.receipt.ups.first?.gain == "5 lb")
                #expect(heavier.receipt.ups.first?.spoken == "Bench Press, up 5 pounds on last time")

                // Back to 60: down on last time, whatever an older visit at
                // 60 did.
                let lighter = finish(lift, at: 60, [11, 11, 11], daysAgo: 0, number: 5)
                #expect(lighter.report.rows.first?.coach?.previous != nil)
                #expect(lighter.receipt.ups.isEmpty)
            }
        }
    }

    @Test func lessHelpOnAnAssistedLiftIsUp() throws {
        // An assisted lift compares only on a machine you've named.
        let prefs = UserDefaults.standard
        let stations = prefs.object(forKey: StationBook.key)
        let gym = prefs.object(forKey: "gymKind")
        defer {
            prefs.set(stations, forKey: StationBook.key)
            prefs.set(gym, forKey: "gymKind")
        }
        prefs.removeObject(forKey: StationBook.key)
        prefs.set(0, forKey: "gymKind")
        let lift = Lift.planned(try #require(ExerciseLibrary.named("Assisted Pull-Up")), scheme: "3 × 10",
                                weight: 50, occurrenceID: "ups-C")
        try #require(StationBook.create(name: "Fixture", ratio: "", kit: lift.kit, exerciseID: lift.exerciseID))
        withLiftHistory { _ in
            withTrainingLog { _ in
                #expect(finish(lift, at: 50, [10, 10, 10], daysAgo: 14, number: 2).receipt.ups.isEmpty)

                let less = finish(lift, at: 45, [10, 10, 10], daysAgo: 7, number: 3)
                #expect(less.receipt.ups.map(\.lift) == ["Assisted Pull-Up"])
                #expect(less.receipt.ups.first?.line == "45 × 10 · was 50 × 10")
                #expect(less.receipt.ups.first?.gain == "5 lb less help")
                #expect(less.receipt.ups.first?.spoken == "Assisted Pull-Up, 5 pounds less help than last time")

                // More help is a bigger number, and not up.
                let more = finish(lift, at: 55, [10, 10, 10], daysAgo: 0, number: 4)
                #expect(more.report.rows.first?.coach?.last != nil)
                #expect(more.receipt.ups.isEmpty)
            }
        }
    }
}
#endif
