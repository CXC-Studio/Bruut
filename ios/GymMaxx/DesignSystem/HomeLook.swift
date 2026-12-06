import SwiftUI
import UIKit

// Home's own look (the Dec 2026 restyle): plain heavy type instead of the
// condensed italic, a halftone body beside today's workout, and two
// summary tiles of the same size for steps and water. The sizes and
// colours live here, in the kit, so feature code names them instead of
// writing literals.

/// Home's type and colour.
enum HomeLook {
    // MARK: Type

    /// "Good afternoon, Sam".
    static var greeting: Font { .system(.title3, weight: .semibold) }
    /// The day number in the top row.
    static var dayNumber: Font { .numeral(44) }
    /// "Dec" beside it.
    static var month: Font { .system(.title3, weight: .semibold) }
    /// "Friday" beside that.
    static var weekday: Font { .system(.subheadline, weight: .medium) }
    /// Today's workout, "Push day", on two lines.
    static var title: Font { .system(size: 34, weight: .heavy).leading(.tight) }
    /// The small caps over a block: "TODAY · ABOUT 52 MIN", "STEPS TODAY".
    static var kicker: Font { .system(.caption, weight: .bold) }
    /// A tile's big number.
    static var tileNumber: Font { .numeral(36) }
    /// Water's percentage.
    static var tilePercent: Font { .numeral(48) }
    /// The unit after a big number: "/ 10,000", "mi", "to goal".
    static var unit: Font { .system(.subheadline, weight: .medium) }
    /// A tile's bottom line.
    static var note: Font { .system(.caption, weight: .medium) }
    /// The chevron after a kicker.
    static var chevron: Font { .system(size: 9, weight: .heavy) }
    /// The small round buttons on the water tile.
    static var roundButton: Font { .system(size: 15, weight: .bold) }

    // MARK: Colour

    /// Today's muscles on the body: bright white, on the day's wash.
    static let lit = Color.white
    /// The other muscles.
    static let bodyDot = Color(white: 0.40)
    /// The body between and around the muscles.
    static let bodyDim = Color(white: 0.24)
    /// A step segment on its way to full.
    static let stepWarm = LinearGradient(colors: [Color.white.opacity(0.72), Color.white.opacity(0.88)],
                                         startPoint: .leading, endPoint: .trailing)
    /// Every segment once the goal is met: done is green.
    static let stepFull = Sprint.green
    /// An empty step segment.
    static let stepEmpty = Color(white: 0.15)
    /// Better than yesterday.
    static let ahead = Sprint.green
    /// The water in the water tile.
    static let water = LinearGradient(colors: [Color(red: 0.35, green: 0.65, blue: 1.0).opacity(0.62),
                                               Color(red: 0.12, green: 0.31, blue: 0.85).opacity(0.82)],
                                      startPoint: .top, endPoint: .bottom)
    /// The wave's crest, the same blue as the water's top.
    static let waterCrest = Color(red: 0.35, green: 0.65, blue: 1.0).opacity(0.62)
    /// Grey text that sits on the water.
    static let onWater = Color(red: 0.89, green: 0.93, blue: 1.0)

    /// Both tiles are this tall, so steps and water read as a pair.
    static let tileHeight: CGFloat = 136

    // MARK: The first screen

    /// The body preview takes the height the first screen has left, between
    /// these. It is the first thing to give on a small phone.
    static let bodyMin: CGFloat = 48
    /// The whole figure, on a day that trains legs: about 1.5 times the
    /// 196 pt the preview was.
    static let bodyFullMax: CGFloat = 290
    /// The upper body, on a day that doesn't: its figure about 1.5 times
    /// the old one's.
    static let bodyUpperMax: CGFloat = 250
    /// The preview's tallest for a region.
    static func bodyMax(_ region: HalftoneRegion) -> CGFloat {
        region == .full ? bodyFullMax : bodyUpperMax
    }
    /// Dots per unit of the figure's height (the mockup's grain), so a
    /// bigger body has bigger dots, not more of them.
    static let bodyDensity: CGFloat = 84
    /// Clear space between the Start button and the floating nav.
    static let navGap: CGFloat = 20
}

