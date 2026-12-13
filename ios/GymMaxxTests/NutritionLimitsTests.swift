#if DEBUG
import Testing
@testable import GymMaxx

@MainActor
@Suite("Calculator scope and extrapolation")
struct NutritionLimitsTests {
    @Test func energyExampleFlagsPublishedBounds() {
        func warning(_ sex: TDEE.Sex, _ age: Int, _ cm: Double, _ kg: Double) -> Bool? {
            TDEE(adultConfirmed: true, age: age, sex: sex, activity: .active,
                 heightCm: cm, weightKg: kg)?.beyondReportedSample
        }
        // One published marginal at a time. None of these are acceptance cutoffs.
        #expect(warning(.male, 30, 192, 215.70) == false)
        #expect(warning(.male, 30, 192, 215.700001) == true)
        #expect(warning(.female, 30, 192, 164.55) == false)
        #expect(warning(.female, 30, 192, 164.550001) == true)
        #expect(warning(.male, 30, 204.70, 80) == false)
        #expect(warning(.male, 30, 204.700001, 80) == true)
        #expect(warning(.female, 30, 137, 70) == false)
        #expect(warning(.female, 30, 136.999999, 70) == true)
        #expect(warning(.female, 98, 170, 70) == false)
        #expect(warning(.female, 99, 170, 70) == true)
        // Within the separate height and weight bounds. Cross only kg/m².
        #expect(warning(.male, 30, 160, 157.952) == false)
        #expect(warning(.male, 30, 160, 157.952001) == true)
        #expect(warning(.female, 30, 180, 47.5956) == false)
        #expect(warning(.female, 30, 180, 47.595599) == true)
    }

    @Test func extrapolationLeavesEnergyAndAgeRulesIntact() throws {
        func energy(_ age: Int) -> TDEE? {
            TDEE(adultConfirmed: true, age: age, sex: .male, activity: .active,
                 heightCm: 72 * 2.54, weightKg: 500 * 0.45359237, imperial: true)
        }
        let example = try #require(energy(30))
        #expect(example.beyondReportedSample)
        #expect(abs(example.estimatedKcal - 5480.62490335) < 0.000001)
        #expect(example.range == 5100...5850)
        #expect(energy(18) == nil)
        #expect(energy(19)?.beyondReportedSample == true)
        #expect(energy(100)?.beyondReportedSample == true)
        #expect(energy(101) == nil)
    }

    @Test func proteinAndEnergyRemainIndependent() {
        let first = ProteinEstimate(adultConfirmed: true, height: "175", weight: "62,49", imperial: false)
        let next = ProteinEstimate(adultConfirmed: true, height: "175", weight: "62.5", imperial: false)
        #expect(first?.range == 85...110)
        #expect(next?.range == 90...115)
        #expect(TDEE(adultConfirmed: true, age: 18, sex: .female, activity: .active,
                     heightCm: 175, weightKg: 62.49) == nil)
        #expect(ProteinEstimate(adultConfirmed: false, height: "175", weight: "62,49", imperial: false) == nil)
        #expect(ProteinEstimate(adultConfirmed: true, height: "175", weight: "62,", imperial: false) == nil)
    }
}
#endif
