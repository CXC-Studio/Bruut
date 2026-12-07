import SwiftUI

/// The brand letters as flat polygons on a 100-tall grid, from the brand
/// kit. Holes are cut with even-odd fill.
nonisolated struct BrandGlyph: Shape {
    enum Letter { case b, r, u, t }
    let letter: Letter

    static func width(_ l: Letter) -> CGFloat { l == .r || l == .t ? 60 : 58 }

    private var outlines: [[CGPoint]] {
        func p(_ pts: [(CGFloat, CGFloat)]) -> [CGPoint] { pts.map { CGPoint(x: $0.0, y: $0.1) } }
        func box(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> [CGPoint] { p([(x0, y0), (x1, y0), (x1, y1), (x0, y1)]) }
        switch letter {
        case .b:
            return [p([(0, 0), (46, 0), (58, 12), (58, 38), (52, 50), (58, 62), (58, 88), (46, 100), (0, 100)]),
                    box(22, 20, 36, 40), box(22, 60, 36, 80)]
        case .r:
            return [p([(0, 0), (46, 0), (58, 12), (58, 44), (50, 54), (60, 100), (38, 100), (30, 62), (22, 62), (22, 100), (0, 100)]),
                    box(22, 20, 36, 42)]
        case .u:
            return [p([(0, 0), (22, 0), (22, 80), (36, 80), (36, 0), (58, 0), (58, 88), (46, 100), (12, 100), (0, 88)])]
        case .t:
            return [p([(0, 0), (60, 0), (60, 20), (41, 20), (41, 100), (19, 100), (19, 20), (0, 20)])]
        }
    }

    func path(in rect: CGRect) -> Path {
        let s = rect.height / 100
        var path = Path()
        for shape in outlines {
            path.addLines(shape.map { CGPoint(x: rect.minX + $0.x * s, y: rect.minY + $0.y * s) })
            path.closeSubpath()
        }
        return path
    }
}

/// The wordmark from the brand kit: BRUUT in the flat brand letters on the
/// 11 degree slant, all five letters red, like the widgets. The red is
/// the brand mark, not an action: it is never a button fill (the screen's
/// one action is the white primary). On a coloured or
/// photographic surface (a sticker over a photo) pass `ink: .white`.
/// `shown` brings it in letter by letter (nil shows all five); each letter
/// rises into place with `animation`, one `Motion.stagger` after the last.
/// Its size is fixed (shapes, not type), so share images stay exact.
struct BrandWordmark: View {
    var height: CGFloat = 64
    /// The letters' colour where red can't be used; nil is red.
    var ink: Color? = nil
    var shown: Int? = nil
    var animation: Animation? = nil
    var reduceMotion = false

    private static let letters: [BrandGlyph.Letter] = [.b, .r, .u, .u, .t]

    /// The mark's laid-out width at `height`: its letters and the gaps.
    static func width(height: CGFloat) -> CGFloat {
        letters.reduce(0) { $0 + BrandGlyph.width($1) } * height / 100 + CGFloat(letters.count - 1) * height * 0.09
    }

    var body: some View {
        let color = ink ?? Sprint.red
        let stagger = Motion.stagger
        HStack(spacing: height * 0.09) {
            ForEach(Array(Self.letters.enumerated()), id: \.offset) { i, l in
                let on = shown.map { i < $0 } ?? true
                BrandGlyph(letter: l)
                    .fill(color, style: FillStyle(eoFill: true))
                    .frame(width: BrandGlyph.width(l) * height / 100, height: height)
                    .opacity(on ? 1 : 0)
                    .offset(y: on || reduceMotion ? 0 : height * 0.35)
                    .animation(animation?.delay(Double(i) * stagger), value: on)
            }
        }
        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.194, d: 1, tx: height * 0.097, ty: 0))
        .accessibilityElement()
        .accessibilityLabel("Bruut")
    }
}

// MARK: - When the splash shows, and for how long

