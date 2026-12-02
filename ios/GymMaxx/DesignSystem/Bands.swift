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
//   screen. Its look (edge-to-edge band, inset rounded, compact) is one
//   switch, `ActionLook.current`, while the owner decides.
//
// The look of every state lives in `StateTone` and `StateGlyph` below, so
// one change here restyles every screen; no screen draws its own coloured
// slab. The headline's mark is a view slot, so a closed ring can replace
// the glyph later without touching a call site.

// MARK: - State tone

/// What a state is. The look of each lives in `StateTone`.
enum StateKind { case trained, record, rest, deload, neutral, caution }

/// How big a state headline is.
enum StateSize { case hero, foot, compact }

/// The one place a state's colours are decided.
enum StateTone {
    /// The state's colour: the word, the glyph and its disc.
    static func tint(_ k: StateKind) -> Color {
        switch k {
        case .trained: Sprint.done
        case .record: Sprint.gold
        case .rest, .deload, .neutral: Sprint.steelInk
        case .caution: Sprint.amber
        }
    }

    /// The disc behind the glyph: the state's colour at 14%.
    static func disc(_ k: StateKind) -> Color {
        tint(k).opacity(0.14)
    }

    /// The line under the word: white at 78% on every state.
    static let line = Color.white.opacity(0.78)
}

// MARK: - State headline

/// A state, said in words: TRAINED in green, NEW RECORD in gold, REST DAY
/// in steel ink, HOLD in amber. The word at the display size, one line
/// under it, and a mark on the right (by default `StateGlyph`, the glyph
/// on a disc; pass `mark:` for another, like a closed ring). No fill: it
/// sits on the board like any other headline.
///
/// - `.hero`: a 44 pt word, at least 100 tall. Home's day, the calendar's
///   picked day.
/// - `.foot`: a 30 pt word, at least 60 tall: the state at the foot of a
///   board (Train's).
/// - `.compact`: a 24 pt word, at least 52 tall: a note over a board's
///   content, like Home's deload week.
struct StateHeadline<Mark: View>: View {
    let kind: StateKind
    let title: String
    var line: String?
    var size: StateSize
    let mark: Mark

    init(kind: StateKind, title: String, line: String? = nil, size: StateSize = .hero,
         @ViewBuilder mark: () -> Mark) {
        self.kind = kind
        self.title = title
        self.line = line
        self.size = size
        self.mark = mark()
    }

    var body: some View {
        Group {
            if size == .foot {
                HStack(alignment: .center, spacing: Space.g3) {
                    words
                    Spacer(minLength: Space.g2)
                    mark
                }
                .padding(.horizontal, Space.g4)
                .padding(.vertical, Space.g3)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            } else {
                HStack(alignment: .center, spacing: Space.g3) {
                    words
                    Spacer(minLength: 0)
                    mark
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
}

extension StateHeadline where Mark == StateGlyph {
    /// The headline with the state's own glyph on its disc.
    init(kind: StateKind, title: String, line: String? = nil, size: StateSize = .hero) {
        self.init(kind: kind, title: title, line: line, size: size) {
            StateGlyph(kind: kind, size: size)
        }
    }
}

/// A state's glyph on a 14% disc of its colour: a tick, the plate, a moon,
/// bars, a clock, a warning. A hero record shows the gold plate itself.
struct StateGlyph: View {
    let kind: StateKind
    var size: StateSize = .hero

    private var disc: CGFloat {
        switch size {
        case .hero: 46
        case .foot: 38
        case .compact: 32
        }
    }

    var body: some View {
        Group {
            if (kind == .record) && (size == .hero) {
                GoldPlateView(compact: true)
                    .frame(width: 64, height: 64)
            } else {
                ZStack {
                    Circle().fill(StateTone.disc(kind))
                    symbol.foregroundStyle(StateTone.tint(kind))
                }
                .frame(width: disc, height: disc)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var symbol: some View {
        switch kind {
        case .trained:
            Image(systemName: "checkmark").font(.system(size: disc * 0.5, weight: .black))
        case .record:
            BoardPlate(size: disc * 0.5, color: StateTone.tint(kind))
        case .rest:
            Image(systemName: "moon.fill").font(.system(size: disc * 0.5, weight: .bold))
        case .deload:
            Image(systemName: "chart.bar.fill").font(.system(size: disc * 0.45, weight: .bold))
        case .neutral:
            Image(systemName: "clock").font(.system(size: disc * 0.5, weight: .bold))
        case .caution:
            Image(systemName: "exclamationmark").font(.system(size: disc * 0.5, weight: .black))
        }
    }
}

// MARK: - Action

/// How the one coral action looks, everywhere at once. The owner hasn't
/// picked yet, so it's one switch: `ActionLook.current`.
enum ActionLook {
    /// Full width, edge to edge at a board's foot, 60 tall, square: the
    /// band the widgets use.
    case band
    /// A rounded button inset from the board: 56 tall, r14, 12 from the
    /// sides and bottom, 4 on top.
    case inset
    /// A smaller rounded button: 48 tall, r14, a 22 pt word, the same inset.
    case compact

    /// The look the app uses.
    static let current: ActionLook = .band
}

/// The one action on a screen, in coral. Filled means press it, so
/// nothing else on the screen is filled. `ActionButton` is the button;
/// `ActionButtonLabel` is the same face for a button or link the screen
/// builds itself. Its look comes from `ActionLook.current`.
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

/// The coral action's face: the verb in the display face, one optional
/// line, and a play mark or the workout clock and a bolt on the right.
struct ActionButtonLabel: View {
    enum Trailing { case play, resume }

    let title: String
    var detail: String? = nil
    var trailing: Trailing = .play
    var look: ActionLook = ActionLook.current

    var body: some View {
        switch look {
        case .band:
            face(titleSize: 30)
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(Sprint.coral)
                .contentShape(.rect)
        case .inset:
            face(titleSize: 28)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Sprint.coral, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
                .padding(EdgeInsets(top: 4, leading: 12, bottom: 12, trailing: 12))
        case .compact:
            face(titleSize: 22)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Sprint.coral, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
                .padding(EdgeInsets(top: 4, leading: 12, bottom: 12, trailing: 12))
        }
    }

    private func face(titleSize: CGFloat) -> some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.display(titleSize, .black))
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
    }
}
