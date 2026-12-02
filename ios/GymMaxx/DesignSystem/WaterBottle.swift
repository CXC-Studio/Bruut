import SwiftUI

// MARK: - The bottle

/// An open glass bottle with a heavy base and a rolled lip, holding water
/// that pours in from above, rises, ripples, sloshes and settles, stays
/// level with the world when the phone tilts, and runs over the rim when
/// the day's water passes the goal.
///
/// How it is drawn. Four layers in a fixed 5:12 box (100 x 240 design
/// units, 1 unit = 1 mm of an 88 mm wide glass):
/// 1. `WaterBottleBack`: the far half of the glass and of its rim, rendered
///    in Cycles with transparent film (ios/Scripts/water-bottle).
/// 2. The water, drawn every frame in a `Canvas` from `WaterPhysics`,
///    clipped to the cavity exported from the same Blender profile, so the
///    water meets the glass exactly; and the stream pouring in through the
///    mouth.
/// 3. `WaterBottleFront`: the near half of the glass with its reflections,
///    wall thickness, rim and etched scale.
/// 4. Water on the outside: the film over the front of the rim when it runs
///    over, and the runs and drops sliding down the glass.
/// Both sizes use the same images, so the Home card and the tracker show
/// the same bottle. Compact skips the caustics and the finest bubbles, never
/// reads motion and never drips on its own.
///
/// Past the goal the glass is brim full: the surplus runs over the rim when
/// it is poured, then the glass settles to a still, brimming surface, with
/// a drop down the outside and a glint along the rim now and then (a few
/// times, then it stays still). What runs over is only drawn: the log is
/// never touched here, and the numbers beside the bottle show the real
/// total.
///
/// Redraws happen only while something moves, at most 60 a second: the
/// timeline pauses when the water is at rest, when the view is off screen
/// or scrolled away, and when the app is not active. Device motion runs
/// only for a visible hero bottle with tilt on, Reduce Motion off and a
/// sensor present (not in the Simulator), and stops with the bottle. Under
/// Reduce Motion the level eases with no stream, slosh, ripple, bubbles,
/// runs or tilt; UI tests (-uiTesting) get a still bottle at once.
///
/// Hidden from VoiceOver unless you give it a label with
/// `bottleAccessibilityLabel(_:)`. No tap handling of its own; nothing is
/// drawn outside its bounds.
struct WaterBottleView: View {
    enum Style: Sendable { case compact, hero }

    private let fill: Double
    private let style: Style
    private let disturbance: Int
    private let celebrate: Int
    private let tiltEnabled: Bool
    private var label: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var box: WaterBox
    @State private var running = false
    @State private var onScreen = true

    /// - Parameters:
    ///   - fill: the day's share of the goal, uncapped: 0.4 is 40%, 1.12 is
    ///     112%, brim full and running over. Negative reads as 0.
    ///   - style: `.hero` for the tracker, `.compact` for the Home card.
    ///   - disturbance: bump on each add or remove. An add pours in from
    ///     the top; a removal ripples the surface.
    ///   - celebrate: bump when the goal is first reached.
    ///   - tiltEnabled: let the water follow the phone's tilt (hero only).
    init(fill: Double,
         style: Style = .hero,
         disturbance: Int = 0,
         celebrate: Int = 0,
         tiltEnabled: Bool = true) {
        let clean = fill.isFinite ? max(0, fill) : 0
        self.fill = clean
        self.style = style
        self.disturbance = disturbance
        self.celebrate = celebrate
        self.tiltEnabled = tiltEnabled
        _box = State(initialValue: WaterBox(fill: clean))
    }

    /// Makes the bottle one VoiceOver element with this label (nil hides it,
    /// the default). The numbers belong in the label, since the picture
    /// alone says nothing to VoiceOver.
    func bottleAccessibilityLabel(_ label: String?) -> WaterBottleView {
        var copy = self
        copy.label = label
        return copy
    }

