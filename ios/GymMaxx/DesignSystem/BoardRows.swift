import SwiftUI

// The board language's rows and stats (design-system.md §6.6): the one row
// for a lift, the small icon stat, the hero number and the week's squares.

// MARK: - Lift row

/// One lift on a board: glyph tile, name, sets × reps, the top weight as the
/// number with "each" under it for a dumbbell pair, and a mark on the right
/// (a green tick when it's done in the workout under way, a gold plate when
/// it set a record). The one lift row for Home, Train and the calendar. At
/// the largest text sizes the name sits above the numbers.
struct LiftRow: View {
    let name: String
    let glyph: EquipmentGlyph.Kind
    let scheme: String
    let weight: String
    var unit: String? = nil
    /// A lift finished in the workout under way: a green tick.
    var done = false
    /// It set a record: the number in gold, with the plate when `markSlot`.
    var record = false
    /// Keeps a plate-wide column on the right on every row, so a board
    /// where some lifts set records lines its numbers up.
    var markSlot = false
    var divider = true
    var thumb: CGFloat = 34
    /// What VoiceOver reads, when the screen words it its own way.
    var spoken: String? = nil

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Space.g3) {
            LiftThumb(name: name, glyph: glyph, size: thumb)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    title.lineLimit(3)
                    HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                        schemeText
                        number
                    }
                }
                Spacer(minLength: 0)
            } else {
                title
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: Space.g2)
                schemeText
                number.frame(minWidth: 48, alignment: .trailing)
            }
            if done {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Sprint.done)
                    .accessibilityHidden(true)
            }
            if markSlot {
                Group {
                    if record { BoardPlate(size: 15) } else { Color.clear.frame(width: 15, height: 15) }
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? "\(name), \(scheme), \(spokenWeight)\(done ? ", done" : "")")
    }

    private var title: some View {
        Text(name).font(.subheadline.weight(.semibold))
    }

    private var schemeText: some View {
        Text(scheme)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Sprint.muted)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }

    private var number: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(weight)
                .font(.numeral(24))
                .foregroundStyle(record ? Sprint.gold : Color.white)
                .lineLimit(1)
                .fixedSize()
            if let unit {
                Text(unit)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.5)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.muted)
            }
        }
    }

    private var spokenWeight: String {
        switch weight {
        case "BW": "body weight"
        case "–": "no weight yet"
        default: "\(weight) \(Units.current.spoken)\(unit.map { " \($0)" } ?? "")"
        }
    }
}

// MARK: - Board row

/// A plain row on a board: an optional icon tile, a title with an optional
/// detail line, a value on the right and a chevron when it opens something.
/// 48 tall, 56 with a detail line, a hairline under it from the title. For
/// settings, tools, readings, supplements and labs. The caller wraps it in
/// a `Button` or `NavigationLink` with `.pressFeel()` when it's tappable.
struct BoardRow: View {
    var icon: String? = nil
    let title: String
    var detail: String? = nil
    var value: String? = nil
    var chevron = false
    var divider = true

    var body: some View {
        HStack(spacing: Space.g3) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 30, height: 30)
                    .background(Sprint.s2, in: .rect(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.white).progressLine()
                if let detail {
                    Text(detail).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .progressLine()
                }
            }
            Spacer(minLength: Space.g2)
            if let value {
                Text(value).font(.footnote.weight(.medium)).foregroundStyle(Sprint.muted).lineLimit(1)
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: detail == nil ? 48 : 56)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Icon stat

/// One small stat: an icon, the number, a tiny label. Gold only for
/// records; `tint` colours the icon and number for another state (a goal
/// in green).
struct IconStat: View {
    enum Mark { case symbol(String), plate }
    let mark: Mark
    let value: String
    let label: String
    var gold = false
    var size: CGFloat = 22
    var tint: Color? = nil

    private var tone: Color? { gold ? Sprint.gold : tint }

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Group {
                switch mark {
                case .symbol(let name):
                    Image(systemName: name)
                        .font(.system(size: size * 0.62, weight: .bold))
                        .foregroundStyle(tone ?? Sprint.muted)
                case .plate:
                    BoardPlate(size: size * 0.68, color: tone ?? Sprint.muted)
                }
            }
            .frame(width: size * 0.8)
            Text(value)
                .font(.numeral(size))
                .foregroundStyle(tone ?? Color.white)
                .lineLimit(1)
                .contentTransition(.numericText())
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.6)
                .textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(label)")
    }
}

// MARK: - Stat cell

