import SwiftUI
import CoreText

// MARK: - The medal kit
//
// One badge system for the whole app (design/bruut-ahead/DESIGN.md,
// "Badges: medals"): every badge, lift or step, is a spun coin struck in
// metal. One light, top-left, on every medal; no glow. Each layer is the
// family's outline scaled about its centre:
//
//   1. rim (1.00): the turned edge, an angular "bow-tie" of the metal's
//      ramp, brightest at 300° and opposite, with fine streaks, and a 135°
//      sheen over it
//   2. outer chamfer: a 1 px edge, lit top-left, deep bottom-right
//   3. groove (0.835 to 0.79), recessed, its walls dark top-left and light
//      bottom-right
//   4. face (0.79): the spun face, brightest at 315° and opposite, fine
//      turning rings, a soft-light sheen and a fine grain. Platinum has a
//      mirror face and a second bead instead.
//   5. the number, struck in, centred on its ink (CoreText outlines)
//   6. in progress: a white track and arc on 0.92
//
// The family is the shape:
//
// | Family    | Shape                         | Used for                              |
// |-----------|-------------------------------|---------------------------------------|
// | `record`  | a hanging medal on a peg tab  | records (always gold)                 |
// | `plate`   | round                         | barbell loads: 135, 225, 315, 405     |
// | `hex`     | a hex                         | dumbbell loads: 25s to 100s           |
// | `shield`  | a heater shield               | lifts against your body weight        |
// | `flame`   | a flame-tipped coin           | weeks on target, step-goal runs       |
// | `octagon` | an octagon                    | lifetime totals: workouts, lb, steps  |
// | `rosette` | a rosette with ribbon tails   | one big day of steps                  |
// | `marker`  | a swallowtail banner          | distance on foot                      |
//
// Metals: each ladder climbs steel, bronze, silver, with platinum at the
// top. Gold is only ever a record. Locked is a gunmetal blank; in progress
// is the same blank with a white arc.

/// The silhouette a badge is drawn in. See the table above.
nonisolated enum MedalFamily: String, CaseIterable, Hashable, Sendable {
    case record, plate, hex, shield, flame, octagon, rosette, marker
}

/// What a badge is made of once earned.
nonisolated enum MedalMetal: Int, CaseIterable, Comparable, Hashable, Sendable {
    case steel, bronze, silver, platinum, gold

    static func < (a: MedalMetal, b: MedalMetal) -> Bool { a.rawValue < b.rawValue }

    var name: String {
        switch self {
        case .steel: "Steel"
        case .bronze: "Bronze"
        case .silver: "Silver"
        case .platinum: "Platinum"
        case .gold: "Gold"
        }
    }

    /// The ladder's metals, bottom to top. Gold isn't one: it's records.
    static let ladderMetals: [MedalMetal] = [.steel, .bronze, .silver, .platinum]

    /// The metal for rung `rung` (from 1) of a ladder of `rungs`: platinum
    /// only at the top; below it steel, bronze, silver, with short ladders
    /// skipping the bottom (two rungs: silver, platinum; three: bronze,
    /// silver, platinum; four: steel, bronze, silver, platinum; longer ones
    /// share them out).
    static func ladder(_ rung: Int, of rungs: Int) -> MedalMetal {
        let rungs = max(1, rungs)
        let rung = min(max(1, rung), rungs)
        if rung == rungs { return .platinum }
        let lower = rungs - 1
        let metals: [MedalMetal] = [.steel, .bronze, .silver]
        if lower <= 3 { return metals[3 - lower + rung - 1] }
        return metals[min(2, (rung - 1) * 3 / lower)]
    }
}

/// Earned, on its way, or not started.
nonisolated enum MedalState: Hashable, Sendable {
    case earned
    /// 0 to 1, drawn as an arc on the face's edge.
    case progress(Double)
    case locked
}

/// Everything the art needs: the family, the metal it is (or will be),
/// the state and the numeral.
nonisolated struct MedalSpec: Hashable, Sendable {
    var family: MedalFamily
    var metal: MedalMetal
    var state: MedalState
    /// "315", "20K", "26.2". Four characters at most reads best.
    var numeral: String
    /// Kept for the share card and older callers; never drawn on the medal.
    var caption: String? = nil
    var rung: Int = 1
    var rungs: Int = 1

    var earned: Bool { state == .earned }
}

