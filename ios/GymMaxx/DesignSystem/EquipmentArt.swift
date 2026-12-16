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

    /// The light mechanical haptic: one rigid tap, a little firmer for a
    /// heavier plate. Follows the app's Haptics setting. Call it once, on the
    /// user's action (a plate change, a dumbbell picked), never per frame.
    static func clunk(_ weight: Double = 25) {
        var intensity: CGFloat = 0.4
        if weight >= 10 { intensity = 0.5 }
        if weight >= 25 { intensity = 0.62 }
        if weight >= 45 { intensity = 0.75 }
        Feel.clunk(intensity)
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
    /// The number engraved, when it isn't `weight` ("22.5").
    private var label: String? = nil
    /// The size the head is drawn at, in pounds, when `weight` isn't.
    private var drawnPounds: Double? = nil

    init(weight: Int, unit: String = "lb", pair: Bool = false, compact: Bool = false) {
        self.weight = weight
        self.unit = unit
        self.pair = pair
        self.compact = compact
    }

    /// A dumbbell for a stored weight (whole pounds), engraved in your
    /// unit: 50 lb, or 22.5 kg for the 50 a kilogram rack stores.
    init(pounds: Int, unit: WeightUnit = Units.current, pair: Bool = false, compact: Bool = false) {
        self.weight = pounds
        self.unit = unit.symbol
        self.pair = pair
        self.compact = compact
        self.label = Units.number(pounds, unit)
        self.drawnPounds = Double(pounds)
    }

    /// Head size class: up to 27 lb (12 kg) light, up to 62 lb (28 kg) medium.
    static func headClass(weight: Int, unit: String) -> EquipmentGeometry.HeadClass {
        let isKilograms: Bool = unit.lowercased().hasPrefix("kg")
        let lb: Double = isKilograms ? Double(weight) * 2.20462 : Double(weight)
        if lb <= 27 { return .light }
        if lb <= 62 { return .medium }
        return .heavy
    }

    private var art: EquipmentGeometry.DumbbellArt {
        var view: EquipmentGeometry.DumbbellView = .hero
        if pair { view = .pair }
        if compact { view = .rack }
        let head: EquipmentGeometry.HeadClass = drawnPounds.map { Self.headClass(weight: Int($0.rounded()), unit: "lb") }
            ?? Self.headClass(weight: weight, unit: unit)
        return EquipmentGeometry.dumbbell(view, head)
    }

    var body: some View {
        let art: EquipmentGeometry.DumbbellArt = self.art
        let aspect: CGFloat = art.aspect
        GeometryReader { (geo: GeometryProxy) in
            artwork(art, size: geo.size)
        }
        .aspectRatio(aspect, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityAddTraits(.isImage)
    }

    private var spokenLabel: String {
        let n = label ?? String(weight)
        if pair { return "Pair of \(n) \(spokenUnit) dumbbells" }
        return "Dumbbell, \(n) \(spokenUnit)"
    }

    /// The render with the label projected onto the near head's end face.
    @ViewBuilder private func artwork(_ art: EquipmentGeometry.DumbbellArt, size: CGSize) -> some View {
        let q: [CGPoint] = EquipmentProjection.points(art.quad, in: size)
        let w: CGFloat = EquipmentProjection.averageWidth(q)
        let h: CGFloat = EquipmentProjection.averageHeight(q)
        let transform: ProjectionTransform = EquipmentProjection.map(width: w, height: h, to: q)
        let showLabel: Bool = (w > 1) && (h > 1)
        ZStack(alignment: .topLeading) {
            EquipmentImage(asset: art.asset) {
                DumbbellFallback(quad: q)
            }
            .frame(width: size.width, height: size.height)
            if showLabel {
                label(width: w, height: h)
                    .projectionEffect(transform)
            }
        }
    }

    /// Paint-filled engraving: the number dead centre on the hexagon's end
    /// face, the unit small on the same centre line just below it (hero and
    /// pair only). Upright condensed figures: italics drift off centre.
    private func label(width w: CGFloat, height h: CGFloat) -> some View {
        let depth: CGFloat = max(0.5, h * 0.016)
        let numberSize: CGFloat = compact ? h * 0.56 : h * 0.46
        let numberFont: Font = Font.system(size: numberSize, weight: .heavy).width(.condensed)
        let unitFont: Font = Font.system(size: h * 0.12, weight: .bold).width(.condensed)
        let unitDepth: CGFloat = depth * 0.7
        let unitOffset: CGFloat = h * 0.31
        let numberWidth: CGFloat = w * 0.94
        return ZStack {
            EngravedText(text: label ?? String(weight), font: numberFont, fill: Color(white: 0.76), depth: depth)
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .frame(width: numberWidth)
            if !compact {
                EngravedText(text: unit.uppercased(), font: unitFont, fill: Color(white: 0.60), depth: unitDepth)
                    .lineLimit(1)
                    .offset(y: unitOffset)
            }
        }
        .frame(width: w, height: h)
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
        GeometryReader { (geo: GeometryProxy) in
            shapes(in: geo.size)
        }
    }

    private func shapes(in size: CGSize) -> some View {
        let near: CGRect = Self.nearHead(quad, size: size)
        let far: CGRect = near.offsetBy(dx: size.width * 0.04 - near.minX, dy: near.height * -0.12)
        let handleWidth: CGFloat = max(0, near.minX - far.maxX + 8)
        let handleHeight: CGFloat = near.height * 0.2
        let handleY: CGFloat = (far.midY + near.midY) / 2 - near.height * 0.1
        let head: Color = Sprint.s3
        let rod: Color = Sprint.dim
        return ZStack(alignment: .topLeading) {
            Capsule().fill(rod)
                .frame(width: handleWidth, height: handleHeight)
                .offset(x: far.maxX - 4, y: handleY)
            RoundedRectangle(cornerRadius: 6).fill(head)
                .frame(width: far.width, height: far.height)
                .offset(x: far.minX, y: far.minY)
            RoundedRectangle(cornerRadius: 6).fill(head)
                .frame(width: near.width, height: near.height)
                .offset(x: near.minX, y: near.minY)
        }
    }

    /// The label quad's bounding box, grown a little: where the near head is.
    private static func nearHead(_ quad: [CGPoint], size: CGSize) -> CGRect {
        let xs: [CGFloat] = quad.map { (p: CGPoint) -> CGFloat in p.x }
        let ys: [CGFloat] = quad.map { (p: CGPoint) -> CGFloat in p.y }
        let x0: CGFloat = xs.min() ?? 0
        let x1: CGFloat = xs.max() ?? 0
        let y0: CGFloat = ys.min() ?? 0
        let y1: CGFloat = ys.max() ?? 0
        let box = CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
        return box.insetBy(dx: size.width * -0.04, dy: size.height * -0.08)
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
    /// Which bar is drawn. Its sleeve sets how much room the plates have.
    let bar: BarType
    let animated: Bool

    @State private var items: [PlateItem]
    @State private var nextID: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(perSide: [Double], barWeight: Int = 45, bar: BarType = .standard, animated: Bool = true) {
        self.perSide = perSide
        self.barWeight = barWeight
        self.bar = bar
        self.animated = animated
        var start: [PlateItem] = []
        for (index, weight) in perSide.enumerated() {
            start.append(PlateItem(id: index, weight: weight))
        }
        _items = State(initialValue: start)
        _nextID = State(initialValue: start.count)
    }

    /// Whole-number plates. Prefer the `[Double]` form: it carries 2.5s.
    @_disfavoredOverload
    init(perSide: [Int], barWeight: Int = 45, animated: Bool = true) {
        let loads: [Double] = perSide.map { (p: Int) -> Double in Double(p) }
        self.init(perSide: loads, barWeight: barWeight, animated: animated)
    }

    private typealias G = EquipmentGeometry.Bar

    var body: some View {
        let aspect: CGFloat = G.aspect
        GeometryReader { (geo: GeometryProxy) in
            canvas(BarLayout(size: geo.size, weights: weights, sleeve: Self.art(bar).sleeve))
        }
        .aspectRatio(aspect, contentMode: .fit)
        // the shaft stub runs off the canvas's left edge: let it fall off
        // into the dark rather than end in a hard cut
        .mask { Self.leftFade }
        .onChange(of: perSide) { (_: [Double], new: [Double]) in reload(new) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(perSide))
        .accessibilityAddTraits(.isImage)
    }

    private static let leftFade = LinearGradient(
        stops: [Gradient.Stop(color: .clear, location: 0), Gradient.Stop(color: .black, location: 0.07)],
        startPoint: .leading, endPoint: .trailing)

    private var weights: [Double] { items.map { (i: PlateItem) -> Double in i.weight } }

    private func plateTransition(_ travel: CGVector) -> AnyTransition {
        let fadeOnly: Bool = reduceMotion || !animated
        if fadeOnly { return AnyTransition.opacity }
        return AnyTransition.plateSlide(travel)
    }

    /// Bar, plates inside out, collar, then the sleeve tip in front.
    private func canvas(_ l: BarLayout) -> some View {
        ZStack(alignment: .topLeading) {
            BarLayerImage(layer: Self.art(bar).layer, size: l.size, along: 0, axis: l.axis, kind: .bar)
            plates(l)
            if !items.isEmpty {
                collarAndSleeve(l)
            }
        }
        .frame(width: l.size.width, height: l.size.height, alignment: .topLeading)
    }

    private func plates(_ l: BarLayout) -> some View {
        let transition: AnyTransition = plateTransition(l.travel)
        let rows: [PlateRow] = items.enumerated().map { (pair: (offset: Int, element: PlateItem)) -> PlateRow in
            let inRange: Bool = (pair.offset < l.positions.count)
            let along: CGFloat = inRange ? l.positions[pair.offset] : 0
            return PlateRow(id: pair.element.id, weight: pair.element.weight, along: along)
        }
        return ForEach(rows) { (row: PlateRow) in
            BarLayerImage(layer: Self.layer(for: row.weight), size: l.size, along: row.along, axis: l.axis, kind: .plate)
                .transition(transition)
        }
    }

    @ViewBuilder private func collarAndSleeve(_ l: BarLayout) -> some View {
        let cutX: CGFloat = l.axis.dx * l.end
        let cutY: CGFloat = l.axis.dy * l.end
        BarLayerImage(layer: G.collar, size: l.size, along: l.collar, axis: l.axis, kind: .collar)
            .transition(AnyTransition.opacity)
        // The sleeve beyond the collar sits in front of the plates' faces:
        // the bar again, cut at the collar's outer face.
        BarLayerImage(layer: Self.art(bar).layer, size: l.size, along: 0, axis: l.axis, kind: .sleeveFront)
            .frame(width: l.size.width, height: l.size.height, alignment: .topLeading)
            .mask(alignment: .topLeading) {
                SleeveCut(size: l.size, axis: l.axis)
                    .offset(x: cutX, y: cutY)
            }
            .transition(AnyTransition.opacity)
    }

    private func reload(_ new: [Double]) {
        // Plates only come off the outside: the shared inner run stays put.
        let current: [Double] = weights
        var kept: Int = 0
        let shared: Int = min(current.count, new.count)
        while (kept < shared) && (abs(current[kept] - new[kept]) < 0.001) { kept += 1 }
        var next: [PlateItem] = Array(items.prefix(kept))
        var id: Int = nextID
        for w in new.dropFirst(kept) {
            next.append(PlateItem(id: id, weight: w))
            id += 1
        }
        nextID = id
        let animation: Animation? = animated ? EquipmentMotion.animation(EquipmentMotion.plateSlide, reduceMotion: reduceMotion) : nil
        if let a = animation {
            withAnimation(a) { items = next }
        } else {
            items = next
        }
    }

    /// "Barbell, 45, 25 and 10 per side", or "Barbell, just the bar".
    static func spoken(_ perSide: [Double]) -> String {
        let names: [String] = perSide.map { (p: Double) -> String in Plates.text(p) }
        guard let last = names.last else { return "Barbell, just the bar" }
        if names.count == 1 { return "Barbell, \(last) per side" }
        let head: String = names.dropLast().joined(separator: ", ")
        return "Barbell, \(head) and \(last) per side"
    }

    static func art(_ bar: BarType) -> EquipmentBars.Art {
        switch bar {
        case .standard: EquipmentBars.standard
        case .short: EquipmentBars.short
        case .ez: EquipmentBars.ez
        case .trap: EquipmentBars.trap
        }
    }

    /// The image for a plate weight in the unit you lift in; an unusual
    /// weight uses the nearest plate. Pound and kilogram plates are separate
    /// renders, since the weight is moulded into them.
    static func layer(for weight: Double, unit: WeightUnit = Units.current) -> EquipmentGeometry.BarLayer {
        let all: [EquipmentGeometry.BarLayer] = unit == .kg ? EquipmentBars.kiloPlates : G.plates
        var best: EquipmentGeometry.BarLayer = all[0]
        var bestGap: Double = .infinity
        for candidate in all {
            let gap: Double = abs(candidate.weight - weight)
            if gap < bestGap {
                best = candidate
                bestGap = gap
            }
        }
        return best
    }

    /// Each plate's inner face along the axis (0 = shoulder, 1 = sleeve end),
    /// the collar's, and where the stack ends. An overfull sleeve is squeezed
    /// to fit rather than run off the end; `sleeve` is the bar's, as a share
    /// of the standard one.
    static func stack(_ weights: [Double], sleeve: CGFloat = 1) -> (positions: [CGFloat], collar: CGFloat, end: CGFloat) {
        var thicknesses: [CGFloat] = []
        var total: CGFloat = G.collar.thickness
        for w in weights {
            let t: CGFloat = layer(for: w).thickness
            thicknesses.append(t)
            total += t
        }
        let k: CGFloat = (total > sleeve) ? (sleeve / total) : 1
        var at: CGFloat = 0
        var positions: [CGFloat] = []
        for t in thicknesses {
            positions.append(at)
            at += t * k
        }
        let end: CGFloat = at + G.collar.thickness * k
        return (positions, at, end)
    }
}

nonisolated private struct PlateItem: Identifiable, Sendable {
    let id: Int
    let weight: Double
}

nonisolated private struct PlateRow: Identifiable, Sendable {
    let id: Int
    let weight: Double
    let along: CGFloat
}

/// Everything the bar's layers need for one canvas size, worked out once.
private struct BarLayout {
    let size: CGSize
    /// The whole sleeve axis (shoulder face to sleeve end) in points.
    let axis: CGVector
    /// How far a plate travels on or off, in points.
    let travel: CGVector
    let positions: [CGFloat]
    let collar: CGFloat
    let end: CGFloat

    init(size: CGSize, weights: [Double], sleeve: CGFloat) {
        let start: CGPoint = EquipmentGeometry.Bar.axisStart
        let stop: CGPoint = EquipmentGeometry.Bar.axisEnd
        let dx: CGFloat = (stop.x - start.x) * size.width
        let dy: CGFloat = (stop.y - start.y) * size.height
        let k: CGFloat = EquipmentMotion.plateTravel
        let stack = BarbellLoadView.stack(weights, sleeve: sleeve)
        self.size = size
        self.axis = CGVector(dx: dx, dy: dy)
        self.travel = CGVector(dx: dx * k, dy: dy * k)
        self.positions = stack.positions
        self.collar = stack.collar
        self.end = stack.end
    }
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
        let r: CGRect = layer.rect
        let width: CGFloat = r.width * size.width
        let height: CGFloat = r.height * size.height
        let x: CGFloat = r.minX * size.width + axis.dx * along
        let y: CGFloat = r.minY * size.height + axis.dy * along
        EquipmentImage(asset: layer.asset) { fallback }
            .frame(width: width, height: height)
            .offset(x: x, y: y)
    }

    @ViewBuilder private var fallback: some View {
        switch kind {
        case .bar:
            // the sleeve as a plain rod along the axis
            let h: CGFloat = EquipmentGeometry.Bar.sleeveRadius.height * size.height * 2
            let y: CGFloat = (EquipmentGeometry.Bar.axisStart.y - layer.rect.minY) * size.height - h / 2
            let rod: Color = Sprint.dim
            GeometryReader { (g: GeometryProxy) in
                Capsule().fill(rod)
                    .frame(width: g.size.width, height: h)
                    .offset(y: y)
            }
        case .plate:
            let face: Color = (layer.weight >= 10) ? Sprint.s3 : Sprint.s2
            Ellipse().fill(face)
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
        let start: CGPoint = EquipmentGeometry.Bar.axisStart
        let radius: CGSize = EquipmentGeometry.Bar.sleeveRadius
        let c = CGPoint(x: start.x * size.width, y: start.y * size.height)
        let rx: CGFloat = radius.width * size.width
        let ry: CGFloat = radius.height * size.height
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
            let lengthSquared: CGFloat = axis.dx * axis.dx + axis.dy * axis.dy
            let len: CGFloat = max(1, lengthSquared.squareRoot())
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

/// The personal-record award: a thick turned-gold medallion with a toothed
/// rim and a dark enamel field, facing the camera with a slight tilt. In the
/// field, straight and centred: a small "NEW RECORD" line, `detail` (the set,
/// "75 lb × 10") big, and `title` (the lift) under it, up to two lines.
/// Polished gold letters on dark enamel: the most legible of the options
/// tested (dark engraving on satin gold lost to it at every size). Both are
/// optional; with neither, the field is left empty for a caller's overlay.
/// `compact` is the small award (about 44-56 pt): a polished star in the
/// field, no text. Sizes to its container, about 1:1.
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
        let art: EquipmentGeometry.GoldArt = compact ? EquipmentGeometry.goldSmall : EquipmentGeometry.gold
        let aspect: CGFloat = art.aspect
        GeometryReader { (geo: GeometryProxy) in
            award(art, size: geo.size)
        }
        .aspectRatio(aspect, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityAddTraits(.isImage)
    }

    private var spokenLabel: String {
        var parts: [String] = ["Gold record award"]
        if let title { parts.append(title) }
        if let detail { parts.append(detail) }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder private func award(_ art: EquipmentGeometry.GoldArt, size: CGSize) -> some View {
        let c = CGPoint(x: art.center.x * size.width, y: art.center.y * size.height)
        let r: CGFloat = art.field.width * size.width
        let ry: CGFloat = art.field.height * size.height
        let ratio: CGFloat = (r > 0) ? (ry / r) : 1
        let hasText: Bool = (title != nil) || (detail != nil)
        let showText: Bool = !compact && (r > 8) && hasText
        ZStack(alignment: .topLeading) {
            EquipmentImage(asset: art.asset) { GoldFallback(art: art) }
                .frame(width: size.width, height: size.height)
            if showText {
                AwardText(title: title, detail: detail, radius: r)
                    .frame(width: r * 2, height: r * 2)
                    .scaleEffect(x: 1, y: ratio)
                    .position(c)
            }
        }
    }
}

/// The field's text, laid out in a circle of `radius`: each line is kept
/// inside the circle's chord at its height.
private struct AwardText: View {
    let title: String?
    let detail: String?
    let radius: CGFloat

    /// Polished gold letters, lit from above: a light copy up-left, a dark
    /// copy down-right (raised, not cut). No blur.
    private static let ink = Color(red: 1.0, green: 0.84, blue: 0.52)
    private static let quiet = Color(red: 0.84, green: 0.67, blue: 0.36)
    private static let top = Color(red: 1.0, green: 0.97, blue: 0.86).opacity(0.35)
    private static let under = Color.black.opacity(0.65)

    var body: some View {
        let r: CGFloat = radius
        let legendFont: Font = Font.system(size: r * 0.12, weight: .heavy).width(.condensed)
        let detailFont: Font = Font.system(size: r * 0.34, weight: .black).width(.condensed).italic()
        let titleFont: Font = Font.system(size: r * 0.15, weight: .heavy).width(.condensed)
        let detailY: CGFloat = (title == nil) ? 0.02 : -0.06
        let titleY: CGFloat = (detail == nil) ? 0.0 : 0.40
        ZStack {
            line("NEW RECORD", font: legendFont, color: Self.quiet, y: -0.52, tracking: r * 0.018)
            if let detail {
                line(detail.uppercased(), font: detailFont, color: Self.ink, y: detailY)
            }
            if let title {
                line(title.uppercased(), font: titleFont, color: Self.ink, y: titleY, lines: 2)
            }
        }
        .frame(width: r * 2, height: r * 2)
    }

    /// One centred line at `y` (in radii from the centre), no wider than the
    /// circle's chord there, shrinking to fit.
    private func line(_ text: String, font: Font, color: Color, y: CGFloat, tracking: CGFloat = 0, lines: Int = 1) -> some View {
        let r: CGFloat = radius
        let half: CGFloat = max(0, 1 - y * y).squareRoot()
        let chord: CGFloat = 2 * half * r * 0.84
        let d: CGFloat = max(0.5, r * 0.012)
        let dy: CGFloat = y * r
        return EngravedText(text: text, font: font, fill: color, depth: d, shadow: Self.top, light: Self.under)
            .tracking(tracking)
            .multilineTextAlignment(.center)
            .lineLimit(lines)
            .minimumScaleFactor(0.4)
            .frame(width: chord)
            .offset(y: dy)
    }
}

private struct GoldFallback: View {
    let art: EquipmentGeometry.GoldArt

    var body: some View {
        let gold: Color = Sprint.gold
        let field: CGSize = art.field
        GeometryReader { (g: GeometryProxy) in
            let s: CGSize = g.size
            let w: CGFloat = field.width * s.width * 2
            let h: CGFloat = field.height * s.height * 2
            ZStack {
                Ellipse().fill(gold)
                Ellipse().fill(Color.black.opacity(0.85))
                    .frame(width: w, height: h)
            }
            .frame(width: s.width, height: s.height)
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
        let corners: [CGPoint] = [q.topLeft, q.topRight, q.bottomRight, q.bottomLeft]
        return corners.map { (p: CGPoint) -> CGPoint in CGPoint(x: p.x * size.width, y: p.y * size.height) }
    }

    /// Mean length of the quad's top and bottom edges.
    static func averageWidth(_ q: [CGPoint]) -> CGFloat {
        guard q.count == 4 else { return 0 }
        let top: CGFloat = distance(q[0], q[1])
        let bottom: CGFloat = distance(q[3], q[2])
        return (top + bottom) / 2
    }

    /// Mean length of the quad's left and right edges.
    static func averageHeight(_ q: [CGPoint]) -> CGFloat {
        guard q.count == 4 else { return 0 }
        let left: CGFloat = distance(q[0], q[3])
        let right: CGFloat = distance(q[1], q[2])
        return (left + right) / 2
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx: CGFloat = a.x - b.x
        let dy: CGFloat = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }

    /// The projective transform taking the rect (0, 0, w, h) onto the four
    /// points (same order), in the parent's coordinates, for a view placed
    /// at the parent's origin.
    static func map(width w: CGFloat, height h: CGFloat, to q: [CGPoint]) -> ProjectionTransform {
        guard (q.count == 4) && (w > 0) && (h > 0) else { return ProjectionTransform() }
        let p0: CGPoint = q[0], p1: CGPoint = q[1], p2: CGPoint = q[2], p3: CGPoint = q[3]
        let x0: CGFloat = p0.x, y0: CGFloat = p0.y
        let x1: CGFloat = p1.x, y1: CGFloat = p1.y
        let x2: CGFloat = p2.x, y2: CGFloat = p2.y
        let x3: CGFloat = p3.x, y3: CGFloat = p3.y
        let dx1: CGFloat = x1 - x2
        let dx2: CGFloat = x3 - x2
        let dx3: CGFloat = (x0 - x1) + (x2 - x3)
        let dy1: CGFloat = y1 - y2
        let dy2: CGFloat = y3 - y2
        let dy3: CGFloat = (y0 - y1) + (y2 - y3)
        let den: CGFloat = dx1 * dy2 - dx2 * dy1
        let projective: Bool = (abs(dx3) > 1e-9) || (abs(dy3) > 1e-9)
        var g: CGFloat = 0
        var k: CGFloat = 0
        if (abs(den) > 1e-9) && projective {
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

#Preview("Equipment") {
    ScrollView {
        VStack(spacing: 24) {
            DumbbellArtView(weight: 50).frame(width: 220)
            DumbbellArtView(weight: 25, pair: true).frame(width: 220)
            HStack(spacing: 0) {
                ForEach([15, 25, 35, 50, 70, 90], id: \.self) { (w: Int) in DumbbellArtView(weight: w, compact: true).frame(width: 60) }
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