// MARK: - The halftone body

/// The muscle map's plates as a halftone: a hex grid of dots, big and
/// white on today's muscles, small and grey on the rest, and smaller still
/// on the body between them. Dots near the top of a muscle are a little
/// bigger, so the figure reads as lit from above. `region` shows the half
/// that today trains, fading out where the tiles start.
struct HalftoneBody: View {
    typealias Region = HalftoneRegion

    let side: MuscleSide
    let lit: Set<Muscle>
    var region: Region = .full
    /// The distance between dots, in points.
    var spacing: CGFloat = 3.4
    /// Onboarding's dot body: every dot in the step's colour, lit muscles
    /// full, the rest at 20%. Nil is Home's white on the wash.
    var tint: Color? = nil
    /// Dots per unit of the figure's height. Set, the spacing follows the
    /// figure's size (2.4 to 5.2 pt) in place of `spacing`.
    var density: CGFloat? = nil

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = density.map { d in
                min(5.2, max(2.4, HalftoneDots.scale(region: region, size: geo.size) / max(1, d)))
            } ?? spacing
            let paint = HalftoneDots.paint(side: side, lit: lit, region: region, size: geo.size, spacing: gap)
            let litInk = tint ?? HomeLook.lit
            let restInk = tint.map { $0.opacity(0.2) } ?? HomeLook.bodyDot
            let dimInk = tint.map { $0.opacity(0.14) } ?? HomeLook.bodyDim
            Canvas { ctx, _ in
                ctx.fill(paint.dim, with: .color(dimInk))
                ctx.fill(paint.rest, with: .color(restInk))
                ctx.fill(paint.lit, with: .color(litInk))
            }
        }
        .mask(fade)
        .accessibilityHidden(true)
    }

    /// The upper half fades out at the hips; the lower half fades in there.
    @ViewBuilder
    private var fade: some View {
        switch region {
        case .upper:
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.72),
                                   .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
        case .lower:
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.22),
                                   .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
        case .full:
            Color.black
        }
    }
}

/// The part of the body a preview shows.
nonisolated enum HalftoneRegion: Hashable, Sendable {
    case upper, lower, full
}

/// Which side and how much of the body to show for a set of muscles: the
/// side where more of them are; the whole figure on a day that trains
/// legs, the upper body (as the mockup draws it) on a day that doesn't.
enum HalftonePick {
    static func side(for muscles: Set<Muscle>) -> MuscleSide {
        let front = MuscleShapes.boxes(.front).filter { muscles.contains($0.muscle) }.count
        let back = MuscleShapes.boxes(.back).filter { muscles.contains($0.muscle) }.count
        return back > front ? .back : .front
    }

    /// The leg muscles: any of them lit keeps the whole figure.
    nonisolated static let legs: Set<Muscle> = [.glutes, .adductors, .quads, .hamstrings, .calves]

    nonisolated static func region(for muscles: Set<Muscle>) -> HalftoneRegion {
        muscles.isDisjoint(with: legs) ? .upper : .full
    }
}

/// The dots, worked out once for each side, half, size and set of lit
/// muscles, as three paths to fill.
enum HalftoneDots {
    struct Paint {
        var dim = Path()
        var rest = Path()
        var lit = Path()
    }

    private nonisolated struct Key: Hashable, Sendable {
        let side: MuscleSide
        let region: HalftoneRegion
        let width: Int
        let height: Int
        let spacing: Int
        let lit: Set<Muscle>
    }

    private static var cache: [Key: Paint] = [:]

    /// The slice of the unit box each region shows, top to bottom.
    private static func span(_ region: HalftoneRegion) -> ClosedRange<CGFloat> {
        switch region {
        case .upper: 0...0.58
        case .lower: 0.42...1
        case .full: 0...1
        }
    }

