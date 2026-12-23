import SwiftUI

// One button system (build 29, mockups/polish-b29 point 4). Four kinds and
// nothing else; every key, pill and chip in the app draws through these:
//
// | Kind      | Use                                   | Look                                             |
// |-----------|---------------------------------------|--------------------------------------------------|
// | Primary   | Start, Resume, Finish. One a screen.  | Red, ink caps, 56 tall (36 in a page header).    |
// | Secondary | Every other full-width action.        | Quiet 8% fill, no outline, 48 tall, sentence case. |
// | Tertiary  | Goes to another page.                 | No container: words and a chevron, 44 tap area.  |
// | Chip      | Small inline actions (+12 oz, Use).   | 32 tall, radius 16, the same 8% fill.            |
//
// No outlines on any button. White means "go forward" and nothing else:
// onboarding's Continue (`ObGo`) and the number pad's Next. Red is only
// Start, Resume and Finish. Water's chips alone are blue (#4AA3FF at 16%,
// words #8EC6FF; solid blue when picked). The older names
// (`BruutRedKeyStyle`, `BruutKeyStyle`, `BruutPillStyle`,
// `SprintButtonStyle`) are kept as thin doors into these faces, so a call
// site can't draw anything the system doesn't have.

nonisolated enum BruutButton {
    /// The primary's heights: the card's key and a page header's.
    static let primaryHeight: CGFloat = 56
    static let headerHeight: CGFloat = 36
    /// The secondary's height.
    static let secondaryHeight: CGFloat = 48
    /// The chip's height.
    static let chipHeight: CGFloat = 32
}

// MARK: - Primary

/// The red primary: ink caps on the brand red, a full-width pill. Only
/// Start, Resume and Finish.
struct BruutPrimaryStyle: ButtonStyle {
    var height: CGFloat = BruutButton.primaryHeight

    func makeBody(configuration: Configuration) -> some View {
        BruutPrimaryFace(label: configuration.label, pressed: configuration.isPressed, height: height)
    }
}

struct BruutPrimaryFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    let height: CGFloat
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let header = height < 44
        let size: CGFloat = header ? 13 : 17
        label
            .font(BruutFont.text(size, .heavy, type))
            .tracking(size * 0.12)
            .textCase(.uppercase)
            .foregroundStyle(BruutColor.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, header ? 14 : 16)
            .frame(maxWidth: header ? nil : .infinity, minHeight: height)
            .background(Capsule().fill(BruutColor.red))
            .contentShape(.capsule)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(BruutSpring.pick(BruutSpring.press, reduceMotion: reduceMotion), value: pressed)
    }
}

/// The play mark and its word, as every Start and Resume shows them: the
/// drawn triangle at 15, 12 before the word, growing with it (to twice its
/// size: past that the word shrinks to fit and the triangle can't).
struct BruutPlayLabel: View {
    let title: String
    @Environment(\.dynamicTypeSize) private var type

    init(_ title: String) { self.title = title }

    var body: some View {
        HStack(spacing: 12) {
            BruutGlyphView(glyph: .play, size: 15 * min(HomeType.factor(type), 2), color: BruutColor.ink)
            Text(title)
        }
    }
}

// MARK: - Press

/// For a tappable thing that draws its own face (a day tile, a lift in the
/// lineup, an answer, a row): it dips to 0.97 under the finger. Under
/// Reduce Motion it only dims. A disabled one looks as its face draws it;
/// `dimsDisabled` is for a face that doesn't say so itself.
struct BruutPressStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    var dimsDisabled = false

    func makeBody(configuration: Configuration) -> some View {
        BruutPressFace(label: configuration.label, pressed: configuration.isPressed, scale: scale,
                       dimsDisabled: dimsDisabled)
    }
}

struct BruutPressFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    let scale: CGFloat
    var dimsDisabled = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        label
            .scaleEffect(pressed && !reduceMotion ? scale : 1)
            .opacity(pressed && reduceMotion ? 0.6 : 1)
            .animation(BruutSpring.pick(BruutSpring.press, reduceMotion: reduceMotion), value: pressed)
            .opacity(dimsDisabled && !isEnabled ? 0.45 : 1)
    }
}

// MARK: - Secondary

