#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The words and small numbers the Health and calculator pages share:
/// pure, so each is checked without a screen.
@MainActor
@Suite("Health words, build 30")
struct HealthWordsB30Tests {
    @Test func hourMarksAreShortEnoughForOneBar() {
        let marks: [String] = [0, 6, 12, 18, 23].map { StepChartCard.hourMark($0) }
        #expect(marks == ["12a", "6a", "12p", "6p", "11p"])
    }

    @Test func aWeighInMovesByTheNumbersOnScreen() {
        // 83.74 and 84.16 read as 83.7 and 84.2: the row says 0.5, not the
        // 0.4 between the stored values.
        let down: Double = HltWeighInWords.change(83.74, from: 84.16, units: .metric)
        #expect(BodyFormat.signed(down) == "\u{2212}0.5")
        let same: Double = HltWeighInWords.change(83.72, from: 83.74, units: .metric)
        #expect(BodyFormat.signed(same) == "0.0")
    }

    @Test func aMonthOfWeighInsHasOneAverage() {
        let metric: String? = HltWeighInWords.average([83, 84], units: .metric)
        #expect(metric == "Average 83.5 kg")
        let pounds: String? = HltWeighInWords.average([83.7], units: .imperial)
        #expect(pounds == "Average 184.5 lb")
        let none: String? = HltWeighInWords.average([], units: .metric)
        #expect(none == nil)
    }

    @Test func everyCalculatorNamesTheGoalsTheSameWay() {
        let energy: [String] = TDEE.Goal.allCases.map { CalcWords.goal($0) }
        let protein: [String] = CalcWords.proteinGoals.map(\.rawValue)
        #expect(energy == ["Cut", "Maintain", "Lean bulk"])
        #expect(protein == energy)
        #expect(Set(CalcWords.proteinGoals) == Set(ProteinEstimate.Goal.allCases))
    }

    @Test func proteinPutsItsFigureBehindTheRange() throws {
        let bulk = try #require(ProteinEstimate(weightKg: 80, heightCm: 180, sex: .male, goal: .leanBulk))
        #expect(bulk.grams == bulk.range.upperBound)
        let top: String = CalcWords.protein(.leanBulk, grams: 175, perMeal: 44)
        #expect(top == "About 175 g, the top end: 4 meals of 44 g")
        let inside: String = CalcWords.protein(.maintain, grams: 160, perMeal: 40)
        #expect(inside == "About 160 g to maintain: 4 meals of 40 g")
        let cut: String = CalcWords.protein(.cut, grams: 185, perMeal: 46)
        #expect(cut == "About 185 g on a cut: 4 meals of 46 g")
    }

    @Test func energyPutsItsFigureBehindTheRange() {
        // Plain numbers under a thousand, so no grouping mark by region.
        let line: String = CalcWords.energy(middle: 880, rest: 620)
        #expect(line == "About 880 in the middle · 620 at rest")
        let cut: String = CalcWords.macros(.lose, kcal: 900)
        #expect(cut == "About 900 · 500 under maintenance")
        let hold: String = CalcWords.macros(.maintain, kcal: 900)
        #expect(hold == "About 900 · your maintenance")
        let spoken: String = CalcWords.spoken(125...175)
        #expect(spoken == "125 to 175")
        // The figure the line names is always inside the range over it.
        for kcal in stride(from: 1_200, through: 5_000, by: 10) {
            #expect(CalcRange.kcal(kcal).contains(kcal))
        }
    }

    @Test func theTapePageNamesTheLoggedNumber() {
        let logged: String = CalcWords.bodyFat(logged: 17.8)
        #expect(logged == "US Navy tape method · last logged 17.8%")
        let first: String = CalcWords.bodyFat(logged: nil)
        #expect(first == "US Navy tape method")
    }

    @Test func everyScaleMarksItsUsualRange() {
        let scales: [CalcScaleMarks] = [.bmi, .ffmi(.male), .ffmi(.female)]
        for scale in scales {
            #expect(scale.marks.contains(scale.usual.lowerBound))
            #expect(scale.marks.contains(scale.usual.upperBound))
            #expect(scale.marks == scale.marks.sorted())
            #expect(scale.marks.allSatisfy { scale.span.contains($0) })
            // Past either end the dot stops at it.
            #expect(scale.share(scale.span.lowerBound - 5) == 0)
            #expect(scale.share(scale.span.upperBound + 5) == 1)
        }
        #expect(CalcScaleMarks.bmi.share(27.5) == 0.5)
    }

    @Test func leanMassForHeightSaysWhereMostPeopleAre() {
        let men: String = CalcWords.ffmi(.male)
        #expect(men == "Most men are 17–20. Over 25 is rare.")
        let women: String = CalcWords.ffmi(.female)
        #expect(women == "Most women are 15–17. Over 21 is rare.")
        let skipped: String = CalcWords.ffmi(nil)
        #expect(skipped == "Pick a sex to see the usual range")
    }

    @Test func aSmallMeasurementChangeDrawsSmall() throws {
        // 33.0 to 33.1 in is a sixth of the line's height, not all of it.
        let scale = try #require(PrgSparkRule.scale([33.0, 33.1], least: 0.02))
        #expect(0.1 / scale.span < 0.2)
        // A real change still fills it.
        let real = try #require(PrgSparkRule.scale([36, 33], least: 0.02))
        #expect(real.span == 3)
    }
}
#endif
