import SwiftUI

// MARK: - The mark

/// The app icon's mark (ios/Scripts/app-icon/owner/mark.py, variant S: 11°,
/// three plates and the B), in its 1024 tile units, as the splash and
/// onboarding draw it. `plates` lists the far plate first and the one
/// nearest the B last, the order they travel in (the nearest lands first).
nonisolated enum LoadedMark {
    private static let plateData = [
        "M149.43,370.26 Q151.47,359.79 162.13,359.79 L220.79,359.79 Q231.45,359.79 229.41,370.26 L178.84,630.46 Q176.80,640.93 166.14,640.93 L107.48,640.93 Q96.82,640.93 98.86,630.46 Z",
        "M278.09,319.36 Q280.12,308.89 290.79,308.89 L351.86,308.89 Q362.52,308.89 360.49,319.36 L290.12,681.36 Q288.09,691.83 277.43,691.83 L216.35,691.83 Q205.69,691.83 207.72,681.36 Z",
        "M409.16,268.46 Q411.20,258.00 421.86,258.00 L492.63,258.00 Q503.29,258.00 501.26,268.46 L411.11,732.26 Q409.07,742.72 398.41,742.72 L327.64,742.72 Q316.97,742.72 319.01,732.26 Z",
    ]
    private static let bData = "M540.41,266.56 Q542.07,258.00 550.80,258.00 L803.83,258.00 Q809.64,258.00 813.34,262.48 L891.84,357.72 Q895.54,362.21 894.43,367.92 L882.61,428.73 Q881.50,434.44 876.75,437.79 L809.88,484.89 Q805.12,488.24 809.00,492.58 L855.39,544.50 Q859.27,548.83 858.16,554.54 L840.02,647.82 Q838.91,653.53 834.65,657.49 L746.83,738.77 Q742.57,742.72 736.75,742.72 L456.58,742.72 Q447.85,742.72 449.52,734.16 L471.72,619.93 Q473.39,611.36 482.11,611.36 L697.33,611.36 Q711.87,611.36 714.65,597.09 L722.48,556.81 Q725.25,542.53 710.71,542.53 L495.49,542.53 Q486.76,542.53 488.43,533.97 L506.77,439.61 Q508.44,431.04 517.16,431.04 L727.05,431.04 Q741.59,431.04 744.36,416.77 L751.06,382.30 Q753.84,368.03 739.30,368.03 L529.41,368.03 Q520.68,368.03 522.35,359.46 Z"

    /// Far, middle and near plate, then the B.
    static let pieces: [Path] = plateData.map(SVGPath.parse) + [SVGPath.parse(bData)]
    /// The mark's bounds, in tile units.
    static let bounds = CGRect(x: 96.82, y: 258.0, width: 798.72, height: 484.72)
    static var aspect: CGFloat { bounds.height / bounds.width }
    /// The deepest point of the B's bottom bar, where the splash's zoom aims.
    static let aim = CGPoint(x: 610, y: 677)

    /// The mark at scale `k` (points per tile unit), with tile point
    /// `anchor` put at `at`; each piece moved sideways by its offset
    /// (tile units: far, middle, near plate, the B).
    static func path(k: CGFloat, anchor: CGPoint, at: CGPoint, offsets: [CGFloat]) -> Path {
        var out = Path()
        for (i, piece) in pieces.enumerated() {
            let off = i < offsets.count ? offsets[i] : 0
            let t = CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: at.x + (off - anchor.x) * k, ty: at.y - anchor.y * k)
            out.addPath(piece.applying(t))
        }
        return out
    }
}

/// The mark filling its frame (width), plates where `plates` puts them.
nonisolated struct LoadedMarkShape: Shape {
    var plates: [CGFloat] = [0, 0, 0, 0]

    func path(in rect: CGRect) -> Path {
        let k = rect.width / LoadedMark.bounds.width
        return LoadedMark.path(k: k, anchor: LoadedMark.bounds.origin, at: rect.origin, offsets: plates)
    }
}

// MARK: - The icon field

/// One equipment glyph of the splash's faint field.
nonisolated struct FieldIcon: Sendable {
    let x: CGFloat
    let y: CGFloat
    let kind: EquipmentGlyph.Kind
    /// 0 inside the clear zone round the mark and under the status bar, 1 in the open.
    let clear: CGFloat
    /// Distance from the mark, and that over the farthest.
    let d: CGFloat
    var dn: CGFloat = 0
}

/// Bruut's own equipment glyphs as a faint field (DESIGN.md "Splash"): a
/// staggered grid 68 pt apart, rows 62.6 pt apart, odd rows half a step
/// over, leaning 11° like the wordmark, kinds picked by a hash so no
/// column repeats, nothing inside an ellipse 125 × 85 round the mark.
enum IconField {
    static let kinds: [EquipmentGlyph.Kind] = {
        let all = EquipmentGlyph.Kind.allCases
        return all.indices.map { all[($0 * 8) % all.count] }
    }()

