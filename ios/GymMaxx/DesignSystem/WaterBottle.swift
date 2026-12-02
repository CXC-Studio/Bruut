import CoreMotion
import SwiftUI

// MARK: - The bottle

/// A clear gym bottle with a dark anodised cap, holding water that rises,
/// ripples, sloshes and settles, and leans when the phone tilts.
///
/// How it is drawn. Three layers in a fixed 5:12 box (100 x 240 design
/// units, 1 unit = 1 mm of a 92 mm wide bottle):
/// 1. `WaterBottleBack`: the far half of the glass, rendered in Cycles with
///    transparent film (ios/Scripts/water-bottle). Sits behind the water.
/// 2. The liquid, drawn every frame in a `Canvas` from `WaterPhysics`,
///    clipped to the cavity silhouette exported from the same Blender
///    profile, so the water meets the glass exactly.
/// 3. `WaterBottleFront`: the near half of the glass with its reflections,
///    wall thickness and etched scale, and the cap with its loop.
/// Both sizes use the same images, so the Home card and the tracker show
/// the same bottle. Compact skips the caustics and the finest bubbles and
/// never reads motion.
///
/// Redraws happen only while something moves: the timeline pauses when the
/// water is at rest, when the view is off screen or scrolled away, and when
/// the app is not active. Device motion runs only for a visible hero bottle
/// with tilt on, Reduce Motion off and a sensor present (not in the
/// Simulator). Under Reduce Motion the level eases with no slosh, ripple,
/// bubbles or tilt; UI tests (-uiTesting) get a still bottle at once.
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
    ///   - fill: target fill, 0...1 (clamped here too).
    ///   - style: `.hero` for the tracker, `.compact` for the Home card.
    ///   - disturbance: bump on each add or remove to ripple the surface;
    ///     an add also brings a few bubbles and a small splash.
    ///   - celebrate: bump when the goal is first reached.
    ///   - tiltEnabled: let the water follow the phone's tilt (hero only).
    init(fill: Double,
         style: Style = .hero,
         disturbance: Int = 0,
         celebrate: Int = 0,
         tiltEnabled: Bool = true) {
        self.fill = min(1, max(0, fill))
        self.style = style
        self.disturbance = disturbance
        self.celebrate = celebrate
        self.tiltEnabled = tiltEnabled
        _box = State(initialValue: WaterBox(fill: min(1, max(0, fill))))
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
    private var usesMotion: Bool {
        style == .hero && tiltEnabled && !reduceMotion && !Motion.uiTesting && live
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !(running && live))) { timeline in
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
        }
    }

    /// Starts the timeline if it was resting.
    private func wake() {
        if !running { box.sim.resetClock() }
        running = true
    }

    /// Reads gravity about 30 times a second while this task lives (it is
    /// cancelled when the bottle leaves the screen or the app goes
    /// inactive), and steers the surface. Small changes inside a dead band
    /// are ignored, so a phone held still lets the timeline pause.
    private func followGravity() async {
        let motion = BottleMotion.shared
        guard motion.start() else { return }
        defer {
            motion.stop()
            // Upright again for next time; it settles when next on screen.
            if box.steer(toward: 0) { wake() }
        }
        while !Task.isCancelled {
            if let g = motion.gravity {
                let angle = WaterPhysics.surfaceAngle(gravityX: g.x, gravityY: g.y)
                if box.steer(toward: angle) { wake() }
            }
            try? await Task.sleep(for: .milliseconds(33))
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

// MARK: - Device motion

/// The app's one CMMotionManager, used in pull mode from the main actor:
/// no handler closures, so nothing crosses an isolation boundary. Device
/// motion (gravity) needs no permission prompt and no Info.plist key; only
/// the motion-activity APIs (steps, activity type) do.
final class BottleMotion {
    static let shared = BottleMotion()

    private let manager = CMMotionManager()
    private var users = 0

    /// Starts updates if this is the first user. False when the device has
    /// no motion sensors (the Simulator), and then nothing was started.
    func start() -> Bool {
        guard manager.isDeviceMotionAvailable else { return false }
        users += 1
        if users == 1 {
            manager.deviceMotionUpdateInterval = 1.0 / 30
            manager.startDeviceMotionUpdates()
        }
        return true
    }

    /// Stops updates when the last user leaves.
    func stop() {
        guard users > 0 else { return }
        users -= 1
        if users == 0 { manager.stopDeviceMotionUpdates() }
    }

    /// Latest gravity in device axes (x right, y up), in g.
    var gravity: (x: Double, y: Double)? {
        guard let g = manager.deviceMotion?.gravity else { return nil }
        return (g.x, g.y)
    }
}

// MARK: - Geometry

/// The bottle's geometry in the design box, from the Blender profile
/// (ios/Scripts/water-bottle/bottle.py). Keep in step with the images: if
/// the profile changes, re-render and regenerate `cavity`.
nonisolated enum WaterBottleGeometry {
    static let backImage = "WaterBottleBack"
    static let frontImage = "WaterBottleFront"

    /// Width over height of the box and the images.
    static let aspect: CGFloat = 100.0 / 240.0
    static let boxWidth: CGFloat = 100
    static let boxHeight: CGFloat = 240
    /// Bottle axis.
    static let centerX: CGFloat = 50
    /// Cavity (inside wall) radius.
    static let cavityRadius: CGFloat = 43.8
    /// Ellipse ratio ry/rx: the camera's elevation, sin(6.9 degrees).
    static let ellipse: CGFloat = 0.12
    /// Surface centre at fill 0 (the floor) and fill 1 (the full line).
    static let floorY: CGFloat = 223.545
    static let fullY: CGFloat = 99.4483

    /// The cavity's silhouette: (x, top, bottom) per column, left to right,
    /// the union of the projected inner rings. The liquid is clipped to it.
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
        19.029, 74.307, 226.264, 19.643, 73.707, 226.359, 20.269, 73.059, 226.452, 20.906, 72.325, 226.541,
        21.554, 56.548, 226.627, 22.214, 55.999, 226.711, 22.884, 55.706, 226.792, 23.564, 55.481, 226.870,
        24.255, 55.292, 226.945, 24.956, 55.127, 227.018, 25.666, 54.979, 227.089, 26.386, 54.844, 227.157,
        27.115, 54.721, 227.222, 27.852, 54.607, 227.286, 28.598, 54.501, 227.347, 29.353, 54.402, 227.405,
        30.115, 54.309, 227.461, 30.885, 54.222, 227.515, 31.663, 54.141, 227.567, 32.447, 54.065, 227.616,
        33.238, 53.993, 227.663, 34.036, 53.926, 227.707, 34.840, 53.863, 227.750, 35.650, 53.804, 227.790,
        36.465, 53.749, 227.827, 37.286, 53.698, 227.863, 38.111, 53.651, 227.896, 38.941, 53.607, 227.927,
        39.775, 53.567, 227.955, 40.613, 53.530, 227.982, 41.455, 53.496, 228.006, 42.300, 53.466, 228.028,
        43.148, 53.439, 228.047, 43.999, 53.416, 228.064, 44.852, 53.395, 228.079, 45.707, 53.378, 228.092,
        46.563, 53.364, 228.102, 47.421, 53.353, 228.110, 48.280, 53.345, 228.116, 49.140, 53.341, 228.119,
        50.000, 53.339, 228.120, 50.860, 53.341, 228.119, 51.720, 53.345, 228.116, 52.579, 53.353, 228.110,
        53.437, 53.364, 228.102, 54.293, 53.378, 228.092, 55.148, 53.395, 228.079, 56.001, 53.416, 228.064,
        56.852, 53.439, 228.047, 57.700, 53.466, 228.028, 58.545, 53.496, 228.006, 59.387, 53.530, 227.982,
        60.225, 53.567, 227.955, 61.059, 53.607, 227.927, 61.889, 53.651, 227.896, 62.714, 53.698, 227.863,
        63.535, 53.749, 227.827, 64.350, 53.804, 227.790, 65.160, 53.863, 227.750, 65.964, 53.926, 227.707,
        66.762, 53.993, 227.663, 67.553, 54.065, 227.616, 68.337, 54.141, 227.567, 69.115, 54.222, 227.515,
        69.885, 54.309, 227.461, 70.647, 54.402, 227.405, 71.402, 54.501, 227.347, 72.148, 54.607, 227.286,
        72.885, 54.721, 227.222, 73.614, 54.844, 227.157, 74.334, 54.979, 227.089, 75.044, 55.127, 227.018,
        75.745, 55.292, 226.945, 76.436, 55.481, 226.870, 77.116, 55.706, 226.792, 77.786, 55.999, 226.711,
        78.446, 56.548, 226.627, 79.094, 72.325, 226.541, 79.731, 73.059, 226.452, 80.357, 73.707, 226.359,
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

// MARK: - Liquid

/// Draws the water from a `WaterPhysics` state. Ported line for line from
/// the HTML canvas prototype the look was tuned in; the colours were set
/// against Cycles renders of real water in this bottle (deep blue, darker
/// in the middle, brighter toward the walls, a crisp bright waterline over a
/// dark surface), kept a little clearer than physics for the brief.
/// Every gradient fades to its own colour at zero alpha, never to clear
/// black, so it blends the same here as in the prototype.
enum WaterLiquidRenderer {
    private typealias G = WaterBottleGeometry

    private static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> Color {
        Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: a)
    }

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

    static func draw(_ w: WaterPhysics, in context: inout GraphicsContext, size: CGSize, compact: Bool) {
        let f = CGFloat(w.level)
        guard f > 0.002 else { return }
        let s = min(size.width / G.boxWidth, size.height / G.boxHeight)
        guard s > 0 else { return }
        var ctx = context
        ctx.translateBy(x: (size.width - G.boxWidth * s) / 2, y: (size.height - G.boxHeight * s) / 2)
        ctx.scaleBy(x: s, y: s)
        let hair = 1 / s

        let cx = G.centerX, ri = G.cavityRadius
        let n = compact ? 28 : 56
        let ys = G.floorY - f * (G.floorY - G.fullY)
        let slope = CGFloat(tan(w.tilt))
        let ry = ri * G.ellipse
        var xs: [CGFloat] = [], back: [CGFloat] = [], front: [CGFloat] = []
        xs.reserveCapacity(n + 1)
        back.reserveCapacity(n + 1)
        front.reserveCapacity(n + 1)
        for i in 0...n {
            let u = -1 + 2 * CGFloat(i) / CGFloat(n)
            let x = cx + u * ri
            let h = ys - slope * (x - cx) - CGFloat(w.surface(at: Double(u))) * ri
            let k = ry * max(0, 1 - u * u).squareRoot()
            xs.append(x)
            back.append(h - k)
            front.append(h + k)
        }
        ctx.clip(to: G.cavityPath)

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
                floor.scaleBy(x: 1, y: 0.22)
                floor.fill(Path(CGRect(x: -60, y: -60, width: 120, height: 120)), with: .radialGradient(Gradient(stops: [
                    .init(color: rgb(140, 210, 255, 0.16), location: 0),
                    .init(color: rgb(140, 210, 255, 0.07), location: 0.6),
                    .init(color: rgb(140, 210, 255, 0), location: 1),
                ]), center: .zero, startRadius: 0, endRadius: ri * 0.95))
                // Lens caustic dome.
                let hgt = max(8, G.floorY - ys)
                var dome = inner
                dome.translateBy(x: cx, y: G.floorY + 4)
                dome.scaleBy(x: 1, y: min(1.25, hgt / (ri * 1.15)))
                let a = arch
                dome.fill(Path(CGRect(x: -60, y: -200, width: 120, height: 200)), with: .radialGradient(Gradient(stops: [
                    .init(color: rgb(a.0, a.1, a.2, 0), location: 0),
                    .init(color: rgb(a.0, a.1, a.2, 0), location: 0.45),
                    .init(color: rgb(a.0, a.1, a.2, archAlpha), location: 0.80),
                    .init(color: rgb(a.0, a.1, a.2, archAlpha * 0.4), location: 0.92),
                    .init(color: rgb(a.0, a.1, a.2, 0), location: 1),
                ]), center: .zero, startRadius: 0, endRadius: ri * 0.98))
            }
            inner.blendMode = .normal

            // Bubbles.
            let b = bubbleRim
            for bubble in w.bubbles where bubble.delay <= 0 {
                let r = CGFloat(bubble.r)
                if compact && r < 0.9 { continue }
                let bx = cx + CGFloat(bubble.u) * ri
                let by = G.floorY - CGFloat(bubble.y) * (G.floorY - G.fullY)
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
}
