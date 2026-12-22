import SwiftUI

// The kit Progress and Health share (mockups/app-v1 src/t-kit.js), built
// only from Home's parts (BruutKit, BruutTokens):
//   - data summaries and charts are cards (radius 20, padding 16 / 14), as
//     Home's tiles;
//   - navigation lists are flat rows under a section head (17 semibold, a
//     quiet link on the right);
//   - a pushed page has the round back key, a centred title that shows once
//     the page's own title block has gone under it, and that title block
//     (a caps label over the name in Unbounded).

// MARK: - Glyphs

/// The rows' solid glyphs (t-kit.js TK.GL) on a 24 grid: a solid shape
/// with its cut-outs taken out, so it reads on any surface.
enum PrgGlyph: Hashable {
    case calendar, muscle, scale, flame, egg, ruler, heart, tape, pill, plus, steps, clock, drop
    /// The calculators': macros, body fat, one-rep max, strength score.
    case pie, percent, bar, podium
    /// Health's Calculators row (build 27).
    case calculator

    /// The solid parts.
    nonisolated var solid: Path {
        var p = Path()
        switch self {
        case .calendar:
            p.addRoundedRect(in: CGRect(x: 3, y: 4, width: 18, height: 17), cornerSize: CGSize(width: 3.4, height: 3.4))
            p.addRoundedRect(in: CGRect(x: 7, y: 2, width: 2.4, height: 4.4), cornerSize: CGSize(width: 1.2, height: 1.2))
            p.addRoundedRect(in: CGRect(x: 14.6, y: 2, width: 2.4, height: 4.4), cornerSize: CGSize(width: 1.2, height: 1.2))
        case .muscle:
            p.addPath(SVGPath.parse("M4 20c0-3.6 1.6-6.2 4.4-7.6-.9-1.5-1.1-3.2-.4-4.7C9 5.4 11.6 4 14.2 4.6c2.2.5 3.4 2.4 3 4.4l-3-.6c.2-.7-.3-1.2-1-1.3-1.1-.2-2.2.6-2.4 1.8-.2 1.4.9 2.6 2.4 3 3.3.9 6.4 3.4 6.8 8.1L4 20"))
        case .scale:
            p.addRoundedRect(in: CGRect(x: 3, y: 3.6, width: 18, height: 17), cornerSize: CGSize(width: 4.4, height: 4.4))
        case .flame:
            p.addPath(SVGPath.parse("M12 2.6c.6 3-1.2 4.6-2.8 6.4C7.6 10.8 6 12.6 6 15.2C6 18.6 8.7 21 12 21C15.3 21 18 18.6 18 15.2c0-2.3-1-4-2.2-5.4-.2 1.4-.9 2.4-2 2.8.5-3.6-.4-7.2-1.8-10L12 2.6"))
        case .egg:
            p.addPath(SVGPath.parse("M12 3.8c-3.6 0-6.4 5.4-6.4 10A6.4 6.4 0 0 0 12 20.4A6.4 6.4 0 0 0 18.4 13.8C18.4 9.2 15.6 3.8 12 3.8"))
        case .ruler:
            let r = Path(roundedRect: CGRect(x: 2.6, y: 7.6, width: 18.8, height: 8.8), cornerSize: CGSize(width: 2.2, height: 2.2))
            p.addPath(r.applying(Self.rotation(-30)))
        case .heart:
            p.addPath(SVGPath.parse("M12 21C12 21 3 15.6 3 9.4A4.8 4.8 0 0 1 12 6.6a4.8 4.8 0 0 1 9 2.8C21 15.6 12 21 12 21"))
        case .tape:
            p.addEllipse(in: CGRect(x: 10.4 - 7.6, y: 11 - 7.6, width: 15.2, height: 15.2))
            p.addRoundedRect(in: CGRect(x: 10.4, y: 15.6, width: 11, height: 3), cornerSize: CGSize(width: 1.2, height: 1.2))
        case .pill:
            let r = Path(roundedRect: CGRect(x: 3.2, y: 8.2, width: 17.6, height: 7.6), cornerSize: CGSize(width: 3.8, height: 3.8))
            p.addPath(r.applying(Self.rotation(-40)))
        case .plus:
            p.addEllipse(in: CGRect(x: 2.4, y: 2.4, width: 19.2, height: 19.2))
        case .steps:
            p.addPath(SVGPath.parse("M7.6 2.6c2 0 3 2 3 4.4 0 2.2-.8 3.6-.8 5.2H5.4c-.4-1.6-1.2-3-1.2-5.2 0-2.4 1.4-4.4 3.4-4.4"))
            p.addPath(SVGPath.parse("M5.6 13.6h4.2v1.6a2.1 2.1 0 0 1-4.2 0V13.6"))
            p.addPath(SVGPath.parse("M16.4 7.4c2 0 3.4 2 3.4 4.4 0 2.2-.8 3.6-1.2 5.2h-4.4c0-1.6-.8-3-.8-5.2 0-2.4 1-4.4 3-4.4"))
            p.addPath(SVGPath.parse("M14.2 18.4h4.2V20a2.1 2.1 0 0 1-4.2 0V18.4"))
        case .clock:
            p.addRoundedRect(in: CGRect(x: 9.6, y: 1.6, width: 4.8, height: 2.6), cornerSize: CGSize(width: 1.1, height: 1.1))
            p.addEllipse(in: CGRect(x: 12 - 8.2, y: 13.4 - 8.2, width: 16.4, height: 16.4))
        case .drop:
            p.addPath(SVGPath.parse("M12 2.6C12 2.6 5.4 9.8 5.4 14.4a6.6 6.6 0 0 0 13.2 0C18.6 9.8 12 2.6 12 2.6"))
        case .pie:
            p.addPath(SVGPath.parse("M10.4 4.8A8.4 8.4 0 1 0 18.8 13.2H10.4V4.8"))
            p.addPath(SVGPath.parse("M13.2 2.6A7.8 7.8 0 0 1 21 10.4H13.2V2.6"))
        case .percent:
            p.addEllipse(in: CGRect(x: 3.2, y: 3.2, width: 8, height: 8))
            p.addEllipse(in: CGRect(x: 12.8, y: 12.8, width: 8, height: 8))
            p.addPath(SVGPath.parse("M18.2 5.8L5.8 18.2").strokedPath(StrokeStyle(lineWidth: 2.4, lineCap: .round)))
        case .bar:
            p.addRoundedRect(in: CGRect(x: 1.6, y: 10.9, width: 20.8, height: 2.2), cornerSize: CGSize(width: 1.1, height: 1.1))
            for x in [3.4, 18.2] {
                p.addRoundedRect(in: CGRect(x: x, y: 8, width: 2.4, height: 8), cornerSize: CGSize(width: 1.1, height: 1.1))
            }
            for x in [6.4, 14.4] {
                p.addRoundedRect(in: CGRect(x: x, y: 5.2, width: 3.2, height: 13.6), cornerSize: CGSize(width: 1.4, height: 1.4))
            }
        case .calculator:
            p.addRoundedRect(in: CGRect(x: 4.6, y: 2.4, width: 14.8, height: 19.2), cornerSize: CGSize(width: 3, height: 3))
        case .podium:
            p.addRoundedRect(in: CGRect(x: 3.2, y: 12.6, width: 5, height: 7.8), cornerSize: CGSize(width: 1.6, height: 1.6))
            p.addRoundedRect(in: CGRect(x: 9.5, y: 3.6, width: 5, height: 16.8), cornerSize: CGSize(width: 1.6, height: 1.6))
            p.addRoundedRect(in: CGRect(x: 15.8, y: 8.6, width: 5, height: 11.8), cornerSize: CGSize(width: 1.6, height: 1.6))
        }
        return p
    }

