import SwiftUI
import UIKit

/// Sprint design tokens. Content sits on solid black; Liquid Glass is only used
/// on the navigation layer (tab bar, workout accessory, food tray, sheets).
enum Sprint {
    static let bg = Color.black
    static let s1 = Color(red: 0.078, green: 0.078, blue: 0.078)   // #141414 panel
    static let s2 = Color(red: 0.118, green: 0.118, blue: 0.118)   // #1e1e1e control
    static let s3 = Color(red: 0.165, green: 0.165, blue: 0.165)   // #2a2a2a
    static let line = Color(red: 0.149, green: 0.149, blue: 0.149) // #262626 hairline
    static let muted = Color(red: 0.604, green: 0.604, blue: 0.604)
    /// Lowest-emphasis text. #8F8F8F measures 6.49:1 on black, 5.70 on s1 and
    /// 5.15 on s2, so it passes 4.5:1 on cards. On s3 it is 4.44, just under,
    /// so keep faint text off s3. The old #7A7A7A failed on cards (4.29 on s1,
    /// 3.88 on s2); it lives on as `dim`, for non-text only.
    static let faint = Color(red: 0.561, green: 0.561, blue: 0.561)

    /// The one action colour: tap here, or done.
    static let coral = Color(red: 1.0, green: 0.42, blue: 0.29)
    static let coralInk = Color(red: 0.12, green: 0.027, blue: 0.0)
    static let coralSoft: Color = coral.opacity(0.16)
    /// Records only.
    static let gold = Color(red: 1.0, green: 0.79, blue: 0.30)
    static let goldSoft: Color = gold.opacity(0.16)
    /// Health judgements only.
    static let green = Color(red: 0.37, green: 0.83, blue: 0.54)
    static let amber = Color(red: 1.0, green: 0.70, blue: 0.25)
    /// #B9C2CD: the word and glyph for rest, deload, saved and nothing
    /// yet (`StateHeadline`), 10.7:1 on the board. Steel itself is a dark
    /// tone, too dim for words.
    static let steelInk = Color(red: 0.725, green: 0.761, blue: 0.804)

    // MARK: Colour roles
    // Named by what they mean, so screens stop picking raw palette colours.
    // These sit beside the palette above; nothing uses them yet.

    /// #7A7A7A, the old faint. Rules, glyph strokes and unchecked ticks only,
    /// never text (it fails 4.5:1 on cards).
    static let dim = Color(red: 0.478, green: 0.478, blue: 0.478)

    /// Text and icons on a coral fill (the primary button, the go key).
    static let onAccent: Color = coralInk
    /// Coral at 16%: the selected chip and tint button fill.
    static let accentSoft: Color = coralSoft

    /// Good, on, goal met. Green, never coral: coral is only the primary action.
    static let positive: Color = green
    /// A finished thing (a day trained, a goal reached). Same green as
    /// `positive`, so "done" never reads as "tap here".
    static let done: Color = green
    /// Caution, like readiness Hold or a failed Health save. Pair it with an icon.
    static let warning: Color = amber
    /// Health's strongest caution, like readiness Back off. Amber, as the
    /// readiness band already draws it, and never coral, so a health warning
    /// never reads as a call to action. Pair it with an icon and words.
    static let serious: Color = amber
    /// Delete, erase, sign out. System red (#FF453A), for text and confirm
    /// dialogs only; never a filled button that could pass for coral.
    static let destructive = Color(red: 1.0, green: 0.271, blue: 0.227)
    /// Neutral information, like a tip or a "how this works" note. The water blue.
    static let info = Color(red: 0.4, green: 0.72, blue: 1.0)

    /// The one opacity for an unfilled track under a bar or ring.
    static let trackOpacity: Double = 0.12
    /// Unfilled part of a progress bar or ring: white at `trackOpacity`.
    static let track: Color = Color.white.opacity(trackOpacity)

    /// Card outline: white 6%. Under Increase Contrast use `strokeHigh`
    /// (white 18%, 1.73:1 on s1). A Color can't read the environment, so
    /// draw outlines with `.sprintStroke(radius:)`, which picks for you.
    static let stroke: Color = Color.white.opacity(0.06)
    /// Card outline under Increase Contrast.
    static let strokeHigh: Color = Color.white.opacity(0.18)

    /// The outline colour for the given contrast setting.
    static func strokeColor(for contrast: ColorSchemeContrast) -> Color {
        contrast == .increased ? strokeHigh : stroke
    }
}

