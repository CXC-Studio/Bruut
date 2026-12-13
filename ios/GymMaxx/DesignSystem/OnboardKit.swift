import SwiftUI
import UIKit

// The onboarding's pieces (design/bruut-ahead/onboarding.html, DESIGN.md
// "Onboarding"): black screens, each step's colour carried by the bar,
// the question's last words, the dot picture, the two-tone icons and the
// picked answer's ring and glow. The one primary is white. Sizes are the
// mockup's points; the extra height of a real phone goes above the button.

// MARK: - Type

enum ObType {
    /// Unbounded Bold at a fixed size.
    static func wide(_ size: CGFloat) -> Font { .custom(AheadFont.bold, fixedSize: size) }
    /// The question: Unbounded 30, tracking -4%, two lines.
    static let question: CGFloat = 30
    static var answer: Font { .system(size: 15.5, weight: .semibold) }
    static var answerOn: Font { .system(size: 15.5, weight: .bold) }
    static var answerLine: Font { .system(size: 12.5, weight: .medium) }
    static var sub: Font { .system(size: 14, weight: .medium) }
    static var subBold: Font { .system(size: 14, weight: .semibold) }
    static var caps: Font { .system(size: 11, weight: .semibold) }
    static var pill: Font { .system(size: 14, weight: .semibold) }
    static var chip: Font { .system(size: 13, weight: .semibold) }
    static var chipOn: Font { .system(size: 13, weight: .bold) }
    static var button: Font { .system(size: 16, weight: .bold) }
    static var grey: Font { .system(size: 15, weight: .semibold) }
    static var small: Font { .system(size: 11, weight: .medium) }
    static var rowName: Font { .system(size: 13.5, weight: .semibold) }
    static var rowLine: Font { .system(size: 11.5, weight: .medium) }
    static var tag: Font { .system(size: 10, weight: .bold) }
    static var say: Font { .system(size: 15, weight: .semibold) }
    static var sayBold: Font { .system(size: 15, weight: .bold) }
    static var chipState: Font { .system(size: 12.5, weight: .bold) }
    static var chipQuiet: Font { .system(size: 12.5, weight: .medium) }
    static var dayLetter: Font { .system(size: 10, weight: .bold) }
    static var weekLetter: Font { .system(size: 10.5, weight: .bold) }
    static var liftName: Font { .system(size: 14, weight: .semibold) }
    static var datePill: Font { .system(size: 13, weight: .semibold) }
    static var changePill: Font { .system(size: 12.5, weight: .semibold) }
    static var legal: Font { .system(size: 11.5, weight: .semibold) }
    static var fine: Font { .system(size: 10.5, weight: .medium) }
    static var stepTitle: Font { .system(size: 14, weight: .semibold) }
    static var stepLine: Font { .system(size: 12, weight: .medium) }
    static var planName: Font { .system(size: 15.5, weight: .bold) }
    static var planTag: Font { .system(size: 9.5, weight: .bold) }
    static var planSub: Font { .system(size: 12, weight: .medium) }
    static var planPer: Font { .system(size: 11.5, weight: .semibold) }
    static var restore: Font { .system(size: 14, weight: .semibold) }

