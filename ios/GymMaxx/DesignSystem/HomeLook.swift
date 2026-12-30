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
    /// The greeting's line under the top row (L4), the greeting at the
    /// left and the date at the right: SF Pro Medium 15, as the
    /// subheadline, so it follows Dynamic Type.
    static var greetingLine: Font { .subheadline.weight(.medium) }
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

    /// Dots per unit of the figure's height (the mockup's grain), so a
    /// bigger body has bigger dots, not more of them.
    static let bodyDensity: CGFloat = 84
    /// Clear space between the Start button and the floating nav.
    static let navGap: CGFloat = 20

    // MARK: The header (L4)

    /// The wordmark's height on Home's top row.
    static let wordmarkHeight: CGFloat = 24
    /// How far the wordmark's box sits in from the gutter: BrandWordmark's
    /// 11° shear pushes the B's foot this far left of its box (half the
    /// shear of its height), so the foot lands on the gutter, in line
    /// with the greeting and the card's edge.
    static var wordmarkFoot: CGFloat { wordmarkHeight * SplashScript.shear / 2 }
    /// The greeting's white, and the quieter date's at the line's right.
    static let greetingInk: Double = 0.86
    static let dateInk: Double = 0.64
    /// The least space between the greeting and the date on their line.
    static let greetingDateGap: CGFloat = 12

    // MARK: The workout card (home.html, CE2)

    /// From the card to the tiles, and from the tiles to the button: the
    /// mockup's 16 and 18, 12 each on a short phone (under 600 pt of room).
    static func cardGap(room: CGFloat?) -> CGFloat { (room ?? 700) < 600 ? 12 : 16 }
    static func slotGap(room: CGFloat?) -> CGFloat { (room ?? 700) < 600 ? 12 : 18 }
    /// The card's corner, as every tile's.
    static let cardRadius: CGFloat = 26
    /// The eyebrow: Inter Bold 10.5, 9% tracking, caps, #8D8D94.
    static var eyebrow: Font { .system(size: 10.5, weight: .bold) }
    static let eyebrowTracking: CGFloat = 0.945
    /// A row's word ("min", "exercises"), Inter Medium, #8D8D94.
    static func rowWord(_ size: CGFloat) -> Font { .system(size: size, weight: .medium) }
    /// "Trained", Inter Bold 14, green.
    static func status(_ size: CGFloat) -> Font { .system(size: size, weight: .bold) }
    /// A week square's letter.
    static func squareLetter(_ size: CGFloat) -> Font { .system(size: size, weight: .bold) }
    /// "this week" under the count.
    static var weekWord: Font { .system(size: 11.5, weight: .medium) }
    /// The record strip's words, Inter 15, and its "× 8", Inter 14.
    static var stripWords: Font { .system(size: 15, weight: .semibold) }
    static var stripLift: Font { .system(size: 15, weight: .medium) }
    static var stripReps: Font { .system(size: 14, weight: .medium) }
    /// The quiet button's words ("Train anyway", "Pick a program").
    static var quietWords: Font { .system(size: 16, weight: .semibold) }
    /// #232327: a planned day's square.
    static let planned = Color(red: 0.137, green: 0.137, blue: 0.153)
    /// #062614: the tick on a trained day.
    static let tick = Color(red: 0.024, green: 0.149, blue: 0.078)
    /// #E8E8EC: the quiet button's words.
    static let quietInk = Color(red: 0.910, green: 0.910, blue: 0.925)

    // MARK: The card's strip (onboarding R1, `HomeCardStrip`)

    /// The strip's sizes are the mockup's at `k` 1 (128 pt tall) and 0.86
    /// on an iPhone SE (104 pt). They don't follow Dynamic Type: the strip
    /// is a fixed-height picture of Home, read whole by VoiceOver.
    /// "Good morning, Sam": Inter Semibold 13.
    static func stripGreeting(_ k: CGFloat) -> Font { .system(size: 13 * k, weight: .semibold) }
    /// "DAY ONE", "READINESS": Inter Bold 9.5, 9% tracking.
    static func stripEyebrow(_ k: CGFloat) -> Font { .system(size: 9.5 * k, weight: .bold) }
    /// A stat's word ("years", "min"): Inter Medium 11.5, #8D8D94.
    static func stripWord(_ k: CGFloat) -> Font { .system(size: 11.5 * k, weight: .medium) }
    /// The dot between the stats, #55555B.
    static let stripDot = Color(red: 0.333, green: 0.333, blue: 0.357)

    /// A title line's width in the card's face (Unbounded Bold, -5%) at `size`.
    static func titleWidth(_ text: String, size: CGFloat) -> CGFloat {
        let font = UIFont(name: AheadFont.bold, size: size) ?? .systemFont(ofSize: size, weight: .heavy)
        return (text as NSString).size(withAttributes: [.font: font, .kern: -0.05 * size]).width
    }
}

