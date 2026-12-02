import SwiftUI

// MARK: - The medal kit
//
// One badge system for the whole app. Every badge, lift or step, is drawn
// from the same parts, in this order, so the two families look like one set:
//
//   1. the outer rim: the family's silhouette in the metal's darkest tone
//   2. the bevel: a lip with a crisp lit edge top-left and shade bottom-right
//   3. a thin groove, then the face, with its own small inner bevel and
//      two flat sheen stripes (earned only). No blur, no glow, no gradient.
//   4. the engraving: a cut line inside the face, the family glyph, the
//      numeral in the app's compressed figures, a tiny caption, tier pips.
//
// Silhouette per family, so a badge reads at 44 pt before you read a number:
//
// | Family    | Shape                         | Used for                              |
// |-----------|-------------------------------|---------------------------------------|
// | `record`  | a plate hanging on its peg    | Plate Wall records (always gold)      |
// | `plate`   | a grip plate, three slots     | barbell loads: 135, 225, 315, 405     |
// | `hex`     | a hex dumbbell head           | dumbbell loads: 25s to 100s           |
// | `shield`  | a heater shield               | lifts against your body weight        |
// | `flame`   | a flame-tipped coin           | weeks on target, step-goal runs       |
// | `octagon` | an octagon                    | lifetime totals: workouts, lb, steps  |
// | `rosette` | a rosette with ribbon tails   | one big day of steps                  |
// | `marker`  | a swallowtail banner          | distance on foot                      |
//
// Metals. Gold stays special: it is only ever the top rung of a ladder or a
// record (a Plate Wall record, your best step day). Below the top, a ladder
// climbs steel, bronze, silver; short ladders skip the bottom (`ladder`).
// Nothing not yet earned is ever metal: in progress is grey with a white
// progress line on the rim, locked is a dim outline with its requirement.
//
// Sizes: 44 (the smallest; no glyph, pips or caption), 64 (rows and grids),
// 96 and 160 (the detail sheet and the earn moment). The art is fixed-size;
// the labels beside it follow Dynamic Type.

/// The silhouette a badge is drawn in. See the table above.
nonisolated enum MedalFamily: String, CaseIterable, Hashable, Sendable {
    case record, plate, hex, shield, flame, octagon, rosette, marker
}

/// What a badge is made of once earned.
nonisolated enum MedalMetal: Int, CaseIterable, Comparable, Hashable, Sendable {
    case steel, bronze, silver, gold

    static func < (a: MedalMetal, b: MedalMetal) -> Bool { a.rawValue < b.rawValue }

    var name: String {
        switch self {
        case .steel: "Steel"
        case .bronze: "Bronze"
        case .silver: "Silver"
        case .gold: "Gold"
        }
    }

    /// The metal for rung `rung` (from 1) of a ladder of `rungs`: gold only
    /// at the top; below it steel, bronze, silver, with short ladders
    /// skipping the bottom (two rungs: silver, gold; three: bronze, silver,
    /// gold; four: steel, bronze, silver, gold; longer ones share them out).
    static func ladder(_ rung: Int, of rungs: Int) -> MedalMetal {
        let rungs = max(1, rungs)
        let rung = min(max(1, rung), rungs)
        if rung == rungs { return .gold }
        let lower = rungs - 1
        let metals: [MedalMetal] = [.steel, .bronze, .silver]
        if lower <= 3 { return metals[3 - lower + rung - 1] }
        return metals[min(2, (rung - 1) * 3 / lower)]
    }
}

/// Earned, on its way, or not started.
nonisolated enum MedalState: Hashable, Sendable {
    case earned
    /// 0 to 1, drawn as a line round the rim.
    case progress(Double)
    case locked
}

