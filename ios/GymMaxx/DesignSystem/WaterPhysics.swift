import Foundation

/// The water in the open bottle, as numbers only: no drawing, no SwiftUI. A
/// value type stepped at a fixed 120 Hz, so it behaves the same at any frame
/// rate and the tests can drive it directly (gravity comes in through
/// `setTiltTarget`, never from a sensor).
///
/// Units. `level` and every other amount of water are shares of the
/// bottle's volume up to the brim (the inner edge of the open mouth). Where
/// the surface stands follows from the bottle's real shape
/// (`WaterBottleShape`): `surfaceHeight` is the height of the surface at the
/// axis, as a share of the fill height (0 the floor, 1 the brim), found so
/// the volume under the tilted surface is exactly `level`; bubble and stream
/// heights use the same unit. Surface displacements and drop heights are
/// shares of the body's cavity radius. `u` runs from -1 at the left wall to
/// 1 at the right. `tilt` is the surface angle in radians, positive when the
/// right side stands higher on screen. Runs down the outside are measured
/// from the lip down, in fill heights.
///
/// What moves:
/// - the level follows what the bottle holds on a near-critically damped
///   spring, so taps during a rise catch up smoothly and never restart;
/// - an add pours in from above as a stream that falls with gravity and
///   follows the phone's tilt; the level rises as the water lands;
/// - the surface angle follows gravity on a lightly damped spring: it leans
///   with inertia and rocks a little as it settles. The surface height is
///   solved against the bottle's profile for every lean, so leaning never
///   changes the amount;
/// - what does not fit runs out of the mouth: a surplus past the goal, or
///   the low side of a tilt over a nearly full bottle. It drains from a
///   small reserve at the lip into runs down the outside. A tilt spill is
///   only for show: once the phone is still again the bottle refills to the
///   logged amount, and nothing here ever changes the log;
/// - three standing slosh modes plus travelling ripple packets that reflect
///   off the walls; all decay in about two seconds;
/// - bubbles and a small splash crown where the stream lands, a ring ripple
///   and a brief brightening of the surface highlight on the goal.
nonisolated struct WaterPhysics: Sendable {
    // MARK: Constants

    nonisolated enum K {
        /// Fixed step, seconds.
        static let dt = 1.0 / 120
        /// Longest gap one `advance` will simulate. After a pause the first
        /// frame moves at most this far, never a jump.
        static let maxGap = 0.05
        /// Level spring: 6 rad/s at damping 0.86, about 1 s to settle and
        /// under 0.1% overshoot.
        static let levelOmega = 6.0
        static let levelZeta = 0.86
        /// Reduce Motion: critically damped and a little slower, an ease.
        static let calmOmega = 4.2
        /// Surface angle spring: 8 rad/s, damping 0.30. Rocks two or three
        /// times when the phone comes back upright.
        static let tiltOmega = 8.0
        static let tiltZeta = 0.30
        /// Hard limit on the surface angle (about 29 degrees).
        static let maxTilt = 0.50
        /// Extra depth, in cavity radii, the tilt may use past the floor
        /// before it is clamped, so a low level never bares much floor.
        static let tiltSlack = 0.22
        /// Geometry, from the Blender profile (ios/Scripts/water-bottle,
        /// profile.json): fill height over the body's cavity radius, the
        /// lip's top and the box's top edge in fill heights, the run from the
        /// lip down the outside to the foot, and the mouth's radius in body
        /// cavity radii.
        static let aspect = 3.99315
        static let rimFill = 1.01201
        static let topFill = 1.32199
        static let outsideRun = 1.04059
        static let mouth = 0.65068
        /// Slosh modes: 1.9, 2.8 and 3.6 Hz, damping 0.10 to 0.14.
        static let modeOmega: [Double] = [2 * .pi * 1.9, 2 * .pi * 2.8, 2 * .pi * 3.6]
        static let modeZeta: [Double] = [0.10, 0.12, 0.14]
        /// No displacement beyond 16% of the radius, whatever happens.
        static let maxAmp = 0.16
        /// Ripple packets: speed in radii/s, wavenumber per radius, width,
        /// and amplitude decay per second.
        static let packetSpeed = 1.15
        static let packetK = 11.0
        static let packetWidth = 0.32
        static let packetDecay = 1.5
        /// The rising level pushes the middle up (mode 2) a little.
        static let inflow = 0.22
        /// Mode kick per radian of sudden tilt-target change.
        static let shakeGain = 0.9
        /// Bubble rise, fill heights per second.
        static let bubbleRiseMin = 0.30
        static let bubbleRiseMax = 0.55
        /// Splash drops fall at this many radii/s².
        static let dropGravity = 16.0
        /// Goal glint: rises in 0.22 s, fades over about 0.7 s.
        static let glintRise = 0.22
        static let glintFall = 0.7
        /// Below these the surface counts as still.
        static let restAmp = 0.0015
        static let restVel = 0.01
        /// The pour: the stream falls at this many fill heights/s² from
        /// this speed; it runs for a time that grows with the amount, and a
        /// tap during a pour stretches it to at most `pourMaxLeft` more
        /// seconds. While it runs it stirs the surface every `impactEvery`.
        static let pourGravity = 22.0
        static let pourSpeed = 0.6
        static let pourMinTime = 0.35
        static let pourMaxTime = 0.9
        static let pourTimePerFill = 2.2
        static let pourMaxLeft = 1.6
        static let impactEvery = 0.07
        /// Over the rim: the reserve drains at this rate per second; below
        /// `spillEnd` it is done. Runs start at `rivuletPerFill` per fill
        /// height spilled, at most `maxRivulets` at once, and slide down at
        /// up to `rivuletSpeed` fill heights/s.
        static let spillDrain = 1.8
        static let spillEnd = 0.0003
        static let refill = 0.15
        static let rivuletPerFill = 110.0
        static let rivuletAccel = 3.2
        static let rivuletSpeed = 0.95
        static let maxRivulets = 9
        /// The light sliding along the wet rim, seconds.
        static let shimmerTime = 1.6
    }

    nonisolated struct Packet: Sendable, Equatable {
        var u0: Double
        var a: Double
        var t: Double
    }

    nonisolated struct Bubble: Sendable, Equatable {
        var u: Double
        var y: Double
        /// Radius in design units (the bottle box is 100 wide).
        var r: Double
        var v: Double
        var phase: Double
        var delay: Double
    }

    nonisolated struct Drop: Sendable, Equatable {
        var u: Double
        var h: Double
        var vu: Double
        var vh: Double
        var delay: Double
    }

    /// One stream poured in from above. Its source lets out `volume` at
    /// `rate`; what has left the source is `emitted`, what has reached the
    /// water `entered`. `head` and `tail` are heights in fill heights; the
    /// tail is nil while the source still runs.
    nonisolated struct Pour: Sendable, Equatable {
        var volume: Double
        var emitted: Double = 0
        var entered: Double = 0
        var rate: Double
        var age: Double = 0
        var head: Double = K.topFill
        var headVelocity: Double = K.pourSpeed
        var tail: Double?
        var tailVelocity: Double = 0
        var landed = false
        var clock: Double = 0
        var done = false
    }

    /// Water running down the outside of the glass from the rim. `u` is
    /// where it went over (-1...1 across the front), `head` and `tail` how
    /// far down it reaches, in fill heights from the rim. `drift` is how far
    /// sideways it runs per unit down, from gravity when it started. A bead
    /// is a single slow drop with a short wet trail.
    nonisolated struct Rivulet: Sendable, Equatable {
        var u: Double
        var head: Double = 0
        var tail: Double = 0
        var headVelocity: Double
        var tailVelocity: Double = 0
        var feed: Double
        /// Width in design units.
        var width: Double
        var drift: Double
        var phase: Double
        var bead: Bool
    }

    // MARK: State

    private(set) var level: Double
    private(set) var levelVelocity: Double = 0
    /// The logged fill up to the goal, 0...1.
    private(set) var target: Double
    /// How far past the goal the log is, in fills (0.12 at 112%).
    private(set) var surplus: Double
    private(set) var tilt: Double = 0
    private(set) var tiltVelocity: Double = 0
    private(set) var tiltTarget: Double = 0
    private(set) var amp: [Double] = [0, 0, 0]
    private(set) var vel: [Double] = [0, 0, 0]
    private(set) var packets: [Packet] = []
    private(set) var bubbles: [Bubble] = []
    private(set) var drops: [Drop] = []
    private(set) var pours: [Pour] = []
    private(set) var rivulets: [Rivulet] = []
    private(set) var glintTime: Double?
    private(set) var shimmerTime: Double?
    /// What the glass holds this step, after any spill.
    private(set) var held: Double
    /// Water waiting at the brim to run over, and how fast it is running
    /// over now (fill heights per second).
    private(set) var reserve: Double = 0
    private(set) var flux: Double = 0
    /// Everything that has gone over the rim so far. For the tests: the
    /// log never reads it.
    private(set) var spilled: Double = 0
    /// What a tilt has spilled and the glass has not refilled yet.
    private(set) var lost: Double = 0
    /// Reduce Motion: the level eases, nothing else moves.
    var calm: Bool
    /// An increase not yet poured: it becomes a stream on `splash`, or
    /// lands at once on the next step.
    private var unpoured: Double = 0
    private var lastOver: Double
    private var spawnClock: Double = 0
    private var pendingSplash = false
    private var lastTime: Double?
    private var accumulator: Double = 0
    private var seed: UInt32 = 0x9E37_79B9

    /// - Parameter level: the logged share of the goal; past 1 the glass
    ///   is brim full and running over.
    init(level: Double = 0, calm: Bool = false) {
        let total = level.isFinite ? max(0, level) : 0
        let t = min(1, total)
        self.target = t
        self.surplus = max(0, total - 1)
        self.level = t
        self.held = t
        self.lastOver = max(0, total - 1)
        self.calm = calm
    }

    // MARK: Inputs

    /// The logged share of the goal, uncapped (1.12 at 112%). The level
    /// keeps its speed, so a second tap mid-rise just moves the goal. An
    /// increase pours in if `splash` comes with it, else it simply rises.
    mutating func setTarget(_ fill: Double) {
        let total = fill.isFinite ? max(0, fill) : 0
        let old = target + surplus
        if total > old {
            unpoured += total - old
        } else if total < old {
            // Taken out: first what has not been poured, then what is still
            // in the tap; the rest leaves the glass.
            var d = old - total
            let u = min(unpoured, d)
            unpoured -= u
            d -= u
            for i in pours.indices where d > 0 {
                let x = min(pours[i].volume - pours[i].emitted, d)
                pours[i].volume -= x
                d -= x
            }
        }
        target = min(1, total)
        surplus = max(0, total - 1)
    }

    /// Jumps straight to `fill` with everything still: first appearance,
    /// UI tests.
    mutating func snap(to fill: Double) {
        let total = fill.isFinite ? max(0, fill) : 0
        target = min(1, total)
        surplus = max(0, total - 1)
        level = target
        held = target
        levelVelocity = 0
        tilt = 0
        tiltVelocity = 0
        tiltTarget = 0
        amp = [0, 0, 0]
        vel = [0, 0, 0]
        packets = []
        bubbles = []
        drops = []
        pours = []
        rivulets = []
        glintTime = nil
        shimmerTime = nil
        pendingSplash = false
        unpoured = 0
        reserve = 0
        flux = 0
        lost = 0
        spawnClock = 0
        lastOver = surplus
    }

    /// The surface angle gravity asks for, from Core Motion's gravity in
    /// device axes (x right, y up). 0 when the phone lies flat, where the
    /// angle means nothing, fading in as it stands up.
    static func surfaceAngle(gravityX gx: Double, gravityY gy: Double) -> Double {
        let m = (gx * gx + gy * gy).squareRoot()
        guard m >= 0.2 else { return 0 }
        let a = atan2(gx, -gy)
        let weight = min(1, (m - 0.2) / 0.25)
        return a * weight
    }

    /// Steers the surface toward `angle`, softly limited to `K.maxTilt`.
    /// A sudden change also kicks a few small waves.
    mutating func setTiltTarget(_ angle: Double) {
        if calm || !angle.isFinite {
            tiltTarget = 0
            return
        }
        let lim = K.maxTilt
        let soft = lim * tanh(angle / lim)
        let d = soft - tiltTarget
        let kick = max(0, abs(d) - 0.02) * K.shakeGain
        if kick > 0 {
            vel[1] += kick * (random() < 0.5 ? -1 : 1) * 0.6
            vel[2] += kick * (random() < 0.5 ? -1 : 1) * 0.35
            packets.append(Packet(u0: (d > 0 ? -1 : 1) * 0.9, a: min(0.03, kick * 0.03), t: 0))
        }
        tiltTarget = soft
    }

    /// Water went in or out. An increase from `setTarget` pours in from
    /// above; a decrease disturbs the surface. Call `setTarget` first or
    /// after: both orders work, as long as both come before the next step.
    mutating func splash() {
        pendingSplash = true
    }

    /// The goal was reached: one ring ripple and a brief glint.
    mutating func celebrate() {
        guard !calm else { return }
        glintTime = 0
        packets.append(Packet(u0: 0, a: 0.028, t: 0))
        vel[1] += 0.12
    }

    /// While past the goal: one drop gathers at the rim and slides down the
    /// outside, and the light runs along the wet rim. Nothing otherwise.
    mutating func drip() {
        guard !calm, isOverflowing, (rivulets.count < K.maxRivulets) else { return }
        let u = spillPosition(spillSide)
        let width = 0.9 + random() * 0.4
        let phase = random() * 6.28
        rivulets.append(Rivulet(u: u, headVelocity: 0.05, feed: 0, width: width,
                                drift: tan(tiltTarget), phase: phase, bead: true))
        shimmerTime = 0
    }

    // MARK: Reading

    /// The whole log as a share of the goal.
    var total: Double { target + surplus }

    /// Past the goal: brim full, with water standing proud of the rim.
    var isOverflowing: Bool { surplus > 0.0005 }

    /// Volume still on its way down a stream.
    var pending: Double {
        pours.reduce(0) { $0 + max(0, $1.volume - $1.entered) }
    }

    /// What has reached the glass so far, before anything runs over.
    var poured: Double { max(0, total - pending - unpoured) }

    /// The most the bottle holds at the current lean: the surface touching
    /// the lip on the low side.
    var capacity: Double { WaterBottleShape.capacity(tilt: tilt) }

    /// Height of the surface at the axis, 0 the floor and 1 the brim, for
    /// the current volume and lean.
    var surfaceHeight: Double { WaterBottleShape.height(volume: level, tilt: tilt) }

    /// Surface displacement at `u`, in cavity radii, positive up.
    func surface(at u: Double) -> Double {
        var e = amp[0] * sin(.pi * u / 2) + amp[1] * cos(.pi * u) + amp[2] * sin(3 * .pi * u / 2)
        for p in packets {
            let env = p.a * exp(-K.packetDecay * p.t)
            let front = K.packetSpeed * p.t
            // The packet and its reflections off both walls.
            for src in [p.u0, 2 - p.u0, -2 - p.u0] {
                let d = abs(u - src) - front
                let w = d / K.packetWidth
                e += env * exp(-(w * w)) * cos(K.packetK * d)
            }
        }
        return min(K.maxAmp, max(-K.maxAmp, e))
    }

    /// 0...1: the goal glint's strength now.
    var glint: Double {
        guard let t = glintTime else { return 0 }
        if t < K.glintRise { return t / K.glintRise }
        return exp(-(t - K.glintRise) / K.glintFall * 2.3)
    }

    /// 0...1 while the light slides along the wet rim, else nil.
    var shimmer: Double? {
        shimmerTime.map { $0 / K.shimmerTime }
    }

    /// The most the surface may lean at the current level: less near empty,
    /// so the water never shows much of the floor bare. Near the brim it
    /// leans fully and the low side runs out of the mouth instead.
    var tiltLimit: Double {
        min(K.maxTilt, atan(WaterBottleShape.height(volume: level, tilt: 0) * K.aspect + K.tiltSlack))
    }

    /// Where a stream from straight above lands, -1...1. It follows gravity
    /// (the tilt target), not the lagging surface, and stops short of the
    /// walls: past that it runs down the inside of the wall.
    var impactU: Double {
        let h = surfaceHeight
        let lim = min(0.82, 0.9 * WaterBottleShape.radius(atHeight: h))
        let u = tan(tiltTarget) * (K.rimFill - h) * K.aspect
        return min(lim, max(-lim, u))
    }

    /// -1...1: which side the water runs over. 0 all round.
    var spillSide: Double {
        min(1, max(-1, tilt / 0.12))
    }

    /// Nothing is moving and nothing is about to: the view can stop
    /// redrawing.
    var isAtRest: Bool {
        if pendingSplash || unpoured > 0 { return false }
        let hold = heldNow
        if abs(level - hold) > 0.0005 || abs(levelVelocity) > 0.002 { return false }
        let lim = tiltLimit
        let tt = min(lim, max(-lim, tiltTarget))
        if abs(tilt - tt) > 0.002 || abs(tiltVelocity) > 0.005 { return false }
        for i in 0..<3 where abs(amp[i]) > K.restAmp || abs(vel[i]) > K.restVel {
            return false
        }
        // A spill still to refill, with room for it.
        if (lost > 0.0005) && (min(1, poured) - lost < capacity - 0.0005) { return false }
        if reserve > K.spillEnd { return false }
        return packets.isEmpty && bubbles.isEmpty && drops.isEmpty && pours.isEmpty
            && rivulets.isEmpty && glintTime == nil && shimmerTime == nil
    }

    // MARK: Time

    /// Forgets the last frame time, so the next `advance` starts fresh
    /// instead of catching up a pause.
    mutating func resetClock() {
        lastTime = nil
        accumulator = 0
    }

    /// Runs the simulation up to `time` (seconds, any monotonic origin) in
    /// fixed steps. Settles exactly onto the targets once at rest.
    mutating func advance(to time: Double) {
        guard let last = lastTime else {
            lastTime = time
            return
        }
        let elapsed = min(K.maxGap, max(0, time - last))
        lastTime = time
        accumulator += elapsed
        while accumulator >= K.dt {
            step(K.dt)
            accumulator -= K.dt
        }
        if isAtRest { settle() }
    }

    /// One step of `dt` seconds.
    mutating func step(_ dt: Double) {
        if pendingSplash { doSplash() }
        // A change that did not pour lands at once.
        if unpoured > 0 { unpoured = 0 }

        stepPours(dt)

        // Surface angle.
        let lim = tiltLimit
        let tt = min(lim, max(-lim, tiltTarget))
        let ta = -(K.tiltOmega * K.tiltOmega) * (tilt - tt) - 2 * K.tiltZeta * K.tiltOmega * tiltVelocity
        tiltVelocity += ta * dt
        tilt += tiltVelocity * dt
        tilt = min(K.maxTilt, max(-K.maxTilt, tilt))

        // What the glass holds now, and what went over the rim this step.
        let now = poured
        let over = max(0, now - 1)
        var out = 0.0
        if over > lastOver {
            // Poured into a full glass: it tops up what a tilt spilled, the
            // rest runs over.
            var d = over - lastOver
            let f = min(lost, d)
            lost -= f
            d -= f
            out += d
        }
        lastOver = over
        lost = min(lost, min(1, now))
        var inside = min(1, now) - lost
        let cap = capacity
        let still = (abs(tiltVelocity) < 0.05) && (abs(tilt - tt) < 0.01)
        if inside > cap {
            out += inside - cap
            lost += inside - cap
            inside = cap
        } else if lost > 0 && still {
            // Once the phone is still again the glass shows the logged
            // amount: a tilt spill is only for show.
            let r = min(lost, K.refill * dt, cap - inside)
            lost -= r
            inside += r
        }
        held = max(0, inside)
        if calm { spilled += out } else { reserve += out }

        // Level.
        let w = calm ? K.calmOmega : K.levelOmega
        let z = calm ? 1.0 : K.levelZeta
        let acc = -w * w * (level - held) - 2 * z * w * levelVelocity
        levelVelocity += acc * dt
        level += levelVelocity * dt
        if level > cap {
            level = cap
            levelVelocity = min(0, levelVelocity)
        }
        if level < 0 {
            level = 0
            levelVelocity = max(0, levelVelocity)
        }

        // Over the rim, once the drawn level has caught up, so it never
        // runs over a glass that looks part full.
        let brim = min(1, max(0, (level - (held - 0.03)) / 0.03))
        flux = reserve * K.spillDrain * brim
        let gone = min(reserve, flux * dt)
        reserve -= gone
        spilled += gone
        if reserve <= K.spillEnd && flux * K.rivuletPerFill < 0.05 {
            spilled += reserve
            reserve = 0
            flux = 0
        }
        stepRivulets(dt)

        // Slosh modes.
        for i in 0..<3 {
            let o = K.modeOmega[i]
            let zz = K.modeZeta[i]
            var a = -o * o * amp[i] - 2 * zz * o * vel[i]
            if i == 1 && !calm { a += K.inflow * o * max(0, levelVelocity) * 6 }
            vel[i] += a * dt
            amp[i] += vel[i] * dt
            amp[i] = min(K.maxAmp, max(-K.maxAmp, amp[i]))
        }

        // Ripples.
        for i in packets.indices { packets[i].t += dt }
        packets.removeAll { $0.a * exp(-K.packetDecay * $0.t) <= 0.0008 }

        // Bubbles rise with a little wobble and pop at the surface.
        for i in bubbles.indices {
            if bubbles[i].delay > 0 {
                bubbles[i].delay -= dt
                continue
            }
            bubbles[i].y += bubbles[i].v * dt
            bubbles[i].phase += dt * 9
            bubbles[i].u += sin(bubbles[i].phase) * 0.12 * dt
        }
        let surfaceNow = self
        let top = surfaceHeight
        bubbles.removeAll { $0.y >= top + surfaceNow.surface(at: $0.u) / K.aspect }

        // Drops fly up and fall back in.
        for i in drops.indices {
            if drops[i].delay > 0 {
                drops[i].delay -= dt
                continue
            }
            drops[i].vh -= K.dropGravity * dt
            drops[i].h += drops[i].vh * dt
            drops[i].u += drops[i].vu * dt
        }
        drops.removeAll { $0.h < 0 && $0.delay <= 0 }

        // Glint and shimmer.
        if let t = glintTime {
            glintTime = t + dt > 2.0 ? nil : t + dt
        }
        if let t = shimmerTime {
            shimmerTime = t + dt > K.shimmerTime ? nil : t + dt
        }
    }

    // MARK: Private

    /// What the glass should hold right now, for rest and settling.
    private var heldNow: Double {
        max(0, min(min(1, poured) - lost, capacity))
    }

    private mutating func settle() {
        level = heldNow
        held = level
        levelVelocity = 0
        let lim = tiltLimit
        tilt = min(lim, max(-lim, tiltTarget))
        tiltVelocity = 0
        amp = [0, 0, 0]
        vel = [0, 0, 0]
        lastOver = max(0, poured - 1)
        spilled += reserve
        reserve = 0
        flux = 0
    }

    /// Streams: the source lets water out, the front falls, and once it
    /// lands the water enters at the rate it left. When the source stops the
    /// tail falls; when it lands, the last of it is in.
    private mutating func stepPours(_ dt: Double) {
        let ground = surfaceHeight
        for i in pours.indices {
            pours[i].age += dt
            if pours[i].emitted < pours[i].volume {
                pours[i].emitted = min(pours[i].volume, pours[i].emitted + pours[i].rate * dt)
            } else if pours[i].tail == nil {
                pours[i].tail = K.topFill
                pours[i].tailVelocity = K.pourSpeed
            }
            if !pours[i].landed {
                pours[i].headVelocity += K.pourGravity * dt
                pours[i].head -= pours[i].headVelocity * dt
                if pours[i].head <= ground {
                    pours[i].head = ground
                    pours[i].landed = true
                    impact(rate: pours[i].rate, first: true)
                }
            } else {
                pours[i].head = ground
                pours[i].clock += dt
                if pours[i].clock >= K.impactEvery {
                    pours[i].clock -= K.impactEvery
                    impact(rate: pours[i].rate, first: false)
                }
                pours[i].entered = min(pours[i].emitted, pours[i].entered + pours[i].rate * dt)
            }
            if let tail = pours[i].tail {
                pours[i].tailVelocity += K.pourGravity * dt
                let next = tail - pours[i].tailVelocity * dt
                pours[i].tail = next
                if next <= ground {
                    pours[i].entered = pours[i].volume
                    pours[i].done = true
                }
            }
        }
        pours.removeAll { $0.done }
    }

    /// Where the stream meets the water: a crown and a ring the first time,
    /// small stirring after, and bubbles carried down that come back up.
    private mutating func impact(rate: Double, first: Bool) {
        guard !calm else { return }
        let u0 = impactU
        let s = max(0.35, min(1.2, rate / 0.25))
        if first {
            let sgn: Double = random() < 0.5 ? -1 : 1
            vel[0] += sgn * 0.35 * s
            vel[1] += 0.35 * s
            vel[2] += -sgn * 0.12 * s
            packets.append(Packet(u0: u0, a: 0.03 * s, t: 0))
            let nd = Int((2 + 2 * s).rounded())
            for _ in 0..<nd {
                let u = u0 + (random() - 0.5) * 0.12
                let vu = (random() - 0.5) * 0.9
                let vh = 1.1 + random() * 0.9 * s
                let delay = random() * 0.06
                drops.append(Drop(u: u, h: 0, vu: vu, vh: vh, delay: delay))
            }
        } else {
            vel[1] += 0.03 * s * (random() - 0.3)
            if packets.count < 8 {
                let u = u0 + (random() - 0.5) * 0.1
                packets.append(Packet(u0: u, a: 0.008 * s, t: 0))
            }
        }
        let nb = first ? 4 : (random() < 0.7 ? 1 : 0)
        var made = 0
        while made < nb && bubbles.count < 24 {
            made += 1
            let u = u0 + (random() - 0.5) * 0.35
            let depth = (0.04 + random() * 0.16) * min(1, 0.4 + level)
            let r = 0.45 + random() * 0.9
            let v = K.bubbleRiseMin + random() * (K.bubbleRiseMax - K.bubbleRiseMin)
            let phase = random() * 6.28
            bubbles.append(Bubble(u: u, y: max(0.01, surfaceHeight - depth), r: r, v: v, phase: phase, delay: 0))
        }
    }

    /// Where a run goes over the rim: spread across the front when level,
    /// gathered toward the low side of a tilt.
    private mutating func spillPosition(_ side: Double) -> Double {
        let spread = 1 - 0.7 * abs(side)
        return min(0.94, max(-0.94, side * 0.62 + (random() * 2 - 1) * spread))
    }

    private mutating func stepRivulets(_ dt: Double) {
        // New runs over the rim, in proportion to the flow.
        if flux > 0 && !calm {
            spawnClock += flux * K.rivuletPerFill * dt
            while spawnClock >= 1 {
                spawnClock -= 1
                guard rivulets.count < K.maxRivulets else { continue }
                let u = spillPosition(spillSide)
                let width = (0.9 + random() * 0.8) * (1 + min(1.2, flux * 7))
                let feed = 0.35 + random() * 0.5
                let phase = random() * 6.28
                rivulets.append(Rivulet(u: u, headVelocity: 0.15, feed: feed, width: width,
                                        drift: tan(tiltTarget), phase: phase, bead: false))
            }
            shimmerTime = 0
        } else {
            spawnClock = 0
        }
        for i in rivulets.indices {
            if rivulets[i].bead {
                // A single drop slides down with a short wet trail.
                rivulets[i].headVelocity = min(K.rivuletSpeed * 0.4, rivulets[i].headVelocity + K.rivuletAccel * 0.3 * dt)
                rivulets[i].head = min(K.outsideRun, rivulets[i].head + rivulets[i].headVelocity * dt)
                rivulets[i].tail = max(0, rivulets[i].head - 0.07)
                continue
            }
            rivulets[i].headVelocity = min(K.rivuletSpeed, rivulets[i].headVelocity + K.rivuletAccel * dt)
            rivulets[i].head = min(K.outsideRun, rivulets[i].head + rivulets[i].headVelocity * dt)
            if rivulets[i].feed > 0 && flux > 0.002 {
                rivulets[i].feed -= dt
            } else {
                rivulets[i].feed = 0
            }
            if rivulets[i].feed <= 0 {
                rivulets[i].tailVelocity = min(K.rivuletSpeed * 1.1, rivulets[i].tailVelocity + K.rivuletAccel * dt)
                rivulets[i].tail = min(rivulets[i].head, rivulets[i].tail + rivulets[i].tailVelocity * dt)
            }
        }
        rivulets.removeAll { r in
            r.bead ? r.head >= K.outsideRun : (r.feed <= 0 && r.tail >= r.head - 1e-9)
        }
    }

    private mutating func doSplash() {
        pendingSplash = false
        let add = unpoured
        if add > 0.0005 && !calm {
            unpoured = 0
            // A stream still running takes the extra; otherwise a new one.
            if let i = pours.firstIndex(where: { $0.tail == nil && $0.emitted < $0.volume }) {
                pours[i].volume += add
                let left = pours[i].volume - pours[i].emitted
                pours[i].rate = max(pours[i].rate, left / K.pourMaxLeft)
            } else {
                let time = min(K.pourMaxTime, max(K.pourMinTime, K.pourMinTime + add * K.pourTimePerFill))
                pours.append(Pour(volume: add, rate: add / time))
            }
            return
        }
        guard !calm else { return }
        // Water taken out: the surface is disturbed, no bubbles.
        let s = 0.6
        let sgn: Double = random() < 0.5 ? -1 : 1
        vel[0] += sgn * 0.55 * s
        vel[1] += -0.25 * s
        vel[2] += -sgn * 0.18 * s
        let u0 = (random() - 0.5) * 0.5
        packets.append(Packet(u0: u0, a: 0.02 * s, t: 0))
    }

    /// xorshift32 in 0..<1: the same sequence as the prototype.
    private mutating func random() -> Double {
        seed ^= seed << 13
        seed ^= seed >> 17
        seed ^= seed << 5
        return Double(seed) / 4_294_967_296
    }
}

