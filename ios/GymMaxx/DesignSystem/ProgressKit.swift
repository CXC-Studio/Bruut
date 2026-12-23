import SwiftUI

// The Progress pages' shared pieces (design/bruut-ahead/DESIGN.md,
// "Progress" to "Monthly recap"): the hero pattern (a huge numeral, the
// noun beside it and its state under the noun as a coloured word), the
// twelve weeks of bars, the 90-day line, the round arrows, the small
// switch, and the gold plate as a mark. Feature code names these instead of
// writing sizes of its own.

// MARK: - The hero

/// "11 weeks / on target": Unbounded Bold 112 at −6%, the noun Unbounded 24
/// beside it (12% of the numeral's size away, its top at 29% of it), and
/// the state under the noun in Inter Bold 15, in its colour. On a wash the
/// state stays white with a small green tick before it.
struct BigCount: View {
    let number: String
    let noun: String
    var state: String? = nil
    var stateColor: Color = Sprint.muted
    var numberColor: Color = .white
    /// The green tick before the state (on a wash).
    var tick = false
    /// An up arrow before the state ("▲ 1 on October").
    var up = false

    private let size: CGFloat = Wide.mega.rawValue

    var body: some View {
        let lift: CGFloat = size * 0.30
        HStack(alignment: .firstTextBaseline, spacing: size * 0.12) {
            Text.tight(number, -0.06 * size)
                .font(.wide(.mega))
                .foregroundStyle(numberColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.numericText())
            VStack(alignment: .leading, spacing: 6) {
                Text(noun)
                    .wide(.tile)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let state {
                    HStack(spacing: 6) {
                        if tick { GreenTick() }
                        if up {
                            Image(systemName: "arrowtriangle.up.fill")
                                .font(.caption2.weight(.black))
                                .foregroundStyle(stateColor)
                                .accessibilityHidden(true)
                        }
                        Text(state)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(stateColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            .alignmentGuide(.firstTextBaseline) { d in d[.firstTextBaseline] + lift }
            .layoutPriority(-1)
        }
        // Unbounded's line box is 995 above the baseline and 245 below
        // per 1000, its figures 750 tall with nothing under the line: the
        // empty band above the caps and below the baseline is trimmed so
        // the number sits right under the header, as drawn.
        .padding(.top, -size * 0.22)
        .padding(.bottom, -size * 0.2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([number, noun, state].compactMap { $0 }.joined(separator: " "))
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - A sentence of maths

/// "**3 of 4** this week. One more by Sunday makes it 12.": Inter
/// Semibold, the leading figures white and bold, the rest white 86%.
struct MathLine: View {
    let text: Text
    var size: Font = .title3.weight(.semibold)

    var body: some View {
        text
            .font(size)
            .foregroundStyle(Color.white.opacity(0.86))
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Twelve weeks

/// One week of the strip: its workouts done and its target.
struct WeekColumn: Identifiable, Hashable {
    let id: Date
    let done: Int
    let target: Int
    let current: Bool
}

/// Twelve weeks, oldest left: a column per week of bars 7 tall, one per
/// workout of the target, green when done; this week's still-to-come
/// bars dashed white. Labels under it: the first week and "This week".
struct TwelveWeeks: View {
    let weeks: [WeekColumn]
    var firstLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(weeks.enumerated()), id: \.element.id) { i, w in
                    column(w)
                    if i < weeks.count - 1 { Spacer(minLength: 3) }
                }
            }
            HStack {
                Text(firstLabel)
                Spacer()
                Text("This week")
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.white.opacity(0.7))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private func column(_ w: WeekColumn) -> some View {
        let rows = max(1, w.target)
        return VStack(spacing: 3) {
            ForEach(0..<rows, id: \.self) { k in
                // The top bar is the last workout of the target.
                let slot = rows - 1 - k
                let done = slot < w.done
                let shape = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                Group {
                    if done {
                        shape.fill(Sprint.green)
                    } else if w.current {
                        shape.strokeBorder(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [2, 1.5]))
                    } else {
                        shape.fill(Color.black.opacity(0.28))
                    }
                }
                .frame(height: 7)
            }
        }
        .frame(maxWidth: 22)
    }

    private var spoken: String {
        let hit = weeks.filter { !$0.current && $0.done >= $0.target }.count
        return "Last \(weeks.count) weeks: \(hit) on target"
    }
}

// MARK: - The 90-day line

/// A small white line of values ending in a white dot (the max cells, 50 × 22).
nonisolated struct SparkPath: Shape {
    let values: [Double]

    static func point(_ i: Int, _ values: [Double], in rect: CGRect) -> CGPoint {
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let span = max(hi - lo, 0.0001)
        let x = rect.minX + rect.width * CGFloat(i) / CGFloat(max(1, values.count - 1))
        let y = rect.minY + 3 + (rect.height - 6) * CGFloat(1 - (values[i] - lo) / span)
        return CGPoint(x: x, y: y)
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard values.count > 1 else { return p }
        for i in values.indices {
            let pt = Self.point(i, values, in: rect)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

struct MaxSpark: View {
    let values: [Double]

    var body: some View {
        GeometryReader { g in
            let rect = CGRect(origin: .zero, size: g.size)
            ZStack {
                SparkPath(values: values)
                    .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                if values.count > 1 {
                    let end = SparkPath.point(values.count - 1, values, in: rect)
                    Circle().fill(Color.white).frame(width: 5, height: 5).position(end)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Round arrows

/// ‹ or › as a round button: 36 (or 32) drawn, 44 to tap, #1D1D20.
struct RoundArrow: View {
    let forward: Bool
    var side: CGFloat = 36
    var enabled = true
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
                .font(.footnote.weight(.heavy))
                .foregroundStyle(Color.white)
                .frame(width: side, height: side)
                .background(Sprint.s2, in: .circle)
                .contentShape(MinHitShape())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

// MARK: - The small switch

/// A switch between a few equal choices, "1M 3M 1Y All" or "Cut Maintain
/// Lean bulk": as wide as its row, a 32 pt track in a 44 pt target. The
/// picked one is white with ink words, and the white slides to the next.
struct MiniTrack<Option: Hashable>: View {
    let options: [Option]
    let selected: Option
    let title: (Option) -> String
    var identifier: (Option) -> String = { _ in "" }
    var label = ""
    var spokenTitle: ((Option) -> String)? = nil
    let select: (Option) -> Void
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let words = SwitchTrack.words(options.map(title), type)
        SwitchColumns(words: words) {
            ForEach(options, id: \.self) { o in
                let on = o == selected
                Button {
                    guard !on else { return }
                    Feel.selection()
                    select(o)
                } label: {
                    Text(title(o))
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(on ? BruutColor.ink : BruutColor.grey1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, SwitchFit.pad)
                        .frame(maxWidth: .infinity, minHeight: max(SwitchTrack.height(type), Space.minHit))
                        .contentShape(.rect)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityLabel(spokenTitle?(o) ?? title(o))
                .accessibilityIdentifier(identifier(o))
            }
        }
        .background { SwitchTrack(words: words, picked: options.firstIndex(of: selected)) }
        .animation(Motion.animation(Motion.change, reduceMotion: reduceMotion), value: selected)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// How wide each choice of a switch is. Equal columns, until a word needs
/// more: it takes what it needs and the others share the rest, so every
/// word keeps one size. When all of them together are wider than the
/// switch, all of them shrink alike.
nonisolated enum SwitchFit {
    /// On each side of a word.
    static let pad: CGFloat = 6

    static func columns(_ words: [CGFloat], width: CGFloat) -> [CGFloat] {
        guard !words.isEmpty, width > 0 else { return words.map { _ in 0 } }
        let n = CGFloat(words.count)
        let needs = words.map { $0 + pad * 2 }
        let total = words.reduce(0, +)
        if needs.reduce(0, +) >= width, total > 0 {
            let shrink = max(0, width - pad * 2 * n) / total
            return words.map { pad * 2 + $0 * shrink }
        }
        var wide = Set<Int>()
        while true {
            let taken = wide.reduce(CGFloat(0)) { $0 + needs[$1] }
            let share = (width - taken) / (n - CGFloat(wide.count))
            let more = needs.indices.filter { !wide.contains($0) && needs[$0] > share }
            if more.isEmpty { return needs.indices.map { wide.contains($0) ? needs[$0] : share } }
            wide.formUnion(more)
        }
    }
}

/// The choices of a switch side by side, in `SwitchFit`'s columns. Each
/// fills its column.
struct SwitchColumns: Layout {
    let words: [CGFloat]

    private func height(_ columns: [CGFloat], _ subviews: Subviews) -> CGFloat {
        zip(subviews, columns).map { $0.0.sizeThatFits(ProposedViewSize(width: $0.1, height: nil)).height }.max() ?? 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = words.reduce(0, +) + SwitchFit.pad * 2 * CGFloat(words.count)
        let asked = proposal.width ?? ideal
        let width = asked.isFinite ? asked : ideal
        return CGSize(width: width, height: height(SwitchFit.columns(words, width: width), subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (view, column) in zip(subviews, SwitchFit.columns(words, width: bounds.width)) {
            view.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                       proposal: ProposedViewSize(width: column, height: bounds.height))
            x += column
        }
    }
}

/// What every switch is drawn on (`MiniTrack`, `PrgSegment`,
/// `PrfSegmented`, `TrnSegmented`): the track and its one white pick, 2 pt
/// inside it, under the choices of a `SwitchColumns` with the same words.
/// One shape that moves, so it never fades on the way. The switch animates
/// it and draws the words.
struct SwitchTrack: View {
    let words: [CGFloat]
    let picked: Int?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 32, growing with the words at the accessibility sizes.
    static func height(_ type: DynamicTypeSize) -> CGFloat {
        type.isAccessibilitySize ? max(32, HomeType.size(13, type) * 1.2 + 10) : 32
    }

    /// The choices' widths in the switch's 13 pt semibold.
    static func words(_ titles: [String], _ type: DynamicTypeSize) -> [CGFloat] {
        titles.map { HomeMeasure.text($0, size: HomeType.size(13, type), weight: .semibold) + 1 }
    }

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(BruutColor.raised)
            .overlay {
                GeometryReader { g in
                    if let at = picked, words.indices.contains(at) {
                        let columns = SwitchFit.columns(words, width: g.size.width)
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(BruutColor.text)
                            .frame(width: max(0, columns[at] - 4), height: max(0, g.size.height - 4))
                            .offset(x: columns[..<at].reduce(0, +) + 2, y: 2)
                            // With Reduce Motion it fades across instead.
                            .id(reduceMotion ? at : 0)
                            .transition(.opacity)
                    }
                }
            }
            .frame(height: Self.height(type))
    }
}

// MARK: - The gold plate as a mark

/// The record plate, small: before "New record", in record rows, on the
/// Records door. Gold, because it is a record.
struct PlateMark: View {
    var size: CGFloat = 20

    var body: some View {
        GoldPlateView(compact: true)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A tile head inside a Progress door: the title and a chevron.
struct DoorTitle: View {
    let title: String

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 2)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(Sprint.faint)
                .accessibilityHidden(true)
        }
    }
}

/// The small caps over a block on black: "ESTIMATED MAXES · 90 DAYS".
struct ProgressCaps: View {
    let text: String
    var trailing: String? = nil
    var trailingColor: Color = Sprint.muted

    var body: some View {
        HStack {
            Caps(text: text)
            Spacer(minLength: Space.g2)
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(trailingColor)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - A lift in a sentence

/// A lift's name inside a sentence: lower case, its short forms said in
/// full ("Seated OHP" → "seated overhead press", "Incline DB Press" →
/// "incline dumbbell press").
nonisolated enum LiftWords {
    static let long: [String: String] = ["OHP": "overhead press", "DB": "dumbbell", "RDL": "Romanian deadlift",
                                         "KB": "kettlebell", "EZ-Bar": "EZ-bar"]

    static func inSentence(_ name: String) -> String {
        name.split(separator: " ").map { word in
            let w = String(word)
            return long[w] ?? w.lowercased()
        }.joined(separator: " ")
    }
}
