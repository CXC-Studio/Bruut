import SwiftUI

// MARK: - The bottle

/// The gym bottle without its lid: a heavy glass body, a rounded shoulder
/// and a short neck ending in a rolled lip around an open mouth. Water pours
/// in through the mouth, rises, ripples, sloshes and settles, stays level
/// with the world when the phone tilts (its height solved against the
/// bottle's real shape, so the amount never changes), and runs out of the
/// mouth and down the outside when the day's water passes the goal.
///
/// How it is drawn. Four layers in a fixed 5:12 box (100 x 240 design
/// units, 1 unit = 1 mm of a 92 mm wide bottle):
/// 1. `WaterBottleBack`: the far half of the glass and of its lip, rendered
///    in Cycles with transparent film (ios/Scripts/water-bottle).
/// 2. The water, drawn every frame in a `Canvas` from `WaterPhysics`,
///    clipped to the cavity exported from the same Blender profile, so the
///    water meets the glass exactly; and the stream pouring in through the
///    mouth.
/// 3. `WaterBottleFront`: the near half of the glass with its reflections,
///    wall thickness, lip and etched scale.
/// 4. Water on the outside: the film over the front of the lip when it runs
///    over, and the runs and drops sliding down the neck, the shoulder and
///    the body. Where they reach the foot, `WaterPoolView` (the card's
///    floor) takes over.
/// Both sizes use the same images, so the Home card and the tracker show
/// the same bottle. Compact skips the caustics and the finest bubbles, never
/// reads motion and never drips on its own.
///
/// Past the goal the bottle is brim full: the surplus runs out of the mouth
/// when it is poured, then the bottle settles to a still, brimming mouth,
/// with a drop down the outside and a glint along the lip now and then (a
/// few times, then it stays still). What runs over is only drawn: the log
/// is never touched here, and the numbers beside the bottle show the real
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