/// 4 pt spacing grid.
enum Space {
    static let g1: CGFloat = 4
    static let g2: CGFloat = 8
    static let g3: CGFloat = 12
    static let g4: CGFloat = 16
    static let g5: CGFloat = 20
    static let g6: CGFloat = 24
    static let g8: CGFloat = 32
    /// Side margin on every screen.
    static let gutter: CGFloat = 16
    /// Gap between tiles, keys and chips in a tight grid (the number pad's 6).
    static let tile: CGFloat = 6
    /// Smallest tap target, per Apple's guidelines. Draw smaller if you like,
    /// but give the control `.hitArea44()` or `.hitSlop44()`.
    static let minHit: CGFloat = 44
}

/// Concentric radii: card 20 (same as panel), control 14, small 10, micro 6.
enum Radius {
    static let panel: CGFloat = 20
    static let control: CGFloat = 14
    static let small: CGFloat = 10
    /// Every card and hero. Replaces the 24, 18 and 16 literals.
    static let card: CGFloat = 20
    /// Tiny marks: week-strip days, segments, badges.
    static let micro: CGFloat = 6
    /// A board, and the logger's dock (design-system.md §2.3).
    static let board: CGFloat = 20
    /// Pad keys, the set badge and check, tiles of 34 to 40.
    static let key: CGFloat = 10
    /// State tags, and the week's and month's day squares.
    static let tag: CGFloat = 6
}

// Motion (springs and timings) lives in Motion.swift.

// MARK: - Type

extension Font {
    /// Condensed italic display face used for titles and big numbers. It
    /// follows Dynamic Type like the system styles do, capped so a 120 pt
    /// record number still fits on one line at the largest sizes.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .black) -> Font {
        let scaled = UIFontMetrics(forTextStyle: size >= 34 ? .largeTitle : .title2).scaledValue(for: size)
        let cap: CGFloat = size >= 60 ? 1.15 : 1.35
        return Font.system(size: min(scaled, size * cap), weight: weight).width(.condensed).italic()
    }

    // The display scale: five sizes for titles and big numbers, in place of
    // the 29 raw `.display(n)` sizes. Heavy, like the number helpers below;
    // for another weight use `.display(TypeScale.xl, .black)`.

    /// 64: the hero number.
    static var displayXXL: Font { display(TypeScale.xxl, .heavy) }
    /// 40: a big number or a screen title.
    static var displayXL: Font { display(TypeScale.xl, .heavy) }
    /// 32: stat cards and hero trays.
    static var displayL: Font { display(TypeScale.l, .heavy) }
    /// 24: section heads and set values.
    static var displayM: Font { display(TypeScale.m, .heavy) }
    /// 20: strips, small values and the large button label.
    static var displayS: Font { display(TypeScale.s, .heavy) }

    // MARK: Numbers
    //
    // Two widths: condensed for words (`display`), compressed for numbers
    // (`numeral`). Compressed figures are the tightest SF Pro cut, so a
    // four-digit weight fits a narrow set cell at large Dynamic Type sizes,
    // and every digit is the same width, so a changing number never wobbles.
    // Upright by default: the slant is for words (LOG SET, record titles,
    // the wordmark). Pass `slanted: true` to match an italic title beside
    // it; keep slanted figures at 28 pt and above, where they stay legible.

    /// Compressed, fixed-width figures for big numbers: weight, reps, the
    /// timer, totals. Follows Dynamic Type with the same caps as `display`.
    static func numeral(_ size: CGFloat, _ weight: Font.Weight = .heavy, slanted: Bool = false) -> Font {
        let scaled = UIFontMetrics(forTextStyle: size >= 34 ? .largeTitle : .title2).scaledValue(for: size)
        let cap: CGFloat = size >= 60 ? 1.15 : 1.35
        let figures = Font.system(size: min(scaled, size * cap), weight: weight)
            .width(.compressed)
            .monospacedDigit()
        return slanted ? figures.italic() : figures
    }

    /// 64: the hero number.
    static var numeralXXL: Font { numeral(TypeScale.xxl) }
    /// 40: a big number.
    static var numeralXL: Font { numeral(TypeScale.xl) }
    /// 32: stat cards and hero trays.
    static var numeralL: Font { numeral(TypeScale.l) }
    /// 24: set values and small stats.
    static var numeralM: Font { numeral(TypeScale.m) }
    /// 20: strips and small values.
    static var numeralS: Font { numeral(TypeScale.s) }

    // MARK: Named steps (design-system.md §5)
    //
    // The board language's steps by role. Words slant (`display`), numbers
    // stand (`numeral`); nothing in between.

    /// 44: a band's title (TRAINED, NEW RECORD), an onboarding title.
    static var displayHero: Font { display(44, .black) }
    /// 34: a board's title (PUSH DAY).
    static var displayTitle: Font { display(34, .black) }
    /// 30: a tab root's title, an action band, an object sheet's name.
    static var displayScreen: Font { display(30, .black) }
    /// 22: the logger's lift name, an info sheet's title, a compact band.
    static var displaySection: Font { display(22, .heavy) }
    /// 64: a board's hero number.
    static var numeralHero: Font { numeral(64) }
    /// 40: the rest countdown, a record set, a calculator's result.
    static var numeralBig: Font { numeral(40) }
    /// 30: a tile's number.
    static var numeralTile: Font { numeral(30) }
    /// 24: a lift row's weight, the logger's set cells.
    static var numeralRow: Font { numeral(24) }
    /// 20: an icon stat, a week count.
    static var numeralStat: Font { numeral(20) }
    /// 16: chart labels, story rows.
    static var numeralMicro: Font { numeral(16) }
}