/// The launch splash's rules as plain numbers, so the tests hold them
/// (DESIGN.md "Splash": D, Through the B, with the icon field):
/// - a cold launch shows it for `longest` (1.2 s), a warm return (back
///   within `warmWindow` of leaving, even if iOS ended the process
///   meanwhile) shows nothing;
/// - it shows only once onboarding is done, never under UI tests (unless a
///   screenshot holds it), and a deep link skips it (GymMaxxApp);
/// - the plates clack onto the B at `clacks`, the B opens at `zoomStart`
///   and Home settles from `homeFrom` (112%) to full size by the end;
/// - a tap plays out the rest in `tapFinish` (0.2 s);
/// - Reduce Motion gets the still mark and field, a hold and a cross-fade:
///   no clacks, no zoom, Home at full size underneath;
/// - after onboarding's payoff the same zoom plays from the loaded mark,
///   with no clacks (`handoff`).
nonisolated struct SplashPlan: Equatable, Sendable {
    enum Launch: Equatable, Sendable { case cold, warm }
    enum Style: Equatable, Sendable { case none, fade, full }

    let style: Style
    /// Where on the timeline it starts: 0 on a launch, after the last
    /// clack when the mark is already loaded.
    let from: Double
    /// Where it ends: Home, full size.
    let total: Double
    /// Home's scale under the window; it settles to 1.
    let homeFrom: Double
    /// When each plate lands on the B, nearest first.
    let clacks: [Double]

    /// Seconds on screen.
    var length: Double { total - from }

    /// The longest a splash may take.
    static let longest = 1.2
    /// A tap plays out the rest in this long.
    static let tapFinish = 0.2
    /// The B starts to open into Home.
    static let zoomStart = 0.44
    /// Back within ten minutes of leaving is a warm return.
    static let warmWindow: TimeInterval = 10 * 60

    static let skipped = SplashPlan(style: .none, from: 0, total: 0, homeFrom: 1, clacks: [])

    /// The plan for this launch.
    static func plan(_ launch: Launch, reduceMotion: Bool) -> SplashPlan {
        guard launch == .cold else { return .skipped }
        if reduceMotion { return SplashPlan(style: .fade, from: 0, total: 0.85, homeFrom: 1, clacks: []) }
        return SplashPlan(style: .full, from: 0, total: 1.2, homeFrom: 1.12, clacks: [0.12, 0.23, 0.34])
    }

    /// Onboarding's payoff into the first Home: the zoom only.
    static func handoff(reduceMotion: Bool) -> SplashPlan {
        if reduceMotion { return SplashPlan(style: .fade, from: 0.2, total: 0.85, homeFrom: 1, clacks: []) }
        return SplashPlan(style: .full, from: 0.34, total: 1.2, homeFrom: 1.12, clacks: [])
    }

    /// Cold, unless the app was last left less than `warmWindow` ago. A
    /// time in the future (the clock was changed) reads as cold.
    static func launch(lastLeft: Date?, now: Date) -> Launch {
        guard let lastLeft else { return .cold }
        let away = now.timeIntervalSince(lastLeft)
        return (away >= 0 && away < warmWindow) ? .warm : .cold
    }

    /// Whether this process opens on the splash at all.
    static func shows(_ launch: Launch, onboarded: Bool, uiTesting: Bool, held: Bool) -> Bool {
        if held { return true }
        return (launch == .cold) && onboarded && !uiTesting
    }
}

