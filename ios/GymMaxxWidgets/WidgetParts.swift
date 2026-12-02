import SwiftUI
import WidgetKit

// The pieces every Bruut widget and the Live Activity are built from, on
// the round-2 grid (widget-research.md, lib2.cjs): the coral BRUUT
// wordmark and the 48 pt header, the coral icon mark where the name can't
// fit, the near-black card, full-bleed state bands with a second signal
// for the colourless modes, the solid glyph set, the workout track and the
// plates. Sizes are the spec's, in points.

typealias WS = WidgetStyle

// MARK: - Modes

/// How the surface draws colour: full colour, accented (tinted or clear
/// Home Screen: everything white, opacity kept), or vibrant (Lock Screen,
/// StandBy at night: brightness only).
enum InkMode {
    case full, accented, vibrant

    init(_ mode: WidgetRenderingMode) {
        if mode == .fullColor {
            self = .full
        } else if mode == .accented {
            self = .accented
        } else {
            self = .vibrant
        }
    }

    var isFull: Bool { self == .full }

    /// A state colour or its ink, as this mode can show it.
    func color(_ c: Color) -> Color { isFull ? c : .white }
    /// A secondary grey: opaque on the Lock Screen, as the HIG asks.
    var grey: Color { self == .vibrant ? WS.vibrantGrey : WS.muted }
}

// MARK: - Marks

/// The BRUUT wordmark: Splash.swift's letter shapes, slanted 11 degrees.
/// 100 units tall; draw it with an even-odd fill.
nonisolated struct BruutMark: Shape {
    /// Width over height.
    static let aspect: CGFloat = 349.4 / 100

    func path(in rect: CGRect) -> Path {
        let k = rect.height / 100
        let slant: CGFloat = 0.19438   // tan 11°
        var path = Path()
        var x: CGFloat = 0
        for letter in ["b", "r", "u", "u", "t"] {
            let (width, polys) = Self.glyph(letter)
            for poly in polys {
                var first = true
                for i in stride(from: 0, to: poly.count - 1, by: 2) {
                    let px = poly[i], py = poly[i + 1]
                    let point = CGPoint(x: rect.minX + (px + x + 19.4 - slant * py) * k, y: rect.minY + py * k)
                    if first { path.move(to: point); first = false } else { path.addLine(to: point) }
                }
                path.closeSubpath()
            }
            x += width + 9
        }
        return path
    }

    private static func glyph(_ letter: String) -> (CGFloat, [[CGFloat]]) {
        switch letter {
        case "b":
            return (58, [[0, 0, 46, 0, 58, 12, 58, 38, 52, 50, 58, 62, 58, 88, 46, 100, 0, 100],
                         [22, 20, 36, 20, 36, 40, 22, 40], [22, 60, 36, 60, 36, 80, 22, 80]])
        case "r":
            return (60, [[0, 0, 46, 0, 58, 12, 58, 44, 50, 54, 60, 100, 38, 100, 30, 62, 22, 62, 22, 100, 0, 100],
                         [22, 20, 36, 20, 36, 42, 22, 42]])
        case "u":
            return (58, [[0, 0, 22, 0, 22, 80, 36, 80, 36, 0, 58, 0, 58, 88, 46, 100, 12, 100, 0, 88]])
        default:
            return (60, [[0, 0, 60, 0, 60, 20, 41, 20, 41, 100, 19, 100, 19, 20, 0, 20]])
        }
    }
}

