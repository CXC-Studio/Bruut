import SwiftUI

/// The brand letters as flat polygons on a 100-tall grid, from the brand
/// kit. Holes are cut with even-odd fill.
struct BrandGlyph: Shape {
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

/// Cold-start splash, about 900 ms: the B slams in on a coral tile with
/// one heavy haptic, the tile cuts away, the name slides out from behind
/// the B, then it lifts away into Home. A tap skips it. Reduce Motion gets
/// a short fade and no haptic.
struct SplashView: View {
    var done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tileIn = false
    @State private var settled = false
    @State private var cut = false
    @State private var shown = 0
    @State private var leaving = false
    @State private var finished = false

    private let height: CGFloat = 64
    private let letters: [(BrandGlyph.Letter, Color)] = [(.r, .white), (.u, Sprint.coral), (.u, Sprint.coral), (.t, .white)]

    var body: some View {
        ZStack {
            Sprint.bg.ignoresSafeArea()
            HStack(spacing: height * 0.09) {
                ZStack {
                    RoundedRectangle(cornerRadius: height * 0.3, style: .continuous)
                        .fill(Sprint.coral)
                        .frame(width: height * 1.5, height: height * 1.5)
                        .scaleEffect(cut ? 0.4 : 1)
                        .opacity(cut ? 0 : 1)
                    glyph(.b, color: cut ? .white : .black)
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
            .offset(y: leaving ? -10 : 0)
            .opacity(leaving ? 0 : 1)
        }
        .contentShape(.rect)
        .onTapGesture { finish() }
        .accessibilityElement()
        .accessibilityLabel("Bruut")
        .task { await run() }
    }

    private func glyph(_ l: BrandGlyph.Letter, color: Color) -> some View {
        BrandGlyph(letter: l)
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: BrandGlyph.width(l) * height / 100, height: height)
    }

    private func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }

    private func run() async {
        // Screenshots: hold the full word so a still can show it.
        if ProcessInfo.processInfo.arguments.contains("-splashHold") {
            tileIn = true; settled = true; cut = true; shown = letters.count
            return
        }
        if reduceMotion {
            tileIn = true; settled = true; cut = true; shown = letters.count
            await wait(350)
            withAnimation(.easeOut(duration: 0.15)) { leaving = true }
            await wait(150)
            finish()
            return
        }
        withAnimation(.timingCurve(0.55, 0, 1, 0.45, duration: 0.16)) { tileIn = true }
        await wait(160)
        Feel.slam()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.65)) { settled = true }
        await wait(140)
        withAnimation(.easeInOut(duration: 0.18)) { cut = true }
        await wait(100)
        for i in 1...letters.count {
            withAnimation(.spring(duration: 0.3, bounce: 0)) { shown = i }
            await wait(40)
        }
        await wait(100)
        withAnimation(.easeIn(duration: 0.16)) { leaving = true }
        await wait(160)
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        done()
    }
}