    // R1, "The question leads" (onboarding.html): the question on the red
    // wash, white throughout.
    /// The line under a question: Inter Medium 15 (13.5 on an iPhone SE).
    static func lead(_ size: CGFloat) -> Font { .system(size: size, weight: .medium) }
    /// "Skip", "Not now": Inter Semibold 14.5.
    static var washPill: Font { .system(size: 14.5, weight: .semibold) }
    /// Continue and the payoff's Start: Inter Bold 17.
    static var go: Font { .system(size: 17, weight: .bold) }
    /// The payoff's grey Home: Inter Semibold 16.
    static var goGrey: Font { .system(size: 16, weight: .semibold) }
    /// "First name" in the field, Inter Medium 14.
    static var hint: Font { .system(size: 14, weight: .medium) }
    /// The privacy line and the Health step's note: Inter Medium 13 and 13.5.
    static func note(_ size: CGFloat) -> Font { .system(size: size, weight: .medium) }
    static func noteBold(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    /// The Days step's sentence: Inter Medium 15, its lead Semibold.
    static var say15: Font { .system(size: 15, weight: .medium) }
    static var say15Bold: Font { .system(size: 15, weight: .semibold) }
    /// A list row's name (Health, the payoff's lifts): Inter Semibold 14.5.
    static var listName: Font { .system(size: 14.5, weight: .semibold) }
    /// A list row's second line, the small print: Inter Medium 12.
    static var listLine: Font { .system(size: 12, weight: .medium) }
    /// Caps over a group (IN YOUR GYM, PICKED FOR YOU): Inter Bold 10.5, 9%.
    static var groupCaps: Font { .system(size: 10.5, weight: .bold) }
    /// READ, SAVE: Inter Bold / Heavy 9.5.
    static var readTag: Font { .system(size: 9.5, weight: .bold) }
    static var saveTag: Font { .system(size: 9.5, weight: .heavy) }
    /// A pill on the wash (stations, dumbbells, bench): Inter Semibold 13.
    static func washChip(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    /// The payoff's Change: Inter Semibold 14.
    static var change: Font { .system(size: 14, weight: .semibold) }
}

// MARK: - R1 layout

/// R1's sizes on a tall phone and on an iPhone SE (667 pt): the SE's strip
/// is 104 (16%), its question 24 and its answers 54 tall.
enum ObLayout {
    /// A screen under 700 pt tall: the iPhone SE.
    static var compact: Bool {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.compactMap(\.keyWindow).first ?? scenes.first?.windows.first,
              window.bounds.height > 0 else { return false }
        return window.bounds.height < 700
    }
}

/// The top of every step (O3, design/bruut-ahead/onboarding-O3-step2.png):
/// Home's 44 pt top row riding `lift` higher than Home's, and the six bars
/// as one full-width row under it, at the same place on every step and on
/// the payoff. Laid out as Home's row (44 tall, 4 under the status bar),
/// so the strip and the payoff's card stay where Home's layout puts them.
enum ObTopLayout {
    /// How far the row rides above Home's: 8 (5 on an iPhone SE), so the
    /// bars fit between it and the strip.
    static func lift(compact: Bool) -> CGFloat { compact ? 5 : 8 }
    /// Between Back's foot and the bars.
    static let barGap: CGFloat = 6
    static let barHeight: CGFloat = 4
    /// The bars' top, from the row's laid-out top: `barGap` under Back's
    /// circle, centred on the lifted row. 39 (42 on the SE).
    static func barTop(compact: Bool) -> CGFloat {
        Space.minHit / 2 - lift(compact: compact) + ObBack.size / 2 + barGap
    }
    /// From the row's laid-out foot to the strip: 10 (8 on the SE), which
    /// leaves 11 (6) between the bars and the strip.
    static func stripGap(compact: Bool) -> CGFloat { compact ? 8 : 10 }
}

/// `ObTopLayout` drawn: the row (step 1: BRUUT where Back will be, and
/// Skip; later Back, and Not now on Apple Health; the payoff Back), and
/// the bars under it. Only the row's corner changes between steps; the
/// bars never move.
struct ObTop<Row: View>: View {
    let step: Int
    let compact: Bool
    @ViewBuilder var row: Row

    var body: some View {
        ZStack(alignment: .topLeading) {
            row
                .frame(maxWidth: .infinity, minHeight: Space.minHit, maxHeight: Space.minHit)
                .offset(y: -ObTopLayout.lift(compact: compact))
            ObBars(step: step)
                .offset(y: ObTopLayout.barTop(compact: compact))
        }
        .frame(maxWidth: .infinity, minHeight: Space.minHit, maxHeight: Space.minHit, alignment: .topLeading)
    }
}

// MARK: - R1 controls

/// Back on the wash: a 38 pt circle, black 26% with a white 12% edge.
struct ObBack: View {
    let action: () -> Void
    static let size: CGFloat = 38

    var body: some View {
        Button(action: action) {
            ObIconView(icon: .back, size: 16, tone: .plain(.white))
                .frame(width: Self.size, height: Self.size)
                .background(ObInk.onWash, in: .circle)
                .overlay { Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1) }
                .contentShape(MinHitShape())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
        .accessibilityIdentifier("obBack")
    }
}

/// "Skip" or "Not now" on the wash: a 34 pt pill, black 26%.
struct ObWashPill: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(ObType.washPill)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 15)
                .frame(height: 34)
                .background(ObInk.onWash, in: .capsule)
                .overlay { Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1) }
                .contentShape(MinHitShape())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("obSkip")
    }
}

/// The six steps as slim bars on the wash: done and current white, to come
/// black 24%.
struct ObBars: View {
    let step: Int
    static let steps = 6

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<Self.steps, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(i < step ? Color.white : Color.black.opacity(0.24))
                    .frame(height: ObTopLayout.barHeight)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(step > Self.steps ? "All steps done" : "Step \(step) of \(Self.steps)")
        .accessibilityIdentifier("obBars")
    }
}

