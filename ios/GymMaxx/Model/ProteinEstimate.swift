import Foundation

/// Protein a day for people who lift, as a range in grams: 1.6–2.2 g per
/// kilogram of body weight, and 1.8–2.7 g while losing fat. The ranges the
/// evidence-based calculators use. An
/// estimate to read, never a target the app follows.
///
/// With a height, weight counts only up to BMI 30 for it, the usual "use a
/// target weight" rule, so the number doesn't climb with body fat.
nonisolated struct ProteinEstimate: Equatable, Sendable {
    /// Grams per kilogram, in tenths so the rounding below is exact.
    static let everyday = 16...22
    static let losing = 18...27
    static let meals = 4
    private static let topBMI = 30.0

    /// The weight counted, and whether it is less than the one entered.
    let countedKg: Double
    let capped: Bool
    /// Grams a day and a meal, to the nearest 5.
    let range: ClosedRange<Int>
    let perMeal: ClosedRange<Int>

    init?(weightKg: Double?, heightCm: Double?, losing: Bool = false) {
        guard let weightKg, TDEE.weights.contains(weightKg) else { return nil }
        // Whole milligrams, so 62.5 kg × 1.6 is exactly 100 g and not a hair under.
        var basis = Int((weightKg * 1e6).rounded())
        var capped = false
        if let heightCm {
            guard TDEE.heights.contains(heightCm) else { return nil }
            let top = Int((Self.topBMI * heightCm * heightCm / 1e4 * 1e6).rounded())
            if basis > top { basis = top; capped = true }
        }
        let rate = losing ? Self.losing : Self.everyday
        func grams(_ tenths: Int, over parts: Int) -> Int {
            // basis × tenths ÷ 10⁷ grams, split over `parts`, to the nearest 5.
            let unit = 50_000_000 * parts
            return (basis * tenths + unit / 2) / unit * 5
        }
        countedKg = Double(basis) / 1e6
        self.capped = capped
        range = grams(rate.lowerBound, over: 1)...grams(rate.upperBound, over: 1)
        perMeal = grams(rate.lowerBound, over: Self.meals)...grams(rate.upperBound, over: Self.meals)
    }

    /// The middle of the range: what Macros counts.
    var middle: Int { (range.lowerBound + range.upperBound) / 2 }
}