// MARK: - Colour ramps

/// An sRGB colour as numbers, so ramps can be mixed off the main actor.
nonisolated struct MetalRGB: Hashable, Sendable {
    let r: Double
    let g: Double
    let b: Double

    init(_ hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    func mix(_ o: MetalRGB, _ t: Double) -> MetalRGB {
        MetalRGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t)
    }

    func color(_ opacity: Double = 1) -> Color { Color(red: r, green: g, blue: b).opacity(opacity) }
}

/// One metal's ramp, deep to high, and the struck numeral's fill.
nonisolated struct MetalRamp: Hashable, Sendable {
    let deep: MetalRGB
    let dark: MetalRGB
    let mid: MetalRGB
    let light: MetalRGB
    let high: MetalRGB
    let numeral: MetalRGB

    /// The ramp at `v`, 0 (deep) to 1 (high).
    func at(_ v: Double) -> MetalRGB {
        let x = min(1, max(0, v)) * 4
        let tones = [deep, dark, mid, light, high]
        let i = min(3, Int(x))
        return tones[i].mix(tones[i + 1], x - Double(i))
    }

    static let steel = MetalRamp(deep: .init(0x1C232B), dark: .init(0x46515E), mid: .init(0x7C8897),
                                 light: .init(0xB6C0CC), high: .init(0xEEF3F8), numeral: .init(0x4F5A68))
    static let bronze = MetalRamp(deep: .init(0x2B1205), dark: .init(0x6B3717), mid: .init(0xA8643A),
                                  light: .init(0xDC9D6E), high: .init(0xFFD8B8), numeral: .init(0x74401C))
    static let silver = MetalRamp(deep: .init(0x34373C), dark: .init(0x80868E), mid: .init(0xBCC1C7),
                                  light: .init(0xE4E6EA), high: .init(0xFFFFFF), numeral: .init(0x858B93))
    static let platinum = MetalRamp(deep: .init(0x252A31), dark: .init(0x6C747E), mid: .init(0xC9CED4),
                                    light: .init(0xF3F5F7), high: .init(0xFFFFFF), numeral: .init(0x7A828C))
    static let gold = MetalRamp(deep: .init(0x432905), dark: .init(0x946112), mid: .init(0xD79E30),
                                light: .init(0xF6CB66), high: .init(0xFFF2C6), numeral: .init(0x9A6614))
    /// The blank: locked and in progress.
    static let gunmetal = MetalRamp(deep: .init(0x08090A), dark: .init(0x131416), mid: .init(0x1D1F22),
                                    light: .init(0x2A2C30), high: .init(0x3D4046), numeral: .init(0x1B1D20))

    static func of(_ metal: MedalMetal) -> MetalRamp {
        switch metal {
        case .steel: steel
        case .bronze: bronze
        case .silver: silver
        case .platinum: platinum
        case .gold: gold
        }
    }
}

/// The metals as plain swatches (the key on the badges page).
enum MedalPalette {
    static func swatch(_ metal: MedalMetal) -> Color { MetalRamp.of(metal).light.color() }
}

// MARK: - The spin

/// The angular gradients of the rim and the face: 60 stops, one every 6°,
/// measured clockwise from 12 o'clock.
nonisolated enum MedalSpin {
    /// - Parameters:
    ///   - peak: where it's brightest, in degrees from 12 o'clock; the
    ///     opposite lobe is `back` as bright.
    ///   - lo, hi: the darkest and brightest points on the ramp.
    static func stops(_ ramp: MetalRamp, peak: Double, lo: Double, hi: Double, back: Double,
                      jitter: Double, seed: UInt32) -> [Gradient.Stop] {
        var out: [Gradient.Stop] = []
        var state = seed &* 2_654_435_761 &+ 12_345
        var first: Color?
        for i in 0...60 {
            if i == 60, let first {
                out.append(Gradient.Stop(color: first, location: 1))
                break
            }
            let deg = Double(i) * 6
            let c = cos((deg - peak) * Double.pi / 180)
            let lobe = c >= 0 ? c : -c * back
            let shaped = pow(lobe, 1.7)
            state = state &* 1_103_515_245 &+ 12_345
            let noise = Double((state >> 8) & 0xFFFF) / 65_535 - 0.5
            let v = lo + (hi - lo) * shaped + noise * 2 * jitter
            let color = ramp.at(v).color()
            if i == 0 { first = color }
            out.append(Gradient.Stop(color: color, location: deg / 360))
        }
        return out
    }

    static func rim(_ ramp: MetalRamp) -> [Gradient.Stop] {
        stops(ramp, peak: 300, lo: 0.20, hi: 0.97, back: 0.70, jitter: 0.035, seed: 7)
    }

    static func face(_ ramp: MetalRamp) -> [Gradient.Stop] {
        stops(ramp, peak: 315, lo: 0.32, hi: 1.0, back: 0.82, jitter: 0.03, seed: 31)
    }
}

