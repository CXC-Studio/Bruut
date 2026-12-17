import Foundation

/// Protein a day for people who lift, from lean mass. A range to read,
/// never a target the app tracks.
///
/// The formula (locked 2026-12-17):
/// - Sex constants: men d 0.15, cap c 0.03556 (FFMI 25), lo 0.15, hi 0.30;
///   women d 0.25, c 0.02987 (FFMI 21), lo 0.25, hi 0.40. Sex skipped uses
///   the men's.
/// - Lean cap CAP = c × height² (lb, inches): a very muscular natural
///   lifter of that height.
/// - Body fat unknown: FFM = W(1 − d), L = min(FFM, CAP), b = max(d, 1 − CAP/W).
///   Known: FFM = W(1 − BF), b = BF, L = FFM − t × max(0, FFM − CAP), so lean
///   people keep all their measured lean mass and fat people are capped.
/// - t = clamp((b − lo)/(hi − lo), 0, 1). k = 1.05 g per lb of L to bulk or
///   maintain; to cut, 1.25 − 0.20t (lean people more, very fat people no more).
/// - P = k × L; the range is 0.8P–1.1P. Lean bulk shows the top of the range
///   (to maximise muscle), Maintain and Cut show P. Each shown number is
///   rounded to the nearest 5, halves up, only at the end.
///
/// Sources: Morton 2018 (meta-analysis: gains level off near 1.6 g/kg, up to
/// 2.2), Helms 2014 (2.3–3.1 g/kg of lean mass in a cut, more when leaner),
/// Roberts 2020 (the cut range: PMID 32148575, which replaces the second-hand
/// 1.8–2.7 g/kg source), Kouri 1995 (FFMI 25, the natural ceiling behind the
/// cap), Devries 2018 (no effect on healthy kidneys; kidney disease is the
/// doctor's call).
nonisolated struct ProteinEstimate: Equatable, Sendable {
    nonisolated enum Goal: String, CaseIterable, Hashable, Sendable {
        case leanBulk = "Lean bulk", maintain = "Maintain", cut = "Cut"

        /// The macros goal's protein goal.
        init(_ goal: TDEE.Goal) {
            switch goal {
            case .lose: self = .cut
            case .maintain: self = .maintain
            case .gain: self = .leanBulk
            }
        }
    }

    /// One set of the formula's constants.
    nonisolated struct Constants: Equatable, Sendable {
        /// Body fat assumed when none is entered.
        let assumedFat: Double
        /// Lean cap per inch² of height, in lb.
        let cap: Double
        /// Body fat where the cut bump starts to taper, and where it is gone.
        let lean: Double
        let fat: Double

        static let men = Constants(assumedFat: 0.15, cap: 0.03556, lean: 0.15, fat: 0.30)
        static let women = Constants(assumedFat: 0.25, cap: 0.02987, lean: 0.25, fat: 0.40)
    }

    static let meals = 4
    /// From this age, the per-meal note.
    static let olderAge = 65
    /// Over this BMI with no body fat entered, ask for it.
    static let promptBMI = 27.0
    static let kgPerLb = 0.45359237

    /// Raw grams, before any rounding: P, and the range's ends.
    let target: Double
    let low: Double
    let high: Double
    /// The lean mass counted, in lb.
    let leanLb: Double
    let goal: Goal
    /// No sex was given, so the men's constants were used.
    let sexAssumed: Bool
    /// BMI over 27 and no body fat: muscle may be under-counted.
    let asksForBodyFat: Bool
    /// The big number, grams a day: the top of the range to lean bulk, P otherwise.
    let grams: Int
    /// Grams a day, low to high, each to the nearest 5.
    let range: ClosedRange<Int>
    /// The big number over four meals, to the nearest gram.
    let perMeal: Int

    /// Weight in lb and height in inches; body fat as a fraction (0.18).
    init?(weightLb: Double?, heightIn: Double?, sex: TDEE.Sex?, goal: Goal, bodyFat: Double? = nil) {
        guard let weightLb, let heightIn, weightLb.isFinite, heightIn.isFinite,
              TDEE.weights.contains(weightLb * Self.kgPerLb), TDEE.heights.contains(heightIn * 2.54) else { return nil }
        let fat = bodyFat.flatMap { TDEE.bodyFats.contains($0 * 100) ? $0 : nil }
        let k = sex == .female ? Constants.women : Constants.men
        let w = weightLb, cap = k.cap * heightIn * heightIn
        let lean: Double, b: Double
        if let fat {
            let ffm = w * (1 - fat)
            b = fat
            lean = ffm - Self.taper(b, k) * max(0, ffm - cap)
        } else {
            lean = min(w * (1 - k.assumedFat), cap)
            b = max(k.assumedFat, 1 - cap / w)
        }
        let perLb = goal == .cut ? 1.25 - 0.20 * Self.taper(b, k) : 1.05
        target = perLb * lean
        low = 0.8 * target
        high = 1.1 * target
        leanLb = lean
        self.goal = goal
        sexAssumed = sex == nil
        let bmi = w * Self.kgPerLb / pow(heightIn * 0.0254, 2)
        asksForBodyFat = fat == nil && bmi > Self.promptBMI
        grams = Self.toFive(goal == .leanBulk ? high : target)
        range = Self.toFive(low)...Self.toFive(high)
        perMeal = Int((Double(grams) / Double(Self.meals)).rounded())
    }

    /// Weight in kg and height in cm; body fat in percent (18), as the
    /// calculators keep them.
    init?(weightKg: Double?, heightCm: Double?, sex: TDEE.Sex?, goal: Goal, bodyFatPercent: Double? = nil) {
        guard let weightKg, let heightCm else { return nil }
        self.init(weightLb: weightKg / Self.kgPerLb, heightIn: heightCm / 2.54, sex: sex, goal: goal,
                  bodyFat: bodyFatPercent.map { $0 / 100 })
    }

    /// t: 0 at or under the lean threshold, 1 at or over the fat one.
    private static func taper(_ b: Double, _ k: Constants) -> Double {
        min(1, max(0, (b - k.lean) / (k.fat - k.lean)))
    }

    /// To the nearest 5 g, halves up. The micro-gram rounding first keeps a
    /// unit conversion's last bit from turning 137.5 into 137.4999….
    static func toFive(_ grams: Double) -> Int {
        let clean = (grams * 1e6).rounded() / 1e6
        return Int((clean / 5 + 0.5).rounded(.down)) * 5
    }

    /// Grams per unit of body weight for the big number: "1" g per lb, "2.1"
    /// g per kg. One decimal, trimmed.
    func perBodyWeight(weightLb: Double, kilograms: Bool) -> String {
        let perLb = Double(grams) / weightLb
        let value = kilograms ? perLb / Self.kgPerLb : perLb
        let tenth = (value * 10).rounded() / 10
        return tenth == tenth.rounded() ? String(Int(tenth)) : String(format: "%.1f", tenth)
    }
}