/// Point sizes of the display scale, for `.display(_:_:)` with another weight.
enum TypeScale {
    static let xxl: CGFloat = 64
    static let xl: CGFloat = 40
    static let l: CGFloat = 32
    static let m: CGFloat = 24
    static let s: CGFloat = 20
}

/// Today's date the way every header shows it, like "Mon, Nov 30".
enum Day {
    static var today: String { header(.now) }
    static func header(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

extension View {
    /// Screen title, 44.
    func tXL() -> some View { font(.display(44)).textCase(.uppercase) }
    /// Heading, 34.
    func tL() -> some View { font(.display(34, .heavy)).textCase(.uppercase) }
    /// Section heading, 24.
    func tM() -> some View { font(.display(24, .heavy)).textCase(.uppercase) }
    /// Big number, 64: compressed fixed-width figures that roll when the
    /// value changes inside an animation.
    func nXL() -> some View { bigNumber(TypeScale.xxl) }
    /// Number, 40.
    func nL() -> some View { bigNumber(TypeScale.xl) }
    /// Small number, 24.
    func nM() -> some View { bigNumber(TypeScale.m) }

    /// A number that changes: compressed fixed-width figures (`Font.numeral`)
    /// so it never wobbles, and digits that roll instead of cross-fading
    /// when the value changes inside an animation.
    func bigNumber(_ size: CGFloat = TypeScale.xxl, _ weight: Font.Weight = .heavy, slanted: Bool = false) -> some View {
        font(.numeral(size, weight, slanted: slanted))
            .monospacedDigit()
            .contentTransition(.numericText())
    }
    /// Row title, 15.
    func tTitle() -> some View { font(.subheadline.weight(.semibold)) }
    /// Detail line, 13.
    func tSub() -> some View { font(.footnote.weight(.medium)).foregroundStyle(Sprint.muted) }
    /// Caption, 12.
    func tCap() -> some View { font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted) }
}

/// Unit after a number, like "lb".
struct UnitText: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
    }
}

// MARK: - Containers

extension View {
    /// The one panel style: leads a screen. Never nested.
    func panel() -> some View {
        padding(Space.g4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
    }

    /// Screen background and side margins for scrolling content.
    func sprintScreen() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.gutter)
    }

    /// The one card recipe: s1, radius 20, padding 16, a 1 pt outline at white
    /// 6% (18% under Increase Contrast). Flat: no shadow, glow, blur or
    /// gradient. Replaces `panel()`, the surface `ListCard`, `StatCard` and
    /// `HalfTile` draw, the hand-rolled hero recipes (r20 on Home, r24 on Done,
    /// Health, Equipment and Train Together) and the ad hoc s1 r16/r18 blocks.
    /// `.card(.hero, ghost: .barbell)` replaces `HeroBackground`.
    func card(_ style: CardStyle = .plain, ghost: EquipmentGlyph.Kind? = nil) -> some View {
        modifier(CardModifier(style: style, ghost: ghost))
    }

    /// A 1 pt rounded outline at white 6%, stepping up to 18% under Increase
    /// Contrast. Replaces the hand-written white 5% and 6% `strokeBorder`s.
    func sprintStroke(radius: CGFloat = Radius.card) -> some View {
        modifier(SprintStroke(radius: radius))
    }
}

