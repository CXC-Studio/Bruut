#if DEBUG
import Testing
@testable import GymMaxx

@Suite("Daily protein reference")
@MainActor
struct ProteinEstimateTests {
    @Test func ordinaryAdultRangeUsesEnteredWeight() throws {
        let result = try #require(ProteinEstimate(adultConfirmed: true, height: "180",
                                                  weight: "80", imperial: false))
        #expect(result.range == 110...145)
        #expect(result.referenceKg == 80)
        #expect(!result.usesReference)
    }

    @Test func bodybuildingExampleDoesNotChangeTheDailyRange() throws {
        let pounds = try #require(ProteinEstimate(adultConfirmed: true, height: "72",
                                                 weight: "180", imperial: true))
        #expect(!pounds.usesReference)
        #expect(pounds.range == 115...145)
        let metric = try #require(ProteinEstimate(adultConfirmed: true, height: "182.88",
                                                 weight: "81.646627", imperial: false))
        #expect(metric.range == pounds.range)
        #expect(!metric.usesReference)
        #expect(ProteinEstimate(adultConfirmed: false, height: "72",
                                weight: "180", imperial: true) == nil)
    }

    @Test func highWeightsPlateauWithoutACliff() throws {
        let pounds = try #require(ProteinEstimate(adultConfirmed: true, height: "72",
                                                 weight: "500", imperial: true))
        #expect(pounds.range == 130...165)
        #expect(pounds.usesReference)
        #expect(abs(pounds.referenceKg - 91.9740096) < 0.000001)
        let converted = ProteinEstimate(adultConfirmed: true, height: "182,88",
                                        weight: "226.796185", imperial: false)
        #expect(pounds == converted)
        #expect(pounds == ProteinEstimate(adultConfirmed: true, height: "72", weight: "250", imperial: true))
        let start = ProteinEstimate(adultConfirmed: true, height: "200", weight: "110", imperial: false)
        let above = ProteinEstimate(adultConfirmed: true, height: "200", weight: "110.000001", imperial: false)
        #expect(start?.usesReference == false)
        #expect(above?.usesReference == true)
        #expect(start?.range == above?.range)
    }

    @Test func roundOnlyTheDisplayAndRejectUnsupportedInput() {
        let half = ProteinEstimate(adultConfirmed: true, height: "175", weight: "62.5", imperial: false)
        #expect(half?.range == 90...115)
        #expect(ProteinEstimate(adultConfirmed: false, height: "180", weight: "80", imperial: false) == nil)
        for bad in ["", "15", "35kg", "NaN", "1e2", "80.", "80.0000001", "250.000001", "500"] {
            #expect(ProteinEstimate(adultConfirmed: true, height: "180", weight: bad, imperial: false) == nil)
        }
        for bad in ["", "6", "5’10", "47", "91", "182"] {
            #expect(ProteinEstimate(adultConfirmed: true, height: bad, weight: "500", imperial: true) == nil)
        }
    }
}
#endif
