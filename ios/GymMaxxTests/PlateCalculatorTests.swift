#if DEBUG
import CoreGraphics
import Foundation
import Testing
@testable import GymMaxx

/// The touchable plate calculator: plates on and off both sides, the total,
/// "Fewest plates", and the limits (sizes you own, pairs when known, and a
/// sleeve that takes ten).
@Suite("Plate calculator")
struct PlateStackTests {
    private let standard: [Double] = Plates.standard

    @MainActor @Test func previewMatchesWhatCanBeApplied() {
        for text in ["", "0", "95", "1234"] { #expect(PlateLoaderView.acceptsEntry(text)) }
        for text in ["47.5", "47,5", "-55", "12345", "5 5", "45 lb", "１２"] {
            #expect(!PlateLoaderView.acceptsEntry(text))
        }
        #expect(LoadDetailSheet.previewWeight(100, unit: .lb, bar: 45, plates: [2.5]) == 95)
        #expect(LoadDetailSheet.previewWeight(95, unit: .lb, bar: 45, plates: [2.5]) == 95)
        #expect(LoadDetailSheet.previewWeight(100, unit: .lb, bar: 45, plates: [25, 2.5]) == 100)
        #expect(LoadDetailSheet.previewWeight(25, unit: .lb, bar: 45, plates: [2.5]) == 45)
        #expect(LoadDetailSheet.previewWeight(Units.pounds(90.5, .kg), unit: .kg, bar: 10, plates: [25, 20]) == Units.pounds(90, .kg))
        let requested = Units.pounds(25, .kg)
        #expect(LoadDetailSheet.previewWeight(requested, unit: .kg, bar: 20, plates: [10]) == Units.pounds(20, .kg))
        #expect(LoadDetailSheet.previewWeight(requested, unit: .kg, bar: 20, plates: [2.5]) == requested)
    }

    @Test func opensOnThePlateMaths() {
        let stack = PlateStack.fewest(for: 185, bar: 45, owned: standard)
        let expected: [Double] = [45, 25]
        #expect(stack.perSide == expected)
        #expect(stack.perSide == Plates.perSide(185, bar: 45, plates: standard).list)
        let total: Double = 185
        #expect(stack.total == total)
        #expect(stack.weight == 185)
        let shuffled: [Double] = [35, 25, 45]
        #expect(PlateStack.fewest(for: 185, bar: 45, owned: shuffled).perSide == expected)
        let limited = PlateStack.fewest(for: 185, bar: 45, owned: shuffled, pairs: [45: 0, 35: 2])
        #expect(limited.perSide == [35, 35])

        // A weight the plates can't make opens on the closest load under it.
        let odd = PlateStack.fewest(for: 227, bar: 45, owned: standard)
        let oddSide: [Double] = [45, 45]
        #expect(odd.perSide == oddSide)
        #expect(odd.weight == 225)

        // Under the bar: just the bar.
        let light = PlateStack.fewest(for: 30, bar: 45, owned: standard)
        #expect(light.perSide.isEmpty)
        #expect(light.weight == 45)
    }

    @Test func addingSlotsPlatesInByWeight() {
        var stack = PlateStack.fewest(for: 185, bar: 45, owned: standard)
        do { let done: Bool = stack.add(10); #expect(done) }
        let afterTen: [Double] = [45, 25, 10]
        #expect(stack.perSide == afterTen)
        #expect(stack.weight == 205)

        // A heavier plate added later goes inside, as you'd rack it.
        do { let done: Bool = stack.add(45); #expect(done) }
        let afterFortyFive: [Double] = [45, 45, 25, 10]
        #expect(stack.perSide == afterFortyFive)
        #expect(stack.weight == 295)

        var small = PlateStack(bar: 45, owned: standard)
        do { let done: Bool = small.add(2.5); #expect(done) }
        do { let done: Bool = small.add(45); #expect(done) }
        let order: [Double] = [45, 2.5]
        #expect(small.perSide == order)
        #expect(small.weight == 140)
    }

    @Test func removingTakesPlatesOffBothSides() {
        var stack = PlateStack(bar: 45, owned: standard, perSide: [45, 45, 25, 10])
        let inner: Double? = stack.remove(at: 1)
        let fortyFive: Double? = 45
        #expect(inner == fortyFive)
        let afterInner: [Double] = [45, 25, 10]
        #expect(stack.perSide == afterInner)
        #expect(stack.weight == 205)

        let outside: Double? = stack.removeOutside()
        let ten: Double? = 10
        #expect(outside == ten)
        do { let done: Bool = stack.remove(25); #expect(done) }
        do { let done: Bool = stack.remove(35); #expect(!done) }
        let left: [Double] = [45]
        #expect(stack.perSide == left)

        let nothing: Double? = stack.remove(at: 5)
        #expect(nothing == nil)
        _ = stack.removeOutside()
        let empty: Double? = stack.removeOutside()
        #expect(empty == nil)
        #expect(stack.weight == 45)
    }

    @Test func onlyPlatesYouOwnGoOn() {
        let owned: [Double] = [45, 25, 10, 5, 2.5]
        var stack = PlateStack(bar: 45, owned: owned)
        #expect(!stack.canAdd(35))
        do { let done: Bool = stack.add(35); #expect(!done) }
        do { let done: Bool = stack.add(7); #expect(!done) }
        #expect(stack.perSide.isEmpty)

        // Plates you don't own are left off a starting load.
        let start = PlateStack(bar: 45, owned: [45, 25], perSide: [10, 45, 25])
        let kept: [Double] = [45, 25]
        #expect(start.perSide == kept)
    }

    @Test func theSleeveTakesTen() {
        var stack = PlateStack(bar: 45, owned: standard)
        for _ in 0..<PlateStack.maxPerSide {
            do { let done: Bool = stack.add(45); #expect(done) }
        }
        #expect(stack.isFull)
        do { let done: Bool = stack.add(45); #expect(!done) }
        #expect(!stack.canAdd(2.5))
        #expect(stack.perSide.count == 10)
        #expect(stack.weight == 945)

        // A typed weight past the sleeve stops at ten plates.
        let huge = PlateStack.fewest(for: 1500, bar: 45, owned: standard)
        #expect(huge.perSide.count == PlateStack.maxPerSide)
    }

    @Test func pairsYouOwnAreALimitWhenKnown() {
        var stack = PlateStack(bar: 45, owned: standard, pairs: [45: 2])
        do { let done: Bool = stack.add(45); #expect(done) }
        do { let done: Bool = stack.add(45); #expect(done) }
        #expect(!stack.canAdd(45))
        do { let done: Bool = stack.add(45); #expect(!done) }
        do { let done: Bool = stack.add(25); #expect(done) }
        #expect(stack.count(of: 45) == 2)
        let limit: Int? = stack.pairLimit(45)
        let two: Int? = 2
        #expect(limit == two)
        let none: Int? = stack.pairLimit(25)
        #expect(none == nil)
    }

    @Test func fewestPlatesKeepsTheTotal() {
        let built = PlateStack(bar: 45, owned: standard, perSide: [25, 25, 10, 10])
        #expect(built.weight == 185)
        #expect(built.canSimplify)
        let fewest = built.simplified()
        let expected: [Double] = [45, 25]
        #expect(fewest.perSide == expected)
        #expect(fewest.weight == 185)
        #expect(!fewest.canSimplify)

        // Just the bar has nothing to simplify.
        #expect(!PlateStack(bar: 45, owned: standard).canSimplify)
    }

    @Test func wordsForVoiceOver() {
        #expect(PlateStack.addLabel(25) == "Add 25 per side")
        #expect(PlateStack.removeLabel(2.5) == "Remove 2.5 per side")
        let stack = PlateStack.fewest(for: 225, bar: 45, owned: standard)
        #expect(stack.spoken(unit: .lb) == "225 pounds, bar 45 + 90 a side")
        #expect(PlateStack(bar: 45, owned: standard).spoken(unit: .lb) == "45 pounds, just the bar")
        #expect(LoadUnit.symbol(.lb) == "lb")
        #expect(LoadUnit.symbol(.kg) == "kg")
        #expect(LoadUnit.spoken(.lb) == "pounds")
        #expect(LoadUnit.spoken(.kg, plural: false) == "kilogram")
    }
}

/// The dumbbell rack's feel: detents capped at about 20 a second, weights
/// that grow with the bell, and the pull past either end.
@Suite("Rack feel")
struct RackFeelTests {
    @Test func detentsNeverPassTwentyASecond() {
        var gate = DetentGate()
        // A fast flick: a size every millisecond for a second.
        var fired = 0
        for i in 0..<1000 {
            let now: TimeInterval = Double(i) * 0.001
            if gate.allow(at: now) { fired += 1 }
        }
        #expect(fired <= 20)
        #expect(fired >= 19)

        // Slow steps all get through.
        var slow = DetentGate()
        do { let done: Bool = slow.allow(at: 0); #expect(done) }
        do { let done: Bool = slow.allow(at: 0.01); #expect(!done) }
        do { let done: Bool = slow.allow(at: 0.2); #expect(done) }
        do { let done: Bool = slow.allow(at: 0.4); #expect(done) }
    }

    @Test func heavierBellsFeelHeavier() {
        let light: Double = RackFeel.detent(for: 10)
        let heavy: Double = RackFeel.detent(for: 90)
        #expect(light < heavy)
        #expect(RackFeel.thunk(for: 10) < RackFeel.thunk(for: 90))
        var lastDetent: Double = 0
        var lastThunk: Double = 0
        for bell in stride(from: 5, through: 120, by: 5) {
            let d: Double = RackFeel.detent(for: bell)
            let t: Double = RackFeel.thunk(for: bell)
            #expect(d >= lastDetent)
            #expect(t >= lastThunk)
            lastDetent = d
            lastThunk = t
        }
    }

    @Test func overscrollPastEitherEnd() {
        // 10 sizes of 96 pt in a 376 pt row with 140 pt margins.
        let over = { (offset: Double) -> Double in
            RackFeel.overscroll(offset: offset, content: 960, container: 376, leading: 140, trailing: 140)
        }
        let twenty: Double = 20
        let ten: Double = 10
        let zero: Double = 0
        #expect(over(-160) == twenty)
        #expect(over(-140) == zero)
        #expect(over(300) == zero)
        #expect(over(724) == zero)
        #expect(over(734) == ten)

        // A rack shorter than the row: both ends are the same place.
        let short: Double = RackFeel.overscroll(offset: -130, content: 96, container: 376, leading: 140, trailing: 140)
        #expect(short == ten)
    }
}

/// Taps on the bar render find the plate drawn under the finger.
@MainActor
@Suite("Plate calculator: touch")
struct BarTouchTests {
    private let size = CGSize(width: 320, height: 320 / EquipmentGeometry.Bar.aspect)

    /// The point a fraction `t` along the sleeve axis.
    private func along(_ t: CGFloat) -> CGPoint {
        let s: CGPoint = EquipmentGeometry.Bar.axisStart
        let e: CGPoint = EquipmentGeometry.Bar.axisEnd
        let x: CGFloat = (s.x + (e.x - s.x) * t) * size.width
        let y: CGFloat = (s.y + (e.y - s.y) * t) * size.height
        return CGPoint(x: x, y: y)
    }

    @Test func tapsLandOnThePlateDrawnThere() {
        let side: [Double] = [45, 45, 10]
        let first: Int? = BarTouch.plate(at: along(0.02), in: size, perSide: side)
        let second: Int? = BarTouch.plate(at: along(0.2), in: size, perSide: side)
        let outside: Int? = BarTouch.plate(at: along(1), in: size, perSide: side)
        let zero: Int? = 0
        let one: Int? = 1
        let two: Int? = 2
        #expect(first == zero)
        #expect(second == one)
        // Past the collar: the outside plate.
        #expect(outside == two)
    }

    @Test func nothingToTakeOff() {
        let empty: Int? = BarTouch.plate(at: along(0.2), in: size, perSide: [])
        #expect(empty == nil)
        // Well left of the shoulder, on the shaft.
        let shaft: Int? = BarTouch.plate(at: CGPoint(x: 0, y: size.height / 2), in: size, perSide: [45])
        #expect(shaft == nil)
    }

    @Test func trayPlatesAreAtLeastATapTarget() {
        for plate in Plates.standard {
            #expect(PlateLoaderView.disc(plate) >= 44)
        }
        let biggest: CGFloat = 52
        #expect(PlateLoaderView.disc(45) == biggest)
    }

    /// The weight passed is the stored one, whole pounds, as everywhere
    /// since kilograms (9 Dec 2026): 20 kg is stored as 44 lb.
    @Test func dumbbellWordsFollowTheRackUnit() {
        let twentyKilos = Units.pounds(20, .kg)
        #expect(DumbbellSelector.title(weight: twentyKilos, hands: 2, unilateral: false, unit: .kg) == "20 kg each hand")
        #expect(DumbbellSelector.unit(hands: 1, unit: .kg) == "kg")
        #expect(DumbbellSelector.detail(weight: twentyKilos, hands: 2, unilateral: false, unit: .kg) == "40 kg total")
        #expect(DumbbellSelector.spoken(weight: twentyKilos, hands: 1, unit: .kg) == "one 20 kilogram dumbbell")
        // Pounds read as they always did.
        #expect(DumbbellSelector.title(weight: 55, hands: 2, unilateral: false, unit: .lb) == "55 lb each hand")
        #expect(DumbbellSelector.detail(weight: 55, hands: 2, unilateral: false, unit: .lb) == "110 lb total")
        #expect(BarLoad.readout(weight: 100, bar: 20, plates: [20, 10], unit: .kg) == "100 kg · bar 20 + 40 a side")
    }
}
#endif