    static func layout(size: CGSize, mark: CGPoint, clear: CGSize = CGSize(width: 125, height: 85),
                       top: CGFloat = 46, gap: CGFloat = 68) -> [FieldIcon] {
        var out: [FieldIcon] = []
        let tn = tan(11 * CGFloat.pi / 180)
        let rowH = gap * 0.92
        var r = 0
        while 24 + CGFloat(r) * rowH < size.height + gap / 2 {
            let y = 24 + CGFloat(r) * rowH
            for c in -6..<16 {
                let x = 14 + CGFloat(c) * gap + CGFloat(r % 2) * gap / 2 - (y - mark.y - 8) * tn
                if x < -gap * 0.4 || x > size.width + gap * 0.4 { continue }
                var h = (UInt32(bitPattern: Int32(c + 40)) &* 73_856_093) ^ (UInt32(bitPattern: Int32(r + 7)) &* 19_349_663)
                h ^= h >> 13
                h = h &* 1_274_126_177
                let kind = kinds[Int(h % UInt32(kinds.count))]
                let e = hypot((x - mark.x) / clear.width, (y - mark.y) / clear.height)
                let open = min(1, max(0, (e - 1.05) / 0.5)) * min(1, max(0, (y - top) / 24))
                out.append(FieldIcon(x: x, y: y, kind: kind, clear: open, d: hypot(x - mark.x, y - mark.y)))
            }
            r += 1
        }
        let far = max(1, out.map(\.d).max() ?? 1)
        for i in out.indices { out[i].dn = out[i].d / far }
        return out
    }

    /// One glyph, outline only, at stroke 1.7 on the 24 grid.
    static func draw(_ ctx: inout GraphicsContext, kind: EquipmentGlyph.Kind, at p: CGPoint, size: CGFloat, alpha: Double) {
        guard alpha > 0.002 else { return }
        let rect = CGRect(x: p.x - size / 2, y: p.y - size / 2, width: size, height: size)
        ctx.stroke(EquipmentGlyph(kind: kind).path(in: rect), with: .color(Color.white.opacity(alpha)),
                   style: StrokeStyle(lineWidth: 1.7 * size / 24, lineCap: .round, lineJoin: .round))
    }
}

// MARK: - Dot pictures

/// One shape of a dot picture: lit (full colour), fill (42%), dim (20%),
/// or cut (no dots).
nonisolated struct DotShape: Sendable {
    enum Tone: Sendable { case lit, duo, dim, cut }
    let path: Path
    let tone: Tone
}

/// The halftone pictures in the step's colour (the plates, the week, the
/// rack or hex dumbbell, a heartbeat): a hex grid of dots wherever a shape
/// is, lit dots big and full, the fill at 42%, the rest small at 20%, a
/// little bigger towards the light. Worked out once per picture.
enum DotArt {
    struct Dots {
        var lit = Path()
        var duo = Path()
        var dim = Path()
    }

    private static var cache: [String: Dots] = [:]

