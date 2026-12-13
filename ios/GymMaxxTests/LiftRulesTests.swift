#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Last time, best and records, from the sets saved on this phone.
@MainActor
@Suite("Last time, best and records", .serialized)
struct LiftRulesTests {
    @Test func lastTimeAndBestComeFromTheSavedSets() {
        withLiftHistory { _ in
            let plan = newBench()
            LiftHistory.add([logged(plan.name, TestDay.one, 0, 225, 5), logged(plan.name, TestDay.one, 1, 225, 5)])
            LiftHistory.add([logged(plan.name, TestDay.two, 1, 235, 3), logged(plan.name, TestDay.two, 0, 230, 5)])

            // The newest workout, in set order.
            #expect(LiftHistory.lastWorkout(for: plan.name).map(\.weight) == [230, 235])

            let lift = LiftHistory.apply(plan)
            #expect(lift.history.count == 2)
            #expect(lift.history.first?.sets == ["230×5", "235×3"])
            let first = lift.previous(0)
            #expect(first.0 == 230)
            #expect(first.1 == 5)
            let second = lift.previous(1)
            #expect(second.0 == 235)
            #expect(second.1 == 3)

            // Heaviest weight with its reps; est. max from the best set for it.
            #expect(lift.best == 235)
            #expect(lift.bestReps == 3)
            #expect(lift.e1rm == SmartSets.estimatedMax(weight: 230, reps: 5))
        }
    }

    @Test func aSecondSetAtTheSameWeightIsNotARecord() {
        withLiftHistory { _ in
            let plan = newBench()
            LiftHistory.add([logged(plan.name, TestDay.one, 0, 225, 5)])
            let lift = LiftHistory.apply(plan)
            var best = LiftHistory.seed(lift)
            #expect(best.weight == 225)

            // Last time's weight and reps again: not a record.
            #expect(!LiftHistory.beats(entry(225, 5), lift: lift, best: best))

            // Heavier: a record, and it becomes the bar for the next set.
            let heavier = entry(230, 5)
            #expect(LiftHistory.beats(heavier, lift: lift, best: best))
            best = LiftHistory.raised(best, by: heavier, lift: lift)
            #expect(best.weight == 230)

            // The same weight and reps in the next set: not a record.
            #expect(!LiftHistory.beats(entry(230, 5), lift: lift, best: best))
        }
    }

    /// A lift never logged on this phone has nothing to beat: its first
    /// workout sets the baseline, and no set in it is a record, at any
    /// weight (audit P0-2). WorkoutSession strips the plan's and demo's
    /// bests before history is applied (`prepared`, P0.1), so this is the
    /// lift a real user gets.
    @Test func aLiftWithNoHistorySetsABaselineNotARecord() {
        withLiftHistory { _ in
            let lift = LiftHistory.apply(newBench())
            var best = LiftHistory.seed(lift)
            #expect(best.isEmpty)

            let first = entry(135, 5)
            #expect(!LiftHistory.beats(first, lift: lift, best: best))
            best = LiftHistory.raised(best, by: first, lift: lift)

            // Heavier later in the same first workout: still no record.
            #expect(!LiftHistory.beats(entry(185, 5), lift: lift, best: best))
        }
    }
}

/// Estimated max and plate maths: pure functions.
@Suite("Estimated max and plates")
struct LoadMathTests {
    @Test func estimatedMax() {
        #expect(SmartSets.estimatedMax(weight: 200, reps: 1) == 200)
        #expect(SmartSets.estimatedMax(weight: 300, reps: 3) == 330)
        #expect(SmartSets.estimatedMax(weight: 200, reps: 10) == 267)
        // Out of range: no estimate.
        #expect(SmartSets.estimatedMax(weight: 200, reps: 0) == nil)
        #expect(SmartSets.estimatedMax(weight: 200, reps: 11) == nil)
        #expect(SmartSets.estimatedMax(weight: 0, reps: 5) == nil)
        // A rating of 10 leaves nothing in reserve: same as no rating.
        #expect(SmartSets.estimatedMax(weight: 200, reps: 5, rpe: 10) == SmartSets.estimatedMax(weight: 200, reps: 5))
    }

    @Test func oneSixtyFiveLoadsAsThirtyFiveAndTwentyFive() {
        let expected: [Double] = [35, 25]
        let few = Plates.perSide(165, bar: 45, plates: [45, 35, 25])
        #expect(few.list == expected)
        #expect(few.left == 0)
        // The full set too: two plates a side, not 45 + 10 + 5.
        #expect(Plates.perSide(165, bar: 45, plates: Plates.standard).list == expected)
        #expect(SmartSets.fewestPlates(perSide: 60, plates: [45, 35, 25]) == expected)
    }

    @Test func commonLoads() {
        let twoPlates: [Double] = [45, 45]
        let onePlate: [Double] = [45]
        let fortyFiveAndTwentyFive: [Double] = [45, 25]
        #expect(Plates.perSide(225).list == twoPlates)
        #expect(Plates.perSide(135).list == onePlate)
        #expect(Plates.perSide(185).list == fortyFiveAndTwentyFive)
        #expect(Plates.perSide(45).list.isEmpty)
        #expect(Plates.perSide(45).left == 0)
        // Half a pound a side can't be made: it's left over.
        #expect(Plates.perSide(46).left > 0)
    }
}
#endif
