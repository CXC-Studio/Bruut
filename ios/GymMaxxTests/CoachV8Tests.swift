#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Coach continuity", .serialized)
struct CoachV8Tests {
    @Test func activityUnitAndPlateCount() throws {
        typealias State = WorkoutActivityAttributes.ContentState
        var state = State(phase: .ready, lift: "Bench Press", set: 1, of: 3, load: "85 × 5",
                          done: 0, total: 3, plates: Array(repeating: 2.5, count: 8), loadUnit: .lb)
        let captured = try JSONDecoder().decode(State.self, from: JSONEncoder().encode(state))
        #expect(captured.drawablePlates?.count == 8)
        #expect(captured.labeledLoad == "85 lb × 5")
        state.load = "90 × 5"
        state.plates?.append(2.5)
        #expect(state.drawablePlates == nil)
        #expect(state.labeledLoad == "90 lb × 5")
        state.loadUnit = nil
        state.plates = [2.5]
        let legacy = try JSONDecoder().decode(State.self, from: JSONEncoder().encode(state))
        #expect(legacy.drawablePlates == nil)
        #expect(legacy.labeledLoad == "90 × 5")
        let trained = try #require(TrainDoneLift.lifts([logged("Bench Press", TestDay.one, 0, 220, 5)]).first)
        #expect(trained.labeledValue(.kg) == "100 kg")
        #expect(trained.labeledValue(.lb) == "220 lb")
    }

    @Test func earnedProgramScore() throws {
        var slot = ProgramSlot(lift: "Bench Press", sets: 2, scheme: .fixed(reps: 5), rest: 120)
        #expect(slot.usableCounts)
        slot.scheme = .fixed(reps: .max)
        #expect(!slot.usableCounts)
        slot.scheme = .range(low: 8, high: 12)
        slot.sets = -1
        #expect(!slot.usableCounts)
        let exercise = try #require(ExerciseLibrary.named("Bench Press"))
        let lift = Lift.planned(exercise, scheme: "2 × 5", weight: 100, occurrenceID: exercise.id + "-p0")
        let rows = [entry(100, 5), entry(100, 5)]
        let request = LiftPrescription(lift: lift, rows: rows, temporary: false, program: true)
        let attempt = LiftAttempt(name: lift.name, request: request, rows: rows, skipped: false)
        let session = UUID(), start = UUID()
        let marker = WorkoutLog(date: TestDay.one, volume: 1000, records: [], finished: TestDay.two,
                                attempts: [attempt], sessionID: session, programID: "novice", programStartID: start)
        let evidence = rows.enumerated().map { index, row in
            LoggedSet(lift: lift.name, date: marker.date, position: index, weight: row.weight,
                      reps: row.reps, record: false, prescription: index == 0 ? request : nil,
                      qualified: true, targetPosition: index, matchedTarget: true, rowID: row.id,
                      exerciseID: lift.exerciseID, equipment: lift.kit, hands: lift.hands,
                      unilateral: lift.unilateral, gymKind: request.gymKind, occurrence: lift.id)
        }
        var score = SlotMemory(weight: 100, reps: [5, 5], hit: true, planned: 2, scoredAt: TestDay.one,
                               targets: [5, 5], source: .init(session: session, start: start, occurrence: lift.id,
                                                             key: "bench", weight: 100, testedMax: nil))
        withLiftHistory { _ in
            withTrainingLog { _ in
                @MainActor func supported() -> Bool {
                    ProgramEngine.scoreIsSupported(score, exercise: exercise, program: "novice", now: TestDay.three)
                }
                LiftHistory.store.save(evidence)
                #expect(!supported())
                TrainingLog.save([marker])
                #expect(supported())
                score.weight = 155
                #expect(!supported())
                score.weight = 100
                score.source = nil // A legacy score still has one clear receipt.
                #expect(supported())
                TrainingLog.save([marker, marker])
                #expect(!supported())
            }
        }
    }

    @Test func consecutiveReturns() throws {
        let exercise = try #require(ExerciseLibrary.named("Bench Press"))
        let lift = Lift.planned(exercise, scheme: "2 × 5", weight: 100, occurrenceID: exercise.id + "-p0")
        let rows = [entry(90, 5), entry(90, 5)]
        var first = logged(lift.name, TestDay.two, 0, 90, 5)
        first.occurrence = lift.id
        first.prescription = LiftPrescription(lift: lift, rows: rows, temporary: true, program: true)
        var second = logged(lift.name, TestDay.two, 1, 90, 5)
        second.occurrence = lift.id
        withLiftHistory { _ in
            withTrainingLog { _ in
                LiftHistory.store.save([logged(lift.name, TestDay.one, 0, 100, 5), first, second])
                #expect(ProgramEngine.returnCeiling(lift.name, now: TestDay.three) == 100)
            }
        }
    }
}
#endif