/// A picked answer's white tick, or an empty white 20% ring.
struct ObTick: View {
    let on: Bool
    var size: CGFloat = 24

    var body: some View {
        ZStack {
            if on {
                Circle().fill(Color.white)
                ObIconView(icon: .check, size: (size * 0.6).rounded(), tone: .plain(ObInk.black))
            } else {
                Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// One answer on the wash (R1): its own dark tile, r20; picked, #1F1F22
/// with a 2 pt white ring and the white tick, the name bold. Kit's answers
/// carry their icon in a 34 pt #1D1D20 square. The words follow Dynamic
/// Type (to accessibility 2) and the tile grows with them.
struct ObTile: View {
    var icon: ObIcon? = nil
    let title: String
    var detail: String? = nil
    let on: Bool
    var height: CGFloat = 66
    /// Kit's folded answers: one line, a point smaller.
    var folded = false
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var titleSize: CGFloat = 16.5
    @ScaledMetric(relativeTo: .footnote) private var detailSize: CGFloat = 13

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let size = folded ? titleSize * 15.5 / 16.5 : titleSize
        Button(action: action) {
            HStack(spacing: 13) {
                if let icon {
                    ObIconView(icon: icon, size: 24, tone: .mono)
                        .frame(width: 34, height: 34)
                        .background(Sprint.s2, in: .rect(cornerRadius: 11, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: size, weight: on ? .bold : .semibold))
                        .tracking(-0.01 * size)
                        .foregroundStyle(Color.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    if let detail {
                        Text(detail)
                            .font(.system(size: detailSize, weight: .medium))
                            .foregroundStyle(on ? Color.white.opacity(0.74) : ObInk.grey)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                ObTick(on: on)
            }
            .padding(.leading, icon == nil ? 18 : 14)
            .padding(.trailing, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(on ? ObInk.picked : Sprint.s1, in: shape)
            .overlay {
                if on {
                    shape.strokeBorder(Color.white, lineWidth: 2)
                } else {
                    shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A number key on the wash (Days): a dark tile, Unbounded 30; picked, the
/// white ring and the number white.
struct ObDayKey: View {
    let day: Int
    let on: Bool
    var height: CGFloat = 72
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Button(action: action) {
            Text("\(day)")
                .font(ObType.wide(30))
                .tracking(-0.04 * 30)
                .foregroundStyle(on ? Color.white : ObInk.grey)
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
                .background(on ? ObInk.picked : Sprint.s1, in: shape)
                .overlay {
                    if on {
                        shape.strokeBorder(Color.white, lineWidth: 2)
                    } else {
                        shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(day) days")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A pill on the wash (a home gym's station, the dumbbells, the bench):
/// 32 tall; picked, #1F1F22 with a 1.5 pt white ring and a small tick.
struct ObWashChip: View {
    let title: String
    let on: Bool
    var height: CGFloat = 32
    var size: CGFloat = 13
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if on {
                    ObIconView(icon: .check, size: 12, tone: .plain(.white))
                }
                Text(title)
                    .font(ObType.washChip(size))
                    .foregroundStyle(on ? Color.white : Color.white.opacity(0.62))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(height: height)
            .background(on ? ObInk.picked : Sprint.s1, in: .capsule)
            .overlay {
                if on {
                    Capsule().strokeBorder(Color.white, lineWidth: 1.5)
                } else {
                    Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The step's one button at its foot: white once there is an answer, grey
/// #1D1D20 with #6D6D74 words and inert until then.
struct ObGo<Lead: View>: View {
    let title: String
    var enabled = true
    let lead: Lead
    let action: () -> Void

    init(_ title: String, enabled: Bool = true, action: @escaping () -> Void, @ViewBuilder lead: () -> Lead) {
        self.title = title
        self.enabled = enabled
        self.action = action
        self.lead = lead()
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                lead
                Text(title).font(ObType.go).tracking(-0.015 * 17).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(enabled ? Sprint.onPrimary : ObInk.quiet)
            .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
            .background(enabled ? Sprint.primary : Sprint.s2, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .pressFeel()
        .disabled(!enabled)
    }
}

extension ObGo where Lead == EmptyView {
    init(_ title: String, enabled: Bool = true, action: @escaping () -> Void) {
        self.init(title, enabled: enabled, action: action) { EmptyView() }
    }
}

/// The payoff's grey button beside Start: #1D1D20 with a white 8% edge.
struct ObGoGrey: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(ObType.goGrey)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
                .background(Sprint.s2, in: .capsule)
                .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}

/// READ in grey caps, or SAVE: black words on a green pill.
struct ObReadTag: View {
    let saves: Bool

    var body: some View {
        if saves {
            Text("SAVE")
                .font(ObType.saveTag)
                .tracking(0.76)
                .foregroundStyle(HomeLook.tick)
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(Sprint.done, in: .capsule)
        } else {
            Text("READ")
                .font(ObType.readTag)
                .tracking(0.76)
                .foregroundStyle(ObInk.grey)
        }
    }
}

/// Caps over a group on the wash ("IN YOUR GYM"), white 62%, with a note
/// on the right ("4 of 9"), white 45%.
struct ObGroupHead: View {
    let title: String
    let note: String

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(ObType.groupCaps)
                .tracking(0.945)
                .foregroundStyle(Color.white.opacity(0.62))
            Spacer(minLength: 8)
            Text(note)
                .font(ObType.listLine)
                .foregroundStyle(Color.white.opacity(0.45))
        }
        .lineLimit(1)
    }
}

// MARK: - The question

/// The question in two lines, the last words in the step's colour:
/// "What are you / *training for?*". Unbounded 30, line height 1.08.
struct ObQuestion: View {
    /// Each line as its plain words and its coloured words.
    let lines: [(String, String)]
    let tone: ObTone
    var size: CGFloat = ObType.question

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text("\(Text(line.0).foregroundStyle(Color.white))\(Text(line.1).foregroundStyle(tone.ink))")
                    .font(ObType.wide(size))
                    .tracking(-0.04 * size)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(height: size * 1.08, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.map { $0.0 + $0.1 }.joined(separator: " "))
        .accessibilityAddTraits(.isHeader)
    }
}

/// The one line under a question: Inter 14, white 70%.
struct ObSub: View {
    let text: String
    var body: some View {
        Text(text)
            .font(ObType.sub)
            .foregroundStyle(Color.white.opacity(0.7))
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Header

/// The header on the back button's line: back (a 40 pt #1D1D20 circle) or
/// the mark on step 1, the six-step bar (done and current in the step's
/// colour, white 13% to come), and Skip or Not now in a grey pill.
struct ObHeader: View {
    let step: Int
    let tone: ObTone
    var mark = false
    var skip: String? = nil
    var back: () -> Void = {}
    var onSkip: () -> Void = {}

    static let steps = 6

    var body: some View {
        HStack(spacing: 12) {
            if mark {
                LoadedMarkShape(plates: [0, 0, 0, 0])
                    .fill(tone.ink)
                    .frame(width: 70, height: 70 * LoadedMark.aspect)
                    .padding(.leading, 2)
                    .accessibilityLabel("Bruut")
            } else {
                Button(action: back) {
                    ObIconView(icon: .back, size: 18, tone: .plain(.white))
                        .frame(width: 40, height: 40)
                        .background(Sprint.s2, in: .circle)
                        .contentShape(MinHitShape())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                .accessibilityIdentifier("obBack")
            }
            HStack(spacing: 4) {
                ForEach(0..<Self.steps, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(i < step ? tone.ink : Color.white.opacity(0.13))
                        .frame(height: 4)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(step) of \(Self.steps)")
            if let skip {
                Button(action: onSkip) {
                    Text(skip)
                        .font(ObType.pill)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(Sprint.s2, in: .capsule)
                        .contentShape(MinHitShape())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("obSkip")
            } else {
                Color.clear.frame(width: 2, height: 1)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 20)
        .frame(height: 44)
    }
}

// MARK: - Picked

/// The picked look shared by rows, keys and pills (the ring, confirmed):
/// the row stays dark with a 13% tint of the step's colour, a 2 pt ring
/// and a soft 22 pt glow. Not picked: #151517 with a 1 pt white 6% edge.
struct ObPickedBackground: ViewModifier {
    let on: Bool
    let tone: ObTone
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content
            .background {
                ZStack {
                    shape.fill(Sprint.s1)
                        .shadow(color: on ? tone.ink.opacity(0.3) : .clear, radius: 11)
                    if on { shape.fill(tone.ink.opacity(0.13)) }
                }
            }
            .overlay {
                if on {
                    shape.strokeBorder(tone.ink, lineWidth: 2)
                } else {
                    shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                }
            }
    }
}

extension View {
    func obPicked(_ on: Bool, tone: ObTone, radius: CGFloat = 22) -> some View {
        modifier(ObPickedBackground(on: on, tone: tone, radius: radius))
    }
}

/// The check: a step-colour disc with a black tick when picked, an empty
/// white 16% ring when not.
struct ObCheck: View {
    let on: Bool
    let tone: ObTone
    var size: CGFloat = 26

    var body: some View {
        ZStack {
            if on {
                Circle().fill(tone.ink)
                ObIconView(icon: .check, size: (size * 0.54).rounded(), tone: .plain(ObInk.black))
            } else {
                Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// One answer: its own row, the two-tone icon in a 44 slot with no tile,
/// the name (bold when picked) over a grey line, and the check.
struct ObAnswer: View {
    let icon: ObIcon?
    let title: String
    var detail: String? = nil
    let on: Bool
    let tone: ObTone
    var height: CGFloat = 62
    var slot: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let icon {
                    ObIconView(icon: icon, size: (slot * 0.94).rounded(), tone: tone)
                        .frame(width: slot, height: slot)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(on ? ObType.answerOn : ObType.answer)
                        .tracking(-0.015 * 15.5)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                    if let detail {
                        Text(detail)
                            .font(ObType.answerLine)
                            .foregroundStyle(on ? Color.white.opacity(0.74) : ObInk.grey)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
                Spacer(minLength: 8)
                ObCheck(on: on, tone: tone)
            }
            .padding(.leading, 12)
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .obPicked(on, tone: tone)
            .contentShape(.rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A pill with its icon (the dumbbells, the bench, a home gym's station):
/// 36 tall, #1D1D20; picked takes the ring and a small check.
struct ObChip<Icon: View>: View {
    let title: String
    let on: Bool
    let tone: ObTone
    let icon: Icon
    let action: () -> Void

    init(title: String, on: Bool, tone: ObTone, action: @escaping () -> Void, @ViewBuilder icon: () -> Icon) {
        self.title = title
        self.on = on
        self.tone = tone
        self.action = action
        self.icon = icon()
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                icon.frame(width: 22, height: 22)
                Text(title)
                    .font(on ? ObType.chipOn : ObType.chip)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .fixedSize()
                if on { ObCheck(on: true, tone: tone, size: 18).padding(.leading, 2) }
            }
            .padding(.leading, 8)
            .padding(.trailing, 13)
            .frame(height: 36)
            .background {
                ZStack {
                    Capsule().fill(Sprint.s2)
                    if on { Capsule().fill(tone.ink.opacity(0.13)) }
                }
            }
            .overlay {
                if on {
                    Capsule().strokeBorder(tone.ink, lineWidth: 2)
                } else {
                    Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Buttons

/// The one primary: white #F4F4F5, black text, 56 tall, fully rounded.
struct ObPrimary<Lead: View>: View {
    let title: String
    var enabled = true
    let lead: Lead
    let action: () -> Void

    init(_ title: String, enabled: Bool = true, action: @escaping () -> Void, @ViewBuilder lead: () -> Lead) {
        self.title = title
        self.enabled = enabled
        self.action = action
        self.lead = lead()
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                lead
                Text(title).font(ObType.button).tracking(-0.16).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Sprint.onPrimary)
            .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
            .background(Sprint.primary, in: .capsule)
            .contentShape(.capsule)
            .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .pressFeel()
        .disabled(!enabled)
    }
}

extension ObPrimary where Lead == EmptyView {
    init(_ title: String, enabled: Bool = true, action: @escaping () -> Void) {
        self.init(title, enabled: enabled, action: action) { EmptyView() }
    }
}

/// The grey button beside the primary: #1D1D20, 56 tall.
struct ObGrey: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(ObType.grey)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
                .background(Sprint.s2, in: .capsule)
                .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}

/// Small caps: Inter 11, +8% tracking, upper case.
struct ObCaps: View {
    let text: String
    var colour: Color = ObInk.grey
    var body: some View {
        Text(text.uppercased())
            .font(ObType.caps)
            .tracking(0.88)
            .foregroundStyle(colour)
            .lineLimit(1)
    }
}

/// Pills in rows, each at its own width, wrapping to the next row when the
/// next one would not fit (a home gym's stations).
struct ObFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let next = row.items.isEmpty ? size.width : row.width + spacing + size.width
            if !row.items.isEmpty, next > width {
                rows.append(row)
                row = Row()
            }
            row.width = row.items.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.items.append(i)
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}