/// The app icon's mark: three slanted plates and the B (plates B). Used
/// alone, never with letters beside it, where the name can't fit: the
/// Dynamic Island and the Lock Screen.
nonisolated struct IconMark: Shape {
    static let aspect: CGFloat = 798.7 / 484.7

    func path(in rect: CGRect) -> Path {
        let k = rect.height / 484.7
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x - 96.8) * k, y: rect.minY + (y - 258) * k)
        }
        var p = Path()
        p.move(to: P(409.16, 268.46))
        p.addQuadCurve(to: P(421.86, 258), control: P(411.2, 258))
        p.addLine(to: P(492.63, 258))
        p.addQuadCurve(to: P(501.26, 268.46), control: P(503.29, 258))
        p.addLine(to: P(411.11, 732.26))
        p.addQuadCurve(to: P(398.41, 742.72), control: P(409.07, 742.72))
        p.addLine(to: P(327.64, 742.72))
        p.addQuadCurve(to: P(319.01, 732.26), control: P(316.97, 742.72))
        p.closeSubpath()
        p.move(to: P(278.09, 319.36))
        p.addQuadCurve(to: P(290.79, 308.89), control: P(280.12, 308.89))
        p.addLine(to: P(351.86, 308.89))
        p.addQuadCurve(to: P(360.49, 319.36), control: P(362.52, 308.89))
        p.addLine(to: P(290.12, 681.36))
        p.addQuadCurve(to: P(277.43, 691.83), control: P(288.09, 691.83))
        p.addLine(to: P(216.35, 691.83))
        p.addQuadCurve(to: P(207.72, 681.36), control: P(205.69, 691.83))
        p.closeSubpath()
        p.move(to: P(149.43, 370.26))
        p.addQuadCurve(to: P(162.13, 359.79), control: P(151.47, 359.79))
        p.addLine(to: P(220.79, 359.79))
        p.addQuadCurve(to: P(229.41, 370.26), control: P(231.45, 359.79))
        p.addLine(to: P(178.84, 630.46))
        p.addQuadCurve(to: P(166.14, 640.93), control: P(176.8, 640.93))
        p.addLine(to: P(107.48, 640.93))
        p.addQuadCurve(to: P(98.86, 630.46), control: P(96.82, 640.93))
        p.closeSubpath()
        p.move(to: P(540.41, 266.56))
        p.addQuadCurve(to: P(550.8, 258), control: P(542.07, 258))
        p.addLine(to: P(803.83, 258))
        p.addQuadCurve(to: P(813.34, 262.48), control: P(809.64, 258))
        p.addLine(to: P(891.84, 357.72))
        p.addQuadCurve(to: P(894.43, 367.92), control: P(895.54, 362.21))
        p.addLine(to: P(882.61, 428.73))
        p.addQuadCurve(to: P(876.75, 437.79), control: P(881.5, 434.44))
        p.addLine(to: P(809.88, 484.89))
        p.addQuadCurve(to: P(809, 492.58), control: P(805.12, 488.24))
        p.addLine(to: P(855.39, 544.5))
        p.addQuadCurve(to: P(858.16, 554.54), control: P(859.27, 548.83))
        p.addLine(to: P(840.02, 647.82))
        p.addQuadCurve(to: P(834.65, 657.49), control: P(838.91, 653.53))
        p.addLine(to: P(746.83, 738.77))
        p.addQuadCurve(to: P(736.75, 742.72), control: P(742.57, 742.72))
        p.addLine(to: P(456.58, 742.72))
        p.addQuadCurve(to: P(449.52, 734.16), control: P(447.85, 742.72))
        p.addLine(to: P(471.72, 619.93))
        p.addQuadCurve(to: P(482.11, 611.36), control: P(473.39, 611.36))
        p.addLine(to: P(697.33, 611.36))
        p.addQuadCurve(to: P(714.65, 597.09), control: P(711.87, 611.36))
        p.addLine(to: P(722.48, 556.81))
        p.addQuadCurve(to: P(710.71, 542.53), control: P(725.25, 542.53))
        p.addLine(to: P(495.49, 542.53))
        p.addQuadCurve(to: P(488.43, 533.97), control: P(486.76, 542.53))
        p.addLine(to: P(506.77, 439.61))
        p.addQuadCurve(to: P(517.16, 431.04), control: P(508.44, 431.04))
        p.addLine(to: P(727.05, 431.04))
        p.addQuadCurve(to: P(744.36, 416.77), control: P(741.59, 431.04))
        p.addLine(to: P(751.06, 382.3))
        p.addQuadCurve(to: P(739.3, 368.03), control: P(753.84, 368.03))
        p.addLine(to: P(529.41, 368.03))
        p.addQuadCurve(to: P(522.35, 359.46), control: P(520.68, 368.03))
        p.closeSubpath()
        return p
    }
}

