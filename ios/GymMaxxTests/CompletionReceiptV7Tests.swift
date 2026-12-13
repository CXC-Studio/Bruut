#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Advice after Finish", .serialized)
struct CompletionReceiptV7Tests {
    @Test func doneRequiresTheSameSavedEvidenceAsTheNextVisit() throws {
        let exercise = try #require(ExerciseLibrary.named("Push-Up"))
        let lift = Lift.planned(exercise, scheme: "3 × 10", weight: 0, occurrenceID: "A")
        let rows = (0..<3).map { _ in entry(0, 10) }
        let request = LiftPrescription(lift: lift, rows: rows, temporary: false)
        let attempt = LiftAttempt(name: lift.name, request: request, rows: rows, skipped: false)
        let date = Date.now.addingTimeInterval(-600)
        let saved = rows.enumerated().map { i, row in
            LoggedSet(lift: lift.name, date: date, position: i, weight: 0, reps: row.reps,
                      record: false, prescription: i == 0 ? request : nil, qualified: true,
                      targetPosition: i, matchedTarget: true, rowID: row.id,
                      exerciseID: lift.exerciseID, equipment: lift.kit, hands: lift.hands,
                      unilateral: lift.unilateral, occurrence: lift.id)
        }
        withLiftHistory { _ in
            withTrainingLog { _ in
                let report = { @MainActor in
                    CompletionReport.make(lifts: [lift], sets: [lift.id: rows],
                                          prescriptions: [lift.id: request], finishedStart: date)
                }
                LiftHistory.add(saved)
                let noMarker = report()
                #expect(noMarker.sets == 3)
                #expect(noMarker.next.isEmpty)
                TrainingLog.add(WorkoutLog(date: date, volume: 0, records: [], attempts: [attempt]))
                let clean = report()
                #expect(clean.next.first?.verdict == "One more rep")
                var duplicate = saved[1]
                duplicate.date = date.addingTimeInterval(-60)
                duplicate.lift = "Bench Press"
                duplicate.occurrence = "B"
                LiftHistory.add([duplicate])
                let conflicting = report()
                #expect(conflicting.sets == 3)
                #expect(conflicting.next.isEmpty)
                #expect(LiftHistory.all.count == 4)
            }
        }
    }
}
#endif
