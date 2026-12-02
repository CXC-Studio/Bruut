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

/// Cold-start splash, "Scan", about 1.2 s. A still grid of Bruut's own
/// equipment icons sits at about 8% white. A white light sweeps across it
/// along the 11 degree slant and lights each icon it passes, like light on
/// chrome. The light is the loader, so it is white: coral stays on the
/// wordmark, all five letters coral like the widgets. The B slams in in
/// coral ink on a coral tile (the app icon) as the light crosses the middle
/// (one heavy haptic), the tile cuts away leaving the B coral, the name
/// slides out, then the
/// view zooms through the B's top counter into Home. A tap skips it.
/// Reduce Motion: the icons stay still, the mark fades in and Home fades
/// up, with no slam haptic.
struct SplashView: View {
    var done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var gridIn = false
    @State private var lit = false
    @State private var sweep: CGFloat = -0.3
    @State private var tileIn = false
    @State private var settled = false
    @State private var cut = false
    @State private var shown = 0
    @State private var pushed = false
    @State private var zoom = false
    @State private var zoomFade = false
    @State private var leaving = false
    @State private var finished = false

    private let height: CGFloat = 64
    private let letters: [(BrandGlyph.Letter, Color)] = [(.r, Sprint.coral), (.u, Sprint.coral), (.u, Sprint.coral), (.t, Sprint.coral)]

    var body: some View {
        ZStack {
            Sprint.bg
                .opacity(zoom ? 0 : 1)
                .ignoresSafeArea()

            ZStack {
                ScanGrid(color: .white, lineWidth: 1.6)
                    .opacity(0.085)
                ScanGrid(color: .white, lineWidth: 1.9)
                    .mask { SweepBand(x: sweep, width: 0.34, color: .black) }
                    .opacity(lit ? 0.9 : 0)
                SweepBand(x: sweep, width: 0.28, color: Color.white.opacity(0.08))
                    .opacity(lit ? 1 : 0)
                RadialGradient(colors: [.clear, Sprint.bg.opacity(0.75)], center: .center, startRadius: 140, endRadius: 560)
            }
            .ignoresSafeArea()
            .opacity(gridIn ? 1 : 0)
            .scaleEffect(pushed ? 2.2 : 1)
            .opacity(pushed ? 0 : 1)
            .allowsHitTesting(false)

            wordmark
                .scaleEffect(zoom ? 22 : 1, anchor: zoomAnchor)
                .opacity(zoomFade ? 0 : 1)
        }
        .opacity(leaving ? 0 : 1)
        .contentShape(.rect)
        .onTapGesture { finish() }
        .accessibilityElement()
        .accessibilityLabel("Bruut")
        .task { await run() }
    }

