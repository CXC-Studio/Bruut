import SwiftUI

// The board language, the one shared kit for every screen (design-system.md):
// a near-black smoky board with a tag header over a hairline, one idea per
// board, heavy condensed caps titles with tiny labels, the number as the
// hero, and a full-bleed state band only when there is a state to report
// (green trained, gold record, steel rest). Colour is state only: no glow,
// no coloured shadows, primary only for the screen's one action.
//
// Bands live in Bands.swift, rows and stats in BoardRows.swift, chips,
// tags, switches and headers in Controls.swift.

/// The board colours. The band inks are the dark text on a bright band.
enum BoardPalette {
    /// The board: #0E0E0E, a shade under the card grey.
    static let surface = Color(red: 0.055, green: 0.055, blue: 0.055)
    /// The warm smoke in the top-left corner, like light on carbon.
    static let smoke = Color(red: 0.47, green: 0.42, blue: 0.36)
    /// Text on the green band: #04220F, about 9:1 on it.
    static let greenInk = Color(red: 0.016, green: 0.133, blue: 0.059)
    /// Text on the gold band: #2A1C00, about 10:1 on it.
    static let goldInk = Color(red: 0.165, green: 0.11, blue: 0.0)
    /// The rest band: #2E3238 steel.
    static let steel = Color(red: 0.18, green: 0.196, blue: 0.22)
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

/// The board's surface: #0E0E0E with a faint warm smoke from the top-left,
/// a darker bottom-right and the app's grain, a 0.5 pt outline. Flat: no
/// glow, no shadow.
struct BoardSurface: ViewModifier {
    var radius: CGFloat = Radius.card

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    BoardPalette.surface
                    RadialGradient(colors: [BoardPalette.smoke.opacity(0.26), BoardPalette.smoke.opacity(0.08), .clear],
                                   center: .topLeading, startRadius: 0, endRadius: 320)
                    RadialGradient(colors: [Color.black.opacity(0.45), .clear],
                                   center: .bottomTrailing, startRadius: 0, endRadius: 260)
                    GrainLayer()
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .clipShape(shape)
            .sprintStroke(radius: radius)
    }
}

extension View {
    /// The widget-language card: see `BoardSurface`. It has no padding of
    /// its own; the header and bands run edge to edge.
    func boardCard(radius: CGFloat = Radius.card) -> some View {
        modifier(BoardSurface(radius: radius))
    }

    /// A header tag: heavy condensed italic caps, 16 pt.
    func boardTag(_ size: CGFloat = 16) -> some View {
        font(.display(size, .heavy))
            .textCase(.uppercase)
            .tracking(0.5)
            .lineLimit(1)
    }
}

/// The board's header: a tag on the left, something on the right, and a
/// hairline under them, 44 pt tall.
struct BoardHeader<Leading: View, Trailing: View>: View {
    var rule = true
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Space.g2) {
            leading
            Spacer(minLength: Space.g2)
            trailing
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) {
            if rule { BoardRule() }
        }
    }
}

/// A hairline across a board.
struct BoardRule: View {
    var body: some View {
        Rectangle().fill(BoardPalette.rule).frame(height: 0.5).accessibilityHidden(true)
    }
}

/// One board: a tag header with something on the right, a hairline, then
/// the content edge to edge.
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