/// Home's vertical rhythm, on a 4 pt grid (build 30, "Refined"): one margin
/// (`BruutMetrics.gutter`) for the week's tiles, the card, the day's numbers
/// and This week, one space between them, and one set of spaces inside the
/// card. The drawing is the 402 x 874 iPhone's; a shorter phone takes the
/// same page with less space, so the card's Start still ends clear of the nav.
nonisolated struct HomeGrid: Equatable, Sendable {
    /// From the header's row to the week strip.
    let strip: CGFloat
    /// Between the strip, the card and the day's numbers.
    let section: CGFloat
    /// On each side of the hairline under the day's numbers.
    let rule: CGFloat
    /// The card's padding, the same on all four sides.
    let pad: CGFloat
    /// In a card with no lifts: over the key.
    let block: CGFloat
    /// In the card: on each side of the hairline.
    let line: CGFloat
    /// In the card: from the title to the coach's line, or to the lifts.
    let lead: CGFloat
    /// From the coach's line to the lifts.
    let list: CGFloat
    /// A lift's row, and the row that opens the rest of a long day.
    let row: CGFloat
    /// From the lifts to the key.
    let foot: CGFloat
    /// From a day's tile to its letter and its date.
    let day: CGFloat
    /// The day's numbers: from the label to the number, and on to the bar.
    let label: CGFloat
    let bar: CGFloat
    /// From This week's head to its numbers.
    let week: CGFloat

    /// The same on every iPhone and at every text size: a lift's figure in
    /// the card, and where the names start, 10 past it. The hairlines and the
    /// coach's words start there too.
    static let icon: CGFloat = 26
    static let names: CGFloat = 36
    /// The coach's mark, in the figures' column.
    static let mark: CGFloat = 20
    /// The red key at the accessibility sizes.
    static let largeKey: CGFloat = 72

    /// 402 x 874 and taller, as drawn.
    static let tall = HomeGrid(strip: 18, section: 20, rule: 16, pad: 24, block: 24, line: 20, lead: 12, list: 8,
                               row: 48, foot: 14, day: 9, label: 8, bar: 12, week: 16)
    /// 390 x 844 and 393 x 852: the same card, closer to its neighbours.
    static let medium = HomeGrid(strip: 14, section: 16, rule: 12, pad: 24, block: 24, line: 20, lead: 12, list: 8,
                                 row: 48, foot: 14, day: 9, label: 8, bar: 12, week: 16)
    /// 375 x 812: a tighter card too, its rows as low as the small iPhone's,
    /// so a coach's line of three lines still leaves Start clear of the nav.
    static let short = HomeGrid(strip: 14, section: 16, rule: 12, pad: 20, block: 20, line: 16, lead: 12, list: 8,
                                row: 44, foot: 14, day: 9, label: 8, bar: 12, week: 16)
    /// 375 x 667. The space comes off round the day's numbers, never in the
    /// card.
    static let small = HomeGrid(strip: 10, section: 12, rule: 10, pad: 16, block: 12, line: 12, lead: 12, list: 8,
                                row: 44, foot: 12, day: 4, label: 6, bar: 8, week: 12)

    /// By the screen's height, safe areas included. Under 700 it is always
    /// `small`, where `BruutMetrics` is too.
    static func pick(height: CGFloat) -> HomeGrid {
        if height < 700 { return small }
        if height < 830 { return short }
        return height < 860 ? medium : tall
    }
}

