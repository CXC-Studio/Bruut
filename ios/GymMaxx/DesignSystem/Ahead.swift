import SwiftUI
import UIKit

// The Bruut AHEAD kit (design/bruut-ahead/DESIGN.md, "Look" and "Type"):
// wide titles and big numbers in Unbounded Bold at a tight -3.5%, flat
// #101012 tiles at radius 22, the stats row ("48 min · 6 lifts · 20 sets"),
// grey pills, the lift row, the one-line header with a back button, the
// week's squares and the superset bracket. Screens name these steps and
// pieces instead of writing sizes and colours of their own.

// MARK: - Type

/// The wide steps: Unbounded Bold at these sizes. Words stay normal case.
enum Wide: CGFloat {
    /// 112: a Progress page's hero numeral ("11" weeks, "9" records).
    case mega = 112
    /// 96: Health's readiness score.
    case score = 96
    /// 84: the log sheet's number.
    case entry = 84
    /// 92: the library's count.
    case giant = 92
    /// 72: the week done hero, "4 of 4".
    case hero = 72
    /// 64: the Done screen's weight moved.
    case number = 64
    /// 56: a Health hero's headline ("Ready.", "7,412", "58oz", "Sam").
    case verdict = 56
    /// 54: Home's day, "Push Day".
    case day = 54
    /// 48: Train's and the preview's day, "My plan".
    case title = 48
    /// 44: the Calendar door's count.
    case door = 44
    /// 40: a program's name, the how-to's lift, the record's number.
    case screen = 40
    /// 36: Profile's name.
    case profile = 36
    /// 34: the plan editor's name.
    case sheet = 34
    /// 32: the logger's lift.
    case lift = 32
    /// 30: a Health hero's judging figure ("78", "10,000") and the no-data
    /// title ("Pull runs / as written.").
    case judge = 30
    /// 28: a long lift name in the logger, the swap sheet's lift.
    case liftLong = 28
    /// 26: the rest countdown.
    case rest = 26
    /// 24: the rest day tile, a big row number.
    case tile = 24
    /// 22: the weight pad's digits.
    case pad = 22
    /// 20: the stats row's numbers and the pad's digits.
    case stat = 20
    /// 19: a program's name on a tile.
    case name = 19
    /// 18: a Steps or Water stat, a measurement's value.
    case figure = 18
    /// 17: the set table's numbers.
    case cell = 17
    /// 16: a lift row's weight, the record card's lift.
    case row = 16
    /// 15: a Health row's number ("3 of 5"), a header's count.
    case value = 15
    /// 14: the rack's size, a last top set.
    case small = 14
    /// 13: a readiness square's score.
    case chip = 13
    /// 12.5: a weight inside a line of text, a count.
    case micro = 12.5

    /// Tracking at -3.5% of the size.
    var tracking: CGFloat { -0.035 * rawValue }
}

extension Font {
    /// Unbounded Bold at a wide step. It follows Dynamic Type like the
    /// system styles do, capped as `display` is, so the biggest numbers
    /// still fit at the largest sizes.
    static func wide(_ step: Wide) -> Font {
        let size = step.rawValue
        let style: UIFont.TextStyle = size >= 34 ? .largeTitle : size >= 20 ? .title2 : .body
        let scaled = UIFontMetrics(forTextStyle: style).scaledValue(for: size)
        let cap: CGFloat = size >= 60 ? 1.15 : 1.35
        return Font.custom(AheadFont.bold, fixedSize: min(scaled, size * cap))
    }
}

/// The bundled face (Resources/Fonts, `UIAppFonts` in project.yml).
enum AheadFont {
    static let bold = "Unbounded-Bold"
}

extension View {
    /// A wide title or number: Unbounded Bold at the step, -3.5% tracking.
    func wide(_ step: Wide) -> some View {
        font(.wide(step)).tracking(step.tracking)
    }
}

// MARK: - Colours