/// The secondary: a quiet filled pill, sentence case, no outline. Its words
/// may be grey (a quieter one) or the system's red for a delete.
struct BruutSecondaryStyle: ButtonStyle {
    var height: CGFloat = BruutButton.secondaryHeight
    var ink: Color = BruutColor.text
    /// On the hero, the fill is the hero's key (#2A2A2D) instead of the 8%.
    var onHero = false
    /// The page's one main quiet action (Done on the receipt): 14% white,
    /// 17 bold. Still not red: red is only Start, Resume and Finish.
    var strong = false

    /// The strong secondary's fill.
    static let strongFill = Color.white.opacity(0.14)

    func makeBody(configuration: Configuration) -> some View {
        BruutSecondaryFace(label: configuration.label, pressed: configuration.isPressed, height: height, ink: ink,
                           fill: strong ? Self.strongFill : (onHero ? BruutColor.heroKey : BruutColor.chip),
                           bold: strong)
    }
}

struct BruutSecondaryFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    let height: CGFloat
    let ink: Color
    var fill: Color = BruutColor.chip
    var bold = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        label
            .font(BruutFont.text(bold ? 17 : 16, bold ? .bold : .semibold, type))
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Capsule().fill(fill))
            .contentShape(.capsule)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(BruutSpring.pick(BruutSpring.press, reduceMotion: reduceMotion), value: pressed)
    }
}

// MARK: - Tertiary

/// The tertiary: grey words and a small chevron, no container, a 44 pt tap
/// area. For a link to another page ("Progress ›").
struct BruutTertiaryStyle: ButtonStyle {
    var chevron = true

    func makeBody(configuration: Configuration) -> some View {
        BruutTertiaryFace(label: configuration.label, pressed: configuration.isPressed, chevron: chevron)
    }
}

struct BruutTertiaryFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    var chevron = true
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            label
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .lineLimit(1)
            if chevron {
                BruutEndChevron(color: BruutColor.grey3)
            }
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
        .opacity(pressed ? 0.6 : 1)
        .animation(BruutSpring.pick(BruutSpring.press, reduceMotion: reduceMotion), value: pressed)
    }
}

// MARK: - Chip

/// The chip: 32 tall, radius 16, the quiet fill, 14 semibold. At the
/// accessibility sizes it grows with its words. Water's own
/// are blue; a picked one is solid (water) or white (any other choice).
struct BruutChipStyle: ButtonStyle {
    enum Tone: Equatable {
        case plain
        /// Water's: blue at 16%, words #8EC6FF.
        case water
        /// The water chip that's picked: solid blue, ink words.
        case waterPicked
        /// A picked choice in a row of chips: white, ink words.
        case picked
    }

    var tone: Tone = .plain
    /// Words in another colour on the plain fill (grey for a quiet one).
    var ink: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        BruutChipFace(label: configuration.label, pressed: configuration.isPressed, tone: tone, ink: ink)
    }
}

struct BruutChipFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    var tone: BruutChipStyle.Tone = .plain
    var ink: Color? = nil
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fill: Color {
        switch tone {
        case .plain: BruutColor.chip
        case .water: BruutColor.waterChip
        case .waterPicked: BruutColor.blue
        case .picked: BruutColor.text
        }
    }

    private var words: Color {
        switch tone {
        case .plain: ink ?? BruutColor.text
        case .water: BruutColor.blueText
        case .waterPicked, .picked: BruutColor.ink
        }
    }

    var body: some View {
        label
            .font(BruutFont.text(14, .semibold, type))
            .foregroundStyle(words)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, type.isAccessibilitySize ? 6 : 0)
            .frame(minHeight: BruutButton.chipHeight)
            .background(Capsule().fill(fill))
            .opacity(pressed ? 0.75 : 1)
            .animation(BruutSpring.pick(BruutSpring.press, reduceMotion: reduceMotion), value: pressed)
            .contentShape(.capsule)
            .hitSlop44()
    }
}

extension ButtonStyle where Self == BruutPrimaryStyle {
    static var bruutPrimary: BruutPrimaryStyle { BruutPrimaryStyle() }
}

extension ButtonStyle where Self == BruutSecondaryStyle {
    static var bruutSecondary: BruutSecondaryStyle { BruutSecondaryStyle() }
}

extension ButtonStyle where Self == BruutTertiaryStyle {
    static var bruutTertiary: BruutTertiaryStyle { BruutTertiaryStyle() }
}

extension ButtonStyle where Self == BruutChipStyle {
    static var bruutChip: BruutChipStyle { BruutChipStyle() }
}