    /// The parts taken out of the solid.
    nonisolated var cut: Path {
        var p = Path()
        func stroke(_ d: String, _ width: CGFloat) {
            p.addPath(SVGPath.parse(d).strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)))
        }
        switch self {
        case .calendar:
            p.addRoundedRect(in: CGRect(x: 5.4, y: 9, width: 13.2, height: 1.8), cornerSize: CGSize(width: 0.9, height: 0.9))
        case .scale:
            stroke("M8 9.6a4.6 4.6 0 0 1 8 0", 1.9)
            stroke("M12 9.8l1.6-2.4", 1.7)
        case .tape:
            p.addEllipse(in: CGRect(x: 10.4 - 2.4, y: 11 - 2.4, width: 4.8, height: 4.8))
        case .pill:
            stroke("M8.1 8.4l5.4 6.4", 1.6)
        case .plus:
            stroke("M12 7.4v9.2M7.4 12h9.2", 2.2)
        case .clock:
            stroke("M12 13.4V9.2", 2.2)
            p.addEllipse(in: CGRect(x: 12 - 1.5, y: 13.4 - 1.5, width: 3, height: 3))
        case .percent:
            p.addEllipse(in: CGRect(x: 5.6, y: 5.6, width: 3.2, height: 3.2))
            p.addEllipse(in: CGRect(x: 15.2, y: 15.2, width: 3.2, height: 3.2))
        case .calculator:
            p.addRoundedRect(in: CGRect(x: 7.4, y: 5, width: 9.2, height: 4), cornerSize: CGSize(width: 1, height: 1))
            for y in [11.8, 16.2] {
                for x in [7.4, 11, 14.6] {
                    p.addRoundedRect(in: CGRect(x: x, y: y, width: 2.2, height: 2.2), cornerSize: CGSize(width: 0.7, height: 0.7))
                }
            }
        case .muscle, .flame, .egg, .ruler, .heart, .steps, .drop, .pie, .bar, .podium:
            break
        }
        return p
    }

    private nonisolated static func rotation(_ degrees: Double) -> CGAffineTransform {
        CGAffineTransform(translationX: 12, y: 12)
            .rotated(by: degrees * .pi / 180)
            .translatedBy(x: -12, y: -12)
    }
}

