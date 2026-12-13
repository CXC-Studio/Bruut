import SwiftUI

// MARK: - Physics

/// The card that holds the bottle is itself a container: once the day's
/// water passes the goal, what runs out of the bottle's mouth floods the
/// card from the bottom up, behind the text, the bottle and the buttons.
/// Numbers only, stepped at a fixed 120 Hz like `WaterPhysics` and by the
/// same clock (`WaterScene`), so the tests can drive it.
///
/// Units are points: `depth` is the flood's mean depth, `width` the card's
/// width, `x` runs from 0 at the leading edge to 1 at the trailing edge.
/// How deep it gets follows `floodShare(forSurplus:)`. The surface leans
/// with gravity like the bottle's water (positive `tilt`: the trailing side
/// stands higher), limited only so a shallow flood never runs dry at one
/// end; a deep one leans freely and runs off the top of the card. A lean,
/// the slosh mode and the ripples all add nothing on average, so the
/// flood's area is `depth` times `width` however the phone is held.
nonisolated struct WaterPool: Sendable {
    nonisolated enum K {
        static let dt = 1.0 / 120
        static let maxGap = 0.05
        /// Depth follows its target critically damped: about 1.5 s to fill.
        static let depthOmega = 2.6
        static let calmOmega = 2.2
        /// The surface's lean: lazier than the bottle's, a wide shallow pan.
        static let tiltOmega = 5.0
        static let tiltZeta = 0.25
        static let maxTilt = 0.5
        /// The lean's rise across the card is at most this share of twice
        /// the depth: the deep side at most 1.85x, the shallow 0.15x.
        static let slopeShare = 0.85
        /// One standing slosh across the card, 0.9 Hz, as a share of depth
        /// up to `modeReach` points of it: a deep flood swishes, it does
        /// not slam.
        static let modeOmega = 2 * Double.pi * 0.9
        static let modeZeta = 0.12
        static let maxMode = 0.12
        static let modeReach = 60.0
        /// Ripples where water lands: speed in widths/s, wavenumber per
        /// width, width, decay per second.
        static let packetSpeed = 0.55
        static let packetK = 38.0
        static let packetWidth = 0.05
        static let packetDecay = 1.4
        /// Slosh kick per radian of sudden lean.
        static let shakeGain = 2.4
        /// Below these the pool counts as still.
        static let restDepth = 0.02
        static let restVelocity = 0.05
        static let restMode = 0.01
        /// How long the overflow takes to run from the mouth to the foot,
        /// seconds: the flood starts to rise after this (less when it
        /// already stands up the bottle).
        static let arrival = 1.25
        /// Height of the flood as a share of the card's: `floodBase` for
        /// the first sip past the goal, then `floodPerGoal` more for each
        /// goal's worth over, so 150% is about a quarter, 200% about half
        /// and 300% full to the top. It keeps rising past full, to
        /// `floodMax`, so a full card stays full when the phone leans.
        static let floodBase = 0.04
        static let floodPerGoal = 0.48
        static let floodMax = 1.35
    }

    nonisolated struct Packet: Sendable, Equatable {
        var x0: Double
        var a: Double
        var t: Double
    }

    private(set) var depth: Double
    private(set) var depthVelocity: Double = 0
    private(set) var target: Double
    /// Seconds left before a rise starts.
    private(set) var delay: Double = 0
    /// The card's width in points.
    var width: Double
    /// Where the bottle stands, 0...1: arriving water lands there.
    var source: Double = 0.2
    /// Reduce Motion: the depth eases, nothing else moves.
    var calm: Bool
    private(set) var tilt: Double = 0
    private(set) var tiltVelocity: Double = 0
    private(set) var tiltTarget: Double = 0
    private(set) var mode: Double = 0
    private(set) var modeVelocity: Double = 0
    private(set) var packets: [Packet] = []
    private var pendingArrival = false
    private var lastTime: Double?
    private var accumulator: Double = 0
    private var seed: UInt32 = 0x2545_F491

    init(depth: Double = 0, width: Double = 300, calm: Bool = false) {
        let d = depth.isFinite ? max(0, depth) : 0
        self.depth = d
        self.target = d
        self.width = max(1, width)
        self.calm = calm
    }

    /// The flood's height as a share of the card's for a day `surplus` past
    /// the goal (0.5 at 150%): 0 at or under the goal, then
    /// 0.04 + 0.48 x surplus, up to `K.floodMax` (1 is the top of the card).
    static func floodShare(forSurplus surplus: Double) -> Double {
        guard surplus.isFinite, surplus > 0.0005 else { return 0 }
        return min(K.floodMax, K.floodBase + K.floodPerGoal * surplus)
    }

    /// The flood's mean depth in points in a card `height` points tall.
    static func depth(forSurplus surplus: Double, height: Double) -> Double {
        floodShare(forSurplus: surplus) * max(0, height)
    }

    // MARK: Inputs

    /// Fills or drains to `depth`. A rise waits `delay` seconds (the water
    /// is still running down the bottle) and then lands with a ripple; a
    /// fall starts at once.
    mutating func setTarget(_ depth: Double, delay: Double) {
        let d = depth.isFinite ? max(0, depth) : 0
        if d > target + 1e-9 {
            self.delay = max(self.delay, max(0, delay))
            pendingArrival = !calm
        } else {
            self.delay = 0
        }
        target = d
    }

    /// Straight to `depth`, everything still.
    mutating func snap(to depth: Double) {
        let d = depth.isFinite ? max(0, depth) : 0
        self.depth = d
        target = d
        depthVelocity = 0
        delay = 0
        tilt = 0
        tiltVelocity = 0
        tiltTarget = 0
        mode = 0
        modeVelocity = 0
        packets = []
        pendingArrival = false
    }

    /// Steers the surface's lean toward `angle` (the same angle the bottle's
    /// water takes), softly limited; a sudden change sloshes it.
    mutating func setTiltTarget(_ angle: Double) {
        if calm || !angle.isFinite {
            tiltTarget = 0
            return
        }
        let soft = K.maxTilt * tanh(angle / K.maxTilt)
        let d = soft - tiltTarget
        let kick = max(0, abs(d) - 0.02) * K.shakeGain
        if kick > 0 { modeVelocity += kick * (d > 0 ? 1 : -1) }
        tiltTarget = soft
    }

    /// Water lands at `x` (0...1): a ripple and a little slosh.
    mutating func splash(at x: Double, strength: Double) {
        guard !calm else { return }
        let s = max(0, min(2, strength))
        packets.append(Packet(x0: min(1, max(0, x)), a: 1.2 * s, t: 0))
        modeVelocity += 0.25 * s * (random() < 0.5 ? -1 : 1)
    }

    // MARK: Reading

    /// How much higher the trailing side stands than the leading side,
    /// points, from the lean, limited by the depth.
    var rise: Double {
        let lim = 2 * K.slopeShare * depth
        return min(lim, max(-lim, tan(tilt) * width))
    }

    /// Depth in points at `x` (0...1), never below 0.
    func surface(at x: Double) -> Double {
        var e = rise * (x - 0.5) + mode * min(depth, K.modeReach) * cos(.pi * x)
        for p in packets {
            let env = p.a * exp(-K.packetDecay * p.t)
            let front = K.packetSpeed * p.t
            // The packet and its reflections off both sides of the card.
            for src in [p.x0, -p.x0, 2 - p.x0] {
                let d = abs(x - src) - front
                let w = d / K.packetWidth
                e += env * exp(-(w * w)) * cos(K.packetK * d)
            }
        }
        return max(0, depth + e)
    }

    /// The pool's cross-section in square points, summed across the card.
    func area(samples: Int = 400) -> Double {
        guard samples > 0 else { return 0 }
        var sum = 0.0
        for i in 0..<samples {
            sum += surface(at: (Double(i) + 0.5) / Double(samples))
        }
        return sum / Double(samples) * width
    }

    var isAtRest: Bool {
        if delay > 0 || pendingArrival { return false }
        if abs(depth - target) > K.restDepth || abs(depthVelocity) > K.restVelocity { return false }
        if abs(tilt - tiltTarget) > 0.002 || abs(tiltVelocity) > 0.005 { return false }
        if abs(mode) > K.restMode || abs(modeVelocity) > K.restMode * 4 { return false }
        return packets.isEmpty
    }

    // MARK: Time

    mutating func resetClock() {
        lastTime = nil
        accumulator = 0
    }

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

    mutating func step(_ dt: Double) {
        if delay > 0 {
            delay = max(0, delay - dt)
        } else {
            if pendingArrival {
                pendingArrival = false
                splash(at: source, strength: 1)
            }
            let w = calm ? K.calmOmega : K.depthOmega
            let a = -w * w * (depth - target) - 2 * w * depthVelocity
            depthVelocity += a * dt
            depth += depthVelocity * dt
            if depth < 0 {
                depth = 0
                depthVelocity = 0
            }
        }
        let tt = calm ? 0 : tiltTarget
        let ta = -(K.tiltOmega * K.tiltOmega) * (tilt - tt) - 2 * K.tiltZeta * K.tiltOmega * tiltVelocity
        tiltVelocity += ta * dt
        tilt += tiltVelocity * dt
        tilt = min(K.maxTilt, max(-K.maxTilt, tilt))
        if calm {
            mode = 0
            modeVelocity = 0
            packets = []
            return
        }
        let ma = -(K.modeOmega * K.modeOmega) * mode - 2 * K.modeZeta * K.modeOmega * modeVelocity
        modeVelocity += ma * dt
        mode += modeVelocity * dt
        mode = min(K.maxMode, max(-K.maxMode, mode))
        for i in packets.indices { packets[i].t += dt }
        packets.removeAll { $0.a * exp(-K.packetDecay * $0.t) <= 0.02 }
    }

    private mutating func settle() {
        depth = target
        depthVelocity = 0
        tilt = calm ? 0 : tiltTarget
        tiltVelocity = 0
        mode = 0
        modeVelocity = 0
    }

    private mutating func random() -> Double {
        seed ^= seed << 13
        seed ^= seed >> 17
        seed ^= seed << 5
        return Double(seed) / 4_294_967_296
    }
}

