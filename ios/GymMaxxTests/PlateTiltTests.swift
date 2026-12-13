#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The gold plate in the hand (TiltPlate): its lean from gravity and the
/// shake that spins it. Numbers only, no sensor.
@MainActor
@Suite("Gold plate tilt")
struct PlateTiltTests {
    private let upright = SIMD3<Double>(0, -0.8, -0.6)
    private let tick = 1.0 / 60

    /// Feeds `g` for `seconds` at 60 Hz and returns the last lean.
    private func hold(_ tracker: inout PlateLeanTracker, _ g: SIMD3<Double>, _ seconds: Double) -> PlateLean {
        var lean = PlateLean.rest
        for _ in 0..<Int((seconds * 60).rounded()) {
            lean = tracker.update(gravity: g, dt: tick)
        }
        return lean
    }

    // MARK: Lean

    @Test func theFirstPoseIsFaceOn() {
        var tracker = PlateLeanTracker()
        let first = tracker.update(gravity: upright, dt: 0)
        #expect(first == PlateLean.rest)
        let still = hold(&tracker, upright, 1)
        #expect(still == PlateLean.rest)
    }

    @Test func aSmallTurnLeansAFewDegreesTheSameWay() {
        var tracker = PlateLeanTracker()
        _ = tracker.update(gravity: upright, dt: 0)
        // Rolled a little to the right: gravity gains 0.1 g on x.
        let rolled = SIMD3<Double>(0.1, -0.79, -0.6)
        let lean = hold(&tracker, rolled, 0.3)
        #expect(lean.yaw > 1.5)
        #expect(lean.yaw < PlateLean.maxDegrees)
        #expect(abs(lean.pitch) < 0.5)
    }

    @Test func tippingTheTopAwayTipsThePlate() {
        var tracker = PlateLeanTracker()
        _ = tracker.update(gravity: upright, dt: 0)
        let tipped = SIMD3<Double>(0, -0.75, -0.5)
        let lean = hold(&tracker, tipped, 0.3)
        #expect(lean.pitch < -1)
        #expect(abs(lean.yaw) < 0.5)
    }

    @Test func aBigTurnStopsAtTheMostItLeans() {
        var tracker = PlateLeanTracker()
        _ = tracker.update(gravity: upright, dt: 0)
        let lean = hold(&tracker, SIMD3<Double>(0.9, -0.3, -0.3), 0.4)
        #expect(lean.yaw == PlateLean.maxDegrees)
        #expect(PlateLean.maxDegrees <= 8)
        let clamped = PlateLean(yaw: -40, pitch: 40)
        #expect(clamped.yaw == -PlateLean.maxDegrees)
        #expect(clamped.pitch == PlateLean.maxDegrees)
    }

    @Test func aNewGripComesBackFaceOn() {
        var tracker = PlateLeanTracker()
        _ = tracker.update(gravity: upright, dt: 0)
        let grip = SIMD3<Double>(0.15, -0.78, -0.6)
        let soon = hold(&tracker, grip, 0.3)
        let later = hold(&tracker, grip, 20)
        #expect(abs(soon.yaw) > 2)
        #expect(abs(later.yaw) < 0.3)
    }

    @Test func junkReadingsAreIgnored() {
        var tracker = PlateLeanTracker()
        _ = tracker.update(gravity: upright, dt: 0)
        let lean = tracker.update(gravity: SIMD3<Double>(.nan, 0, 0), dt: tick)
        #expect(lean == PlateLean.rest)
        let odd = PlateLean(yaw: .infinity, pitch: .nan)
        #expect(odd == PlateLean.rest)
    }

    @Test func theLightSlidesAgainstTheLean() {
        let left = PlateLean(yaw: -PlateLean.maxDegrees, pitch: 0).highlight
        let right = PlateLean(yaw: PlateLean.maxDegrees, pitch: 0).highlight
        let rest = PlateLean.rest.highlight
        #expect(left.x > rest.x)
        #expect(right.x < rest.x)
        // Always somewhere on the plate.
        for spot in [left, right, rest] {
            #expect(spot.x > 0)
            #expect(spot.x < 1)
            #expect(spot.y > 0)
            #expect(spot.y < 1)
        }
    }

    // MARK: Shake

    @Test func oneJoltIsNotAShake() {
        var shake = ShakeDetector()
        let a = shake.add(2.0, at: 0)
        let b = shake.add(0.1, at: 0.05)
        let c = shake.add(0.1, at: 1.0)
        #expect(!a)
        #expect(!b)
        #expect(!c)
    }

    @Test func twoQuickJoltsSpinItOnce() {
        var shake = ShakeDetector()
        let first = shake.add(1.8, at: 0)
        // Still over the threshold on the next reading: the same jolt.
        let same = shake.add(1.9, at: 0.02)
        _ = shake.add(0.2, at: 0.15)
        let second = shake.add(1.7, at: 0.3)
        #expect(!first)
        #expect(!same)
        #expect(second)
    }

    @Test func itRestsAfterASpin() {
        var shake = ShakeDetector()
        _ = shake.add(1.8, at: 0)
        _ = shake.add(0.2, at: 0.1)
        let spun = shake.add(1.8, at: 0.2)
        _ = shake.add(0.2, at: 0.3)
        let tooSoonA = shake.add(1.8, at: 0.4)
        _ = shake.add(0.2, at: 0.5)
        let tooSoonB = shake.add(1.8, at: 0.6)
        #expect(spun)
        #expect(!tooSoonA)
        #expect(!tooSoonB)
        // After the rest, a new shake spins it again.
        _ = shake.add(0.2, at: 2.0)
        _ = shake.add(1.8, at: 2.1)
        _ = shake.add(0.2, at: 2.2)
        let again = shake.add(1.8, at: 2.3)
        #expect(again)
    }

    @Test func joltsFarApartAreNotAShake() {
        var shake = ShakeDetector()
        _ = shake.add(1.8, at: 0)
        _ = shake.add(0.2, at: 0.1)
        let late = shake.add(1.8, at: 1.0)
        #expect(!late)
    }

    @Test func walkingIsNotAShake() {
        var shake = ShakeDetector()
        var fired = false
        // Footsteps: about 0.4 g twice a second for ten seconds.
        for i in 0..<600 {
            let t = Double(i) / 60
            let m = 0.4 * abs(sin(t * .pi * 2))
            if shake.add(m, at: t) { fired = true }
        }
        #expect(!fired)
    }
}
#endif
