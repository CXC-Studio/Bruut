#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The load sheet's barbell maths: it shows what `Plates.perSide` returns,
/// steps to loads the plates really make, and says when a weight can't be made.
@MainActor
@Suite("Load sheet: barbell")
struct BarLoadTests {
    private let standard = Plates.standard

    @Test func stepSizeIsTwiceTheSmallestPlate() {
        #expect(BarLoad.increment(standard) == 5)
        #expect(BarLoad.increment([45, 25, 10, 5]) == 10)
        #expect(BarLoad.increment([45]) == 90)
        // No plates listed: the 2.5s are assumed, as Settings does.
        #expect(BarLoad.increment([]) == 5)
    }

    @Test func platesShownAreThePlateMaths() {
        for w in [45, 95, 135, 165, 185, 225, 227, 230, 315, 405, 46, 30] {
            let maths = Plates.perSide(Double(w), bar: 45, plates: standard).list
            #expect(BarLoad.shown(weight: w, bar: 45, plates: standard) == maths)
        }
        // Without 2.5s, 230 can't be made: the leftover is dropped, not faked.
        let noSmall: [Double] = [45, 35, 25, 10, 5]
        #expect(BarLoad.shown(weight: 230, bar: 45, plates: noSmall)
                == Plates.perSide(230, bar: 45, plates: noSmall).list)
    }

    @Test func stepsLandOnLoadsThePlatesMake() {
        #expect(BarLoad.step(from: 225, up: true, bar: 45, plates: standard) == 230)
        #expect(BarLoad.step(from: 225, up: false, bar: 45, plates: standard) == 220)
        // From a weight the plates can't make, to the loads either side.
        #expect(BarLoad.step(from: 227, up: true, bar: 45, plates: standard) == 230)
        #expect(BarLoad.step(from: 227, up: false, bar: 45, plates: standard) == 225)
        // Holds at the bar going down.
        #expect(BarLoad.step(from: 45, up: false, bar: 45, plates: standard) == 45)
        // Without 2.5s, a step is 10.
        let noSmall: [Double] = [45, 35, 25, 10, 5]
        #expect(BarLoad.step(from: 225, up: true, bar: 45, plates: noSmall) == 235)
        #expect(BarLoad.loadable(225, bar: 45, plates: noSmall))
        #expect(!BarLoad.loadable(230, bar: 45, plates: noSmall))
        #expect(!BarLoad.loadable(40, bar: 45, plates: standard))
    }

    @Test func rapidStepsMatchOneStepAtATime() {
        // Ten quick taps end where the plate maths says ten steps go.
        var w = 135
        for _ in 0..<10 { w = BarLoad.step(from: w, up: true, bar: 45, plates: standard) }
        #expect(w == 185)
        #expect(BarLoad.shown(weight: w, bar: 45, plates: standard) == Plates.perSide(185).list)
    }

    @Test func readoutAndClosest() {
        #expect(BarLoad.readout(weight: 225, bar: 45, plates: standard) == "225 lb · bar 45 + 90 a side")
        #expect(BarLoad.readout(weight: 45, bar: 45, plates: standard) == "45 lb · just the bar")
        #expect(BarLoad.readout(weight: 140, bar: 45, plates: standard) == "140 lb · bar 45 + 47.5 a side")
        #expect(BarLoad.closest(weight: 225, bar: 45, plates: standard) == nil)
        // 227 can't be made: the bar shows 225, and the sheet says so.
        #expect(BarLoad.closest(weight: 227, bar: 45, plates: standard) == 225)
        // Under the bar: the bar is the closest.
        #expect(BarLoad.closest(weight: 30, bar: 45, plates: standard) == 45)
        let chips: [String] = ["45", "2.5"]
        #expect(BarLoad.chips([45, 2.5]) == chips)
    }

    @Test func clunkWeighsThePlateThatMoves() {
        #expect(BarLoad.heaviestChange(from: [45, 45], to: [45, 45, 2.5]) == 2.5)
        #expect(BarLoad.heaviestChange(from: [45, 45, 2.5], to: [45, 45, 5]) == 5)
        #expect(BarLoad.heaviestChange(from: [45], to: [45, 45]) == 45)
        #expect(BarLoad.heaviestChange(from: [45], to: [45]) == nil)
    }
}

/// The dumbbell selector's words and starting size. Weights are per hand;
/// the pair total is only ever a label.
@MainActor
@Suite("Load sheet: dumbbells")
struct DumbbellSelectorTests {
    @Test func readoutForAPairOneBellAndOneSide() {
        #expect(DumbbellSelector.title(weight: 55, hands: 2, unilateral: false) == "55 lb each hand")
        #expect(DumbbellSelector.detail(weight: 55, hands: 2, unilateral: false) == "110 lb total")

        #expect(DumbbellSelector.title(weight: 55, hands: 1, unilateral: false) == "One 55 lb dumbbell")
        #expect(DumbbellSelector.detail(weight: 55, hands: 1, unilateral: false) == nil)

        #expect(DumbbellSelector.title(weight: 55, hands: 1, unilateral: true) == "One 55 lb dumbbell")
        #expect(DumbbellSelector.detail(weight: 55, hands: 1, unilateral: true) == "Each side uses one")

        // Two bells, one leg at a time (split squat).
        #expect(DumbbellSelector.title(weight: 40, hands: 2, unilateral: true) == "40 lb each hand")
        #expect(DumbbellSelector.detail(weight: 40, hands: 2, unilateral: true) == "80 lb total · one side at a time")

        #expect(DumbbellSelector.unit(hands: 2) == "lb each hand")
        #expect(DumbbellSelector.unit(hands: 1) == "lb")
        #expect(DumbbellSelector.spoken(weight: 55, hands: 2) == "55 pounds each hand")
        #expect(DumbbellSelector.spoken(weight: 55, hands: 1) == "one 55 pound dumbbell")
    }

    @Test func opensOnTheNearestSizeYouOwn() {
        // 5 to 50 by 5, no 35s.
        let rack = DumbbellRack(slots: DumbbellRack.line(5, 50, every: 5), missing: [350])
        #expect(rack.pounds == [5, 10, 15, 20, 25, 30, 40, 45, 50])

        // On the rack: itself.
        #expect(DumbbellSelector.start(for: 25, in: rack) == 25)
        #expect(DumbbellSelector.startIndex(for: 25, in: rack) == 4)
        // The missing 35s: a tie between 30 and 40 goes lighter.
        #expect(DumbbellSelector.start(for: 35, in: rack) == 30)
        #expect(DumbbellSelector.startIndex(for: 35, in: rack) == 5)
        // 37 is nearer 40.
        #expect(DumbbellSelector.start(for: 37, in: rack) == 40)
        #expect(DumbbellSelector.startIndex(for: 37, in: rack) == 6)
        // Over the rack: the heaviest; under it: the lightest.
        #expect(DumbbellSelector.startIndex(for: 120, in: rack) == rack.pounds.count - 1)
        #expect(DumbbellSelector.startIndex(for: 0, in: rack) == 0)
    }
}
#endif
