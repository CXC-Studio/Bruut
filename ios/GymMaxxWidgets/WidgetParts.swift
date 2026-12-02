import SwiftUI
import WidgetKit

// The pieces every Bruut widget and the Live Activity are built from: the
// BRUUT mark and header, the near-black card, full-bleed state bands that
// stay readable on a tinted or clear Home Screen, and the bold pictograms.
// Sizes are the mockups' (lib.cjs, home.cjs, live.cjs), in points.

typealias WS = WidgetStyle

// MARK: - Mark and header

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

    /// One letter: its width and its outlines, as x, y pairs.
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

/// The wordmark at a height, white unless told otherwise.
struct MarkView: View {
    var height: CGFloat
    var color: Color = .white

    var body: some View {
        BruutMark()
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: height * BruutMark.aspect, height: height)
            .accessibilityLabel("Bruut")
    }
}

/// A header's size: medium and large widgets, small widgets, the Live
/// Activity banner.
enum HeaderSize { case medium, small, live }

/// The header every card shares: BRUUT left, a caps tag (and anything
/// else) right, an optional hairline under it.
struct CardHeader<Trailing: View>: View {
    var size: HeaderSize = .medium
    var line = true
    @ViewBuilder var trailing: Trailing

    private var height: CGFloat {
        switch size {
        case .medium: WS.header
        case .small: WS.headerSmall
        case .live: WS.headerLive
        }
    }

    private var mark: CGFloat {
        switch size {
        case .medium: WS.mark
        case .small: WS.markSmall
        case .live: WS.markLive
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            MarkView(height: mark)
            Spacer(minLength: 6)
            trailing
        }
        .padding(.horizontal, size == .small ? WS.gutterSmall : WS.gutter)
        .frame(height: height)
        .overlay(alignment: .bottom) {
            if line { WS.hairline.frame(height: 0.5) }
        }
    }
}

/// The header's tag: "PUSH", "RECORD", "WEEK 49".
struct TagText: View {
    let text: String
    var size: CGFloat = 16
    var color: Color = .white

