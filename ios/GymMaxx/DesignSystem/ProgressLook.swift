import SwiftUI

// Progress's own look (design/bruut-ahead/progress-tab.html, C · Bento, and
// progress-pages.html): the tab's hero (a numeral 80, its noun and state),
// the lines on the right, the twelve weeks, the stats row, the tiles' caps
// and chevrons, the badge ring, and the frame every page behind the tab
// shares (the day's wash, back top left, the same hero). The sizes and
// colours live here, in the kit, so the Progress pages name them instead
// of writing literals. Tiles are AHEAD's (`aheadTile`), caps are Train's
// (`TrainCaps`), so Progress reads as the same app.

/// Progress's type, colour and sizes.
enum ProgressLook {
    // MARK: Type

    /// The hero's numeral, Unbounded Bold 80 at -6%.
    static let heroSize: CGFloat = 80
    static var heroNumber: Font { TileType.number(heroSize) }
    /// The noun beside it, Unbounded 21, and the state under the noun, Inter Bold 14.
    static let nounSize: CGFloat = 21
    static var heroNoun: Font { TileType.number(nounSize) }
    static var heroState: Font { .system(size: 14, weight: .bold) }
    /// The lines on the right of the hero, Inter Semibold 13.
    static let sideSize: CGFloat = 13
    /// A sentence under a page's hero, Inter Semibold 15.
    static let sentenceSize: CGFloat = 15
    /// The stats row: numbers Unbounded 20, words Inter Medium 14.
    static var statNumber: Font { TileType.number(20) }
    static var statWord: Font { .system(size: 14, weight: .medium) }
    /// A max cell: the lift Inter Semibold 12, the max Unbounded 22, the
    /// rise Inter Bold 12.
    static var cellName: Font { .system(size: 12, weight: .semibold) }
    static var cellValue: Font { TileType.number(22) }
    static var rise: Font { .system(size: 12, weight: .bold) }
    /// "All lifts ›", a tile's right-hand words, Inter Semibold 12.5.
    static var tileAction: Font { .system(size: 12.5, weight: .semibold) }
    /// A small tile's number at its foot (Unbounded 18 or 22) and its word
    /// (Inter Medium 11.5 or 12).
    static func footNumber(_ size: CGFloat) -> Font { TileType.number(size) }
    static var footWord: Font { .system(size: 12, weight: .medium) }
    static var footWordSmall: Font { .system(size: 11.5, weight: .medium) }
    /// The records tile's count, Unbounded 30, and its newest set, Unbounded 16.
    static var recordCount: Font { TileType.number(30) }
    static var recordSet: Font { TileType.number(16) }
    static var recordTail: Font { .system(size: 12.5, weight: .medium) }
    /// Caps at a tile's foot, Inter Bold 10, 8% tracking.
    static var footCaps: Font { .system(size: 10, weight: .bold) }
    /// A wide tile's title: Unbounded 30 (the year) or 24 (the month).
    static func tileTitle(_ size: CGFloat) -> Font { TileType.number(size) }
    /// A tile's line, Inter Medium 13.
    static let lineSize: CGFloat = 13
    static var line: Font { .system(size: lineSize, weight: .medium) }
    /// The chevron after "All lifts".
    static var actionChevron: Font { .system(size: 11, weight: .bold) }
    /// "Not logged" in a max cell, Inter Semibold 14.
    static var notLogged: Font { .system(size: 14, weight: .semibold) }
    /// A quiet tile's words, Inter Semibold 15.
    static var quietTitle: Font { .system(size: 15, weight: .semibold) }
    /// A sentence under a hero or a chart, Inter Semibold 15.
    static var sentence: Font { .system(size: sentenceSize, weight: .semibold) }
    /// A switch on the wash: the picked option Inter Bold, the others Semibold.
    static func switchWord(_ size: CGFloat, on: Bool) -> Font { .system(size: size, weight: on ? .bold : .semibold) }
    /// A pill on the wash, Inter Semibold 12.5.
    static var pill: Font { .system(size: 12.5, weight: .semibold) }
    /// A row on a page's tile: the date's day Unbounded 18, a top set
    /// Unbounded 14.5 and the rest Inter Semibold 13, the line under it
    /// Inter Medium 12, the right-hand word Inter Bold 12.5, a name Inter
    /// Semibold 14.5, a row's value Unbounded 15.
    static var rowDay: Font { TileType.number(18) }
    static var rowTop: Font { TileType.number(14.5) }
    static var rowRest: Font { .system(size: 13, weight: .semibold) }
    static var rowSub: Font { .system(size: 12, weight: .medium) }
    static var rowRight: Font { .system(size: 12.5, weight: .bold) }
    static var rowName: Font { .system(size: 14.5, weight: .semibold) }
    static var rowValue: Font { TileType.number(15) }
    static var rowMax: Font { TileType.number(18) }
    /// A calendar square's date, Inter 13 (bold on a day trained), and the
    /// month's caps over its first day, Inter Heavy 7.
    static func calNumber(bold: Bool) -> Font { .system(size: 13, weight: bold ? .bold : .semibold) }
    static var calTag: Font { .system(size: 7, weight: .heavy) }
    /// The search field on the wash, Inter Medium 14.5.
    static var search: Font { .system(size: 14.5, weight: .medium) }

