#if DEBUG
import Testing
@testable import GymMaxx

@Suite("Daily protein reference")
@MainActor
struct ProteinEstimateTests {
    @Test func ordinaryAdultRangeUsesEnteredWeight() throws {
        // 80 kg: 1.6 and 2.2 g a kilogram are 128 and 176 g.
        let result = try #require(ProteinEstimate(weightKg: 80, heightCm: 180))
        #expect(result.range == 130...175)
        #expect(result.perMeal == 30...45)
        #expect(result.countedKg == 80)
        #expect(!result.capped)
        // Height only matters for the cap.
        #expect(ProteinEstimate(weightKg: 80, heightCm: nil) == result)
    }

    @Test func losingFatMovesTheRangeUp() throws {
        // 80 kg: 1.8 and 2.7 g a kilogram are 144 and 216 g.
        let result = try #require(ProteinEstimate(weightKg: 80, heightCm: 180, losing: true))
        #expect(result.range == 145...215)
        #expect(result.perMeal == 35...55)
        #expect(result.middle == 180)
    }

    @Test func bodybuildingExampleDoesNotChangeTheDailyRange() throws {
        // 6 ft and 180 lb, in either unit.
        let pounds = try #require(ProteinEstimate(weightKg: 180 * 0.45359237, heightCm: 72 * 2.54))
        #expect(!pounds.capped)
        #expect(pounds.range == 130...180)
        let metric = try #require(ProteinEstimate(weightKg: 81.646627, heightCm: 182.88))
        #expect(metric.range == pounds.range)
    }

    @Test func highWeightsPlateauWithoutACliff() throws {
        // 6 ft: weight counts up to BMI 30, 100.335 kg.
        let heavy = try #require(ProteinEstimate(weightKg: 500 * 0.45359237, heightCm: 72 * 2.54))
        #expect(heavy.capped)
        #expect(abs(heavy.countedKg - 100.335283) < 0.000001)
        #expect(heavy.range == 160...220)
        #expect(heavy == ProteinEstimate(weightKg: 226.796185, heightCm: 182.88))
        #expect(heavy == ProteinEstimate(weightKg: 250 * 0.45359237, heightCm: 72 * 2.54))
        let start = ProteinEstimate(weightKg: 120, heightCm: 200)
        let above = ProteinEstimate(weightKg: 120.000001, heightCm: 200)
        #expect(start?.capped == false)
        #expect(above?.capped == true)
        #expect(start?.range == above?.range)
        // With no height there is nothing to cap by.
        #expect(ProteinEstimate(weightKg: 200, heightCm: nil)?.range == 320...440)
    }

    @Test func roundOnlyTheDisplayAndRejectUnsupportedInput() {
        // 62.5 × 2.2 is exactly 137.5 g: up. A hair under goes down.
        #expect(ProteinEstimate(weightKg: 62.5, heightCm: 175)?.range == 100...140)
        #expect(ProteinEstimate(weightKg: 62.49, heightCm: 175)?.range == 100...135)
        for bad: Double? in [nil, 0, 34.99, 250.000001, 500, .nan, .infinity] {
            #expect(ProteinEstimate(weightKg: bad, heightCm: 180) == nil)
        }
        for bad in [0, 47, 119.99, 230.01, Double.nan] {
            #expect(ProteinEstimate(weightKg: 80, heightCm: bad) == nil)
        }
    }
}
#endif