    var body: some View {
        Text(text.uppercased())
            .font(WS.display(size, .heavy))
            .tracking(size * 0.03)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// Tiny spaced capitals.
struct LabelText: View {
    let text: String
    var size: CGFloat = 10.5
    var color: Color = WS.muted

    init(_ text: String, size: CGFloat = 10.5, color: Color = WS.muted) {
        self.text = text
        self.size = size
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(WS.label(size))
            .tracking(WS.labelTracking(size))
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// Display type: titles and hero numbers.
struct DisplayText: View {
    let text: String
    var size: CGFloat
    var weight: Font.Weight = .black
    var color: Color = .white

    init(_ text: String, size: CGFloat, weight: Font.Weight = .black, color: Color = .white) {
        self.text = text
        self.size = size
        self.weight = weight
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(WS.display(size, weight))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

// MARK: - Card

/// The near-black card with a faint warm falloff from the top left and a
/// darker bottom right: depth without glow.
struct CardBackground: View {
    var body: some View {
        ZStack {
            WS.card
            RadialGradient(colors: [Color(red: 0.47, green: 0.42, blue: 0.36).opacity(0.30),
                                    Color(red: 0.24, green: 0.20, blue: 0.18).opacity(0.10), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 300)
            RadialGradient(colors: [Color.black.opacity(0.55), .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 260)
        }
    }
}

// MARK: - Bands

/// A state band's fill. In full colour it's the state's colour; on a tinted
/// or clear Home Screen, where colour can't carry state, it's a light
/// accented step so the band still reads and its ink stays visible.
struct BandFill: View {
    @Environment(\.widgetRenderingMode) private var mode
    let color: Color

    var body: some View {
        if mode == .fullColor {
            color
        } else {
            Color.white.opacity(0.16).widgetAccentable()
        }
    }
}

/// Ink on a band: the state's ink in full colour, white otherwise.
struct BandInk {
    let fullColor: Bool
    func callAsFunction(_ ink: Color) -> Color { fullColor ? ink : .white }
}

/// Diagonal hatching: Back off, heavier than Hold without red or coral.
struct Hatching: View {
    var color: Color

    var body: some View {
        GeometryReader { g in
            Path { p in
                let h = g.size.height
                let run = h * 0.67
                var x: CGFloat = -run
                while x < g.size.width + run {
                    p.move(to: CGPoint(x: x, y: h))
                    p.addLine(to: CGPoint(x: x + 11, y: h))
                    p.addLine(to: CGPoint(x: x + 11 + run, y: 0))
                    p.addLine(to: CGPoint(x: x + run, y: 0))
                    p.closeSubpath()
                    x += 24
                }
            }
            .fill(color)
        }
        .allowsHitTesting(false)
    }
}

/// Two big chevrons behind the streak.
struct Chevrons: View {
    var color: Color

    var body: some View {
        Path { p in
            for x0 in [CGFloat(0), 50] {
                p.move(to: CGPoint(x: x0, y: 0))
                p.addLine(to: CGPoint(x: x0 + 34, y: 0))
                p.addLine(to: CGPoint(x: x0 + 76, y: 75))
                p.addLine(to: CGPoint(x: x0 + 34, y: 150))
                p.addLine(to: CGPoint(x: x0, y: 150))
                p.addLine(to: CGPoint(x: x0 + 42, y: 75))
                p.closeSubpath()
            }
        }
        .fill(color)
        .frame(width: 126, height: 150)
        .allowsHitTesting(false)
    }
}

/// The faint plate rings behind a record band.
struct PlateRings: View {
    var diameter: CGFloat
    var color: Color

    var body: some View {
        ZStack {
            Circle().stroke(color, lineWidth: diameter * 1.6 / 24)
            Circle().stroke(color, lineWidth: diameter * 0.7 / 24).frame(width: diameter * 14.8 / 22)
            Circle().stroke(color, lineWidth: diameter * 1.4 / 24).frame(width: diameter * 5.2 / 22)
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
    }
}

// MARK: - Pictograms

/// The record plate: an outer ring and an inner ring round the hub.
struct PlateGlyph: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        ZStack {
            Circle().strokeBorder(color, lineWidth: size * 3.4 / 24).frame(width: size * 22 / 24, height: size * 22 / 24)
            Circle().strokeBorder(color, lineWidth: size * 4 / 24).frame(width: size * 12.8 / 24, height: size * 12.8 / 24)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A heavy check.
struct CheckGlyph: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: size * 0.78, weight: .black))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The readiness gauge: an arc and a needle, left for Back off, up for
/// Hold, right for Ready.
struct GaugeGlyph: View {
    var size: CGFloat
    var color: Color
    var band: ReadinessBand

    private var angle: Double {
        switch band {
        case .backOff: -47
        case .hold: 0
        case .ready: 47
        }
    }

    var body: some View {
        let k = size / 24
        ZStack {
            Circle()
                .trim(from: 0.5, to: 1)
                .stroke(color, style: StrokeStyle(lineWidth: 3.4 * k))
                .frame(width: 17 * k, height: 17 * k)
                .position(x: 12 * k, y: 17 * k)
            Capsule()
                .fill(color)
                .frame(width: 3 * k, height: 8.6 * k)
                .rotationEffect(.degrees(angle), anchor: .bottom)
                .position(x: 12 * k, y: 17 * k - 4.3 * k)
            Circle()
                .fill(color)
                .frame(width: 5.2 * k, height: 5.2 * k)
                .position(x: 12 * k, y: 17 * k)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Three stepped-down bars: the deload week.
struct DeloadGlyph: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        let k = size / 24
        HStack(alignment: .bottom, spacing: 2.5 * k) {
            Rectangle().fill(color).frame(width: 5 * k, height: 16 * k)
            Rectangle().fill(color).frame(width: 5 * k, height: 11.5 * k)
            Rectangle().fill(color).frame(width: 5 * k, height: 7 * k)
        }
        .frame(width: size, height: size, alignment: .bottom)
        .padding(.bottom, 4 * k)
        .accessibilityHidden(true)
    }
}

/// A system symbol as a bold pictogram.
struct SymbolGlyph: View {
    var name: String
    var size: CGFloat
    var color: Color

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size * 0.82, weight: .heavy))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A lift's pictogram in a small dark tile, so it reads as one token.
struct LiftTile: View {
    var symbol: String
    var size: CGFloat = 30
    var fill: Color = Color.white.opacity(0.08)
    var color: Color = .white

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(fill, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Dots

/// One dot per set of the whole workout: green done, grey to go, gold for
/// the dot at `gold`. Shrinks to fit `width`.
struct SetDots: View {
    var done: Int
    var total: Int
    var size: CGFloat = 6
    var gap: CGFloat = 3
    var width: CGFloat = 230
    var gold: Int? = nil

    var body: some View {
        let count = min(max(total, 0), 60)
        let step = count > 0 ? min(size + gap, width / CGFloat(count)) : size + gap
        let dot = max(2, step * size / (size + gap))
        HStack(spacing: step - dot) {
            ForEach(0..<count, id: \.self) { i in
                Circle()
                    .fill(i == gold ? WS.gold : i < done ? WS.green : WS.track)
                    .frame(width: dot, height: dot)
            }
        }
        .accessibilityHidden(true)
    }
}

/// One lift's own dots: ticked filled, the one to log outlined, the rest grey.
struct LiftDots: View {
    var done: Int
    var of: Int
    var size: CGFloat = 9

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<min(max(of, 0), 12), id: \.self) { i in
                if i < done {
                    Circle().fill(Color.white).frame(width: size, height: size)
                } else if i == done {
                    Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: size, height: size)
                } else {
                    Circle().fill(Color.white.opacity(0.18)).frame(width: size, height: size)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
