#if DEBUG
import Testing
@testable import GymMaxx

@MainActor
@Suite("Calculator scope and extrapolation")
struct NutritionLimitsTests {
    @Test func energyExampleFlagsPublishedBounds() {
        func gives(_ age: Int, _ cm: Double, _ kg: Double) -> Bool {
            TDEE(age: age, sex: .male, activity: .moderate, heightCm: cm, weightKg: kg) != nil
        }
        // One bound at a time: both ends answer, one step past gives nothing.
        #expect(gives(18, 180, 80) && !gives(17, 180, 80))
        #expect(gives(100, 180, 80) && !gives(101, 180, 80))
        #expect(gives(30, 120, 80) && !gives(30, 119.999, 80))
        #expect(gives(30, 230, 80) && !gives(30, 230.001, 80))
        #expect(gives(30, 180, 35) && !gives(30, 180, 34.999))
        // Up to 300 kg (661 lb) since build 27.
        #expect(gives(30, 180, 300) && !gives(30, 180, 300.001))
    }

    @Test func extrapolationLeavesEnergyAndAgeRulesIntact() throws {
        // 6 ft and 500 lb, a man training 3–5 days a week.
        func energy(_ age: Int) -> TDEE? {
            TDEE(age: age, sex: .male, activity: .moderate, heightCm: 72 * 2.54, weightKg: 500 * 0.45359237)
        }
        let example = try #require(energy(30))
        #expect(abs(example.bmr - 3265.96185) < 0.000001)
        #expect(abs(example.maintenance - 5062.2408675) < 0.000001)
        #expect(example.kcal(.maintain) == 5060)
        #expect(energy(17) == nil)
        #expect(energy(18) != nil)
        #expect(energy(100) != nil)
        #expect(energy(101) == nil)
    }

    @Test func proteinAndEnergyRemainIndependent() {
        // Protein needs no age; energy does. (Age only adds protein's 65+ meal note.)
        #expect(ProteinEstimate(weightKg: 62.49, heightCm: 175, sex: .female, goal: .maintain)?.grams == 110)
        #expect(ProteinEstimate(weightKg: 62.49, heightCm: 175, sex: .female, goal: .maintain)?.range == 85...120)
        #expect(TDEE(age: 17, sex: .female, activity: .moderate, heightCm: 175, weightKg: 62.49) == nil)
        #expect(TDEE(age: nil, sex: .female, activity: .moderate, heightCm: 175, weightKg: 62.49) == nil)
    }
}
#endif