/// Unbounded's line box, and where its letters start in it. A big title sits
/// in a line much taller than its capitals, and its first letter stands in
/// from the margin; with both taken off, the letters themselves are on the
/// page's edges and spaces.
nonisolated enum HomeInk {
    /// The font's line, in its own size.
    static let line: CGFloat = 1.24
    /// The lines Home gives it, in its own size: the day's title, a lift's
    /// weight, the day's numbers, the week's.
    static let title: CGFloat = 0.8
    static let value: CGFloat = 0.8
    static let stat: CGFloat = 16 / 17
    static let week: CGFloat = 24 / 28

    /// What comes off the top and the bottom of text drawn at `size`.
    static func trim(_ em: CGFloat, size: CGFloat) -> CGFloat { max(0, (line - em) * size / 2) }

    /// The empty space before a word's first letter, in its own size (the
    /// font's side bearings).
    static func lead(_ word: String) -> CGFloat {
        guard let first = word.first else { return 0 }
        switch first {
        case "D", "F", "H", "I", "K", "L", "M", "N", "P", "R": return 0.070
        case "1": return 0.067
        case "U": return 0.060
        case "B", "E": return 0.047
        case "Z": return 0.042
        case "C", "G", "O", "Q", "S": return 0.037
        case "0", "2", "3", "4", "5", "6", "7", "8", "9": return 0.028
        case "J", "T": return 0.018
        default: return 0
        }
    }
}

extension View {
    /// Unbounded in the line Home gives it (`HomeInk`): `size` is the size
    /// before Dynamic Type, `word` the text when its first letter should
    /// stand on the margin.
    /// `most` is the font's own cap (`BruutFont.wide`).
    func homeInk(_ em: CGFloat, size: CGFloat, _ type: DynamicTypeSize, from word: String = "",
                 most: CGFloat = 1.6) -> some View {
        let drawn = BruutFont.wideSize(size, type, most: most)
        return padding(.vertical, -HomeInk.trim(em, size: drawn))
            .padding(.leading, -HomeInk.lead(word) * drawn)
    }
}

/// Where the seven day tiles stand: the first and the last with their outer
/// edges on the strip's, the others evenly between. A day's column, which
/// takes the tap, runs half way to its neighbours, so the two outer ones run
/// a little past the strip.
nonisolated enum HomeWeekFit {
    static let days = 7

    /// From one tile's middle to the next.
    static func column(width: CGFloat, side: CGFloat) -> CGFloat {
        max(side, (width - side) / CGFloat(days - 1))
    }

    /// A tile's middle, from the strip's left edge.
    static func middle(_ index: Int, width: CGFloat, side: CGFloat) -> CGFloat {
        side / 2 + CGFloat(index) * column(width: width, side: side)
    }
}

/// The week strip's seven columns (`HomeWeekFit`).
struct HomeWeekColumns: Layout {
    var side: CGFloat

    private func height(column: CGFloat, subviews: Subviews) -> CGFloat {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // With no width given: the tiles 16 apart, as on the 402 pt iPhone.
        let ideal = side * CGFloat(HomeWeekFit.days) + 16 * CGFloat(HomeWeekFit.days - 1)
        let asked = proposal.width ?? ideal
        let width = asked.isFinite ? asked : ideal
        return CGSize(width: width, height: height(column: HomeWeekFit.column(width: width, side: side), subviews: subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = HomeWeekFit.column(width: bounds.width, side: side)
        for (i, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + HomeWeekFit.middle(i, width: bounds.width, side: side), y: bounds.minY),
                       anchor: .top, proposal: ProposedViewSize(width: column, height: bounds.height))
        }
    }
}