/// The rim and face stops, worked out once per metal.
enum MedalStops {
    private static var rims: [MetalRamp: [Gradient.Stop]] = [:]
    private static var faces: [MetalRamp: [Gradient.Stop]] = [:]

    static func rim(_ ramp: MetalRamp) -> [Gradient.Stop] {
        if let hit = rims[ramp] { return hit }
        let made = MedalSpin.rim(ramp)
        rims[ramp] = made
        return made
    }

    static func face(_ ramp: MetalRamp) -> [Gradient.Stop] {
        if let hit = faces[ramp] { return hit }
        let made = MedalSpin.face(ramp)
        faces[ramp] = made
        return made
    }
}

// MARK: - Geometry

/// Each family's outline in a square, from 12 o'clock clockwise, so a
/// trimmed copy draws progress from the top. Pure geometry, in the 100 box
/// of the spec.
nonisolated enum MedalGeometry {
    /// The family's centre in the 100 box and the room the number has
    /// (its inscribed radius), and how much wider than the round room the
    /// number may run.
    static func room(_ f: MedalFamily) -> (cx: CGFloat, cy: CGFloat, radius: CGFloat, wide: CGFloat) {
        switch f {
        case .plate: (50, 50, 47, 1)
        case .record: (50, 57, 41, 1)
        case .hex: (50, 50, 41, 1)
        case .octagon: (50, 50, 45, 1)
        case .shield: (50, 47, 37, 1)
        case .flame: (50, 62, 34, 1)
        case .rosette: (50, 41, 36, 1.12)
        case .marker: (50, 42, 37, 1.3)
        }
    }

    /// The family's centre in a square `box`.
    static func centre(_ f: MedalFamily, in box: CGRect) -> CGPoint {
        let r = room(f)
        return CGPoint(x: box.minX + r.cx / 100 * box.width, y: box.minY + r.cy / 100 * box.height)
    }

    /// The square a shape of `rect` draws its medal in.
    static func box(_ rect: CGRect) -> CGRect {
        let s = min(rect.width, rect.height)
        return CGRect(x: rect.midX - s / 2, y: rect.midY - s / 2, width: s, height: s)
    }

    static func outline(_ f: MedalFamily, in r: CGRect) -> Path {
        func pt(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: r.minX + u * r.width, y: r.minY + v * r.height) }
        var p = Path()
        switch f {
        case .plate:
            arc(&p, centre: pt(0.5, 0.5), radius: r.width * 0.47, from: 0, to: 1, move: true)
        case .record:
            arc(&p, centre: pt(0.5, 0.57), radius: r.width * 0.41, from: 0, to: 1, move: true)
        case .octagon:
            let c = pt(0.5, 0.5), rad = r.width * 0.49
            p.move(to: CGPoint(x: c.x, y: c.y - rad * CGFloat(cos(Double.pi / 8))))
            for i in 0..<8 {
                let a = (Double(i) + 0.5) / 8 * 2 * Double.pi
                p.addLine(to: CGPoint(x: c.x + rad * CGFloat(sin(a)), y: c.y - rad * CGFloat(cos(a))))
            }
        case .hex:
            let c = pt(0.5, 0.5), rad = r.width * 0.49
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

/// A family's outline scaled about its centre: the rim (1), the groove
/// (0.835), the face (0.79), the bead (0.912) and the progress arc (0.92).
nonisolated struct MedalBand: Shape {
    var family: MedalFamily
    var scale: CGFloat = 1

    func path(in rect: CGRect) -> Path {
        let box = MedalGeometry.box(rect)
        let c = MedalGeometry.centre(family, in: box)
        let base = MedalGeometry.outline(family, in: box)
        guard scale != 1 else { return base }
        let t = CGAffineTransform(translationX: c.x, y: c.y)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -c.x, y: -c.y)
        return base.applying(t)
    }
}

/// The record medal's peg tab, with its hole cut through (even-odd fill).
nonisolated struct MedalTabShape: Shape {
    func path(in rect: CGRect) -> Path {
        let b = MedalGeometry.box(rect)
        let s = b.width / 100
        var p = Path()
        p.addRoundedRect(in: CGRect(x: b.minX + 39 * s, y: b.minY + 4 * s, width: 22 * s, height: 20 * s),
                         cornerSize: CGSize(width: 4 * s, height: 4 * s))
        p.addEllipse(in: CGRect(x: b.minX + (50 - 3.6) * s, y: b.minY + (12.5 - 3.6) * s, width: 7.2 * s, height: 7.2 * s))
        return p
    }
}

/// The rosette's two ribbon tails, hanging behind it.
nonisolated struct MedalTailShape: Shape {
    var right = false

    func path(in rect: CGRect) -> Path {
        let b = MedalGeometry.box(rect)
        let s = b.width / 100
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: b.minX + (right ? 100 - x : x) * s, y: b.minY + y * s)
        }
        var p = Path()
        p.move(to: pt(37, 60)); p.addLine(to: pt(27, 97)); p.addLine(to: pt(35.5, 91.5))
        p.addLine(to: pt(42, 98)); p.addLine(to: pt(52, 64))
        p.closeSubpath()
        return p
    }
}

