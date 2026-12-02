import SwiftUI
import UIKit

// Rendered equipment: one hex dumbbell, a loaded Olympic bar end and the
// gold record plate, all from the same Blender studio (materials, lights,
// colour) in ios/Scripts/equipment. The images are stills; numbers and text
// are drawn here, so any weight works. Geometry the views need (label
// panel, sleeve axis, text band) comes from the generated
// EquipmentGeometry.swift. If an image is missing, each view draws a plain
// token-coloured shape instead, so a naming slip can't blank the UI.
//
// No shadows or glow are added here: every highlight is in the render.

// MARK: - Motion

/// Shared timing and feel for physical equipment. Mechanical, not bouncy:
/// short travel, a small damped stop, one light haptic on the user's action.
enum EquipmentMotion {
    /// A plate sliding on or off the sleeve, about 0.3 s, settling with a
    /// small damped stop.
    static let plateSlide = Animation.spring(duration: 0.3, bounce: 0.12)
    /// A dumbbell lifting forward out of the rack when picked.
    static let select = Animation.spring(duration: 0.32, bounce: 0.1)
    /// The gold plate arriving: heavier, a little longer, one soft settle.
    static let award = Animation.spring(duration: 0.55, bounce: 0.18)
    /// Reduce Motion: a short cross-fade in place of travel.
    static let fade = Animation.easeOut(duration: 0.2)

    /// How far a plate travels on or off, as a fraction of the sleeve axis.
    static let plateTravel: CGFloat = 0.3
    /// How far a picked dumbbell lifts in a rack selector, in points.
    static let lift: CGFloat = 6

    /// The animation to run: none under UI tests, a fade under Reduce Motion.
    static func animation(_ base: Animation, reduceMotion: Bool) -> Animation? {
        if Motion.uiTesting { return nil }
        return reduceMotion ? fade : base
    }

    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)

    /// The light mechanical haptic: one rigid tap, a little firmer for a
    /// heavier plate. Follows the app's Haptics setting. Call it once, on the
    /// user's action (a plate change, a dumbbell picked), never per frame.
    static func clunk(_ weight: Double = 25) {
        guard Feel.hapticsOn, !Motion.uiTesting else { return }
        let intensity: CGFloat = weight >= 45 ? 0.75 : weight >= 25 ? 0.62 : weight >= 10 ? 0.5 : 0.4
        rigid.impactOccurred(intensity: intensity)
        rigid.prepare()
    }
}

// MARK: - Dumbbell

/// One rendered hex dumbbell with the weight engraved on the near head.
/// `pair` shows two side by side; `compact` is the rack-slot view (same
/// camera for every weight, so a row of them reads as a rack). Sizes to its
/// container at the render's aspect ratio (hero about 1.8:1, rack about 1.2:1).
struct DumbbellArtView: View {
    let weight: Int
    let unit: String
    let pair: Bool
    let compact: Bool

    init(weight: Int, unit: String = "lb", pair: Bool = false, compact: Bool = false) {
        self.weight = weight
        self.unit = unit
        self.pair = pair
        self.compact = compact
    }

    /// Head size class: up to 27 lb (12 kg) light, up to 62 lb (28 kg) medium.
    static func headClass(weight: Int, unit: String) -> EquipmentGeometry.HeadClass {
        let lb = unit.lowercased().hasPrefix("kg") ? Double(weight) * 2.20462 : Double(weight)
        return lb <= 27 ? .light : lb <= 62 ? .medium : .heavy
    }

    private var art: EquipmentGeometry.DumbbellArt {
        let view: EquipmentGeometry.DumbbellView = compact ? .rack : (pair ? .pair : .hero)
        return EquipmentGeometry.dumbbell(view, Self.headClass(weight: weight, unit: unit))
    }