    static func paint(side: MuscleSide, lit: Set<Muscle>, region: HalftoneRegion, size: CGSize, spacing: CGFloat) -> Paint {
        guard size.width > 1, size.height > 1, spacing > 0.5 else { return Paint() }
        let key = Key(side: side, region: region, width: Int(size.width), height: Int(size.height),
                      spacing: Int(spacing * 10), lit: lit)
        if let hit = cache[key] { return hit }
        let made = make(side: side, lit: lit, region: region, size: size, spacing: spacing)
        if cache.count > 24 { cache.removeAll() }
        cache[key] = made
        return made
    }

    /// Points per unit of the figure when `region` is drawn in `size`.
    static func scale(region: HalftoneRegion, size: CGSize) -> CGFloat {
        let range = span(region)
        return min(size.height / (range.upperBound - range.lowerBound), size.width / CGFloat(MuscleArt.aspect))
    }

    private static func make(side: MuscleSide, lit: Set<Muscle>, region: HalftoneRegion, size: CGSize, spacing: CGFloat) -> Paint {
        let range = span(region)
        let aspect = CGFloat(MuscleArt.aspect)
        let scale = Self.scale(region: region, size: size)
        let dx = (size.width - aspect * scale) / 2
        let dy = -range.lowerBound * scale

        let shapes = MuscleShapes.shapes(side)
        let rects = shapes.map { $0.path.boundingRect }
        let silhouette = MuscleShapes.body(side)
        let silhouetteRects = silhouette.map { $0.boundingRect }
        var boxes: [Muscle: CGRect] = [:]
        for b in MuscleShapes.boxes(side) { boxes[b.muscle] = b.rect }

        var paint = Paint()
        let row = spacing * 0.866
        var y = spacing / 2
        var odd = false
        while y < size.height {
            var x = odd ? spacing : spacing / 2
            while x < size.width {
                let u = CGPoint(x: (x - dx) / scale, y: (y - dy) / scale)
                if range.contains(u.y) {
                    var muscle: Muscle?
                    var inPlate = false
                    for i in shapes.indices where rects[i].contains(u) && shapes[i].path.contains(u) {
                        muscle = shapes[i].muscle
                        inPlate = true
                        break
                    }
                    var inBody = inPlate
                    if !inBody {
                        for i in silhouette.indices where silhouetteRects[i].contains(u) && silhouette[i].contains(u) {
                            inBody = true
                            break
                        }
                    }
                    if inBody {
                        if let m = muscle {
                            var shade: CGFloat = 1
                            if let box = boxes[m], box.height > 0 {
                                shade = 1.06 - 0.28 * min(1, max(0, (u.y - box.minY) / box.height))
                            }
                            let on = lit.contains(m)
                            let r = spacing * (on ? 0.44 : 0.27) * shade
                            let dot = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                            if on { paint.lit.addEllipse(in: dot) } else { paint.rest.addEllipse(in: dot) }
                        } else {
                            let r = spacing * 0.2
                            paint.dim.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                        }
                    }
                }
                x += spacing
            }
            y += row
            odd.toggle()
        }
        return paint
    }

    // MARK: Heat

    /// Every muscle's dots on their own, at their level's size (0 to 3:
    /// none, 1–4 sets, 5–9, 10+), and the body between them.
    struct Heat {
        var dim = Path()
        var muscles: [Muscle: Path] = [:]
    }

    private nonisolated struct HeatKey: Hashable, Sendable {
        let side: MuscleSide
        let width: Int
        let height: Int
        let spacing: Int
        let levels: [Muscle: Int]
    }

    private static var heatCache: [HeatKey: Heat] = [:]

    /// The dot radius at each level, as a fraction of the spacing.
    static let heatRadius: [CGFloat] = [0.27, 0.33, 0.38, 0.46]

