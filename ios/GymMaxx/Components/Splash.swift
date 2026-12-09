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

/// The wordmark as one path, as `BrandWordmark` lays it out and shears it,
/// so the splash's word lands exactly on Home's.
nonisolated enum WordmarkPath {
    static let letters: [BrandGlyph.Letter] = [.b, .r, .u, .u, .t]

    /// BrandWordmark's 11° shear at `height`, about its box's top-left.
    static func shear(height h: CGFloat) -> CGAffineTransform {
        CGAffineTransform(a: 1, b: 0, c: -SplashScript.shear, d: 1, tx: h * SplashScript.shear / 2, ty: 0)
    }

    /// The laid-out width at `height` (BrandWordmark.width).
    static func width(height h: CGFloat) -> CGFloat {
        letters.reduce(0) { $0 + BrandGlyph.width($1) } * h / 100 + CGFloat(letters.count - 1) * h * 0.09
    }

    /// The five letters at `height`, the box's top-left at the origin, sheared.
    static func path(height h: CGFloat) -> Path {
        var p = Path()
        var x: CGFloat = 0
        for l in letters {
            let w = BrandGlyph.width(l) * h / 100
            p.addPath(BrandGlyph(letter: l).path(in: CGRect(x: x, y: 0, width: w, height: h)))
            x += w + h * 0.09
        }
        return p.applying(shear(height: h))
    }
}

// MARK: - When the splash shows, and for how long

