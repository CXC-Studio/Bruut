#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The words changed after looking at build 30's Health and calculator
/// screens: percent signs, days in a row and the protein page's sentence.
@MainActor
@Suite("Health screens, build 30 review")
struct Build30VisualHealthTests {
    @Test func aPercentSignTouchesItsNumber() {
        #expect(MsrWords.amount("17.8", "%") == "17.8%")
        #expect(MsrWords.amount("33.5", "in") == "33.5 in")
        // Drawn large, the sign goes with the number; other units stay apart.
        #expect(MsrWords.figure("17.8", "%") == "17.8%")
        #expect(MsrWords.unitApart("%") == nil)
        #expect(MsrWords.figure("33.5", "in") == "33.5")
        #expect(MsrWords.unitApart("in") == "in")
    }

    @Test func thePadsRangeForBodyFatHasNoSpace() {
        let form = MsrForm(units: .imperial)
        let fat: String = form.rangeText(.site(.bodyFat))
        #expect(fat.hasSuffix("%"))
        #expect(!fat.contains(" "))
        let waist: String = form.rangeText(.site(.waist))
        #expect(waist.hasSuffix(" in"))
    }

    @Test func daysInARowReadAsWords() {
        #expect(HltStepWords.streakNote(0) == nil)
        #expect(HltStepWords.streakNote(1) == nil)
        #expect(HltStepWords.streakNote(2) == "2 in a row")
        #expect(HltStepWords.streakLabel(1) == "Day at goal")
        #expect(HltStepWords.streakLabel(2) == "Days in a row\nat goal")
        #expect(HltStepWords.lastMet("yesterday", streak: 2) == "Met yesterday · 2 days in a row")
        #expect(HltStepWords.lastMet("Nov 20", streak: 0) == "Met Nov 20")
    }

    @Test func aLeanBulkGreysTheLowEndOfItsRange() throws {
        let bulk = try #require(ProteinEstimate(weightKg: 80, heightCm: 180, sex: .male, goal: .leanBulk))
        let hold = try #require(ProteinEstimate(weightKg: 80, heightCm: 180, sex: .male, goal: .maintain))
        // The same range either way, so something else has to change.
        #expect(bulk.range == hold.range)
        let quiet = try #require(CalcWords.proteinQuiet(.leanBulk, bulk.range))
        #expect(CalcRange.text(bulk.range).hasPrefix(quiet))
        #expect(CalcRange.text(bulk.range).dropFirst(quiet.count) == "\(bulk.grams)")
        #expect(CalcWords.proteinQuiet(.maintain, hold.range) == nil)
        #expect(CalcWords.proteinQuiet(.leanBulk, 150...150) == nil)
    }

    @Test func proteinSaysItsMealsInTheSameSentence() {
        let older: String = CalcWords.protein(.maintain, grams: 160, perMeal: 40, older: true)
        #expect(older == "About 160 g to maintain, 35–40 g+ a meal")
        let how: String = CalcWords.proteinHow(.leanBulk, perBodyWeight: "1", kilograms: false)
        #expect(how.contains("Yours is 1 g per lb of body weight. Most of the gain comes by 0.7–0.9."))
        let cut: String = CalcWords.proteinHow(.cut, perBodyWeight: "2.2", kilograms: true)
        #expect(cut.contains("2.2 g per kg"))
        #expect(!cut.contains("Most of the gain"))
    }
}
#endif