    private var wordmark: some View {
        HStack(spacing: height * 0.09) {
            ZStack {
                RoundedRectangle(cornerRadius: height * 0.3, style: .continuous)
                    .fill(Sprint.coral)
                    .frame(width: height * 1.5, height: height * 1.5)
                    .scaleEffect(cut ? 0.4 : 1)
                    .opacity(cut ? 0 : 1)
                // Coral never sits on coral: on the tile the B takes the
                // tile's ink, then turns coral as the tile cuts away.
                glyph(.b, color: cut ? Sprint.coral : Sprint.coralInk)
            }
            .frame(width: BrandGlyph.width(.b) * height / 100, height: height)
            .scaleEffect(tileIn ? (settled ? 1 : 0.96) : 1.18)
            .opacity(tileIn ? 1 : 0)
            .zIndex(1)

            ForEach(Array(letters.enumerated()), id: \.offset) { i, l in
                let on = i < shown
                glyph(l.0, color: l.1)
                    .frame(width: on ? BrandGlyph.width(l.0) * height / 100 : 0, height: height, alignment: .leading)
                    .offset(x: on ? 0 : -height * 0.6)
                    .opacity(on ? 1 : 0)
            }
        }
        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.194, d: 1, tx: height * 0.097, ty: 0))
    }

    /// The centre of the B's top counter, in the slanted wordmark's frame
    /// once every letter is out: the zoom goes through that hole.
    private var zoomAnchor: UnitPoint {
        let unit = height / 100
        let total = (BrandGlyph.width(.b) + letters.map { BrandGlyph.width($0.0) }.reduce(0, +)) * unit
            + CGFloat(letters.count) * height * 0.09
        let x = 29 * unit - 0.194 * 30 * unit + height * 0.097
        return UnitPoint(x: x / total, y: 0.3)
    }

    private func glyph(_ l: BrandGlyph.Letter, color: Color) -> some View {
        BrandGlyph(letter: l)
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: BrandGlyph.width(l) * height / 100, height: height)
    }

    private func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }

    private func run() async {
        // Screenshots: hold the light mid-sweep with the full word.
        if ProcessInfo.processInfo.arguments.contains("-splashHold") {
            gridIn = true; lit = true; sweep = 0.5
            tileIn = true; settled = true; cut = true; shown = letters.count
            return
        }
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.25)) {
                gridIn = true
                tileIn = true; settled = true; cut = true; shown = letters.count
            }
            await wait(550)
            withAnimation(.easeOut(duration: 0.2)) { leaving = true }
            await wait(200)
            finish()
            return
        }
        // 0 ms: the grid fades up and the light starts across it.
        withAnimation(.linear(duration: 0.25)) { gridIn = true }
        lit = true
        await wait(40)
        withAnimation(.timingCurve(0.3, 0.1, 0.7, 0.9, duration: 0.66)) { sweep = 1.3 }
        // 170 ms: the tile drops in; 330 ms: it lands as the light crosses the middle.
        await wait(130)
        withAnimation(.timingCurve(0.55, 0, 1, 0.45, duration: 0.16)) { tileIn = true }
        await wait(160)
        Feel.slam()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.65)) { settled = true }
        // 470 ms: the tile cuts away and the B turns white.
        await wait(140)
        withAnimation(.easeInOut(duration: 0.18)) { cut = true }
        // 580 ms: the name slides out from behind the B.
        await wait(110)
        for i in 1...letters.count {
            withAnimation(.spring(duration: 0.3, bounce: 0)) { shown = i }
            if i == 2 { withAnimation(.easeOut(duration: 0.12)) { lit = false } }
            await wait(40)
        }
        // 860 ms: the grid pushes past; 880 ms: the zoom through the B.
        await wait(120)
        withAnimation(.timingCurve(0.5, 0, 0.9, 0.4, duration: 0.36)) { pushed = true }
        await wait(20)
        withAnimation(.timingCurve(0.6, 0, 0.9, 0.5, duration: 0.34)) { zoom = true }
        withAnimation(.easeIn(duration: 0.2).delay(0.14)) { zoomFade = true }
        await wait(340)
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        done()
    }
}

/// The splash's still field: Bruut's equipment icons on a lattice whose
/// rows lean 11 degrees like the letters, the icons upright.
private struct ScanGrid: View {
    var color: Color
    /// Stroke width on the 24-point icon grid.
    var lineWidth: CGFloat

    var body: some View {
        let all = EquipmentGlyph.Kind.allCases
        // Mixed so like icons don't sit together (8 and 19 share no factor).
        let kinds = all.indices.map { all[($0 * 8) % all.count] }
        Canvas { ctx, size in
            let gap: CGFloat = 58, side: CGFloat = 20
            let slant = tan(11 * CGFloat.pi / 180)
            let rows = Int((size.height / gap).rounded(.up)) + 1
            let cols = Int(((size.width + size.height * slant) / gap).rounded(.up)) + 2
            let style = StrokeStyle(lineWidth: side / 24 * lineWidth, lineCap: .round, lineJoin: .round)
            let n = kinds.count
            for r in 0..<rows {
                for c in -1..<cols {
                    let y = 18 + CGFloat(r) * gap
                    let x = 10 + CGFloat(c) * gap + CGFloat(r % 2) * gap / 2 - y * slant
                    let kind = kinds[(((c * 5 + (r % 6) * 7 + 1) % n) + n) % n]
                    let rect = CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side)
                    ctx.stroke(EquipmentGlyph(kind: kind).path(in: rect), with: .color(color), style: style)
                }
            }
        }
    }
}

/// A soft vertical band of light leaning with the slant. `x` runs from
/// off the left edge (below 0) to off the right edge (above 1).
private struct SweepBand: View {
    var x: CGFloat
    /// Band width as a share of the screen width.
    var width: CGFloat
    var color: Color

    var body: some View {
        GeometryReader { g in
            LinearGradient(colors: [.clear, color, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: g.size.width * width, height: g.size.height * 1.4)
                .rotationEffect(.degrees(11))
                .position(x: g.size.width * x, y: g.size.height / 2)
        }
    }
}
