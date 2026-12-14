#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Routine targets and optional practice", .serialized)
struct RoutineCoachingTests {
    @Test func useTheMarkForLoadChecks() {
        #expect(!WorkoutSession.needsLoadCheck(72, reference: 55, unit: .kg))
        #expect(WorkoutSession.needsLoadCheck(65, reference: 50, unit: .kg))
        #expect(!WorkoutSession.needsLoadCheck(72, reference: 55, unit: .kg, entered: EnteredLoad("32.5", unit: .kg)))
        #expect(WorkoutSession.needsLoadCheck(72, reference: 55, unit: .kg, entered: EnteredLoad("72", unit: .lb)))
        #expect(!WorkoutSession.needsLoadCheck(130, reference: 100))
        #expect(WorkoutSession.needsLoadCheck(131, reference: 100))
        #expect(!WorkoutSession.needsLoadCheck(Int.max, reference: Int.max))
    }

    @Test func useTheMarkOnThePair() {
        let k = Progression.Kit(equipment: .dumbbell, step: 6, rack: .standardKg, bells: [], unit: .kg)
        let limit = Progression.Numbers(weight: Units.pounds(25, .kg), reps: 10)
        let small = Progression.Numbers(weight: Units.pounds(22.5, .kg), reps: 10)
        #expect(Progression.up(limit, kit: k) == .init(weight: Units.pounds(27.5, .kg), reps: 10))
        // 22.5 to 25 kg is 11%, but it is the rack's usual 2.5 kg gap: the
        // first equipment step passes the cap (build 19; a rep until build 18).
        #expect(Progression.up(small, kit: k) == .init(weight: Units.pounds(25, .kg), reps: 10))
        // Past a missing size the cap still holds, on the kilogram marks.
        var gap = k
        gap.rack = DumbbellRack(slots: Array(stride(from: 25, through: 500, by: 25)), missing: [250], unit: .kg)
        #expect(Progression.up(small, kit: gap) == .init(weight: small.weight, reps: 11))
    }

    @Test func reportTheOriginalPositionAndSide() throws {
        let e = try #require(ExerciseLibrary.named("Single-Arm DB Row"))
        let lift = Lift.planned(e, scheme: "3 × 10", weight: 50)
        let rows = [12, 10, 8].map { SetEntry(weight: 50, reps: $0, prevWeight: 0, prevReps: 0,
                                            done: true, repsRight: $0) }
        let original = LiftPrescription(lift: lift, rows: rows, temporary: false)
        #expect(original.qualifies(rows))
        var actual = rows
        actual[2].repsRight = 7
        let result = original.review(actual.reversed())
        #expect(!result.qualified)
        #expect(result.shortfalls == [.init(index: 2, side: "right", actual: 7, target: 8)])
        var replacement = actual[1]
        replacement.id = UUID()
        let partial = original.review([actual[0], replacement, actual[2]])
        #expect(partial.completed == 2)
        #expect(!partial.complete)
    }

