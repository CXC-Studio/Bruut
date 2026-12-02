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
        let ink = Self.ink(kind)
        Group {
            if size == .foot {
                HStack(alignment: .center, spacing: Space.g3) {
                    words
                    Spacer(minLength: Space.g2)
                    pictogram(ink)
                }
                .padding(.horizontal, Space.g4)
                .padding(.vertical, Space.g3)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            } else {
                HStack(alignment: .bottom, spacing: Space.g3) {
                    words
                    Spacer(minLength: 0)
                    pictogram(ink)
                        .padding(.bottom, size == .compact ? 2 : 6)
                }
                .padding(.horizontal, Space.g4)
                .padding(.top, size == .compact ? Space.g2 : Space.g4)
                .padding(.bottom, size == .compact ? Space.g2 : 15)
                .frame(maxWidth: .infinity, minHeight: size == .compact ? 52 : 100, alignment: .bottomLeading)
            }
        }
        .foregroundStyle(ink)
        .background {
            ZStack(alignment: .topTrailing) {
                Self.fill(kind)
                if kind == .record { BoardPlateRings(color: ink.opacity(0.12)) }
            }
            .clipped()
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

    private var words: some View {
        VStack(alignment: .leading, spacing: size == .hero ? 6 : size == .foot ? 4 : 2) {
            Text(title)
                .font(.display(titleSize, .black))
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let line {
                Text(line)
                    .font(.footnote.weight(.semibold))
                    .opacity(0.85)
                    .lineLimit(size == .foot ? 2 : nil)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func pictogram(_ ink: Color) -> some View {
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

    static func fill(_ k: Kind) -> Color {
        switch k {
        case .trained: Sprint.done
        case .record: Sprint.gold
        case .rest, .deload: BoardPalette.steel
        case .neutral: BoardPalette.neutral
        }
    }

    static func ink(_ k: Kind) -> Color {
        switch k {
        case .trained: BoardPalette.greenInk
        case .record: BoardPalette.goldInk
        case .rest, .deload, .neutral: Color.white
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