    private var live: Bool { onScreen && scenePhase == .active }
    private var animates: Bool { !reduceMotion && !Motion.uiTesting }
    private var usesMotion: Bool {
        style == .hero && tiltEnabled && animates && live
    }
    /// The occasional drop down the outside while past the goal.
    private var drips: Bool {
        style == .hero && fill > 1 && animates && live
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !(running && live))) { timeline in
            let sim = box.frame(at: timeline.date)
            layers(sim)
                .onChange(of: timeline.date) {
                    if box.sim.isAtRest { running = false }
                }
        }
        .aspectRatio(WaterBottleGeometry.aspect, contentMode: .fit)
        .clipped()
        .modifier(BottleAccessibility(label: label))
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .onScrollVisibilityChange(threshold: 0.01) { visible in onScreen = visible }
        .onChange(of: live) { _, isLive in
            // Coming back: start the clock fresh rather than catch up.
            if isLive { box.sim.resetClock() }
        }
        .onChange(of: reduceMotion, initial: true) { _, calm in
            box.sim.calm = calm
            if calm {
                box.sim.setTiltTarget(0)
                wake()
            }
        }
        .onChange(of: fill) { _, new in
            if Motion.uiTesting {
                box.sim.snap(to: new)
                return
            }
            box.sim.setTarget(new)
            wake()
        }
        .onChange(of: disturbance) { old, new in
            guard new != old, !Motion.uiTesting else { return }
            box.sim.splash()
            wake()
        }
        .onChange(of: celebrate) { old, new in
            guard new > old, !Motion.uiTesting else { return }
            box.sim.celebrate()
            wake()
        }
        .task(id: usesMotion) {
            guard usesMotion else { return }
            await followGravity()
        }
        .task(id: drips) {
            guard drips else { return }
            await dripNowAndThen()
        }
    }

    private func layers(_ sim: WaterPhysics) -> some View {
        let compact = style == .compact
        return ZStack {
            Image(WaterBottleGeometry.backImage)
                .resizable()
                .interpolation(.high)
            Canvas { ctx, size in
                WaterLiquidRenderer.draw(sim, in: &ctx, size: size, compact: compact)
            }
            Image(WaterBottleGeometry.frontImage)
                .resizable()
                .interpolation(.high)
            Canvas { ctx, size in
                WaterSpillRenderer.draw(sim, in: &ctx, size: size, compact: compact)
            }
        }
    }

    /// Starts the timeline if it was resting.
    private func wake() {
        if !running { box.sim.resetClock() }
        running = true
    }

    /// Reads low-passed gravity while this task lives (it is cancelled when
    /// the bottle leaves the screen or the app goes inactive) and steers the
    /// surface: 60 times a second while the water moves, 20 while it rests,
    /// with the sensor slowed to match. Small changes inside a dead band are
    /// ignored, so a phone held still lets the timeline pause.
    private func followGravity() async {
        let sensor = TiltSensor.shared
        guard sensor.start() else { return }
        defer {
            sensor.stop()
            // Upright again for next time; it settles when next on screen.
            if box.steer(toward: 0) { wake() }
        }
        while !Task.isCancelled {
            if let g = sensor.gravity() {
                let angle = WaterPhysics.surfaceAngle(gravityX: g.x, gravityY: g.y)
                if box.steer(toward: angle) { wake() }
            }
            let resting = box.sim.isAtRest
            sensor.prefer(fast: !resting)
            try? await Task.sleep(for: .milliseconds(resting ? 50 : 16))
        }
    }

    /// Past the goal: a drop down the outside every five to eight seconds,
    /// six times, then the bottle stays still. The timeline runs only while
    /// a drop moves.
    private func dripNowAndThen() async {
        for i in 0..<6 {
            try? await Task.sleep(for: .seconds(4.5 + Double(i % 3) * 1.5))
            if Task.isCancelled { return }
            box.sim.drip()
            wake()
        }
    }
}

/// Hides the bottle from VoiceOver, or makes it one labelled element.
private struct BottleAccessibility: ViewModifier {
    let label: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let label {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
        } else {
            content.accessibilityHidden(true)
        }
    }
}

/// Holds the simulation across redraws. Not observable on purpose: the
/// timeline drives redraws, and stepping it while the body is evaluated
/// must not invalidate the view.
final class WaterBox {
    var sim: WaterPhysics

    init(fill: Double) {
        sim = WaterPhysics(level: fill)
    }

    /// Advances to `date` and returns the state to draw.
    func frame(at date: Date) -> WaterPhysics {
        sim.advance(to: date.timeIntervalSinceReferenceDate)
        return sim
    }

    /// Steers the surface toward `angle` unless it is already within the
    /// dead band (about half a degree). True when something changed.
    func steer(toward angle: Double) -> Bool {
        let lim = WaterPhysics.K.maxTilt
        let soft = lim * tanh(angle / lim)
        guard abs(soft - sim.tiltTarget) > 0.008 else { return false }
        sim.setTiltTarget(angle)
        return true
    }
}

// MARK: - Geometry

