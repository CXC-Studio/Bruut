import Foundation

/// The water bottle's liquid, as numbers only: no drawing, no SwiftUI. A
/// value type stepped at a fixed 120 Hz, so it behaves the same at any frame
/// rate and the tests can drive it directly.
///
/// Units. `level` and bubble heights are shares of the fill height (0 is the
/// bottle's floor, 1 the full line). Surface displacements and drop heights
/// are shares of the cavity radius. `u` runs from -1 at the left wall to 1 at
/// the right. `tilt` is the surface angle in radians, positive when the
/// right side stands higher on screen.
///
/// What moves:
/// - the level follows `target` on a near-critically damped spring, so taps
///   during a rise catch up smoothly and never restart;
/// - the surface angle follows the tilt target (from gravity) on a lightly
///   damped spring: it leans with inertia and rocks a little as it settles;
/// - three standing slosh modes (the cosine modes of a box of water, which
///   keep the surface square to the walls) plus travelling ripple packets
///   that reflect off the walls; all decay in about two seconds;
/// - a few bubbles and a small splash crown on an add, a ring ripple and a
///   brief brightening of the surface highlight on the goal.
///
/// Constants were tuned against frame strips of the HTML prototype that
/// shares this code line for line (see ios/Scripts/water-bottle/README.md).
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
        /// Extra headroom, in cavity radii, the tilt may use past the floor
        /// or the full line before it is clamped.
        static let tiltSlack = 0.22
        /// Fill height over cavity radius, from the bottle's profile:
        /// (223.545 - 99.448) / 43.8.
        static let aspect = 2.833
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

    // MARK: State

    private(set) var level: Double
    private(set) var levelVelocity: Double = 0
    private(set) var target: Double
    private(set) var tilt: Double = 0
    private(set) var tiltVelocity: Double = 0
    private(set) var tiltTarget: Double = 0
    private(set) var amp: [Double] = [0, 0, 0]
    private(set) var vel: [Double] = [0, 0, 0]
    private(set) var packets: [Packet] = []
    private(set) var bubbles: [Bubble] = []
    private(set) var drops: [Drop] = []
    private(set) var glintTime: Double?
    /// Reduce Motion: the level eases, nothing else moves.
    var calm: Bool
    private var pendingSplash = false
    private var lastTime: Double?
    private var accumulator: Double = 0
    private var seed: UInt32 = 0x9E37_79B9

    init(level: Double = 0, calm: Bool = false) {
        let l = min(1, max(0, level))
        self.level = l
        self.target = l
        self.calm = calm
    }

    // MARK: Inputs

    /// The fill to rise or fall to, 0...1. The level keeps its speed, so a
    /// second tap mid-rise just moves the goal.
    mutating func setTarget(_ fill: Double) {
        target = min(1, max(0, fill))
    }

    /// Jumps straight to `fill` with everything still: first appearance,
    /// UI tests.
    mutating func snap(to fill: Double) {
        let f = min(1, max(0, fill))
        target = f
        level = f
        levelVelocity = 0
        tilt = 0
        tiltVelocity = 0
        tiltTarget = 0
        amp = [0, 0, 0]
        vel = [0, 0, 0]
        packets = []
        bubbles = []
        drops = []
        glintTime = nil
        pendingSplash = false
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
        if calm {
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

    /// Water went in or out: on the next step the surface is disturbed in
    /// proportion to the change still to come (call `setTarget` first or
    /// after; both orders work).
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

    // MARK: Reading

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

    /// The most the surface may lean at the current level: less near empty
    /// and near full, so the water never shows the floor bare or climbs
    /// far into the shoulder.
    var tiltLimit: Double {
        let head = min(level, 1 - level) * K.aspect + K.tiltSlack
        return min(K.maxTilt, atan(head))
    }

    /// Nothing is moving and nothing is about to: the view can stop
    /// redrawing.
    var isAtRest: Bool {
        if pendingSplash { return false }
        if abs(level - target) > 0.0005 || abs(levelVelocity) > 0.002 { return false }
        let lim = tiltLimit
        let tt = min(lim, max(-lim, tiltTarget))
        if abs(tilt - tt) > 0.002 || abs(tiltVelocity) > 0.005 { return false }
        for i in 0..<3 where abs(amp[i]) > K.restAmp || abs(vel[i]) > K.restVel {
            return false
        }
        return packets.isEmpty && bubbles.isEmpty && drops.isEmpty && glintTime == nil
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

        // Level.
        let w = calm ? K.calmOmega : K.levelOmega
        let z = calm ? 1.0 : K.levelZeta
        let acc = -w * w * (level - target) - 2 * z * w * levelVelocity
        levelVelocity += acc * dt
        level += levelVelocity * dt

        // Surface angle.
        let lim = tiltLimit
        let tt = min(lim, max(-lim, tiltTarget))
        let ta = -(K.tiltOmega * K.tiltOmega) * (tilt - tt) - 2 * K.tiltZeta * K.tiltOmega * tiltVelocity
        tiltVelocity += ta * dt
        tilt += tiltVelocity * dt
        tilt = min(K.maxTilt, max(-K.maxTilt, tilt))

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
        bubbles.removeAll { $0.y >= surfaceNow.level + surfaceNow.surface(at: $0.u) / K.aspect }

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

        // Glint.
        if let t = glintTime {
            glintTime = t + dt > 2.0 ? nil : t + dt
        }
    }

    // MARK: Private

    private mutating func settle() {
        level = target
        levelVelocity = 0
        let lim = tiltLimit
        tilt = min(lim, max(-lim, tiltTarget))
        tiltVelocity = 0
        amp = [0, 0, 0]
        vel = [0, 0, 0]
    }

    private mutating func doSplash() {
        pendingSplash = false
        guard !calm else { return }
        let d = target - level
        let adding = d >= -0.0005
        let s = max(0.35, min(1.4, abs(d) / 0.12))
        let sgn: Double = random() < 0.5 ? -1 : 1
        vel[0] += sgn * 0.55 * s
        vel[1] += (adding ? 0.45 : -0.25) * s
        vel[2] += -sgn * 0.18 * s
        let u0 = (random() - 0.5) * 0.5
        packets.append(Packet(u0: u0, a: (adding ? 0.035 : 0.02) * s, t: 0))
        guard adding else { return }
        let nb = min(9, Int((3 + 4 * s).rounded()))
        for _ in 0..<nb {
            let u = u0 + (random() - 0.5) * 0.7
            let y = max(0, level - (0.08 + random() * 0.35) * max(0.3, level))
            let r = 0.5 + random() * 1.1
            let v = K.bubbleRiseMin + random() * (K.bubbleRiseMax - K.bubbleRiseMin)
            let phase = random() * 6.28
            let delay = random() * 0.35
            bubbles.append(Bubble(u: u, y: y, r: r, v: v, phase: phase, delay: delay))
        }
        let nd = Int((2 + 2 * s).rounded())
        for _ in 0..<nd {
            let u = u0 + (random() - 0.5) * 0.12
            let vu = (random() - 0.5) * 0.9
            let vh = 1.2 + random() * 1.0 * s
            let delay = random() * 0.06
            drops.append(Drop(u: u, h: 0, vu: vu, vh: vh, delay: delay))
        }
    }

    /// xorshift32 in 0..<1: the same sequence as the prototype, so the
    /// splash looks as it did in the frame strips.
    private mutating func random() -> Double {
        seed ^= seed << 13
        seed ^= seed >> 17
        seed ^= seed << 5
        return Double(seed) / 4_294_967_296
    }
}
