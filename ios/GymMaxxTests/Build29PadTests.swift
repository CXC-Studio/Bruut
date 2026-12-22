#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 29, part 2: the one set pad (decimals, steps, where Next goes),
/// the rest bar's words, the pad's plates line and the set table's even
/// columns.
@MainActor
@Suite("Build 29: set pad, rest and the set table")
struct Build29PadTests {
    typealias Spot = SetPadRules.Spot

    // MARK: Decimals and steps

    @Test func theDotShowsOnlyForAWeightInKilograms() {
        #expect(SetPadRules.decimal(weight: true, unit: .kg))
        #expect(!SetPadRules.decimal(weight: true, unit: .lb))
        #expect(!SetPadRules.decimal(weight: false, unit: .kg))
        #expect(!SetPadRules.decimal(weight: false, unit: .lb))
    }

    @Test func stepsFollowTheKit() {
        // A pair of the smallest plates: 2 × 2.5 lb, 2 × 1.25 kg.
        #expect(SetPadRules.barStep(smallestPlate: 2.5) == 5)
        #expect(SetPadRules.barStep(smallestPlate: 1.25) == 2.5)
        #expect(SetPadRules.bodyWeightStep == 0.2)
    }

    // MARK: Next, inside a set

    @Test func nextWalksWeightThenReps() {
        #expect(SetPadRules.next(after: .weight, oneSide: false, hasWeight: true) == .reps)
        #expect(SetPadRules.next(after: .reps, oneSide: false, hasWeight: true) == nil)
        #expect(SetPadRules.next(after: .reps, oneSide: true, hasWeight: true) == .repsRight)
        #expect(SetPadRules.next(after: .repsRight, oneSide: true, hasWeight: true) == nil)
    }

    @Test func padFieldsMapBackToTheSessionsFields() {
        #expect(WorkoutSession.Field(padID: "weight") == .weight)
        #expect(WorkoutSession.Field(padID: "reps") == .reps)
        #expect(WorkoutSession.Field(padID: "repsRight") == .repsRight)
        #expect(WorkoutSession.Field(padID: "time") == nil)
    }

    // MARK: The next open set (build 30: Next logs, so the pad no longer
    // walks here; the rule is kept with its tests)

    @Test func nextGoesToTheLiftsNextOpenSet() {
        let done = [[true, false, false], [false, false]]
        #expect(SetPadRules.nextSpot(done: done, from: Spot(lift: 0, set: 0), partner: nil) == Spot(lift: 0, set: 1))
        // A set ticked further down is passed over.
        let skips = [[false, true, false]]
        #expect(SetPadRules.nextSpot(done: skips, from: Spot(lift: 0, set: 0), partner: nil) == Spot(lift: 0, set: 2))
    }

    @Test func nextGoesToTheNextLiftThenBackAround() {
        let done = [[false, false], [true, true, true], [true, false]]
        // Lift 1 is all done: the lift after it, then round to the first.
        #expect(SetPadRules.nextSpot(done: done, from: Spot(lift: 1, set: 2), partner: nil) == Spot(lift: 2, set: 1))
        let last = [[false, true], [true, true]]
        #expect(SetPadRules.nextSpot(done: last, from: Spot(lift: 1, set: 1), partner: nil) == Spot(lift: 0, set: 0))
    }

    @Test func nextIsNilWhenEverythingIsTicked() {
        let done = [[true, true], [true]]
        #expect(SetPadRules.nextSpot(done: done, from: Spot(lift: 1, set: 0), partner: nil) == nil)
    }

