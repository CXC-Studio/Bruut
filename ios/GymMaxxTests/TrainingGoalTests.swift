#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// One goal: what you train for sets the body goal and the step phase,
/// until you pick your own. Nobody is on a cut and 10,000 steps unasked.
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

    @Test func theBodyGoalAndStepsFollowYourAnswer() {
        clean { d in
            // Never answered, or "Get stronger": hold, 8,000 steps.
            #expect(BodyNumbers.shared.goal == .hold)
            #expect(StepsStore.shared.phase == .maintain)
            #expect(StepsStore.shared.floor == 8_000)
            // "Lose fat, keep muscle": a cut, and its 10,000 floor.
            d.set(2, forKey: TrainingGoal.key)
            #expect(BodyNumbers.shared.goal == .cut)
            #expect(StepsStore.shared.phase == .cut)
            #expect(StepsStore.shared.floor == 10_000)
            // A body goal you set: the steps follow it.
            d.set(BodyGoal.bulk.rawValue, forKey: BodyKeys.goal)
            #expect(BodyNumbers.shared.goal == .bulk)
            #expect(StepsStore.shared.phase == .bulk)
            // A phase you set yourself stays yours.
            d.set(StepPhase.maintain.rawValue, forKey: StepsStore.phaseKey)
            #expect(StepsStore.shared.phase == .maintain)
        }
    }
}
#endif