// MARK: - The bottle's shape

/// The open bottle's cavity as numbers, from the Blender profile
/// (ios/Scripts/water-bottle/bottle.py, `--mode profile`): the radius at
/// each height, and tables of where the surface stands for a volume and a
/// lean, so the water keeps its volume through the shoulder and neck.
///
/// Heights are shares of the fill height (0 the floor, 1 the brim), radii
/// shares of the body's cavity radius. A surface leaning at `tilt` is the
/// plane height = h + x * tan(tilt) / aspect, with x across in radii.
nonisolated enum WaterBottleShape {
    /// Cavity radius at the middle of each of 121 slabs from floor to brim.
    static let radii: [Double] = [
        0.92777, 0.96789, 0.98826, 0.99830, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000,
        1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000,
        1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000,
        1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000,
        1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000,
        1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000,
        1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000,
        1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000,
        1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 1.00000, 0.99848,
        0.99560, 0.99069, 0.98268, 0.97252, 0.95992, 0.94459, 0.92602, 0.90437, 0.87971, 0.85204,
        0.82132, 0.78814, 0.75345, 0.71858, 0.68585, 0.65864, 0.65068, 0.65068, 0.65068, 0.65068,
        0.65068, 0.65068, 0.65068, 0.65068, 0.65068, 0.65068, 0.65068, 0.65068, 0.65068, 0.65068,
        0.65068,
    ]

    /// Surface height at the axis for volumes 0, 1/48 ... 1 (49 columns) at
    /// leans 0, 0.05 ... 0.5 rad (11 rows), solved against `volume`.
    static let heights: [Double] = [
        -0.00000, 0.02040, 0.03918, 0.05782, 0.07646, 0.09511, 0.11375,
        0.13239, 0.15103, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61711, 0.63575,
        0.65440, 0.67304, 0.69168, 0.71032, 0.72897, 0.74767, 0.76673,
        0.78672, 0.80851, 0.83403, 0.86824, 0.91204, 0.95602, 1.00000,
        -0.01253, 0.02027, 0.03917, 0.05782, 0.07646, 0.09511, 0.11375,
        0.13239, 0.15103, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61711, 0.63575,
        0.65440, 0.67304, 0.69168, 0.71032, 0.72897, 0.74770, 0.76682,
        0.78686, 0.80872, 0.83430, 0.86844, 0.91204, 0.95602, 1.00803,
        -0.02513, 0.01977, 0.03911, 0.05782, 0.07646, 0.09511, 0.11375,
        0.13239, 0.15103, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61711, 0.63575,
        0.65440, 0.67304, 0.69168, 0.71032, 0.72899, 0.74783, 0.76709,
        0.78729, 0.80934, 0.83505, 0.86889, 0.91204, 0.95602, 1.01610,
        -0.03785, 0.01805, 0.03887, 0.05780, 0.07646, 0.09511, 0.11375,
        0.13239, 0.15103, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61711, 0.63575,
        0.65440, 0.67304, 0.69168, 0.71033, 0.72907, 0.74805, 0.76754,
        0.78801, 0.81036, 0.83629, 0.86961, 0.91204, 0.95602, 1.02425,
        -0.05077, 0.01499, 0.03827, 0.05769, 0.07646, 0.09511, 0.11375,
        0.13239, 0.15103, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61711, 0.63575,
        0.65440, 0.67304, 0.69168, 0.71037, 0.72922, 0.74840, 0.76819,
        0.78904, 0.81176, 0.83798, 0.87063, 0.91204, 0.95602, 1.03252,
        -0.06395, 0.01089, 0.03679, 0.05738, 0.07641, 0.09511, 0.11375,
        0.13239, 0.15103, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61711, 0.63575,
        0.65440, 0.67304, 0.69170, 0.71047, 0.72947, 0.74890, 0.76906,
        0.79036, 0.81355, 0.84008, 0.87198, 0.91205, 0.95602, 1.04096,
        -0.07747, 0.00595, 0.03442, 0.05661, 0.07622, 0.09509, 0.11375,
        0.13239, 0.15103, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61711, 0.63575,
        0.65440, 0.67305, 0.69177, 0.71065, 0.72987, 0.74960, 0.77017,
        0.79198, 0.81571, 0.84248, 0.87369, 0.91218, 0.95610, 1.04963,
        -0.09141, 0.00023, 0.03122, 0.05511, 0.07578, 0.09498, 0.11374,
        0.13239, 0.15103, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61711, 0.63575,
        0.65440, 0.67309, 0.69191, 0.71097, 0.73044, 0.75053, 0.77156,
        0.79391, 0.81822, 0.84515, 0.87575, 0.91259, 0.95656, 1.05856,
        -0.10588, -0.00620, 0.02727, 0.05287, 0.07478, 0.09467, 0.11368,
        0.13239, 0.15103, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61711, 0.63575,
        0.65442, 0.67320, 0.69216, 0.71144, 0.73123, 0.75173, 0.77325,
        0.79618, 0.82101, 0.84806, 0.87816, 0.91343, 0.95748, 1.06783,
        -0.12097, -0.01336, 0.02255, 0.04989, 0.07312, 0.09398, 0.11345,
        0.13235, 0.15103, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61711, 0.63577,
        0.65451, 0.67340, 0.69256, 0.71212, 0.73228, 0.75324, 0.77528,
        0.79880, 0.82404, 0.85119, 0.88089, 0.91483, 0.95887, 1.07750,
        -0.13681, -0.02132, 0.01707, 0.04617, 0.07077, 0.09269, 0.11294,
        0.13218, 0.15101, 0.16968, 0.18832, 0.20696, 0.22561, 0.24425,
        0.26289, 0.28154, 0.30018, 0.31882, 0.33746, 0.35611, 0.37475,
        0.39339, 0.41204, 0.43068, 0.44932, 0.46797, 0.48661, 0.50525,
        0.52389, 0.54254, 0.56118, 0.57982, 0.59847, 0.61712, 0.63584,
        0.65468, 0.67375, 0.69316, 0.71307, 0.73364, 0.75509, 0.77770,
        0.80175, 0.82730, 0.85455, 0.88396, 0.91683, 0.96074, 1.08764,
    ]
    private static let volumeSteps = 48
    private static let tiltSteps = 10
    private static let tiltStep = 0.05

    /// The share of the bottle that stays in at leans 0, 0.05 ... 0.5 rad,
    /// with the surface touching the lip on the low side.
    static let capacities: [Double] = [
        1.00000, 0.99614, 0.99226, 0.98833, 0.98435, 0.98029, 0.97612, 0.97182, 0.96730, 0.96190, 0.95485,
    ]

    /// Cavity radius at height `h`, in body cavity radii.
    static func radius(atHeight h: Double) -> Double {
        let n = radii.count
        let hh = h.isFinite ? h : 0
        let x = min(Double(n - 1), max(0, hh * Double(n) - 0.5))
        let i = min(n - 2, Int(x))
        let f = x - Double(i)
        return radii[i] + (radii[i + 1] - radii[i]) * f
    }

    /// Where the surface stands at the axis for `volume` (0...1) leaning at
    /// `tilt`, from the table.
    static func height(volume: Double, tilt: Double) -> Double {
        let t = tilt.isFinite ? abs(tilt) : 0
        let a = min(Double(tiltSteps), t / tiltStep)
        let j = min(tiltSteps - 1, Int(a))
        let fa = a - Double(j)
        let vv = volume.isFinite ? volume : 0
        let v = min(1, max(0, vv)) * Double(volumeSteps)
        let i = min(volumeSteps - 1, Int(v))
        let fv = v - Double(i)
        let row = volumeSteps + 1
        let a0 = heights[j * row + i]
        let a1 = heights[j * row + i + 1]
        let b0 = heights[(j + 1) * row + i]
        let b1 = heights[(j + 1) * row + i + 1]
        let lo = a0 + (a1 - a0) * fv
        let hi = b0 + (b1 - b0) * fv
        return lo + (hi - lo) * fa
    }

    /// The share of the bottle that stays in at `tilt`.
    static func capacity(tilt: Double) -> Double {
        let t = tilt.isFinite ? abs(tilt) : 0
        let a = min(Double(tiltSteps), t / tiltStep)
        let j = min(tiltSteps - 1, Int(a))
        let f = a - Double(j)
        return capacities[j] + (capacities[j + 1] - capacities[j]) * f
    }

    /// The volume under a surface standing at `h` at the axis and leaning
    /// at `tilt`, as a share of the bottle: each slab a disc of the cavity's
    /// radius, 64 columns across, each column's depth in its slab clamped to
    /// the slab. The same sum the tables were solved with; for the tests.
    static func volume(center h: Double, tilt: Double) -> Double {
        let n = radii.count
        let m = 64
        let rmax = radii.max() ?? 1
        let s = tan(tilt) / WaterPhysics.K.aspect
        let d = 1 / Double(n)
        var sum = 0.0
        var total = 0.0
        for i in 0..<n {
            let lo = Double(i) / Double(n)
            let r = radii[i]
            for j in 0..<m {
                let x = (Double(j) + 0.5) / Double(m) * 2 * rmax - rmax
                let c = 2 * max(0, r * r - x * x).squareRoot()
                sum += c * min(d, max(0, h + s * x - lo))
                total += c * d
            }
        }
        return total > 0 ? sum / total : 0
    }
}