    // MARK: Colour

    /// #B9B9BF: a tile's right-hand words, a max cell's lift.
    static let second = Sprint.muted
    /// #8D8D94: captions.
    static let quiet = TileInk.quiet
    /// #55555B: a tile's chevron, a month's older weeks.
    static let chevron = Color(red: 0.333, green: 0.333, blue: 0.357)
    /// #26262B: a day not trained in the calendar tile.
    static let off = TileInk.ghost
    /// #2C2C31: the badge ring's track.
    static let ringTrack = Ahead.toCome
    /// White 78% and 66%: words on the wash.
    static let sideInk = Color.white.opacity(0.78)
    static let washWord = Color.white.opacity(0.66)
    /// Black 25%: a week's missed bar on the wash.
    static let missed = Color.black.opacity(0.25)
    /// #3A2600: a date on a gold square.
    static let goldInk = Color(red: 0.227, green: 0.149, blue: 0.0)
    /// Gold at 80%: a record's word after its number.
    static let goldWord = Sprint.gold.opacity(0.8)

    // MARK: Sizes

    /// The gap between tiles.
    static let gap: CGFloat = 10
    /// The tiles at the mockup's heights.
    static let maxesHeight: CGFloat = 168
    static let pairHeight: CGFloat = 140
    static let trioHeight: CGFloat = 124
    static let yearHeight: CGFloat = 104
    static let monthHeight: CGFloat = 118

    // MARK: Words

    /// A line of `ProgressWords` at `size`: plain runs in `plain`, bold
    /// white, gold and green in their colours.
    static func text(_ words: ProgressWords, size: CGFloat, plain: Color, weight: Font.Weight = .medium) -> Text {
        var out = AttributedString()
        for run in words.runs {
            var part = AttributedString(run.text)
            switch run.ink {
            case .plain:
                part.font = Font.system(size: size, weight: weight)
                part.foregroundColor = plain
            case .bold:
                part.font = Font.system(size: size, weight: .bold)
                part.foregroundColor = Color.white
            case .gold:
                part.font = Font.system(size: size, weight: .bold)
                part.foregroundColor = Sprint.gold
            case .green:
                part.font = Font.system(size: size, weight: .bold)
                part.foregroundColor = Sprint.green
            }
            out += part
        }
        return Text(out)
    }
}

// MARK: - The hero

/// "11 weeks / on target": the numeral Unbounded 80 at -6%, the noun
/// Unbounded 21 beside it (12% of the numeral away), the state under the
/// noun in Inter Bold 14 (white on the wash, after a green disc when
/// `tick`). The numeral's box is trimmed to its figures, as the mockup's
/// line height 0.8 draws it.
struct ProgressHero: View {
    let number: String
    let noun: String
    var state: String = ""
    var tick = false
    var numberColor: Color = .white
    var nounColor: Color = .white
    var stateColor: Color = .white
    var size: CGFloat = ProgressLook.heroSize