    var body: some View {
        let art = self.art
        GeometryReader { geo in
            let size = geo.size
            let q = EquipmentProjection.points(art.quad, in: size)
            let w = (q[0].distance(to: q[1]) + q[3].distance(to: q[2])) / 2
            let h = (q[0].distance(to: q[3]) + q[1].distance(to: q[2])) / 2
            ZStack(alignment: .topLeading) {
                EquipmentImage(asset: art.asset) {
                    DumbbellFallback(quad: q)
                }
                .frame(width: size.width, height: size.height)
                if w > 1, h > 1 {
                    label(height: h)
                        .frame(width: w, height: h)
                        .projectionEffect(EquipmentProjection.map(width: w, height: h, to: q))
                }
            }
        }
        .aspectRatio(art.aspect, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pair ? "Pair of \(weight) \(spokenUnit) dumbbells" : "Dumbbell, \(weight) \(spokenUnit)")
        .accessibilityAddTraits(.isImage)
    }

    /// Paint-filled engraving: the number, and the unit under it on the
    /// hero and pair views.
    private func label(height h: CGFloat) -> some View {
        let depth = max(0.5, h * 0.02)
        return VStack(spacing: 0) {
            EngravedText(text: "\(weight)", font: .system(size: h * (compact ? 0.66 : 0.56), weight: .heavy).width(.condensed).italic(),
                         fill: Color(white: 0.74), depth: depth)
            if !compact {
                EngravedText(text: unit.uppercased(), font: .system(size: h * 0.18, weight: .bold).width(.condensed),
                             fill: Color(white: 0.62), depth: depth * 0.7)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.3)
        .padding(.horizontal, h * 0.04)
    }

    private var spokenUnit: String {
        switch unit.lowercased() {
        case "lb", "lbs": "pounds"
        case "kg", "kgs": "kilograms"
        default: unit
        }
    }
}

/// Token-coloured stand-in when a dumbbell image is missing: two heads and a
/// handle, the near head where the label goes.
private struct DumbbellFallback: View {
    let quad: [CGPoint]

    var body: some View {
        GeometryReader { geo in
            let xs = quad.map(\.x), ys = quad.map(\.y)
            let near = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
                .insetBy(dx: -geo.size.width * 0.04, dy: -geo.size.height * 0.08)
            let far = near.offsetBy(dx: -(near.minX - geo.size.width * 0.04), dy: -near.height * 0.12)
            ZStack(alignment: .topLeading) {
                Capsule().fill(Sprint.dim)
                    .frame(width: max(0, near.minX - far.maxX + 8), height: near.height * 0.2)
                    .offset(x: far.maxX - 4, y: (far.midY + near.midY) / 2 - near.height * 0.1)
                RoundedRectangle(cornerRadius: 6).fill(Sprint.s3)
                    .frame(width: far.width, height: far.height).offset(x: far.minX, y: far.minY)
                RoundedRectangle(cornerRadius: 6).fill(Sprint.s3)
                    .frame(width: near.width, height: near.height).offset(x: near.minX, y: near.minY)
            }
        }
    }
}

// MARK: - Barbell

/// A loaded Olympic bar end: shaft stub, shoulder, sleeve, the given plates
/// on one side and a lock collar. The caller passes the plates (the app's own
/// plate maths, heaviest first, inside out); this view never works them out.
/// When `perSide` changes, plates that stay don't move, removed plates slide
/// off the end, new ones slide on and the collar follows. Under Reduce
/// Motion they cross-fade. Sizes to its container at about 1.29:1.
///
/// No haptic fires here, since a data refresh can change the load too. Call
/// `EquipmentMotion.clunk(_:)` on the user's action.
struct BarbellLoadView: View {
    let perSide: [Double]
    let barWeight: Int
    let animated: Bool

    @State private var items: [PlateItem]
    @State private var nextID: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(perSide: [Double], barWeight: Int = 45, animated: Bool = true) {
        self.perSide = perSide
        self.barWeight = barWeight
        self.animated = animated
        let start = perSide.enumerated().map { PlateItem(id: $0.offset, weight: $0.element) }
        _items = State(initialValue: start)
        _nextID = State(initialValue: start.count)
    }

    /// Whole-number plates. Prefer the `[Double]` form: it carries 2.5s.
    @_disfavoredOverload
    init(perSide: [Int], barWeight: Int = 45, animated: Bool = true) {
        self.init(perSide: perSide.map(Double.init), barWeight: barWeight, animated: animated)
    }

