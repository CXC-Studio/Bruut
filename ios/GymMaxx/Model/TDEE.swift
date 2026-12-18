import Foundation

/// Maintenance calories a day, worked out the way the well-known public
/// calculators do it: a resting figure (BMR) times an activity factor.
/// An estimate to read. Nothing here is stored, tracked or compared with
/// what anyone eats.
///
/// - BMR is Mifflin–St Jeor; with body fat known it is Katch–McArdle,
///   which works from lean mass. At BMI 30 or more with body fat known, the
///   higher of the two, so body fat can't cut a heavy person's figure.
/// - Weights to 300 kg (661 lb).
/// - Sex left out uses the middle of Mifflin's two constants.
nonisolated struct TDEE: Equatable, Sendable {
    nonisolated enum Sex: String, CaseIterable, Sendable { case female = "Female", male = "Male" }

    /// The five standard activity levels, in training terms.
    nonisolated enum Activity: Int, CaseIterable, Sendable {
        case sedentary, light, moderate, very, extra

        /// The multiplier every public calculator uses.
        var factor: Double {
            switch self {
            case .sedentary: 1.2
            case .light: 1.375
            case .moderate: 1.55
            case .very: 1.725
            case .extra: 1.9
            }
        }

        /// Training days a week.
        var days: String {
            switch self {
            case .sedentary: "0"
            case .light: "1–3"
            case .moderate: "3–5"
            case .very: "6–7"
            case .extra: "2 a day"
            }
        }

        var title: String {
            switch self {
            case .sedentary: "Sedentary"
            case .light: "Light"
            case .moderate: "Moderate"
            case .very: "Very active"
            case .extra: "Extra active"
            }
        }

        /// What the level means, in a few words.
        var plain: String {
            switch self {
            case .sedentary: "Little or no training"
            case .light: "Training 1–3 days a week"
            case .moderate: "Training 3–5 days a week"
            case .very: "Hard training 6–7 days a week"
            case .extra: "Twice a day, or a physical job"
            }
        }
    }

    nonisolated enum Formula: String, Sendable {
        case mifflin = "Mifflin–St Jeor", katch = "Katch–McArdle"

        /// Build 29: the words a reader sees, no formula names.
        var plain: String {
            switch self {
            case .mifflin: "from height, weight and age"
            case .katch: "from lean mass"
            }
        }
    }

    /// What the daily figure is for.
    nonisolated enum Goal: String, CaseIterable, Sendable {
        case lose = "Lose", maintain = "Maintain", gain = "Gain"

        /// Calories a day against maintenance: about a pound a week down,
        /// or a slow gain.
        var kcal: Double {
            switch self {
            case .lose: -500
            case .maintain: 0
            case .gain: 300
            }
        }
    }

    /// What the estimate takes. Outside these it gives nothing: a typo or
    /// the wrong unit, not a person.
    static let ages: ClosedRange<Int> = 18...100
    static let heights: ClosedRange<Double> = 120...230
    static let weights: ClosedRange<Double> = 35...300
    static let bodyFats: ClosedRange<Double> = 2...70
    /// From this BMI with body fat entered, the higher of the two formulas.
    static let heavyBMI = 30.0

    /// Calories at rest, and in a typical day.
    let bmr: Double
    let maintenance: Double
    let formula: Formula

    init?(age: Int?, sex: Sex?, activity: Activity, heightCm: Double?, weightKg: Double?, bodyFat: Double? = nil) {
        guard let age, Self.ages.contains(age),
              let heightCm, Self.heights.contains(heightCm),
              let weightKg, Self.weights.contains(weightKg) else { return nil }
        if let bodyFat, Self.bodyFats.contains(bodyFat) {
            let katch = Self.katchMcArdle(leanKg: weightKg * (1 - bodyFat / 100))
            let mifflin = Self.mifflinStJeor(sex: sex, age: age, heightCm: heightCm, weightKg: weightKg)
            // At BMI 30 and over, Katch–McArdle can fall hundreds of kcal
            // under what a heavy person burns: entering body fat must never
            // drop maintenance that way, so the higher of the two counts.
            if weightKg / pow(heightCm / 100, 2) >= Self.heavyBMI, mifflin > katch {
                bmr = mifflin
                formula = .mifflin
            } else {
                bmr = katch
                formula = .katch
            }
        } else {
            bmr = Self.mifflinStJeor(sex: sex, age: age, heightCm: heightCm, weightKg: weightKg)
            formula = .mifflin
        }
        maintenance = bmr * activity.factor
    }

    /// 10 × kg + 6.25 × cm − 5 × years, + 5 for men, − 161 for women.
    /// With sex left out, − 78: the middle of the two.
    static func mifflinStJeor(sex: Sex?, age: Int, heightCm: Double, weightKg: Double) -> Double {
        let constant: Double
        switch sex {
        case .male?: constant = 5
        case .female?: constant = -161
        case nil: constant = -78
        }
        return 10 * weightKg + 6.25 * heightCm - 5 * Double(age) + constant
    }

    /// 370 + 21.6 × lean kilograms.
    static func katchMcArdle(leanKg: Double) -> Double { 370 + 21.6 * leanKg }

    /// The day's figure for a goal, to the nearest 10. Losing never goes
    /// under the resting figure.
    func kcal(_ goal: Goal) -> Int {
        let raw = maintenance + goal.kcal
        return Self.rounded(goal == .lose ? max(raw, min(bmr, maintenance)) : raw)
    }

    /// The resting figure, to the nearest 10.
    var restingKcal: Int { Self.rounded(bmr) }

    private static func rounded(_ kcal: Double) -> Int { Int((kcal / 10).rounded()) * 10 }

    /// Accept ordinary decimal input, including a comma decimal separator.
    /// Reject grouped numbers, exponents, multiple separators and partial edits.
    static func measurement(_ input: String) -> Double? {
        // Reject pasted line breaks and precision no tape or scale has.
        let s = input.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, parts.count < 2 || parts[1].count <= 6,
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let value = Double(s), value.isFinite else { return nil }
        return value
    }
}