/// The bottle's geometry in the design box, from the Blender profile
/// (ios/Scripts/water-bottle/bottle.py, `--mode profile`). Keep in step
/// with the images: if the profile changes, re-render and regenerate these
/// numbers, `WaterPhysics.K`'s geometry and `WaterBottleShape`'s tables.
nonisolated enum WaterBottleGeometry {
    static let backImage = "WaterBottleBack"
    static let frontImage = "WaterBottleFront"

    /// Width over height of the box and the images.
    static let aspect: CGFloat = 100.0 / 240.0
    static let boxWidth: CGFloat = 100
    static let boxHeight: CGFloat = 240
    /// Bottle axis.
    static let centerX: CGFloat = 50
    /// The body's cavity (inside wall) radius, the body's outside, the open
    /// mouth, and the rolled lip around it.
    static let cavityRadius: CGFloat = 43.8
    static let outerRadius: CGFloat = 46
    static let mouthRadius: CGFloat = 28.5
    static let lipRadius: CGFloat = 32.7
    /// Ellipse ratio ry/rx: the camera's elevation, sin(6.9 degrees), and
    /// the cosine that shortens heights.
    static let ellipse: CGFloat = 0.12
    static let cosElevation: CGFloat = 0.992774
    /// Screen y of the axis at height 0 (y = baseY - z * cosElevation).
    static let baseY: CGFloat = 232.48
    /// Surface centre at fill height 0 (the floor) and 1 (the brim, the
    /// mouth's inner edge), and the top of the lip.
    static let floorY: CGFloat = 223.545
    static let fullY: CGFloat = 49.9089
    static let rimY: CGFloat = 47.8241
    /// Heights in mm: the lip's top, and floor to brim.
    static let rimZ: CGFloat = 186
    static let fillHeight: CGFloat = 174.9

    /// Screen y of a height in fill heights above the floor.
    static func y(fill: CGFloat) -> CGFloat {
        floorY - fill * (floorY - fullY)
    }

    /// Fill height at screen y.
    static func fill(atY y: CGFloat) -> CGFloat {
        (floorY - y) / (floorY - fullY)
    }

    /// The outside's radius in mm at heights 0, rimZ/96 ... rimZ: the body,
    /// the shoulder, the neck and the lip, for the runs down the outside.
    static let outerRadii: [CGFloat] = [
        37.000, 43.182, 44.826, 45.677, 45.980, 46.000, 46.000, 46.000, 46.000, 46.000,
        46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000,
        46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000,
        46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000,
        46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000,
        46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000,
        46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000, 46.000,
        46.000, 46.000, 45.932, 45.733, 45.367, 44.819, 44.074, 43.121, 41.952, 40.524,
        38.892, 37.055, 35.112, 33.223, 31.670, 31.500, 31.500, 31.500, 31.500, 31.500,
        31.500, 31.500, 31.653, 32.424, 32.700, 32.689, 30.600,
    ]

    /// The outside's radius at height `z` mm.
    static func outerRadius(atZ z: CGFloat) -> CGFloat {
        let n = outerRadii.count - 1
        let x = min(CGFloat(n), max(0, z / rimZ * CGFloat(n)))
        let i = min(n - 1, Int(x))
        let f = x - CGFloat(i)
        return outerRadii[i] + (outerRadii[i + 1] - outerRadii[i]) * f
    }

    /// The cavity's silhouette: (x, top, bottom) per column, left to right,
    /// the union of the projected inner rings, under the shoulder and up the
    /// neck. Over the open mouth the top is above the box, so a stream can
    /// pour in and the brimming water can stand proud of the lip.
    static let cavity: [CGFloat] = [
        6.200, 96.470, 217.588, 6.208, 96.367, 217.692, 6.234, 95.863, 218.006, 6.276, 94.918, 218.572,
        6.335, 94.049, 218.798, 6.411, 93.562, 219.106, 6.504, 92.907, 219.541, 6.613, 92.189, 219.836,
        6.739, 91.623, 220.147, 6.882, 91.045, 220.480, 7.042, 90.417, 220.775, 7.218, 89.791, 221.072,
        7.410, 89.252, 221.371, 7.619, 88.663, 221.668, 7.844, 88.036, 221.929, 8.086, 87.525, 222.207,
        8.344, 86.974, 222.483, 8.617, 86.378, 222.712, 8.907, 85.842, 222.956, 9.213, 85.304, 223.206,
        9.534, 84.743, 223.414, 9.871, 84.216, 223.616, 10.223, 83.687, 223.825, 10.591, 83.146, 224.029,
        10.974, 82.633, 224.206, 11.372, 82.111, 224.366, 11.785, 81.574, 224.529, 12.212, 81.079, 224.696,
        12.654, 80.562, 224.853, 13.111, 80.048, 224.999, 13.582, 79.547, 225.136, 14.066, 79.034, 225.266,
        14.565, 78.532, 225.389, 15.077, 78.026, 225.508, 15.603, 77.513, 225.621, 16.142, 77.004, 225.732,
        16.694, 76.487, 225.846, 17.259, 75.962, 225.956, 17.837, 75.426, 226.063, 18.427, 74.878, 226.165,
        19.029, 74.307, 226.264, 19.643, 73.707, 226.359, 20.269, 47.125, 226.452, 20.906, 46.815, 226.541,
        21.554, -20.000, 226.627, 22.214, -20.000, 226.711, 22.884, -20.000, 226.792, 23.564, -20.000, 226.870,
        24.255, -20.000, 226.945, 24.956, -20.000, 227.018, 25.666, -20.000, 227.089, 26.386, -20.000, 227.157,
        27.115, -20.000, 227.222, 27.852, -20.000, 227.286, 28.598, -20.000, 227.347, 29.353, -20.000, 227.405,
        30.115, -20.000, 227.461, 30.885, -20.000, 227.515, 31.663, -20.000, 227.567, 32.447, -20.000, 227.616,
        33.238, -20.000, 227.663, 34.036, -20.000, 227.707, 34.840, -20.000, 227.750, 35.650, -20.000, 227.790,
        36.465, -20.000, 227.827, 37.286, -20.000, 227.863, 38.111, -20.000, 227.896, 38.941, -20.000, 227.927,
        39.775, -20.000, 227.955, 40.613, -20.000, 227.982, 41.455, -20.000, 228.006, 42.300, -20.000, 228.028,
        43.148, -20.000, 228.047, 43.999, -20.000, 228.064, 44.852, -20.000, 228.079, 45.707, -20.000, 228.092,
        46.563, -20.000, 228.102, 47.421, -20.000, 228.110, 48.280, -20.000, 228.116, 49.140, -20.000, 228.119,
        50.000, -20.000, 228.120, 50.860, -20.000, 228.119, 51.720, -20.000, 228.116, 52.579, -20.000, 228.110,
        53.437, -20.000, 228.102, 54.293, -20.000, 228.092, 55.148, -20.000, 228.079, 56.001, -20.000, 228.064,
        56.852, -20.000, 228.047, 57.700, -20.000, 228.028, 58.545, -20.000, 228.006, 59.387, -20.000, 227.982,
        60.225, -20.000, 227.955, 61.059, -20.000, 227.927, 61.889, -20.000, 227.896, 62.714, -20.000, 227.863,
        63.535, -20.000, 227.827, 64.350, -20.000, 227.790, 65.160, -20.000, 227.750, 65.964, -20.000, 227.707,
        66.762, -20.000, 227.663, 67.553, -20.000, 227.616, 68.337, -20.000, 227.567, 69.115, -20.000, 227.515,
        69.885, -20.000, 227.461, 70.647, -20.000, 227.405, 71.402, -20.000, 227.347, 72.148, -20.000, 227.286,
        72.885, -20.000, 227.222, 73.614, -20.000, 227.157, 74.334, -20.000, 227.089, 75.044, -20.000, 227.018,
        75.745, -20.000, 226.945, 76.436, -20.000, 226.870, 77.116, -20.000, 226.792, 77.786, -20.000, 226.711,
        78.446, -20.000, 226.627, 79.094, 46.815, 226.541, 79.731, 47.125, 226.452, 80.357, 73.707, 226.359,
        80.971, 74.307, 226.264, 81.573, 74.878, 226.165, 82.163, 75.426, 226.063, 82.741, 75.962, 225.956,
        83.306, 76.487, 225.846, 83.858, 77.004, 225.732, 84.397, 77.513, 225.621, 84.923, 78.026, 225.508,
        85.435, 78.532, 225.389, 85.934, 79.034, 225.266, 86.418, 79.547, 225.136, 86.889, 80.048, 224.999,
        87.346, 80.562, 224.853, 87.788, 81.079, 224.696, 88.215, 81.574, 224.529, 88.628, 82.111, 224.366,
        89.026, 82.633, 224.206, 89.409, 83.146, 224.029, 89.777, 83.687, 223.825, 90.129, 84.216, 223.616,
        90.466, 84.743, 223.414, 90.787, 85.304, 223.206, 91.093, 85.842, 222.956, 91.383, 86.378, 222.712,
        91.656, 86.974, 222.483, 91.914, 87.525, 222.207, 92.156, 88.036, 221.929, 92.381, 88.663, 221.668,
        92.590, 89.252, 221.371, 92.782, 89.791, 221.072, 92.958, 90.417, 220.775, 93.118, 91.045, 220.480,
        93.261, 91.623, 220.147, 93.387, 92.189, 219.836, 93.496, 92.907, 219.541, 93.589, 93.562, 219.106,
        93.665, 94.049, 218.798, 93.724, 94.918, 218.572, 93.766, 95.863, 218.006, 93.792, 96.367, 217.692,
        93.800, 96.470, 217.588,
    ]

    /// `cavity` as a closed path: along the tops, back along the bottoms.
    static let cavityPath: Path = {
        var p = Path()
        let n = cavity.count / 3
        p.move(to: CGPoint(x: cavity[0], y: cavity[1]))
        for i in 0..<n {
            p.addLine(to: CGPoint(x: cavity[i * 3], y: cavity[i * 3 + 1]))
        }
        for i in stride(from: n - 1, through: 0, by: -1) {
            p.addLine(to: CGPoint(x: cavity[i * 3], y: cavity[i * 3 + 2]))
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
        // Where the surface stands for this volume and lean, and how wide
        // the bottle is there: the body, the shoulder or the neck.
        let eta = w.surfaceHeight
        let rc = ri * CGFloat(WaterBottleShape.radius(atHeight: min(1, max(0, eta))))
        let n = compact ? 28 : 56
        let dome = domeHeight(w) * min(1, max(0, (f - 0.97) / 0.03))
        let ys = G.y(fill: CGFloat(eta)) - dome
        // The water never draws above the lip.
        let ceiling = G.fullY - dome - 0.2
        let slope = CGFloat(tan(w.tilt))
        let ry = rc * G.ellipse
        var xs: [CGFloat] = [], back: [CGFloat] = [], front: [CGFloat] = []
        xs.reserveCapacity(n + 1)
        back.reserveCapacity(n + 1)
        front.reserveCapacity(n + 1)
        for i in 0...n {
            let u = -1 + 2 * CGFloat(i) / CGFloat(n)
            let x = cx + u * rc
            let h = max(ceiling, ys - slope * (x - cx) - CGFloat(w.surface(at: Double(u))) * rc)
            let k = ry * max(0, 1 - u * u).squareRoot()
            xs.append(x)
            back.append(h - k)
            front.append(h + k)
        }

        // Body: everything under the back arc, out to both sides so the
        // shoulder below a surface in the neck is full (the cavity clip
        // trims it).
        var body = Path()
        body.move(to: CGPoint(x: xs[0], y: back[0]))
        for i in 1...n { body.addLine(to: CGPoint(x: xs[i], y: back[i])) }
        body.addLine(to: CGPoint(x: 102, y: back[n]))
        body.addLine(to: CGPoint(x: 102, y: 260))
        body.addLine(to: CGPoint(x: -2, y: 260))
        body.addLine(to: CGPoint(x: -2, y: back[0]))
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
                let wide = CGFloat(WaterBottleShape.radius(atHeight: min(1, max(0, bubble.y))))
                let bx = cx + CGFloat(bubble.u) * ri * wide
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
            let x = cx + CGFloat(drop.u) * rc
            let base = ys - slope * (x - cx) - CGFloat(w.surface(at: drop.u)) * rc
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
        let width0 = min(3.4, max(1.5, 1.3 + CGFloat(p.rate) * 8)) * (compact ? 1.25 : 1)
        let source = G.y(fill: 1.4)
        let age = p.age
        let n = 18
        var left: [CGPoint] = [], right: [CGPoint] = [], mid: [CGPoint] = [], widths: [CGFloat] = []
        for i in 0...n {
            let y = yTop + (yEnd - yTop) * CGFloat(i) / CGFloat(n)
            // Inside the bottle, past the walls it runs down the inside of
            // the wall; above the mouth it falls free.
            let height = G.fill(atY: y)
            let wide = CGFloat(WaterBottleShape.radius(atHeight: Double(min(1, max(0, height)))))
            let limit: CGFloat = height <= 1 ? 0.82 * ri * wide : 100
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

    /// Screen y of the front of the outside at `x`, height `z` mm.
    private static func frontY(_ x: CGFloat, _ z: CGFloat) -> CGFloat {
        let r = G.outerRadius(atZ: z)
        let d = (x - G.centerX) / max(1, r)
        return G.baseY - z * G.cosElevation + r * G.ellipse * max(0, 1 - d * d).squareRoot()
    }

    /// Where the water leaves the lip, mm.
    private static let startZ: CGFloat = G.rimZ - 2

    /// Height in mm of a point `run` fill heights down from the lip.
    private static func runZ(_ run: Double) -> CGFloat {
        startZ - CGFloat(run) * G.fillHeight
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

    /// While the flow is strong: a thin sheet down the neck from the lip,
    /// with a ragged lower edge where it breaks into runs.
    private static func drawSheet(_ w: WaterPhysics, in context: GraphicsContext, weight: (Double) -> Double) {
        var ctx = context
        let cx = G.centerX
        let len = min(0.12, w.flux * 1.2)
        let phase = (w.shimmerTime ?? 0) * 3
        let n = 30
        var top: [CGPoint] = [], bottom: [CGPoint] = []
        for i in 0...n {
            let u = -1 + 2 * Double(i) / Double(n)
            let ruffle = 0.55 + 0.45 * sin(u * 9 + phase)
            let zt = startZ
            let zb = runZ(len * weight(u) * ruffle)
            let xt = cx + CGFloat(u) * G.outerRadius(atZ: zt)
            let xb = cx + CGFloat(u) * G.outerRadius(atZ: zb)
            top.append(CGPoint(x: xt, y: frontY(xt, zt)))
            bottom.append(CGPoint(x: xb, y: frontY(xb, zb)))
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

    /// One run down the outside, following the bottle down the neck, out
    /// over the shoulder and down the body: a soft body, light on both
    /// edges, and a bead at its front that fades as it reaches the foot.
    private static func drawRun(_ r: WaterPhysics.Rivulet, in context: GraphicsContext, compact: Bool) {
        var ctx = context
        let cx = G.centerX
        let wd = CGFloat(r.width) * (compact ? 1.5 : 1)
        let edge = abs(r.u) > 0.9
        let steps = 26
        var pts: [CGPoint] = []
        pts.reserveCapacity(steps + 1)
        for i in 0...steps {
            let run = r.tail + (r.head - r.tail) * Double(i) / Double(steps)
            let z = runZ(run)
            let radius = G.outerRadius(atZ: z)
            // At the sides a run stands a little proud of the silhouette.
            let lim = edge ? radius + wd * 0.3 : radius - wd * 0.5
            let drop = (startZ - z) * G.cosElevation
            let wiggle = CGFloat(sin(run * 13 + r.phase) * 0.55 * min(1, run * 8))
            let along = cx + CGFloat(r.u) * (radius - 0.6)
            let x = min(cx + lim, max(cx - lim, along + drop * CGFloat(r.drift) * 0.25 + wiggle))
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