    private typealias G = EquipmentGeometry.Bar

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let axis = CGVector(dx: (G.axisEnd.x - G.axisStart.x) * size.width,
                                dy: (G.axisEnd.y - G.axisStart.y) * size.height)
            let stack = Self.stack(items.map(\.weight))
            let travel = CGVector(dx: axis.dx * EquipmentMotion.plateTravel, dy: axis.dy * EquipmentMotion.plateTravel)
            ZStack(alignment: .topLeading) {
                BarLayerImage(layer: G.bar, size: size, along: 0, axis: axis, kind: .bar)
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    BarLayerImage(layer: Self.layer(for: item.weight), size: size,
                                  along: stack.positions[index], axis: axis, kind: .plate)
                        .transition(reduceMotion || !animated ? AnyTransition.opacity : .plateSlide(travel))
                }
                if !items.isEmpty {
                    BarLayerImage(layer: G.collar, size: size, along: stack.collar, axis: axis, kind: .collar)
                        .transition(.opacity)
                    // The sleeve beyond the collar sits in front of the plates'
                    // faces: the bar again, cut at the collar's outer face.
                    BarLayerImage(layer: G.bar, size: size, along: 0, axis: axis, kind: .sleeveFront)
                        .frame(width: size.width, height: size.height, alignment: .topLeading)
                        .mask(alignment: .topLeading) {
                            SleeveCut(size: size, axis: axis)
                                .offset(x: axis.dx * stack.end, y: axis.dy * stack.end)
                        }
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .aspectRatio(G.aspect, contentMode: .fit)
        // the shaft stub runs off the canvas's left edge: let it fall off
        // into the dark rather than end in a hard cut
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.07)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .onChange(of: perSide) { _, new in reload(new) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(perSide))
        .accessibilityAddTraits(.isImage)
    }

    private func reload(_ new: [Double]) {
        // Plates only come off the outside: the shared inner run stays put.
        let current = items.map(\.weight)
        var kept = 0
        while kept < min(current.count, new.count), abs(current[kept] - new[kept]) < 0.001 { kept += 1 }
        var next = Array(items.prefix(kept))
        var id = nextID
        for w in new.dropFirst(kept) {
            next.append(PlateItem(id: id, weight: w))
            id += 1
        }
        nextID = id
        if animated, let a = EquipmentMotion.animation(EquipmentMotion.plateSlide, reduceMotion: reduceMotion) {
            withAnimation(a) { items = next }
        } else {
            items = next
        }
    }

    /// "Barbell, 45, 25 and 10 per side", or "Barbell, just the bar".
    static func spoken(_ perSide: [Double]) -> String {
        let names = perSide.map(Plates.text)
        guard let last = names.last else { return "Barbell, just the bar" }
        let list = names.count == 1 ? last : names.dropLast().joined(separator: ", ") + " and " + last
        return "Barbell, \(list) per side"
    }

    /// The image for a plate weight; an unusual weight uses the nearest plate.
    static func layer(for weight: Double) -> EquipmentGeometry.BarLayer {
        G.plates.min { abs($0.weight - weight) < abs($1.weight - weight) } ?? G.plates[0]
    }

    /// Each plate's inner face along the axis (0 = shoulder, 1 = sleeve end),
    /// the collar's, and where the stack ends. An overfull sleeve is squeezed
    /// to fit rather than run off the end.
    static func stack(_ weights: [Double]) -> (positions: [CGFloat], collar: CGFloat, end: CGFloat) {
        let t = weights.map { layer(for: $0).thickness }
        let total = t.reduce(0, +) + G.collar.thickness
        let k: CGFloat = total > 1 ? 1 / total : 1
        var at: CGFloat = 0
        var positions: [CGFloat] = []
        for x in t {
            positions.append(at)
            at += x * k
        }
        return (positions, at, at + G.collar.thickness * k)
    }
}

nonisolated private struct PlateItem: Identifiable, Sendable {
    let id: Int
    let weight: Double
}