/// The two card looks. Both are s1, radius 20, padding 16, one outline.
enum CardStyle {
    /// A content card. Doesn't clip, so nothing inside gets cut off.
    case plain
    /// A screen's lead card. Clips to its corners and can carry the day's
    /// gear drawn big and faint behind the content.
    case hero
}

struct CardModifier: ViewModifier {
    let style: CardStyle
    var ghost: EquipmentGlyph.Kind?

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        if style == .hero {
            content
                .padding(Space.g4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    ZStack(alignment: .topTrailing) {
                        Sprint.s1
                        // The faint rubber-floor grain (Grain.swift). Off
                        // under Reduce Transparency and Increase Contrast.
                        GrainLayer()
                        if let ghost {
                            EquipmentIcon(kind: ghost, size: 150, weight: .light)
                                .foregroundStyle(Color.white)
                                .opacity(0.05)
                                .rotationEffect(.degrees(-11))
                                .offset(x: 34, y: 46)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .clipShape(shape)
                .sprintStroke(radius: Radius.card)
        } else {
            content
                .padding(Space.g4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Sprint.s1, in: shape)
                .sprintStroke(radius: Radius.card)
        }
    }
}

/// Draws the card outline, reading Increase Contrast from the environment.
struct SprintStroke: ViewModifier {
    let radius: CGFloat
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Sprint.strokeColor(for: contrast), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

/// Flat list row with a hairline under it. 56 tall.
struct Row<Leading: View, Trailing: View>: View {
    var divider = true
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Space.g3) {
            leading
            Spacer(minLength: Space.g2)
            trailing
        }
        .frame(minHeight: 56)
        .padding(.vertical, Space.g1)
        .overlay(alignment: .bottom) {
            if divider { Rectangle().fill(Sprint.line).frame(height: 1) }
        }
        .contentShape(.rect)
    }
}

/// Title over a detail line.
struct TitleSub: View {
    let title: String
    var sub: String?
    var body: some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            Text(title).tTitle()
            if let sub { Text(sub).tSub() }
        }
    }
}

/// Section heading with an optional link.
struct SectionHead: View {
    let title: String
    var link: String?
    var action: () -> Void = {}
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).tM()
            Spacer()
            if let link {
                Button(link, action: action)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.coral)
            }
        }
    }
}

// MARK: - Hit areas

/// The view's own rect, grown evenly on each side to at least 44×44.
/// Used as a content shape, it widens where taps land without changing
/// layout or drawing.
nonisolated struct MinHitShape: Shape {
    var side: CGFloat = 44

    func path(in rect: CGRect) -> Path {
        let dx = max(0, (side - rect.width) / 2)
        let dy = max(0, (side - rect.height) / 2)
        return Path(rect.insetBy(dx: -dx, dy: -dy))
    }
}

extension View {
    /// Makes a small control take at least 44×44 in layout and tappable
    /// across all of it; what it draws keeps its size, centred. For new
    /// controls and call sites that have room. Replaces hand-padded tap
    /// targets like the 32 pt ✕ and Skip buttons.
    func hitArea44() -> some View {
        frame(minWidth: Space.minHit, minHeight: Space.minHit)
            .contentShape(.rect)
    }

    /// Lets taps land across at least 44×44 around the view without
    /// changing its layout, for controls already placed in a tight row.
    /// The extra area reaches past the view's edges, so keep neighbours
    /// that are themselves tappable at least a few points away.
    func hitSlop44() -> some View {
        contentShape(MinHitShape())
    }
}

// MARK: - Buttons

/// Three heights (52, 44, 32), one shape family, one coral fill per screen.
struct SprintButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, tint, quiet }
    enum Size { case large, medium, small }

    var kind: Kind = .primary
    var size: Size = .large

    func makeBody(configuration: Configuration) -> some View {
        let height: CGFloat = size == .large ? 52 : size == .medium ? 44 : 32
        configuration.label
            .font(size == .large ? .display(22) : .subheadline.weight(.semibold))
            .textCase(size == .large ? .uppercase : nil)
            .lineLimit(1)
            .padding(.horizontal, size == .small ? Space.g3 : Space.g4)
            .frame(minHeight: height)
            .frame(maxWidth: size == .large ? .infinity : nil)
            .foregroundStyle(foreground)
            .background(background, in: shape)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.snap, value: configuration.isPressed)
            // Taps land in at least 44×44 around the button, so the 32 pt
            // small size is still easy to hit. Layout and drawing don't change.
            .contentShape(MinHitShape())
    }

    /// A capsule for the quiet kind (a board's quiet action), the rounded
    /// rectangle for the rest.
    private var shape: AnyShape {
        if kind == .quiet { return AnyShape(Capsule()) }
        return AnyShape(RoundedRectangle(cornerRadius: size == .small ? Radius.small : Radius.control, style: .continuous))
    }

    private var foreground: Color {
        switch kind {
        case .primary: Sprint.coralInk
        case .secondary: .white
        case .tint: Sprint.coral
        case .quiet: .white
        }
    }

    private var background: Color {
        switch kind {
        case .primary: Sprint.coral
        case .secondary: Sprint.s2
        case .tint: Sprint.coralSoft
        case .quiet: Color.white.opacity(0.08)
        }
    }
}

