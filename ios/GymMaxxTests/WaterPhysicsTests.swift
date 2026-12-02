#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The water bottle's simulation: the numbers only, no drawing.
@MainActor
@Suite("Water bottle physics")
struct WaterPhysicsTests {
    /// Steps `sim` for `seconds` at the fixed rate, calling `each` after
    /// every step.
    private func run(_ sim: inout WaterPhysics, _ seconds: Double, _ each: (WaterPhysics) -> Void = { _ in }) {
        let steps = Int((seconds / WaterPhysics.K.dt).rounded())
        for _ in 0..<steps {
            sim.step(WaterPhysics.K.dt)
            each(sim)
        }
    }

    /// The largest surface displacement across the bottle.
    private func roughness(_ sim: WaterPhysics) -> Double {
        stride(from: -1.0, through: 1.0, by: 0.05).map { abs(sim.surface(at: $0)) }.max() ?? 0
    }

    @Test func levelReachesTheTargetWithoutOvershooting() {
        var sim = WaterPhysics(level: 0.40)
        sim.setTarget(0.52)
        sim.splash()
        var highest = 0.0
        run(&sim, 3) { highest = max(highest, $0.level) }
        #expect(abs(sim.level - 0.52) < 0.001)
        // Water, not a spring: at most a hair past the new level.
        #expect(highest - 0.52 < 0.005)
    }

    @Test func fallingLevelDoesNotUndershoot() {
        var sim = WaterPhysics(level: 0.80)
        sim.setTarget(0.30)
        sim.splash()
        var lowest = 1.0
        run(&sim, 3) { lowest = min(lowest, $0.level) }
        #expect(abs(sim.level - 0.30) < 0.001)
        #expect(0.30 - lowest < 0.01)
    }

    @Test func repeatedTapsConvergeOnTheLastTarget() {
        var sim = WaterPhysics(level: 0.10)
        var target = 0.10
        // Five quick adds, 150 ms apart, each before the last has landed.
        for _ in 0..<5 {
            target += 0.12
            sim.setTarget(target)
            sim.splash()
            var rising = true
            run(&sim, 0.15) { if $0.levelVelocity < -0.001 { rising = false } }
            // Catching up never turns back down mid-run.
            #expect(rising)
        }
        run(&sim, 3)
        #expect(abs(sim.level - target) < 0.001)
    }

    @Test func targetIsClampedToTheBottle() {
        var sim = WaterPhysics(level: 0.5)
        sim.setTarget(1.6)
        #expect(sim.target == 1)
        sim.setTarget(-0.3)
        #expect(sim.target == 0)
        #expect(WaterPhysics(level: 2).level == 1)
    }

    @Test func tiltIsClampedSoWaterStaysInside() {
        var sim = WaterPhysics(level: 0.5)
        // The phone on its side asks for 90 degrees.
        sim.setTiltTarget(.pi / 2)
        #expect(sim.tiltTarget <= WaterPhysics.K.maxTilt)
        var steepest = 0.0
        run(&sim, 4) { steepest = max(steepest, abs($0.tilt)) }
        #expect(steepest <= WaterPhysics.K.maxTilt + 1e-9)

        // Near empty the lean is limited further, by the depth left.
        var low = WaterPhysics(level: 0.05)
        low.setTiltTarget(-.pi / 2)
        run(&low, 4)
        #expect(abs(low.tilt) <= low.tiltLimit + 0.003)
        #expect(low.tiltLimit < WaterPhysics.K.maxTilt)
    }

    @Test func gravityMapsToASurfaceAngle() {
        // Upright: level. Right side down (gravity toward +x): right side up.
        #expect(WaterPhysics.surfaceAngle(gravityX: 0, gravityY: -1) == 0)
        #expect(WaterPhysics.surfaceAngle(gravityX: 0.5, gravityY: -0.85) > 0)
        #expect(WaterPhysics.surfaceAngle(gravityX: -0.5, gravityY: -0.85) < 0)
        // Flat on a table: no meaningful angle.
        #expect(WaterPhysics.surfaceAngle(gravityX: 0.05, gravityY: 0.02) == 0)
    }

