import Foundation

/// A transient estimate of total daily energy expenditure (kcal/day).
/// No intake, target, step count, workout calories, or saved goal enters this model.
struct TDEE: Equatable, Sendable {
    enum Sex: String, CaseIterable, Sendable { case female = "Female", male = "Male" }
    enum Activity: String, CaseIterable, Sendable {
        case inactive = "Inactive", low = "Low active", active = "Active", very = "Very active"
    }

    let estimatedKcal: Double
    let range: ClosedRange<Int>
    /// A warning about the published sample, never a change to the equation.
    let beyondReportedSample: Bool

    /// Accept ordinary decimal input, including a comma decimal separator.
    /// Reject grouped numbers, exponents, multiple separators and partial edits.
    static func measurement(_ input: String) -> Double? {
        // Reject pasted line breaks and precision that could make a decimal
        // just outside a supported boundary round back into the input range.
        let s = input.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, parts.count < 2 || parts[1].count <= 6,
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let value = Double(s), value.isFinite else { return nil }
        return value
    }

    /// National Academies, Dietary Reference Intakes for Energy (2023), tables 5-5 and 5-8.
    /// https://www.nationalacademies.org/read/26818/chapter/7
    /// Adult equations begin at age 19. The upper age and measurement limits are
    /// app input checks against unit and transcription errors, not clinical cutoffs.
    init?(adultConfirmed: Bool, age: Int?, sex: Sex?, activity: Activity?,
          heightCm: Double?, weightKg: Double?, imperial: Bool = false) {
        guard adultConfirmed, let age, (19...100).contains(age),
              let sex, let activity,
              let h = heightCm, (120...230).contains(h),
              let w = weightKg, (35...250).contains(w) else { return nil }

        // Preserve all six typed decimals even after unit conversion. In
        // these bounded ranges, undoing the UI conversion recovers the
        // entered millionths with much less than half a unit of error.
        let height = Int128((h / (imperial ? 2.54 : 1) * 1e6).rounded())
        let weight = Int128((w / (imperial ? 0.45359237 : 1) * 1e6).rounded())
        // Centimetres and kilograms in 10⁻¹⁴ units. Coefficients in
        // hundredths. Each term in the energy equation is below 10²¹.
        let cm = height * (imperial ? 254_000_000 : 100_000_000)
        let kg = weight * (imperial ? 45_359_237 : 100_000_000)

        // Table H-5 (pp. 325–326) reports adult age, height, weight and BMI
        // extrema by sex. Being inside all four does not imply a good fit.
        // Compare kg/m² to hundredths exactly, using the same scaled inputs.
        // The largest cross product is under 4 × 10³⁶, within Int128.
        let index: ClosedRange<Int128> = sex == .male ? 1433...6170 : 1469...5787
        let squared = cm * cm
        let numerator = kg * 100_000_000_000_000 * 10_000 * 100
        let outsideIndex = numerator < index.lowerBound * squared || numerator > index.upperBound * squared
        switch sex {
        case .male:
            beyondReportedSample = outsideIndex || !(147...204.70).contains(h) || !(37.20...215.70).contains(w)
        case .female:
            beyondReportedSample = outsideIndex || age > 98 || !(137...196).contains(h) || !(37.80...164.55).contains(w)
        }

        let coefficients: (Int128, Int128, Int128, Int128)
        switch (sex, activity) {
        case (.male, .inactive):   coefficients = (75307, -1083, 650, 1410)
        case (.male, .low):        coefficients = (58147, -1083, 830, 1494)
        case (.male, .active):     coefficients = (100482, -1083, 652, 1591)
        case (.male, .very):       coefficients = (-51788, -1083, 1561, 1911)
        case (.female, .inactive): coefficients = (58490, -701, 572, 1171)
        case (.female, .low):      coefficients = (57577, -701, 660, 1214)
        case (.female, .active):   coefficients = (71025, -701, 654, 1234)
        case (.female, .very):     coefficients = (51183, -701, 907, 1256)
        }
        let (constant, years, stature, mass) = coefficients
        let scale: Int128 = 10_000_000_000_000_000
        let base = (constant + years * Int128(age)) * (scale / 100)
        let exact = base + stature * cm + mass * kg
        let estimate = Double(exact) / Double(scale)

        // Illustrative width at representative inputs, not a personal
        // prediction interval. Round only the displayed endpoints outward.
        let error = (sex == .male ? 342 : 241) * scale
        guard exact > error else { return nil }
        let step = 50 * scale
        let low = Int((exact - error) / step) * 50
        let (blocks, remainder) = (exact + error).quotientAndRemainder(dividingBy: step)
        let high = Int(blocks + (remainder == 0 ? 0 : 1)) * 50
        guard low > 0 else { return nil }
        estimatedKcal = estimate
        range = low...high
    }
}