/// The launch splash's rules as plain numbers, so the tests hold them
/// (DESIGN.md "Splash": S-AE · Split, with S-A2 · Stamp as its fallback):
/// - a cold launch shows it, a warm return (back within `warmWindow` of
///   leaving, even if iOS ended the process meanwhile) shows nothing;
/// - it shows only once onboarding is done, never under UI tests (unless a
///   screenshot holds it), and a deep link skips it (GymMaxxApp);
/// - Split takes 1.05 s and the Stamp 1.00 (`SplashScript`), never longer
///   than `longest`; it never holds the app: Home is laid out underneath
///   from the first frame;
/// - a tap plays out the rest in `tapFinish` (0.2 s);
/// - Reduce Motion: the mark holds to 0.25 s and cross-fades into Home by 0.55;
/// - after onboarding's payoff the same splash plays from the mark
///   (`handoff`); the first Home is day one, so it is the Stamp.
nonisolated struct SplashPlan: Equatable, Sendable {
    enum Launch: Equatable, Sendable { case cold, warm }
    enum Style: Equatable, Sendable { case none, fade, full }

    let style: Style
    /// Where on the timeline it starts: 0, the mark, as the launch image.
    let from: Double

    /// The longest a splash may take.
    static let longest = 1.05
    /// A tap plays out the rest in this long.
    static let tapFinish = 0.2
    /// Back within ten minutes of leaving is a warm return.
    static let warmWindow: TimeInterval = 10 * 60

    static let skipped = SplashPlan(style: .none, from: 0)

    /// The plan for this launch.
    static func plan(_ launch: Launch, reduceMotion: Bool) -> SplashPlan {
        guard launch == .cold else { return .skipped }
        return SplashPlan(style: reduceMotion ? .fade : .full, from: 0)
    }

    /// Onboarding's payoff into the first Home: the same splash from the
    /// mark (the payoff's own mark is the icon's).
    static func handoff(reduceMotion: Bool) -> SplashPlan {
        plan(.cold, reduceMotion: reduceMotion)
    }

    /// Where it ends for this landing: Home.
    func total(_ landing: SplashLanding) -> Double {
        switch style {
        case .none: 0
        case .fade: SplashScript.fadeEnd
        case .full: SplashScript.times(landing).total
        }
    }

    /// Seconds on screen.
    func length(_ landing: SplashLanding) -> Double { max(0, total(landing) - from) }

    /// After a tap at timeline time `at`, the timeline `elapsed` seconds
    /// later: the rest plays out in `tapFinish`, at an even speed.
    static func skipping(from at: Double, elapsed: Double, total: Double) -> Double {
        guard total > at else { return total }
        let rate = (total - at) / tapFinish
        return min(total, at + max(0, elapsed) * rate)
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

    /// What plays: the plan's style and where the plates land. With no
    /// wordmark measured there's nowhere to fly the word to, so the mark
    /// cross-fades; a split needs all three of its squares measured, or it
    /// plays the Stamp.
    static func resolve(style: Style, home: SplashHome?, wordmark: Bool, days: Set<Int>) -> (style: Style, landing: SplashLanding) {
        guard style == .full else { return (style, .stamp) }
        guard wordmark else { return (.fade, .stamp) }
        let landing = SplashLanding.pick(home)
        let measured = landing.days.allSatisfy { days.contains($0.index) }
        return (.full, measured ? landing : .stamp)
    }
}

/// When the app last went to the background, kept across launches so a
/// quick return after iOS ended the process still counts as warm.
enum SplashClock {
    static let leftKey = "splash.leftAt"

    /// Screenshots (-uiTesting): `-splashAt 0.48` holds the splash at that
    /// moment; `-splashHold YES` holds it on the mark.
    static let frozen: Double? = {
        let d = UserDefaults.standard
        guard ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return nil }
        if d.object(forKey: "splashAt") != nil { return d.double(forKey: "splashAt") }
        return d.bool(forKey: "splashHold") ? 0 : nil
    }()

    /// Screenshots: `-reduceMotion` plays the Reduce Motion splash.
    static let forcedReduceMotion: Bool = ProcessInfo.processInfo.arguments.contains("-uiTesting")
        && ProcessInfo.processInfo.arguments.contains("-reduceMotion")

    /// Screenshots: `-splashHandoff YES` holds the splash as it plays
    /// after onboarding's payoff (the card arrives without moving).
    static let forcedHandoff: Bool = ProcessInfo.processInfo.arguments.contains("-uiTesting")
        && ProcessInfo.processInfo.arguments.contains("-splashHandoff")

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

// MARK: - The stage: what the splash and Home share

/// The splash over this launch's Home. Home reports where its wordmark and
/// week squares are and what its card shows; the splash's clock is read by
/// the splash and by Home's pieces as they arrive (`splashArrival`), so the
/// two never drift apart. Nothing here holds the app: Home is laid out and
/// working underneath from the first frame.
@MainActor @Observable
final class SplashStage {
    static let shared = SplashStage()

    nonisolated struct Tap: Equatable, Sendable {
        let at: Date
        let t: Double
    }

    /// A splash shows (or will) over this launch's Home: Home reports to it.
    var live: Bool
    /// The splash is on screen: Home's pieces wait for their moment.
    var onScreen = false
    var plan = SplashPlan.plan(.cold, reduceMotion: false)
    var started: Date?
    var tap: Tap?
    /// Home's state, its wordmark's frame and its week squares' (global points).
    var home: SplashHome?
    /// The splash after onboarding's payoff into the first Home.
    var handoff = false
    var wordmark: CGRect?
    var days: [Int: CGRect] = [:]
    /// The screenshot walk's held moment.
    let frozen: Double? = SplashClock.frozen

    init() {
        live = SplashClock.showsOnLaunch()
    }

    /// What plays (`SplashPlan.resolve`).
    var picture: (style: SplashPlan.Style, landing: SplashLanding) {
        SplashPlan.resolve(style: plan.style, home: home, wordmark: wordmark != nil, days: Set(days.keys))
    }

    /// The moment on the timeline: from the start at real speed, or after a
    /// tap, sped up to end `tapFinish` later.
    func time(_ now: Date) -> Double {
        if let frozen { return frozen }
        guard let started else { return plan.from }
        let total = plan.total(picture.landing)
        if let tap { return SplashPlan.skipping(from: tap.t, elapsed: now.timeIntervalSince(tap.at), total: total) }
        return min(total, plan.from + now.timeIntervalSince(started))
    }

    /// Whether anything moves by itself.
    var ticking: Bool { onScreen && frozen == nil && started != nil }

    /// How a piece of Home looks now.
    func look(_ part: SplashPart, at now: Date) -> SplashScript.Look {
        guard onScreen else { return .shown }
        let p = picture
        return SplashScript.look(part, t: time(now), fading: p.style != .full, landing: p.landing, handoff: handoff)
    }

    func noteWordmark(_ frame: CGRect) {
        guard live, wordmark != frame else { return }
        wordmark = frame
    }

    func noteDay(_ index: Int, _ frame: CGRect) {
        guard live, days[index] != frame else { return }
        days[index] = frame
    }

    func noteHome(_ state: SplashHome) {
        guard live, home != state else { return }
        home = state
    }

    /// The splash is up.
    func show(_ plan: SplashPlan, handoff: Bool = false) {
        self.plan = plan
        self.handoff = handoff
        live = true
        onScreen = true
    }

    /// The splash has gone: everything of Home shows.
    func end() {
        live = false
        onScreen = false
        handoff = false
        started = nil
        tap = nil
    }
}

/// A piece of Home that arrives as the splash ends (`SplashScript.look`):
/// hidden under the splash until its moment, then up into place. Outside
/// the splash it's the piece as it is.
struct SplashArrival: ViewModifier {
    /// Nil: never waits (the same view off Home).
    let part: SplashPart?

    func body(content: Content) -> some View {
        let stage = SplashStage.shared
        TimelineView(.animation(minimumInterval: nil, paused: part == nil || !stage.ticking)) { timeline in
            let look = part.map { stage.look($0, at: timeline.date) } ?? SplashScript.Look.shown
            content
                .opacity(look.opacity)
                .offset(y: look.lift)
        }
    }
}

extension View {
    func splashArrival(_ part: SplashPart?) -> some View { modifier(SplashArrival(part: part)) }

    /// Tells the splash where this is (global points), for a piece it lands on.
    func splashTarget(_ note: @escaping (CGRect) -> Void) -> some View {
        onGeometryChange(for: CGRect.self) { (proxy: GeometryProxy) -> CGRect in
            proxy.frame(in: .global)
        } action: { (frame: CGRect) in
            note(frame)
        }
    }
}

// MARK: - The splash

/// S-AE · Split (DESIGN.md "Splash"), over Home. The icon's mark splits: the
/// B rises and becomes BRUUT, which travels to its place in Home's top row,
/// while the three plates fall into this week's squares and squash into
/// them; the red rises behind, thins into the wash, and Home arrives round
/// them. With nothing honest to land on, S-A2 · Stamp. A tap plays out the
/// rest in 0.2 s. Reduce Motion: the mark holds, then cross-fades.
struct SplashView: View {
    var handoff = false
    var done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var finished = false

    private var plan: SplashPlan {
        let reduce = systemReduceMotion || SplashClock.forcedReduceMotion
        return handoff ? SplashPlan.handoff(reduceMotion: reduce) : SplashPlan.plan(.cold, reduceMotion: reduce)
    }

    var body: some View {
        let stage = SplashStage.shared
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            TimelineView(.animation(minimumInterval: nil, paused: !stage.ticking)) { timeline in
                let picture = stage.picture
                let input = SplashFrame.Input(t: stage.time(timeline.date), style: picture.style, landing: picture.landing,
                                              wordmark: stage.wordmark?.offsetBy(dx: -origin.x, dy: -origin.y),
                                              days: stage.days.mapValues { $0.offsetBy(dx: -origin.x, dy: -origin.y) },
                                              rest: stage.home?.rest ?? false)
                let colours = SplashFrame.Colours(rest: input.rest)
                Canvas { ctx, canvas in
                    SplashFrame.draw(&ctx, size: canvas, input: input, colours: colours)
                }
            }
        }
        .ignoresSafeArea()
        .contentShape(.rect)
        .onTapGesture { skip() }
        .accessibilityElement()
        .accessibilityLabel("Bruut")
        .onAppear { stage.show(plan, handoff: handoff) }
        .task { await run() }
        .onDisappear { stage.end() }
    }

    private func run() async {
        let stage = SplashStage.shared
        guard stage.frozen == nil else { return }
        guard stage.plan.style != .none else { finish(); return }
        stage.started = .now
        while !Task.isCancelled {
            let total = stage.plan.total(stage.picture.landing)
            if stage.time(.now) >= total { break }
            try? await Task.sleep(for: .milliseconds(16))
        }
        guard !Task.isCancelled else { return }
        finish()
    }

    /// A tap: the rest plays out in 0.2 s.
    private func skip() {
        let stage = SplashStage.shared
        guard !finished, stage.tap == nil, stage.started != nil, stage.frozen == nil else { return }
        let now = Date.now
        stage.tap = SplashStage.Tap(at: now, t: stage.time(now))
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        SplashStage.shared.end()
        done()
    }
}

