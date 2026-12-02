import SwiftUI

// How the board language says a state and asks for the action
// (design-system.md §6.3, the owner's pick "Option 1 · Ink"):
//
// - State is never a fill. `StateHeadline` sets the state word in the
//   state's colour at the display size (green trained, done, goal, ready;
//   gold record; steel ink rest, deload, saved; amber hold, back off,
//   caution), its glyph on a 14% disc of that colour, the line in white at
//   78% and numbers in white. A record carries its gold on the plate.
// - Filled means press it. `ActionButton` is the one coral fill on a
//   screen: an inset rounded button, never a full-bleed band.
//
// The look of every state lives in `StateTone` below, so one change here
// restyles every screen; no screen draws its own coloured slab.

// MARK: - State tone

/// The one place a state's colours are decided.
enum StateTone {
    /// The state's colour: the word, the glyph and its disc.
    static func tint(_ k: StateHeadline.Kind) -> Color {
        switch k {
        case .trained: Sprint.done
        case .record: Sprint.gold
        case .rest, .deload, .neutral: Sprint.steelInk
        case .caution: Sprint.amber
        }
    }

    /// The disc behind the glyph: the state's colour at 14%.
    static func disc(_ k: StateHeadline.Kind) -> Color {
        tint(k).opacity(0.14)
    }

    /// The line under the word: white at 78% on every state.
    static let line = Color.white.opacity(0.78)
}

// MARK: - State headline

/// A state, said in words: TRAINED in green, NEW RECORD in gold, REST DAY
/// in steel ink, HOLD in amber. The word at the display size, one line
/// under it, and a glyph on a disc on the right. No fill: it sits on the
/// board like any other headline.
///
/// - `.hero`: a 44 pt word, at least 100 tall. Home's day, the calendar's
///   picked day.
/// - `.foot`: a 30 pt word, at least 60 tall, centred: the state at the
///   foot of a board (Train's).
/// - `.compact`: a 24 pt word, at least 52 tall: a note over a board's
///   content, like Home's deload week.
struct StateHeadline: View {
    enum Kind { case trained, record, rest, deload, neutral, caution }
    enum Size { case hero, foot, compact }

    let kind: Kind
    let title: String
    var line: String? = nil
    var size: Size = .hero

    var body: some View {
        Group {
            if size == .foot {
                HStack(alignment: .center, spacing: Space.g3) {
                    words
                    Spacer(minLength: Space.g2)
                    pictogram
                }
                .padding(.horizontal, Space.g4)
                .padding(.vertical, Space.g3)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            } else {
                HStack(alignment: .center, spacing: Space.g3) {
                    words
                    Spacer(minLength: 0)
                    pictogram
                }
                .padding(.horizontal, Space.g4)
                .padding(.top, size == .compact ? Space.g2 : Space.g4)
                .padding(.bottom, size == .compact ? Space.g2 : 15)
                .frame(maxWidth: .infinity, minHeight: size == .compact ? 52 : 100, alignment: .leading)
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

    private var discSize: CGFloat {
        switch size {
        case .hero: 46
        case .foot: 38
        case .compact: 32
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: size == .hero ? 6 : size == .foot ? 4 : 2) {
            Text(title)
                .font(.display(titleSize, .black))
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(StateTone.tint(kind))
            if let line {
                Text(line)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(StateTone.line)
                    .lineLimit(size == .foot ? 2 : nil)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The glyph on its disc; a hero record shows the gold plate itself.
    @ViewBuilder private var pictogram: some View {
        if (kind == .record) && (size == .hero) {
            GoldPlateView(compact: true)
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
        } else {
            ZStack {
                Circle().fill(StateTone.disc(kind))
                symbol
                    .foregroundStyle(StateTone.tint(kind))
            }
            .frame(width: discSize, height: discSize)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var symbol: some View {
        switch kind {
        case .trained:
            Image(systemName: "checkmark").font(.system(size: discSize * 0.5, weight: .black))
        case .record:
            BoardPlate(size: discSize * 0.5, color: StateTone.tint(kind))
        case .rest:
            Image(systemName: "moon.fill").font(.system(size: discSize * 0.5, weight: .bold))
        case .deload:
            Image(systemName: "chart.bar.fill").font(.system(size: discSize * 0.45, weight: .bold))
        case .neutral:
            Image(systemName: "clock").font(.system(size: discSize * 0.5, weight: .bold))
        case .caution:
            Image(systemName: "exclamationmark").font(.system(size: discSize * 0.5, weight: .black))
        }
    }
}

// MARK: - Action button

/// The one action on a screen: coral, rounded, inset from the board's
/// edges. Filled means press it, so nothing else on the screen is filled.
/// `ActionButton` is the button; `ActionButtonLabel` is the same face for a
/// button or link the screen builds itself.
struct ActionButton: View {
    let title: String
    var detail: String? = nil
    var trailing: ActionButtonLabel.Trailing = .play
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ActionButtonLabel(title: title, detail: detail, trailing: trailing)
        }
        .pressFeel()
    }
}

/// The coral button's face: 56 tall (50 in the logger's dock), r14, a
/// 28 pt word and one optional line, and a play mark or the workout clock
/// and a bolt on the right. It brings its own inset from the board: 12 at
/// the sides and bottom, 4 on top (6 all round in the dock).
struct ActionButtonLabel: View {
    enum Trailing { case play, resume }

    let title: String
    var detail: String? = nil
    var trailing: Trailing = .play
    var height: CGFloat = 56
    var inset = EdgeInsets(top: 4, leading: 12, bottom: 12, trailing: 12)

    var body: some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.display(28, .black))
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
        .frame(maxWidth: .infinity, minHeight: height)
        .background(Sprint.coral, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
        .padding(inset)
    }
}
