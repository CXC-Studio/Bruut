import SwiftUI
import UIKit

// The onboarding's pieces (design/bruut-ahead/onboarding.html, DESIGN.md
// "Onboarding"): black screens, each step's colour carried by the bar,
// the question's last words, the dot picture, the two-tone icons and the
// picked answer's ring. Continue is white; red is only Start. Sizes are the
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
/// as one full-width row under it, at the same place on every step. The
/// payoff has no bars: setup is over. Laid out as Home's row (44 tall, 4 under the status bar),
/// so the strip and the payoff's card stay where Home's layout puts them.
enum ObTopLayout {
    /// How far the row rides above Home's: 8 (5 on an iPhone SE), so the
    /// bars fit between it and the strip.
    static func lift(compact: Bool) -> CGFloat { compact ? 5 : 8 }
    /// Between Back's foot and the bars.
    static let barGap: CGFloat = 10
    static let barHeight: CGFloat = 4
    /// The bars' top, from the row's laid-out top: `barGap` under Back's
    /// circle, centred on the lifted row. 43 (46 on the SE).
    static func barTop(compact: Bool) -> CGFloat {
        Space.minHit / 2 - lift(compact: compact) + ObBack.size / 2 + barGap
    }
    /// From the row's laid-out foot to the strip: 19 (18 on the SE), which
    /// leaves 16 (12) between the bars and the strip.
    static func stripGap(compact: Bool) -> CGFloat { compact ? 18 : 19 }
}

/// `ObTopLayout` drawn: the row (step 1: BRUUT where Back will be; later
/// Back; the payoff Back), and the bars under it. Only the row's corner changes between steps; the
/// bars never move.
struct ObTop<Row: View>: View {
    let step: Int
    let compact: Bool
    /// Six bars with the Apple Health step, five without.
    var total = ObBars.steps
    /// Off on the payoff.
    var bars = true
    @ViewBuilder var row: Row

    var body: some View {
        ZStack(alignment: .topLeading) {
            row
                .frame(maxWidth: .infinity, minHeight: Space.minHit, maxHeight: Space.minHit)
                .offset(y: -ObTopLayout.lift(compact: compact))
            if bars {
                ObBars(step: step, total: total)
                    .offset(y: ObTopLayout.barTop(compact: compact))
            }
        }
        .frame(maxWidth: .infinity, minHeight: Space.minHit, maxHeight: Space.minHit, alignment: .topLeading)
    }
}

// MARK: - R1 controls

/// Back: a 38 pt circle in the raised grey, no rim (build 29: no wash).
struct ObBack: View {
    let action: () -> Void
    static let size: CGFloat = 38

    var body: some View {
        Button(action: action) {
            ObIconView(icon: .back, size: 16, tone: .plain(BruutColor.text))
                .frame(width: Self.size, height: Self.size)
                .background(BruutColor.raised, in: .circle)
                .contentShape(MinHitShape())
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel("Back")
        .accessibilityIdentifier("obBack")
    }
}

/// "Skip": the button system's chip, 32 tall, the quiet 8% fill.
struct ObWashPill: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(BruutChipStyle())
            .fixedSize()
            .contentShape(MinHitShape())
            .accessibilityIdentifier("obSkip")
    }
}

/// The steps as slim bars: done and current white, to come #2A2A2D. Six
/// with the Apple Health step, five without.
struct ObBars: View {
    let step: Int
    var total = ObBars.steps
    static let steps = 6

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<total, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(i < step ? BruutColor.text : BruutColor.heroKey)
                    .frame(height: ObTopLayout.barHeight)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(step > total ? "All steps done" : "Step \(step) of \(total)")
        .accessibilityIdentifier("obBars")
    }
}

/// A picked answer's white disc with a black tick, or an empty white 18%
/// ring. It draws in with `Motion.change`.
struct ObTick: View {
    let on: Bool
    var size: CGFloat = 24

