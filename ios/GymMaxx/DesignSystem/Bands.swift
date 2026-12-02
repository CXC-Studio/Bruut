import SwiftUI

// The board language's bands (design-system.md §6.3). A band is full
// bleed inside a board, under its header or at its foot, and never rounded
// on its own. Colour is the state: green trained, gold record, steel rest
// or deload, the control grey for nothing yet, and coral only for the one
// action on the screen.

// MARK: - State band

/// A state band: green TRAINED, gold NEW RECORD, steel REST DAY or DELOAD,
/// grey for a day with nothing yet. The title says the state, one line
/// says what it means, one pictogram.
///
/// - `.hero`: a 44 pt title, at least 100 tall, the text on the band's
///   foot. Home's day and the calendar's picked day.
/// - `.foot`: a 30 pt title, at least 60 tall, centred: the state at the
///   foot of a board, the same height as an `ActionBand` (Train's board).
/// - `.compact`: a 24 pt title, at least 52 tall: a note over a board's
///   content, like Home's deload week.
struct StateBand: View {
    enum Kind { case trained, record, rest, deload, neutral }
    enum Size { case hero, foot, compact }

    let kind: Kind
    let title: String
    var line: String? = nil
    var size: Size = .hero

    var body: some View {
        let style = StateBandStyle.of(kind)
        Group {
            if size == .foot {
                HStack(alignment: .center, spacing: Space.g3) {
                    words(style)
                    Spacer(minLength: Space.g2)
                    pictogram(style.mark)
                }
                .padding(.horizontal, Space.g4)
                .padding(.vertical, Space.g3)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            } else {
                HStack(alignment: .bottom, spacing: Space.g3) {
                    words(style)
                    Spacer(minLength: 0)
                    pictogram(style.mark)
                        .padding(.bottom, size == .compact ? 2 : 6)
                }
                .padding(.horizontal, Space.g4)
                .padding(.top, size == .compact ? Space.g2 : Space.g4)
                .padding(.bottom, size == .compact ? Space.g2 : 15)
                .frame(maxWidth: .infinity, minHeight: size == .compact ? 52 : 100, alignment: .bottomLeading)
            }
        }
        .background {
            ZStack(alignment: .topTrailing) {
                style.background
                if style.rings { BoardPlateRings(color: style.title.opacity(0.12)) }
            }
            .clipped()
        }
        .overlay(alignment: .leading) {
            if let edge = style.edge {
                Rectangle().fill(edge).frame(width: 4).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.map { "\(title). \($0)" } ?? title)
    }

    private var titleSize: CGFloat {
        switch size {
        case .hero: 44
        case .foot: 30
        case .compact: 24
        }
    }

    private func words(_ style: StateBandStyle) -> some View {
        VStack(alignment: .leading, spacing: size == .hero ? 6 : size == .foot ? 4 : 2) {
            Text(title)
                .font(.display(titleSize, .black))
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(style.title)
            if let line {
                Text(line)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(style.line)
                    .opacity(0.85)
                    .lineLimit(size == .foot ? 2 : nil)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func pictogram(_ ink: Color) -> some View {
        symbol(ink).foregroundStyle(ink)
    }

    @ViewBuilder private func symbol(_ ink: Color) -> some View {
        switch kind {
        case .trained:
            Image(systemName: "checkmark").font(.system(size: size == .hero ? 34 : size == .foot ? 26 : 22, weight: .black))
        case .record:
            BoardPlate(size: size == .hero ? 40 : size == .foot ? 30 : 26, color: ink)
        case .rest:
            Image(systemName: "moon.fill").font(.system(size: size == .hero ? 30 : size == .foot ? 22 : 20, weight: .bold)).opacity(0.9)
        case .deload:
            Image(systemName: "chart.bar.fill").font(.system(size: size == .hero ? 26 : size == .foot ? 20 : 18, weight: .bold)).opacity(0.9)
        case .neutral:
            Image(systemName: "clock").font(.system(size: size == .hero ? 28 : size == .foot ? 20 : 18, weight: .bold)).opacity(0.75)
        }
    }
}

// MARK: - State band style

/// How every state band looks, in this one place. Screens only say what
/// the state is (`StateBand(kind:)`); none draws its own coloured slab or
/// assumes dark text on a bright band. To try another treatment, change
/// `StateBandStyle.treatment`: every band in the app follows.
enum StateBandTreatment {
    /// The full-bleed solid fill with dark ink (green TRAINED, gold NEW
    /// RECORD, steel REST DAY): the widgets' look.
    case solid
    /// The board's own surface with a 4 pt state-coloured edge on the
    /// leading side and the title in the state colour.
    case accentEdge
}

struct StateBandStyle {
    /// What sits behind the words: a solid fill, or clear over the board.
    var background: Color
    var title: Color
    var line: Color
    /// The pictogram on the right.
    var mark: Color
    /// A state-coloured bar down the leading edge, or none.
    var edge: Color?
    /// The record's faint plate rings off the corner.
    var rings: Bool

    /// The treatment the whole app uses.
    static let treatment: StateBandTreatment = .solid

    /// The state's own colour: green trained, gold record, steel rest and
    /// deload, the control grey for nothing yet.
    static func color(_ k: StateBand.Kind) -> Color {
        switch k {
        case .trained: Sprint.done
        case .record: Sprint.gold
        case .rest, .deload: BoardPalette.steel
        case .neutral: BoardPalette.neutral
        }
    }

    /// The dark ink that reads on the solid fill.
    static func ink(_ k: StateBand.Kind) -> Color {
        switch k {
        case .trained: BoardPalette.greenInk
        case .record: BoardPalette.goldInk
        case .rest, .deload, .neutral: Color.white
        }
    }

    static func of(_ k: StateBand.Kind) -> StateBandStyle {
        switch treatment {
        case .solid:
            let dark = Self.ink(k)
            return StateBandStyle(background: Self.color(k), title: dark, line: dark, mark: dark, edge: nil, rings: k == .record)
        case .accentEdge:
            let bright = k == .trained || k == .record
            let tone: Color = bright ? Self.color(k) : Color.white
            return StateBandStyle(background: Color.clear, title: tone, line: Color.white, mark: tone,
                                  edge: bright ? Self.color(k) : Color.white.opacity(0.35), rings: false)
        }
    }
}

// MARK: - Action band

/// The one action band: coral, full width at a board's foot, the verb in
/// the display face and a mark on the right. Only ever one on a screen.
/// `ActionBand` is the button; `ActionBandLabel` is the same band for a
/// button or link the screen builds itself.
struct ActionBand: View {
    let title: String
    var detail: String? = nil
    var trailing: ActionBandLabel.Trailing = .play
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ActionBandLabel(title: title, detail: detail, trailing: trailing)
        }
        .pressFeel()
    }
}

/// The coral band itself: 60 tall, a 30 pt title, one optional line, and a
/// play mark, or the workout clock and a bolt for a workout under way.
struct ActionBandLabel: View {
    enum Trailing { case play, resume }

    let title: String
    var detail: String? = nil
    var trailing: Trailing = .play

    var body: some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.display(30, .black))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let detail {
                    Text(detail).font(.footnote.weight(.semibold)).opacity(0.8).lineLimit(1)
                }
            }
            Spacer(minLength: Space.g2)
            switch trailing {
            case .play:
                Image(systemName: "play.fill").font(.system(size: 20, weight: .black))
            case .resume:
                HStack(spacing: Space.g2) {
                    WorkoutClock().font(.numeral(24))
                    Image(systemName: "bolt.fill").font(.system(size: 20, weight: .black))
                }
            }
        }
        .foregroundStyle(Sprint.coralInk)
        .padding(.horizontal, Space.g4)
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(Sprint.coral)
        .contentShape(.rect)
    }
}