// MARK: - The number

/// A numeral's outline from Unbounded Bold's own glyphs (CoreText), with
/// the font's kerning and −30/1000 em tracking, at 100 pt, y down.
nonisolated enum NumeralOutline {
    static func path(_ text: String) -> Path {
        let font = CTFontCreateWithName(AheadFontName.bold as CFString, 100, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): -3.0,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        let out = CGMutablePath()
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else { return Path() }
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            let dict = CTRunGetAttributes(run) as NSDictionary
            var runFont = font
            if let v = dict[kCTFontAttributeName as String] {
                runFont = v as! CTFont
            }
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
            for i in 0..<count {
                guard let g = CTFontCreatePathForGlyph(runFont, glyphs[i], nil) else { continue }
                let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: positions[i].x, ty: -positions[i].y)
                out.addPath(g, transform: flip)
            }
        }
        return Path(out)
    }
}

/// The font's PostScript name, readable off the main actor.
nonisolated enum AheadFontName {
    static let bold = "Unbounded-Bold"
}

/// The number on the face, centred on its ink (its real bounds, not the
/// font box) at the family's centre, sized by digit count against the
/// face's room D = 2 × inscribed radius × 0.79.
nonisolated struct MedalNumeralShape: Shape {
    var text: String
    var family: MedalFamily

    /// The largest ink height and width for a count of digits, as
    /// fractions of D.
    static func limits(digits: Int) -> (height: CGFloat, width: CGFloat) {
        switch digits {
        case ...1: (0.46, 0.62)
        case 2: (0.42, 0.60)
        case 3: (0.38, 0.66)
        default: (0.31, 0.70)
        }
    }

    func path(in rect: CGRect) -> Path {
        let box = MedalGeometry.box(rect)
        let room = MedalGeometry.room(family)
        let c = MedalGeometry.centre(family, in: box)
        let d = 2 * room.radius / 100 * box.width * 0.79
        let glyphs = NumeralOutline.path(text)
        let b = glyphs.boundingRect
        guard b.width > 0, b.height > 0 else { return Path() }
        let digits = text.filter { $0.isNumber || $0.isLetter }.count
        let lim = Self.limits(digits: digits)
        let k = min(lim.height * d / b.height, lim.width * room.wide * d / b.width)
        let t = CGAffineTransform(translationX: c.x, y: c.y)
            .scaledBy(x: k, y: k)
            .translatedBy(x: -b.midX, y: -b.midY)
        return glyphs.applying(t)
    }
}