    var body: some View {
        ZStack {
            if on {
                Circle().fill(BruutColor.text)
                ObIconView(icon: .check, size: (size * 0.54).rounded(), tone: .plain(BruutColor.ink))
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 2)
            }
        }
        .sprintAnimation(Motion.change, value: on)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// One answer (build 29): #121213, r20, no rim; picked, the same fill with
/// a 1.5 pt white inner ring and the white tick, the name bold. Kit's
/// answers carry their icon in a 36 pt #1B1B1D square. The words follow
/// Dynamic Type (to accessibility 2) and the tile grows with them.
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
                    ObIconView(icon: icon, size: 22, tone: .plain(on ? BruutColor.text : BruutColor.grey1))
                        .frame(width: 36, height: 36)
                        .background(BruutColor.raised, in: .rect(cornerRadius: 11, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: size, weight: on ? .bold : .semibold))
                        .tracking(-0.01 * size)
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    if let detail {
                        Text(detail)
                            .font(.system(size: detailSize, weight: .medium))
                            .foregroundStyle(on ? BruutColor.grey1 : BruutColor.grey2)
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
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(BruutColor.surface, in: shape)
            .overlay {
                shape.strokeBorder(BruutColor.text, lineWidth: 1.5)
                    .opacity(on ? 1 : 0)
                    .sprintAnimation(Motion.change, value: on)
            }
            .contentShape(shape)
        }
        .buttonStyle(BruutPressStyle())
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A number key (Days): #121213, Unbounded 30 in grey; picked, a solid
/// #F2F2F3 key with black digits, no ring.
struct ObDayKey: View {
    let day: Int
    let on: Bool
    var height: CGFloat = 72
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Button(action: action) {
            Text.tight("\(day)", -0.04 * 30)
                .font(ObType.wide(30))
                .foregroundStyle(on ? BruutColor.ink : BruutColor.grey2)
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
                .background(on ? BruutColor.text : BruutColor.surface, in: shape)
                .sprintAnimation(Motion.change, value: on)
                .contentShape(shape)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel("\(day) days")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A pill (a home gym's station, the dumbbells, the bench): 36 tall, the
/// quiet 8% fill, grey words; picked, a solid #F2F2F3 pill with black
/// words and no tick. Set 8 apart, each takes taps 4 pt past its edge, so
/// the targets are 44 tall and never overlap. Grows with its text.
struct ObWashChip: View {
    let title: String
    let on: Bool
    var height: CGFloat = 36
    var size: CGFloat = 14
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(BruutFont.text(size, .semibold, min(type, .accessibility2)))
                .foregroundStyle(on ? BruutColor.ink : BruutColor.grey1)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 13)
                .padding(.vertical, type.isAccessibilitySize ? 6 : 0)
                .frame(minHeight: height)
                .background(on ? BruutColor.text : BruutColor.chip, in: .capsule)
                .sprintAnimation(Motion.change, value: on)
                .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The step's one button at its foot: white with black words, 56 tall, 17
/// bold; inert at the chip's 8% with grey words until there is an answer.
/// White means "go forward"; red is only Start.
struct ObGo<Lead: View>: View {
    let title: String
    var enabled = true
    let lead: Lead
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                Text(title)
                    .tracking(-0.015 * 17)
                    .lineLimit(type.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.center)
                    .contentTransition(.opacity)
                    .animation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion), value: title)
            }
            .font(BruutFont.text(17, .bold, type))
            .foregroundStyle(enabled ? BruutColor.ink : BruutColor.grey2)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(enabled ? BruutColor.text : BruutColor.chip, in: .capsule)
            .sprintAnimation(Motion.fade, value: enabled)
            .contentShape(.capsule)
        }
        .buttonStyle(BruutPressStyle())
        .disabled(!enabled)
    }
}

extension ObGo where Lead == EmptyView {
    init(_ title: String, enabled: Bool = true, action: @escaping () -> Void) {
        self.init(title, enabled: enabled, action: action) { EmptyView() }
    }
}

/// A group's head ("In your gym"), sentence case, 15 semibold, with a
/// note on the right ("5 of 9"), 13 grey.
struct ObGroupHead: View {
    let title: String
    let note: String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        // Past this size the two no longer fit one line.
        let size = min(type, .accessibility1)
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(BruutFont.text(15, .semibold, size))
                .foregroundStyle(BruutColor.text)
            Spacer(minLength: 8)
            Text(note)
                .font(BruutFont.text(13, .medium, size))
                .foregroundStyle(BruutColor.grey2)
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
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
                let plain = line.1.isEmpty ? Text.tight(line.0, -0.04 * size) : Text(line.0).tracking(-0.04 * size)
                Text("\(plain.foregroundStyle(Color.white))\(Text.tight(line.1, -0.04 * size).foregroundStyle(tone.ink))")
                    .font(ObType.wide(size))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(height: size * 1.08, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.map { $0.0 + $0.1 }.joined(separator: " "))
        .accessibilityAddTraits(.isHeader)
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