    @Test func aSupersetAlternates() {
        // A1 is lift 0, A2 lift 1. A1 set 1 → A2 set 1 → A1 set 2.
        let done = [[false, false, false], [false, false, false]]
        #expect(SetPadRules.nextSpot(done: done, from: Spot(lift: 0, set: 0), partner: (index: 1, isFirst: true))
                == Spot(lift: 1, set: 0))
        #expect(SetPadRules.nextSpot(done: done, from: Spot(lift: 1, set: 0), partner: (index: 0, isFirst: false))
                == Spot(lift: 0, set: 1))
        // A2's matching set already ticked: A1's own next set.
        let a2Ahead = [[false, false], [true, false]]
        #expect(SetPadRules.nextSpot(done: a2Ahead, from: Spot(lift: 0, set: 0), partner: (index: 1, isFirst: true))
                == Spot(lift: 0, set: 1))
        // A1 has no set n + 1 open: A2's own next, then A1's first open.
        let a1Out = [[true, true], [true, false]]
        #expect(SetPadRules.nextSpot(done: a1Out, from: Spot(lift: 1, set: 0), partner: (index: 0, isFirst: false))
                == Spot(lift: 1, set: 1))
    }

    // MARK: Rest words

    @Test func restFacesSayGoWithTheSetsOwnNumber() {
        #expect(RestFaces.go(set: 1) == "Go: set 2")
        let pill = RestFaces.pill(set: 2)
        #expect(pill.top == "Go")
        #expect(pill.bottom == "set 3")
    }

    @Test func restLeftDrainsFromFullToEmpty() {
        let now = Date(timeIntervalSince1970: 1_000)
        #expect(RestFaces.left(end: now.addingTimeInterval(150), total: 150, now: now) == 1)
        #expect(RestFaces.left(end: now.addingTimeInterval(75), total: 150, now: now) == 0.5)
        #expect(RestFaces.left(end: now.addingTimeInterval(-5), total: 150, now: now) == 0)
        // A zero total never divides by zero.
        #expect(RestFaces.left(end: now.addingTimeInterval(10), total: 0, now: now) == 1)
    }

    // MARK: The pad's plates line

    @Test func thePlatesLineSaysWhatGoesOnEachSide() {
        let bench = PlateLoad(target: 230, bar: 45, plates: Plates.standard)
        #expect(bench.perSide == [45, 45, 2.5])
        #expect(PadLoadLine.chip(bench) == "45 + 45 + 2.5")
        #expect(PadLoadLine.words(bench) == "45 + 45 + 2.5 a side")
        let more = PlateLoad(target: 235, bar: 45, plates: Plates.standard)
        #expect(more.perSide == [45, 45, 5])
        let light = PlateLoad(target: 95, bar: 45, plates: Plates.standard)
        #expect(light.perSide == [25])
        let bare = PlateLoad(target: 45, bar: 45, plates: Plates.standard)
        #expect(PadLoadLine.chip(bare) == "Bar only")
        let under = PlateLoad(target: 30, bar: 45, plates: Plates.standard)
        #expect(PadLoadLine.chip(under) == "Under the bar")
        #expect(PadLoadLine.words(under) == "Less than the bar")
    }

    @Test func kilosLoadTheSameWeightBothSides() {
        let kilos = PlateLoad(target: 102.5, bar: 20, plates: KiloKit.plates)
        #expect(kilos.exact)
        #expect(abs(kilos.perSide.reduce(0, +) - 41.25) < 0.001)
        #expect(kilos.perSide.contains(1.25))
    }

    @Test func anInexactLoadSaysWhatItLoadsAs() {
        // No 2.5s: 230 can only be made as 225 or 235.
        let short = PlateLoad(target: 230, bar: 45, plates: [45, 25, 10, 5])
        #expect(!short.exact)
        #expect(PadLoadLine.words(short).contains("· loads as "))
    }

    // MARK: The set table

    @Test func everyFlexibleColumnIsTheSameWidth() {
        for (hasWeight, oneSide) in [(true, false), (true, true), (false, false), (false, true)] {
            for width in [320.0, 375.0, 402.0, 440.0] as [CGFloat] {
                let c = SetGrid.centres(width: width, hasWeight: hasWeight, oneSide: oneSide)
                let flex = SetGrid.flexColumns(hasWeight: hasWeight, oneSide: oneSide)
                #expect(c.count == 3 + flex)
                // SET and PREVIOUS keep their fixed widths.
                #expect(c[0] == SetGrid.inset + SetGrid.badge / 2)
                #expect(c[1] == SetGrid.inset + SetGrid.badge + SetGrid.previous / 2)
                // The tick ends the row in one place on every lift.
                #expect(abs(c.last! + SetGrid.tick / 2 - (width - SetGrid.inset)) < 0.001)
                // The rest share what's left evenly: equal steps between
                // centres, and the last of them ends where the tick starts.
                let shared = Array(c.dropFirst(2).dropLast())
                let steps = zip(shared, shared.dropFirst()).map { $1 - $0 }
                for s in steps { #expect(abs(s - steps[0]) < 0.001) }
                let each = (width - 2 * SetGrid.inset - SetGrid.badge - SetGrid.previous - SetGrid.tick) / CGFloat(flex)
                #expect(abs(shared.last! + each / 2 - (width - SetGrid.inset - SetGrid.tick)) < 0.001)
            }
        }
    }

    @Test func setStaysNarrowAndPreviousFitsItsWidestValue() {
        #expect(SetGrid.badge >= 28 && SetGrid.badge <= 32)
        // "1,000 × 12" in 15 pt tabular figures is about 84 pt wide.
        #expect(SetGrid.previous >= 84)
        #expect(SetGrid.flexColumns(hasWeight: true, oneSide: false) == 2)
        #expect(SetGrid.flexColumns(hasWeight: false, oneSide: false) == 1)
        #expect(SetGrid.flexColumns(hasWeight: true, oneSide: true) == 3)
    }
}
#endif
