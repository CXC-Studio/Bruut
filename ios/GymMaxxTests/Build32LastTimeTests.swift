#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 32: a planned lift's row keeps how today's weight stands against the
/// last time the lift was done, and last time's weight, not only the
/// difference when it went up.
@MainActor
@Suite("Build 32 rows against last time")
struct Build32LastTimeTests {
    @Test func aHeavierWeightThanLastTimeIsUp() {
        #expect(HomeLiftChange.of(today: 165, before: 160, plain: true) == .up)
    }

    @Test func theSameWeightAsLastTimeIsSame() {
        #expect(HomeLiftChange.of(today: 95, before: 95, plain: true) == .same)
    }

    @Test func aLighterWeightThanLastTimeIsDown() {
        #expect(HomeLiftChange.of(today: 150, before: 160, plain: true) == .down)
    }

    @Test func aLiftWithNoEarlierSetsIsFirst() {
        #expect(HomeLiftChange.of(today: 165, before: nil, plain: true) == .first)
        #expect(HomeLiftChange.of(today: 0, before: nil, plain: false) == .first)
    }

    @Test func assistedAndBodyweightLiftsAreNotCompared() {
        #expect(HomeLiftChange.of(today: 40, before: 50, plain: false) == .none)
        #expect(HomeLiftChange.of(today: 50, before: 40, plain: false) == .none)
    }

    @Test func aDayWithNoWeightIsNotCompared() {
        #expect(HomeLiftChange.of(today: 0, before: 160, plain: true) == .none)
        #expect(HomeLiftChange.of(today: 165, before: 0, plain: true) == .none)
    }

    @Test func aNewRowHasNothingToCompare() {
        let row = HomeLiftLine(id: 0, name: "Bench Press", icon: "bench", detail: "3 × 5", value: "165", unit: "lb")
        #expect(row.change == .none)
        #expect(row.last == nil)
        #expect(row.up == nil)
    }
}
#endif