/// The coral wordmark at a cap height. Accented screens draw it white
/// (accentable), the Lock Screen and StandBy at night in an opaque grey;
/// `ink` puts it in one colour where coral can't be used.
struct MarkView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    var height: CGFloat = WS.mark
    var ink: Color? = nil

    var body: some View {
        let mode = InkMode(renderingMode)
        let color = ink ?? (mode == .full ? WS.coral : mode == .accented ? Color.white : WS.vibrantGrey)
        BruutMark()
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: height * BruutMark.aspect, height: height)
            .widgetAccentable()
            .accessibilityLabel("Bruut")
    }
}

/// The coral icon mark alone.
struct IconMarkView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    var height: CGFloat = WS.iconMark
    var ink: Color? = nil

    var body: some View {
        let mode = InkMode(renderingMode)
        IconMark()
            .fill(ink ?? (mode == .full ? WS.coral : Color.white))
            .frame(width: height * IconMark.aspect, height: height)
            .widgetAccentable()
            .accessibilityLabel("Bruut")
    }
}

// MARK: - Header

/// A header's size: Home widgets (every size the same, 48 pt) or the Live
/// Activity banner (36 pt). `.small` is the Home size, kept for callers.
enum HeaderSize { case medium, small, live }

/// The header every card shares: the coral BRUUT mark left, a caps tag
/// (and anything else) right, a hairline under it when the body is black.
/// It always sits on the black strip, never on a band.
struct CardHeader<Trailing: View>: View {
    var size: HeaderSize = .medium
    var line = true
    @ViewBuilder var trailing: Trailing

    var body: some View {
        let live = size == .live
        HStack(spacing: 8) {
            MarkView(height: live ? WS.markLive : WS.mark)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, live ? WS.marginLive : WS.margin)
        .frame(height: live ? WS.headerLive : WS.header)
        .overlay(alignment: .bottom) {
            if line { WS.hairline.frame(height: 0.5) }
        }
    }
}

/// The header's tag: display caps at the mark's cap height.
struct TagText: View {
    let text: String
    var size: CGFloat = WS.tag
    var color: Color = .white

    var body: some View {
        Text(text.uppercased())
            .font(WS.display(size, .heavy))
            .tracking(size * 0.02)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// Labels: 11 pt semibold caps, +6%.
struct LabelText: View {
    let text: String
    var color: Color = WS.muted

    init(_ text: String, color: Color = WS.muted) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(WS.label())
            .tracking(WS.labelTracking())
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// Display type: titles and hero numbers, on the seven steps.
struct DisplayText: View {
    let text: String
    var size: CGFloat
    var weight: Font.Weight? = nil
    var color: Color = .white

    init(_ text: String, size: CGFloat, weight: Font.Weight? = nil, color: Color = .white) {
        self.text = text
        self.size = size
        self.weight = weight
        self.color = color
    }

    var body: some View {
        let base = Text(text.uppercased())
            .font(WS.display(size, weight))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText())
        if size >= WS.d44 {
            // Heroes sit on a 0.8 line height, as the spec draws them: caps
            // and figures have no descenders, so the box hugs the glyphs.
            base.fixedSize(horizontal: false, vertical: true).frame(height: size * 0.8)
        } else {
            base
        }
    }
}

/// Text: 15 or 13, one line, names truncate at the tail.
struct BodyText: View {
    let text: String
    var size: CGFloat = WS.t13
    var weight: Font.Weight = .medium
    var color: Color = WS.muted

    init(_ text: String, size: CGFloat = WS.t13, weight: Font.Weight = .medium, color: Color = WS.muted) {
        self.text = text
        self.size = size
        self.weight = weight
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(WS.text(size, weight))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .truncationMode(.tail)
    }
}

// MARK: - Card

/// The near-black card with a faint warm falloff from the top left: depth
/// without glow. It's the container background, so iOS can swap it.
struct CardBackground: View {
    var body: some View {
        ZStack {
            WS.card
            RadialGradient(colors: [Color(red: 0.478, green: 0.424, blue: 0.369).opacity(0.22), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 320)
        }
    }
}

// MARK: - Bands

/// A state band's fill. Full colour: the state's colour. Tinted or clear
/// Home Screen and the Lock Screen: a 16% white field (the band's word and
/// glyph are its second signal). Always-On, where `outlined`: a 2 pt
/// keyline in the state colour, so a dimmed band never glows.
struct BandFill: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.isLuminanceReduced) private var dimmed
    let color: Color
    var outlined = false
    var radius: CGFloat = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if dimmed && outlined {
            shape.strokeBorder(color, lineWidth: 2)
        } else if renderingMode == .fullColor {
            shape.fill(color)
        } else {
            shape.fill(WS.ghost).widgetAccentable()
        }
    }
}