/// Everything the art needs: the family, the metal it is (or will be),
/// the state, the numeral and the small print.
nonisolated struct MedalSpec: Hashable, Sendable {
    var family: MedalFamily
    var metal: MedalMetal
    var state: MedalState
    /// "315", "2×", "20K", "26.2". Four characters at most reads best.
    var numeral: String
    /// Tiny caps under the numeral at 96 pt and up: "LB", "WEEKS".
    var caption: String? = nil
    var rung: Int = 1
    var rungs: Int = 1

    var earned: Bool { state == .earned }
}

// MARK: - Inks

/// One metal's tones, darkest first. `ink` is the engraving.
struct MedalInks {
    let rim: Color
    let lo: Color
    let hi: Color
    let face: Color
    let faceHi: Color
    let faceLo: Color
    let ink: Color
    let line: Color
}

/// The metals beside Sprint's palette. Gold's face is `Sprint.gold` and its
/// ink `BoardPalette.goldInk`, so a gold medal matches every gold record.
/// Every ink is at least 4.5:1 on its face.
enum MedalPalette {
    private static func rgb(_ hex: UInt32, _ alpha: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255).opacity(alpha)
    }

    static let steel = MedalInks(rim: rgb(0x1F2328), lo: rgb(0x3D444D), hi: rgb(0x9AA5B1), face: rgb(0x6E7884),
                                 faceHi: rgb(0xA7B1BC), faceLo: rgb(0x525A64), ink: rgb(0x0B0E11), line: rgb(0x0B0E11, 0.42))
    static let bronze = MedalInks(rim: rgb(0x3A1F0D), lo: rgb(0x7A4421), hi: rgb(0xEDB284), face: rgb(0xBC7948),
                                  faceHi: rgb(0xE9B387), faceLo: rgb(0x93582D), ink: rgb(0x261002), line: rgb(0x261002, 0.40))
    static let silver = MedalInks(rim: rgb(0x474D54), lo: rgb(0x959CA5), hi: rgb(0xEEF1F4), face: rgb(0xC9CFD6),
                                  faceHi: rgb(0xF3F5F8), faceLo: rgb(0xA3AAB3), ink: rgb(0x171B20), line: rgb(0x171B20, 0.34))
    static let gold = MedalInks(rim: rgb(0x6A470C), lo: rgb(0xB9801A), hi: rgb(0xFFF0BF), face: Sprint.gold,
                                faceHi: rgb(0xFFE39A), faceLo: rgb(0xD69C2C), ink: BoardPalette.goldInk, line: rgb(0x2A1C00, 0.36))
    /// Not earned: Sprint's greys only, never a metal.
    static let dim = MedalInks(rim: rgb(0x242424), lo: rgb(0x262626), hi: rgb(0x363636), face: rgb(0x1A1A1A),
                               faceHi: rgb(0x262626), faceLo: rgb(0x161616), ink: Sprint.faint, line: Color.white.opacity(0.07))
    /// A locked badge's outline and its dashed cut line.
    static let lockedFill = rgb(0x121212)
    static let lockedEdge = rgb(0x333333)
    static let lockedLine = rgb(0x2C2C2C)
    /// The progress line on the rim, and the track under it.
    static let progress = Color.white.opacity(0.88)
    static let track = Color.white.opacity(0.10)

    static func inks(_ metal: MedalMetal) -> MedalInks {
        switch metal {
        case .steel: steel
        case .bronze: bronze
        case .silver: silver
        case .gold: gold
        }
    }

    /// The metal's face colour as a plain swatch (the tier ladder, the share card).
    static func swatch(_ metal: MedalMetal) -> Color { inks(metal).face }
}

// MARK: - Geometry

