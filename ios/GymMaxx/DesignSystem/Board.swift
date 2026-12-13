import SwiftUI

// The board language, the one shared kit for every screen (design-system.md):
// a flat card one step above the page (F4, owner's pick, 8 Dec 2026), its
// title in small grey caps on the page above it, rows inside, one idea per
// card, the number as the hero, and a full-bleed state band only when there
// is a state to report (green trained, gold record, steel rest). Colour is
// state only: no glow, no grain, no coloured shadows, primary only for the
// screen's one action.
//
// Bands live in Bands.swift, rows and stats in BoardRows.swift, chips,
// tags, switches and headers in Controls.swift.

/// The board colours. The band inks are the dark text on a bright band.
enum BoardPalette {
    /// The card: #0E0E10, one step above the page's #070708 (F4 "Darker
    /// inset", mockups/flat-cards). No outline: the step is the edge.
    static let surface = Color(red: 0.055, green: 0.055, blue: 0.063)
    /// The card's corner: Home's card and tiles' 26.
    static let radius: CGFloat = 26
    /// The title's and the rows' inset from the card's edge.
    static let inset: CGFloat = 14
    /// Text on the green band: #04220F, about 9:1 on it.
    static let greenInk = Color(red: 0.016, green: 0.133, blue: 0.059)
    /// Text on the gold band: #2A1C00, about 10:1 on it.
    static let goldInk = Color(red: 0.165, green: 0.11, blue: 0.0)
    /// The rest band: #2E3238 steel.
    static let steel = Color(red: 0.18, green: 0.196, blue: 0.22)
    /// A tag on a card's title line ("7 days free"): white 10%, as Home's chips.
    static let titleTag = Color.white.opacity(0.10)
    /// Today with nothing yet, and days to come: the control grey.
    static let neutral = Sprint.s2
    /// Hairlines on the board: white 12%.
    static let rule = Color.white.opacity(0.12)
    /// A rest day's square on the board.
    static let restCell = Color.white.opacity(0.065)

    /// A trained day's square: the done green at three strengths over the
    /// board, by the day's volume (see `HeatmapDay.tier(peak:)`).
    static func trained(_ tier: Int) -> Color {
        switch tier {
        case ...1: Sprint.done.opacity(0.42)
        case 2: Sprint.done.opacity(0.70)
        default: Sprint.done
        }
    }
}

// MARK: - Surface

/// The card: one flat #0E0E10 fill, corner 26, no outline, no grain, no
/// glow, no shadow. When its content starts with a `BoardHeader`, that
/// title stays on the page: the fill and the corners start under it, so
/// the call sites keep building `VStack { BoardHeader; rows }.boardCard()`.
struct BoardSurface: ViewModifier {
    var radius: CGFloat = BoardPalette.radius
    /// Where the fill starts, for the clip; the fill itself reads the
    /// title's place in the same pass (`backgroundPreferenceValue`).
    @State private var top: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .backgroundPreferenceValue(BoardTitleKey.self) { title in
                GeometryReader { proxy in
                    let start = BoardTitleKey.cardTop(title.map { proxy[$0] })
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(BoardPalette.surface)
                        .padding(.top, start)
                        .onChange(of: start, initial: true) { _, new in top = new }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .clipShape(BoardOutline(top: top, radius: radius))
            // A card inside this one keeps its own title to itself.
            .transformPreference(BoardTitleKey.self) { $0 = nil }
    }
}

/// Where a card's title is, so the card can start under it.
nonisolated struct BoardTitleKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    /// The first title wins: a card has one, at its top.
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        if value == nil { value = nextValue() }
    }

    /// The fill's top: under the title when the title is the first thing in
    /// the card, else the card's own top (a header further down stays inside).
    static func cardTop(_ title: CGRect?) -> CGFloat {
        guard let title, title.minY <= 1, title.height > 0 else { return 0 }
        return title.maxY
    }
}

/// The card's clip: the title's band left square and whole, then the
/// rounded card under it.
nonisolated struct BoardOutline: Shape {
    var top: CGFloat
    var radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let t = min(max(0, top), rect.height)
        var p = Path()
        if t > 0 { p.addRect(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: t)) }
        let card = CGRect(x: rect.minX, y: rect.minY + t, width: rect.width, height: rect.height - t)
        if card.height > 0 {
            p.addRoundedRect(in: card, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        }
        return p
    }
}