/// One bar layer placed on the canvas, `along` the sleeve axis.
private struct BarLayerImage: View {
    enum Kind { case bar, plate, collar, sleeveFront }
    let layer: EquipmentGeometry.BarLayer
    let size: CGSize
    let along: CGFloat
    let axis: CGVector
    let kind: Kind

    var body: some View {
        let r = layer.rect
        EquipmentImage(asset: layer.asset) { fallback }
            .frame(width: r.width * size.width, height: r.height * size.height)
            .offset(x: r.minX * size.width + axis.dx * along, y: r.minY * size.height + axis.dy * along)
    }

    @ViewBuilder private var fallback: some View {
        switch kind {
        case .bar:
            // the sleeve as a plain rod along the axis
            GeometryReader { g in
                let h = EquipmentGeometry.Bar.sleeveRadius.height * size.height * 2
                Capsule().fill(Sprint.dim)
                    .frame(width: g.size.width, height: h)
                    .offset(y: (EquipmentGeometry.Bar.axisStart.y - layer.rect.minY) * size.height - h / 2)
            }
        case .plate:
            Ellipse().fill(layer.weight >= 25 ? Sprint.s3 : Sprint.s2)
                .overlay(Ellipse().strokeBorder(Sprint.dim, lineWidth: 1))
        case .collar:
            RoundedRectangle(cornerRadius: 3).fill(Sprint.s2)
        case .sleeveFront:
            EmptyView()
        }
    }
}

/// The part of the canvas in front of the stack's outer face: the sleeve's
/// cross-section there (so the cut follows its curve), plus everything
/// beyond it along the axis. Drawn at the shoulder; offset to the cut.
private struct SleeveCut: View {
    let size: CGSize
    let axis: CGVector