// MARK: - Grain

/// A small tile of fine noise for the face, made once.
enum MedalGrain {
    static let image: Image? = {
        let side = 70
        var bytes = [UInt8](repeating: 0, count: side * side)
        var state: UInt32 = 2_463_534_242
        for i in bytes.indices {
            state ^= state << 13
            state ^= state >> 17
            state ^= state << 5
            bytes[i] = UInt8(truncatingIfNeeded: 64 + Int(state % 128))
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
                               space: CGColorSpaceCreateDeviceGray(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return nil }
        return Image(decorative: cg, scale: 3)
    }()
}

// MARK: - The medal

/// One badge as a spun-coin medal, from its spec. Fixed-size art, hidden
/// from VoiceOver: the cell or sheet around it says what it is.
struct Medal: View {
    let spec: MedalSpec
    var size: CGFloat = 64
    /// Draws the progress arc. Off where the number is said beside the
    /// medal anyway.
    var showsProgress = true
    @Environment(\.displayScale) private var displayScale

    private var progress: Double? {
        if case .progress(let p) = spec.state, p > 0 { return min(1, p) }
        return nil
    }

    private var ramp: MetalRamp { spec.earned ? MetalRamp.of(spec.metal) : MetalRamp.gunmetal }
    private var mirror: Bool { spec.earned && spec.metal == .platinum }

