#if DEBUG && !BRUUT_LOG_ONLY
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Strength preview and stored-pound consistency")
struct StrengthPreviewTests {
    @Test func exactProjectionOverTheCalculatorRange() {
        for w in 1...1_000 {
            for r in 1...15 {
                let expected = r == 1 ? w : (w * (30 + r) + 15) / 30
                #expect(StrengthPreview.estimate(pounds: w, reps: r) == expected)
                if r <= 10 {
                    #expect(SmartSets.estimatedMax(weight: w, reps: r) == expected)
                }
            }
        }
    }

    @Test func halfKilosAndGoalRounding() {
        for kg in [false, true] {
            let u = kg ? WeightUnit.kg : .lb
            for n in 1...1_000 {
                let ticks = kg ? (n * 45_359_237 + 25_000_000) / 50_000_000 : n
                for p in [70, 75, 80, 85, 90, 95, 105] {
                    let next = ((ticks * p + 250) / 500) * 5
                    let projected = kg ? (next * 50_000_000 + 22_679_618) / 45_359_237 : next
                    #expect(StrengthPreview.load(estimate: n, percent: p, unit: u) == projected)
                }
                #expect(StrengthPreview.step(n, up: false, unit: u) < n)
                #expect(StrengthPreview.step(n, up: true, unit: u) > n)
            }
        }
        #expect(StrengthPreview.step(61, up: false, unit: .kg) == 55)
        #expect(StrengthPreview.step(55, up: true, unit: .kg) == 61)
        #expect(StrengthPreview.step(0, up: false, unit: .lb) == 0)
        #expect(StrengthPreview.load(estimate: Int.max, percent: 90, unit: .kg) == 0)
        #expect(StrengthPreview.estimate(pounds: Int.max, reps: 15) == 0)
        #expect(StrengthPreview.estimate(pounds: 95, reps: Int.max) == 0)
    }
}
#endif