    static func heat(side: MuscleSide, levels: [Muscle: Int], size: CGSize, spacing: CGFloat) -> Heat {
        guard size.width > 1, size.height > 1, spacing > 0.5 else { return Heat() }
        let key = HeatKey(side: side, width: Int(size.width), height: Int(size.height), spacing: Int(spacing * 10), levels: levels)
        if let hit = heatCache[key] { return hit }
        let aspect = CGFloat(MuscleArt.aspect)
        let scale = min(size.height, size.width / aspect)
        let dx = (size.width - aspect * scale) / 2
        let shapes = MuscleShapes.shapes(side)
        let rects = shapes.map { $0.path.boundingRect }
        let silhouette = MuscleShapes.body(side)
        let silhouetteRects = silhouette.map { $0.boundingRect }
        var out = Heat()
        let row = spacing * 0.866
        var y = spacing / 2
        var odd = false
        while y < size.height {
            var x = odd ? spacing : spacing / 2
            while x < size.width {
                let u = CGPoint(x: (x - dx) / scale, y: y / scale)
                var muscle: Muscle?
                for i in shapes.indices where rects[i].contains(u) && shapes[i].path.contains(u) {
                    muscle = shapes[i].muscle
                    break
                }
                if let m = muscle {
                    let level = min(3, max(0, levels[m] ?? 0))
                    let r = spacing * heatRadius[level]
                    out.muscles[m, default: Path()].addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                } else {
                    var inBody = false
                    for i in silhouette.indices where silhouetteRects[i].contains(u) && silhouette[i].contains(u) {
                        inBody = true
                        break
                    }
                    if inBody {
                        let r = spacing * 0.2
                        out.dim.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                    }
                }
                x += spacing
            }
            y += row
            odd.toggle()
        }
        if heatCache.count > 16 { heatCache.removeAll() }
        heatCache[key] = out
        return out
    }

    /// The muscle under a point of a figure drawn at `size`, if any.
    static func muscle(at p: CGPoint, side: MuscleSide, size: CGSize) -> Muscle? {
        let aspect = CGFloat(MuscleArt.aspect)
        let scale = min(size.height, size.width / aspect)
        guard scale > 0 else { return nil }
        let dx = (size.width - aspect * scale) / 2
        let u = CGPoint(x: (p.x - dx) / scale, y: p.y / scale)
        return MuscleShapes.shapes(side).first { $0.path.boundingRect.insetBy(dx: -0.01, dy: -0.01).contains(u) && $0.path.contains(u) }?.muscle
            ?? MuscleShapes.shapes(side).first { $0.path.boundingRect.contains(u) }?.muscle
    }
}

/// The halftone body as a heat map (Progress › Muscles): each muscle's
/// dots brighter and bigger with its level (17%, 42%, 70%, 100%). With a
/// muscle picked, the rest dim to 45%. Tap or drag to pick.
struct HalftoneHeat: View {
    let side: MuscleSide
    let levels: [Muscle: Int]
    var highlight: Muscle? = nil
    var spacing: CGFloat = 4.2
    var pick: ((Muscle) -> Void)? = nil

    private static let alpha: [Double] = [0.17, 0.42, 0.70, 1.0]

    var body: some View {
        GeometryReader { geo in
            let heat = HalftoneDots.heat(side: side, levels: levels, size: geo.size, spacing: spacing)
            let lit = highlight
            let shades = Self.alpha
            let lv = levels
            Canvas { ctx, _ in
                ctx.fill(heat.dim, with: .color(Color.white.opacity(0.10)))
                for (m, path) in heat.muscles {
                    let level = min(3, max(0, lv[m] ?? 0))
                    var a = shades[level]
                    if let lit, lit != m { a *= 0.45 }
                    if lit == m { a = max(a, 0.9) }
                    ctx.fill(path, with: .color(Color.white.opacity(a)))
                }
            }
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if let m = HalftoneDots.muscle(at: v.location, side: side, size: geo.size) { pick?(m) }
                    }
            )
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Start

/// Home's button under today's workout, full width and 56 tall: the one
/// white button when training is the next step ("Start Pull", "Resume"),
/// black 30% on the wash otherwise ("Start another", "Train anyway").
struct HomePillStyle: ButtonStyle {
    var primary = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, Space.g5)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(primary ? Sprint.onPrimary : Color.white)
            .background(primary ? Sprint.primary : Color.black.opacity(0.3), in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.snap, value: configuration.isPressed)
            .contentShape(.capsule)
    }
}