    var body: some View {
        let f = spec.family
        let room = MedalGeometry.room(f)
        let centre = UnitPoint(x: room.cx / 100, y: room.cy / 100)
        let px = max(0.5, 1 / max(1, displayScale))
        let hairline = max(px, size * 0.009)
        ZStack {
            behind
            // 1. Rim, with its sheen.
            MedalBand(family: f)
                .fill(AngularGradient(stops: MedalStops.rim(ramp), center: centre,
                                      startAngle: .degrees(-90), endAngle: .degrees(270)))
            MedalBand(family: f).fill(Self.sheen(0.22, 0.28))
            // 2. Outer chamfer.
            MedalBand(family: f)
                .stroke(LinearGradient(stops: [.init(color: Color.white.opacity(0.85), location: 0),
                                               .init(color: Color.white.opacity(0), location: 0.45),
                                               .init(color: ramp.deep.color(), location: 1)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: hairline)
            // 3. The groove, recessed.
            MedalBand(family: f, scale: 0.835)
                .fill(LinearGradient(colors: [ramp.deep.mix(ramp.dark, 0.25).color(), ramp.deep.mix(ramp.dark, 0.6).color()],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            MedalBand(family: f, scale: 0.835).stroke(Self.wall(ramp), lineWidth: hairline)
            // 4. The face.
            face(centre: centre)
            MedalBand(family: f, scale: 0.79).stroke(Self.wall(ramp), lineWidth: hairline)
            if mirror {
                MedalBand(family: f, scale: 0.912).stroke(Color.white.opacity(0.85), lineWidth: hairline)
            }
            // 5. The number, struck in.
            numeral
            // 6. In progress.
            if let progress, showsProgress {
                let w = max(1.6, size * 0.032)
                MedalBand(family: f, scale: 0.92).stroke(Color.white.opacity(0.12), lineWidth: w)
                MedalBand(family: f, scale: 0.92).trim(from: 0, to: progress)
                    .stroke(Color.white.opacity(0.95), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: size, height: size)
        .compositingGroup()
        .shadow(color: Color.black.opacity(0.65), radius: size * 0.012, x: 0, y: size * 0.02)
        .accessibilityHidden(true)
    }

    /// The record's peg tab and the rosette's ribbon tails sit behind it.
    @ViewBuilder private var behind: some View {
        switch spec.family {
        case .record:
            MedalTabShape()
                .fill(LinearGradient(colors: [ramp.light.color(), ramp.dark.color(), ramp.mid.color()],
                                     startPoint: .leading, endPoint: .trailing),
                      style: FillStyle(eoFill: true))
            MedalTabShape().stroke(ramp.deep.color(0.8), lineWidth: max(0.5, size * 0.008))
        case .rosette:
            MedalTailShape()
                .fill(LinearGradient(colors: [ramp.mid.color(), ramp.dark.color()], startPoint: .top, endPoint: .bottom))
            MedalTailShape(right: true)
                .fill(LinearGradient(colors: [ramp.dark.color(), ramp.deep.color()], startPoint: .top, endPoint: .bottom))
        default:
            EmptyView()
        }
    }

    /// The spun face (or platinum's mirror), its turning rings, sheen and grain.
    private func face(centre: UnitPoint) -> some View {
        let f = spec.family
        let shape = MedalBand(family: f, scale: 0.79)
        return ZStack {
            if mirror {
                LinearGradient(stops: [.init(color: ramp.high.color(), location: 0),
                                       .init(color: ramp.light.color(), location: 0.40),
                                       .init(color: ramp.mid.color(), location: 0.66),
                                       .init(color: ramp.dark.color(), location: 0.69),
                                       .init(color: ramp.light.color(), location: 0.88),
                                       .init(color: ramp.mid.mix(ramp.light, 0.5).color(), location: 1)],
                               startPoint: UnitPoint(x: 0.43, y: 0), endPoint: UnitPoint(x: 0.57, y: 1))
            } else {
                AngularGradient(stops: MedalStops.face(ramp), center: centre,
                                startAngle: .degrees(-90), endAngle: .degrees(270))
                if size >= 40 { rings(centre: centre) }
            }
            Self.sheen(0.22, 0.28).blendMode(.softLight)
            if size >= 44, let grain = MedalGrain.image {
                grain.resizable(resizingMode: .tile)
                    .blendMode(.overlay)
                    .opacity(0.22)
            }
        }
        .clipShape(shape)
    }

    /// Fine turning rings: concentric white and black at 7%.
    private func rings(centre: UnitPoint) -> some View {
        let side = size
        let period = max(1.2 / max(1, displayScale) * 2, side * 0.02)
        let light = Color.white.opacity(0.07)
        let dark = Color.black.opacity(0.07)
        let cx = centre.x
        let cy = centre.y
        return Canvas { ctx, sz in
            let c = CGPoint(x: cx * sz.width, y: cy * sz.height)
            let maxR = max(sz.width, sz.height)
            var r = period / 2
            var k = 0
            while r < maxR {
                let rect = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
                ctx.stroke(Path(ellipseIn: rect), with: .color(k % 2 == 0 ? light : dark), lineWidth: period / 2)
                r += period / 2
                k += 1
            }
        }
    }

    /// The struck number: the metal's numeral colour, with a shadow on the
    /// top-left wall and a light catch on the bottom-right one.
    private var numeral: some View {
        let o = min(1.2, max(0.6, size * 0.012))
        let fill: Color
        let shadow: Double
        let catchLight: Double
        if spec.earned {
            let base = size < 50 ? ramp.numeral.mix(ramp.deep, 0.5) : ramp.numeral
            fill = base.color()
            shadow = 0.85
            catchLight = 0.75
        } else {
            fill = ramp.mid.mix(ramp.dark, 0.15).color()
            shadow = 0.45
            catchLight = 0.30
        }
        let deep = ramp.deep.color(shadow)
        let high = (spec.earned ? ramp.high : MetalRamp.gunmetal.high.mix(MetalRGB(0xFFFFFF), 0.25)).color(catchLight)
        return MedalNumeralShape(text: spec.numeral, family: spec.family)
            .fill(fill
                .shadow(.inner(color: deep, radius: 0, x: o, y: o))
                .shadow(.inner(color: high, radius: 0, x: -0.8 * o, y: -0.8 * o)))
    }

    /// The 135° sheen: white top-left, clear at 45%, black bottom-right.
    private static func sheen(_ white: Double, _ black: Double) -> LinearGradient {
        LinearGradient(stops: [.init(color: Color.white.opacity(white), location: 0),
                               .init(color: Color.white.opacity(0), location: 0.45),
                               .init(color: Color.black.opacity(black), location: 1)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// A recessed wall: dark top-left, light bottom-right.
    private static func wall(_ ramp: MetalRamp) -> LinearGradient {
        LinearGradient(colors: [Color.black.opacity(0.55), ramp.high.color(0.55)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - The two families' medals

/// A lift badge's medal. The name and initialiser are what Home's weekly
/// recap and Done call; the drawing is the shared kit.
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
