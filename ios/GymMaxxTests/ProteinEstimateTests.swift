#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The locked protein formula (research/protein/LOCKED.md, from round 2's
/// section 4): every row of its expected table, the review's raw grams, and
/// the properties it promises.
@Suite("Daily protein reference")
@MainActor
struct ProteinEstimateTests {
    private typealias Goal = ProteinEstimate.Goal

    private func p(_ lb: Double, _ inches: Double, _ sex: TDEE.Sex?, _ goal: Goal, _ bf: Double? = nil) -> ProteinEstimate? {
        ProteinEstimate(weightLb: lb, heightIn: inches, sex: sex, goal: goal, bodyFat: bf)
    }

    /// LOCKED.md's "Expected (displayed)" table: the big number and the range.
    @Test func lockedTableIsWhatTheScreenShows() throws {
        let rows: [(Double, Double, TDEE.Sex, Goal, Double?, Int, ClosedRange<Int>)] = [
            (165, 74, .male, .leanBulk, nil, 160, 120...160),
            (165, 74, .male, .maintain, nil, 145, 120...160),
            (500, 74, .male, .cut, nil, 205, 165...225),
            (500, 74, .male, .cut, 0.50, 205, 165...225),
            (185, 70, .male, .cut, 0.18, 185, 145...200),
            (230, 72, .male, .leanBulk, 0.12, 235, 170...235),
            (230, 72, .male, .leanBulk, nil, 215, 155...215),
            (150, 66, .female, .maintain, nil, 120, 95...130),
            (170, 69, .male, .maintain, nil, 150, 120...165),
        ]
        for (lb, inches, sex, goal, bf, big, range) in rows {
            let result = try #require(p(lb, inches, sex, goal, bf))
            #expect(result.grams == big, "\(lb) lb \(inches) in \(goal) \(String(describing: bf))")
            #expect(result.range == range, "\(lb) lb \(inches) in \(goal) \(String(describing: bf))")
        }
    }

    /// Round 2 section 4's unit-test cases: raw grams before rounding, ±0.5 g,
    /// and the rounded middle figure.
    @Test func reviewRawGramsWithinHalfAGram() throws {
        let rows: [(Double, Double, TDEE.Sex, Goal, Double?, Double, Double, Double, Int)] = [
            (165, 74, .male, .leanBulk, nil, 147.3, 117.8, 162.0, 145),
            (500, 74, .male, .cut, nil, 204.5, 163.6, 224.9, 205),
            (500, 74, .male, .cut, 0.50, 204.5, 163.6, 224.9, 205),
            (185, 70, .male, .cut, 0.18, 183.6, 146.8, 201.9, 185),
            (230, 72, .male, .leanBulk, 0.12, 212.5, 170.0, 233.8, 215),
            (230, 72, .male, .leanBulk, nil, 193.6, 154.8, 212.9, 195),
            (150, 66, .female, .maintain, nil, 118.1, 94.5, 129.9, 120),
            (170, 69, .male, .maintain, nil, 151.7, 121.4, 166.9, 150),
            (130, 64, .female, .cut, 0.22, 126.8, 101.4, 139.4, 125),
            (300, 72, .male, .maintain, nil, 193.6, 154.8, 212.9, 195),
            (260, 65, .female, .cut, nil, 132.5, 106.0, 145.8, 135),
            (185, 70, .male, .cut, 0.15, 196.6, 157.2, 216.2, 195),
            (185, 70, .male, .cut, 0.30, 136.0, 108.8, 149.6, 135),
        ]
        for (lb, inches, sex, goal, bf, target, low, high, rounded) in rows {
            let result = try #require(p(lb, inches, sex, goal, bf))
            let label = "\(lb) lb \(inches) in \(goal) \(String(describing: bf))"
            #expect(abs(result.target - target) <= 0.5, "\(label): \(result.target)")
            #expect(abs(result.low - low) <= 0.5, "\(label): \(result.low)")
            #expect(abs(result.high - high) <= 0.5, "\(label): \(result.high)")
            #expect(ProteinEstimate.toFive(result.target) == rounded, "\(label)")
        }
    }

    /// Bulk P equals maintain P; cut is never under it; only the shown big
    /// number differs (the top of the range to lean bulk).
    @Test func bulkMatchesMaintainAndCutIsNeverLower() throws {
        for sex: TDEE.Sex? in [.male, .female, nil] {
            for lb in stride(from: 100.0, through: 600, by: 25) {
                for inches in [60.0, 66, 72, 78] {
                    for bf: Double? in [nil, 0.08, 0.15, 0.22, 0.30, 0.45] {
                        guard let bulk = p(lb, inches, sex, .leanBulk, bf), let keep = p(lb, inches, sex, .maintain, bf),
                              let cut = p(lb, inches, sex, .cut, bf) else { continue }
                        #expect(bulk.target == keep.target)
                        #expect(bulk.range == keep.range)
                        #expect(cut.target >= bulk.target - 1e-9)
                        #expect(bulk.grams == bulk.range.upperBound)
                        #expect(keep.grams == ProteinEstimate.toFive(keep.target))
                    }
                }
            }
        }
    }

