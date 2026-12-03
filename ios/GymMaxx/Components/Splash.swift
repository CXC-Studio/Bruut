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
/// 11 degree slant, all five letters coral, like the widgets. The coral is
/// the brand mark, not an action: it is never a fill, so the screen's
/// coral button stays its only coral surface. On a coloured or
/// photographic surface (a sticker over a photo) pass `ink: .white`.
/// `shown` brings it in letter by letter (nil shows all five); each letter
/// rises into place with `animation`, one `Motion.stagger` after the last.
/// Its size is fixed (shapes, not type), so share images stay exact.
struct BrandWordmark: View {
    var height: CGFloat = 64
    /// The letters' colour where coral can't be used; nil is coral.
    var ink: Color? = nil
    var shown: Int? = nil
    var animation: Animation? = nil
    var reduceMotion = false

    private static let letters: [BrandGlyph.Letter] = [.b, .r, .u, .u, .t]

    var body: some View {
        let color = ink ?? Sprint.coral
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

/// The launch splash's rules as plain numbers, so the tests hold them:
/// - a cold launch shows it for at most `longest` (1.2 s), a warm return
///   (back within `warmWindow` of leaving, even if iOS ended the process
///   meanwhile) shows nothing;
/// - it shows only once onboarding is done, never under UI tests (unless a
///   screenshot holds it), and a deep link skips it (GymMaxxApp);
/// - Reduce Motion gets a plain cross-fade: no rise, no bloom, Home at full
///   size underneath;
/// - the coral bloom never passes `brightest` (18%).
nonisolated struct SplashPlan: Equatable, Sendable {
    enum Launch: Equatable, Sendable { case cold, warm }
    enum Style: Equatable, Sendable { case none, fade, full }

    let style: Style
    /// Seconds for the wordmark to resolve, letter by letter.
    let resolve: Double
    /// Seconds it holds, whole, before the hand-off.
    let hold: Double
    /// Seconds for the hand-off into Home.
    let handoff: Double
    /// The bloom's peak opacity behind the wordmark; 0 is none.
    let bloom: Double
    /// Home's scale under the splash; it grows to 1 in the hand-off.
    let homeFrom: Double

    /// Everything, start to Home.
    var total: Double { resolve + hold + handoff }

    /// The longest a splash may take.
    static let longest = 1.2
    /// The brightest the bloom may get.
    static let brightest = 0.18
    /// Back within ten minutes of leaving is a warm return.
    static let warmWindow: TimeInterval = 10 * 60

    static let skipped = SplashPlan(style: .none, resolve: 0, hold: 0, handoff: 0, bloom: 0, homeFrom: 1)

    /// The plan for this launch.
    static func plan(_ launch: Launch, reduceMotion: Bool) -> SplashPlan {
        guard launch == .cold else { return .skipped }
        if reduceMotion {
            return SplashPlan(style: .fade, resolve: 0.2, hold: 0.4, handoff: 0.25, bloom: 0, homeFrom: 1)
        }
        // The last letter starts rising 0.22 s in (four staggers) and is
        // up by 0.5 s; the bloom peaks as the hand-off starts at 0.7 s.
        return SplashPlan(style: .full, resolve: 0.5, hold: 0.2, handoff: 0.45, bloom: 0.16, homeFrom: 0.96)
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

/// When the app last went to the background, kept across launches so a
/// quick return after iOS ended the process still counts as warm.
enum SplashClock {
    static let leftKey = "splash.leftAt"

    /// Screenshots: hold the splash, whole, with the bloom at its peak.
    static let held = ProcessInfo.processInfo.arguments.contains("-splashHold")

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

/// Cold-start splash, about 1.15 s. Home is already laid out underneath;
/// the splash is a black sheet over it. The all-coral BRUUT wordmark
/// resolves letter by letter while one soft coral bloom swells behind it,
/// then the hand-off: the black sheet and the bloom fade, the wordmark
/// grows past you and goes, and Home grows the last 4% to full size, so
/// the splash lands on Home's first frame with no black between. A tap
/// skips to the hand-off. Reduce Motion: the word fades in, holds, and
/// cross-fades into Home, with no bloom and nothing moving. No haptic.
///
/// The bloom is the one glow Bruut allows (the owner, Dec 2026): it
/// swells once to at most 18% and is gone when Home is up.
struct SplashView: View {
    /// Home's scale under the splash, owned by GymMaxxApp.
    @Binding var homeScale: CGFloat
    var done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0
    @State private var swell = false
    @State private var bloom: Double = 0
    @State private var leaving = false
    @State private var finished = false

    private let height: CGFloat = 64

    var body: some View {
        ZStack {
            Sprint.bg
                .ignoresSafeArea()
                .opacity(leaving ? 0 : 1)
            SplashBloom(diameter: height * 5.6)
                .scaleEffect(x: swell ? (leaving ? 1.25 : 1) : 0.6, y: swell ? (leaving ? 0.7 : 0.56) : 0.34)
                .opacity(leaving ? 0 : bloom)
            BrandWordmark(height: height, shown: shown, animation: rise, reduceMotion: reduceMotion)
                .scaleEffect((leaving && !reduceMotion) ? 1.5 : 1)
                .opacity(leaving ? 0 : 1)
        }
        .contentShape(.rect)
        .onTapGesture { skip() }
        .accessibilityElement()
        .accessibilityLabel("Bruut")
        .task { await run() }
        .onDisappear { homeScale = 1 }
    }

    /// Each letter's rise; the wordmark staggers them by `Motion.stagger`.
    /// The splash keeps its own curves (design-system.md §6.9).
    private var rise: Animation {
        reduceMotion ? Motion.fade : .spring(duration: 0.28, bounce: 0)
    }

    private func wait(_ seconds: Double) async {
        try? await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    private func run() async {
        let plan = SplashPlan.plan(.cold, reduceMotion: reduceMotion)
        if SplashClock.held {
            shown = 5
            swell = true
            bloom = plan.bloom
            return
        }
        guard plan.style != .none else { finish(); return }
        // Covered: Home steps back a touch, ready to grow into place.
        homeScale = plan.homeFrom
        shown = 5
        if plan.bloom > 0 {
            withAnimation(.easeOut(duration: plan.resolve + plan.hold)) {
                swell = true
                bloom = plan.bloom
            }
        }
        await wait(plan.resolve + plan.hold)
        // A tap already handed off, or a deep link took the splash away.
        guard !leaving, !Task.isCancelled else { return }
        handOff(plan.handoff)
        await wait(plan.handoff)
        guard !Task.isCancelled else { return }
        finish()
    }

    /// Black, bloom and word go; Home grows into place under them.
    private func handOff(_ seconds: Double) {
        // Fast out of the gate, settling as Home arrives.
        let curve: Animation = reduceMotion ? .easeOut(duration: seconds) : .timingCurve(0.4, 0, 0.2, 1, duration: seconds)
        withAnimation(curve) {
            leaving = true
            homeScale = 1
        }
    }

    /// A tap: straight to a short hand-off.
    private func skip() {
        // Already handing off: let it land.
        guard !leaving, !finished else { return }
        handOff(0.2)
        Task {
            await wait(0.2)
            finish()
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        homeScale = 1
        done()
    }
}

/// The bloom behind the wordmark: coral in the middle at the opacity it's
/// given, fading to nothing at its edge. Never anywhere but the splash.
private struct SplashBloom: View {
    let diameter: CGFloat

    var body: some View {
        RadialGradient(gradient: Gradient(colors: [Sprint.coral, .clear]), center: .center,
                       startRadius: 0, endRadius: diameter / 2)
            .frame(width: diameter, height: diameter)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
