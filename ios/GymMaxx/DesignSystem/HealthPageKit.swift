import SwiftUI

// Existing design system components shared by Steps, Water, Body
// and the optional supplement log.

extension HealthLook {
    /// A row's grey line on a Health tile: Inter Medium 12.5.
    static var rowSub: Font { .system(size: 12.5, weight: .medium) }
    /// The no-data block's grey line and a page’s explanation.
    static var why: Font { .footnote.weight(.medium) }
    /// A pill's words: Inter Semibold 13.5.
    static var pill: Font { .system(size: 13.5, weight: .semibold) }
    /// The small words before a judging figure ("▲ 6", "avg"): Inter Semibold 12.
    static var figurePrefix: Font { .system(size: 12, weight: .semibold) }
    /// A unit in caps after a figure ("LB", "OZ"): Inter Semibold 9.5.
    static var figureUnit: Font { .system(size: 9.5, weight: .semibold) }
    /// A value's change under it ("▲ 9 min"): Inter Semibold 11.5.
    static var change: Font { .system(size: 11.5, weight: .semibold) }
    /// A row's state word on the right ("2 high", "Connect"): Inter Bold 14.
    static var rowWord: Font { .system(size: 14, weight: .bold) }
    /// A quiet row's grey value ("2nd weigh-in", "Saves 2"): Inter Semibold 13.
    static var rowQuiet: Font { .system(size: 13, weight: .semibold) }
    /// A footnote under the tiles.
    static var footnote: Font { .footnote.weight(.medium) }
    /// A tile head's grey words on the right: Inter Medium 12.5.
    static var headTrailing: Font { .system(size: 12.5, weight: .medium) }
    /// Caps over a block on a Health page: Inter Bold 10.5.
    static var pageCaps: Font { .system(size: 10.5, weight: .bold) }

    /// Footnotes and chart labels need contrast on dark tiles.
    static let footInk = Sprint.muted
    /// A row’s chevron.
    static let chevron = Sprint.muted
    /// #FF375F: Apple Health's heart on the Connect pill.
    static let healthPink = Color(red: 1.0, green: 0.216, blue: 0.373)
    /// #232327: a tag, a day square still filling.
    static let tag = Color(red: 0.137, green: 0.137, blue: 0.153)
    /// #303036: the Steps lane's track.
    static let lane = Color(red: 0.188, green: 0.188, blue: 0.212)
}

// MARK: - Line boxes

extension View {
    /// Unbounded's natural line box (1.24 of its size) trimmed to
    /// `lineHeight` of the size, as the mockups' CSS sets it, so a hero
    /// sits where it is drawn.
    func unboundedLine(_ size: CGFloat, _ lineHeight: CGFloat) -> some View {
        padding(.vertical, -(1.24 - lineHeight) * size / 2)
    }
}

// MARK: - The verdict hero

/// The headline in Unbounded 56 (line height 0.85, tracking -5%) in its
/// state's colour, with an optional unit at half its size ("58oz").
struct HealthHeadline: View {
    let text: String
    var unit: String? = nil
    var color: Color = .white

    var body: some View {
        let size = Wide.verdict.rawValue
        HStack(alignment: .firstTextBaseline, spacing: size * 0.06) {
            Text(text)
                .font(.wide(.verdict))
                .tracking(-0.05 * size)
            if let unit {
                Text(unit)
                    .font(.wide(.judge))
                    .tracking(-0.02 * Wide.judge.rawValue)
            }
        }
        .foregroundStyle(color)
        .lineLimit(1)
        .minimumScaleFactor(0.55)
        .contentTransition(.numericText())
        .unboundedLine(size, 0.85)
    }
}

/// The judging figure at a hero's right: caps (with a chevron when the
/// hero opens a page) over the figure in Unbounded 30, small grey words
/// before it and a unit in caps after it. Right-aligned.
struct HealthFigure: View {
    let caps: String
    var chevron = false
    var prefix: String? = nil
    let value: String
    var unit: String? = nil
    var valueColor: Color = .white

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 5) {
                Text(caps)
                    .font(HealthLook.pageCaps)
                    .tracking(0.95)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.faint)
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(HealthLook.pageCaps.weight(.heavy))
                        .foregroundStyle(HealthLook.chevron)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let prefix {
                    Text(prefix).font(HealthLook.figurePrefix).foregroundStyle(Sprint.faint)
                }
                Text(value)
                    .wide(.judge)
                    .foregroundStyle(valueColor)
                    .contentTransition(.numericText())
                if let unit {
                    Text(unit)
                        .font(HealthLook.figureUnit)
                        .tracking(0.7)
                        .textCase(.uppercase)
                        .foregroundStyle(Sprint.faint)
                }
            }
            .unboundedLine(Wide.judge.rawValue, 1.0)
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// A hero's sentence: Unbounded 22, white, wrapping rather than shrinking.
/// Pass a `Text` with its own colours for a coloured lead.
struct HealthSentence: View {
    let text: Text