/// One frame of the splash, drawn over Home in the window's points.
enum SplashFrame {
    struct Input {
        var t: Double
        var style: SplashPlan.Style
        var landing: SplashLanding
        var wordmark: CGRect?
        var days: [Int: CGRect]
        var rest: Bool
    }

    /// The colours, read once a frame.
    struct Colours {
        /// The icon's red: the mark, the B, the falling plates and the word on black.
        var brand: Color
        /// The plane that rises: the wash's own top colour, so it thins into it.
        var plane: Color
        var black: Color
        var ink: Color
        var trained: Color
        var planned: Color
        var tick: Color

        init(rest: Bool) {
            brand = SplashFrame.brand
            plane = DayKind.top(rest: rest)
            black = Sprint.bg
            ink = Sprint.onRed
            trained = Sprint.done
            planned = HomeLook.planned
            tick = HomeLook.tick
        }
    }

    private static let brand = Sprint.red

    /// Tile units to the screen, for the mark where the launch image has it.
    private static func markTransform(_ mark: CGPoint) -> CGAffineTransform {
        let k = SplashScript.k
        let m = SplashScript.markMiddle
        return CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: mark.x - m.x * k, ty: mark.y - m.y * k)
    }

    static func draw(_ ctx: inout GraphicsContext, size: CGSize, input: Input, colours c: Colours) {
        let mark = SplashScript.markCentre(size)
        let screen = Path(CGRect(origin: .zero, size: size))
        let pieces = LoadedMark.pieces
        let toMark = markTransform(mark)
        if input.style == .fade {
            // Reduce Motion (and anywhere with nowhere to fly): the mark
            // holds, then cross-fades into Home.
            let a = SplashScript.fade(input.t)
            guard a > 0.001 else { return }
            ctx.fill(screen, with: .color(c.black.opacity(a)))
            for piece in pieces { ctx.fill(piece.applying(toMark), with: .color(c.brand.opacity(a))) }
            return
        }
        guard input.style == .full, let target = input.wordmark else { return }
        let times = SplashScript.times(input.landing)
        guard input.t < times.total else { return }
        let t = input.t
        let w = SplashScript.word(t: t, times: times, mark: mark, target: target, screen: size)

        // The plane: black above its 11° edge, its colour below, thinning onto the wash.
        let lean = SplashScript.lean
        let yLeft = w.edge + size.width / 2 * lean
        let yRight = w.edge - size.width / 2 * lean
        var above = Path()
        above.addLines([CGPoint(x: -20, y: -80), CGPoint(x: size.width + 20, y: -80),
                        CGPoint(x: size.width + 20, y: yRight - 20 * lean), CGPoint(x: -20, y: yLeft + 20 * lean)])
        above.closeSubpath()
        var below = Path()
        below.addLines([CGPoint(x: -20, y: yLeft + 20 * lean), CGPoint(x: size.width + 20, y: yRight - 20 * lean),
                        CGPoint(x: size.width + 20, y: size.height + 80), CGPoint(x: -20, y: size.height + 80)])
        below.closeSubpath()
        ctx.fill(above, with: .color(c.black))
        if w.plane > 0.001 { ctx.fill(below, with: .color(c.plane.opacity(w.plane))) }

        // The B, from the mark onto the big word's B.
        let bBox = SplashScript.bBox
        let s = w.bScale
        let toB = CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: w.bOrigin.x - bBox.minX * s, ty: w.bOrigin.y - bBox.minY * s)

        // The plates.
        if input.landing.isSplit {
            for (i, day) in input.landing.days.enumerated() where i < 3 {
                guard t < SplashScript.swap, let box = input.days[day.index] else { continue }
                let from = SplashScript.plate(i, mark: mark)
                let p = SplashScript.plate(i, t: t, from: from, to: box)
                switch p.stage {
                case .held, .falling:
                    let moved = pieces[i].applying(toMark).offsetBy(dx: p.centre.x - from.midX, dy: p.centre.y - from.midY)
                    ctx.fill(moved, with: .color(c.brand))
                case .squashing:
                    let colour = c.brand.mix(with: day.trained ? c.trained : c.planned, by: p.tint, in: .device)
                    ctx.fill(leaning(centre: p.centre, size: p.size, lean: lean * p.lean, radius: p.radius), with: .color(colour))
                case .landed:
                    landed(&ctx, box, trained: day.trained, pulse: p.pulse, tick: p.tick,
                           letter: HomeWeek.letters[max(0, min(6, day.index))], colours: c)
                }
            }
        } else {
            // The Stamp: the plates slide in behind the B's leading edge.
            let a = CGPoint(x: 542, y: 258).applying(toB)
            let b = CGPoint(x: 449.5, y: 742.7).applying(toB)
            let slope = (b.x - a.x) / (b.y - a.y)
            let xTop = a.x + (-80 - a.y) * slope
            let xBottom = a.x + (size.height + 80 - a.y) * slope
            var behind = Path()
            behind.addLines([CGPoint(x: -40, y: -80), CGPoint(x: xTop, y: -80), CGPoint(x: xBottom, y: size.height + 80),
                             CGPoint(x: -40, y: size.height + 80)])
            behind.closeSubpath()
            ctx.drawLayer { layer in
                layer.clip(to: behind)
                for i in (0..<3).reversed() {
                    let u = SplashScript.slid(i, t: t)
                    guard u < 1 else { continue }
                    let plate = SplashScript.plate(i, mark: mark)
                    let edge = a.x + (plate.midY - a.y) * slope
                    let dx = (edge - plate.minX + 2) * CGFloat(u)
                    layer.fill(pieces[i].applying(toMark).offsetBy(dx: dx, dy: 0), with: .color(c.brand))
                }
            }
        }

        if w.bOpacity > 0.001 {
            ctx.fill(pieces[3].applying(toB), with: .color(c.brand.opacity(w.bOpacity)), style: FillStyle(eoFill: true))
        }

        // The word: fades in over the B, RUUT wipes out from it; red on
        // black above the plane's edge, Home's black ink below it.
        if w.opacity > 0.001 {
            let h = target.height * w.scale
            let word = WordmarkPath.path(height: h).offsetBy(dx: w.origin.x, dy: w.origin.y)
            let full = WordmarkPath.width(height: h)
            let wipe = Path(CGRect(x: -h, y: -h, width: h + full * w.shown, height: 3 * h))
                .applying(WordmarkPath.shear(height: h))
                .offsetBy(dx: w.origin.x, dy: w.origin.y)
            ctx.drawLayer { layer in
                layer.opacity = w.opacity
                layer.clip(to: wipe)
                var red = layer
                red.clip(to: above)
                red.fill(word, with: .color(c.brand), style: FillStyle(eoFill: true))
                var black = layer
                black.clip(to: below)
                black.fill(word, with: .color(c.ink), style: FillStyle(eoFill: true))
            }
        }
    }

    /// A rounded parallelogram: `lean` is the top edge's run per unit of height.
    static func leaning(centre: CGPoint, size: CGSize, lean: CGFloat, radius: CGFloat) -> Path {
        let top = centre.y - size.height / 2
        let bottom = centre.y + size.height / 2
        let o = lean * size.height / 2
        let tl = CGPoint(x: centre.x - size.width / 2 + o, y: top)
        let tr = CGPoint(x: centre.x + size.width / 2 + o, y: top)
        let br = CGPoint(x: centre.x + size.width / 2 - o, y: bottom)
        let bl = CGPoint(x: centre.x - size.width / 2 - o, y: bottom)
        let r = min(radius, size.width / 2, size.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: (tl.x + tr.x) / 2, y: top))
        p.addArc(tangent1End: tr, tangent2End: br, radius: r)
        p.addArc(tangent1End: br, tangent2End: bl, radius: r)
        p.addArc(tangent1End: bl, tangent2End: tl, radius: r)
        p.addArc(tangent1End: tl, tangent2End: tr, radius: r)
        p.closeSubpath()
        return p
    }

    /// A landed square, drawn as Home's week strip draws it (HomeWeekStrip).
    private static func landed(_ ctx: inout GraphicsContext, _ rect: CGRect, trained: Bool, pulse: CGFloat, tick: Double,
                               letter: String, colours c: Colours) {
        let wide = rect.width * pulse
        let box = CGRect(x: rect.midX - wide / 2, y: rect.minY, width: wide, height: rect.height)
        let shape = Path(roundedRect: box, cornerRadius: 10, style: .continuous)
        ctx.fill(shape, with: .color(trained ? c.trained : c.planned))
        if trained {
            guard tick > 0.001 else { return }
            let side = min(rect.width, rect.height) * 0.52
            let mark = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
            var inked = ctx
            inked.opacity = tick
            inked.stroke(HomeTick().path(in: mark), with: .color(c.tick),
                         style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        } else {
            let text = Text(letter)
                .font(HomeLook.squareLetter(rect.width * 0.3))
                .foregroundStyle(Color.white)
            ctx.draw(text, at: CGPoint(x: rect.midX, y: rect.midY - 4))
            let dot = CGRect(x: rect.midX - 2, y: rect.maxY - 6 - 4, width: 4, height: 4)
            ctx.fill(Path(ellipseIn: dot), with: .color(Color.white))
        }
    }
}