    static func dots(key: String, size: CGSize, step: CGFloat, shapes: () -> [DotShape]) -> Dots {
        let id = "\(key)|\(Int(size.width))x\(Int(size.height))|\(step)"
        if let hit = cache[id] { return hit }
        let list = shapes()
        let bounds = list.map { $0.path.boundingRect }
        var out = Dots()
        var y = step / 2
        var odd = false
        while y < size.height {
            var x = odd ? step : step / 2
            while x < size.width {
                let p = CGPoint(x: x, y: y)
                var tone: DotShape.Tone?
                for i in list.indices.reversed() where bounds[i].contains(p) && list[i].path.contains(p) {
                    tone = list[i].tone
                    break
                }
                if let tone, tone != .cut {
                    let light = 0.86 + 0.14 * cos((x / size.width - 0.4) * 2.4)
                    let share: CGFloat = tone == .lit ? 0.44 : (tone == .duo ? 0.4 : 0.33)
                    let r = step * share * light
                    let dot = CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
                    switch tone {
                    case .lit: out.lit.addEllipse(in: dot)
                    case .duo: out.duo.addEllipse(in: dot)
                    default: out.dim.addEllipse(in: dot)
                    }
                }
                x += step
            }
            y += step * 0.866
            odd.toggle()
        }
        if cache.count > 24 { cache.removeAll() }
        cache[id] = out
        return out
    }

    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }

    /// A bar with three plates, `lit` of them earned (experience). 340 × 132.
    static func plates(lit: Int, size: CGSize = CGSize(width: 340, height: 132)) -> [DotShape] {
        let h = size.height, cy = h / 2
        var out: [DotShape] = [box(18, cy - 7, 84, 14, 5), box(116, cy - 7, 140, 14, 5), box(100, cy - 26, 16, 52, 5),
                               box(250, cy - 7, 72, 14, 5), box(314, cy - 18, 12, 36, 4)].map { DotShape(path: $0, tone: .lit) }
        let plates: [(CGFloat, CGFloat, CGFloat)] = [(124, 40, h - 4), (172, 36, h - 30), (216, 30, h - 56)]
        for (i, p) in plates.enumerated() {
            let on = i < lit
            out.append(DotShape(path: box(p.0, cy - p.2 / 2, p.1, p.2, 12), tone: on ? .lit : .dim))
            if on { out.append(DotShape(path: box(p.0 + p.1 / 2 - 2, cy - p.2 / 2 + 12, 4, p.2 - 24, 2), tone: .cut)) }
        }
        return out
    }

    /// A power rack with a loaded bar (the gym). 300 × 150.
    static func rack(size: CGSize = CGSize(width: 300, height: 150)) -> [DotShape] {
        let h = size.height
        var out: [DotShape] = [box(76, 4, 14, h - 14, 5), box(210, 4, 14, h - 14, 5), box(76, 4, 148, 12, 5), box(44, h - 16, 212, 12, 5),
                               box(90, 56, 14, 16, 4), box(196, 56, 14, 16, 4), box(6, 46, 288, 11, 5)].map { DotShape(path: $0, tone: .lit) }
        let plates: [(CGFloat, CGFloat, CGFloat)] = [(24, 26, 92), (54, 18, 68), (250, 18, 68), (276, 26, 92)]
        for p in plates {
            out.append(DotShape(path: box(p.0 - p.1 / 2, 51 - p.2 / 2, p.1, p.2, 9), tone: .lit))
            out.append(DotShape(path: box(p.0 - p.1 / 2 + 7, 51 - p.2 / 2 + 7, p.1 - 14, p.2 - 14, 4), tone: .duo))
        }
        return out
    }

    /// The week: training days tall, rest days low. 340 × 164.
    static func week(_ pattern: String, size: CGSize = CGSize(width: 340, height: 164)) -> [DotShape] {
        let w: CGFloat = 34
        let g = (size.width - 40 - 7 * w) / 6
        return Array(pattern.prefix(7)).enumerated().map { i, p in
            let rest = p == "-"
            let h: CGFloat = rest ? 22 : size.height - 28
            return DotShape(path: box(20 + CGFloat(i) * (w + g), size.height - 24 - h, w, h, 10), tone: rest ? .dim : .lit)
        }
    }

    /// One onboarding icon, every part lit, its details cut. 260 × 108.
    static func glyph(_ icon: ObIcon, size: CGSize = CGSize(width: 260, height: 108)) -> [DotShape] {
        let data = ObIconSet.data(icon)
        let s = (size.height - 8) / 20
        let t = CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: size.width / 2 - 12 * s, ty: size.height / 2 - 12 * s - 1)
        var out: [DotShape] = []
        for l in data.layers {
            let p = SVGPath.parse(l.d)
            let shape = l.width.map { p.strokedPath(StrokeStyle(lineWidth: $0, lineCap: .butt, lineJoin: .round)) } ?? p
            out.append(DotShape(path: shape.applying(t), tone: .lit))
        }
        for c in data.cuts {
            let p = SVGPath.parse(c.d)
            let shape = c.width.map { p.strokedPath(StrokeStyle(lineWidth: $0 * 1.4, lineCap: .round, lineJoin: .round)) } ?? p
            out.append(DotShape(path: shape.applying(t), tone: .cut))
        }
        return out
    }

    /// A week of sleep with a heartbeat across it (Apple Health). 340 × 118.
    static func heartbeat(size: CGSize = CGSize(width: 340, height: 118)) -> [DotShape] {
        let nights: [CGFloat] = [6.9, 7.6, 5.8, 7.2, 8.1, 7.0, 7.4]
        let w: CGFloat = 26
        let W = size.width, H = size.height
        let g = (W - 40 - 7 * w) / 6
        var out: [DotShape] = nights.enumerated().map { i, v in
            let h = v / 9 * (H - 30)
            return DotShape(path: box(20 + CGFloat(i) * (w + g), H - h, w, h, 8), tone: .dim)
        }
        let y = H * 0.42
        let pts: [CGPoint] = [CGPoint(x: 0, y: y), CGPoint(x: W * 0.3, y: y), CGPoint(x: W * 0.36, y: y - H * 0.22),
                              CGPoint(x: W * 0.44, y: y + H * 0.38), CGPoint(x: W * 0.52, y: y - H * 0.4),
                              CGPoint(x: W * 0.58, y: y + H * 0.12), CGPoint(x: W * 0.63, y: y), CGPoint(x: W, y: y)]
        var line = Path()
        line.addLines(pts)
        out.append(DotShape(path: line.strokedPath(StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round)), tone: .lit))
        return out
    }
}

/// A dot picture at its own size, in one colour.
struct DotPicture: View {
    let key: String
    let size: CGSize
    var step: CGFloat = 4.2
    let colour: Color
    let shapes: () -> [DotShape]

    var body: some View {
        let dots = DotArt.dots(key: key, size: size, step: step, shapes: shapes)
        Canvas { ctx, _ in
            ctx.fill(dots.dim, with: .color(colour.opacity(0.2)))
            ctx.fill(dots.duo, with: .color(colour.opacity(0.42)))
            ctx.fill(dots.lit, with: .color(colour))
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}