    init(_ text: Text) { self.text = text }
    init(_ string: String, color: Color = .white) { self.text = Text(string).foregroundStyle(color) }

    var body: some View {
        text
            .wide(.pad)
            .foregroundStyle(Color.white)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The verdict block: the headline and the figure on one row (the
/// figure's top level with the headline's), then the sentence 14 under.
struct HealthHero<Figure: View>: View {
    let headline: HealthHeadline
    let sentence: HealthSentence?
    let figure: Figure

    init(headline: HealthHeadline, sentence: HealthSentence? = nil, @ViewBuilder figure: () -> Figure) {
        self.headline = headline
        self.sentence = sentence
        self.figure = figure()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: Space.g2) {
                headline
                    .padding(.top, 2)
                Spacer(minLength: 0)
                // The figure's slot is the headline's height: a taller one
                // (the bottle, the photo, an icon) runs down beside the
                // sentence rather than push it down.
                figure
                    .frame(height: 50, alignment: .top)
                    .layoutPriority(1)
            }
            if let sentence { sentence }
        }
    }
}

extension HealthHero where Figure == EmptyView {
    init(headline: HealthHeadline, sentence: HealthSentence? = nil) {
        self.init(headline: headline, sentence: sentence) { EmptyView() }
    }
}

// MARK: - No data

/// A pill on black: 34 tall, #1D1D20 with a 1 pt white 8% ring, an
/// optional glyph (Apple Health's heart in its pink), 44 to tap.
struct HealthPill: View {
    let title: String
    var icon: String? = nil
    var iconColor: Color = .white

    var body: some View {
        HStack(spacing: 7) {
            if let icon {
                Image(systemName: icon)
                    .font(HealthLook.pill)
                    .foregroundStyle(iconColor)
                    .accessibilityHidden(true)
            }
            Text(title).font(HealthLook.pill).foregroundStyle(Color.white).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 12)
        .padding(.trailing, 14)
        .frame(minHeight: 34)
        .background(Sprint.s2, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
        .frame(minHeight: Space.minHit)
        .contentShape(.rect)
    }
}

/// The tab's no-data block, which every page's no-data state repeats:
/// caps ("TODAY · PULL"), the useful thing as the title in Unbounded 30
/// (line height 1.15), why in one grey line, and the pills.
struct HealthQuietHero<Pills: View>: View {
    let caps: String
    let title: String
    let why: String
    let pills: Pills

    init(caps: String, title: String, why: String, @ViewBuilder pills: () -> Pills) {
        self.caps = caps
        self.title = title
        self.why = why
        self.pills = pills()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(caps)
                .font(HealthLook.pageCaps)
                .tracking(0.95)
                .textCase(.uppercase)
                .foregroundStyle(Sprint.faint)
                .lineLimit(1)
                .padding(.bottom, 12)
            Text(title)
                .wide(.judge)
                .tracking(-0.04 * Wide.judge.rawValue)
                .foregroundStyle(Color.white)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 14)
            Text(why)
                .font(HealthLook.why)
                .foregroundStyle(Sprint.faint)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Space.g2) { pills }
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

extension HealthQuietHero where Pills == EmptyView {
    init(caps: String, title: String, why: String) {
        self.init(caps: caps, title: title, why: why) { EmptyView() }
    }
}

// MARK: - Rows and tiles

/// A row in the tab's style, 52 tall: the glyph tile (34, r11, #1D1D20),
/// the name in Inter Semibold 15 over a grey line in 12.5, anything on
/// the right, and a #55555B chevron when it opens something.
struct HealthRow<Trailing: View>: View {
    let icon: String
    let title: String
    var sub: String? = nil
    var subColor: Color = Sprint.faint
    var iconColor: Color = Sprint.muted
    var chevron = true
    var height: CGFloat = 52
    var iconSize: CGFloat = 34
    let trailing: Trailing

