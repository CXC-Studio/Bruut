import SwiftUI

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
