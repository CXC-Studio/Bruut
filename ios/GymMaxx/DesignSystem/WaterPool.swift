import SwiftUI

// MARK: - Physics

/// Water standing on the floor of the card that holds the bottle, once the
/// day's water passes the goal: what ran out of the bottle's mouth and down
/// its outside collects here. Numbers only, stepped at a fixed 120 Hz like
/// `WaterPhysics`, so the tests can drive it.
///
/// Units are points: `depth` is the pool's mean depth, `width` the card's
/// width, `x` runs from 0 at the leading edge to 1 at the trailing edge.
/// The surface leans with gravity (positive `tilt`: the trailing side
/// stands higher), limited so the shallow side never runs dry and the deep
/// side never climbs past about 1.85 times the mean, which keeps it well
/// below the card's text. A lean, the slosh mode and the ripples all add
/// nothing on average, so the pool's area is `depth` times `width` however
/// the phone is held.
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
        /// One standing slosh across the card, 0.9 Hz, as a share of depth.
        static let modeOmega = 2 * Double.pi * 0.9
        static let modeZeta = 0.12
        static let maxMode = 0.12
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
        /// seconds: the pool starts to rise after this.
        static let arrival = 1.25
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

    /// The pool's depth for a day `surplus` past the goal (0.12 at 112%):
    /// none at or under the goal, then from 35% of `maxDepth` for the first
    /// sip over to all of it at twice the goal and beyond.
    static func depth(forSurplus surplus: Double, maxDepth: Double) -> Double {
        guard surplus.isFinite, surplus > 0.0005 else { return 0 }
        return maxDepth * (0.35 + 0.65 * min(1, surplus))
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
        packets.append(Packet(x0: min(1, max(0, x)), a: 0.35 * s, t: 0))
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
        var e = rise * (x - 0.5) + mode * depth * cos(.pi * x)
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

// MARK: - Views

/// The pool on the floor of the tracker's bottle card, filling the card
/// and drawn over its bottom edge (the caller clips it to the card's shape
/// and keeps text clear of the bottom `maxDepth * 1.9` points). Past the
/// goal it rises while the overflow arrives, about 1.25 s after the bottle
/// runs over, to a depth that grows with the surplus; it leans and sloshes
/// with the phone like the bottle's water, then goes still. Dry at or under
/// the goal.
///
/// Redraws only while it moves, at most 60 a second, and only on screen
/// with the app active. Device motion is shared with the bottle and stops
/// with the view. Reduce Motion: it eases to depth and lies flat; UI tests
/// get the final depth at once. Hidden from VoiceOver: the card's text says
/// how far past the goal the day is.
struct WaterPoolView: View {
    /// How far past the goal the day is: 0.12 at 112%. 0 or less: dry.
    let surplus: Double
    /// Where the bottle stands, points from the leading edge.
    var source: CGFloat = 80
    var maxDepth: Double = 26
    var tiltEnabled = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var box: WaterPoolBox
    @State private var running = false
    @State private var onScreen = true

    init(surplus: Double, source: CGFloat = 80, maxDepth: Double = 26, tiltEnabled: Bool = true) {
        self.surplus = surplus
        self.source = source
        self.maxDepth = maxDepth
        self.tiltEnabled = tiltEnabled
        _box = State(initialValue: WaterPoolBox(depth: WaterPool.depth(forSurplus: surplus, maxDepth: maxDepth)))
    }

    private var targetDepth: Double { WaterPool.depth(forSurplus: surplus, maxDepth: maxDepth) }
    private var live: Bool { onScreen && scenePhase == .active }
    private var usesMotion: Bool {
        tiltEnabled && surplus > 0 && !reduceMotion && !Motion.uiTesting && live
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !(running && live))) { timeline in
            let pool = box.frame(at: timeline.date)
            Canvas { ctx, size in
                WaterPoolRenderer.draw(pool, in: &ctx, size: size)
            }
            .onChange(of: timeline.date) {
                if box.pool.isAtRest { running = false }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            box.pool.width = max(1, Double(width))
            box.pool.source = width > 0 ? Double(source / width) : 0.2
        }
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .onChange(of: live) { _, isLive in
            if isLive { box.pool.resetClock() }
        }
        .onChange(of: reduceMotion, initial: true) { _, calm in
            box.pool.calm = calm
            if calm {
                box.pool.setTiltTarget(0)
                wake()
            }
        }
        .onChange(of: targetDepth) { old, new in
            if Motion.uiTesting {
                box.pool.snap(to: new)
                return
            }
            box.pool.setTarget(new, delay: new > old ? WaterPool.K.arrival : 0)
            wake()
        }
        .task(id: usesMotion) {
            guard usesMotion else { return }
            await followGravity()
        }
    }

    private func wake() {
        if !running { box.pool.resetClock() }
        running = true
    }

    /// Low-passed gravity from the shared sensor while this task lives:
    /// 60 reads a second while the pool moves, 20 while it rests.
    private func followGravity() async {
        let sensor = TiltSensor.shared
        guard sensor.start() else { return }
        defer {
            sensor.stop()
            if box.steer(toward: 0) { wake() }
        }
        while !Task.isCancelled {
            if let g = sensor.gravity() {
                let angle = WaterPhysics.surfaceAngle(gravityX: g.x, gravityY: g.y)
                if box.steer(toward: angle) { wake() }
            }
            let resting = box.pool.isAtRest
            try? await Task.sleep(for: .milliseconds(resting ? 50 : 16))
        }
    }
}

/// The Home card's pool: a thin, still line of water along the card's
/// floor past the goal, drawn once, no timeline and no motion.
struct WaterPoolStill: View {
    let surplus: Double
    var maxDepth: Double = 7

    var body: some View {
        let depth = WaterPool.depth(forSurplus: surplus, maxDepth: maxDepth)
        Canvas { ctx, size in
            let pool = WaterPool(depth: depth, width: Double(size.width))
            WaterPoolRenderer.draw(pool, in: &ctx, size: size)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Holds the pool across redraws; not observable, like `WaterBox`.
final class WaterPoolBox {
    var pool: WaterPool

    init(depth: Double) {
        pool = WaterPool(depth: depth)
    }

    func frame(at date: Date) -> WaterPool {
        pool.advance(to: date.timeIntervalSinceReferenceDate)
        return pool
    }

    /// Steers the lean unless it is within the dead band. True when
    /// something changed.
    func steer(toward angle: Double) -> Bool {
        let lim = WaterPool.K.maxTilt
        let soft = lim * tanh(angle / lim)
        guard abs(soft - pool.tiltTarget) > 0.008 else { return false }
        pool.setTiltTarget(angle)
        return true
    }
}