/// Each family's outline in a rect, from 12 o'clock clockwise, so a
/// trimmed copy draws progress from the top. Pure geometry.
nonisolated enum MedalGeometry {
    /// Where the numeral sits (centre, as a fraction of the height) and how
    /// wide the face is for it (a fraction of the width).
    static func layout(_ f: MedalFamily) -> (cy: CGFloat, width: CGFloat) {
        switch f {
        case .plate: (0.5, 0.56)
        case .record: (0.575, 0.5)
        case .octagon: (0.5, 0.6)
        case .hex: (0.5, 0.56)
        case .shield: (0.44, 0.56)
        case .flame: (0.63, 0.5)
        case .rosette: (0.41, 0.5)
        case .marker: (0.42, 0.56)
        }
    }

    /// How far in the face starts. The plate's is deeper, for its slotted ring.
    static func faceInset(_ f: MedalFamily) -> CGFloat { f == .plate ? 0.155 : 0.115 }

    static func outline(_ f: MedalFamily, in r: CGRect) -> Path {
        func pt(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: r.minX + u * r.width, y: r.minY + v * r.height) }
        var p = Path()
        switch f {
        case .plate:
            arc(&p, centre: pt(0.5, 0.5), radius: r.width * 0.48, from: 0, to: 1, move: true)
        case .record:
            arc(&p, centre: pt(0.5, 0.565), radius: r.width * 0.425, from: 0, to: 1, move: true)
        case .octagon:
            let c = pt(0.5, 0.5), rad = r.width * 0.49
            p.move(to: CGPoint(x: c.x, y: c.y - rad * CGFloat(cos(Double.pi / 8))))
            for i in 0..<8 {
                let a = (Double(i) + 0.5) / 8 * 2 * Double.pi
                p.addLine(to: CGPoint(x: c.x + rad * CGFloat(sin(a)), y: c.y - rad * CGFloat(cos(a))))
            }
        case .hex:
            let c = pt(0.5, 0.5), rad = r.width * 0.5
            p.move(to: CGPoint(x: c.x, y: c.y - rad * CGFloat(cos(Double.pi / 6))))
            for deg in [30.0, 90, 150, 210, 270, 330] {
                let a = deg / 180 * Double.pi
                p.addLine(to: CGPoint(x: c.x + rad * CGFloat(sin(a)), y: c.y - rad * CGFloat(cos(a))))
            }
        case .shield:
            p.move(to: pt(0.5, 0.085))
            p.addQuadCurve(to: pt(0.91, 0.035), control: pt(0.72, 0.1))
            p.addLine(to: pt(0.91, 0.5))
            p.addQuadCurve(to: pt(0.5, 0.975), control: pt(0.89, 0.83))
            p.addQuadCurve(to: pt(0.09, 0.5), control: pt(0.11, 0.83))
            p.addLine(to: pt(0.09, 0.035))
            p.addQuadCurve(to: pt(0.5, 0.085), control: pt(0.28, 0.1))
        case .flame:
            p.move(to: pt(0.56, 0.02))
            p.addCurve(to: pt(0.875, 0.6), control1: pt(0.64, 0.17), control2: pt(0.875, 0.33))
            arc(&p, centre: pt(0.5, 0.6), radius: r.width * 0.375, from: 0.25, to: 0.75, move: false)
            p.addCurve(to: pt(0.22, 0.2), control1: pt(0.125, 0.44), control2: pt(0.14, 0.3))
            p.addCurve(to: pt(0.37, 0.36), control1: pt(0.26, 0.3), control2: pt(0.31, 0.35))
            p.addCurve(to: pt(0.56, 0.02), control1: pt(0.35, 0.2), control2: pt(0.43, 0.09))
        case .rosette:
            let c = pt(0.5, 0.41), rad = r.width * 0.39
            let lobes = 16, depth: CGFloat = 0.075, n = lobes * 10
            for i in 0...n {
                let t = Double(i) / Double(n) * 2 * Double.pi
                let rr = rad * (1 - depth / 2 + depth / 2 * CGFloat(cos(Double(lobes) * t)))
                let q = CGPoint(x: c.x + rr * CGFloat(sin(t)), y: c.y - rr * CGFloat(cos(t)))
                if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
            }
        case .marker:
            p.move(to: pt(0.5, 0.03))
            p.addLine(to: pt(0.78, 0.03))
            p.addQuadCurve(to: pt(0.87, 0.12), control: pt(0.87, 0.03))
            p.addLine(to: pt(0.87, 0.97))
            p.addLine(to: pt(0.5, 0.8))
            p.addLine(to: pt(0.13, 0.97))
            p.addLine(to: pt(0.13, 0.12))
            p.addQuadCurve(to: pt(0.22, 0.03), control: pt(0.13, 0.03))
        }
        p.closeSubpath()
        return p
    }

    /// A circle's arc as short lines, from `from` to `to` turns past 12
    /// o'clock, clockwise on screen.
    private static func arc(_ p: inout Path, centre c: CGPoint, radius: CGFloat, from: Double, to: Double, move: Bool) {
        let steps = max(2, Int((120 * (to - from)).rounded()))
        for i in 0...steps {
            let t = (from + (to - from) * Double(i) / Double(steps)) * 2 * Double.pi
            let q = CGPoint(x: c.x + radius * CGFloat(sin(t)), y: c.y - radius * CGFloat(cos(t)))
            if i == 0 && move { p.move(to: q) } else { p.addLine(to: q) }
        }
    }
}

