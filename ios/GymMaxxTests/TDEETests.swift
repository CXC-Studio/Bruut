#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Daily energy expenditure")
struct TDEETests {
    private func estimate(adult: Bool = true, age: Int? = 30,
                          sex: TDEE.Sex? = .female, activity: TDEE.Activity? = .inactive,
                          cm: Double? = 170, kg: Double? = 70) -> TDEE? {
        TDEE(adultConfirmed: adult, age: age, sex: sex, activity: activity,
             heightCm: cm, weightKg: kg)
    }

    @Test func matchesEachAdultEquation() throws {
        // Independent worked values from Health Canada's published adult EER table.
        // https://www.canada.ca/en/health-canada/services/food-nutrition/healthy-eating/dietary-reference-intakes/tables/equations-estimate-energy-requirement.html#a4
        let cases: [(TDEE.Sex, TDEE.Activity, Double, ClosedRange<Int>)] = [
            (.male, .inactive, 2520.17, 2150...2900),
            (.male, .low,      2713.37, 2350...3100),
            (.male, .active,   2902.02, 2550...3250),
            (.male, .very,     3148.62, 2800...3500),
            (.female, .inactive, 2166.70, 1900...2450),
            (.female, .low,      2337.27, 2050...2600),
            (.female, .active,   2475.55, 2200...2750),
            (.female, .very,     2722.63, 2450...3000)
        ]
        for (sex, activity, expected, band) in cases {
            let value = try #require(estimate(sex: sex, activity: activity))
            #expect(abs(value.estimatedKcal - expected) < 0.001)
            #expect(value.range == band)
        }
    }

    @Test func outwardRoundingRespectsDecimalBoundaries() {
        func band(_ male: Bool, _ kg: Double) -> ClosedRange<Int>? {
            estimate(age: male ? 29 : 45, sex: male ? .male : .female,
                     activity: .low, cm: male ? 165 : 159, kg: kg)?.range
        }
        #expect(band(true, 65) == 2250...2950)
        #expect(band(true, 65.000001) == 2250...3000)
        #expect(band(false, 52) == 1700...2200)
        #expect(band(false, 51.999999) == 1650...2200)
    }

    @Test func requiresAdultAccessAndAllInputs() {
        #expect(estimate(adult: false) == nil)
        for age in [nil, 0, 17, 18, 101, Int.max] { #expect(estimate(age: age) == nil) }
        #expect(estimate(age: 19) != nil)
        #expect(estimate(age: 100) != nil)
        #expect(estimate(sex: nil) == nil)
        #expect(estimate(activity: nil) == nil)
        for kg: Double? in [nil, .nan, .infinity, 0, 34.99, 251] { #expect(estimate(kg: kg) == nil) }
        for cm: Double? in [nil, .nan, .infinity, 0, 119.99, 231] { #expect(estimate(cm: cm) == nil) }
    }

    @Test func imperialBandNearBoundary() {
        let estimate = TDEE(adultConfirmed: true, age: 35,
                            sex: .male, activity: .inactive, heightCm: 61.541386 * 2.54,
                            weightKg: 109.751386 * 0.45359237, imperial: true)
        // Exact 2091.999999999999962, even though the displayed point rounds to 2092.
        #expect(estimate?.range == 1700...2450)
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
