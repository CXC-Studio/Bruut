#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Per-lift rep styles", .serialized)
struct RepStyleTests {
    private let together = RepStyle(kind: .together, low: 8, high: 12, step: 2)
    private let bar = Progression.Kit(equipment: .barbell, step: 5, rack: .standard, bells: [],
                                      plates: [45, 25, 10, 5, 2.5])

    private func sets(_ reps: [Int], weight: Int = 185) -> [Progression.Numbers] {
        reps.map { .init(weight: weight, reps: $0) }
    }

    @Test func everyPlannedRowEarnsTheNextRung() throws {
        var rows = sets([8, 8, 8])
        for expected in [sets([10, 10, 10]), sets([12, 12, 12]), sets([8, 8, 8], weight: 190)] {
            let plan = try #require(Progression.styled(together, kit: bar, requested: rows, actual: rows))
            #expect(plan.sets == expected)
            rows = plan.sets
        }
        let tens = sets([10, 10, 10])
        for actual in [sets([10, 10, 9]), sets([12, 10, 8]), sets([10, 10])] {
            let hold = try #require(Progression.styled(together, kit: bar, requested: tens, actual: actual))
            #expect(hold.sets == tens)
        }
        let goal = RepStyle(kind: .total, low: 8, high: 12, goal: 30)
        let total = try #require(Progression.styled(goal, kit: bar, requested: sets([8, 8, 8]), actual: sets([12, 10, 8])))
        #expect(total.sets == sets([8, 8, 8], weight: 190))
    }

    @Test func noSurpriseJumpOrAutomaticOverride() throws {
        let base = sets([8, 8, 8])
        let first = try #require(Progression.styled(together, kit: bar, requested: base, actual: sets([10, 10, 10])))
        #expect(first.sets == sets([10, 10, 10]))
        let top = try #require(Progression.styled(together, kit: bar, requested: base, actual: sets([12, 12, 12])))
        #expect(top.sets == sets([8, 8, 8], weight: 190))
        let held = try #require(Progression.styled(together, kit: bar, requested: base, actual: sets([12, 12, 12]), hold: true))
        #expect(held.sets == base)
        var noSmallPlate = bar
        noSmallPlate.plates = [45, 25, 10, 5]
        let capped = try #require(Progression.styled(together, kit: noSmallPlate, requested: base, actual: sets([12, 12, 12])))
        #expect(capped.sets == base)
    }

    @Test func finiteRungsAndStableRevisions() throws {
        var choice = together
        choice.high = 11
        #expect(choice.rungs == [8, 10, 11])
        choice.revision = UUID()
        choice.paused = true
        choice.previousReps = 6
        let copy = try JSONDecoder().decode(RepStyle.self, from: JSONEncoder().encode(choice))
        #expect(copy == choice)
        #expect(copy.scoring.revision == choice.revision)
        #expect(copy.shared == RepStyle(kind: .together, low: 8, high: 11, step: 2))
        choice.step = Int.min
        #expect(choice.rungs.isEmpty)
        choice.high = Int.max
        #expect(!choice.isValid(count: Int.max))
    }

    @Test func pacedTargetsAreFrozenPerPosition() throws {
        let style = RepStyle(kind: .paced, low: 8, high: 12, pace: .gradual, initialReps: [10, 9, 8])
        let saved = try JSONDecoder().decode(RepStyle.self, from: JSONEncoder().encode(style))
        #expect(saved == style)
        #expect(saved.startReps(count: 3) == [10, 9, 8])
        #expect(saved.programReps(prior: [10, 9, 9], count: 3) == [10, 9, 9])
        #expect(saved.programReps(prior: [10, 9], count: 3) == nil)
        #expect(together.programReps(prior: [10, 9, 8], count: 3) == nil)
        var request = sets([10, 9, 8])
        for expected in [[10, 9, 9], [10, 10, 9], [10, 10, 10]] {
            let result = try #require(Progression.styled(saved, kit: bar, requested: request, actual: request))
            #expect(result.sets == sets(expected))
            request = result.sets
        }
        let target = sets([11, 10, 9])
        let miss = Progression.styled(style, kit: bar, requested: target, actual: sets([10, 9, 9]))
        #expect(miss?.sets == target)
        let sides = [10, 9, 8].map { Progression.Numbers(weight: 185, reps: $0, repsRight: $0) }
        for value: Int? in [nil, 7] {
            var actual = sides
            actual[2].repsRight = value
            #expect(Progression.styled(style, kit: bar, requested: sides, actual: actual)?.sets == sides)
        }
    }

    @Test func trialIsOptionalAndCannotReplaceAnEarnedLoad() throws {
        let style = RepStyle(kind: .paced, low: 8, high: 12, pace: .gradual)
        let base = sets([8, 8, 8]), actual = sets([12, 10, 8])
        let plan = try #require(Progression.styled(style, kit: bar, requested: base, actual: actual))
        #expect(plan.sets == sets([9, 8, 8]))
        let trial = Progression.paceTrial(style: style, kit: bar, prior: base, actual: actual, requested: plan.sets)
        #expect(trial?.sets == sets([10, 10, 10]))
        #expect(Progression.paceTrial(style: style, kit: bar, prior: base, actual: sets([12, 12, 12]),
                                     requested: plan.sets) == nil)
        let old = try JSONDecoder().decode(RepStyle.self, from: Data(#"{"kind":"together","low":8,"high":12,"step":2}"#.utf8))
        #expect(old == together)
    }

    @Test func weeklyRoundingChecksEachRoleIndependently() {
        #expect(ProgramEngine.weeklyLoad(previous: 50, candidate: 55, unit: .lb) == 55)
        #expect(ProgramEngine.weeklyLoad(previous: 45, candidate: 50, unit: .lb) == 45)
        #expect(ProgramEngine.weeklyLoad(previous: 55, candidate: 45, unit: .lb) == 45)
        #expect(ProgramEngine.weeklyLoad(previous: 50, candidate: 55, unit: .kg) == 50)
    }

    @Test func liveProgramsIgnoreRetiredInputs() {
        for value in ProgramMath.Readiness.allCases {
            let live = ProgramEngine.Inputs.live(readiness: value, comeback: 0)
            #expect(live.readiness == .green)
        }
    }
}
#endif