/// A family's outline, inset (a fraction of the side) about the centre
/// and shifted (also fractions), for the rim, bevel, face and cut line.
nonisolated struct MedalOutline: Shape {
    var family: MedalFamily
    var inset: CGFloat = 0
    var shift: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let r = rect.insetBy(dx: inset * side, dy: inset * side).offsetBy(dx: shift * side, dy: shift * side)
        return MedalGeometry.outline(family, in: r)
    }
}

/// The record plate's peg tab, with its hole cut through (even-odd fill).
nonisolated struct MedalTabShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        var p = Path()
        p.addRoundedRect(in: CGRect(x: rect.minX + 0.40 * s, y: rect.minY + 0.015 * s, width: 0.2 * s, height: 0.205 * s),
                         cornerSize: CGSize(width: 0.04 * s, height: 0.04 * s))
        p.addEllipse(in: CGRect(x: rect.minX + 0.468 * s, y: rect.minY + 0.062 * s, width: 0.064 * s, height: 0.064 * s))
        return p
    }
}

/// The grip plate's three handle slots, at 2, 6 and 10 o'clock.
nonisolated struct MedalSlotsShape: Shape {
    /// The slot's own outline (false) or the hole inside it (true).
    var hole = false

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let slot = hole
            ? CGRect(x: c.x - 0.11 * s, y: rect.minY + 0.063 * s, width: 0.22 * s, height: 0.052 * s)
            : CGRect(x: c.x - 0.12 * s, y: rect.minY + 0.056 * s, width: 0.24 * s, height: 0.066 * s)
        var p = Path()
        for deg in [60.0, 180, 300] {
            var one = Path()
            one.addRoundedRect(in: slot, cornerSize: CGSize(width: slot.height / 2, height: slot.height / 2))
            let turn = CGAffineTransform(translationX: c.x, y: c.y)
                .rotated(by: CGFloat(deg / 180 * Double.pi))
                .translatedBy(x: -c.x, y: -c.y)
            p.addPath(one, transform: turn)
        }
        return p
    }
}

/// Two flat sheen stripes across the face's upper left, like light on
/// polished metal. Crisp edges, no blur.
nonisolated struct MedalSheenShape: Shape {
    func path(in rect: CGRect) -> Path {
        func pt(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: rect.minX + u * rect.width, y: rect.minY + v * rect.height) }
        var p = Path()
        p.move(to: pt(-0.1, 0.46)); p.addLine(to: pt(0.46, -0.1)); p.addLine(to: pt(0.62, -0.1)); p.addLine(to: pt(-0.1, 0.62))
        p.closeSubpath()
        return p
    }
}

