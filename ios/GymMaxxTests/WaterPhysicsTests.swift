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

    // MARK: Pouring

    @Test func anAddPoursInAndTheLevelRisesOnlyOnceItLands() {
        var sim = WaterPhysics(level: 0.40)
        sim.setTarget(0.52)
        sim.splash()
        run(&sim, 0.1)
        // Still falling: one stream in the air, the water not risen yet.
        #expect(sim.pours.count == 1)
        #expect(abs(sim.level - 0.40) < 1e-9)
        run(&sim, 3)
        #expect(sim.pours.isEmpty)
        #expect(abs(sim.level - 0.52) < 0.001)
        #expect(sim.spilled < 1e-9)
    }

    @Test func theStreamFollowsGravity() {
        var right = WaterPhysics(level: 0.4)
        right.setTiltTarget(0.3)
        var left = WaterPhysics(level: 0.4)
        left.setTiltTarget(-0.3)
        let upright = WaterPhysics(level: 0.4)
        #expect(right.impactU > 0)
        #expect(left.impactU < 0)
        #expect(abs(upright.impactU) < 1e-12)
        // Never into the wall.
        var steep = WaterPhysics(level: 0.02)
        steep.setTiltTarget(1.5)
        #expect(abs(steep.impactU) <= 0.82)
    }

    // MARK: Tilt and volume

    @Test func theSurfaceTablesConserveVolume() {
        // Wherever the table puts the surface, the bottle's real profile
        // holds the asked-for volume under it: through the body, the
        // shoulder and the neck, upright and leaning.
        for tilt in [0.0, 0.12, 0.2, 0.35, 0.5, -0.3] {
            for volume in [0.05, 0.2, 0.4, 0.6, 0.8, 0.9, 0.95] {
                let h = WaterBottleShape.height(volume: volume, tilt: tilt)
                let held = WaterBottleShape.volume(center: h, tilt: tilt)
                #expect(abs(held - volume) < 0.003, "volume \(volume) at \(tilt)")
            }
        }
        // The neck is narrower than the body, so the last tenth rises
        // faster than the first.
        let low = WaterBottleShape.height(volume: 0.1, tilt: 0)
        let high = 1 - WaterBottleShape.height(volume: 0.9, tilt: 0)
        #expect(high > low)
        // Upright it holds everything; leaning it holds less.
        #expect(abs(WaterBottleShape.capacity(tilt: 0) - 1) < 1e-9)
        #expect(WaterBottleShape.capacity(tilt: 0.4) < 0.99)
    }

    @Test func aTiltedSurfaceHoldsTheSameVolume() {
        let angle = 25.0 * .pi / 180
        var sim = WaterPhysics(level: 0.4)
        let upright = sim.surfaceHeight
        sim.setTiltTarget(angle)
        run(&sim, 4)
        #expect(abs(sim.tilt) > 0.2)
        // Leaning moves no water: the same volume, nothing spilled.
        #expect(abs(sim.level - 0.4) < 0.001)
        #expect(sim.spilled < 1e-9)
        #expect(abs(WaterBottleShape.volume(center: sim.surfaceHeight, tilt: sim.tilt) - 0.4) < 0.003)
        // In the straight body the axis height barely moves.
        #expect(abs(sim.surfaceHeight - upright) < 0.01)
        #expect(sim.isAtRest)
    }

    @Test func tiltingANearlyFullBottleSpillsOnlyForShow() {
        var sim = WaterPhysics(level: 0.995)
        sim.setTiltTarget(.pi / 2)
        var accounted = true
        var withinBottle = true
        run(&sim, 3) {
            // Nothing is made or lost: what is held, waiting at the lip and
            // gone over adds up to at least what was there.
            if $0.held + $0.reserve + $0.spilled < 0.995 - 1e-9 { accounted = false }
            if $0.level > $0.capacity + 1e-9 { withinBottle = false }
        }
        #expect(accounted)
        #expect(withinBottle)
        #expect(sim.spilled > 0.02)
        #expect(sim.level < 0.975)
        // The log is untouched.
        #expect(sim.target == 0.995)
        #expect(abs(sim.total - 0.995) < 1e-12)

        // Upright again, the bottle shows the logged amount and goes still.
        sim.setTiltTarget(0)
        run(&sim, 6)
        #expect(abs(sim.level - 0.995) < 0.001)
        #expect(sim.isAtRest)
    }

    // MARK: Over the goal

    @Test func pouringPastTheGoalRunsTheSurplusOver() {
        var sim = WaterPhysics(level: 1.0)
        #expect(!sim.isOverflowing)
        sim.setTarget(1.15)
        sim.splash()
        #expect(sim.isOverflowing)
        var highest = 0.0
        var sawRuns = false
        run(&sim, 10) {
            highest = max(highest, $0.level)
            if !$0.rivulets.isEmpty { sawRuns = true }
        }
        // Brim full, never past it, and exactly the surplus went over.
        #expect(highest <= 1 + 1e-9)
        #expect(abs(sim.level - 1) < 1e-6)
        #expect(abs(sim.spilled - 0.15) < 1e-6)
        #expect(sawRuns)
        #expect(abs(sim.total - 1.15) < 1e-12)
        // Then it settles to a still, brimming glass.
        #expect(sim.rivulets.isEmpty)
        #expect(sim.isAtRest)
        #expect(sim.isOverflowing)
    }

    @Test func crossingTheGoalSpillsOnlyThePartPastIt() {
        var sim = WaterPhysics(level: 0.90)
        sim.setTarget(1.05)
        sim.splash()
        run(&sim, 10)
        #expect(abs(sim.level - 1) < 1e-6)
        #expect(abs(sim.spilled - 0.05) < 1e-6)
        #expect(sim.isAtRest)
    }

    @Test func aDripOnlyComesPastTheGoalAndPassesBy() {
        var full = WaterPhysics(level: 1.0)
        full.drip()
        #expect(full.rivulets.isEmpty)

        var over = WaterPhysics(level: 1.1)
        #expect(over.isAtRest)
        over.drip()
        #expect(over.rivulets.count == 1)
        #expect(!over.isAtRest)
        run(&over, 6)
        #expect(over.rivulets.isEmpty)
        #expect(over.isAtRest)
        #expect(over.spilled < 1e-9)
    }

    @Test func nothingEverGoesNegative() {
        var sim = WaterPhysics(level: 0.05)
        var ok = true
        let check: (WaterPhysics) -> Void = {
            if $0.level < 0 || $0.held < 0 || $0.reserve < 0 || $0.flux < 0 || $0.spilled < 0
                || $0.pending < -1e-12 || $0.lost < 0 || $0.capacity < 0 {
                ok = false
            }
        }
        // Empty it mid-pour, tilt hard both ways, pour past the goal and
        // take it all back.
        sim.setTarget(0.4)
        sim.splash()
        run(&sim, 0.2, check)
        sim.setTarget(0)
        sim.splash()
        sim.setTiltTarget(.pi / 2)
        run(&sim, 1, check)
        sim.setTiltTarget(-.pi / 2)
        sim.setTarget(1.3)
        sim.splash()
        run(&sim, 1, check)
        sim.setTarget(0)
        sim.splash()
        run(&sim, 4, check)
        #expect(ok)
        #expect(sim.level < 0.001)
    }

    @Test func reduceMotionRunsOverWithoutMoving() {
        var sim = WaterPhysics(level: 1.0, calm: true)
        sim.setTarget(1.2)
        sim.splash()
        run(&sim, 3)
        #expect(sim.pours.isEmpty)
        #expect(sim.rivulets.isEmpty)
        #expect(abs(sim.level - 1) < 1e-6)
        #expect(sim.isOverflowing)
        #expect(sim.isAtRest)
    }

    // MARK: Sensor input

    @Test func gravityIsSmoothed() {
        var filter = GravityFilter()
        filter.add(x: 0, y: -1, dt: 0)
        #expect(filter.x == 0)
        #expect(filter.y == -1)
        // A jolt moves the output only part of the way in one 60 Hz sample...
        filter.add(x: 0.5, y: -0.85, dt: 1.0 / 60)
        #expect(filter.x > 0)
        #expect(filter.x < 0.25)
        // ...and a held tilt is followed within a second.
        for _ in 0..<60 { filter.add(x: 0.5, y: -0.85, dt: 1.0 / 60) }
        #expect(abs(filter.x - 0.5) < 0.001)
        // Junk is ignored.
        filter.add(x: .nan, y: 0, dt: 1.0 / 60)
        #expect(abs(filter.x - 0.5) < 0.001)
    }
    // MARK: The pool in the card

    private func run(_ pool: inout WaterPool, _ seconds: Double, _ each: (WaterPool) -> Void = { _ in }) {
        let steps = Int((seconds / WaterPool.K.dt).rounded())
        for _ in 0..<steps {
            pool.step(WaterPool.K.dt)
            each(pool)
        }
    }

    @Test func theCardFloodsWithTheSurplus() {
        // Dry at or under the goal.
        #expect(WaterPool.floodShare(forSurplus: 0) == 0)
        #expect(WaterPool.floodShare(forSurplus: -0.3) == 0)
        // Visible from the first sip over, about a quarter at 150%, half at
        // 200%, the top of the card at 300%.
        let sip = WaterPool.floodShare(forSurplus: 0.01)
        let half = WaterPool.floodShare(forSurplus: 0.5)
        let double = WaterPool.floodShare(forSurplus: 1)
        let triple = WaterPool.floodShare(forSurplus: 2)
        #expect(sip > 0.03)
        #expect(abs(half - 0.28) < 1e-9)
        #expect(abs(double - 0.52) < 1e-9)
        #expect(abs(triple - 1) < 1e-9)
        // Past that it keeps a margin over the top, so a full card stays
        // full when the phone leans, and stops there: 1600% is just full.
        let lots = WaterPool.floodShare(forSurplus: 15)
        #expect(lots > 1.2)
        #expect(lots <= WaterPool.K.floodMax)
        #expect(abs(WaterPool.depth(forSurplus: 1, height: 200) - 104) < 1e-9)
    }

    @Test func aFullCardStaysFullWhenThePhoneLeans() {
        // 1600% in a 172 x 180 card, leaning 20 degrees: no air anywhere.
        let height = 172.0
        var pool = WaterPool(depth: WaterPool.depth(forSurplus: 15, height: height), width: 180)
        pool.setTiltTarget(20 * .pi / 180)
        var dry = false
        run(&pool, 4) { p in
            for i in 0...40 where p.surface(at: Double(i) / 40) < height { dry = true }
        }
        #expect(!dry)
    }

    @Test func thePoolRisesOnceTheOverflowArrives() {
        var pool = WaterPool(depth: 0, width: 360)
        pool.setTarget(10, delay: WaterPool.K.arrival)
        run(&pool, 1.0)
        #expect(pool.depth == 0)
        var highest = 0.0
        var negative = false
        run(&pool, 3) {
            highest = max(highest, $0.depth)
            if $0.depth < 0 { negative = true }
        }
        #expect(abs(pool.depth - 10) < 0.1)
        #expect(highest <= 10 + 1e-6)
        #expect(!negative)
        run(&pool, 3)
        #expect(pool.isAtRest)
    }

    @Test func aLeaningPoolKeepsItsVolumeAndStaysLow() {
        var pool = WaterPool(depth: 15, width: 360)
        let area = 15.0 * 360
        pool.setTiltTarget(0.4)
        var kept = true
        var deepest = 0.0
        var shallowest = 100.0
        run(&pool, 4) { p in
            if abs(p.area() - area) > area * 0.002 { kept = false }
            for i in 0...50 {
                let d = p.surface(at: Double(i) / 50)
                deepest = max(deepest, d)
                shallowest = min(shallowest, d)
            }
        }
        #expect(kept)
        #expect(abs(pool.rise) > 10)
        // The deep side never climbs past about twice the mean (the text
        // above keeps clear of that), the shallow side never runs dry.
        #expect(deepest <= 15 * 1.98)
        #expect(shallowest > 0)
    }

    @Test func reduceMotionKeepsThePoolFlatAndStill() {
        var pool = WaterPool(depth: 0, width: 360, calm: true)
        pool.setTiltTarget(0.4)
        pool.setTarget(12, delay: 0)
        pool.splash(at: 0.2, strength: 1)
        run(&pool, 4)
        #expect(pool.tiltTarget == 0)
        #expect(abs(pool.rise) < 1e-9)
        #expect(pool.packets.isEmpty)
        #expect(abs(pool.depth - 12) < 0.05)
    }
    // MARK: One scene, one clock, one tilt

    @Test func theBottleAndTheFloodShareTheirTiltAndClock() {
        let scene = WaterScene(fill: 2.0)
        scene.resize(to: CGSize(width: 180, height: 172))
        scene.place(bottle: CGRect(x: 120, y: 12, width: 40, height: 96))
        // 200%: brim full and half the card.
        #expect(abs(scene.sim.level - 1) < 1e-9)
        #expect(abs(scene.pool.depth - 0.52 * 172) < 1e-6)
        #expect(scene.isAtRest)

        // One steer leans both the same way.
        #expect(scene.steer(toward: 0.35))
        #expect(scene.sim.tiltTarget == scene.pool.tiltTarget)
        #expect(scene.sim.tiltTarget > 0)
        // Inside the dead band nothing changes.
        #expect(!scene.steer(toward: 0.351))

        // One clock: both move, then both settle and the timeline can stop.
        var t = Date(timeIntervalSinceReferenceDate: 1000)
        _ = scene.frame(at: t)
        for _ in 0..<30 {
            t = t.addingTimeInterval(1.0 / 60)
            _ = scene.frame(at: t)
        }
        #expect(!scene.isAtRest)
        #expect(scene.sim.tilt > 0)
        #expect(scene.pool.tilt > 0)
        for _ in 0..<(60 * 8) {
            t = t.addingTimeInterval(1.0 / 60)
            _ = scene.frame(at: t)
        }
        #expect(scene.isAtRest)
        // Leaning never touches the log, and moves no water in the card.
        #expect(abs(scene.sim.total - 2) < 1e-12)
        #expect(abs(scene.pool.area() - 0.52 * 172 * 180) < 0.52 * 172 * 180 * 0.002)
    }

    @Test func aDrinkPastTheGoalPoursSpillsAndRaisesTheFlood() {
        let scene = WaterScene(fill: 1.5)
        scene.resize(to: CGSize(width: 361, height: 300))
        scene.place(bottle: CGRect(x: 8, y: 0, width: 125, height: 300))
        let before = scene.pool.depth
        scene.setFill(1.65)
        scene.sim.splash()
        var t = Date(timeIntervalSinceReferenceDate: 50)
        _ = scene.frame(at: t)
        var poured = false
        var rippled = false
        for _ in 0..<(60 * 6) {
            t = t.addingTimeInterval(1.0 / 60)
            let f = scene.frame(at: t)
            if !f.sim.pours.isEmpty { poured = true }
            if !f.pool.packets.isEmpty { rippled = true }
        }
        #expect(poured)
        #expect(rippled)
        // All of the drink ran over (the bottle was already full), and the
        // flood rose to its new level.
        #expect(abs(scene.sim.spilled - 0.15) < 1e-6)
        #expect(scene.pool.depth > before)
        #expect(abs(scene.pool.depth - WaterPool.depth(forSurplus: 0.65, height: 300)) < 0.05)
    }
}
#endif
