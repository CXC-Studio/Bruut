import Foundation

// The calculators' other formulas, pure so tests can hand them numbers.
// Maintenance is `TDEE`, protein is `ProteinEstimate`; BMI, adjusted FFMI
// and Epley are `BodyMath`'s.

// MARK: - Macros

/// A day's calories split into grams: protein is `ProteinEstimate`'s big
/// number for the matching goal, fat a
/// quarter of the energy, carbs the rest, at 4, 9 and 4 kcal a gram. To the
/// nearest 5 g. An estimate to read; nothing follows it.
nonisolated struct MacroSplit: Equatable, Sendable {
    static let proteinKcal = 4.0, fatKcal = 9.0, carbKcal = 4.0
    static let fatShare = 0.25
    /// On a very low figure protein stops here, so carbs never go under zero.
    static let topProteinShare = 0.4

    let kcal: Int
    let protein: Int
    let fat: Int
    let carbs: Int

    init?(kcal: Int, protein estimate: ProteinEstimate) {
        guard kcal > 0 else { return nil }
        let energy = Double(kcal)
        let protein = Self.toFive(min(Double(estimate.grams), energy * Self.topProteinShare / Self.proteinKcal))
        let fat = Self.toFive(energy * Self.fatShare / Self.fatKcal)
        let left = energy - Double(protein) * Self.proteinKcal - Double(fat) * Self.fatKcal
        self.kcal = kcal
        self.protein = protein
        self.fat = fat
        carbs = Self.toFive(max(0, left) / Self.carbKcal)
    }

    /// Each one's share of the energy, for the bar: protein, fat, carbs.
    var shares: [Double] {
        let parts = [Double(protein) * Self.proteinKcal, Double(fat) * Self.fatKcal, Double(carbs) * Self.carbKcal]
        let total = parts.reduce(0, +)
        return total > 0 ? parts.map { $0 / total } : [0, 0, 0]
    }

    private static func toFive(_ grams: Double) -> Int { Int((grams / 5).rounded()) * 5 }
}

// MARK: - Body fat from a tape

/// The US Navy tape method: body fat percent from neck, waist, height and,
/// for women, hips. Centimetres in.
nonisolated enum NavyBodyFat {
    /// Nil when a size is missing or can't be right (a waist smaller than
    /// the neck). With sex left out, the middle of the two, which needs hips.
    static func percent(sex: TDEE.Sex?, heightCm: Double?, neckCm: Double?, waistCm: Double?, hipsCm: Double?) -> Double? {
        guard let heightCm, TDEE.heights.contains(heightCm), let neckCm, let waistCm, neckCm > 0 else { return nil }
        func male() -> Double? {
            guard waistCm > neckCm else { return nil }
            return 495 / (1.0324 - 0.19077 * log10(waistCm - neckCm) + 0.15456 * log10(heightCm)) - 450
        }
        func female() -> Double? {
            guard let hipsCm, waistCm + hipsCm > neckCm else { return nil }
            return 495 / (1.29579 - 0.35004 * log10(waistCm + hipsCm - neckCm) + 0.22100 * log10(heightCm)) - 450
        }
        let found: Double?
        switch sex {
        case .male?: found = male()
        case .female?: found = female()
        case nil:
            if let a = male(), let b = female() { found = (a + b) / 2 } else { found = nil }
        }
        guard let raw = found, raw.isFinite else { return nil }
        // To a tenth, and never outside what a body-fat entry can hold.
        let tenths = (raw * 10).rounded() / 10
        return min(TDEE.bodyFats.upperBound, max(TDEE.bodyFats.lowerBound, tenths))
    }
}

// MARK: - Fat-free mass index

/// Lean mass over height squared, and the same adjusted to a 1.8 m height.
nonisolated struct LeanIndex: Equatable, Sendable {
    let leanKg: Double
    let raw: Double
    let adjusted: Double

    init?(weightKg: Double?, heightCm: Double?, bodyFat: Double?) {
        guard let weightKg, weightKg.isFinite, weightKg > 0, let heightCm, TDEE.heights.contains(heightCm),
              let bodyFat, TDEE.bodyFats.contains(bodyFat) else { return nil }
        let m = heightCm / 100
        leanKg = weightKg * (1 - bodyFat / 100)
        raw = leanKg / (m * m)
        adjusted = BodyMath.ffmi(kg: weightKg, bodyFat: bodyFat, m: m)
    }
}

// MARK: - One-rep max

/// The most you could lift once, from a set: Epley, with Brzycki beside it.
/// Works in whatever unit the weight is in.
nonisolated struct OneRepMax: Equatable, Sendable {
    static let reps = 1...15
    static let percents = [95, 90, 85, 80, 75, 70]

    let epley: Double
    let brzycki: Double

    init?(weight: Double?, reps: Int?) {
        guard let weight, weight.isFinite, weight > 0, let reps, Self.reps.contains(reps) else { return nil }
        epley = BodyMath.epley(weight: weight, reps: reps)
        brzycki = weight * 36 / Double(37 - reps)
    }

    /// A percent of the max, to the nearest jump the bar can make.
    func load(_ percent: Int, step: Double) -> Double {
        BodyMath.round(epley * Double(percent) / 100, to: step)
    }
}