    @Test func onlyOneOccurrenceMayClaimAWorkingSet() throws {
        let push = try #require(ExerciseLibrary.named("Push-Up"))
        let bench = try #require(ExerciseLibrary.named("Bench Press"))
        let lift = Lift.planned(push, scheme: "3 × 10", weight: 0, occurrenceID: "A")
        let other = Lift.planned(bench, scheme: "1 × 8", weight: 100, occurrenceID: "B")
        let rows = (0..<4).map { _ in entry(0, 10) }
        let request = LiftPrescription(lift: lift, rows: Array(rows.prefix(3)), temporary: false)
        let attempt = LiftAttempt(name: lift.name, request: request, rows: rows, skipped: false)
        let saved = rows.enumerated().map { i, row in
            LoggedSet(lift: lift.name, date: TestDay.two, position: i, weight: 0, reps: row.reps,
                      record: false, prescription: i == 0 ? request : nil, qualified: true,
                      targetPosition: i < 3 ? i : nil, matchedTarget: i < 3, rowID: row.id,
                      exerciseID: lift.exerciseID, equipment: lift.kit, hands: lift.hands,
                      unilateral: lift.unilateral, occurrence: lift.id)
        }
        enum Conflict { case none, sameVisit, pastVisit, duplicateRow }
        for conflict in [Conflict.none, .sameVisit, .pastVisit, .duplicateRow] {
            withLiftHistory { _ in
                withTrainingLog { _ in
                    var peer = entry(100, 8)
                    peer.done = false
                    if conflict == .sameVisit { peer.id = rows[1].id }
                    if conflict == .pastVisit { peer.id = rows[3].id }
                    let otherRequest = LiftPrescription(lift: other, rows: [peer], temporary: false)
                    let skipped = LiftAttempt(name: other.name, request: otherRequest, rows: [peer], skipped: true)
                    var attempts = [attempt]
                    if conflict == .pastVisit {
                        TrainingLog.add(WorkoutLog(date: TestDay.one, volume: 0, records: [], attempts: [skipped]))
                    } else {
                        attempts.append(skipped)
                    }
                    TrainingLog.add(WorkoutLog(date: TestDay.two, volume: 0, records: [], attempts: attempts))
                    var stored = saved
                    if conflict == .duplicateRow {
                        var copy = saved[1]
                        copy.lift = other.name
                        copy.occurrence = other.id
                        copy.exerciseID = other.exerciseID
                        stored.append(copy)
                    }
                    LiftHistory.add(stored)
                    let baseline = LiftHistory.routineBaseline(for: lift)
                    #expect(baseline?.qualified == (conflict == .none))
                    #expect(LiftHistory.all.count == stored.count)
                }
            }
        }
    }

    @Test func repeatedShortfallCanOfferPracticeWithoutReplacingTheTarget() throws {
        try withLiftHistory { _ in
            try withTrainingLog { _ in
                let e = try #require(ExerciseLibrary.named("Push-Up"))
                let lift = Lift.planned(e, scheme: "3 × 10", weight: 0)
                let rows = (0..<3).map { _ in entry(0, 10) }
                let request = LiftPrescription(lift: lift, rows: rows, temporary: false)
                for date in [TestDay.one, TestDay.two] {
                    var logged = (0..<3).map { _ in entry(0, 10) }
                    let frozen = LiftPrescription(lift: lift, rows: logged, temporary: false)
                    logged[2].reps = 9
                    let attempt = LiftAttempt(name: lift.name, request: frozen, rows: logged, skipped: false)
                    TrainingLog.add(WorkoutLog(date: date, volume: 0, records: [], attempts: [attempt], sessionID: UUID()))
                    LiftHistory.add(logged.enumerated().map { index, row in
                        LoggedSet(lift: lift.name, date: date, position: index, weight: 0, reps: row.reps,
                                  record: false, prescription: index == 0 ? frozen : nil, qualified: false,
                                  targetPosition: index, matchedTarget: true, rowID: row.id,
                                  exerciseID: lift.exerciseID, equipment: lift.kit, hands: lift.hands,
                                  unilateral: lift.unilateral, occurrence: lift.id)
                    })
                    let plan = WorkoutSession.practicePlan(for: lift, request: request, now: TestDay.three)
                    if date == TestDay.one {
                        #expect(plan == nil)
                    } else {
                        #expect(plan?.sets.map(\.reps) == [10, 10, 9])
                    }
                }
                #expect(request.targets.map(\.numbers.reps) == [10, 10, 10])
                var temporary = request
                temporary.temporary = true
                #expect(!temporary.qualifies(rows))
                let later = TestDay.two.addingTimeInterval(17 * 86_400)
                #expect(WorkoutSession.practicePlan(for: lift, request: request, now: later) == nil)
            }
        }
    }
}
#endif