nonisolated struct MedalSheenThinShape: Shape {
    func path(in rect: CGRect) -> Path {
        func pt(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: rect.minX + u * rect.width, y: rect.minY + v * rect.height) }
        var p = Path()
        p.move(to: pt(-0.1, 0.70)); p.addLine(to: pt(0.70, -0.1)); p.addLine(to: pt(0.74, -0.1)); p.addLine(to: pt(-0.1, 0.74))
        p.closeSubpath()
        return p
    }
}

/// The rosette's two ribbon tails, hanging behind it.
nonisolated struct MedalTailShape: Shape {
    var right = false

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 100
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (right ? 100 - x : x) * s, y: rect.minY + y * s)
        }
        var p = Path()
        p.move(to: pt(37, 60)); p.addLine(to: pt(27, 97)); p.addLine(to: pt(35.5, 91.5))
        p.addLine(to: pt(42, 98)); p.addLine(to: pt(52, 64))
        p.closeSubpath()
        return p
    }
}

/// Each family's small glyph, on a 24 grid.
nonisolated struct MedalGlyphShape: Shape {
    var family: MedalFamily

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * s, y: rect.minY + y * s) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * s, y: rect.minY + y * s, width: w * s, height: h * s)
        }
        func poly(_ pts: [(CGFloat, CGFloat)]) -> Path {
            var q = Path()
            for (i, v) in pts.enumerated() { if i == 0 { q.move(to: pt(v.0, v.1)) } else { q.addLine(to: pt(v.0, v.1)) } }
            q.closeSubpath()
            return q
        }
        var p = Path()
        let corner = CGSize(width: s, height: s)
        switch family {
        case .plate:
            // A barbell end-on: the bar and two plates.
            p.addRoundedRect(in: box(2, 10.6, 20, 2.8), cornerSize: corner)
            p.addRoundedRect(in: box(4.5, 5, 3.6, 14), cornerSize: corner)
            p.addRoundedRect(in: box(15.9, 5, 3.6, 14), cornerSize: corner)
        case .hex:
            p.addRoundedRect(in: box(2, 7, 5, 10), cornerSize: CGSize(width: 1.2 * s, height: 1.2 * s))
            p.addRoundedRect(in: box(17, 7, 5, 10), cornerSize: CGSize(width: 1.2 * s, height: 1.2 * s))
            p.addRect(box(7, 10.6, 10, 2.8))
        case .record:
            p = poly([(12, 2.5), (14.9, 8.4), (21.4, 9.3), (16.7, 13.9), (17.8, 20.3), (12, 17.3),
                      (6.2, 20.3), (7.3, 13.9), (2.6, 9.3), (9.1, 8.4)])
        case .octagon:
            var tick = Path()
            tick.move(to: pt(4, 12.5)); tick.addLine(to: pt(9, 17.5)); tick.addLine(to: pt(20, 6.5))
            p = tick.strokedPath(StrokeStyle(lineWidth: 3.4 * s, lineCap: .square, lineJoin: .miter))
        case .shield:
            p = poly([(12, 3), (15, 9), (9, 9)])
            p.addRect(box(10.6, 9, 2.8, 12))
            p.addRect(box(5, 19, 14, 2.6))
        case .flame:
            p = FlameShape().path(in: rect)
        case .rosette:
            p = poly([(3, 20), (8, 11), (12, 16), (15, 12), (21, 20)])
        case .marker:
            p = poly([(12, 2), (20, 22), (15, 22), (14, 18), (10, 18), (9, 22), (4, 22)])
        }
        return p
    }
}

// MARK: - The medal

/// One badge as a medal, from its spec. Fixed-size art, hidden from
/// VoiceOver: the cell or sheet around it says what it is.
struct Medal: View {
    let spec: MedalSpec
    var size: CGFloat = 64
    /// Draws the progress line on the rim. Off where the number is said
    /// beside the medal anyway.
    var showsProgress = true

