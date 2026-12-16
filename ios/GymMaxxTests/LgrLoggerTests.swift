#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The logger's new rules that don't need a screen: the rest's Up pattern
/// and Plate haptics (motion spec S2, S8), the dock's Next line words, and
/// the header bar's plate positions, the weight-up roll's three claims,
/// and the Done page's pen and Next chip words.
@MainActor
@Suite("Logger rules")
struct LgrLoggerTests {
    @Test func upCountsDownHarderEachSecondThenKnocksTwice() throws {
        let three = Feel.Haptic.up3.events
        let two = Feel.Haptic.up2.events
        let one = Feel.Haptic.up1.events
        #expect(three.count == 1 && two.count == 1 && one.count == 1)
        #expect(three[0].intensity < two[0].intensity)
        #expect(two[0].intensity < one[0].intensity)
        #expect([three, two, one].allSatisfy { $0[0].sharpness == 0.80 })
        let knocks = Feel.Haptic.knocks.events
        #expect(knocks.count == 2)
        #expect(knocks[0].ms == 0 && knocks[1].ms == 110)
        #expect(knocks[0].intensity == 0.95 && knocks[1].intensity == 0.60)
    }

    @Test func gymModeLiftsTheKnocksButNeverPastFull() throws {
        let now = Date()
        let list = try #require(Feel.events(.knocks, ownTap: true, gym: true, celebrations: true, lowPower: false,
                                            now: now, last: nil))
        #expect(list[0].intensity == 1)
        #expect(abs(list[1].intensity - 0.72) < 0.0001)
    }

    @Test func platesPlayHeaviestFirstSeventyMillisecondsApart() {
        let list = Feel.plateEvents([45, 25, 10, 2.5], kilograms: false, gym: false, lowPower: false)
        #expect(list.map { $0.ms } == [0, 70, 140, 210])
        #expect(list.map { $0.intensity } == [1.00, 0.70, 0.50, 0.30])
        #expect(list.map { $0.sharpness } == [0.20, 0.30, 0.45, 0.60])
    }

    @Test func kilogramPlatesUseTheirOwnSteps() {
        #expect(Feel.plateFeel(20, kilograms: true).intensity == 1.00)
        #expect(Feel.plateFeel(15, kilograms: true).intensity == 0.85)
        #expect(Feel.plateFeel(10, kilograms: true).intensity == 0.70)
        #expect(Feel.plateFeel(5, kilograms: true).intensity == 0.50)
        #expect(Feel.plateFeel(2.5, kilograms: true).intensity == 0.38)
        #expect(Feel.plateFeel(1.25, kilograms: true).intensity == 0.30)
    }

    @Test func lowPowerPlaysOnlyTheHeaviestPlate() {
        let list = Feel.plateEvents([10, 45, 5], kilograms: false, gym: false, lowPower: true)
        #expect(list.count == 1)
        #expect(list[0].ms == 0 && list[0].intensity == 1.00)
        #expect(Feel.plateEvents([], kilograms: true, gym: true, lowPower: true).isEmpty)
    }

    @Test func nextLineSaysFirstUpThenNextThenUpNowThenAllIn() {
        #expect(LgrNextLine.kind(setsDone: 0, warmupsDone: false, upNow: false, hasNext: true) == .first)
        #expect(LgrNextLine.kind(setsDone: 0, warmupsDone: true, upNow: false, hasNext: true) == .next)
        #expect(LgrNextLine.kind(setsDone: 3, warmupsDone: false, upNow: false, hasNext: true) == .next)
        #expect(LgrNextLine.kind(setsDone: 3, warmupsDone: false, upNow: true, hasNext: true) == .upNow)
        #expect(LgrNextLine.kind(setsDone: 3, warmupsDone: false, upNow: true, hasNext: false) == .allIn)
    }

    @Test func barPlatesAlternateSidesFromTheCollarsOut() {
        let bar = LgrBarGeometry(total: 6)
        #expect(bar.slots == 6)
        // Set 1 left of the left collar, set 2 right of the right one.
        #expect(bar.plateX(0) < bar.leftCollar)
        #expect(bar.plateX(1) > bar.rightCollar)
        // Set 3 further out on the left, set 4 further out on the right.
        #expect(bar.plateX(2) < bar.plateX(0))
        #expect(bar.plateX(3) > bar.plateX(1))
        // Every plate sits inside the drawing.
        #expect((0..<6).allSatisfy { bar.plateX($0) >= 0 && bar.plateX($0) + bar.plateWidth <= bar.width })
    }

    @Test func barKeepsTwoSlotsAndCapsAtSixty() {
        #expect(LgrBarGeometry(total: 0).slots == 2)
        #expect(LgrBarGeometry(total: 200).slots == 60)
        let wide = LgrBarGeometry(total: 60)
        #expect((0..<60).allSatisfy { wide.plateX($0) >= 0 && wide.plateX($0) + wide.plateWidth <= wide.width })
    }

    @Test func theFinishedResultStaysAnHour() {
        #expect(WorkoutActivityTiming.finishedLingers == 3600)
    }

    @Test func theWeightRollsForThreeLiftsOncePerWorkout() {
        let workout = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(LgrWeightUp.claim("bench", workout: workout) == 0)
        #expect(LgrWeightUp.claim("bench", workout: workout) == nil)
        #expect(LgrWeightUp.claim("row", workout: workout) == 1)
        #expect(LgrWeightUp.claim("squat", workout: workout) == 2)
        #expect(LgrWeightUp.claim("press", workout: workout) == nil)
        let next = Date(timeIntervalSince1970: 1_800_090_000)
        #expect(LgrWeightUp.claim("bench", workout: next) == 0)
    }

    @Test func thePenWritesOnlyWhenTheWeightGoesUp() {
        #expect(DoneView.raised("230", "235"))
        #expect(DoneView.raised("1,000", "1,005"))
        #expect(!DoneView.raised("235", "235"))
        #expect(!DoneView.raised("235", "230"))
        #expect(!DoneView.raised("+25", "+30"))
        #expect(!DoneView.raised("Body", "235"))
    }

    @Test func theNextChipKeepsOnlyTheReps() {
        #expect(DoneView.repsTail("3 × 5") == " × 5")
        #expect(DoneView.repsTail("3 × 8–12") == " × 8–12")
        #expect(DoneView.repsTail("3 sets") == "")
    }
}
#endif
