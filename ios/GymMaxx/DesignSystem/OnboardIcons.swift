import SwiftUI

// The onboarding icon family (design/bruut-ahead/onboarding.html, DESIGN.md
// "Onboarding", Icons): two-tone solid shapes on the 24 pt grid, the part
// you load or hold in the step's bright tone, the structure in its dark
// tone, details cut out. No tile, no outline, no white. Onboarding only for
// now: the rest of Bruut keeps its own glyphs until the owner decides.
// The path data is the mockup's own, read by `SVGPath`.

/// A step's colour: the bright and dark icon tones, the ink for the ring,
/// the bar, the question's last words and the check, and the dots.
nonisolated struct ObTone: Equatable, Sendable {
    let hi: Color
    let lo: Color
    let ink: Color
    let dot: Color

    private static func hex(_ v: UInt32) -> Color {
        Color(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }

    /// Brand red #FF2A14: the name and kit steps, a training day's payoff.
    static let red = ObTone(hi: hex(0xFF5A47), lo: hex(0xD93B26), ink: hex(0xFF2A14), dot: hex(0xFF5A47))
    /// Records gold #FFC94D: the goal step (the owner's call).
    static let gold = ObTone(hi: hex(0xFFC94D), lo: hex(0xC98E14), ink: hex(0xFFC94D), dot: hex(0xFFC94D))
    /// Emerald #2FD67B: experience and Apple Health.
    static let emerald = ObTone(hi: hex(0x33D880), lo: hex(0x1BA85B), ink: hex(0x2FD67B), dot: hex(0x2FD67B))
    /// Water blue #4AA3FF: days a week.
    static let blue = ObTone(hi: hex(0x55A8FF), lo: hex(0x367BE6), ink: hex(0x4AA3FF), dot: hex(0x4AA3FF))
    /// Violet #8C7BFF: the payoff when the first workout is tomorrow.
    static let violet = ObTone(hi: hex(0x9B8CFF), lo: hex(0x7462F7), ink: hex(0x8C7BFF), dot: hex(0x8C7BFF))
    /// One ink, for the controls (check, play, back) and the Connect heart.
    static func plain(_ c: Color) -> ObTone { ObTone(hi: c, lo: c, ink: c, dot: c) }
    /// R1's icons on the red wash: the part you load or hold #E8E8EC, the
    /// structure #9A9AA1, no step colour (the wash carries the colour).
    static let mono = ObTone(hi: hex(0xE8E8EC), lo: hex(0x9A9AA1), ink: hex(0xE8E8EC), dot: hex(0xE8E8EC))
    /// The brand red of the Connect button's heart.
    static let heart = plain(hex(0xFF2A14))
}

/// The onboarding greys from the mockup.
enum ObInk {
    /// #8D8D94: a row's second line, READ.
    static let grey = Color(red: 0.553, green: 0.553, blue: 0.580)
    /// #6D6D74: the small print.
    static let quiet = Color(red: 0.427, green: 0.427, blue: 0.455)
    /// #B9B9BF: a tile's caps.
    static let label = Color(red: 0.725, green: 0.725, blue: 0.749)
    /// #0A0A0B: ink on a colour.
    static let black = Color(red: 0.039, green: 0.039, blue: 0.043)
    /// #2C2E33: the free week's days to come.
    static let steel = Color(red: 0.173, green: 0.180, blue: 0.200)
    /// #0B0B0C: the Pro sheet.
    static let sheet = Color(red: 0.043, green: 0.043, blue: 0.047)
    /// #1F1F22: a picked answer's tile on the wash (R1).
    static let picked = Color(red: 0.122, green: 0.122, blue: 0.133)
    /// Black 26%: the back circle and the Skip pill on the wash.
    static let onWash = Color.black.opacity(0.26)
}

// MARK: - The icons

nonisolated enum ObIcon: String, CaseIterable, Sendable {
    case stronger, muscle, leaner, showup
    case exp0, exp1, exp2
    case gym, home, dumbbells, bands
    case adjustable, fixed, dbrack, other, flat, incline, nobench
    case sleep, heart, steps, weight, workouts
    case barbell, dumbbell, ready, lock
    case back, check, chev, play
}

/// One layer of an icon: a fill, or a stroke of a width.
nonisolated struct ObLayer: Sendable {
    let bright: Bool
    let d: String
    /// nil fills; a width strokes.
    let width: Double?
}

nonisolated struct ObIconData: Sendable {
    let layers: [ObLayer]
    /// Punched out of the layers under them.
    var cuts: [ObLayer] = []
    /// Drawn over the cuts (an arrow or slash with a gap round it).
    var tops: [ObLayer] = []
    /// A control: one ink, round caps.
    var control = false
}

nonisolated enum ObIconSet {
    // Shapes on the grid, as the mockup writes them.
    static func r(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ c: Double = 1) -> String {
        "M\(x0 + c) \(y0)L\(x1 - c) \(y0)L\(x1) \(y0 + c)L\(x1) \(y1 - c)L\(x1 - c) \(y1)L\(x0 + c) \(y1)L\(x0) \(y1 - c)L\(x0) \(y0 + c)Z"
    }
    static func rt(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ c: Double = 1) -> String {
        "M\(x0 + c) \(y0)L\(x1 - c) \(y0)L\(x1) \(y0 + c)L\(x1) \(y1)L\(x0) \(y1)L\(x0) \(y0 + c)Z"
    }
    static func circle(_ cx: Double, _ cy: Double, _ r: Double) -> String {
        "M\(cx - r) \(cy)a\(r) \(r) 0 1 0 \(2 * r) 0a\(r) \(r) 0 1 0 \(-2 * r) 0Z"
    }
    private static func polar(_ cx: Double, _ cy: Double, _ r: Double, _ a: Double) -> (Double, Double) {
        let t = (a - 90) * .pi / 180
        return (cx + r * cos(t), cy + r * sin(t))
    }
    static func arc(_ cx: Double, _ cy: Double, _ r: Double, _ a0: Double, _ a1: Double) -> String {
        let p0 = polar(cx, cy, r, a0), p1 = polar(cx, cy, r, a1)
        return "M\(p0.0) \(p0.1)A\(r) \(r) 0 \(a1 - a0 > 180 ? 1 : 0) 1 \(p1.0) \(p1.1)"
    }

    private static func f(_ bright: Bool, _ d: String) -> ObLayer { ObLayer(bright: bright, d: d, width: nil) }
    private static func s(_ bright: Bool, _ d: String, _ w: Double) -> ObLayer { ObLayer(bright: bright, d: d, width: w) }
    private static func cut(_ d: String, _ w: Double? = nil) -> ObLayer { ObLayer(bright: false, d: d, width: w) }

    private static let hi = true
    private static let lo = false

    private static func hexHead(_ x0: Double, _ x1: Double) -> String { r(x0, 4.5, x1, 19.5, 2.4) }
    private static let hexDumbbell = ObIconData(
        layers: [s(lo, "M8 12L16 12", 3), f(lo, hexHead(2.4, 8.6)), f(lo, hexHead(15.4, 21.6)),
                 f(hi, r(2.4, 8.8, 8.6, 15.2, 0)), f(hi, r(15.4, 8.8, 21.6, 15.2, 0))],
        cuts: [cut("M1.6 8.8L9.4 8.8M14.6 8.8L22.4 8.8M1.6 15.2L9.4 15.2M14.6 15.2L22.4 15.2", 0.9)])
    private static let pad = r(2.4, 7.2, 21.6, 12.2, 1.4)
    private static let heartShape = "M12 21C6.2 17.2 2.2 13.6 2.2 8.9C2.2 5.6 4.6 3.2 7.5 3.2C9.4 3.2 11 4.2 12 5.9C13 4.2 14.6 3.2 16.5 3.2C19.4 3.2 21.8 5.6 21.8 8.9C21.8 13.6 17.8 17.2 12 21Z"
    private static func plates(_ n: Int) -> [ObLayer] {
        var out = [s(lo, "M1.6 12L21.4 12", 2.2), f(lo, r(4.2, 8.6, 6.6, 15.4, 0.7)), s(lo, "M21.6 9.8L21.6 14.2", 2.2),
                   f(hi, r(7.4, 3.2, 10.4, 20.8, 1.1))]
        if n > 1 { out.append(f(hi, r(11.4, 4.8, 14.2, 19.2, 1.1))) }
        if n > 2 { out.append(f(hi, r(15.2, 6.6, 17.6, 17.4, 1))) }
        return out
    }
    private static let rackDots: [(Double, Double)] = [(7, 8.5), (12, 8.5), (17, 8.5), (9.5, 16.3), (14.5, 16.3)]

    static func data(_ icon: ObIcon) -> ObIconData {
        switch icon {
        case .stronger:
            return ObIconData(
                layers: [s(lo, "M1.4 16.4L22.6 16.4", 2.2), f(lo, r(2, 13, 4.4, 19.8, 0.7)), f(lo, r(19.6, 13, 22, 19.8, 0.7)),
                         f(hi, r(4.9, 9.6, 8, 23, 1.1)), f(hi, r(16, 9.6, 19.1, 23, 1.1))],
                cuts: [cut("M12 12.4L12 1.6", 5), cut("M7.6 6.6L12 2.2L16.4 6.6", 5)],
                tops: [s(hi, "M12 13.2L12 3", 2.6), s(hi, "M8.4 6.6L12 3L15.6 6.6", 2.6)])
        case .muscle:
            return ObIconData(
                layers: [f(lo, "M2.4 14L18 14L18 19.8L2.4 19.8Z"),
                         f(lo, "M16 9L20.4 8.2C21.3 10.8 21.8 13.2 21.8 15.6C21.8 18 20 19.8 17.6 19.8L16 19.8Z"),
                         f(lo, r(12.6, 2.6, 20.8, 9.4, 1.8)),
                         f(hi, "M2.4 14.6C2.4 9.2 5.4 6.4 8.6 6.4C11.8 6.4 14.2 9 14.6 14.4Z")],
                cuts: [cut("M2 15.4C6 15.9 10.4 15.6 14.8 14.6", 1.3), cut("M14.8 6L18.4 6", 1.2)])
        case .leaner:
            return ObIconData(layers: [f(hi, "M12 2L18 9.1L16.6 11.4L19 13.8L19 18.6L15.2 22L8.8 22L5 18.6L5 13.8L7.8 10.4L9.6 13Z"),
                                       f(lo, "M12 13.2L14.4 16.4L13.6 20L10.4 20L9.6 16.4Z")])
        case .showup:
            return ObIconData(
                layers: [f(hi, r(2.6, 5, 21.4, 21.4, 1.8)), f(lo, rt(2.6, 5, 21.4, 9.6, 1.8))],
                cuts: [cut("M2 9.9L22 9.9", 1.2), cut("M8.2 15.4L10.9 18.1L15.9 13.1", 2.2), cut("M8 2L8 7.6M16 2L16 7.6", 4.6)],
                tops: [s(hi, "M8 2.8L8 6.8", 2.4), s(hi, "M16 2.8L16 6.8", 2.4)])
        case .exp0: return ObIconData(layers: plates(1))
        case .exp1: return ObIconData(layers: plates(2))
        case .exp2: return ObIconData(layers: plates(3))
        case .gym:
            return ObIconData(layers: [s(lo, "M6.4 2.8L6.4 20.4M17.6 2.8L17.6 20.4", 2.6), s(lo, "M3 20.8L21 20.8", 2.6),
                                       s(hi, "M1 9.6L23 9.6", 2.4), f(hi, r(1.4, 4.2, 4.6, 15, 0.9)), f(hi, r(19.4, 4.2, 22.6, 15, 0.9))])
        case .home:
            return ObIconData(layers: [s(lo, "M2.2 11.4L12 3.4L21.8 11.4", 2.4), s(lo, "M5 9.6L5 21L19 21L19 9.6", 2.4),
                                       s(hi, "M7.4 16.4L16.6 16.4", 2), f(hi, r(8, 12.4, 10.4, 20.4, 0.7)), f(hi, r(13.6, 12.4, 16, 20.4, 0.7))])
        case .dumbbells, .fixed:
            return hexDumbbell
        case .bands:
            return ObIconData(layers: [f(lo, r(1.8, 6.6, 6.2, 17.4, 1.3)), f(lo, r(17.8, 6.6, 22.2, 17.4, 1.3)),
                                       s(hi, "M6.2 12C8.1 8 10.1 8 12 12C13.9 16 15.9 16 17.8 12", 2.6)],
                              cuts: [cut("M4 9.4L4 14.6M20 9.4L20 14.6", 1.2)])
        case .adjustable:
            return ObIconData(layers: [s(lo, "M8.6 12L15.4 12", 2.8), f(hi, r(2.2, 5.4, 9, 18.6, 1.2)), f(hi, r(15, 5.4, 21.8, 18.6, 1.2))],
                              cuts: [cut("M4.5 4.6L4.5 19.4M6.75 4.6L6.75 19.4M17.25 4.6L17.25 19.4M19.5 4.6L19.5 19.4", 1.1)])
        case .dbrack:
            return ObIconData(layers: [s(lo, "M2.4 12L21.6 12M2.4 19.8L21.6 19.8", 2), s(lo, "M4.4 12L4.4 22M19.6 12L19.6 22", 2.2)]
                                + rackDots.map { f(hi, circle($0.0, $0.1, 2.45)) },
                              cuts: rackDots.map { cut(circle($0.0, $0.1, 0.75)) })
        case .other:
            return ObIconData(layers: [f(hi, r(3, 3, 21, 21, 2.2))], cuts: [cut("M12 7.4L12 16.6M7.4 12L16.6 12", 2.4)])
        case .flat:
            return ObIconData(layers: [s(lo, "M6.2 12L6.2 19.6M17.8 12L17.8 19.6", 2.4), s(lo, "M3.8 20.2L8.6 20.2M15.4 20.2L20.2 20.2", 2.2),
                                       f(hi, pad)])
        case .incline:
            return ObIconData(layers: [s(lo, "M10.8 17.8L10.8 20.4M18 17.8L18 20.4", 2.2), s(lo, "M2.8 21L21.2 21", 2.2),
                                       s(lo, "M8.6 17L12.8 11.4", 1.8),
                                       f(hi, "M4.4 16.2L13.2 4.2L13.9 4L16.6 6L16.7 6.8L7.9 18.8L7.2 18.9L4.5 16.9Z"),
                                       f(hi, r(9, 14.8, 20.4, 17.9, 0.9))])
        case .nobench:
            return ObIconData(layers: [s(lo, "M6.2 12L6.2 19.6M17.8 12L17.8 19.6", 2.4), s(lo, "M3.8 20.2L8.6 20.2M15.4 20.2L20.2 20.2", 2.2),
                                       f(lo, pad)],
                              cuts: [cut("M3.4 3.4L20.6 20.6", 5.2)], tops: [s(hi, "M4 4L20 20", 2.6)])
        case .sleep:
            return ObIconData(layers: [f(hi, "M10.1 3.9A8.8 8.8 0 1 0 20 14.9A7.2 7.2 0 0 1 10.1 3.9Z"),
                                       s(lo, "M15 2.4L19.4 2.4L15 7.2L19.4 7.2", 2)])
        case .heart:
            return ObIconData(layers: [f(hi, heartShape),
                                       f(lo, "M12 21C6.2 17.2 2.2 13.6 2.2 8.9L2.2 12.4L6.6 12.4L8.4 9.2L11.2 16L13.2 11.4L14.4 12.4L21.8 12.4L21.8 8.9C21.8 13.6 17.8 17.2 12 21Z")],
                              cuts: [cut("M1 12L6.4 12L8.4 8.4L11.2 15.2L13.2 10.6L14.6 12L23 12", 1.5)])
        case .steps:
            return ObIconData(layers: [f(hi, "M2.4 16.4L2.4 6.4L3.6 5.2L7.6 5.2L8.8 8.2C11 10.4 13.8 11.4 17.2 11.8C20.4 12.2 21.6 13.8 21.6 16L21.6 16.4Z"),
                                       f(lo, "M2.4 17.8L21.6 17.8L21.6 19.6L20.4 20.8L3.6 20.8L2.4 19.6Z")],
                              cuts: [cut("M9.6 9.8L11.2 7.6M12.6 11.2L14 9", 1.3)])
        case .weight:
            return ObIconData(layers: [f(hi, r(2.6, 2.6, 21.4, 21.4, 3.2)), f(lo, "M6.8 11.6A5.2 5.2 0 0 1 17.2 11.6Z")],
                              tops: [s(hi, "M12 11.4L13.8 8.2", 1.6)])
        case .workouts:
            return ObIconData(layers: [s(hi, arc(12, 12, 8.4, 0, 300), 3.2), s(lo, arc(12, 12, 3.8, 0, 250), 3)])
        case .barbell:
            return ObIconData(layers: [s(lo, "M1.2 12L22.8 12", 2.2), f(hi, r(3.4, 4.2, 6.6, 19.8, 1.1)), f(hi, r(17.4, 4.2, 20.6, 19.8, 1.1)),
                                       f(hi, r(7.6, 7.6, 9.6, 16.4, 0.7)), f(hi, r(14.4, 7.6, 16.4, 16.4, 0.7))])
        case .dumbbell:
            return ObIconData(layers: [s(lo, "M8.2 15.8L15.8 8.2", 2.8),
                                       f(hi, "M2.2 14.2L4.1 12.3L11.7 19.9L9.8 21.8L7.9 21.8L2.2 16.1Z"),
                                       f(hi, "M12.3 4.1L14.2 2.2L16.1 2.2L21.8 7.9L21.8 9.8L19.9 11.7Z")],
                              cuts: [cut("M5.6 13.2L10.8 18.4M13.2 5.6L18.4 10.8", 1.2)])
        case .ready:
            return ObIconData(layers: [f(hi, circle(12, 12, 9.6))], cuts: [cut("M7.4 12.4L10.6 15.6L16.8 9.2", 2.4)])
        case .lock:
            return ObIconData(layers: [s(lo, "M8 10.6L8 7.6C8 5.3 9.8 3.4 12 3.4C14.2 3.4 16 5.3 16 7.6L16 10.6", 2.4),
                                       f(hi, r(4.2, 10.2, 19.8, 21.2, 1.8))],
                              cuts: [cut(circle(12, 14.6, 1.7)), cut("M12 15L12 17.8", 1.7)])
        case .back:
            return ObIconData(layers: [s(hi, "M15 4.5L7.5 12L15 19.5", 2.4)], control: true)
        case .check:
            return ObIconData(layers: [s(hi, "M5 12.6L9.8 17.4L19.2 7.6", 2.6)], control: true)
        case .chev:
            return ObIconData(layers: [s(hi, "M9 4.5L16.5 12L9 19.5", 2.4)], control: true)
        case .play:
            return ObIconData(layers: [f(hi, "M7 4.2L19.2 11L19.2 13L7 19.8L5.8 19.1L5.8 4.9Z")], control: true)
        }
    }

    /// A lone straight bar ends square, like the mockup; everything else is round.
    static func cap(_ layer: ObLayer, control: Bool) -> CGLineCap {
        (!control && layer.d.filter(\.isLetter) == "ML") ? .butt : .round
    }

    /// The box the icon is drawn from: centred on its measured ink, at
    /// least the 24 grid, with room for half the widest stroke.
    static func box(_ icon: ObIcon) -> CGRect {
        let data = data(icon)
        let all = data.layers + data.tops
        var ink = CGRect.null
        for l in all { ink = ink.union(SVGPath.parse(l.d).boundingRect) }
        guard !ink.isNull else { return CGRect(x: 0, y: 0, width: 24, height: 24) }
        let pad = max(1.4, all.compactMap(\.width).max() ?? 0) / 2
        let side = max(24, ink.width + 2 * pad, ink.height + 2 * pad)
        return CGRect(x: ink.midX - side / 2, y: ink.midY - side / 2, width: side, height: side)
    }
}

/// One onboarding icon at `size`, in a step's two tones. Controls take
/// the tone's bright ink only.
struct ObIconView: View {
    let icon: ObIcon
    var size: CGFloat = 41
    let tone: ObTone

    var body: some View {
        let data = ObIconSet.data(icon)
        let box = ObIconSet.box(icon)
        Canvas { ctx, canvas in
            let k = canvas.width / box.width
            ctx.concatenate(CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: -box.minX * k, ty: -box.minY * k))
            func paint(_ l: ObLayer, in c: inout GraphicsContext) {
                let colour = (l.bright || data.control) ? tone.hi : tone.lo
                let path = SVGPath.parse(l.d)
                if let w = l.width {
                    c.stroke(path, with: .color(colour),
                             style: StrokeStyle(lineWidth: w, lineCap: ObIconSet.cap(l, control: data.control), lineJoin: .round))
                } else {
                    c.fill(path, with: .color(colour))
                }
            }
            ctx.drawLayer { layer in
                for l in data.layers { paint(l, in: &layer) }
                layer.blendMode = .destinationOut
                for c in data.cuts {
                    let path = SVGPath.parse(c.d)
                    if let w = c.width {
                        layer.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
                    } else {
                        layer.fill(path, with: .color(.black))
                    }
                }
            }
            for l in data.tops { paint(l, in: &ctx) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