    var body: some View {
        let g = EquipmentGeometry.Bar.self
        let c = CGPoint(x: g.axisStart.x * size.width, y: g.axisStart.y * size.height)
        let rx = g.sleeveRadius.width * size.width
        let ry = g.sleeveRadius.height * size.height
        ZStack(alignment: .topLeading) {
            Ellipse()
                .frame(width: rx * 2.1, height: ry * 2.3)
                .offset(x: c.x - rx * 1.05, y: c.y - ry * 1.15)
            BandShape(origin: c, axis: axis, halfWidth: ry * 1.3)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    nonisolated private struct BandShape: Shape {
        let origin: CGPoint
        let axis: CGVector
        let halfWidth: CGFloat

        func path(in rect: CGRect) -> Path {
            let len = max(1, (axis.dx * axis.dx + axis.dy * axis.dy).squareRoot())
            let d = CGVector(dx: axis.dx / len, dy: axis.dy / len)
            let n = CGVector(dx: -d.dy * halfWidth, dy: d.dx * halfWidth)
            let far = len * 3
            let end = CGPoint(x: origin.x + d.dx * far, y: origin.y + d.dy * far)
            var p = Path()
            p.move(to: CGPoint(x: origin.x + n.dx, y: origin.y + n.dy))
            p.addLine(to: CGPoint(x: end.x + n.dx, y: end.y + n.dy))
            p.addLine(to: CGPoint(x: end.x - n.dx, y: end.y - n.dy))
            p.addLine(to: CGPoint(x: origin.x - n.dx, y: origin.y - n.dy))
            p.closeSubpath()
            return p
        }
    }
}

private extension AnyTransition {
    /// On and off along the sleeve, past its end, fading as it goes.
    static func plateSlide(_ travel: CGVector) -> AnyTransition {
        AnyTransition.offset(x: travel.dx, y: travel.dy).combined(with: .opacity)
    }
}

// MARK: - Gold plate

/// The personal-record award: a brushed-gold Olympic plate facing the
/// camera with a slight tilt. `title` runs round the top of the plate's text
/// band and `detail` round the bottom, engraved; both are optional, so a
/// caller can overlay its own text instead. `compact` is the small plate
/// (about 44-56 pt), drawn without text. Sizes to its container, about 1:1.
struct GoldPlateView: View {
    let title: String?
    let detail: String?
    let compact: Bool

    init(title: String? = nil, detail: String? = nil, compact: Bool = false) {
        self.title = title
        self.detail = detail
        self.compact = compact
    }

    var body: some View {
        let art = compact ? EquipmentGeometry.goldSmall : EquipmentGeometry.gold
        GeometryReader { geo in
            let size = geo.size
            let c = CGPoint(x: art.center.x * size.width, y: art.center.y * size.height)
            let rIn = art.bandInner.width * size.width
            let rOut = art.bandOuter.width * size.width
            let ratio = rOut > 0 ? art.bandOuter.height * size.height / rOut : 1
            ZStack(alignment: .topLeading) {
                EquipmentImage(asset: art.asset) { GoldFallback(art: art) }
                    .frame(width: size.width, height: size.height)
                if !compact, rOut > rIn, title != nil || detail != nil {
                    let band = rOut - rIn
                    ZStack {
                        if let title {
                            ArcText(text: title.uppercased(), radius: (rIn + rOut) / 2, size: band * 0.5, top: true)
                        }
                        if let detail {
                            ArcText(text: detail.uppercased(), radius: (rIn + rOut) / 2, size: band * 0.5, top: false)
                        }
                    }
                    .frame(width: rOut * 2, height: rOut * 2)
                    .scaleEffect(x: 1, y: ratio)
                    .position(c)
                }
            }
        }
        .aspectRatio(art.aspect, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((["Gold record plate"] + [title, detail].compactMap { $0 }).joined(separator: ", "))
        .accessibilityAddTraits(.isImage)
    }
}

private struct GoldFallback: View {
    let art: EquipmentGeometry.GoldArt

    var body: some View {
        GeometryReader { g in
            let s = g.size
            ZStack {
                Ellipse().fill(Sprint.gold)
                Ellipse().fill(Sprint.goldSoft)
                    .frame(width: art.dish.width * s.width * 2, height: art.dish.height * s.height * 2)
                Ellipse().fill(Color.black)
                    .frame(width: art.hub.width * s.width * 0.8, height: art.hub.height * s.height * 0.8)
            }
            .frame(width: s.width, height: s.height)
        }
    }
}

/// Engraved lettering set round a circle: along the top (reading left to
/// right, tops outward) or the bottom (left to right, tops inward). Shrinks
/// to fit about 150 degrees of arc.
private struct ArcText: View {
    let text: String
    let radius: CGFloat
    let size: CGFloat
    let top: Bool

    var body: some View {
        let maxArc = radius * .pi * 0.83
        let base = UIFont.systemFont(ofSize: max(1, size), weight: .heavy, width: .condensed)
        let chars = Array(text)
        let raw = chars.map { (String($0) as NSString).size(withAttributes: [.font: base]).width }
        let tracking = size * 0.1
        let natural = raw.reduce(0, +) + tracking * CGFloat(max(0, chars.count - 1))
        let k = natural > maxArc ? maxArc / natural : 1
        let font = Font(UIFont.systemFont(ofSize: max(1, size * k), weight: .heavy, width: .condensed) as CTFont)
        let total = natural * k
        let starts = raw.indices.map { i in raw[..<i].reduce(0, +) * k + tracking * k * CGFloat(i) }
        ZStack {
            ForEach(chars.indices, id: \.self) { i in
                let mid = starts[i] + raw[i] * k / 2 - total / 2
                let theta = mid / max(1, radius)
                EngravedText(text: String(chars[i]), font: font,
                             fill: Color(red: 0.29, green: 0.19, blue: 0.04), depth: max(0.5, size * 0.04),
                             shadow: .black.opacity(0.35), light: Color(red: 1, green: 0.93, blue: 0.7).opacity(0.45))
                    .fixedSize()
                    .rotationEffect(.radians(top ? theta : -theta))
                    .offset(x: radius * sin(theta), y: top ? -radius * cos(theta) : radius * cos(theta))
            }
        }
    }
}

// MARK: - Shared pieces

/// Text that looks cut into the surface: a dark copy nudged up and left (the
/// shadowed inner wall), a light copy nudged down and right (the lit lip),
/// then the fill. Two offset low-alpha copies, no blur.
struct EngravedText: View {
    let text: String
    let font: Font
    let fill: Color
    let depth: CGFloat
    var shadow: Color = .black.opacity(0.6)
    var light: Color = .white.opacity(0.14)

    var body: some View {
        ZStack {
            Text(text).foregroundStyle(shadow).offset(x: -depth, y: -depth)
            Text(text).foregroundStyle(light).offset(x: depth, y: depth)
            Text(text).foregroundStyle(fill)
        }
        .font(font)
        .accessibilityHidden(true)
    }
}

/// A catalogue image, or the fallback if it's missing (UIImage(named:)
/// caches, so repeated lookups are cheap).
private struct EquipmentImage<Fallback: View>: View {
    let asset: String
    @ViewBuilder let fallback: () -> Fallback

    var body: some View {
        if let image = UIImage(named: asset) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
        } else {
            fallback()
        }
    }
}

/// Perspective placement for text on a rendered face.
enum EquipmentProjection {
    /// A unit quad's corners in points (top-left, top-right, bottom-right, bottom-left).
    static func points(_ q: EquipmentGeometry.Quad, in size: CGSize) -> [CGPoint] {
        [q.topLeft, q.topRight, q.bottomRight, q.bottomLeft].map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
    }

    /// The projective transform taking the rect (0, 0, w, h) onto the four
    /// points (same order), in the parent's coordinates, for a view placed
    /// at the parent's origin.
    static func map(width w: CGFloat, height h: CGFloat, to q: [CGPoint]) -> ProjectionTransform {
        guard q.count == 4, w > 0, h > 0 else { return ProjectionTransform() }
        let (x0, y0, x1, y1) = (q[0].x, q[0].y, q[1].x, q[1].y)
        let (x2, y2, x3, y3) = (q[2].x, q[2].y, q[3].x, q[3].y)
        let dx1 = x1 - x2, dx2 = x3 - x2, dx3 = x0 - x1 + x2 - x3
        let dy1 = y1 - y2, dy2 = y3 - y2, dy3 = y0 - y1 + y2 - y3
        let den = dx1 * dy2 - dx2 * dy1
        var g: CGFloat = 0, k: CGFloat = 0
        if abs(den) > 1e-9, abs(dx3) > 1e-9 || abs(dy3) > 1e-9 {
            g = (dx3 * dy2 - dx2 * dy3) / den
            k = (dx1 * dy3 - dx3 * dy1) / den
        }
        var t = ProjectionTransform()
        t.m11 = (x1 - x0 + g * x1) / w
        t.m12 = (y1 - y0 + g * y1) / w
        t.m13 = g / w
        t.m21 = (x3 - x0 + k * x3) / h
        t.m22 = (y3 - y0 + k * y3) / h
        t.m23 = k / h
        t.m31 = x0
        t.m32 = y0
        t.m33 = 1
        return t
    }
}

private extension CGPoint {
    func distance(to p: CGPoint) -> CGFloat { ((x - p.x) * (x - p.x) + (y - p.y) * (y - p.y)).squareRoot() }
}

#Preview("Equipment") {
    ScrollView {
        VStack(spacing: 24) {
            DumbbellArtView(weight: 50).frame(width: 220)
            DumbbellArtView(weight: 25, pair: true).frame(width: 220)
            HStack(spacing: 0) {
                ForEach([15, 25, 35, 50, 70, 90], id: \.self) { DumbbellArtView(weight: $0, compact: true).frame(width: 60) }
            }
            BarbellLoadView(perSide: [45, 25, 10]).frame(width: 320)
            BarbellLoadView(perSide: [45.0, 2.5]).frame(width: 320)
            GoldPlateView(title: "DB Bench Press", detail: "75 lb × 10").frame(width: 260)
            GoldPlateView(compact: true).frame(width: 56)
        }
        .padding()
    }
    .background(Color.black)
}