/// The glass's geometry in the design box, from the Blender profile
/// (ios/Scripts/water-bottle/bottle.py, `--mode profile`). Keep in step
/// with the images: if the profile changes, re-render and regenerate these
/// numbers and `WaterPhysics.K`'s geometry.
nonisolated enum WaterBottleGeometry {
    static let backImage = "WaterBottleBack"
    static let frontImage = "WaterBottleFront"

    /// Width over height of the box and the images.
    static let aspect: CGFloat = 100.0 / 240.0
    static let boxWidth: CGFloat = 100
    static let boxHeight: CGFloat = 240
    /// Bottle axis.
    static let centerX: CGFloat = 50
    /// Cavity (inside wall) radius, the outside of the wall, and the
    /// rolled lip.
    static let cavityRadius: CGFloat = 41.6
    static let outerRadius: CGFloat = 44
    static let lipRadius: CGFloat = 45
    /// Ellipse ratio ry/rx: the camera's elevation, sin(8.6 degrees), and
    /// the cosine that shortens heights.
    static let ellipse: CGFloat = 0.15
    static let cosElevation: CGFloat = 0.988686
    /// Screen y of the axis at height 0 (y = baseY - z * cosElevation).
    static let baseY: CGFloat = 231.4
    /// Surface centre at fill 0 (the floor) and fill 1 (the brim), and the
    /// top of the rim.
    static let floorY: CGFloat = 219.5358
    static let fullY: CGFloat = 47.2078
    static let rimY: CGFloat = 45.527
    /// Heights in mm: the rim's top, and floor to brim.
    static let rimZ: CGFloat = 188
    static let fillHeight: CGFloat = 174.3

    /// Screen y of a height in fill heights above the floor.
    static func y(fill: CGFloat) -> CGFloat {
        floorY - fill * (floorY - fullY)
    }

    /// The cavity's floor and lower corners: (x, bottom) per column, left
    /// to right, the union of the projected inner rings. The mouth is open,
    /// so the clip runs straight up from the walls.
    static let cavity: [CGFloat] = [
        8.400, 214.592, 8.408, 214.715, 8.432, 214.997, 8.472, 215.506, 8.528, 215.720, 8.600, 216.045,
        8.688, 216.405, 8.792, 216.656, 8.912, 216.951, 9.048, 217.272, 9.199, 217.522, 9.367, 217.799,
        9.549, 218.094, 9.748, 218.344, 9.962, 218.591, 10.191, 218.855, 10.436, 219.100, 10.696, 219.317,
        10.971, 219.546, 11.261, 219.779, 11.567, 219.984, 11.887, 220.174, 12.221, 220.370, 12.570, 220.569,
        12.934, 220.753, 13.312, 220.923, 13.704, 221.083, 14.110, 221.239, 14.530, 221.399, 14.964, 221.556,
        15.411, 221.706, 15.871, 221.849, 16.345, 221.987, 16.831, 222.120, 17.331, 222.248, 17.843, 222.371,
        18.367, 222.491, 18.904, 222.608, 19.452, 222.721, 20.012, 222.830, 20.584, 222.937, 21.168, 223.044,
        21.762, 223.149, 22.367, 223.251, 22.983, 223.350, 23.609, 223.446, 24.246, 223.539, 24.892, 223.629,
        25.548, 223.716, 26.214, 223.801, 26.888, 223.882, 27.572, 223.961, 28.264, 224.037, 28.965, 224.110,
        29.673, 224.181, 30.390, 224.249, 31.114, 224.314, 31.845, 224.377, 32.584, 224.436, 33.329, 224.494,
        34.080, 224.548, 34.838, 224.600, 35.602, 224.650, 36.371, 224.696, 37.145, 224.740, 37.924, 224.782,
        38.708, 224.820, 39.496, 224.856, 40.289, 224.890, 41.085, 224.920, 41.884, 224.948, 42.687, 224.974,
        43.492, 224.997, 44.300, 225.017, 45.110, 225.034, 45.922, 225.049, 46.736, 225.061, 47.551, 225.070,
        48.367, 225.077, 49.183, 225.081, 50.000, 225.082, 50.817, 225.081, 51.633, 225.077, 52.449, 225.070,
        53.264, 225.061, 54.078, 225.049, 54.890, 225.034, 55.700, 225.017, 56.508, 224.997, 57.313, 224.974,
        58.116, 224.948, 58.915, 224.920, 59.711, 224.890, 60.504, 224.856, 61.292, 224.820, 62.076, 224.782,
        62.855, 224.740, 63.629, 224.696, 64.398, 224.650, 65.162, 224.600, 65.920, 224.548, 66.671, 224.494,
        67.416, 224.436, 68.155, 224.377, 68.886, 224.314, 69.610, 224.249, 70.327, 224.181, 71.035, 224.110,
        71.736, 224.037, 72.428, 223.961, 73.112, 223.882, 73.786, 223.801, 74.452, 223.716, 75.108, 223.629,
        75.754, 223.539, 76.391, 223.446, 77.017, 223.350, 77.633, 223.251, 78.238, 223.149, 78.832, 223.044,
        79.416, 222.937, 79.988, 222.830, 80.548, 222.721, 81.096, 222.608, 81.633, 222.491, 82.157, 222.371,
        82.669, 222.248, 83.169, 222.120, 83.655, 221.987, 84.129, 221.849, 84.589, 221.706, 85.036, 221.556,
        85.470, 221.399, 85.890, 221.239, 86.296, 221.083, 86.688, 220.923, 87.066, 220.753, 87.430, 220.569,
        87.779, 220.370, 88.113, 220.174, 88.433, 219.984, 88.739, 219.779, 89.029, 219.546, 89.304, 219.317,
        89.564, 219.100, 89.809, 218.855, 90.038, 218.591, 90.252, 218.344, 90.451, 218.094, 90.633, 217.799,
        90.801, 217.522, 90.952, 217.272, 91.088, 216.951, 91.208, 216.656, 91.312, 216.405, 91.400, 216.045,
        91.472, 215.720, 91.528, 215.506, 91.568, 214.997, 91.592, 214.715, 91.600, 214.592,
    ]

    /// `cavity` as a closed path: up the left wall past the top of the box,
    /// across, down the right wall and back along the bottoms.
    static let cavityPath: Path = {
        var p = Path()
        let n = cavity.count / 2
        p.move(to: CGPoint(x: cavity[0], y: -20))
        p.addLine(to: CGPoint(x: cavity[(n - 1) * 2], y: -20))
        for i in stride(from: n - 1, through: 0, by: -1) {
            p.addLine(to: CGPoint(x: cavity[i * 2], y: cavity[i * 2 + 1]))
        }
        p.closeSubpath()
        return p
    }()
}

private nonisolated func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> Color {
    Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: max(0, min(1, a)))
}

// MARK: - Liquid

