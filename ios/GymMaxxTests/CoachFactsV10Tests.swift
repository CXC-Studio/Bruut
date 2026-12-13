#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Coach receipt explanations", .serialized)
struct CoachFactsV10Tests {
    @Test func samePerformanceDifferentAgreement() {
        let actual = [10, 9, 9]
        let first = CoachFacts.Gap(actual, targets: [11, 10, 9], style: nil, high: 12)
        let met = CoachFacts.Gap(actual, targets: [10, 9, 9], style: nil, high: 12)
        #expect(first.performed == 28)
        #expect(first.deficits == [1, 1, 0])
        #expect(first.additions == 2)
        #expect(met.additions == 0)
        #expect(first.ceilingGap == 8)
        #expect(met.ceilingGap == 8)
    }

    @Test func cappedTotalAndPositions() {
        let total = RepStyle(kind: .total, low: 8, high: 12, goal: 30)
        @MainActor func score(_ reps: [Int]) -> CoachFacts.Gap {
            CoachFacts.Gap(reps, targets: [8, 8, 8], style: total, high: 12)
        }
        let surplus = score([13, 9, 8])
        #expect(surplus.performed == 30)
        #expect(surplus.credited == 29)
        #expect(surplus.additions == 1)
        #expect(surplus.open == [1, 2])
        let floor = score([12, 11, 7])
        #expect(floor.credited == 30)
        #expect(floor.additions == 1)
        #expect(floor.deficits == [0, 0, 1])
        #expect(score([13, 7, 7]).additions == 4)
        #expect(score([12, 10, 8]).additions == 0)
        let fixed = CoachFacts.Gap([12, 10, 8], targets: [10, 10, 10], style: nil, high: 10)
        #expect(fixed.additions == 2)
    }

    @Test func onlyVerifiedRowsCompare() throws {
        let lift = Lift.planned(try #require(ExerciseLibrary.named("Push-Up")), scheme: "3 × 10",
                                weight: 0, occurrenceID: "coach-A")
        withLiftHistory { _ in
            withTrainingLog { _ in
                @MainActor func finish(_ reps: [Int], daysAgo: Int) -> CompletionReport {
                    let start = Date.now.addingTimeInterval(-Double(daysAgo * 86400 + 600))
                    var rows = (0..<3).map { _ in entry(0, 10) }
                    let request = LiftPrescription(lift: lift, rows: rows, temporary: false)
                    for i in reps.indices { rows[i].reps = reps[i] }
                    let attempt = LiftAttempt(name: lift.name, request: request, rows: rows, skipped: false)
                    let saved = rows.enumerated().map { i, row in
                        LoggedSet(lift: lift.name, date: start, position: i, weight: 0, reps: row.reps,
                                  record: false, prescription: i == 0 ? request : nil, qualified: false,
                                  targetPosition: i, matchedTarget: true, rowID: row.id, exerciseID: lift.exerciseID,
                                  equipment: lift.kit, hands: lift.hands, unilateral: lift.unilateral, occurrence: lift.id)
                    }
                    LiftHistory.add(saved)
                    TrainingLog.add(WorkoutLog(date: start, volume: 0, records: [], finished: start.addingTimeInterval(500),
                                               attempts: [attempt], sessionID: UUID()))
                    return CompletionReport.make(lifts: [lift], sets: [lift.id: Array(rows.reversed())],
                                                 prescriptions: [lift.id: request], finishedStart: start)
                }
                let first = finish([10, 9, 8], daysAgo: 7)
                #expect(first.rows.first?.coach?.previous == nil)
                let second = finish([10, 9, 9], daysAgo: 0)
                #expect(second.rows.first?.coach?.deltas == [0, 0, 1])
                #expect(second.rows.first?.coach?.compact == "Set 3 up 1 · 28 total")
                #expect(second.rows.first?.coach?.gap?.deficits == [0, 1, 1])
            }
        }
    }
}
#endif