    var body: some View {
        HStack(alignment: .top, spacing: size * 0.12) {
            Text(number)
                .font(TileType.number(size))
                .tracking(-0.06 * size)
                .foregroundStyle(numberColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, -size * 0.22)
                .padding(.bottom, -size * 0.22)
                .contentTransition(.numericText())
            VStack(alignment: .leading, spacing: size * 0.06) {
                Text(noun)
                    .font(TileType.number(size * 0.26))
                    .tracking(-0.03 * size * 0.26)
                    .foregroundStyle(nounColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !state.isEmpty {
                    HStack(spacing: 7) {
                        if tick { GreenTick(size: 16) }
                        Text(state)
                            .font(ProgressLook.heroState)
                            .foregroundStyle(stateColor)
                            .lineLimit(2)
                            .minimumScaleFactor(0.9)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.top, size * 0.01)
            .layoutPriority(-1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([number, noun, state].filter { !$0.isEmpty }.joined(separator: " "))
        .accessibilityAddTraits(.isHeader)
    }
}

/// The two lines on the right of a hero, right-aligned: Inter Semibold 13,
/// white 78% with the lead white and bold.
struct ProgressSideLines: View {
    let first: ProgressWords
    let second: ProgressWords
    var color: Color = ProgressLook.sideInk

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            if !first.isEmpty {
                ProgressLook.text(first, size: ProgressLook.sideSize, plain: color, weight: .semibold)
            }
            if !second.isEmpty {
                ProgressLook.text(second, size: ProgressLook.sideSize, plain: color, weight: .semibold)
            }
        }
        .multilineTextAlignment(.trailing)
        .lineLimit(2)
        .minimumScaleFactor(0.85)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// A sentence under a page's hero: Inter Semibold 15, white 78%, the lead
/// white and bold.
struct ProgressSentence: View {
    let words: ProgressWords

    var body: some View {
        ProgressLook.text(words, size: ProgressLook.sentenceSize, plain: ProgressLook.sideInk, weight: .semibold)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Twelve weeks

/// Twelve weeks on the wash, oldest left: a column per week, 6 apart, a bar
/// per workout of the week's target (3 apart, r2.5): green done, black 25%
/// missed; this week's bars still to come a 1.3 pt white 70% outline.
struct WeekBars: View {
    let weeks: [WeekColumn]
    var height: CGFloat = 34

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(weeks) { w in
                column(w)
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private func column(_ w: WeekColumn) -> some View {
        let rows = max(1, w.target)
        let bar = max(2, (height - CGFloat(rows - 1) * 3) / CGFloat(rows))
        return VStack(spacing: 3) {
            ForEach(0..<rows, id: \.self) { (k: Int) in
                let shape = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                Group {
                    if k < w.done {
                        shape.fill(Sprint.green)
                    } else if w.current {
                        shape.strokeBorder(Color.white.opacity(0.7), lineWidth: 1.3)
                    } else {
                        shape.fill(ProgressLook.missed)
                    }
                }
                .frame(height: bar)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var spoken: String {
        let hit = weeks.filter { !$0.current && $0.done >= $0.target }.count
        return "Last \(weeks.count) weeks: \(hit) on target"
    }
}

// MARK: - The stats row

/// One stat: a number and its word, gold for records.
struct ProgressStat: Identifiable, Equatable {
    let value: String
    let word: String
    var gold = false
    var id: String { "\(value)|\(word)" }
}

/// "57 workouts · 13 records · ▲7% stronger": numbers Unbounded 20, words
/// Inter Medium 14 white 66% (gold with a gold number), 20 apart; on a
/// narrow phone 14 apart, then smaller.
struct ProgressStats: View {
    let stats: [ProgressStat]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 20) { items }
            HStack(alignment: .firstTextBaseline, spacing: 14) { items }
            VStack(alignment: .leading, spacing: 6) { items }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stats.map { "\($0.value) \($0.word)" }.joined(separator: ", "))
    }

    private var items: some View {
        ForEach(stats) { s in
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(s.value)
                    .font(ProgressLook.statNumber)
                    .tracking(-0.03 * 20)
                    .foregroundStyle(s.gold ? Sprint.gold : Color.white)
                if !s.word.isEmpty {
                    Text(s.word)
                        .font(ProgressLook.statWord)
                        .foregroundStyle(s.gold ? Sprint.gold : ProgressLook.washWord)
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
    }
}

// MARK: - Tile pieces

/// A row's chevron: the Bruut glyph in the third grey.
struct TileChevron: View {
    var body: some View {
        BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey3)
            .accessibilityHidden(true)
    }
}

/// A tile's top row: caps on the left, a chevron or words on the right.
struct ProgressTileHead: View {
    let caps: String
    var action: String? = nil
    var chevron = false
    /// Grey words on the right ("13 in 3 months"), no chevron.
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .center, spacing: Space.g2) {
            TrainCaps(text: caps)
            Spacer(minLength: 4)
            if let action {
                HStack(spacing: 5) {
                    Text(action)
                    Image(systemName: "chevron.right").font(ProgressLook.actionChevron)
                }
                .font(ProgressLook.tileAction)
                .foregroundStyle(ProgressLook.second)
                .lineLimit(1)
                .fixedSize()
            } else if let trailing {
                Text(trailing)
                    .font(ProgressLook.tileAction)
                    .foregroundStyle(ProgressLook.quiet)
                    .lineLimit(1)
                    .fixedSize()
            } else if chevron {
                TileChevron()
            }
        }
        .frame(height: 16)
    }
}

/// A number and its word at a small tile's foot: "20 of 46", "75 sets".
struct TileFoot: View {
    let number: String
    let word: String
    var size: CGFloat = 18
    var color: Color = .white
    var wordColor: Color = ProgressLook.quiet

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(number)
                .font(ProgressLook.footNumber(size))
                .tracking(-0.04 * size)
                .foregroundStyle(color)
            Text(word)
                .font(size > 20 ? ProgressLook.footWord : ProgressLook.footWordSmall)
                .foregroundStyle(wordColor)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}

/// A medal inside a ring: the ring's white arc is `fraction` (earned of
/// all) on a #2C2C31 track, starting at 12 o'clock.
struct MedalRing<Content: View>: View {
    let fraction: Double
    var size: CGFloat = 50
    var line: CGFloat = 4
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Circle().stroke(ProgressLook.ringTrack, lineWidth: line)
            Circle()
                .trim(from: 0, to: max(0, min(1, fraction)))
                .stroke(Color.white.opacity(0.95), style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            content
        }
        .padding(line / 2)
        .frame(width: size, height: size)
    }
}

/// Year in Iron's three pages, turned −6°, 0° and 6°: two greys and the
/// white one in front.
struct YearPagesMark: View {
    var width: CGFloat = 26
    var height: CGFloat = 36

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { (i: Int) in
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(i == 2 ? Sprint.primary : (i == 0 ? Color(red: 0.227, green: 0.227, blue: 0.251)
                                                           : Color(red: 0.290, green: 0.290, blue: 0.322)))
                    .frame(width: width, height: height)
                    .rotationEffect(.degrees(Double(i - 1) * 6))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - A page behind the tab

extension View {
    /// A Progress page's frame: the page black (no wash; `rest` is kept for
    /// callers), its fade under the status bar, no bar (the header's back
    /// is the way back, top left), the edge swipe kept.
    func progressPage(rest: Bool = DayKind.isRest) -> some View {
        bruutBackground(BruutColor.page)
            .statusFade(BruutColor.page)
            .aheadPage()
    }
}

/// A Progress page's header: back top left (40, black 30% on the wash),
/// "Sun, Dec 6 · Records", and anything on the right.
struct ProgressPageHeader<Trailing: View>: View {
    let title: String
    let trailing: Trailing

    init(title: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        BackHeader(title: title, onWash: true, date: Day.header(HomeDemo.now)) { trailing }
    }
}

extension ProgressPageHeader where Trailing == EmptyView {
    init(title: String) {
        self.init(title: title) { EmptyView() }
    }
}

// MARK: - On the wash

/// A switch (ui.js UI.SEG): the raised track, the picked option on the key
/// fill in white, the others in grey. The name is kept for its callers.
struct WashSwitch<Option: Hashable>: View {
    let options: [Option]
    let selected: Option
    let title: (Option) -> String
    var height: CGFloat = 34
    var small = false
    var identifier: (Option) -> String = { _ in "" }
    var label = ""
    let select: (Option) -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { o in
                let on = o == selected
                Button {
                    guard !on else { return }
                    Feel.selection()
                    select(o)
                } label: {
                    Text(title(o))
                        .font(BruutFont.text(small ? 12 : 13, .semibold, type))
                        .foregroundStyle(on ? BruutColor.text : BruutColor.grey1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, small ? 4 : 8)
                        .frame(maxWidth: .infinity)
                        .frame(height: height - 4)
                        .background(on ? BruutColor.key : Color.clear, in: .rect(cornerRadius: 8, style: .continuous))
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier(identifier(o))
            }
        }
        .padding(2)
        .frame(height: height)
        .background(BruutColor.raised, in: .rect(cornerRadius: 10, style: .continuous))
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A small pill on the wash, 28 tall: a kit glyph or a symbol and words.
struct WashPill: View {
    let title: String
    var glyph: EquipmentGlyph.Kind? = nil
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 7) {
            if let glyph {
                EquipmentIcon(kind: glyph, size: 16)
            } else if let symbol {
                Image(systemName: symbol).font(ProgressLook.actionChevron).accessibilityHidden(true)
            }
            Text(title).font(ProgressLook.pill).lineLimit(1).fixedSize()
        }
        .foregroundStyle(Color.white)
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .frame(height: 28)
        .background(Color.black.opacity(0.26), in: .capsule)
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
        .frame(minHeight: Space.minHit)
        .contentShape(.rect)
    }
}