    @Test func ripplesDieDownAndTheWaterComesToRest() {
        var sim = WaterPhysics(level: 0.4)
        sim.setTarget(0.52)
        sim.splash()
        sim.celebrate()
        sim.setTiltTarget(0.3)
        run(&sim, 0.3)
        #expect(!sim.isAtRest)
        #expect(roughness(sim) > 0.005)
        // Visible motion is gone in about two seconds...
        run(&sim, 2.2)
        #expect(roughness(sim) < 0.01)
        // ...and everything is still, bubbles and drops included, well
        // inside five.
        var restedAt: Double?
        var t = 2.5
        while t < 6, restedAt == nil {
            sim.step(WaterPhysics.K.dt)
            t += WaterPhysics.K.dt
            if sim.isAtRest { restedAt = t }
        }
        #expect(restedAt != nil)
        #expect(sim.bubbles.isEmpty)
        #expect(sim.drops.isEmpty)
        #expect(sim.packets.isEmpty)
    }

    @Test func ripplesStayWithinTheBound() {
        var sim = WaterPhysics(level: 0.5)
        // Hammer it: ten adds and a tilt flip at once.
        for i in 0..<10 {
            sim.setTarget(0.5 + Double(i) * 0.04)
            sim.splash()
            sim.step(WaterPhysics.K.dt)
        }
        sim.setTiltTarget(0.5)
        sim.setTiltTarget(-0.5)
        var worst = 0.0
        run(&sim, 3) { worst = max(worst, self.roughness($0)) }
        #expect(worst <= WaterPhysics.K.maxAmp + 1e-9)
    }

    @Test func advanceSettlesSoTheTimelineCanPause() {
        var sim = WaterPhysics(level: 0.2)
        #expect(sim.isAtRest)
        sim.setTarget(0.32)
        sim.splash()
        #expect(!sim.isAtRest)
        var t = 1000.0
        sim.advance(to: t)
        for _ in 0..<(60 * 6) {
            t += 1.0 / 60
            sim.advance(to: t)
        }
        #expect(sim.isAtRest)
        // Settled exactly onto the target, so the still frame is exact.
        #expect(sim.level == 0.32)
        #expect(sim.tilt == 0)
    }

    @Test func aLongPauseIsNotCaughtUpInOneJump() {
        var sim = WaterPhysics(level: 0.2)
        sim.advance(to: 0)
        sim.setTarget(0.9)
        // An hour away: only `maxGap` is simulated.
        sim.advance(to: 3600)
        #expect(sim.level < 0.25)
    }

    @Test func reduceMotionEasesTheLevelAndNothingElse() {
        var sim = WaterPhysics(level: 0.3, calm: true)
        sim.setTarget(0.6)
        sim.splash()
        sim.celebrate()
        sim.setTiltTarget(0.4)
        var highest = 0.0
        run(&sim, 3) { highest = max(highest, $0.level); }
        #expect(abs(sim.level - 0.6) < 0.001)
        #expect(highest <= 0.6 + 1e-6)
        #expect(sim.bubbles.isEmpty)
        #expect(sim.drops.isEmpty)
        #expect(sim.packets.isEmpty)
        #expect(sim.tiltTarget == 0)
        #expect(roughness(sim) < 1e-9)
    }

    @Test func removingWaterMakesNoBubbles() {
        var sim = WaterPhysics(level: 0.7)
        sim.setTarget(0.58)
        sim.splash()
        sim.step(WaterPhysics.K.dt)
        #expect(sim.bubbles.isEmpty)
        #expect(sim.drops.isEmpty)
        #expect(roughness(sim) > 0)
    }

    @Test func snapStopsEverything() {
        var sim = WaterPhysics(level: 0.1)
        sim.setTarget(0.9)
        sim.splash()
        run(&sim, 0.2)
        sim.snap(to: 0.45)
        #expect(sim.level == 0.45)
        #expect(sim.isAtRest)
    }
}
#endif
