#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Existing answers remain readable, but no longer select a step target.
@MainActor
@Suite("One goal", .serialized)
struct TrainingGoalTests {
    private let keys = [TrainingGoal.key, BodyKeys.goal, StepsStore.phaseKey, StepsStore.floorKey]

    /// Runs `body` with the goal settings cleared, then puts back what was there.
    private func clean(_ body: (UserDefaults) throws -> Void) rethrows {
        let d = UserDefaults.standard
        let before: [String: Any?] = Dictionary(uniqueKeysWithValues: keys.map { ($0, d.object(forKey: $0)) })
        for k in keys { d.removeObject(forKey: k) }
        defer {
            for (k, v) in before {
                if let v { d.set(v, forKey: k) } else { d.removeObject(forKey: k) }
            }
        }
        try body(d)
    }

    @Test func onlyLosingFatMeansACut() {
        #expect(TrainingGoal.bodyGoal(answer: 0) == .hold)
        #expect(TrainingGoal.bodyGoal(answer: 1) == .hold)
        #expect(TrainingGoal.bodyGoal(answer: 2) == .cut)
        #expect(TrainingGoal.bodyGoal(answer: 3) == .hold)
        #expect(TrainingGoal.stepPhase(.cut) == .cut)
        #expect(TrainingGoal.stepPhase(.hold) == .maintain)
        #expect(TrainingGoal.stepPhase(.bulk) == .bulk)
    }

    @Test func legacyAnswersCannotSetStepTargets() {
        clean { d in
            d.set(2, forKey: TrainingGoal.key)
            #expect(BodyNumbers.shared.goal == .cut)
            #expect(StepsStore.shared.floor == 8_000)
            d.set(BodyGoal.bulk.rawValue, forKey: BodyKeys.goal)
            d.set(StepPhase.cut.rawValue, forKey: StepsStore.phaseKey)
            #expect(StepsStore.shared.floor == 8_000)
            d.set(9_500, forKey: StepsStore.floorKey)
            #expect(StepsStore.shared.floor == 9_500)
        }
    }

    @Test func theStepFloorNoteStatesTheFloorOnly() {
        for floor in [StepPhase.cut.floor, StepPhase.maintain.floor, StepPhase.bulk.floor] {
            for kind in [StepDayKind.normal, .save] {
                let g = StepGoal.goal(floor: floor, kind: kind)
                #expect(g.goal == floor)
                #expect(g.reason == "Your current step floor.")
            }
        }
    }
}

/// Body weight is optional everywhere: with none given, nothing assumes
/// one (it used to be 184 lb), and what needs one waits for it.
@MainActor
@Suite("Body weight is optional", .serialized)
struct OptionalBodyWeightTests {
    private func withWeight(_ pounds: Int?, _ body: () throws -> Void) rethrows {
        let d = UserDefaults.standard
        let before = d.object(forKey: Loading.bodyweightKey)
        if let pounds { d.set(pounds, forKey: Loading.bodyweightKey) } else { d.removeObject(forKey: Loading.bodyweightKey) }
        defer { if let before { d.set(before, forKey: Loading.bodyweightKey) } else { d.removeObject(forKey: Loading.bodyweightKey) } }
        try body()
    }

    @Test func noWeightGivenMeansNoWeightAssumed() throws {
        let pushUpLift = try #require(ExerciseLibrary.named("Push-Up"))
        let weightedLift = try #require(ExerciseLibrary.named("Weighted Pull-Up"))
        let assistedLift = try #require(ExerciseLibrary.named("Assisted Pull-Up"))
        let pushUp = Lift.fresh(pushUpLift)
        let weighted = Lift.fresh(weightedLift)
        let assisted = Lift.fresh(assistedLift)
        try withWeight(nil) {
            // The unit tests' Body store is empty: no weigh-ins either.
            #expect(Loading.bodyweight == nil)
            #expect(pushUp.load(of: entry(0, 10)) == 0)
            #expect(weighted.load(of: entry(25, 5)) == 25)
            #expect(assisted.load(of: entry(40, 5)) == 0)
            #expect(SimpleLoad.words(lift: weighted, weight: 25, unit: .lb).note == "On top of your body weight")
            #expect(SimpleLoad.words(lift: assisted, weight: 40, unit: .lb).note == "Less assist is harder")
        }
        try withWeight(180) {
            #expect(Loading.bodyweight == 180)
            #expect(pushUp.load(of: entry(0, 10)) == 180)
            #expect(weighted.load(of: entry(25, 5)) == 205)
            #expect(assisted.load(of: entry(40, 5)) == 140)
            #expect(SimpleLoad.words(lift: weighted, weight: 25, unit: .lb).note == "Moving 205 lb with your body weight")
        }
    }
}
#endif