/// The AHEAD greys and fills that the tokens in `Sprint` don't name.
enum Ahead {
    /// #6D6D74: the set table's column caps.
    static let columnInk = Color(red: 0.427, green: 0.427, blue: 0.455)
    /// A pad digit.
    static let key = BruutColor.key
    /// A pad function key.
    static let fnKey = BruutColor.raised
    /// A program week still to come, a ring's unfilled part.
    static let toCome = BruutColor.track
    /// A circle or a planned day at a page's head. It was black 30% while
    /// the head was a wash; on the plain page that is darker than the page.
    static let onWash = BruutColor.raised
    /// A sheet that holds a keypad (the log sheet): the page.
    static let sheet = BruutColor.page
    /// The radius of every tile.
    static let tileRadius: CGFloat = Radius.card
    /// The side inset of a screen's words (22 pt in the mockups).
    static let inset: CGFloat = 22
}

// MARK: - Tile

extension View {
    /// A flat tile: the container, radius 22, 1 pt shared inner stroke. A
    /// shared picture passes its own `fill`.
    func aheadTile(radius: CGFloat = Ahead.tileRadius, fill: Color = Sprint.s1) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: .rect(cornerRadius: radius, style: .continuous))
            .clipShape(.rect(cornerRadius: radius, style: .continuous))
            .sprintStroke(radius: radius)
    }
}

/// A tile's head: small caps on the left ("CHEST"), a count or word on the
/// right, 36 tall, then the hairline.
struct TileHead: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Caps(text: title)
                Spacer(minLength: Space.g2)
                if let trailing {
                    Text(trailing).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted).lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 36)
            TileRule()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// A pushed AHEAD page: no bar (its `BackHeader` is the way back),
    /// the edge swipe kept, on the plain page.
    func aheadPage() -> some View {
        toolbarVisibility(.hidden, for: .navigationBar)
            .navigationBarBackButtonHidden(true)
            .keepsSwipeBack()
            .background(Sprint.bg.ignoresSafeArea())
    }
}

/// A hairline inside a tile: white 6%.
struct TileRule: View {
    var body: some View {
        Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1).accessibilityHidden(true)
    }
}

// MARK: - Stats row

/// One stat in a row: a wide number and its word.
struct AheadStat: Identifiable {
    let value: String
    let word: String
    var gold = false
    var id: String { "\(value)-\(word)" }
}

/// "48 min · 6 lifts · 20 sets": numbers at 20, words grey at 13, 22 apart.
/// It drops to two lines rather than shrink the numbers.
struct StatsRow: View {
    let stats: [AheadStat]
    var step: Wide = .stat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 20) { items }
            VStack(alignment: .leading, spacing: 6) { items }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stats.map { "\($0.value) \($0.word)" }.joined(separator: ", "))
    }

    private var items: some View {
        ForEach(stats) { s in
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(s.value)
                    .wide(step)
                    .foregroundStyle(s.gold ? Sprint.gold : Color.white)
                    .lineLimit(1)
                    .fixedSize()
                Text(s.word)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(s.gold ? Sprint.gold : Sprint.muted)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }
}

// MARK: - Grey pill

/// A grey pill: 34 tall, #1D1D20, fully rounded, 44 to tap. Never the
/// primary. The label for a `Button` or `NavigationLink` with `.plain`.
struct GreyPill: View {
    let title: String
    var icon: String? = nil
    /// Black 30% on a wash instead of the grey.
    var onWash = false

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon).font(.caption.weight(.bold)).accessibilityHidden(true)
            }
            Text(title).font(.footnote.weight(.semibold)).lineLimit(1)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, Space.g3)
        .frame(minHeight: 34)
        .background(onWash ? Ahead.onWash : Sprint.s2, in: .capsule)
        .frame(minHeight: Space.minHit)
        .contentShape(.rect)
    }
}

// MARK: - Lift row

/// One lift on a tile: the kit tile (30), the name over its scheme, and the
/// weight on the right with LB or EACH in small caps. `inline` puts the
/// scheme and weight on one line under the name ("4 × 8 · 185 lb"), so a
/// long name never cuts. Rows are 40 tall, 44 inline.
struct AheadLiftRow: View {
    let name: String
    let glyph: EquipmentGlyph.Kind
    let scheme: String
    let weight: String
    var unit: String? = nil
    var inline = false
    /// Done in the workout under way: a green tick on the right.
    var done = false
    var record = false