// MARK: - Stats

/// Home's stats under the day: "49 min · 5 exercises · Deadlift". The
/// counts are the kit's stats row (a wide number with its word in grey);
/// the day's main lift follows in the same wide face with no word, a name
/// beside two counts. A long name takes the first of its shorter forms
/// that fits (`HomeLiftName`), and only then shrinks, so the row stays on
/// one line.
struct HomeStatsRow: View {
    let stats: [AheadStat]
    let lift: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            ForEach(stats) { s in
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(s.value)
                        .wide(.stat)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .fixedSize()
                    Text(s.word)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            if let lift {
                let forms = HomeLiftName.forms(lift)
                ViewThatFits(in: .horizontal) {
                    liftName(forms[0]).fixedSize()
                    liftName(forms[min(1, forms.count - 1)]).fixedSize()
                    liftName(forms[min(2, forms.count - 1)]).fixedSize()
                    liftName(forms[forms.count - 1]).minimumScaleFactor(0.7)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private func liftName(_ text: String) -> some View {
        Text(text)
            .wide(.stat)
            .foregroundStyle(Color.white)
            .lineLimit(1)
    }

    private var spoken: String {
        var parts = stats.map { "\($0.value) \($0.word)" }
        if let lift { parts.append("main lift \(lift)") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - The first screen

/// The room Home's first screen has, from the window: its height, the
/// status bar the content rests under, and what floats over the bottom
/// (the home indicator, the nav and, during a workout, its bar).
struct HomeFold: Equatable {
    /// The top row and today's block fit in this, ending `HomeLook.navGap`
    /// above the nav.
    var fit: CGFloat
    /// From the block's top to the bottom edge of the screen, under the
    /// nav, when something follows the block; 0 when nothing does, so the
    /// page doesn't scroll to empty space.
    var full: CGFloat

    /// `lead` is the space above the block in the scroll content; `more`
    /// says whether anything comes after it.
    init(height: CGFloat, top: CGFloat, bottom: CGFloat, lead: CGFloat, more: Bool) {
        fit = max(0, height - top - bottom - lead - HomeLook.navGap)
        full = more ? max(0, height - top - lead) : 0
    }

    /// The key window's, with `floating` over its bottom safe area; nil
    /// before there is a window.
    static func window(floating: CGFloat, lead: CGFloat, more: Bool) -> HomeFold? {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.compactMap(\.keyWindow).first ?? scenes.first?.windows.first,
              window.bounds.height > 0 else { return nil }
        let insets = window.safeAreaInsets
        return HomeFold(height: window.bounds.height, top: insets.top, bottom: insets.bottom + floating,
                        lead: lead, more: more)
    }
}

/// Home's first screen, top to bottom: the top row, the day, the body
/// preview, the tiles, the button (and day one's link). Every child keeps
/// its own height (its spacing is its padding) except the body at
/// `flexible`, which takes what's left of `fold.fit`, inside `bodyRange`:
/// it is the part that gives on a small phone. The layout then
/// holds `fold.full`, so whatever follows starts below the screen's bottom
/// edge and the first screen ends on the button, clear of the nav. Without
/// a fold the body is as tall as it may be.
struct HomeFirstScreen: Layout {
    var fold: HomeFold?
    var flexible: Int
    var bodyRange: ClosedRange<CGFloat>

    private func heights(width: CGFloat?, subviews: Subviews) -> [CGFloat] {
        var out: [CGFloat] = subviews.indices.map { i in
            i == flexible ? 0 : subviews[i].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        if subviews.indices.contains(flexible) {
            let others = out.reduce(0, +)
            let room = fold.map { $0.fit - others } ?? bodyRange.upperBound
            out[flexible] = min(bodyRange.upperBound, max(bodyRange.lowerBound, room))
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = heights(width: proposal.width, subviews: subviews).reduce(0, +)
        return CGSize(width: proposal.width ?? 0, height: max(total, fold?.full ?? 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (i, h) in heights(width: bounds.width, subviews: subviews).enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: h))
            y += h
        }
    }
}