    private var compact: Bool { size < 56 }
    private var locked: Bool {
        if case .locked = spec.state { return true }
        if case .progress(let p) = spec.state, p <= 0 { return true }
        return false
    }
    private var progress: Double? {
        if case .progress(let p) = spec.state, p > 0 { return min(1, p) }
        return nil
    }
    private var inks: MedalInks { spec.earned ? MedalPalette.inks(spec.metal) : MedalPalette.dim }

    var body: some View {
        ZStack {
            if locked { lockedArt } else { metalArt }
            engraving
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    // MARK: Layers

    private var metalArt: some View {
        let f = spec.family
        let fi = MedalGeometry.faceInset(f)
        let u = size / 100
        return ZStack {
            if f == .rosette {
                MedalTailShape().fill(inks.lo)
                MedalTailShape(right: true).fill(inks.rim)
            }
            if f == .record {
                MedalTabShape().fill(inks.rim, style: FillStyle(eoFill: true))
            }
            MedalOutline(family: f).fill(inks.rim)
            // The lip: lit top-left, shaded everywhere else.
            ZStack {
                Rectangle().fill(inks.hi)
                MedalOutline(family: f, inset: 0.04, shift: 0.032).fill(inks.lo)
            }
            .clipShape(MedalOutline(family: f, inset: 0.04))
            MedalOutline(family: f, inset: fi - 0.01).fill(inks.rim.opacity(0.55))
            if f == .plate {
                MedalSlotsShape().fill(inks.rim)
                MedalSlotsShape(hole: true).fill(Color.black.opacity(0.72))
            }
            // The face, with its own small bevel and the sheen.
            ZStack {
                Rectangle().fill(inks.faceHi)
                MedalOutline(family: f, inset: fi, shift: 0.022).fill(inks.faceLo)
                MedalOutline(family: f, inset: fi + 0.035).fill(inks.face)
                if spec.earned {
                    ZStack {
                        MedalSheenShape().fill(Color.white.opacity(0.13))
                        MedalSheenThinShape().fill(Color.white.opacity(0.10))
                    }
                    .clipShape(MedalOutline(family: f, inset: fi + 0.035))
                }
            }
            .clipShape(MedalOutline(family: f, inset: fi))
            if !compact {
                MedalOutline(family: f, inset: fi + 0.075).stroke(inks.line, lineWidth: 1.3 * u)
                if spec.earned {
                    MedalOutline(family: f, inset: fi + 0.075)
                        .stroke(Color.white.opacity(0.28), lineWidth: 0.8 * u)
                        .offset(y: 1.1 * u)
                }
            }
            if let progress, showsProgress {
                MedalOutline(family: f, inset: 0.02).stroke(MedalPalette.track, lineWidth: 3.2 * u)
                MedalOutline(family: f, inset: 0.02).trim(from: 0, to: progress)
                    .stroke(MedalPalette.progress, style: StrokeStyle(lineWidth: 3.2 * u, lineCap: .butt, lineJoin: .round))
            }
        }
    }

    private var lockedArt: some View {
        let f = spec.family
        let u = size / 100
        let edgeBase: CGFloat = compact ? 2.4 : 1.6
        let edge = edgeBase * u
        return ZStack {
            if f == .rosette {
                MedalTailShape().stroke(MedalPalette.lockedEdge, style: StrokeStyle(lineWidth: edge, lineJoin: .round))
                MedalTailShape(right: true).stroke(MedalPalette.lockedEdge, style: StrokeStyle(lineWidth: edge, lineJoin: .round))
            }
            if f == .record {
                MedalTabShape().fill(MedalPalette.lockedFill, style: FillStyle(eoFill: true))
                MedalTabShape().stroke(MedalPalette.lockedEdge, lineWidth: edge)
            }
            MedalOutline(family: f).fill(MedalPalette.lockedFill)
            MedalOutline(family: f).stroke(MedalPalette.lockedEdge, style: StrokeStyle(lineWidth: edge, lineJoin: .round))
            if !compact {
                MedalOutline(family: f, inset: MedalGeometry.faceInset(f) + 0.075)
                    .stroke(MedalPalette.lockedLine, style: StrokeStyle(lineWidth: 1.2 * u, dash: [2.2 * u, 2.4 * u]))
            }
        }
    }

    // MARK: Engraving

    private var engraving: some View {
        let f = spec.family
        let lay = MedalGeometry.layout(f)
        let u = size / 100
        let digits = spec.numeral.filter { $0 != "." && $0 != "," }.count
        let lengthScale: CGFloat = digits >= 4 ? 0.8 : (digits == 3 ? 0.92 : 1)
        let base: CGFloat = compact ? 36 : 30
        let fs: CGFloat = base * lengthScale * (lay.width / 0.56) * u
        let showsCaption = (spec.caption != nil) && (size >= 90)
        let nudge: CGFloat = compact ? 0 : (showsCaption ? -1 : 2)
        let cy: CGFloat = lay.cy * size + nudge * u
        let pipGap: CGFloat = showsCaption ? 15 : 8.5
        let ink = locked ? MedalPalette.dim.ink : inks.ink
        return ZStack {
            if !compact {
                MedalGlyphShape(family: f)
                    .fill(ink.opacity(0.85))
                    .frame(width: 11 * u, height: 11 * u)
                    .position(x: size / 2, y: cy - fs * 0.5 - 5.5 * u)
            }
            if spec.earned && size >= 64 {
                numeral(fs, width: lay.width * size)
                    .foregroundStyle(Color.white.opacity(0.30))
                    .position(x: size / 2, y: cy + 1 * u)
            }
            numeral(fs, width: lay.width * size)
                .foregroundStyle(ink)
                .position(x: size / 2, y: cy)
            if showsCaption, let caption = spec.caption {
                Text(caption)
                    .font(.system(size: 6.2 * u, weight: .heavy))
                    .tracking(0.7 * u)
                    .foregroundStyle(ink.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: lay.width * size)
                    .position(x: size / 2, y: cy + fs * 0.36 + 6.5 * u)
            }
            if !compact && spec.rungs > 1 {
                pips(ink: ink, u: u)
                    .position(x: size / 2, y: cy + fs * 0.36 + pipGap * u)
            }
        }
        .frame(width: size, height: size)
    }

    /// The numeral in the app's compressed figures, cut to fit the face.
    private func numeral(_ fs: CGFloat, width: CGFloat) -> some View {
        Text(spec.numeral)
            .font(.numeral(fs, .heavy))
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .frame(width: width, height: fs * 1.05)
    }

    /// One pip per rung: filled up to this one, hollow above it.
    private func pips(ink: Color, u: CGFloat) -> some View {
        HStack(spacing: 2 * u) {
            ForEach(0..<spec.rungs, id: \.self) { i in
                if i < spec.rung {
                    Circle().fill(ink).frame(width: 3 * u, height: 3 * u)
                } else {
                    Circle().stroke(ink.opacity(0.7), lineWidth: 0.7 * u).frame(width: 2.4 * u, height: 2.4 * u)
                        .frame(width: 3 * u, height: 3 * u)
                }
            }
        }
    }
}

// MARK: - The two families' medals

/// A lift badge's medal. The name and initialiser are what Home's weekly
/// recap and Profile call; the drawing is the shared kit.
struct LiftMedal: View {
    let badge: LiftBadge
    var size: CGFloat = 64
    var showsProgress = true

    var body: some View {
        Medal(spec: badge.spec, size: size, showsProgress: showsProgress)
    }
}

/// A step award's medal, in the same kit as the lift badges.
struct StepMedal: View {
    let award: StepAward
    var size: CGFloat = 64

    var body: some View {
        Medal(spec: award.spec, size: size)
    }
}