/// Draws the water inside the glass, and the stream pouring in, from a
/// `WaterPhysics` state. Ported line for line from the HTML canvas
/// prototype the look was tuned in; the colours were set against Cycles
/// renders of real water (deep blue, darker in the middle, brighter toward
/// the walls, a crisp bright waterline over a dark surface), kept a little
/// clearer than physics for the brief. Every gradient fades to its own
/// colour at zero alpha, never to clear black, so it blends the same here
/// as in the prototype.
nonisolated enum WaterLiquidRenderer {
    private typealias G = WaterBottleGeometry

    // Body colour by depth below the surface, over `depthSpan` units.
    private static let depthSpan: CGFloat = 120
    private static let bodyStops: [(CGFloat, (Double, Double, Double, Double))] = [
        (0.00, (38, 132, 250, 0.46)),
        (0.30, (20, 92, 228, 0.54)),
        (1.00, (8, 40, 140, 0.68)),
    ]
    // Refraction rims toward the walls (screen).
    private static let edge = (56.0, 150.0, 255.0)
    private static let edgeAlpha = 0.62
    private static let edgeWidth: CGFloat = 0.17
    // Darker middle: a cylinder of water on black sends back little light.
    private static let coreDark = (1.0, 6.0, 20.0)
    private static let coreAlpha = 0.42
    // Lens caustic dome standing on the floor (screen).
    private static let arch = (70.0, 160.0, 255.0)
    private static let archAlpha = 0.13
    // The surface, back to front, and its waterline.
    private static let surfaceBack = (110.0, 176.0, 250.0, 0.17)
    private static let surfaceMid = (16.0, 52.0, 120.0, 0.22)
    private static let surfaceFront = (3.0, 12.0, 34.0, 0.50)
    private static let meniscus = (206.0, 234.0, 255.0, 0.92)
    private static let bubbleRim = (200.0, 232.0, 255.0)
    // The stream: a clear rod, brighter at its edges.
    private static let stream = (120.0, 190.0, 255.0)
    private static let streamEdge = (200.0, 232.0, 255.0)

    static func draw(_ w: WaterPhysics, in context: inout GraphicsContext, size: CGSize, compact: Bool) {
        guard w.level > 0.002 || !w.pours.isEmpty else { return }
        let s = min(size.width / G.boxWidth, size.height / G.boxHeight)
        guard s > 0 else { return }
        var ctx = context
        ctx.translateBy(x: (size.width - G.boxWidth * s) / 2, y: (size.height - G.boxHeight * s) / 2)
        ctx.scaleBy(x: s, y: s)
        ctx.clip(to: G.cavityPath)
        if w.level > 0.002 {
            drawWater(w, in: ctx, hair: 1 / s, compact: compact)
        }
        for p in w.pours {
            drawStream(p, w, in: ctx, compact: compact)
        }
    }

    /// How far the water stands proud of the brim while it runs over.
    static func domeHeight(_ w: WaterPhysics) -> CGFloat {
        guard w.isOverflowing || w.reserve > 0 else { return 0 }
        return CGFloat(min(1.3, 0.55 + w.reserve * 14))
    }

    private static func drawWater(_ w: WaterPhysics, in context: GraphicsContext, hair: CGFloat, compact: Bool) {
        var ctx = context
        let f = CGFloat(w.level)
        let cx = G.centerX, ri = G.cavityRadius
        let n = compact ? 28 : 56
        let dome = domeHeight(w) * min(1, max(0, (f - 0.97) / 0.03))
        let ys = G.y(fill: f) - dome
        // The water never draws above the rim.
        let ceiling = G.fullY - dome - 0.2
        let slope = CGFloat(tan(w.tilt))
        let ry = ri * G.ellipse
        var xs: [CGFloat] = [], back: [CGFloat] = [], front: [CGFloat] = []
        xs.reserveCapacity(n + 1)
        back.reserveCapacity(n + 1)
        front.reserveCapacity(n + 1)
        for i in 0...n {
            let u = -1 + 2 * CGFloat(i) / CGFloat(n)
            let x = cx + u * ri
            let h = max(ceiling, ys - slope * (x - cx) - CGFloat(w.surface(at: Double(u))) * ri)
            let k = ry * max(0, 1 - u * u).squareRoot()
            xs.append(x)
            back.append(h - k)
            front.append(h + k)
        }

        // Body: everything under the back arc (the cavity clip trims it).
        var body = Path()
        body.move(to: CGPoint(x: xs[0], y: back[0]))
        for i in 1...n { body.addLine(to: CGPoint(x: xs[i], y: back[i])) }
        body.addLine(to: CGPoint(x: xs[n] + 2, y: back[n]))
        body.addLine(to: CGPoint(x: xs[n] + 2, y: 260))
        body.addLine(to: CGPoint(x: xs[0] - 2, y: 260))
        body.addLine(to: CGPoint(x: xs[0] - 2, y: back[0]))
        body.closeSubpath()

        let top = back.min() ?? ys
        let span = Path(CGRect(x: 0, y: top - 10, width: 100, height: 260))
        ctx.fill(body, with: .linearGradient(
            Gradient(stops: bodyStops.map { stop -> Gradient.Stop in
                Gradient.Stop(color: rgb(stop.1.0, stop.1.1, stop.1.2, stop.1.3), location: stop.0)
            }),
            startPoint: CGPoint(x: 0, y: ys), endPoint: CGPoint(x: 0, y: ys + depthSpan)))

        do {
            var inner = ctx
            inner.clip(to: body)
            let left = CGPoint(x: cx - ri, y: 0), right = CGPoint(x: cx + ri, y: 0)
            // Darker middle.
            let c = coreDark
            inner.fill(span, with: .linearGradient(Gradient(stops: [
                .init(color: rgb(c.0, c.1, c.2, 0), location: 0),
                .init(color: rgb(c.0, c.1, c.2, coreAlpha), location: 0.30),
                .init(color: rgb(c.0, c.1, c.2, coreAlpha), location: 0.62),
                .init(color: rgb(c.0, c.1, c.2, 0), location: 1),
            ]), startPoint: left, endPoint: right))
            // Refraction rims.
            inner.blendMode = .screen
            let e = edge
            inner.fill(span, with: .linearGradient(Gradient(stops: [
                .init(color: rgb(e.0, e.1, e.2, edgeAlpha), location: 0),
                .init(color: rgb(e.0, e.1, e.2, edgeAlpha * 0.75), location: 0.035),
                .init(color: rgb(e.0, e.1, e.2, 0), location: edgeWidth),
                .init(color: rgb(e.0, e.1, e.2, 0), location: 1 - edgeWidth),
                .init(color: rgb(e.0, e.1, e.2, edgeAlpha * 0.6), location: 0.965),
                .init(color: rgb(e.0, e.1, e.2, edgeAlpha * 0.8), location: 1),
            ]), startPoint: left, endPoint: right))
            // Light coming in through the surface.
            inner.fill(span, with: .linearGradient(Gradient(stops: [
                .init(color: rgb(90, 176, 255, 0.10), location: 0),
                .init(color: rgb(90, 176, 255, 0), location: 1),
            ]), startPoint: CGPoint(x: 0, y: ys), endPoint: CGPoint(x: 0, y: ys + 26)))
            if !compact {
                // Floor caustic.
                var floor = inner
                floor.translateBy(x: cx, y: G.floorY)
                floor.scaleBy(x: 1, y: 0.26)
                floor.fill(Path(CGRect(x: -60, y: -60, width: 120, height: 120)), with: .radialGradient(Gradient(stops: [
                    .init(color: rgb(140, 210, 255, 0.16), location: 0),
                    .init(color: rgb(140, 210, 255, 0.07), location: 0.6),
                    .init(color: rgb(140, 210, 255, 0), location: 1),
                ]), center: .zero, startRadius: 0, endRadius: ri * 0.95))
                // Lens caustic dome.
                let hgt = max(8, G.floorY - ys)
                var domeCtx = inner
                domeCtx.translateBy(x: cx, y: G.floorY + 4)
                domeCtx.scaleBy(x: 1, y: min(1.25, hgt / (ri * 1.15)))
                let a = arch
                domeCtx.fill(Path(CGRect(x: -60, y: -200, width: 120, height: 200)), with: .radialGradient(Gradient(stops: [
                    .init(color: rgb(a.0, a.1, a.2, 0), location: 0),
                    .init(color: rgb(a.0, a.1, a.2, 0), location: 0.45),
                    .init(color: rgb(a.0, a.1, a.2, archAlpha), location: 0.80),
                    .init(color: rgb(a.0, a.1, a.2, archAlpha * 0.4), location: 0.92),
                    .init(color: rgb(a.0, a.1, a.2, 0), location: 1),
                ]), center: .zero, startRadius: 0, endRadius: ri * 0.98))
            }
            inner.blendMode = .normal

            // Where a stream plunges in: a lighter column a little way down.
            let ix = cx + CGFloat(w.impactU) * ri
            for p in w.pours where p.landed {
                let strength = min(1, p.rate / 0.25)
                let fade = p.tail == nil ? 1.0 : 0.5
                var plunge = Path()
                plunge.move(to: CGPoint(x: ix - 1.6, y: ys))
                plunge.addLine(to: CGPoint(x: ix + 1.6, y: ys))
                plunge.addLine(to: CGPoint(x: ix + 4.5, y: ys + 30))
                plunge.addLine(to: CGPoint(x: ix - 4.5, y: ys + 30))
                plunge.closeSubpath()
                inner.fill(plunge, with: .linearGradient(Gradient(stops: [
                    .init(color: rgb(170, 215, 255, 0.30 * strength * fade), location: 0),
                    .init(color: rgb(170, 215, 255, 0), location: 1),
                ]), startPoint: CGPoint(x: 0, y: ys), endPoint: CGPoint(x: 0, y: ys + 30)))
            }

            // Bubbles.
            let b = bubbleRim
            for bubble in w.bubbles where bubble.delay <= 0 {
                let r = CGFloat(bubble.r)
                if compact && r < 0.9 { continue }
                let bx = cx + CGFloat(bubble.u) * ri
                let by = G.y(fill: CGFloat(bubble.y))
                inner.fill(Path(ellipseIn: CGRect(x: bx - r, y: by - r, width: 2 * r, height: 2 * r)),
                           with: .radialGradient(Gradient(stops: [
                               .init(color: rgb(b.0, b.1, b.2, 0.05), location: 0),
                               .init(color: rgb(b.0, b.1, b.2, 0.12), location: 0.7),
                               .init(color: rgb(b.0, b.1, b.2, 0.55), location: 1),
                           ]), center: CGPoint(x: bx, y: by), startRadius: 0, endRadius: r))
                let hr = max(0.18, r * 0.22)
                let hx = bx - r * 0.35, hy = by - r * 0.38
                inner.fill(Path(ellipseIn: CGRect(x: hx - hr, y: hy - hr, width: 2 * hr, height: 2 * hr)),
                           with: .color(rgb(255, 255, 255, 0.8)))
            }
        }

        // The surface, between the back and front arcs.
        var surf = Path()
        surf.move(to: CGPoint(x: xs[0], y: back[0]))
        for i in 1...n { surf.addLine(to: CGPoint(x: xs[i], y: back[i])) }
        for i in stride(from: n, through: 0, by: -1) { surf.addLine(to: CGPoint(x: xs[i], y: front[i])) }
        surf.closeSubpath()
        let glint = w.glint
        let sb = surfaceBack, sm = surfaceMid, sf = surfaceFront
        ctx.fill(surf, with: .linearGradient(Gradient(stops: [
            .init(color: rgb(sb.0, sb.1, sb.2, sb.3 * (1 + 0.8 * glint)), location: 0),
            .init(color: rgb(sm.0, sm.1, sm.2, sm.3 * (1 + 0.5 * glint)), location: 0.45),
            .init(color: rgb(sf.0, sf.1, sf.2, sf.3), location: 1),
        ]), startPoint: CGPoint(x: 0, y: ys - ry), endPoint: CGPoint(x: 0, y: ys + ry)))

        // Specular glint on the surface, upper left, sliding with the tilt.
        do {
            var spec = ctx
            spec.clip(to: surf)
            spec.blendMode = .screen
            spec.translateBy(x: cx - ri * 0.38 - slope * 10, y: ys - ry * 0.35 + slope * ri * 0.38)
            spec.scaleBy(x: 1, y: 0.16)
            let ha = 0.30 + 0.45 * glint
            spec.fill(Path(CGRect(x: -60, y: -300, width: 120, height: 600)), with: .radialGradient(Gradient(stops: [
                .init(color: rgb(235, 247, 255, ha), location: 0),
                .init(color: rgb(235, 247, 255, ha * 0.35), location: 0.5),
                .init(color: rgb(235, 247, 255, 0), location: 1),
            ]), center: .zero, startRadius: 0, endRadius: ri * 0.42))
        }

        // Waterline on the near side, and a fainter one at the back.
        var near = Path()
        near.move(to: CGPoint(x: xs[0], y: front[0]))
        for i in 1...n { near.addLine(to: CGPoint(x: xs[i], y: front[i])) }
        let m = meniscus
        let ma = m.3 * (1 + 0.25 * glint)
        ctx.stroke(near, with: .linearGradient(Gradient(stops: [
            .init(color: rgb(m.0, m.1, m.2, ma * 0.55), location: 0),
            .init(color: rgb(m.0, m.1, m.2, min(1, ma)), location: 0.3),
            .init(color: rgb(m.0, m.1, m.2, ma * 0.6), location: 0.7),
            .init(color: rgb(m.0, m.1, m.2, ma * 0.4), location: 1),
        ]), startPoint: CGPoint(x: cx - ri, y: 0), endPoint: CGPoint(x: cx + ri, y: 0)),
                   style: StrokeStyle(lineWidth: max(hair * 1.1, 0.45), lineJoin: .round))
        var far = Path()
        far.move(to: CGPoint(x: xs[0], y: back[0]))
        for i in 1...n { far.addLine(to: CGPoint(x: xs[i], y: back[i])) }
        ctx.stroke(far, with: .color(rgb(190, 226, 255, 0.30)),
                   style: StrokeStyle(lineWidth: max(hair * 0.8, 0.35), lineJoin: .round))

        // Splash drops above the surface.
        for drop in w.drops where drop.delay <= 0 {
            let x = cx + CGFloat(drop.u) * ri
            let base = ys - slope * (x - cx) - CGFloat(w.surface(at: drop.u)) * ri
            let y = base - CGFloat(drop.h) * ri
            let r: CGFloat = compact ? 0.9 : 0.75
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 1.25, width: 2 * r, height: 2.5 * r)),
                     with: .color(rgb(150, 208, 250, 0.75)))
            let hx = x - r * 0.3, hy = y - r * 0.35 * 1.25
            ctx.fill(Path(ellipseIn: CGRect(x: hx - r * 0.35, y: hy - r * 0.35 * 1.25, width: r * 0.7, height: r * 0.875)),
                     with: .color(rgb(255, 255, 255, 0.85)))
        }
    }

    /// A stream falling straight down in the world (so slanted on screen
    /// when the phone leans) through the mouth into the water. Where the
    /// slant would take it into a wall it runs down the inside of the wall.
    private static func drawStream(_ p: WaterPhysics.Pour, _ w: WaterPhysics, in context: GraphicsContext, compact: Bool) {
        let cx = G.centerX, ri = G.cavityRadius
        let t = CGFloat(tan(w.tiltTarget))
        let yTop = G.y(fill: CGFloat(p.tail ?? 1.4))
        let yEnd = G.y(fill: CGFloat(p.head))
        guard yEnd > yTop + 0.3 else { return }
        let limit = 0.82 * ri
        let width0 = min(3.4, max(1.5, 1.3 + CGFloat(p.rate) * 8)) * (compact ? 1.25 : 1)
        let source = G.y(fill: 1.4)
        let age = p.age
        let n = 18
        var left: [CGPoint] = [], right: [CGPoint] = [], mid: [CGPoint] = [], widths: [CGFloat] = []
        for i in 0...n {
            let y = yTop + (yEnd - yTop) * CGFloat(i) / CGFloat(n)
            let x = min(cx + limit, max(cx - limit, cx + (y - G.rimY) * t))
            // Thins as it speeds up, and wobbles a touch.
            let fall = Double(max(0, y - source))
            let wd = width0 * CGFloat(0.68 + 0.32 * exp(-fall / 70))
            let wob = CGFloat(sin(Double(y) * 0.32 - age * 26) * 0.12) * wd
            left.append(CGPoint(x: x - wd / 2 + wob, y: y))
            right.append(CGPoint(x: x + wd / 2 + wob, y: y))
            mid.append(CGPoint(x: x + wob, y: y))
            widths.append(wd)
        }
        var path = Path()
        path.move(to: left[0])
        for q in left { path.addLine(to: q) }
        // A rounded front.
        path.addQuadCurve(to: right[n], control: CGPoint(x: mid[n].x, y: mid[n].y + widths[n] * 0.7))
        for i in stride(from: n, through: 0, by: -1) { path.addLine(to: right[i]) }
        path.closeSubpath()

        var ctx = context
        let st = stream, se = streamEdge
        ctx.fill(path, with: .color(rgb(150, 205, 255, 0.34)))
        ctx.clip(to: path)
        // Across the stream, band by band: bright edges, a highlight left
        // of centre, clear between.
        for i in 0..<n {
            let a = mid[i], b = mid[i + 1]
            let mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2, wd = widths[i]
            let band = Path(CGRect(x: mx - wd, y: a.y - 0.05, width: wd * 2, height: b.y - a.y + 0.1))
            ctx.fill(band, with: .linearGradient(Gradient(stops: [
                .init(color: rgb(se.0, se.1, se.2, 0.70), location: 0),
                .init(color: rgb(st.0, st.1, st.2, 0.10), location: 0.22),
                .init(color: rgb(240, 250, 255, 0.65), location: 0.36),
                .init(color: rgb(st.0, st.1, st.2, 0.05), location: 0.46),
                .init(color: rgb(st.0, st.1, st.2, 0.12), location: 0.8),
                .init(color: rgb(se.0, se.1, se.2, 0.55), location: 1),
            ]), startPoint: CGPoint(x: mx - wd / 2, y: my), endPoint: CGPoint(x: mx + wd / 2, y: my)))
        }
    }
}