/// Ink on a band: the state's ink in full colour, white otherwise; on an
/// Always-On outlined band, the state colour itself.
struct BandInk {
    let fullColor: Bool
    var dimmedColor: Color? = nil
    func callAsFunction(_ ink: Color) -> Color {
        if let dimmedColor { return dimmedColor }
        return fullColor ? ink : .white
    }
}

/// Diagonal hatching at −56°: Back off, heavier than Hold without red.
struct Hatching: View {
    var color: Color

    var body: some View {
        GeometryReader { g in
            Path { p in
                let h = g.size.height
                let run = h * 0.6745   // tan 34°: a −56° stripe
                var x: CGFloat = -run
                while x < g.size.width + run {
                    p.move(to: CGPoint(x: x, y: h))
                    p.addLine(to: CGPoint(x: x + 9.6, y: h))
                    p.addLine(to: CGPoint(x: x + 9.6 + run, y: 0))
                    p.addLine(to: CGPoint(x: x + run, y: 0))
                    p.closeSubpath()
                    x += 22.9
                }
            }
            .fill(color)
        }
        .allowsHitTesting(false)
    }
}

/// The plate rings behind a record band, 10% ink.
struct PlateRings: View {
    var diameter: CGFloat
    var color: Color

    var body: some View {
        let k = diameter / 24
        ZStack {
            Circle().stroke(color, lineWidth: 1.7 * k).frame(width: 22 * k, height: 22 * k)
            Circle().stroke(color, lineWidth: 0.8 * k).frame(width: 14.4 * k, height: 14.4 * k)
            Circle().stroke(color, lineWidth: 1.5 * k).frame(width: 5.2 * k, height: 5.2 * k)
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
    }
}

// MARK: - Glyphs

/// One glyph of the solid set on a 24 pt grid. Rectilinear glyphs lean 11°
/// like the type; round ones stay upright.
nonisolated struct GlyphShape: Shape {
    let name: String

    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        var p = Path()
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
            p.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h), cornerSize: CGSize(width: r, height: r))
        }
        func poly(_ xy: [CGFloat]) {
            guard xy.count >= 4 else { return }
            p.move(to: CGPoint(x: xy[0], y: xy[1]))
            for i in stride(from: 2, to: xy.count - 1, by: 2) { p.addLine(to: CGPoint(x: xy[i], y: xy[i + 1])) }
            p.closeSubpath()
        }
        var leans = true
        switch name {
        case "barbell":
            box(8, 10.3, 8, 3.4, 0.5); box(0.8, 3, 4.4, 18, 1); box(5.6, 6.2, 3, 11.6, 0.8)
            box(18.8, 3, 4.4, 18, 1); box(15.4, 6.2, 3, 11.6, 0.8)
        case "dumbbell":
            box(7, 10.2, 10, 3.6, 0.5)
            poly([1, 7.6, 3.4, 4.8, 7.8, 4.8, 7.8, 19.2, 3.4, 19.2, 1, 16.4])
            poly([23, 7.6, 20.6, 4.8, 16.2, 4.8, 16.2, 19.2, 20.6, 19.2, 23, 16.4])
        case "stack":
            box(3, 3, 11, 4, 0.7); box(3, 8.6, 11, 4, 0.7); box(3, 14.2, 11, 4, 0.7); box(3, 19.8, 11, 2.4, 0.6)
            box(17, 1.5, 3, 21, 0.6)
        case "check":
            poly([2.6, 12.6, 5.7, 9.5, 9.7, 13.5, 18.3, 4.9, 21.4, 8, 9.7, 19.7])
        case "chev":
            poly([2, 2, 8, 2, 15, 12, 8, 22, 2, 22, 9, 12]); poly([11, 2, 17, 2, 24, 12, 17, 22, 11, 22, 18, 12])
        case "flag":
            box(3, 1.5, 2.8, 21, 0.6)
            for (x, y) in [(6.8, 2.6), (15.6, 2.6), (11.2, 7.0), (6.8, 11.4), (15.6, 11.4)] { box(x, y, 4.4, 4.4, 0) }
        case "body":
            leans = false
            p.addEllipse(in: CGRect(x: 8.8, y: 1.2, width: 6.4, height: 6.4))
            poly([6.2, 9.2, 17.8, 9.2, 16.2, 16.2, 14.4, 16.2, 13.6, 22.5, 10.4, 22.5, 9.6, 16.2, 7.8, 16.2])
        case "bolt":
            leans = false
            poly([14.2, 1, 4, 13.6, 10.6, 13.6, 9.2, 23, 20, 10.2, 13.2, 10.2])
        case "play":
            leans = false
            poly([6, 3.2, 20.6, 12, 6, 20.8])
        default:
            leans = false
        }
        var t = CGAffineTransform.identity
        if leans {
            // skewX(−11°) about the centre, as the mark leans.
            t = CGAffineTransform(a: 1, b: 0, c: -0.19438, d: 1, tx: 0.19438 * 12, ty: 0)
        }
        t = t.concatenating(CGAffineTransform(scaleX: k, y: k))
            .concatenating(CGAffineTransform(translationX: rect.minX + (rect.width - 24 * k) / 2,
                                             y: rect.minY + (rect.height - 24 * k) / 2))
        return p.applying(t)
    }
}

