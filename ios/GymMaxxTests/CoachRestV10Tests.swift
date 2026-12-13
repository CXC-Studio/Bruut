#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("V10 rest provenance and repeated work", .serialized)
struct CoachRestV10Tests {
    @Test func explicitAndLegacyDefaults() throws {
        #expect(RestPolicy.base(seconds: 150, origin: nil, preference: 180).seconds == 180)
        #expect(RestPolicy.base(seconds: 150, origin: nil, preference: nil).seconds == 150)
        #expect(RestPolicy.base(seconds: 150, origin: .plan, preference: 180).seconds == 150)
        #expect(RestPolicy.base(seconds: 90, origin: .suggested, preference: 180).seconds == 90)
        #expect(RestPolicy.resolve(pair: 60, trial: 120, override: 240, plan: 150, preference: 180, work: .compound).source == .pair)
        #expect(RestPolicy.resolve(trial: 120, override: 240, work: .compound).source == .trial)
        #expect(RestPolicy.resolve(override: 240, plan: 150, preference: 180, work: .compound).seconds == 240)
        let exercise = try #require(ExerciseLibrary.named("Bench Press"))
        var lift = Lift.planned(exercise, scheme: "3 × 8", weight: 135, occurrenceID: "rest-provenance")
        lift.restOrigin = .plan
        let data = try JSONEncoder().encode(lift.saved)
        let decoded = try JSONDecoder().decode(SavedLift.self, from: data)
        #expect(Lift(saved: decoded).restOrigin == .plan)
        var fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        fields.removeValue(forKey: "restOrigin")
        let old = try JSONDecoder().decode(SavedLift.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(Lift(saved: old).restOrigin == nil)
    }

    @Test func onlyShortCredibleGaps() {
        @MainActor func advice(_ gaps: [Int?], _ target: [Int] = [6,6,6,6], prior: [Int]? = nil) -> LiveCoach.Advice {
            LiveCoach.decide(targets: target, completed: [6,4,3], comparable: prior, intervals: gaps,
                             restSeconds: 180, eligible: true, dismissed: false, stopped: false)
        }
        #expect(advice([65,80]) == .rest)
        #expect(advice([65,80], prior: [6,4,3]) == .quiet)
        #expect(advice([65,80], [6,6,6]) == .quiet)
        #expect(advice([65,80], [6,5,4,3]) == .quiet)
        #expect(advice([2,2]) != .rest)
        #expect(advice([65,nil]) != .rest)
        #expect(advice([150,170]) != .rest)
        #expect(advice([180,180]) != .rest)
    }

    @Test func baselineIsNotAFourthMiss() {
        let goals = [[8,8,8],[11,10,9],[11,10,9],[11,10,9]]
        let actual = Array(repeating: [10,9,8], count: 4)
        #expect(RestPolicy.misses(requests: goals, actual: actual) == 3)
        #expect(RestPolicy.misses(requests: [[10,10,10]], actual: [[12,10,8]]) == 1)
        #expect(RestPolicy.misses(requests: goals, actual: [[10,9]]) == nil)
        #expect(Plateau.trend([[10,9,8],[10,8,9]], target: 10) == .mixed)
    }

    @Test func interruptedIsNotCompleted() {
        var trial = Plateau.Trial(dates: [], order: 0, reps: [10,9,8], originalRest: 90,
                                  seconds: 120, followUp: false, shown: .now, choice: .accepted)
        #expect(trial.timer == 120)
        trial.close(rows: [], valid: false)
        #expect(trial.outcome == .interrupted)
        trial.outcome = .undone
        #expect(trial.timer == nil)
        trial.close(rows: [], valid: true)
        #expect(trial.outcome == .undone)
    }
}
#endif