// MARK: - Water on the outside

/// Draws, over the front glass, what runs over the rim: a film of water
/// standing on the front of the rim (brighter on the side it spills from),
/// a thin sheet below it while the flow is strong, and the runs and drops
/// sliding down the outside, each a little lens of water lit on its edges.
nonisolated enum WaterSpillRenderer {
    private typealias G = WaterBottleGeometry
    private typealias K = WaterPhysics.K

    private static let film = (160.0, 212.0, 255.0)
    private static let light = (225.0, 243.0, 255.0)

    static func draw(_ w: WaterPhysics, in context: inout GraphicsContext, size: CGSize, compact: Bool) {
        let overflowing = w.isOverflowing || w.reserve > 0
        guard overflowing || !w.rivulets.isEmpty else { return }
        let s = min(size.width / G.boxWidth, size.height / G.boxHeight)
        guard s > 0 else { return }
        var ctx = context
        ctx.translateBy(x: (size.width - G.boxWidth * s) / 2, y: (size.height - G.boxHeight * s) / 2)
        ctx.scaleBy(x: s, y: s)

        let side = w.spillSide
        let sgn: Double = side > 0 ? 1 : (side < 0 ? -1 : 0)
        // 0...1: how much of the spill goes over the rim at `u`.
        func weight(_ u: Double) -> Double {
            max(0, min(1, 1 - abs(side) * (1 - u * sgn) * 0.9))
        }
        if overflowing {
            drawRim(w, in: ctx, weight: weight)
        }
        if w.flux > 0.004 {
            drawSheet(w, in: ctx, weight: weight)
        }
        for r in w.rivulets {
            drawRun(r, in: ctx, compact: compact)
        }
    }

    /// Screen y of the front of the outer wall at `x`, height `z` mm.
    private static func frontY(_ x: CGFloat, _ z: CGFloat) -> CGFloat {
        let d = (x - G.centerX) / G.outerRadius
        return G.baseY - z * G.cosElevation + G.outerRadius * G.ellipse * max(0, 1 - d * d).squareRoot()
    }

    /// Height in mm of a point `run` fill heights down from the rim.
    private static func runZ(_ run: Double) -> CGFloat {
        G.rimZ - 4.5 - CGFloat(run) * G.fillHeight
    }

    /// 1 well above the foot, fading to 0 as a run reaches it.
    private static func fadeAtFoot(_ v: Double) -> Double {
        max(0, min(1, (K.outsideRun - v) / 0.1))
    }

    /// The film over the front of the rim and its bright crest, with the
    /// light sliding along it while the water moves.
    private static func drawRim(_ w: WaterPhysics, in context: GraphicsContext, weight: (Double) -> Double) {
        var ctx = context
        let cx = G.centerX, lip = G.lipRadius, e = G.ellipse
        let thick = CGFloat(min(1, 0.25 + w.flux * 6))
        let n = 40
        var outer: [CGPoint] = [], inner: [CGPoint] = []
        for i in 0...n {
            let u = -1 + 2 * Double(i) / Double(n)
            let cu = CGFloat(u)
            let wt = CGFloat(weight(u))
            let k = lip * e * max(0, 1 - cu * cu).squareRoot()
            outer.append(CGPoint(x: cx + cu * lip, y: G.rimY + k + (0.4 + 1.6 * thick) * wt))
            let ki = (lip - 2.2) * e * max(0, 1 - cu * cu).squareRoot()
            inner.append(CGPoint(x: cx + cu * (lip - 2.2), y: G.rimY - 0.6 * wt + ki))
        }
        var band = Path()
        band.move(to: inner[0])
        for q in inner { band.addLine(to: q) }
        for i in stride(from: n, through: 0, by: -1) { band.addLine(to: outer[i]) }
        band.closeSubpath()
        let f = film
        var bandStops: [Gradient.Stop] = []
        for i in 0...8 {
            let u = -1 + 2 * Double(i) / 8
            let a = (0.16 + 0.22 * Double(thick)) * weight(u)
            bandStops.append(Gradient.Stop(color: rgb(f.0, f.1, f.2, a), location: CGFloat(i) / 8))
        }
        ctx.fill(band, with: .linearGradient(Gradient(stops: bandStops),
                                             startPoint: CGPoint(x: cx - lip, y: 0), endPoint: CGPoint(x: cx + lip, y: 0)))

        var crest = Path()
        crest.move(to: CGPoint(x: outer[0].x, y: outer[0].y - 0.5))
        for q in outer { crest.addLine(to: CGPoint(x: q.x, y: q.y - 0.45 - 0.5 * thick)) }
        let l = light
        let sh = w.shimmer
        var crestStops: [Gradient.Stop] = []
        for i in 0...16 {
            let p = Double(i) / 16
            let u = -1 + 2 * p
            var spot = 0.0
            if let sh {
                let d = (p - (0.1 + 0.8 * sh)) / 0.08
                spot = exp(-(d * d)) * sin(.pi * sh)
            }
            let a = min(1, (0.5 + 0.3 * Double(thick) + 0.5 * spot) * weight(u))
            crestStops.append(Gradient.Stop(color: rgb(l.0, l.1, l.2, a), location: CGFloat(p)))
        }
        ctx.stroke(crest, with: .linearGradient(Gradient(stops: crestStops),
                                                startPoint: CGPoint(x: cx - lip, y: 0), endPoint: CGPoint(x: cx + lip, y: 0)),
                   style: StrokeStyle(lineWidth: 0.55, lineJoin: .round))
    }

    /// While the flow is strong: a thin sheet down the front from the rim,
    /// with a ragged lower edge where it breaks into runs.
    private static func drawSheet(_ w: WaterPhysics, in context: GraphicsContext, weight: (Double) -> Double) {
        var ctx = context
        let cx = G.centerX, r = G.outerRadius
        let len = min(0.16, w.flux * 1.6)
        let phase = (w.shimmerTime ?? 0) * 3
        let n = 30
        var top: [CGPoint] = [], bottom: [CGPoint] = []
        for i in 0...n {
            let u = -1 + 2 * Double(i) / Double(n)
            let x = cx + CGFloat(u) * r
            let ruffle = 0.55 + 0.45 * sin(u * 9 + phase)
            top.append(CGPoint(x: x, y: frontY(x, G.rimZ - 4.5)))
            bottom.append(CGPoint(x: x, y: frontY(x, runZ(len * weight(u) * ruffle))))
        }
        var sheet = Path()
        sheet.move(to: top[0])
        for q in top { sheet.addLine(to: q) }
        for i in stride(from: n, through: 0, by: -1) { sheet.addLine(to: bottom[i]) }
        sheet.closeSubpath()
        let f = film
        let a = min(0.22, w.flux * 2.2)
        ctx.fill(sheet, with: .linearGradient(Gradient(stops: [
            .init(color: rgb(f.0, f.1, f.2, a), location: 0),
            .init(color: rgb(f.0, f.1, f.2, 0), location: 1),
        ]), startPoint: CGPoint(x: 0, y: G.rimY),
            endPoint: CGPoint(x: 0, y: G.rimY + CGFloat(len) * G.fillHeight * G.cosElevation + 8)))
    }

    /// One run down the outside: a soft body, light on both edges, and a
    /// bead at its front that fades as it reaches the foot.
    private static func drawRun(_ r: WaterPhysics.Rivulet, in context: GraphicsContext, compact: Bool) {
        var ctx = context
        let cx = G.centerX, R = G.outerRadius
        let wd = CGFloat(r.width) * (compact ? 1.5 : 1)
        // At the sides a run stands a little proud of the silhouette.
        let lim = abs(r.u) > 0.9 ? R + wd * 0.3 : R - wd * 0.5
        let x0 = cx + CGFloat(r.u) * (R - 0.6)
        let steps = 22
        var pts: [CGPoint] = []
        pts.reserveCapacity(steps + 1)
        for i in 0...steps {
            let run = r.tail + (r.head - r.tail) * Double(i) / Double(steps)
            let z = runZ(run)
            let drop = (G.rimZ - 4.5 - z) * G.cosElevation
            let wiggle = CGFloat(sin(run * 13 + r.phase) * 0.55 * min(1, run * 8))
            let x = min(cx + lim, max(cx - lim, x0 + drop * CGFloat(r.drift) * 0.45 + wiggle))
            pts.append(CGPoint(x: x, y: frontY(x, z)))
        }
        guard let a0 = pts.first, let a1 = pts.last else { return }
        var path = Path()
        path.move(to: a0)
        for q in pts { path.addLine(to: q) }
        let fe = fadeAtFoot(r.head), ft = fadeAtFoot(r.tail)
        let fm = fadeAtFoot((r.tail + r.head) / 2)
        let start = CGPoint(x: 0, y: a0.y), end = CGPoint(x: 0, y: a1.y + 0.01)
        let f = film, l = light
        let bodyWidth = r.bead ? wd * 0.35 : wd
        ctx.stroke(path, with: .linearGradient(Gradient(stops: [
            .init(color: rgb(f.0, f.1, f.2, 0.10 * ft), location: 0),
            .init(color: rgb(f.0, f.1, f.2, 0.20 * fm), location: 0.5),
            .init(color: rgb(f.0, f.1, f.2, 0.26 * fe), location: 1),
        ]), startPoint: start, endPoint: end),
                   style: StrokeStyle(lineWidth: bodyWidth, lineCap: .round, lineJoin: .round))
        // Light on both edges: it is a little lens of water.
        for (offset, alpha) in [(-0.36, 0.55), (0.36, 0.28)] {
            if r.bead && offset > 0 { continue }
            var edge = ctx
            edge.translateBy(x: CGFloat(offset) * bodyWidth, y: 0)
            edge.stroke(path, with: .linearGradient(Gradient(stops: [
                .init(color: rgb(l.0, l.1, l.2, 0), location: 0),
                .init(color: rgb(l.0, l.1, l.2, alpha * 0.5 * ft), location: 0.35),
                .init(color: rgb(l.0, l.1, l.2, alpha * fe), location: 1),
            ]), startPoint: start, endPoint: end),
                        style: StrokeStyle(lineWidth: max(0.2, bodyWidth * 0.14), lineCap: .round, lineJoin: .round))
        }
        // The bead at the front.
        guard fe > 0 else { return }
        let bw = r.bead ? wd : wd * 1.05
        let bh = bw * 1.3
        var bead = ctx
        bead.translateBy(x: a1.x, y: a1.y)
        bead.fill(Path(ellipseIn: CGRect(x: -bw / 2, y: -bh * 0.15 - bh / 2, width: bw, height: bh)),
                  with: .radialGradient(Gradient(stops: [
                      .init(color: rgb(200, 232, 255, 0.20 * fe), location: 0),
                      .init(color: rgb(f.0, f.1, f.2, 0.30 * fe), location: 0.75),
                      .init(color: rgb(l.0, l.1, l.2, 0.7 * fe), location: 1),
                  ]), center: CGPoint(x: -bw * 0.06, y: -bh * 0.2), startRadius: 0, endRadius: bh * 0.6))
        let hw = bw * 0.13, hh = bh * 0.11
        bead.fill(Path(ellipseIn: CGRect(x: -bw * 0.16 - hw, y: -bh * 0.34 - hh, width: 2 * hw, height: 2 * hh)),
                  with: .color(rgb(255, 255, 255, 0.9 * fe)))
    }
}