/// A glyph from the set by name: barbell, dumbbell, stack, body, plate,
/// check, moon, lighter, gauge0/1/2, drop, chev, bolt, play, flag, q, clock.
struct Glyph: View {
    let name: String
    var size: CGFloat = 24
    var color: Color = .white

    init(_ name: String, size: CGFloat = 24, color: Color = .white) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        Group {
            switch name {
            case "plate": PlateGlyph(size: size, color: color)
            case "lighter": LighterGlyph(size: size, color: color)
            case "gauge0": GaugeGlyph(size: size, color: color, band: .backOff)
            case "gauge1": GaugeGlyph(size: size, color: color, band: .hold)
            case "gauge2": GaugeGlyph(size: size, color: color, band: .ready)
            case "moon", "drop", "q", "clock":
                Image(systemName: Self.symbols[name] ?? "circle.fill")
                    .font(.system(size: size * 0.8, weight: .black))
                    .foregroundStyle(color)
                    .frame(width: size, height: size)
            default:
                GlyphShape(name: name).fill(color).frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }

    private static let symbols = ["moon": "moon.fill", "drop": "drop.fill", "q": "questionmark", "clock": "clock.fill"]
}

/// The record plate: an outer ring and an inner ring round the hub.
struct PlateGlyph: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        let k = size / 24
        ZStack {
            Circle().strokeBorder(color, lineWidth: 3.8 * k).frame(width: 22.4 * k, height: 22.4 * k)
            Circle().strokeBorder(color, lineWidth: 3.3 * k).frame(width: 11.8 * k, height: 11.8 * k)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Deload: a plate with a bar through it, the weight taken off.
struct LighterGlyph: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        let k = size / 24
        ZStack {
            Circle().fill(color).frame(width: 22.4 * k, height: 22.4 * k)
            Rectangle().fill(Color.black).frame(width: 11.6 * k, height: 3.4 * k).blendMode(.destinationOut)
        }
        .compositingGroup()
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The readiness gauge: a solid arc and a needle, left for Back off, up for
/// Hold, right for Ready.
struct GaugeGlyph: View {
    var size: CGFloat
    var color: Color
    var band: ReadinessBand

    private var angle: Double {
        switch band {
        case .backOff: -49
        case .hold: 0
        case .ready: 49
        }
    }

    var body: some View {
        let k = size / 24
        ZStack {
            Circle()
                .trim(from: 0.5, to: 1)
                .stroke(color, style: StrokeStyle(lineWidth: 4.2 * k))
                .frame(width: 15.8 * k, height: 15.8 * k)
                .position(x: 12 * k, y: 18 * k)
            Capsule()
                .fill(color)
                .frame(width: 2 * k, height: 9 * k)
                .rotationEffect(.degrees(angle), anchor: .bottom)
                .position(x: 12 * k, y: 18 * k - 4.5 * k)
            Circle()
                .fill(color)
                .frame(width: 5.2 * k, height: 5.2 * k)
                .position(x: 12 * k, y: 18 * k)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Track and dots

/// The workout track: one segment per working set, grouped by lift. Done
/// green, a record gold, the set to log white, to go grey. Colourless
/// modes: done white, the set to log outlined, to go grey.
struct TrackView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let track: String
    var height: CGFloat = 4

    var body: some View {
        let full = renderingMode == .fullColor
        let groups = WorkoutTrack.parse(track)
        let total = max(1, groups.reduce(0) { $0 + $1.count })
        GeometryReader { g in
            let gaps = CGFloat(max(0, groups.count - 1)) * 6 + CGFloat(max(0, total - groups.count)) * 2
            let seg = max(1, (g.size.width - gaps) / CGFloat(total))
            HStack(spacing: 6) {
                ForEach(groups.indices, id: \.self) { gi in
                    HStack(spacing: 2) {
                        ForEach(groups[gi].indices, id: \.self) { i in
                            segment(groups[gi][i], full: full).frame(width: seg, height: height)
                        }
                    }
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func segment(_ mark: WorkoutTrack.Mark, full: Bool) -> some View {
        switch mark {
        case .done: Capsule().fill(full ? WS.green : Color.white)
        case .record: Capsule().fill(full ? WS.gold : Color.white)
        case .current:
            if full {
                Capsule().fill(Color.white)
            } else {
                Capsule().strokeBorder(Color.white, lineWidth: 1)
            }
        case .open: Capsule().fill(WS.track)
        }
    }
}

/// One lift's own dots: ticked filled, the one to log outlined, the rest grey.
struct LiftDots: View {
    var done: Int
    var of: Int
    var size: CGFloat = 8

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<min(max(of, 0), 12), id: \.self) { i in
                if i < done {
                    Circle().fill(Color.white).frame(width: size, height: size)
                } else if i == done {
                    Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: size, height: size)
                } else {
                    Circle().fill(Color.white.opacity(0.2)).frame(width: size, height: size)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Plates for one side, drawn as the icon's slanted bars: lightest outside,
/// heaviest by the sleeve, then the bar.
struct PlatesView: View {
    let plates: [Double]
    var scale: CGFloat = 1
    var color: Color = .white

    private func size(_ p: Double) -> (w: CGFloat, h: CGFloat) {
        switch p {
        case 45...: (11, 52)
        case 35..<45: (10, 46)
        case 25..<35: (9, 40)
        case 10..<25: (8, 34)
        case 5..<10: (7, 28)
        default: (6, 22)
        }
    }

    var body: some View {
        HStack(spacing: 4 * scale) {
            ForEach(Array(plates.sorted().prefix(8).enumerated()), id: \.offset) { _, p in
                let s = size(p)
                RoundedRectangle(cornerRadius: 2.5 * scale, style: .continuous)
                    .fill(color)
                    .frame(width: s.w * scale, height: s.h * scale)
                    .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.19438, d: 1, tx: 0.19438 * s.h * scale / 2, ty: 0))
            }
            Capsule().fill(color.opacity(0.4)).frame(width: 26 * scale, height: 4 * scale)
        }
        .accessibilityHidden(true)
    }
}
