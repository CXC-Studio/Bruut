#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

private func logged(_ lift: String, _ date: Date, _ position: Int, _ weight: Int, _ reps: Int) -> LoggedSet {
    LoggedSet(lift: lift, date: date, position: position, weight: weight, reps: reps, repsRight: nil, rpe: nil, record: false)
}

/// Train's own reading of the log: workouts to repeat, the board's weight
/// column and the plan editor's set count.
@MainActor
@Suite("Train data", .serialized)
struct TrainDataTests {
    @Test func noHistoryMeansNothingToRepeat() {
        withLiftHistory { _ in
            withTrainingLog { _ in
                #expect(PastWorkout.recent().isEmpty)
            }
        }
    }

    /// One entry per workout, newest first, lifts in the order they were
    /// done, with the set count, first set's reps and top weight.
    @Test func recentWorkoutsComeBackInOrder() {
        withLiftHistory { _ in
            withTrainingLog { _ in
                LiftHistory.add([
                    logged("Bench Press", TestDay.one, 0, 185, 5),
                    logged("Bench Press", TestDay.one, 1, 195, 5),
                    logged("DB Curl", TestDay.one, 2, 30, 10),
                    logged("Goblet Squat", TestDay.two, 0, 60, 8),
                ])
                let recent = PastWorkout.recent()
                #expect(recent.count == 2)
                #expect(recent.first?.date == TestDay.two)
                let older = recent.last
                #expect(older?.items.map(\.name) == ["Bench Press", "DB Curl"])
                let sets: Int? = older?.items.first?.sets
                let top: Int? = older?.items.first?.top
                #expect(sets == 2)
                #expect(top == 195)
                let total: Int? = older?.setCount
                let plan: Int? = older?.lifts.count
                #expect(total == 3)
                #expect(plan == 2)
            }
        }
    }

    /// Lifts the library can't place, like a program's volume sets, are left out.
    @Test func unknownLiftsAreLeftOut() {
        withLiftHistory { _ in
            withTrainingLog { _ in
                LiftHistory.add([logged("Bench Press, volume", TestDay.one, 0, 115, 10)])
                #expect(PastWorkout.recent().isEmpty)
            }
        }
    }

    @Test func boardWeightSaysTheKit() {
        guard let bench = ExerciseLibrary.named("Bench Press"),
              let press = ExerciseLibrary.named("DB Bench Press"),
              let pushUp = ExerciseLibrary.named("Push-Up") else {
            Issue.record("library lifts missing")
            return
        }
        #expect(Lift.planned(bench, scheme: "5 × 5", weight: 185).boardWeight(185).value == "185")
        #expect(Lift.planned(bench, scheme: "5 × 5", weight: nil).boardWeight(0).value == "–")
        let pair = Lift.planned(press, scheme: "3 × 10", weight: 50).boardWeight(50)
        #expect(pair.value == "50")
        #expect(pair.unit == "each")
        #expect(Lift.planned(pushUp, scheme: "3 × 12", weight: nil).boardWeight(0).value == "BW")
    }

    @Test func setsStayBetweenOneAndTwelve() {
        guard let bench = ExerciseLibrary.named("Bench Press") else {
            Issue.record("library lift missing")
            return
        }
        let lift = Lift.planned(bench, scheme: "3 × 5", weight: 135)
        let none: Int = lift.withSets(0).sets
        let lots: Int = lift.withSets(40).sets
        let four: Int = lift.withSets(4).sets
        #expect(none == 1)
        #expect(lots == 12)
        #expect(four == 4)
        #expect(lift.withSets(4).id == lift.id)
    }
}
#endif