/// The splash's timeline as pure maths (splash.html, `makeD`): where the
/// plates are, how far the mark has zoomed, and Home's scale, at a time.
nonisolated enum ThroughTheB {
    static func seg(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
    static func lerp(_ a: Double, _ b: Double, _ p: Double) -> Double { a + (b - a) * p }
    static func inQ(_ p: Double) -> Double { p * p }
    static func outQ(_ p: Double) -> Double { 1 - (1 - p) * (1 - p) }
    static func outC(_ p: Double) -> Double { 1 - pow(1 - p, 3) }
    static func ioQ(_ p: Double) -> Double { p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2 }
    /// A damped wobble that starts at 0 the moment something lands.
    static func ring(_ tau: Double, _ amp: Double, _ hz: Double, _ damp: Double) -> Double {
        tau < 0 ? 0 : amp * exp(-damp * tau) * sin(2 * .pi * hz * tau)
    }

    /// When each plate (far, middle, near) starts and lands.
    static let starts: [Double] = [0.14, 0.06, 0]
    static let lands: [Double] = [0.34, 0.23, 0.12]

    /// Each piece's sideways offset in tile units (far, middle, near plate,
    /// the B): the plates slide in from the left and clack on, each clack
    /// nudging the B (a damped 9 Hz ring). No nudges without clacks.
    static func offsets(_ t: Double, clacks: Bool) -> [Double] {
        var out: [Double] = (0..<3).map { i in
            let q = seg(t, starts[i], lands[i])
            let from = -Double(3 - i) * 95
            return q >= 1 ? 0 : from * (1 - inQ(q))
        }
        var nudge = 0.0
        if clacks { for l in lands { nudge += ring(t - l, 9, 9, 22) } }
        for i in 0..<3 where t >= lands[i] { out[i] += nudge }
        out.append(nudge)
        return out
    }

    /// How many times bigger the mark is: a wind-up to 94%, then 60 times
    /// over 0.44 to 0.98, slow and then a rush.
    static func zoom(_ t: Double) -> Double {
        let wind = 1 - 0.06 * outQ(seg(t, 0.34, 0.46))
        let p = seg(t, SplashPlan.zoomStart, 0.98)
        return exp(lerp(log(wind), log(60), pow(p, 2.4)))
    }

    /// Home's scale behind the window: 112% to full size, easing out.
    static func homeScale(_ t: Double, from: Double) -> Double {
        lerp(from, 1, outC(seg(t, SplashPlan.zoomStart, 1.2)))
    }
}

/// When the app last went to the background, kept across launches so a
/// quick return after iOS ended the process still counts as warm.
enum SplashClock {
    static let leftKey = "splash.leftAt"

    /// Screenshots (-uiTesting): `-splashAt 0.7` holds the splash at that
    /// moment; `-splashHold YES` holds it at 0.2 s, the field settled.
    static let frozen: Double? = {
        let d = UserDefaults.standard
        guard ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return nil }
        if d.object(forKey: "splashAt") != nil { return d.double(forKey: "splashAt") }
        return d.bool(forKey: "splashHold") ? 0.2 : nil
    }()

    static var held: Bool { frozen != nil }

    /// Called as the app goes to the background.
    static func noteLeft(at date: Date = .now) {
        UserDefaults.standard.set(date.timeIntervalSince1970, forKey: leftKey)
    }

    static var lastLeft: Date? {
        let t = UserDefaults.standard.double(forKey: leftKey)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    /// Whether this launch opens on the splash.
    static func showsOnLaunch(now: Date = .now) -> Bool {
        SplashPlan.shows(SplashPlan.launch(lastLeft: lastLeft, now: now),
                         onboarded: UserDefaults.standard.bool(forKey: "onboarded"),
                         uiTesting: Motion.uiTesting, held: held)
    }
}

// MARK: - The splash

/// D, Through the B (DESIGN.md "Splash"), 1.2 s over Home. The app icon's
/// mark in brand red on black over a faint field of Bruut's equipment
/// glyphs; the field settles in from the centre, the plates clack onto
/// the B one by one (each clack sends a shudder through the field), the
/// mark winds up, then grows sixty times into a window onto Home while the
/// icons stream out past you. The mark's red clears into the wash's red,
/// so Home simply appears; Home settles from 112%. A tap plays out the
/// rest in 0.2 s. Reduce Motion: the still mark and field, a hold, a
/// cross-fade. `handoff` is onboarding's payoff into the first Home: the
/// same zoom from the loaded mark, no clacks.
struct SplashView: View {
    /// Home's scale under the splash, owned by GymMaxxApp.
    @Binding var homeScale: CGFloat
    var handoff = false
    var done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started: Date?
    @State private var tapped: (at: Date, t: Double)?
    @State private var finished = false

    private var plan: SplashPlan {
        handoff ? SplashPlan.handoff(reduceMotion: reduceMotion) : SplashPlan.plan(.cold, reduceMotion: reduceMotion)
    }

    var body: some View {
        let current = plan
        GeometryReader { geo in
            let size = geo.size
            let mark = CGPoint(x: size.width / 2, y: size.height * 360 / 736)
            let field = IconField.layout(size: size, mark: mark, top: size.height * 46 / 736)
            TimelineView(.animation(paused: SplashClock.frozen != nil)) { tl in
                let t = time(tl.date, current)
                Canvas { ctx, canvas in
                    SplashFrame.draw(&ctx, size: canvas, t: t, plan: current, mark: mark, field: field)
                }
            }
        }
        .ignoresSafeArea()
        .contentShape(.rect)
        .onTapGesture { skip() }
        .accessibilityElement()
        .accessibilityLabel("Bruut")
        .task { await run() }
        .onDisappear { homeScale = 1 }
    }

    /// The moment on the timeline: from the start at real speed, or after
    /// a tap, sped up to end `tapFinish` later.
    private func time(_ now: Date, _ plan: SplashPlan) -> Double {
        if let frozen = SplashClock.frozen { return frozen }
        guard let started else { return plan.from }
        if let tapped {
            let rate = (plan.total - tapped.t) / SplashPlan.tapFinish
            return min(plan.total, tapped.t + now.timeIntervalSince(tapped.at) * rate)
        }
        return min(plan.total, plan.from + now.timeIntervalSince(started))
    }

    private func run() async {
        let plan = self.plan
        if let frozen = SplashClock.frozen {
            homeScale = plan.style == .full ? ThroughTheB.homeScale(frozen, from: plan.homeFrom) : 1
            return
        }
        guard plan.style != .none else { finish(); return }
        homeScale = plan.homeFrom
        started = .now
        if plan.style == .full {
            let wait = max(0, SplashPlan.zoomStart - plan.from)
            try? await Task.sleep(for: .milliseconds(Int(wait * 1000)))
            if !Task.isCancelled, tapped == nil {
                // Out of the window's rush: ease out, as the timeline does.
                withAnimation(.timingCurve(0.215, 0.61, 0.355, 1, duration: plan.total - SplashPlan.zoomStart)) { homeScale = 1 }
            }
        }
        while !Task.isCancelled, time(.now, plan) < plan.total {
            try? await Task.sleep(for: .milliseconds(30))
        }
        guard !Task.isCancelled else { return }
        finish()
    }

    /// A tap: the rest plays out in 0.2 s.
    private func skip() {
        guard !finished, tapped == nil, started != nil, SplashClock.frozen == nil else { return }
        let now = Date.now
        tapped = (at: now, t: time(now, self.plan))
        withAnimation(.easeOut(duration: SplashPlan.tapFinish)) { homeScale = 1 }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        homeScale = 1
        done()
    }
}

/// One frame of the splash, drawn over Home: black everywhere but the
/// mark (even-odd), the field outside the mark, then the mark's red.
enum SplashFrame {
    static let markWidth: CGFloat = 180
    private static let centre = CGPoint(x: LoadedMark.bounds.midX, y: LoadedMark.bounds.midY)

    static func draw(_ ctx: inout GraphicsContext, size: CGSize, t: Double, plan: SplashPlan, mark at: CGPoint,
                     field: [FieldIcon]) {
        typealias M = ThroughTheB
        let red = Sprint.red
        let k0 = markWidth / LoadedMark.bounds.width
        let screen = Path(CGRect(origin: .zero, size: size))
        if plan.style == .fade {
            // Reduce Motion: the loaded mark on the still field fades in,
            // holds, and cross-fades into Home.
            let inA = M.seg(t, 0, 0.2), out = M.ioQ(M.seg(t, 0.6, 0.85))
            ctx.fill(screen, with: .color(Sprint.bg.opacity(1 - out)))
            let a = inA * (1 - out)
            for it in field {
                IconField.draw(&ctx, kind: it.kind, at: CGPoint(x: it.x, y: it.y), size: 30, alpha: 0.07 * Double(it.clear) * a)
            }
            let still = LoadedMark.path(k: k0, anchor: centre, at: at, offsets: [0, 0, 0, 0])
            ctx.fill(still, with: .color(red.opacity(a)))
            return
        }
        guard t < 0.98 else { return }
        let offs = M.offsets(t, clacks: !plan.clacks.isEmpty).map { CGFloat($0) }
        let z = M.zoom(t)
        let aim = LoadedMark.aim
        let c0 = CGPoint(x: at.x + (aim.x - centre.x) * k0, y: at.y + (aim.y - centre.y) * k0)
        let mp = M.ioQ(M.seg(t, SplashPlan.zoomStart, 0.98))
        let zc = CGPoint(x: M.lerp(c0.x, size.width / 2, mp), y: M.lerp(c0.y, size.height * 368 / 736, mp))
        let markPath = LoadedMark.path(k: k0 * z, anchor: aim, at: zc, offsets: offs)
        var hole = screen
        hole.addPath(markPath)
        // The last black (the B's slot, near the top) melts away instead of cutting.
        let black = 1 - M.ioQ(M.seg(t, 0.92, 0.97))
        ctx.fill(hole, with: .color(Sprint.bg.opacity(black)), style: FillStyle(eoFill: true))
        let fade = 1 - M.ioQ(M.seg(t, 0.6, 0.9))
        if fade > 0 {
            ctx.drawLayer { layer in
                layer.clip(to: hole, style: FillStyle(eoFill: true))
                let fz = pow(z, 0.6)
                let zx = Double(zc.x), zy = Double(zc.y)
                for it in field {
                    var a = 0.07 * Double(it.clear) * fade
                    guard a > 0.002 else { continue }
                    var s = 1.0
                    var x = Double(it.x), y = Double(it.y)
                    // Settle in from the centre outward, then a shudder per clack.
                    let delay = Double(it.dn) * 0.1
                    let p = M.outC(M.seg(t, delay, delay + 0.12))
                    a *= p
                    s = M.lerp(0.86, 1, p)
                    for c in plan.clacks { x += M.ring(t - c - Double(it.d) / 1500, 1.6, 11, 20) }
                    // The zoom: out from the zoom point, slower than the mark.
                    if z != 1 {
                        x = zx + (x - zx) * fz
                        y = zy + (y - zy) * fz
                        s *= pow(fz, 0.7)
                    }
                    IconField.draw(&layer, kind: it.kind, at: CGPoint(x: x, y: y), size: 30 * s, alpha: a)
                }
            }
        }
        let clearing = t >= SplashPlan.zoomStart ? 1 - M.ioQ(M.seg(t, 0.5, 0.74)) : 1
        if clearing > 0 { ctx.fill(markPath, with: .color(red.opacity(clearing))) }
    }
}