/// One cell of a stat grid (a board split into two or three columns by
/// hairlines, like Profile's estimated maxes or Steps' best, goal days and
/// streak): a tiny caps label, the number, an optional line under it, all
/// centred in the cell both ways with the same inset on every side. The
/// line wraps to centred lines rather than cutting off. Stat grids are
/// centred; a stat beside left-aligned text is an `IconStat` instead.
struct StatCell: View {
    let label: String
    let value: String
    var unit: String? = nil
    var sub: String? = nil
    var valueSize: CGFloat = 40
    var tint: Color = .white
    var subTint: Color = Sprint.muted
    var labelSize: CGFloat = 10
    var inset: CGFloat = 14
    /// The record plate beside the label, in this colour (Profile's
    /// "Records" in gold); nil for none.
    var plate: Color? = nil

    var body: some View {
        VStack(alignment: .center, spacing: 2) {
            HStack(spacing: 4) {
                if let plate { BoardPlate(size: 10, color: plate) }
                Text(label)
                    .font(.system(size: labelSize, weight: .semibold))
                    .tracking(0.6)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .bigNumber(valueSize, .heavy)
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let unit {
                    Text(unit).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
            }
            if let sub {
                Text(sub)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(subTint)
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(inset)
    }
}

// MARK: - Half board

/// A half-width board for a daily number such as steps. The tag and icon sit in the
/// header, a chevron when the board opens something, then the content on
/// the 14 pt inset. Two sit side by side and stretch to the same height.
/// The caller wraps it in a `Button` with `.pressFeel()` and says what it
/// is to VoiceOver.
struct HalfBoard<Content: View>: View {
    let icon: String
    let title: String
    var chevron = true
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Sprint.muted)
                        .accessibilityHidden(true)
                    Text(title).boardTag()
                        .minimumScaleFactor(0.8)
                }
            } trailing: {
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Sprint.faint)
                        .accessibilityHidden(true)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                content
            }
            .padding(.horizontal, 14)
            .padding(.top, Space.g3)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .boardCard()
    }
}

// MARK: - Hero number