extension ButtonStyle where Self == SprintButtonStyle {
    static func sprint(_ kind: SprintButtonStyle.Kind = .primary, _ size: SprintButtonStyle.Size = .large) -> SprintButtonStyle {
        SprintButtonStyle(kind: kind, size: size)
    }
}

/// Round grey icon button: drawn at 40, tappable across 44×44 around it.
struct IconButton: View {
    let systemName: String
    let label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 40, height: 40)
                .background(Sprint.s2, in: .circle)
                .contentShape(MinHitShape())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Bars

/// Thin progress bar.
struct Bar: View {
    var value: Double
    var tint: Color = Sprint.coral
    var height: CGFloat = 6
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Sprint.s2)
                Capsule().fill(tint).frame(width: geo.size.width * max(0, min(1, value)))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Lab range bar: green zone, a dot where you sit.
struct RangeBar: View {
    let lower: Double
    let upper: Double
    let okLow: Double
    let okHigh: Double
    let value: Double
    var inRange: Bool { value >= okLow && value <= okHigh }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let span = max(upper - lower, 0.0001)
            let x: (Double) -> CGFloat = { v in w * CGFloat((v - lower) / span) }
            ZStack(alignment: .leading) {
                Capsule().fill(Sprint.s2).frame(height: 6)
                Capsule().fill(Sprint.green.opacity(0.55))
                    .frame(width: max(0, x(okHigh) - x(okLow)), height: 6)
                    .offset(x: x(okLow))
                Circle().fill(inRange ? Color.white : Sprint.amber)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(Color.black, lineWidth: 2))
                    .offset(x: min(max(0, x(value) - 7), w - 14))
            }
            .frame(height: 14)
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

// MARK: - Avatar

/// Your profile photo, or your initials when there isn't one
/// (ProfileAvatar, Features/Profile/ProfileHeader.swift).
struct Avatar: View {
    var size: CGFloat = 40
    var body: some View {
        ProfileAvatar(size: size)
    }
}

/// Screen header: small line, big title, avatar that opens You.
struct ScreenHeader: View {
    let small: String
    let title: String
    var showsAvatar = true
    /// Lands the title with `.stampIn()` once when the screen appears. Off
    /// by default: keep the stamp for a few big moments, not every tab.
    var stamps = false

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(small).tCap()
                Text(title).tXL()
                    .stampIn(enabled: stamps)
            }
            Spacer()
            if showsAvatar {
                ProfileButton()
            }
        }
    }
}

// MARK: - Motion helpers

/// Staggered rise used on launch: blocks fade up in order, about half a second in all.
/// Reduce Motion fades them in without the slide; UI tests show them at once.
struct Rise: ViewModifier {
    let index: Int
    @Binding var shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 16)
            .animation(animation, value: shown)
    }

    private var animation: Animation? {
        if Motion.uiTesting { return nil }
        if reduceMotion { return Motion.fade }
        return Motion.glide.delay(Double(index) * Motion.stagger)
    }
}

extension View {
    func rise(_ index: Int, _ shown: Binding<Bool>) -> some View { modifier(Rise(index: index, shown: shown)) }
}

/// Navigation targets shared by the tabs.
/// Profile isn't one: it's one screen over every tab, opened through
/// `ProfilePresenter` (GymMaxxApp.swift), so no tab keeps its own copy.
enum Route: Hashable {
    case workout
    case programs
    case programDay
    case muscles
    case together
    case steps
    case monthlyRecap
    /// Eat, pushed from Home's calories and protein tiles.
    case eat
    /// The water tracker, pushed from Home's water card and Health's water tile.
    case water
}