    var body: some View {
        HStack(spacing: Space.g3) {
            LiftThumb(name: name, glyph: glyph, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if inline {
                    inlineLine
                } else {
                    Text(scheme)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Space.g2)
            if !inline {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(weight)
                        .wide(.row)
                        .foregroundStyle(record ? Sprint.gold : Color.white)
                    if let unit {
                        Text(unit)
                            .font(.caption2.weight(.bold))
                            .textCase(.uppercase)
                            .foregroundStyle(Sprint.muted)
                    }
                }
                .lineLimit(1)
                .fixedSize()
            }
            if done {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Sprint.done)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: inline ? 44 : 40)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(scheme), \(spokenWeight)\(done ? ", done" : "")")
    }

    /// "4 × 8 · 185 lb", the weight wide and white.
    private var inlineLine: some View {
        let symbol = Units.current.symbol
        let unitWord = (unit ?? symbol).lowercased()
        let hasWeight = !(weight == "BW" || weight == "–" || weight.isEmpty)
        let number = Text(weight).font(.wide(.micro)).foregroundStyle(Color.white)
        return Group {
            if hasWeight {
                Text("\(scheme) · \(number) \(unitWord == "each" ? "\(symbol) each hand" : unitWord)")
            } else {
                Text(scheme)
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(Sprint.muted)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    private var spokenWeight: String {
        switch weight {
        case "BW": "body weight"
        case "–", "": "no weight yet"
        default: "\(weight) \(Units.current.spoken)\(unit.map { " \($0)" } ?? "")"
        }
    }
}

// MARK: - Header with a back button

/// A pushed page's header: the back circle (40), then one line,
/// "Fri, Dec 4 · Programs", white 86%, and anything on the right. No big
/// title: the hero under it says what the page is.
struct BackHeader<Trailing: View>: View {
    let title: String
    /// The old wash's circle, or the one back circle (`BruutBackCircle`).
    let onWash: Bool
    let date: String
    let back: (() -> Void)?
    let trailing: Trailing
    @Environment(\.dismiss) private var dismiss

    init(title: String, onWash: Bool = false, date: String = Day.today, back: (() -> Void)? = nil,
         @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.onWash = onWash
        self.date = date
        self.back = back
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: Space.g3) {
            Button { if let back { back() } else { dismiss() } } label: {
                Group {
                    if onWash {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 40, height: 40)
                            .background(Ahead.onWash, in: .circle)
                    } else {
                        // The one back circle (BruutPageHeader).
                        BruutBackCircle()
                    }
                }
                .contentShape(MinHitShape())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            .accessibilityIdentifier("back")
            Text("\(date) · \(title)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.g2)
            trailing
        }
        .frame(minHeight: Space.minHit)
    }
}

extension BackHeader where Trailing == EmptyView {
    init(title: String, onWash: Bool = false, date: String = Day.today, back: (() -> Void)? = nil) {
        self.init(title: title, onWash: onWash, date: date, back: back) { EmptyView() }
    }
}

/// A round icon button for a header: 40 drawn, 44 to tap, on the raised
/// fill.
struct HeaderCircle: View {
    let systemName: String
    let label: String
    var onWash = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(width: 40, height: 40)
                .background(onWash ? Ahead.onWash : Sprint.s2, in: .circle)
                .contentShape(MinHitShape())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - The week

/// One day of `AheadWeek`.
struct AheadDay: Identifiable, Equatable {
    enum Kind: Equatable {
        /// Trained: green with a dark tick.
        case trained
        /// The plan has a workout that day and it isn't done.
        case planned
        /// Nothing planned, or past and missed.
        case empty
    }

    let id: Int
    let letter: String
    let kind: Kind
    var isToday = false
}

/// The week as seven squares, Monday first, 36 pt, r12, 8 apart, the
/// letter inside: green with a dark tick on a day trained, today a 2 pt
/// white ring, a planned day black 30% with a 4 pt white dot, the rest
/// faint.
struct AheadWeek: View {
    let days: [AheadDay]
    var side: CGFloat = 36

    private static let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(days.enumerated()), id: \.element.id) { i, d in
                square(d)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken(d, name: days.count == 7 ? Self.names[i] : d.letter))
            }
        }
    }