/// A board's one big number: compressed upright figures at 64, the unit
/// beside it, and an optional change on the right (green when it's up).
struct HeroNumber: View {
    let value: String
    var unit: String? = nil
    var change: String? = nil
    var changeIsUp = true
    var size: CGFloat = TypeScale.xxl

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: Space.g2) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .bigNumber(size)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let unit {
                    Text(unit).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
            }
            Spacer(minLength: 0)
            if let change {
                Label(change, systemImage: changeIsUp ? "arrow.up" : "arrow.down")
                    .labelStyle(.titleAndIcon)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(changeIsUp ? Sprint.done : Sprint.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Week squares

/// One day in `WeekSquares`.
struct WeekSquare: Identifiable, Equatable {
    enum Kind: Equatable {
        /// A workout was saved that day; `record` when one set a record.
        case trained, record
        /// A rest day.
        case rest
        /// Earlier in the week with nothing logged.
        case open
        /// Today with nothing logged yet, and the days to come.
        case today, future
    }

    let id: Int
    let letter: String
    let kind: Kind
    var isToday = false
    /// The plan's letter for the day (Train's week: "A", "B"), drawn on an
    /// open, today or future square.
    var plan: String? = nil
}

/// The week as seven squares, Monday first: green with a tick for a day
/// trained, gold with the plate for a record, steel with a moon for rest,
/// today outlined in white, and the plan's letter on a day still to train.
struct WeekSquares: View {
    let days: [WeekSquare]
    var height: CGFloat = 34

    private static let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.element.id) { i, d in
                cell(d)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken(d, name: days.count == 7 ? Self.names[i] : d.letter))
            }
        }
    }

    /// "Wednesday, today, planned": the day, then what it holds.
    private func spoken(_ d: WeekSquare, name: String) -> String {
        let state: String
        switch d.kind {
        case .trained: state = "trained"
        case .record: state = "trained, a record"
        case .rest: state = "rest day"
        case .open: state = d.plan == nil ? "nothing logged" : "planned, not trained"
        case .today, .future: state = d.plan == nil ? "nothing planned" : "planned"
        }
        return "\(name)\(d.isToday ? ", today" : ""), \(state)"
    }

    private func cell(_ d: WeekSquare) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return VStack(spacing: 4) {
            Text(d.letter)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(d.isToday ? Color.white : Sprint.muted)
            ZStack {
                shape.fill(Self.fill(d.kind))
                switch d.kind {
                case .trained:
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .black)).foregroundStyle(BoardPalette.greenInk)
                case .record:
                    BoardPlate(size: 16, color: BoardPalette.goldInk)
                case .rest:
                    Image(systemName: "moon.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.white.opacity(0.8))
                case .open, .today, .future:
                    if let plan = d.plan {
                        Text(plan)
                            .font(.display(15, .heavy))
                            .foregroundStyle(Color.white.opacity(0.8))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
            }
            .frame(height: height)
            .overlay {
                if d.isToday { shape.strokeBorder(Color.white, lineWidth: 1.5) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    static func fill(_ k: WeekSquare.Kind) -> Color {
        switch k {
        case .trained: Sprint.done
        case .record: Sprint.gold
        case .rest: BoardPalette.steel
        case .open: BoardPalette.restCell
        case .today: Sprint.s2
        case .future: Color.white.opacity(0.035)
        }
    }
}

// MARK: - Date stack

/// One day as a row on a board (the day lists under Steps, Water, Eat and
/// the calendar): the date stacked on the left (the day's letters as a
/// label over its number as a stat numeral), then the state as a word in
/// its state colour ("Goal met" green, "2,100 short" white, "Rest" steel),
/// a muted detail line of real numbers ("1,050 eaten · 520 active"), and
/// a chevron when the row opens something. No box: hairlines between rows.
/// The whole row is one VoiceOver element that reads a sentence
/// (`DateStackText.spoken`). The caller wraps a tappable row in a `Button`
/// with `.pressFeel()`.
struct DateStack: View {
    let date: Date
    let state: String
    /// The state's colour, through `StateTone`: `.open` white, `.met`
    /// green, `.record` gold, `.rest` steel ink, `.caution` amber.
    var tone: DateStackTone = .open
    var detail: String? = nil
    var chevron = false
    var divider = true
    var isToday = false
    var calendar: Calendar = .current
    /// What VoiceOver reads, when the screen words it its own way.
    var spoken: String? = nil

    var body: some View {
        HStack(spacing: 14) {
            dateColumn
            VStack(alignment: .leading, spacing: 2) {
                Text(state)
                    .tTitle()
                    .foregroundStyle(StateTone.tint(tone.kind))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let detail {
                    Text(detail)
                        .tSub()
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Space.g2)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Sprint.faint)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g2)
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? DateStackText.spoken(date: date, state: state, detail: detail,
                                                           isToday: isToday, calendar: calendar))
    }

    /// "WED" over "2", centred in a fixed column so every row's words line up.
    private var dateColumn: some View {
        VStack(spacing: 0) {
            Caps(text: DateStackText.letters(date, calendar: calendar),
                 color: isToday ? Color.white : Sprint.muted)
            Text(DateStackText.number(date, calendar: calendar))
                .font(.numeralStat)
                .foregroundStyle(Color.white)
                .lineLimit(1)
        }
        .frame(minWidth: 34)
    }
}

/// What a day's state word says about it, which sets its colour. Kept apart
/// from `StateKind` so the pure word builders can return it.
nonisolated enum DateStackTone: Equatable, Sendable {
    /// Nothing to judge yet, or short of the goal: white.
    case open
    /// Goal met, trained, on target: green.
    case met
    /// A record or best day: gold.
    case record
    /// Rest, excused, nothing logged: steel ink.
    case rest
    /// Something to look at: amber.
    case caution
}

extension DateStackTone {
    var kind: StateKind {
        switch self {
        case .open: .open
        case .met: .trained
        case .record: .record
        case .rest: .rest
        case .caution: .caution
        }
    }
}

/// The words a `DateStack` row shows and says. Pure, for the tests: the
/// calendar carries the locale and time zone.
nonisolated enum DateStackText {
    /// "Wed": the day's short name, which the row sets in caps.
    static func letters(_ date: Date, calendar: Calendar) -> String {
        date.formatted(style(calendar).weekday(.abbreviated))
    }

    /// "2": the day of the month.
    static func number(_ date: Date, calendar: Calendar) -> String {
        "\(calendar.component(.day, from: date))"
    }

    /// "Wednesday, December 2", or "Today, Wednesday, December 2".
    static func dayName(_ date: Date, isToday: Bool = false, calendar: Calendar) -> String {
        let name = date.formatted(style(calendar).weekday(.wide).month(.wide).day())
        return isToday ? "Today, " + name : name
    }

    /// The row as one sentence: "Wednesday, December 2. Goal met. 8,421
    /// steps, goal 10,000." The detail's dots become commas for speech.
    static func spoken(date: Date, state: String, detail: String?, isToday: Bool = false,
                       calendar: Calendar) -> String {
        var parts = [dayName(date, isToday: isToday, calendar: calendar), state]
        if let detail, !detail.isEmpty {
            parts.append(detail.replacingOccurrences(of: " · ", with: ", "))
        }
        return parts.joined(separator: ". ") + "."
    }

    private static func style(_ calendar: Calendar) -> Date.FormatStyle {
        Date.FormatStyle(locale: calendar.locale ?? .autoupdatingCurrent, calendar: calendar,
                         timeZone: calendar.timeZone)
    }
}
