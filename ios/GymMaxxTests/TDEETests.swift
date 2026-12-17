#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Daily energy expenditure")
struct TDEETests {
    private func estimate(age: Int? = 30, sex: TDEE.Sex? = .female, activity: TDEE.Activity = .sedentary,
                          cm: Double? = 170, kg: Double? = 70, fat: Double? = nil) -> TDEE? {
        TDEE(age: age, sex: sex, activity: activity, heightCm: cm, weightKg: kg, bodyFat: fat)
    }

    @Test func matchesEachAdultEquation() throws {
        // Worked by hand: 10 × 70 + 6.25 × 170 − 5 × 30 = 1612.5, then + 5 for
        // men and − 161 for women, times the standard activity factor.
        let cases: [(TDEE.Sex, TDEE.Activity, Double, Double)] = [
            (.male, .sedentary, 1617.5, 1941),
            (.male, .light,     1617.5, 2224.0625),
            (.male, .moderate,  1617.5, 2507.125),
            (.male, .very,      1617.5, 2790.1875),
            (.male, .extra,     1617.5, 3073.25),
            (.female, .sedentary, 1451.5, 1741.8),
            (.female, .light,     1451.5, 1995.8125),
            (.female, .moderate,  1451.5, 2249.825),
            (.female, .very,      1451.5, 2503.8375),
            (.female, .extra,     1451.5, 2757.85)
        ]
        for (sex, activity, bmr, day) in cases {
            let value = try #require(estimate(sex: sex, activity: activity))
            #expect(abs(value.bmr - bmr) < 0.001)
            #expect(abs(value.maintenance - day) < 0.001)
            #expect(value.formula == .mifflin)
        }
    }

    @Test func skippingSexUsesTheMiddle() throws {
        let skipped = try #require(estimate(sex: nil))
        #expect(abs(skipped.bmr - 1534.5) < 0.001)
        #expect(abs(skipped.maintenance - (1941 + 1741.8) / 2) < 0.001)
    }

    @Test func bodyFatSwitchesToLeanMass() throws {
        // 80 kg at 20%: 64 kg lean, 370 + 21.6 × 64 = 1752.4.
        let lean = try #require(estimate(sex: .male, activity: .moderate, cm: 180, kg: 80, fat: 20))
        #expect(lean.formula == .katch)
        #expect(abs(lean.bmr - 1752.4) < 0.001)
        #expect(abs(lean.maintenance - 2716.22) < 0.001)
        // Lean mass already carries what sex stands for.
        #expect(lean == estimate(sex: .female, activity: .moderate, cm: 180, kg: 80, fat: 20))
        // A body fat no one has is ignored, not multiplied in.
        for fat in [0, 1.9, 70.1, 100, Double.nan] {
            #expect(estimate(fat: fat)?.formula == .mifflin)
        }
    }

    @Test func heavyBodyFatNeverLowersMaintenance() throws {
        // A 30-year-old 180 cm man at 40% body fat. Under BMI 30 body fat
        // still means Katch–McArdle: 96 kg is 370 + 21.6 × 57.6 = 1614.16.
        let under = try #require(estimate(sex: .male, cm: 180, kg: 96, fat: 40))
        #expect(under.formula == .katch)
        #expect(abs(under.bmr - 1614.16) < 0.001)
        // At 98 kg (BMI 30.2) Katch–McArdle would be 1640.08, Mifflin–St
        // Jeor is 980 + 1125 − 150 + 5 = 1960: the higher one counts.
        let heavy = try #require(estimate(sex: .male, cm: 180, kg: 98, fat: 40))
        #expect(heavy.formula == .mifflin)
        #expect(abs(heavy.bmr - 1960) < 0.001)
        #expect(heavy == estimate(sex: .male, cm: 180, kg: 98, fat: nil))
        // A heavy lean lifter keeps the higher Katch–McArdle figure:
        // 140 kg at 8% is 370 + 21.6 × 128.8 = 3152.08, over Mifflin's 2380.
        let lean = try #require(estimate(sex: .male, cm: 180, kg: 140, fat: 8))
        #expect(lean.formula == .katch)
        #expect(abs(lean.bmr - 3152.08) < 0.001)
        // Entering body fat never drops a BMI 30+ figure under the one without it.
        for kg in stride(from: 98.0, through: 300, by: 7) {
            for fat in stride(from: 5.0, through: 65, by: 5) {
                let with = try #require(estimate(sex: .female, cm: 180, kg: kg, fat: fat))
                let without = try #require(estimate(sex: .female, cm: 180, kg: kg))
                #expect(with.bmr >= without.bmr - 1e-9)
            }
        }
    }

    @Test func outwardRoundingRespectsDecimalBoundaries() throws {
        // To the nearest 10 for every goal.
        let value = try #require(estimate(sex: .male, activity: .moderate))
        #expect(value.kcal(.maintain) == 2510)
        #expect(value.kcal(.lose) == 2010)
        #expect(value.kcal(.gain) == 2810)
        #expect(value.restingKcal == 1620)
        // 10 × 63.75 + 1062.5 − 150 + 5 = 1555: × 1.2 is 1866.
        #expect(estimate(sex: .male, kg: 63.75)?.kcal(.maintain) == 1870)
        // 1864.8 rounds down.
        #expect(estimate(sex: .male, kg: 63.65)?.kcal(.maintain) == 1860)
    }

    @Test func losingNeverGoesUnderTheRestingFigure() throws {
        // 450 + 937.5 − 300 − 161 = 926.5 at rest, 1111.8 in a day.
        let small = try #require(estimate(age: 60, cm: 150, kg: 45))
        #expect(abs(small.bmr - 926.5) < 0.001)
        #expect(small.kcal(.maintain) == 1110)
        #expect(small.kcal(.lose) == 930)
    }

    @Test func requiresAdultAccessAndAllInputs() {
        for age in [nil, -1, 0, 17, 101, Int.max] { #expect(estimate(age: age) == nil) }
        #expect(estimate(age: 18) != nil)
        #expect(estimate(age: 100) != nil)
        // Weights to 300 kg (661 lb) since build 27.
        for kg: Double? in [nil, .nan, .infinity, 0, 34.99, 300.01] { #expect(estimate(kg: kg) == nil) }
        #expect(estimate(kg: 300) != nil)
        for cm: Double? in [nil, .nan, .infinity, 0, 119.99, 231] { #expect(estimate(cm: cm) == nil) }
    }

    @Test func imperialBandNearBoundary() throws {
        // 5′11″ and 184.6 lb, a 30-year-old man training 3–5 days:
        // 837.331… + 1127.125 − 150 + 5 = 1819.456…, × 1.55 = 2820.157….
        let value = try #require(estimate(sex: .male, activity: .moderate, cm: 71 * 2.54, kg: 184.6 * 0.45359237))
        #expect(abs(value.bmr - 1819.456515) < 0.001)
        #expect(value.kcal(.maintain) == 2820)
    }

    @Test func parsesUnambiguousMeasurements() {
        #expect(TDEE.measurement(" 71,5 ") == 71.5)
        #expect(TDEE.measurement("71.5") == 71.5)
        for s in ["", "70\n", "119.99999999999999999", "64.00000000000001", "1,000.0", "1e2", "0x80", "70.", "-80", "NaN", "80 kg"] {
            #expect(TDEE.measurement(s) == nil)
        }
    }
}
#endif