/// The workout card's sizes at the height Home gives it (home.html, CE2,
/// whose card is 353 x 366): the eyebrow at 22, the title's box at 46 (86
/// pt, line height 0.8), the rows from 140, the hairline 74 from the foot,
/// the week's squares 54 from it. When the card is shorter than that, the
/// sizes give in this order: first the figure (it only ever takes what the
/// rows leave, and the room under the rows goes first), then the title's
/// size (86 down to 60), then the padding and the rows (rows 46 down to
/// 30), then the title again (down to 44). Taller, the room under the rows
/// grows, so the figure does.
nonisolated struct HomeCardMetrics: Equatable, Sendable {
    /// The side padding.
    var pad: CGFloat = 20
    /// The eyebrow's box top.
    var top: CGFloat = 22
    /// The eyebrow's top to the title's box top.
    var eyebrowGap: CGFloat = 24
    /// The title's largest size.
    var title: CGFloat = 86
    /// The title's box foot to the first row.
    var titleGap: CGFloat = 25.2
    /// The "Trained" line.
    var status: CGFloat = 30
    /// A row, hairline to hairline.
    var row: CGFloat = 46
    /// The last row to the week's hairline.
    var slack: CGFloat = 14
    /// The hairline to the squares, the squares, and below them.
    var weekTop: CGFloat = 19
    var square: CGFloat = 34
    var weekBottom: CGFloat = 20

    /// The mockup's card: rows 46 apart, or 38 under the "Trained" line.
    static func natural(status: Bool) -> HomeCardMetrics {
        var m = HomeCardMetrics()
        if status {
            m.row = 38
            m.slack = 8
        }
        return m
    }

    /// The title's box: its first line's 0.8 em, and a full em for each line after.
    static func titleBlock(size: CGFloat, lines: Int) -> CGFloat {
        0.8 * size + CGFloat(max(0, lines - 1)) * size
    }

    /// The week band from the hairline down.
    var weekBand: CGFloat { 1 + weekTop + square + weekBottom }

    /// The card's height with `rows` rows. `titleBlock` is the title's box
    /// when it may be as big as the size it's given.
    func height(rows: Int, status hasStatus: Bool, titleBlock: (CGFloat) -> CGFloat) -> CGFloat {
        top + eyebrowGap + titleBlock(title) + titleGap + (hasStatus ? status : 0) + CGFloat(rows) * row + slack + weekBand
    }

    /// The figure's room: from `top + 8` to 6 over the hairline.
    var figureTop: CGFloat { top + 8 }

    /// The sizes for a card `height` tall.
    static func fit(height: CGFloat, rows: Int, status: Bool, titleBlock: (CGFloat) -> CGFloat) -> HomeCardMetrics {
        let start = natural(status: status)
        let startHeight = start.height(rows: rows, status: status, titleBlock: titleBlock)
        if startHeight <= height {
            var m = start
            m.slack += min(extraRoom, height - startHeight)
            return m
        }
        var m = start
        for stage in stages(status: status) {
            let from = m
            let full = stage(from, 1)
            if full.height(rows: rows, status: status, titleBlock: titleBlock) <= height {
                var lo: CGFloat = 0, hi: CGFloat = 1
                for _ in 0..<24 {
                    let mid = (lo + hi) / 2
                    if stage(from, mid).height(rows: rows, status: status, titleBlock: titleBlock) <= height {
                        hi = mid
                    } else {
                        lo = mid
                    }
                }
                return stage(from, hi)
            }
            m = full
        }
        return m
    }

    /// The most a card grows past the mockup's.
    static let extraRoom: CGFloat = 80

    /// The tightest card: every stage at its end.
    static func tightest(status: Bool) -> HomeCardMetrics {
        stages(status: status).reduce(natural(status: status)) { m, stage in stage(m, 1) }
    }

    private static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

    /// The stages, in the order they give: the room under the rows, the
    /// title, the padding and rows, the title again.
    private static func stages(status: Bool) -> [(HomeCardMetrics, CGFloat) -> HomeCardMetrics] {
        [
            { m, t in
                var o = m
                o.slack = lerp(m.slack, 6, t)
                return o
            },
            { m, t in
                var o = m
                o.title = lerp(m.title, 60, t)
                o.titleGap = lerp(m.titleGap, 17.6, t)
                return o
            },
            { m, t in
                var o = m
                o.pad = lerp(m.pad, 16, t)
                o.top = lerp(m.top, 14, t)
                o.eyebrowGap = lerp(m.eyebrowGap, 20, t)
                o.titleGap = lerp(m.titleGap, 12, t)
                o.status = lerp(m.status, 22, t)
                o.row = lerp(m.row, status ? 26 : 30, t)
                o.weekTop = lerp(m.weekTop, 12, t)
                o.square = lerp(m.square, 30, t)
                o.weekBottom = lerp(m.weekBottom, 12, t)
                return o
            },
            { m, t in
                var o = m
                o.title = lerp(m.title, 44, t)
                o.titleGap = lerp(m.titleGap, 10, t)
                return o
            },
        ]
    }

    /// A row's number: 21 in rows 46 apart, 19 under the "Trained" line,
    /// shrinking with the row, never under 14.
    func number(status hasStatus: Bool) -> CGFloat {
        let base: CGFloat = hasStatus ? 19 : 21
        let natural: CGFloat = hasStatus ? 38 : 46
        return max(14, min(base, base * row / natural))
    }

    /// A row's word: 14, never under 12.
    func word(status hasStatus: Bool) -> CGFloat {
        let natural: CGFloat = hasStatus ? 38 : 46
        return max(12, min(14, 14 * row / natural))
    }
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
    /// The lit muscles' ink alone, the rest of the body as drawn: Home's
    /// brand red on a training day, green once done, white 60% for
    /// tomorrow's muscles on a rest day. Nil is `tint`, or white.
    var litColor: Color? = nil

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = density.map { d in
                min(5.2, max(2.4, HalftoneDots.scale(region: region, size: geo.size) / max(1, d)))
            } ?? spacing
            let paint = HalftoneDots.paint(side: side, lit: lit, region: region, size: geo.size, spacing: gap)
            let litInk = litColor ?? tint ?? HomeLook.lit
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
/// muscle picked, the rest dim to 45%. Tap or drag sideways to pick.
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
            // A tap picks the muscle under it; a sideways drag runs across
            // the figure, and an up or down drag scrolls the page, as on
            // the lift chart (PrgLiftChart).
            .onTapGesture(coordinateSpace: .local) { point in
                if let m = HalftoneDots.muscle(at: point, side: side, size: geo.size) { pick?(m) }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { v in
                        guard abs(v.translation.width) > abs(v.translation.height) else { return }
                        if let m = HalftoneDots.muscle(at: v.location, side: side, size: geo.size) { pick?(m) }
                    }
            )
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Start

/// The gold record strip in the button's slot once today set a record
/// (later-button-options.png, rule (a)): the gold plate, "New record ·
/// Barbell Row", then "160 × 8" in gold, on the tile colour in a capsule
/// with a 1 pt gold 24% ring. The lift takes its shorter forms
/// (`HomeLiftName`) before the line shrinks.
struct HomeRecordStrip: View {
    let record: HomeRecordSet

    var body: some View {
        HStack(spacing: 12) {
            HomeGoldPlate(size: 30)
            let forms = HomeLiftName.forms(record.lift)
            ViewThatFits(in: .horizontal) {
                words(forms[0]).fixedSize()
                words(forms[min(1, forms.count - 1)]).fixedSize()
                words(forms[min(2, forms.count - 1)]).fixedSize()
                words(forms[forms.count - 1]).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // A record with no set behind it (an old log) has no numbers.
            if record.reps > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(record.weightText)
                        .font(TileType.number(17))
                        .tracking(-0.03 * 17)
                        .foregroundStyle(Sprint.gold)
                    Text(record.repsText)
                        .font(HomeLook.stripReps)
                        .foregroundStyle(Sprint.gold.opacity(0.8))
                }
                .fixedSize()
            }
        }
        .padding(.leading, 13)
        .padding(.trailing, 20)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(Sprint.s1, in: .capsule)
        .overlay { Capsule().strokeBorder(Sprint.gold.opacity(0.24), lineWidth: 1) }
        .contentShape(.capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(record.reps > 0
            ? "New record, \(record.lift), \(record.weight > 0 ? Units.spoken(record.weight) : "body weight") for \(record.reps)"
            : "New record, \(record.lift)")
    }

    private func words(_ lift: String) -> some View {
        var head = AttributedString("New record")
        head.font = HomeLook.stripWords
        head.foregroundColor = Color.white
        var tail = AttributedString(" · \(lift)")
        tail.font = HomeLook.stripLift
        tail.foregroundColor = TileInk.quiet
        return Text(head + tail).lineLimit(1)
    }
}

/// A gold plate: a lit disc with a darker rim (home.html, `PLATE`).
struct HomeGoldPlate: View {
    var size: CGFloat = 30

    var body: some View {
        Circle()
            .fill(RadialGradient(stops: [
                .init(color: Color(red: 1.0, green: 0.945, blue: 0.769), location: 0),
                .init(color: Color(red: 1.0, green: 0.788, blue: 0.302), location: 0.42),
                .init(color: Color(red: 0.788, green: 0.557, blue: 0.078), location: 1),
            ], center: UnitPoint(x: 0.34, y: 0.30), startRadius: 0, endRadius: size * 0.8))
            .overlay { Circle().strokeBorder(Color(red: 0.43, green: 0.27, blue: 0).opacity(0.45), lineWidth: size * 0.11) }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The week along the workout card's foot: seven squares (30 x 34, r10, 6
/// apart; narrower when the card is): green with a dark tick on a day
/// trained, dark with its letter and a dot on a day the program trains
/// still to come, faint with its letter otherwise, today ringed in white.
/// Then "3 of 4" (green once the target is met) over "this week".
struct HomeWeekStrip: View {
    let week: HomeWeek
    var height: CGFloat = 34
    /// Home's strip: the launch splash's plates land on these squares
    /// (SplashStage), and each arrives in its turn.
    var splash = false

    var body: some View {
        let reports = splash
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(week.days) { d in
                    HomeWeekSquare(day: d)
                        .frame(maxWidth: 30)
                        .frame(height: height)
                        .splashTarget { frame in
                            if reports { SplashStage.shared.noteDay(d.index, frame) }
                        }
                        .splashArrival(reports ? .day(d.index) : nil)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(week.count)
                    .font(TileType.number(17))
                    .tracking(-0.03 * 17)
                    .foregroundStyle(week.met ? Sprint.done : Color.white)
                Text("this week")
                    .font(HomeLook.weekWord)
                    .foregroundStyle(TileInk.quiet)
            }
            .lineLimit(1)
            .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week, \(week.done) of \(week.target)")
        .accessibilityValue(spoken)
    }

    /// Each day as VoiceOver reads it: "Monday, today, planned; …".
    private var spoken: String {
        let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        return week.days.map { d in
            let state = switch d.kind {
            case .trained: "trained"
            case .planned: "planned"
            case .quiet: "no workout"
            }
            return "\(names[d.index])\(d.isToday ? ", today" : ""), \(state)"
        }.joined(separator: "; ")
    }
}

/// One day of the week strip, as Home's card draws it and onboarding's
/// strip draws it smaller: green with a dark tick on a day trained, dark
/// with its letter and a dot on a day the program trains still to come,
/// faint with its letter otherwise, today ringed in white. The defaults are
/// the card's (30 x 34, r10); the strip passes its own sizes.
struct HomeWeekSquare: View {
    let day: HomeWeek.Day
    var radius: CGFloat = 10
    var ring: CGFloat = 2
    /// The letter's size as a share of the square's width.
    var letter: CGFloat = 0.3
    /// How far a planned day's letter sits over the middle, for its dot.
    var lift: CGFloat = 4
    var dot: CGFloat = 4
    var dotBottom: CGFloat = 6
    var tick: CGFloat = 2.5

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                switch day.kind {
                case .trained:
                    shape.fill(Sprint.done)
                    HomeTick()
                        .stroke(HomeLook.tick, style: StrokeStyle(lineWidth: tick, lineCap: .round, lineJoin: .round))
                        .frame(width: side * 0.52, height: side * 0.52)
                case .planned:
                    shape.fill(HomeLook.planned)
                    Text(day.letter)
                        .font(HomeLook.squareLetter(geo.size.width * letter))
                        .foregroundStyle(Color.white)
                        .offset(y: -lift)
                    Circle().fill(Color.white)
                        .frame(width: dot, height: dot)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, dotBottom)
                case .quiet:
                    shape.fill(Color.white.opacity(0.05))
                    Text(day.letter)
                        .font(HomeLook.squareLetter(geo.size.width * letter))
                        .foregroundStyle(Color.white.opacity(0.42))
                }
                if day.isToday { shape.strokeBorder(Color.white, lineWidth: ring) }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// The tick on a trained day (home.html `CHECK`, on a 16 unit grid).
nonisolated struct HomeTick: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 16
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 3.6 * s, y: rect.minY + 8.4 * s))
        p.addLine(to: CGPoint(x: rect.minX + 6.5 * s, y: rect.minY + 11.3 * s))
        p.addLine(to: CGPoint(x: rect.minX + 12.4 * s, y: rect.minY + 4.9 * s))
        return p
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

/// Home's first screen, top to bottom: the top row, the workout card, the
/// tiles, the button's slot. Every child keeps its own height (its spacing
/// is its padding) except the card at `flexible`, which takes what's left
/// of `fold.fit`, inside `bodyRange`: it is the part that gives on a small
/// phone (inside it the figure, then the title, then the padding:
/// `HomeCardMetrics`). The layout then holds `fold.full`, so whatever
/// follows starts below the screen's bottom edge and the first screen ends
/// on the slot, clear of the nav. Without a fold the card is as tall as it
/// may be.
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

// MARK: - The greeting's line (L4)

/// Home's date: "Sun, Dec 6", as every other tab's header writes it
/// (`Day.header`), in the phone's language.
enum HomeDate {
    static func line(_ date: Date, locale: Locale = .autoupdatingCurrent) -> String {
        date.formatted(Date.FormatStyle(locale: locale).weekday(.abbreviated).month(.abbreviated).day())
    }

    /// The width the greeting may take on a line `width` wide (inside the
    /// gutters) beside a date `date` wide: the date keeps its whole width,
    /// the gap stays, and the greeting gives first.
    static func greetingRoom(lineWidth width: CGFloat, date: CGFloat) -> CGFloat {
        max(0, width - date - HomeLook.greetingDateGap)
    }
}

/// The line under Home's top row (L4, design/bruut-ahead/home-header-L4.png):
/// the greeting on the left gutter, white 86%, and the date on the right
/// one, white 64%, both SF Pro Medium 15. The date keeps its whole width;
/// a long greeting shrinks a little (to 80%), then truncates, so the two
/// never touch, even on an iPhone SE.
struct HomeGreetingLine: View {
    let greeting: String
    /// Nil: the greeting alone.
    var date: Date?
    var identifier: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: HomeLook.greetingDateGap) {
            Text(greeting)
                .foregroundStyle(Color.white.opacity(HomeLook.greetingInk))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(identifier)
            if let date {
                Text(HomeDate.line(date))
                    .foregroundStyle(Color.white.opacity(HomeLook.dateInk))
                    .lineLimit(1)
                    .fixedSize()
                    .layoutPriority(1)
                    .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .accessibilityIdentifier("homeDate")
            }
        }
        .font(HomeLook.greetingLine)
    }
}