    /// Continuous in body fat and weight: a tiny change never jumps the raw
    /// grams, including across the lean and fat thresholds and the cap.
    @Test func continuousInBodyFatAndWeight() throws {
        for sex: TDEE.Sex in [.male, .female] {
            for goal in Goal.allCases {
                for inches in [62.0, 70, 76] {
                    for lb in [140.0, 185, 230, 320] {
                        var bf = 0.05
                        while bf < 0.6 {
                            let a = try #require(p(lb, inches, sex, goal, bf))
                            let b = try #require(p(lb, inches, sex, goal, bf + 0.0001))
                            #expect(abs(a.target - b.target) < 0.5, "BF \(bf) \(lb) lb \(goal)")
                            bf += 0.0025
                        }
                    }
                    for bf: Double? in [nil, 0.12, 0.25, 0.35] {
                        var lb = 90.0
                        while lb < 640 {
                            let a = try #require(p(lb, inches, sex, goal, bf))
                            let b = try #require(p(lb + 0.01, inches, sex, goal, bf))
                            #expect(abs(a.target - b.target) < 0.5, "W \(lb) \(goal) \(String(describing: bf))")
                            lb += 1.5
                        }
                    }
                }
            }
        }
    }

    /// Non-decreasing in weight to bulk or maintain, and for a known body fat
    /// in every goal. (An unknown-BF cut may dip: more weight at the same
    /// height is assumed fatter, so the cut bump shrinks.)
    @Test func neverFallsAsWeightRisesExceptTheUnknownCut() throws {
        for sex: TDEE.Sex in [.male, .female] {
            for inches in [62.0, 70, 76] {
                for (goal, bf) in [(Goal.leanBulk, nil), (.maintain, nil), (.leanBulk, 0.2), (.maintain, 0.3),
                                   (.cut, 0.18), (.cut, 0.33)] as [(Goal, Double?)] {
                    var last = 0.0
                    var lb = 90.0
                    while lb < 660 {
                        let now = try #require(p(lb, inches, sex, goal, bf)).target
                        #expect(now >= last - 1e-9, "\(lb) lb \(goal) \(String(describing: bf))")
                        last = now
                        lb += 2
                    }
                }
            }
        }
        // The documented dip: 6′0″ man cutting, 216 lb about 230 g, 300 lb about 194 g.
        let lighter = try #require(p(216, 72, .male, .cut))
        let heavier = try #require(p(300, 72, .male, .cut))
        #expect(abs(lighter.target - 230) < 1)
        #expect(abs(heavier.target - 194) < 1)
    }

    @Test func ordinaryAdultRangeUsesEnteredWeight() throws {
        // 80 kg, 180 cm man, no body fat: lean mass 85% of 176.4 lb is under
        // the 178.6 lb cap, so every entered pound counts.
        let result = try #require(ProteinEstimate(weightKg: 80, heightCm: 180, sex: .male, goal: .maintain))
        #expect(abs(result.leanLb - 80 / 0.45359237 * 0.85) < 1e-9)
        #expect(result.grams == 155)
        #expect(result.range == 125...175)
        #expect(result.perMeal == 39)
        #expect(!result.asksForBodyFat)
        // A pound more is more protein.
        let more = try #require(ProteinEstimate(weightKg: 81, heightCm: 180, sex: .male, goal: .maintain))
        #expect(more.target > result.target)
        // The same person in pounds and inches.
        let imperial = try #require(p(80 / 0.45359237, 180 / 2.54, .male, .maintain))
        #expect(abs(imperial.target - result.target) < 1e-9)
    }

    @Test func losingFatMovesTheRangeUp() throws {
        // The same 80 kg man cutting: lean at the assumed 15%, so k = 1.25.
        let keep = try #require(ProteinEstimate(weightKg: 80, heightCm: 180, sex: .male, goal: .maintain))
        let cut = try #require(ProteinEstimate(weightKg: 80, heightCm: 180, sex: .male, goal: .cut))
        #expect(abs(cut.target / keep.target - 1.25 / 1.05) < 1e-9)
        #expect(cut.grams == 185)
        #expect(cut.range == 150...205)
    }

