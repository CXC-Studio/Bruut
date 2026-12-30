#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 32: a planned lift's row keeps how today's top set stands against the
/// last time the lift was done, and last time's best set, not only the
/// difference when it went up.
@MainActor
@Suite("Build 32 rows against last time")
struct Build32LastTimeTests {
    private func set(_ weight: Int, _ reps: Int = 5) -> HomeTopSet { HomeTopSet(weight: weight, reps: reps) }

    @Test func aHeavierWeightThanLastTimeIsUp() {
        #expect(HomeLiftChange.of(today: set(165), before: set(160), plain: true) == .up)
        // Whatever the reps did.
        #expect(HomeLiftChange.of(today: set(165, 5), before: set(160, 8), plain: true) == .up)
    }

    @Test func theSameWeightAndRepsAsLastTimeIsSame() {
        #expect(HomeLiftChange.of(today: set(95), before: set(95), plain: true) == .same)
    }

    @Test func aLighterWeightThanLastTimeIsDown() {
        #expect(HomeLiftChange.of(today: set(150, 12), before: set(160, 5), plain: true) == .down)
    }

    @Test func aLiftWithNoEarlierSetsIsFirst() {
        #expect(HomeLiftChange.of(today: set(165), before: nil, plain: true) == .first)
        // Body weight has no first time to say: it has no weight to compare
        // the next time either.
        #expect(HomeLiftChange.of(today: set(0), before: nil, plain: false) == .none)
    }

    @Test func assistedAndBodyweightLiftsAreNotCompared() {
        #expect(HomeLiftChange.of(today: set(40), before: set(50), plain: false) == .none)
        #expect(HomeLiftChange.of(today: set(50), before: set(40), plain: false) == .none)
    }

    @Test func aDayWithNoWeightIsNotCompared() {
        #expect(HomeLiftChange.of(today: set(0), before: set(160), plain: true) == .none)
        #expect(HomeLiftChange.of(today: set(165), before: set(0), plain: true) == .none)
    }

    @Test func aNewRowHasNothingToCompare() {
        let row = HomeLiftLine(id: 0, name: "Bench Press", icon: "bench", detail: "3 × 5", value: "165", unit: "lb")
        #expect(row.change == .none)
        #expect(row.last == nil && row.lastReps == nil)
        #expect(row.up == nil)
    }
}
#endif