// MARK: - Drawing

/// Draws the pool across the bottom of `size`: the same water as in the
/// bottle (bright blue at the top, deeper below, lighter where the card's
/// walls bend the light), the top of the pool seen from a little above, and
/// a bright waterline. The caller clips it to the card's shape.
nonisolated enum WaterPoolRenderer {
    private static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> Color {
        Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: max(0, min(1, a)))
    }

    static func draw(_ pool: WaterPool, in context: inout GraphicsContext, size: CGSize) {
        guard pool.depth > 0.3 || !pool.packets.isEmpty, size.width > 0, size.height > 0 else { return }
        var ctx = context
        let w = size.width, h = size.height
        let n = 48
        var pts: [CGPoint] = []
        pts.reserveCapacity(n + 1)
        for i in 0...n {
            let x = Double(i) / Double(n)
            pts.append(CGPoint(x: CGFloat(x) * w, y: h - CGFloat(pool.surface(at: x))))
        }
        let top = pts.map { $0.y }.min() ?? h
        guard top < h - 0.2 else { return }

        var body = Path()
        body.move(to: pts[0])
        for p in pts { body.addLine(to: p) }
        body.addLine(to: CGPoint(x: w, y: h + 2))
        body.addLine(to: CGPoint(x: 0, y: h + 2))
        body.closeSubpath()
        ctx.fill(body, with: .linearGradient(Gradient(stops: [
            .init(color: rgb(38, 132, 250, 0.40), location: 0),
            .init(color: rgb(20, 92, 228, 0.48), location: 0.5),
            .init(color: rgb(10, 46, 150, 0.58), location: 1),
        ]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: h)))

        do {
            var inner = ctx
            inner.clip(to: body)
            let span = Path(CGRect(x: 0, y: top - 2, width: w, height: h - top + 4))
            // Light coming in through the surface.
            inner.fill(span, with: .linearGradient(Gradient(stops: [
                .init(color: rgb(90, 176, 255, 0.16), location: 0),
                .init(color: rgb(90, 176, 255, 0), location: 1),
            ]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + 10)))
            // The card's sides bend the light: lighter toward both ends.
            inner.blendMode = .screen
            let edge = min(0.2, 24 / w)
            inner.fill(span, with: .linearGradient(Gradient(stops: [
                .init(color: rgb(56, 150, 255, 0.45), location: 0),
                .init(color: rgb(56, 150, 255, 0), location: edge),
                .init(color: rgb(56, 150, 255, 0), location: 1 - edge),
                .init(color: rgb(56, 150, 255, 0.45), location: 1),
            ]), startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: w, y: 0)))
            // Under the bottle: light through its glass base, softly.
            var glow = inner
            glow.translateBy(x: CGFloat(pool.source) * w, y: h - CGFloat(pool.surface(at: pool.source)))
            glow.scaleBy(x: 1, y: 0.4)
            glow.fill(Path(CGRect(x: -80, y: -120, width: 160, height: 240)), with: .radialGradient(Gradient(stops: [
                .init(color: rgb(140, 210, 255, 0.22), location: 0),
                .init(color: rgb(140, 210, 255, 0.08), location: 0.6),
                .init(color: rgb(140, 210, 255, 0), location: 1),
            ]), center: .zero, startRadius: 0, endRadius: 70))
        }

        // The top of the pool, seen from a little above.
        let band = min(3.2, CGFloat(pool.depth) * 0.35)
        var surf = Path()
        surf.move(to: CGPoint(x: pts[0].x, y: pts[0].y - band))
        for p in pts { surf.addLine(to: CGPoint(x: p.x, y: p.y - band)) }
        for i in stride(from: n, through: 0, by: -1) { surf.addLine(to: pts[i]) }
        surf.closeSubpath()
        ctx.fill(surf, with: .linearGradient(Gradient(stops: [
            .init(color: rgb(110, 176, 250, 0.22), location: 0),
            .init(color: rgb(16, 52, 120, 0.30), location: 1),
        ]), startPoint: CGPoint(x: 0, y: top - band), endPoint: CGPoint(x: 0, y: top + band)))
        var far = Path()
        far.move(to: CGPoint(x: pts[0].x, y: pts[0].y - band))
        for p in pts { far.addLine(to: CGPoint(x: p.x, y: p.y - band)) }
        ctx.stroke(far, with: .color(rgb(190, 226, 255, 0.30)), style: StrokeStyle(lineWidth: 0.6, lineJoin: .round))
        var near = Path()
        near.move(to: pts[0])
        for p in pts { near.addLine(to: p) }
        ctx.stroke(near, with: .linearGradient(Gradient(stops: [
            .init(color: rgb(206, 234, 255, 0.45), location: 0),
            .init(color: rgb(206, 234, 255, 0.85), location: 0.35),
            .init(color: rgb(206, 234, 255, 0.40), location: 1),
        ]), startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: w, y: 0)),
                   style: StrokeStyle(lineWidth: 1, lineJoin: .round))
    }
}