    @Test func bodybuildingExampleDoesNotChangeTheDailyRange() throws {
        // 6 ft and 180 lb, in either unit, gives one answer.
        let pounds = try #require(p(180, 72, .male, .leanBulk))
        let metric = try #require(ProteinEstimate(weightKg: 81.646627, heightCm: 182.88, sex: .male, goal: .leanBulk))
        #expect(metric.range == pounds.range)
        #expect(metric.grams == pounds.grams)
        // Lean bulk shows the top of the range: about 1 g per lb.
        #expect(pounds.grams == pounds.range.upperBound)
        #expect(pounds.perBodyWeight(weightLb: 180, kilograms: false) == "1")
        #expect(pounds.perBodyWeight(weightLb: 180, kilograms: true) == "2.1")
    }

    @Test func highWeightsPlateauWithoutACliff() throws {
        // 6′2″ man, body fat unknown: lean mass stops at the FFMI 25 cap
        // (194.7 lb), so 300 and 500 lb both count the cap.
        let heavy = try #require(p(500, 74, .male, .maintain))
        #expect(abs(heavy.leanLb - 0.03556 * 74 * 74) < 1e-9)
        #expect(heavy.target == p(300, 74, .male, .maintain)?.target)
        #expect(heavy.asksForBodyFat)
        // Up to 300 kg (661 lb) is accepted; past it is a typo.
        #expect(p(661, 74, .male, .cut) != nil)
        #expect(ProteinEstimate(weightKg: 300, heightCm: 190, sex: .male, goal: .cut) != nil)
        #expect(ProteinEstimate(weightKg: 300.001, heightCm: 190, sex: .male, goal: .cut) == nil)
        // With body fat, a lean heavy lifter keeps measured lean mass; a fat
        // one is capped, blending smoothly in between.
        let lean = try #require(p(260, 74, .male, .leanBulk, 0.10))
        #expect(abs(lean.leanLb - 234) < 1e-9)
        // 300 lb at 32%: 204 lb lean, over the cap, and fat enough to be
        // fully capped.
        let fat = try #require(p(300, 74, .male, .leanBulk, 0.32))
        #expect(abs(fat.leanLb - 0.03556 * 74 * 74) < 1e-9)
    }

    @Test func roundOnlyTheDisplayAndRejectUnsupportedInput() {
        // Halves go up, only at the end: 212.5 × 1.1 = 233.75 shows 235.
        #expect(ProteinEstimate.toFive(137.5) == 140)
        #expect(ProteinEstimate.toFive(137.4999) == 135)
        #expect(ProteinEstimate.toFive(94.5) == 95)
        #expect(ProteinEstimate.toFive(137.49999999999997) == 140)
        // Height is required now; nothing gives a number without it.
        #expect(ProteinEstimate(weightKg: 80, heightCm: nil, sex: .male, goal: .maintain) == nil)
        for bad: Double? in [nil, 0, 34.99, 300.000001, 500, .nan, .infinity] {
            #expect(ProteinEstimate(weightKg: bad, heightCm: 180, sex: .male, goal: .maintain) == nil)
        }
        for bad in [0, 47, 119.99, 230.01, Double.nan] {
            #expect(ProteinEstimate(weightKg: 80, heightCm: bad, sex: .male, goal: .maintain) == nil)
        }
        // A body fat no one has is ignored, as Maintenance ignores it.
        let none = ProteinEstimate(weightKg: 80, heightCm: 180, sex: .male, goal: .cut)
        for fat in [0, 1.9, 70.1, Double.nan] {
            #expect(ProteinEstimate(weightKg: 80, heightCm: 180, sex: .male, goal: .cut, bodyFatPercent: fat) == none)
        }
    }

    @Test func skippedSexUsesTheMenAndSaysSo() throws {
        let skipped = try #require(p(165, 74, nil, .leanBulk))
        let men = try #require(p(165, 74, .male, .leanBulk))
        #expect(skipped.sexAssumed && !men.sexAssumed)
        #expect(skipped.target == men.target)
        #expect(skipped.grams == 160)
    }

    @Test func bodyFatPromptOnlyOverBMI27WithoutBodyFat() throws {
        // 6′0″: BMI 27 is 199 lb.
        let under = try #require(p(195, 72, .male, .maintain))
        let over = try #require(p(205, 72, .male, .maintain))
        let measured = try #require(p(205, 72, .male, .maintain, 0.12))
        #expect(!under.asksForBodyFat)
        #expect(over.asksForBodyFat)
        #expect(!measured.asksForBodyFat)
    }

    @Test func perMealIsTheBigNumberOverFour() throws {
        let bulk = try #require(p(165, 74, .male, .leanBulk))
        #expect(bulk.perMeal == 40)
        let keep = try #require(p(165, 74, .male, .maintain))
        #expect(keep.perMeal == 36)
        #expect(ProteinEstimate.meals == 4 && ProteinEstimate.olderAge == 65)
    }
}
#endif