    private func square(_ d: AheadDay) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ZStack {
            switch d.kind {
            case .trained:
                shape.fill(Sprint.green)
                Image(systemName: "checkmark")
                    .font(.footnote.weight(.black))
                    .foregroundStyle(BoardPalette.greenInk)
            case .planned:
                shape.fill(Ahead.onWash)
                VStack(spacing: 2) {
                    Text(d.letter).font(.caption2.weight(.bold)).foregroundStyle(Color.white)
                    Circle().fill(Color.white).frame(width: 4, height: 4)
                }
            case .empty:
                shape.fill(Color.white.opacity(0.07))
                Text(d.letter).font(.caption2.weight(.bold)).foregroundStyle(Color.white.opacity(0.45))
            }
        }
        .frame(width: side, height: side)
        .overlay {
            if d.isToday { shape.strokeBorder(Color.white, lineWidth: 2) }
        }
    }

    private func spoken(_ d: AheadDay, name: String) -> String {
        let state: String
        switch d.kind {
        case .trained: state = "trained"
        case .planned: state = "planned"
        case .empty: state = "nothing planned"
        }
        return "\(name)\(d.isToday ? ", today" : ""), \(state)"
    }
}

extension AheadWeek {
    /// This week from the log and the program's plan.
    /// - Parameters:
    ///   - trained: days trained this week, 0 for Monday.
    ///   - today: today's index, 0 for Monday.
    ///   - plan: the program's week, a letter per day, "-" for rest.
    init(trained: Set<Int>, today: Int, plan: [Character], side: CGFloat = 36) {
        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        let days: [AheadDay] = (0..<7).map { (i: Int) -> AheadDay in
            let planned: Bool = (i < plan.count) && (plan[i] != "-")
            let kind: AheadDay.Kind = trained.contains(i) ? .trained : ((planned && i >= today) ? .planned : .empty)
            return AheadDay(id: i, letter: letters[i], kind: kind, isToday: i == today)
        }
        self.init(days: days, side: side)
    }
}

// MARK: - Superset

/// A superset's head inside a tile: "SUPERSET · REST 1:30 AFTER BOTH" caps
/// and Break on the right.
struct SupersetHead: View {
    let rest: Int
    var breakID: String = "break"
    let onBreak: () -> Void

    var body: some View {
        HStack(spacing: Space.g2) {
            Caps(text: "Superset · rest \(TimeInterval(rest).clock) after both", color: Sprint.muted)
            Spacer(minLength: Space.g2)
            Button("Break", action: onBreak)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(minHeight: Space.minHit)
                .contentShape(.rect)
                .buttonStyle(.plain)
                .accessibilityIdentifier(breakID)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
    }
}

/// The A1 / A2 tag and the 2 pt white 28% bracket down the block's left.
struct SupersetTag: View {
    let tag: String
    /// Where the bracket runs: the first row's lower half, the second's upper.
    let first: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(tag)
                .font(.caption2.weight(.heavy))
                .foregroundStyle(Sprint.muted)
                .frame(width: 18, alignment: .leading)
            VStack(spacing: 0) {
                Rectangle().fill(first ? Color.clear : Color.white.opacity(0.28))
                Rectangle().fill(first ? Color.white.opacity(0.28) : Color.clear)
            }
            .frame(width: 2)
        }
        .frame(width: 26)
        .padding(.leading, 12)
        .accessibilityHidden(true)
    }
}

// MARK: - Program wave

/// A program's four weeks as bars: green done, white this week, dark to
/// come, labelled WEEK 1, WEEK 2, WEEK 3, LIGHTER.
struct WaveBars: View {
    /// This week, 0 to 3.
    let week: Int
    var height: CGFloat = 5
    var labels = true

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { (i: Int) in
                VStack(alignment: .leading, spacing: 6) {
                    Capsule()
                        .fill(i < week ? Sprint.green : (i == week ? Color.white : Ahead.toCome))
                        .frame(height: height)
                    if labels {
                        Text(i == 3 ? "LIGHTER" : "WEEK \(i + 1)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(i == week ? Color.white : Sprint.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Week \(week + 1) of 4\(week == 3 ? ", the lighter week" : "")")
    }
}