/// A glyph at `size`, in one colour.
struct PrgGlyphView: View {
    let glyph: PrgGlyph
    var size: CGFloat = 22
    var color: Color = BruutColor.grey1

    var body: some View {
        let glyph = glyph
        let color = color
        Canvas { c, box in
            let k = min(box.width, box.height) / 24
            let t = CGAffineTransform(scaleX: k, y: k)
            c.fill(glyph.solid.applying(t), with: .color(color))
            c.blendMode = .destinationOut
            c.fill(glyph.cut.applying(t), with: .color(.black))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Measures

extension BruutMetrics {
    /// A one-line row and a two-line row (t-kit.js row1, row2).
    var prgRow1: CGFloat { small ? 44 : 48 }
    var prgRow2: CGFloat { small ? 52 : 56 }
    /// The glyph column at the page edge, and the gap to the text column.
    var prgIcon: CGFloat { 26 }
    var prgTextGap: CGFloat { (small ? 56 : 62) - gutter - prgIcon }
    /// A section head's space above it.
    var prgSectionTop: CGFloat { small ? 24 : 28 }
}

// MARK: - The tab's header

/// Home's header on Progress and Health: the red mark, the date, the tab's
/// own second line (left out on the small phone, as Home does), the avatar.
struct PrgTabHeader: View {
    let title: String
    let sub: String?
    let m: BruutMetrics
    var identifier = ""
    /// Keeps the second line on the small phone, a size down so it fits.
    var subAlways = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        HStack(alignment: .center, spacing: 10) {
            BruutLogoMark(width: m.small ? 28 : 33)
                .accessibilityLabel("Bruut")
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(BruutFont.text(m.small ? 17 : 19, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(large ? 2 : 1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                if let sub, !sub.isEmpty, subAlways || !m.small {
                    Text(sub)
                        .font(BruutFont.text(m.small ? 13 : 15, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(large ? 2 : 1)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 8)
            ProfileButton(size: m.avatar)
        }
        .frame(minHeight: m.header + 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - Section head

/// The shared section head, under Progress's name and defaults.
struct PrgSection: View {
    let title: String
    var link: String? = nil
    var note: String? = nil
    var linkIdentifier = ""
    var action: (() -> Void)? = nil

    var body: some View {
        BruutSectionHeader(title: title, link: link, note: note, linkIdentifier: linkIdentifier, action: action)
    }
}

// MARK: - Cards

/// A card's label row: the caps label, a quiet note and the chevron when
/// the card opens a page.
struct PrgCardLabel: View {
    let label: String
    var note: String? = nil
    var noteColor: Color = BruutColor.grey2
    var chevron = false
    var labelColor: Color = BruutColor.grey2
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 8) {
            BruutEyebrow(text: label, color: labelColor)
            Spacer(minLength: 4)
            if let note, !note.isEmpty {
                Text(note)
                    .font(BruutFont.text(11, .semibold, type))
                    .foregroundStyle(noteColor)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            if chevron {
                BruutEndChevron(size: 9)
            }
        }
        .frame(minHeight: 16)
    }
}

/// A card: Home's tile surface at full width.
struct PrgCard<Content: View>: View {
    let m: BruutMetrics
    var bottom: CGFloat? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.top, m.pad - 2)
        .padding(.horizontal, m.pad)
        .padding(.bottom, bottom ?? m.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
    }
}

/// A card's number row: Home's tile number on a 32 pt line, and anything
/// on its right.
struct PrgNumberRow<Trailing: View>: View {
    let value: String
    var unit: String? = nil
    var color: Color = BruutColor.text
    var size: CGFloat
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            BruutNumber(value: value, unit: unit, size: size, color: color, unitSize: 13)
                .contentTransition(.numericText())
            Spacer(minLength: 4)
            trailing
        }
        .frame(minHeight: 32)
        .padding(.top, 4)
    }
}

extension PrgNumberRow where Trailing == EmptyView {
    init(value: String, unit: String? = nil, color: Color = BruutColor.text, size: CGFloat) {
        self.init(value: value, unit: unit, color: color, size: size) { EmptyView() }
    }
}

/// A card's caption line: 13 medium.
struct PrgCaption: View {
    let text: Text
    var color: Color = BruutColor.grey1
    @Environment(\.dynamicTypeSize) private var type

    init(_ text: Text, color: Color = BruutColor.grey1) {
        self.text = text
        self.color = color
    }

    init(_ string: String, color: Color = BruutColor.grey1) {
        self.init(Text(string), color: color)
    }

    var body: some View {
        text
            .font(BruutFont.text(13, .medium, type))
            .foregroundStyle(color)
            .monospacedDigit()
            .lineLimit(type.isAccessibilitySize ? 3 : 1)
            .minimumScaleFactor(0.85)
    }
}

/// A quiet line on the page: empty states and notes.
struct PrgNote: View {
    let text: String
    var size: CGFloat = 13
    var color: Color = BruutColor.grey2
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Text(text)
            .font(BruutFont.text(size, .medium, type))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Rows

/// A flat row on the page: the glyph column, one or two lines, an optional
/// value and the chevron, a hairline from the text column.
struct PrgRow<Leading: View>: View {
    let title: String
    var sub: String? = nil
    var value: String? = nil
    var valueColor: Color = BruutColor.grey1
    var tag: String? = nil
    var chevron = true
    var last = false
    var dim = false
    let m: BruutMetrics
    @ViewBuilder var leading: Leading
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        HStack(spacing: m.prgTextGap) {
            leading
                .frame(width: m.prgIcon)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(dim ? BruutColor.grey1 : BruutColor.text)
                        .lineLimit(large ? 3 : 1)
                        .truncationMode(.tail)
                    if let tag { BruutChip(kind: .neutral(tag)) }
                }
                if let sub, !sub.isEmpty {
                    Text(sub)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .lineLimit(large ? 3 : 1)
                        .minimumScaleFactor(large ? 1 : 0.85)
                }
            }
            .padding(.vertical, sub == nil ? 0 : (m.small ? 7 : 9))
            .layoutPriority(1)
            Spacer(minLength: 4)
            if let value, !value.isEmpty {
                Text(value)
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(valueColor)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    // A number is never cut short: the words give way first.
                    .fixedSize(horizontal: !large, vertical: false)
                    .layoutPriority(large ? 0 : 2)
            }
            if chevron {
                BruutEndChevron()
            }
        }
        .frame(minHeight: sub == nil ? m.prgRow1 : m.prgRow2)
        .overlay(alignment: .bottom) {
            if !last {
                BruutColor.hair.frame(height: 1)
                    .padding(.leading, m.prgIcon + m.prgTextGap)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(.rect)
    }
}

extension PrgRow where Leading == PrgGlyphView {
    init(glyph: PrgGlyph, glyphColor: Color = BruutColor.grey1, title: String, sub: String? = nil, value: String? = nil,
         valueColor: Color = BruutColor.grey1, tag: String? = nil, chevron: Bool = true, last: Bool = false,
         dim: Bool = false, m: BruutMetrics) {
        self.init(title: title, sub: sub, value: value, valueColor: valueColor, tag: tag, chevron: chevron, last: last,
                  dim: dim, m: m) {
            PrgGlyphView(glyph: glyph, size: 22, color: glyphColor)
        }
    }
}

/// A row that is the whole button.
struct PrgRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - The range switch

/// The segmented switch (ui.js UI.SEG): a 32 pt track on the raised fill,
/// the picked option on the key fill. The pick slides; a tick is felt.
struct PrgSegment<Option: Hashable>: View {
    let options: [(Option, String)]
    @Binding var selected: Option
    var identifier: (Option) -> String = { _ in "" }
    var label = ""
    @Namespace private var slide
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i].0
                let on = option == selected
                Button {
                    guard !on else { return }
                    Feel.play(.tick)
                    withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { selected = option }
                } label: {
                    Text(options[i].1)
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(on ? BruutColor.text : BruutColor.grey1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(BruutColor.key)
                                    .matchedGeometryEffect(id: "pick", in: slide)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier(identifier(option))
            }
        }
        .padding(2)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BruutColor.raised))
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

// MARK: - Charts

/// Bars from zero (t-kit.js TK.BARS): past ones on the key grey, the
/// current one white; a dashed outline for what the current one is aiming
/// at, and a dashed line for a target. Bars grow in on fill.
struct PrgBars: View {
    let values: [Double]
    var current: Int? = nil
    var plan: Double? = nil
    var target: Double? = nil
    var top: Double? = nil
    var selected: Int? = nil
    var green: (Int) -> Bool = { _ in false }
    @State private var grown = Motion.uiTesting
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let peak = top ?? max(values.max() ?? 0, plan ?? 0, target ?? 0) * 1.06
        let scale = grown ? 1.0 : 0.0
        let greens = values.indices.filter { green($0) }
        let whites = values.indices.filter { !greens.contains($0) && ($0 == current || $0 == selected) }
        let greys = values.indices.filter { !greens.contains($0) && !whites.contains($0) }
        ZStack {
            planned(peak: peak)
            PrgBarShape(values: values, bars: greys, peak: peak, scale: scale).fill(BruutColor.key)
            PrgBarShape(values: values, bars: whites, peak: peak, scale: scale).fill(BruutColor.text)
            PrgBarShape(values: values, bars: greens, peak: peak, scale: scale).fill(BruutColor.green)
            lines(peak: peak)
        }
        .accessibilityHidden(true)
        .onAppear {
            guard !grown else { return }
            // Reduce Motion: the bars are simply there.
            if reduceMotion {
                grown = true
            } else {
                withAnimation(BruutSpring.fill) { grown = true }
            }
        }
    }

    /// What the current bar is aiming at, outlined behind it.
    private func planned(peak: Double) -> some View {
        let values = values
        let current = current
        let plan = plan
        return Canvas { c, size in
            guard let current, let plan, values.indices.contains(current), plan > values[current] else { return }
            let col = PrgBarShape.columns(values.count, width: size.width)
            let h = size.height - 1
            let x = CGFloat(current) * (col.width + col.gap)
            let py = PrgBarShape.y(plan, peak: peak, height: h)
            let r = CGRect(x: x + 0.6, y: py + 0.6, width: col.width - 1.2, height: h - py - 1.2)
            c.stroke(Path(roundedRect: r, cornerRadius: min(2.5, col.width / 3)), with: .color(BruutColor.text.opacity(0.38)),
                     style: StrokeStyle(lineWidth: 1.2, dash: [2.4, 2.2]))
        }
    }

    /// The floor, and the target over the bars.
    private func lines(peak: Double) -> some View {
        let empty = values.isEmpty
        let target = target
        return Canvas { c, size in
            guard !empty else { return }
            let h = size.height - 1
            var floor = Path()
            floor.move(to: CGPoint(x: 0, y: h + 0.5))
            floor.addLine(to: CGPoint(x: size.width, y: h + 0.5))
            c.stroke(floor, with: .color(BruutColor.hair), lineWidth: 1)
            if let target, target > 0 {
                let ty = PrgBarShape.y(target, peak: peak, height: h)
                var line = Path()
                line.move(to: CGPoint(x: 0, y: ty))
                line.addLine(to: CGPoint(x: size.width, y: ty))
                c.stroke(line, with: .color(BruutColor.text.opacity(0.42)), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            }
        }
    }
}

/// The bars of one colour, `scale` of their height: animatable data, so
/// each frame of the growth is drawn (a Canvas only drew its end).
nonisolated struct PrgBarShape: Shape {
    let values: [Double]
    /// Which of the values this colour draws.
    let bars: [Int]
    let peak: Double
    var scale: Double

    var animatableData: Double {
        get { scale }
        set { scale = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let col = Self.columns(values.count, width: rect.width)
        let h = rect.height - 1
        for i in bars where values.indices.contains(i) && values[i] > 0 {
            let full = h - Self.y(values[i], peak: peak, height: h)
            let tall = max(0, full * CGFloat(scale))
            guard tall > 0 else { continue }
            let r = min(3, col.width / 3)
            p.addRoundedRect(in: CGRect(x: CGFloat(i) * (col.width + col.gap), y: h - tall, width: col.width, height: tall),
                             cornerSize: CGSize(width: r, height: r))
        }
        return p
    }

    static func columns(_ count: Int, width: CGFloat) -> (width: CGFloat, gap: CGFloat) {
        let gap: CGFloat = count > 26 ? 2 : (count > 10 ? 4 : 6)
        guard count > 0 else { return (width: 1, gap: gap) }
        return (width: max(1, (width - gap * CGFloat(count - 1)) / CGFloat(count)), gap: gap)
    }

    /// Where a value's top sits; anything over zero shows at least 2 pt.
    static func y(_ v: Double, peak: Double, height h: CGFloat) -> CGFloat {
        h - max(v > 0 ? 2 : 0, h * CGFloat(v / (peak > 0 ? peak : 1)))
    }
}

/// The numbers behind a strength sparkline.
nonisolated enum PrgSparkRule {
    /// The best so far at each point; `from` is the best before the first
    /// one, so a lighter day never reads as a rise.
    static func runningBest(_ points: [Double], from: Double? = nil) -> [Double] {
        var best = from ?? -Double.infinity
        return points.map { v in
            best = max(best, v)
            return best
        }
    }

    /// The scale: the line's own range, opened evenly to at least 5% of its
    /// top, so a small change looks small and a flat line sits in the middle.
    static func scale(_ line: [Double], least share: Double = 0.05) -> (lo: Double, span: Double)? {
        guard let lo = line.min(), let hi = line.max() else { return nil }
        let least = abs(hi) * share
        let span = hi - lo
        if span >= least, span > 0 { return (lo: lo, span: span) }
        let open = least > 0 ? least : 1
        return (lo: (lo + hi) / 2 - open / 2, span: open)
    }
}

/// A small sparkline: the monotone line in grey, its end on a white dot.
/// With `best`, a strength line: the running best on a scale of at least
/// 5%, its end green when it rose.
struct PrgSpark: View {
    let points: [Double]
    var color: Color = BruutColor.grey1
    var best = false
    /// With `best`: the best before the first point.
    var from: Double? = nil
    /// With `best`: whether the number beside the line is up.
    var rose = false

    var body: some View {
        let points = best ? PrgSparkRule.runningBest(points, from: from) : points
        let scale = best ? PrgSparkRule.scale(points) : nil
        let end = best && rose ? BruutColor.green : BruutColor.text
        let color = color
        Canvas { c, size in
            guard points.count >= 2, let low = points.min(), let high = points.max() else { return }
            let lo = scale?.lo ?? low
            let span = scale?.span ?? (high - low == 0 ? 1 : high - low)
            let sx = (size.width - 6) / CGFloat(points.count - 1)
            let pts = points.enumerated().map { i, v in
                CGPoint(x: 2 + CGFloat(i) * sx, y: 3 + (size.height - 6) * CGFloat(1 - (v - lo) / span))
            }
            c.stroke(BruutTrend.smooth(pts), with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            if let last = pts.last {
                c.fill(Path(ellipseIn: CGRect(x: last.x - 2.4, y: last.y - 2.4, width: 4.8, height: 4.8)),
                       with: .color(end))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Keys

/// A 36 pt round key with a 44 pt target (the stepper's).
struct PrgRoundKey: View {
    let systemName: String
    var label: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.footnote.weight(.bold))
                .foregroundStyle(disabled ? BruutColor.grey2 : BruutColor.text)
                .frame(width: 36, height: 36)
                .background(Circle().fill(BruutColor.raised))
                .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                .opacity(disabled ? 0.38 : 1)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .disabled(disabled)
        .accessibilityLabel(label)
    }
}

/// − value + : two round keys around a value in Unbounded.
struct PrgStepper: View {
    let value: String
    var unit: String? = nil
    var minWidth: CGFloat = 56
    let label: String
    var canDown = true
    var canUp = true
    let down: () -> Void
    let up: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 0) {
            PrgRoundKey(systemName: "minus", label: "Less", disabled: !canDown) {
                Feel.play(.tick)
                down()
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(BruutFont.wide(17, type))
                    .tracking(-0.5)
                    .foregroundStyle(BruutColor.text)
                    .contentTransition(.numericText())
                if let unit {
                    Text(unit)
                        .font(BruutFont.text(11, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                }
            }
            .lineLimit(1)
            .frame(minWidth: minWidth)
            PrgRoundKey(systemName: "plus", label: "More", disabled: !canUp) {
                Feel.play(.tick)
                up()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value + (unit.map { " " + $0 } ?? ""))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if canUp { up() }
            case .decrement: if canDown { down() }
            @unknown default: break
            }
        }
    }
}

// MARK: - A pushed page

/// A pushed page (ui.js UI.PAGE): the round back key, a centred title that
/// fades in once the page's title block (`PrgTitleBlock`) has gone under
/// it, an action on the right, the edge swipe kept, the page black.
struct PrgPage<Content: View, Action: View>: View {
    let title: String
    var identifier = ""
    /// Unsaved changes on the page: Back asks before it leaves, and the
    /// swipe back waits.
    var isDirty = false
    @ViewBuilder var action: Action
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @State private var confirmsDiscard = false
    @State private var titleShown = false
    @State private var scrolled = false
    @State private var m = BruutMetrics.phone

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.top, 12)
            .clearsNav(else: 28)
            .onPreferenceChange(PrgTitleGone.self) { gone in
                if gone != titleShown {
                    withAnimation(.easeOut(duration: 0.18)) { titleShown = gone }
                }
            }
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, now in
            if scrolled != now { scrolled = now }
        }
        // The page's id goes on its scroll view, before the header, as in
        // PrfPage. Set on the whole page it also replaced the header keys'
        // own ids ("back", the action's), so UI tests couldn't find them.
        .accessibilityIdentifier(identifier)
        .safeAreaInset(edge: .top, spacing: 0) {
            ZStack {
                Text(title)
                    .font(BruutFont.text(17, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(1)
                    .padding(.horizontal, 56)
                    .opacity(titleShown ? 1 : 0)
                    .accessibilityHidden(!titleShown)
                HStack {
                    PrgBackKey {
                        if isDirty { confirmsDiscard = true } else { dismiss() }
                    }
                    Spacer(minLength: 8)
                    action
                }
            }
            .frame(height: 44)
            // The back circle sits 2 pt inside its 44 pt target, so its edge
            // lands on the page's margin.
            .padding(.horizontal, m.gutter - 2)
            .padding(.bottom, 6)
            .background {
                BruutColor.page
                    .opacity(scrolled ? 1 : 0)
                    .ignoresSafeArea(edges: .top)
                    .animation(.easeOut(duration: 0.18), value: scrolled)
            }
        }
        .background(BruutColor.page.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .keepsSwipeBack(blocked: isDirty)
        .asksToDiscard(isPresented: $confirmsDiscard) { dismiss() }
        .prgMetrics($m)
    }
}

extension PrgPage where Action == EmptyView {
    init(title: String, identifier: String = "", @ViewBuilder content: () -> Content) {
        self.init(title: title, identifier: identifier, action: { EmptyView() }, content: content)
    }
}

/// The round back key: 40 pt, the raised fill, a 44 pt target.
struct PrgBackKey: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            BruutGlyphView(glyph: .chevron, size: 15, color: BruutColor.text)
                .scaleEffect(x: -1, y: 1)
                .offset(x: -1.5)
                .frame(width: 40, height: 40)
                .background(Circle().fill(BruutColor.raised))
                .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel("Back")
        .accessibilityIdentifier("back")
    }
}

/// A text action at the header's right ("Add", "Done").
struct PrgTextAction: View {
    let title: String
    var identifier = ""
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// Whether the page's title block has scrolled under the header.
nonisolated struct PrgTitleGone: PreferenceKey {
    static var defaultValue: Bool { false }

    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// A page's title block (ui.js UI.TITLE): the caps label and a quiet note,
/// then the name in Unbounded, which wraps between words. One long word
/// shrinks to its line instead of breaking in the middle.
struct PrgTitleBlock<After: View>: View {
    let label: String
    var labelColor: Color = BruutColor.grey2
    var note: String? = nil
    let title: String
    let m: BruutMetrics
    @ViewBuilder var after: After
    @Environment(\.dynamicTypeSize) private var type

    private var oneWord: Bool { !title.contains(where: \.isWhitespace) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !label.isEmpty || note != nil {
                HStack(spacing: 8) {
                    BruutEyebrow(text: label, color: labelColor)
                    Spacer(minLength: 4)
                    if let note {
                        Text(note)
                            .font(BruutFont.text(11, .semibold, type))
                            .foregroundStyle(BruutColor.grey2)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
                .frame(minHeight: 16)
            }
            HStack(spacing: 10) {
                Text(title)
                    .font(BruutFont.wide(m.title, type))
                    .tracking(-0.04 * m.title)
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(oneWord ? 1 : nil)
                    .minimumScaleFactor(oneWord ? 0.6 : 1)
                    .fixedSize(horizontal: false, vertical: !oneWord)
                    .accessibilityAddTraits(.isHeader)
                after
            }
            .frame(minHeight: m.small ? 30 : 32, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            GeometryReader { g in
                Color.clear.preference(key: PrgTitleGone.self, value: g.frame(in: .scrollView).maxY < 0)
            }
        }
    }
}

extension PrgTitleBlock where After == EmptyView {
    init(label: String, labelColor: Color = BruutColor.grey2, note: String? = nil, title: String, m: BruutMetrics) {
        self.init(label: label, labelColor: labelColor, note: note, title: title, m: m) { EmptyView() }
    }
}

/// The top of a pushed page: the title, then one line of facts under it.
/// Nothing sits above a title.
struct PrgPageTitle: View {
    let title: String
    var facts = ""
    let m: BruutMetrics

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            PrgTitleBlock(label: "", title: title, m: m)
            if !facts.isEmpty {
                PrgNote(text: facts, size: 15, color: BruutColor.grey1)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, m.gutter)
    }
}

// MARK: - Screen size

/// The screen with its safe areas, which picks the measures
/// (`BruutMetrics.pick`). A page reads it once it's laid out.
struct PrgScreenReader: ViewModifier {
    @Binding var metrics: BruutMetrics

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
        } action: { height in
            let next = BruutMetrics.pick(height: height)
            if next != metrics { metrics = next }
        }
    }
}

extension View {
    func prgMetrics(_ metrics: Binding<BruutMetrics>) -> some View {
        modifier(PrgScreenReader(metrics: metrics))
    }
}

/// A page's top row where the page keeps its own scroll view: the round
/// back key on the left and anything on the right.
struct PrgBackRow<Trailing: View>: View {
    @ViewBuilder var trailing: Trailing
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: 8) {
            PrgBackKey { dismiss() }
                .padding(.leading, -2)
            Spacer(minLength: 8)
            trailing
        }
        .frame(minHeight: 44)
        .padding(.top, 4)
    }
}

extension PrgBackRow where Trailing == EmptyView {
    init() {
        self.init { EmptyView() }
    }
}