extension EnvironmentValues {
    /// Inside a card's title line: `boardTag` sets the grey caps eyebrow.
    @Entry var boardTitle = false
}

extension View {
    /// The card: see `BoardSurface`. It has no padding of its own; bands
    /// run edge to edge.
    func boardCard(radius: CGFloat = BoardPalette.radius) -> some View {
        modifier(BoardSurface(radius: radius))
    }

    /// A tag: heavy condensed caps, 16 pt. On a card's title line
    /// (`BoardHeader`) it is the redesigned tabs' eyebrow instead: SF Pro
    /// Bold 10.5 caps, 9% tracking (HomeLook.eyebrow), following Dynamic Type.
    func boardTag(_ size: CGFloat = 16) -> some View {
        modifier(BoardTagStyle(size: size))
    }
}

/// `boardTag`'s two faces: the condensed tag, or the eyebrow on a title line.
private struct BoardTagStyle: ViewModifier {
    let size: CGFloat
    @Environment(\.boardTitle) private var onTitle
    @ScaledMetric(relativeTo: .caption2) private var eyebrow: CGFloat = 10.5

    @ViewBuilder
    func body(content: Content) -> some View {
        if onTitle {
            content
                .font(.system(size: eyebrow, weight: .bold))
                .textCase(.uppercase)
                .tracking(eyebrow * HomeLook.eyebrowTracking / 10.5)
                .lineLimit(1)
        } else {
            content
                .font(.display(size, .heavy))
                .textCase(.uppercase)
                .tracking(0.5)
                .lineLimit(1)
        }
    }
}

/// A card's title line, on the page above the card: the title in grey caps
/// on the left (#8D8D94), something on the right in the second grey
/// (#B9B9BF) or a tag ("7 days free"). Put it first in the card's content;
/// `BoardSurface` starts the fill under it. A right-hand link keeps a 44 pt
/// target while the line stays 36 tall.
struct BoardHeader<Leading: View, Trailing: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: Space.g2) {
            leading
                .foregroundStyle(Sprint.faint)
            Spacer(minLength: Space.g2)
            trailing
                .foregroundStyle(Sprint.muted)
                .frame(minHeight: Space.minHit)
                .padding(.vertical, -12)
        }
        .environment(\.boardTitle, true)
        .padding(.horizontal, BoardPalette.inset)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .frame(minHeight: 36)
        .anchorPreference(key: BoardTitleKey.self, value: .bounds) { $0 }
    }
}

/// A hairline across a board.
struct BoardRule: View {
    var body: some View {
        Rectangle().fill(BoardPalette.rule).frame(height: 0.5).accessibilityHidden(true)
    }
}

/// One card: its title on the page with something on the right, then the
/// content on the card, edge to edge.
struct Board<Trailing: View, Content: View>: View {
    let tag: String
    let trailing: Trailing
    let content: Content

    init(_ tag: String, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.tag = tag
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text(tag).boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                trailing
            }
            content
        }
        .boardCard()
    }
}

// MARK: - Pictograms

/// The record plate: a weight plate drawn solid in one ink, the record
/// pictogram on a gold band and beside a gold number.
struct BoardPlate: View {
    var size: CGFloat = 16
    var color: Color = Sprint.gold

    var body: some View {
        ZStack {
            // The widgets' plate: an outer ring and an inner ring round the hub.
            Circle().strokeBorder(color, lineWidth: size * 3.4 / 24)
                .frame(width: size * 22 / 24, height: size * 22 / 24)
            Circle().strokeBorder(color, lineWidth: size * 4 / 24)
                .frame(width: size * 12.8 / 24, height: size * 12.8 / 24)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Faint plate rings running off the gold band's corner.
struct BoardPlateRings: View {
    var color: Color

    var body: some View {
        ZStack {
            Circle().strokeBorder(color, lineWidth: 15)
            Circle().stroke(color, lineWidth: 6).padding(55)
            Circle().stroke(color, lineWidth: 12).padding(88)
        }
        .frame(width: 230, height: 230)
        .offset(x: 70, y: -40)
        .accessibilityHidden(true)
    }
}

// MARK: - Spacing

extension Space {
    /// The space between boards on a screen: 14. (`Board` is generic, so
    /// the constant lives here rather than as `Board.gap`.)
    static let boardGap: CGFloat = 14
}