    init(icon: String, title: String, sub: String? = nil, subColor: Color = Sprint.faint,
         iconColor: Color = Sprint.muted, chevron: Bool = true, height: CGFloat = 52, iconSize: CGFloat = 34,
         @ViewBuilder trailing: () -> Trailing) {
        self.icon = icon
        self.title = title
        self.sub = sub
        self.subColor = subColor
        self.iconColor = iconColor
        self.chevron = chevron
        self.height = height
        self.iconSize = iconSize
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            GlyphTile(systemName: icon, size: iconSize, tint: iconColor)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)
                if let sub {
                    Text(sub)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(subColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, Space.g2)
            .layoutPriority(1)
            Spacer(minLength: Space.g2)
            trailing
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(HealthLook.chevron)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: height)
        .contentShape(.rect)
    }
}

extension HealthRow where Trailing == EmptyView {
    init(icon: String, title: String, sub: String? = nil, subColor: Color = Sprint.faint,
         iconColor: Color = Sprint.muted, chevron: Bool = true, height: CGFloat = 52, iconSize: CGFloat = 34) {
        self.init(icon: icon, title: title, sub: sub, subColor: subColor, iconColor: iconColor,
                  chevron: chevron, height: height, iconSize: iconSize) { EmptyView() }
    }
}

/// A row's figure on the right: Unbounded at `step` with its unit in caps.
struct HealthValue: View {
    let value: String
    var unit: String? = nil
    var step: Wide = .cell
    var color: Color = .white

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).wide(step).foregroundStyle(color)
            if let unit {
                Text(unit)
                    .font(HealthLook.figureUnit)
                    .tracking(0.7)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.faint)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// A grey word on a quiet row's right ("2nd weigh-in", "Needs a watch").
struct HealthQuietValue: View {
    let text: String
    var color: Color = Sprint.faint

    var body: some View {
        Text(text).font(HealthLook.rowQuiet).foregroundStyle(color).lineLimit(1).fixedSize()
    }
}

/// Rows on one tile, split by white 6% hairlines from the name: `rows`
/// draws each with `divider` telling it whether a line goes under it.
struct HealthRowsCard<Content: View>: View {
    var head: String? = nil
    var trailing: Text? = nil
    let content: Content

    init(head: String? = nil, trailing: Text? = nil, @ViewBuilder content: () -> Content) {
        self.head = head
        self.trailing = trailing
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let head {
                HealthTileHead(title: head, trailing: trailing)
                    .padding(.bottom, 4)
            }
            content
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .aheadTile()
    }
}

/// A tile's caps head: "LAST NIGHT" (Inter Bold 10.5, 9% tracking, grey)
/// and the grey words on the right ("vs your 30-day normal").
struct HealthTileHead<Trailing: View>: View {
    let title: String
    let trailing: Trailing

    init(title: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.g2) {
            Text(title)
                .font(HealthLook.pageCaps)
                .tracking(0.95)
                .textCase(.uppercase)
                .foregroundStyle(Sprint.faint)
                .lineLimit(1)
            Spacer(minLength: Space.g2)
            trailing
                .font(HealthLook.headTrailing)
                .foregroundStyle(Sprint.faint)
                .lineLimit(1)
        }
        .padding(.top, 11)
        .frame(minHeight: 30, alignment: .center)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

extension HealthTileHead where Trailing == Text {
    init(title: String, trailing: Text? = nil) {
        self.init(title: title) { trailing ?? Text("") }
    }
}

/// A hairline between a tile's rows, from the name.
struct HealthRowRule: View {
    var inset: CGFloat = 0

    var body: some View {
        TileRule().padding(.leading, inset)
    }
}

/// The grey footnote under a page’s tiles.
struct HealthFootnote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(HealthLook.footnote)
            .foregroundStyle(HealthLook.footInk)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// "**5** ready · **2** hold": the counts white and bold in a grey line.
enum HealthCounts {
    static func text(_ parts: [(count: Int, word: String)]) -> Text {
        var out = Text("")
        for (i, p) in parts.enumerated() {
            let count = Text("\(p.count)").foregroundStyle(Color.white).fontWeight(.semibold)
            let separator = i == 0 ? "" : " · "
            out = Text("\(out)\(separator)\(count) \(p.word)")
        }
        return out
    }
}

/// A page's title block (owner, 2026-12-11; Health 06 and Library 17): the
/// eyebrow, the big title and the facts line, 8 apart ink to ink, with 16
/// above it from the back button and 16 under it to the first card.
struct HealthTitleBlock: View {
    let eyebrow: String
    let title: String
    var facts: String? = nil
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        // ui.js UI.TITLE: the caps label, then the name in Unbounded.
        VStack(alignment: .leading, spacing: 4) {
            BruutEyebrow(text: eyebrow)
            Text(title)
                .font(BruutFont.wide(30, type))
                .tracking(-0.04 * 30)
                .foregroundStyle(BruutColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .progressLine()
            if let facts, !facts.isEmpty {
                Text(facts)
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                    .progressLine()
                    .padding(.top, 2)
            }
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
