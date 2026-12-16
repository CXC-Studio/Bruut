import SwiftUI

// Train's page kit (mockups/app-v1 src/t-kit.js and ui.js), built only from
// the Bruut tokens and BruutKit: the pushed page with its back circle and a
// title that shows once the name has scrolled under it, the title block,
// section heads, flat rows, cards, steppers, chips and the segmented switch.
// Every Train page (routines, programs, the library, progression) uses it.

// MARK: - Measures

/// The kit's sizes for the standard and the small iPhone (TK.M).
struct TrnMetrics {
    let m: BruutMetrics

    var gutter: CGFloat { m.gutter }
    var pad: CGFloat { m.pad }
    /// A row with a second line, and one without.
    var row2: CGFloat { m.small ? 52 : 56 }
    var row1: CGFloat { m.small ? 44 : 48 }
    /// Above a section head.
    var sectionTop: CGFloat { m.small ? 24 : 28 }
    /// The glyph column and the text column (Home's 26 at the edge, the
    /// text on X1).
    var glyph: CGFloat { 22 }
    var textX: CGFloat { m.small ? 56 : 62 }
    var glyphGap: CGFloat { textX - gutter - glyph }
    var title: CGFloat { m.title }
    var key: CGFloat { m.key }

    static func pick(height: CGFloat) -> TrnMetrics { TrnMetrics(m: BruutMetrics.pick(height: height)) }
}

extension EnvironmentValues {
    /// Train's sizes, set once by each page from the screen's height.
    @Entry var trnMetrics = TrnMetrics(m: .phone)
}

// MARK: - The pushed page

/// A full page pushed over Train (UI.PAGE): the back circle top left, an
/// optional word top right (Edit, Save, Done), a centred title that fades in
/// once the page's own title block has gone under the header, the content,
/// and an optional key docked at the foot, above the nav. Swipe back works.
struct TrnPage<Content: View, Foot: View>: View {
    let title: String
    var action: String? = nil
    var actionEnabled = true
    var actionID: String? = nil
    var onAction: (() -> Void)? = nil
    var backID = "back"
    let content: Content
    let foot: Foot

    /// A page with a docked foot (a START key, a strip).
    init(title: String, action: String? = nil, actionEnabled: Bool = true, actionID: String? = nil,
         onAction: (() -> Void)? = nil, backID: String = "back",
         @ViewBuilder content: () -> Content, @ViewBuilder foot: () -> Foot) {
        self.title = title
        self.action = action
        self.actionEnabled = actionEnabled
        self.actionID = actionID
        self.onAction = onAction
        self.backID = backID
        self.content = content()
        self.foot = foot()
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.navRoom) private var navRoom
    @State private var scrolled = false
    @State private var height: CGFloat = 874

    var body: some View {
        let k = TrnMetrics.pick(height: height)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            // The last line scrolls clear of the docked foot, or of the
            // floating nav when nothing docks.
            .padding(.bottom, Foot.self == EmptyView.self ? NavClearance.foot(navRoom: navRoom, rest: 24) : 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > (k.m.small ? 52 : 60)
        } action: { _, now in
            guard now != scrolled else { return }
            withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { scrolled = now }
        }
        .safeAreaInset(edge: .top, spacing: 0) { header(k) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if Foot.self != EmptyView.self {
                foot
                    .padding(.horizontal, k.gutter)
                    .padding(.top, 10)
                    // Docked above the floating nav, 12 pt clear of it.
                    .padding(.bottom, navRoom > 0 ? navRoom - 8 : 8)
                    .background(BruutColor.page.ignoresSafeArea(edges: .bottom))
            }
        }
        .environment(\.trnMetrics, k)
        .background {
            BruutColor.page
                .ignoresSafeArea()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .aheadPage()
        .background(BruutColor.page.ignoresSafeArea())
    }

    private func header(_ k: TrnMetrics) -> some View {
        TrnHeaderBar(title: title, scrolled: scrolled, action: action, actionEnabled: actionEnabled,
                     actionID: actionID, onAction: onAction, backID: backID, k: k)
    }
}

/// A pushed page's header: the back circle, the title once the page's own
/// title has scrolled under it, and an optional word on the right. Pages
/// built on a List (the routine editor) use it on their own.
struct TrnHeaderBar: View {
    let title: String
    let scrolled: Bool
    var action: String? = nil
    var actionEnabled = true
    var actionID: String? = nil
    var onAction: (() -> Void)? = nil
    var backID = "back"
    var onBack: (() -> Void)? = nil
    let k: TrnMetrics
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ZStack {
            Text(title)
                .font(BruutFont.text(17, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 96)
                .opacity(scrolled ? 1 : 0)
                .accessibilityHidden(!scrolled)
            HStack {
                Button {
                    Feel.play(.tick)
                    if let onBack { onBack() } else { dismiss() }
                } label: {
                    Circle().fill(BruutColor.raised)
                        .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                        .overlay {
                            BruutGlyphShape(d: "M8.6 2.4L4 7l4.6 4.6")
                                .stroke(BruutColor.text, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                                .frame(width: 14, height: 14)
                        }
                        .frame(width: 40, height: 40)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                .accessibilityIdentifier(backID)
                Spacer(minLength: 8)
                if let action, let onAction {
                    Button(action: onAction) {
                        Text(action)
                            .font(BruutFont.text(17, .semibold, type))
                            .foregroundStyle(actionEnabled ? BruutColor.text : BruutColor.grey3)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(!actionEnabled)
                    .accessibilityIdentifier(actionID ?? "pageAction")
                }
            }
            .padding(.leading, k.gutter - 2)
            .padding(.trailing, k.gutter - 6)
        }
        .frame(height: 56)
        .background(BruutColor.page.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) {
            Rectangle().fill(BruutColor.hair).frame(height: 1).opacity(scrolled ? 1 : 0)
        }
    }
}

extension TrnPage where Foot == EmptyView {
    init(title: String, action: String? = nil, actionEnabled: Bool = true, actionID: String? = nil,
         onAction: (() -> Void)? = nil, backID: String = "back", @ViewBuilder content: () -> Content) {
        self.title = title
        self.action = action
        self.actionEnabled = actionEnabled
        self.actionID = actionID
        self.onAction = onAction
        self.backID = backID
        self.content = content()
        self.foot = EmptyView()
    }
}

// MARK: - Title block

/// A pushed page's title (TK.TITLE): the caps label and its quiet note,
/// then the name in Unbounded. A long name wraps and keeps its size.
struct TrnTitle<After: View>: View {
    let label: String
    var note: String = ""
    let title: String
    var labelColor: Color = BruutColor.grey2
    let after: After

    /// A title with something after the name (a medal, a tag).
    init(label: String, note: String = "", title: String, labelColor: Color = BruutColor.grey2,
         @ViewBuilder after: () -> After) {
        self.label = label
        self.note = note
        self.title = title
        self.labelColor = labelColor
        self.after = after()
    }
    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                BruutEyebrow(text: label, color: labelColor)
                Spacer(minLength: 8)
                if !note.isEmpty {
                    Text(note)
                        .font(BruutFont.text(11, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .frame(minHeight: 16)
            HStack(alignment: .center, spacing: 10) {
                Text(title)
                    .font(BruutFont.wide(k.title, type))
                    .tracking(-0.04 * k.title)
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                after
            }
            .frame(minHeight: k.m.small ? 30 : 32, alignment: .leading)
        }
        .padding(.horizontal, k.gutter)
    }
}

extension TrnTitle where After == EmptyView {
    init(label: String, note: String = "", title: String, labelColor: Color = BruutColor.grey2) {
        self.label = label
        self.note = note
        self.title = title
        self.labelColor = labelColor
        self.after = EmptyView()
    }
}

/// A quiet line on the page (TK.NOTE): empty states and short notes.
struct TrnNote: View {
    let text: String
    var size: CGFloat = 13
    var color: Color = BruutColor.grey2
    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Text(text)
            .font(BruutFont.text(size, .medium, type))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, k.gutter)
    }
}

// MARK: - Section head

/// A section head (Home's "This week"): 17 semibold, a quiet note or link
/// on the right.
struct TrnSection: View {
    let title: String
    var note: String = ""
    var link: String? = nil
    var linkID: String? = nil
    var onLink: (() -> Void)? = nil
    var top: CGFloat? = nil
    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(BruutFont.text(17, .semibold, type))
                .tracking(-0.17)
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let link, let onLink {
                Button(action: onLink) {
                    HStack(spacing: 4) {
                        Text(link)
                        BruutGlyphView(glyph: .chevron, size: 9, color: BruutColor.grey2)
                    }
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(linkID ?? "sectionLink")
            } else if !note.isEmpty {
                Text(note)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .frame(minHeight: 22)
        .padding(.horizontal, k.gutter)
        .padding(.top, top ?? k.sectionTop)
    }
}

// MARK: - Rows

/// A flat row's face (TK.ROW): the glyph column, the title (with an
/// optional tag) over an optional second line, a value, the chevron, and a
/// hairline under it from the text column. Wrap it in a Button or a
/// NavigationLink with `.buttonStyle(.plain)`.
struct TrnRow<Glyph: View, Tag: View>: View {
    let title: String
    var sub: String = ""
    var value: String = ""
    var valueColor: Color = BruutColor.grey1
    var chevron = true
    var last = false
    var dim = false
    /// No side margin: the row sits inside a card.
    var inset = false
    let glyph: Glyph
    let tag: Tag

    /// A row with a tag after its title (Yours, For you).
    init(title: String, sub: String = "", value: String = "", valueColor: Color = BruutColor.grey1, chevron: Bool = true,
         last: Bool = false, dim: Bool = false, inset: Bool = false,
         @ViewBuilder glyph: () -> Glyph, @ViewBuilder tag: () -> Tag) {
        self.title = title
        self.sub = sub
        self.value = value
        self.valueColor = valueColor
        self.chevron = chevron
        self.last = last
        self.dim = dim
        self.inset = inset
        self.glyph = glyph()
        self.tag = tag()
    }

    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        HStack(spacing: k.glyphGap) {
            glyph
                .frame(width: k.glyph)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(dim ? BruutColor.grey1 : BruutColor.text)
                            .lineLimit(large ? 3 : 1)
                            .truncationMode(.tail)
                        tag
                    }
                    if !sub.isEmpty {
                        Text(sub)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .monospacedDigit()
                            .lineLimit(large ? 3 : 1)
                    }
                }
                .padding(.vertical, sub.isEmpty ? 0 : (k.m.small ? 7 : 9))
                Spacer(minLength: 4)
                if !value.isEmpty {
                    Text(value)
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(valueColor)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
                if chevron {
                    BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey3)
                }
            }
            .frame(maxWidth: .infinity, minHeight: sub.isEmpty ? k.row1 : k.row2, alignment: .leading)
            .overlay(alignment: .bottom) {
                if !last { Rectangle().fill(BruutColor.hair).frame(height: 1) }
            }
        }
        .padding(.horizontal, inset ? 0 : k.gutter)
        .contentShape(.rect)
    }
}

extension TrnRow where Tag == EmptyView {
    init(title: String, sub: String = "", value: String = "", valueColor: Color = BruutColor.grey1, chevron: Bool = true,
         last: Bool = false, dim: Bool = false, inset: Bool = false, @ViewBuilder glyph: () -> Glyph) {
        self.title = title
        self.sub = sub
        self.value = value
        self.valueColor = valueColor
        self.chevron = chevron
        self.last = last
        self.dim = dim
        self.inset = inset
        self.glyph = glyph()
        self.tag = EmptyView()
    }
}

/// The small tag after a row's title: Yours, Free, Plus.
struct TrnTag: View {
    let text: String
    var color: Color = BruutColor.grey1
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Text(text)
            .font(BruutFont.text(11, .bold, type))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(minHeight: 18)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(BruutColor.raised))
            .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(BruutColor.rim2, lineWidth: 1) }
            .fixedSize()
    }
}

// MARK: - Cards

extension View {
    /// A card at full width (TK.CARD): the surface, radius 20, padding 16 / 14.
    func trnCard(top: CGFloat? = nil, bottom: CGFloat? = nil) -> some View {
        modifier(TrnCardModifier(top: top, bottom: bottom))
    }
}

private struct TrnCardModifier: ViewModifier {
    let top: CGFloat?
    let bottom: CGFloat?
    @Environment(\.trnMetrics) private var k

    func body(content: Content) -> some View {
        content
            .padding(.top, top ?? k.pad - 2)
            .padding(.bottom, bottom ?? k.pad)
            .padding(.horizontal, k.pad)
            .frame(maxWidth: .infinity, alignment: .leading)
            .bruutSurface()
            .padding(.horizontal, k.gutter)
    }
}

/// A card's caps label and its quiet note (TK.LABEL).
struct TrnLabel: View {
    let text: String
    var note: String = ""
    var chevron = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 8) {
            BruutEyebrow(text: text)
            Spacer(minLength: 6)
            if !note.isEmpty {
                Text(note)
                    .font(BruutFont.text(11, .semibold, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(1)
                    // "3 of 6 done" rolls to 4 (S7).
                    .contentTransition(.numericText())
            }
            if chevron { BruutGlyphView(glyph: .chevron, size: 9, color: BruutColor.grey3) }
        }
        .frame(minHeight: 16)
    }
}

// MARK: - Keys

/// The red key's face: an optional play triangle and the caps word.
struct TrnStartLabel: View {
    var text = "START"
    var play = true

    var body: some View {
        HStack(spacing: 10) {
            if play { BruutGlyphView(glyph: .play, size: 14, color: BruutColor.ink) }
            Text(text)
        }
    }
}

// MARK: - Stepper

/// − value + (TK.STEP): two 36 pt round keys with 44 pt targets around the
/// value in Unbounded. Locked keys are dimmed and still take a tap (they
/// say why).
struct TrnStepper: View {
    let value: String
    var unit: String = ""
    var canDown = true
    var canUp = true
    var label: String
    var id: String
    let down: () -> Void
    let up: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            key(minus: true, enabled: canDown, action: down)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(BruutFont.wide(17, type))
                    .tracking(-0.5)
                    .foregroundStyle(BruutColor.text)
                    .contentTransition(.numericText())
                    .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: value)
                if !unit.isEmpty {
                    Text(unit)
                        .font(BruutFont.text(11, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                }
            }
            .lineLimit(1)
            .frame(minWidth: 56)
            key(minus: false, enabled: canUp, action: up)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value + (unit.isEmpty ? "" : " " + unit))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if canUp { up() }
            case .decrement: if canDown { down() }
            @unknown default: break
            }
        }
        .accessibilityIdentifier(id)
    }

    private func key(minus: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            guard enabled else { return }
            Feel.play(.tick)
            action()
        } label: {
            Circle().fill(BruutColor.raised)
                .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                .overlay {
                    BruutGlyphShape(d: minus ? "M2.5 7h9" : "M2.5 7h9M7 2.5v9")
                        .stroke(BruutColor.text, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 12, height: 12)
                }
                .frame(width: 36, height: 36)
                .opacity(enabled ? 1 : 0.38)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(minus ? "Less" : "More")
    }
}

// MARK: - Chips and the switch

/// A 32 pt chip (the muscle filters, the rep presets): white when chosen.
struct TrnChip: View {
    let text: String
    let on: Bool
    var dim = false
    var id: String? = nil
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button {
            Feel.play(.tick)
            action()
        } label: {
            Text(text)
                .font(BruutFont.text(13, .semibold, type))
                .foregroundStyle(on ? BruutColor.ink : (dim ? BruutColor.grey2 : BruutColor.text))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(Capsule().fill(on ? BruutColor.text : BruutColor.raised))
                .overlay { if !on { Capsule().strokeBorder(BruutColor.rim2, lineWidth: 1) } }
                .fixedSize()
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id ?? "chip-\(text)")
    }
}

/// The segmented switch (UI.SEG): a raised thumb that slides to the choice.
struct TrnSegmented<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    let selected: Value
    var id: String = "segment"
    let select: (Value) -> Void
    @Namespace private var space
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, option in
                let on = option.value == selected
                Button {
                    guard !on else { return }
                    Feel.play(.tick)
                    withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { select(option.value) }
                } label: {
                    Text(option.title)
                        .font(BruutFont.text(13, on ? .bold : .semibold, type))
                        .foregroundStyle(on ? BruutColor.text : BruutColor.grey1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(BruutColor.key)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(BruutColor.rim2, lineWidth: 1)
                                    }
                                    .matchedGeometryEffect(id: "thumb", in: space)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("\(id)-\(i)")
            }
        }
        .padding(.horizontal, 3)
        .frame(height: 36)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(BruutColor.surface))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(BruutColor.rim, lineWidth: 1) }
    }
}

// MARK: - Glyphs

/// The rows' solid glyphs (TK.GL): program, plus, watch, calendar, the
/// progression ramp, a pencil and the share arrow. Cut-outs are drawn in
/// the page colour.
struct TrnGlyph: View {
    enum Kind { case program, plus, watch, calendar, ramp, log, share, minus }
    let kind: Kind
    var size: CGFloat = 22
    var color: Color = BruutColor.grey1

    var body: some View {
        let cut = BruutColor.page
        let color = color
        let kind = kind
        Canvas { c, box in
            let k = box.width / 24
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rad: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: x * k, y: y * k, width: w * k, height: h * k), cornerRadius: rad * k)
            }
            func line(_ pts: [(CGFloat, CGFloat)]) -> Path {
                var p = Path()
                for (i, q) in pts.enumerated() {
                    let pt = CGPoint(x: q.0 * k, y: q.1 * k)
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                return p
            }
            switch kind {
            case .program, .calendar:
                c.fill(r(3, 4, 18, 17, 3.4), with: .color(color))
                c.fill(r(7, 2, 2.4, 4.4, 1.2), with: .color(color))
                c.fill(r(14.6, 2, 2.4, 4.4, 1.2), with: .color(color))
                if kind == .program {
                    for (x, y) in [(6.2, 9.4), (10.4, 9.4), (14.6, 9.4), (6.2, 14.2), (10.4, 14.2)] {
                        c.fill(r(x, y, 3.2, 3.2, 1), with: .color(cut))
                    }
                } else {
                    c.fill(r(5.4, 9, 13.2, 1.8, 0.9), with: .color(cut))
                }
            case .plus, .minus:
                c.fill(Path(ellipseIn: CGRect(x: 2.4 * k, y: 2.4 * k, width: 19.2 * k, height: 19.2 * k)), with: .color(color))
                let bar = kind == .plus ? line([(12, 7.4), (12, 16.6)]) : Path()
                c.stroke(bar, with: .color(cut), style: StrokeStyle(lineWidth: 2.2 * k, lineCap: .round))
                c.stroke(line([(7.4, 12), (16.6, 12)]), with: .color(cut), style: StrokeStyle(lineWidth: 2.2 * k, lineCap: .round))
            case .watch:
                c.fill(r(9.6, 1.6, 4.8, 2.6, 1.1), with: .color(color))
                c.fill(Path(ellipseIn: CGRect(x: 3.8 * k, y: 5.2 * k, width: 16.4 * k, height: 16.4 * k)), with: .color(color))
                c.stroke(line([(12, 13.4), (12, 9.2)]), with: .color(cut), style: StrokeStyle(lineWidth: 2.2 * k, lineCap: .round))
                c.fill(Path(ellipseIn: CGRect(x: 10.5 * k, y: 11.9 * k, width: 3 * k, height: 3 * k)), with: .color(cut))
            case .ramp:
                c.fill(r(3, 14, 4.4, 7, 1.4), with: .color(color))
                c.fill(r(9.8, 9.5, 4.4, 11.5, 1.4), with: .color(color))
                c.fill(r(16.6, 4, 4.4, 17, 1.4), with: .color(color))
            case .log:
                c.fill(r(3, 3, 15, 18, 3.2), with: .color(color))
                c.stroke(line([(6.6, 8.6), (14.4, 8.6)]), with: .color(cut), style: StrokeStyle(lineWidth: 1.9 * k, lineCap: .round))
                c.stroke(line([(6.6, 12.6), (12, 12.6)]), with: .color(cut), style: StrokeStyle(lineWidth: 1.9 * k, lineCap: .round))
                c.stroke(line([(13, 18.6), (21, 10.6)]), with: .color(cut), style: StrokeStyle(lineWidth: 5 * k, lineCap: .round))
                c.stroke(line([(13, 18.6), (21, 10.6)]), with: .color(color), style: StrokeStyle(lineWidth: 2.6 * k, lineCap: .round))
            case .share:
                c.stroke(line([(12, 14), (12, 3)]), with: .color(color), style: StrokeStyle(lineWidth: 2.2 * k, lineCap: .round))
                c.stroke(line([(7.8, 7), (12, 2.8), (16.2, 7)]), with: .color(color),
                         style: StrokeStyle(lineWidth: 2.2 * k, lineCap: .round, lineJoin: .round))
                c.stroke(line([(8, 10), (5.6, 10), (5.6, 20.6), (18.4, 20.6), (18.4, 10), (16, 10)]), with: .color(color),
                         style: StrokeStyle(lineWidth: 2.2 * k, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A lift's figure for a row's glyph column, with the medal pinned on a
/// lift whose best set is a record.
struct TrnLiftGlyph: View {
    let name: String
    var record = false
    var size: CGFloat = 22
    var color: Color = BruutColor.grey1

    var body: some View {
        let icon = BruutLiftIcon(key: BruutIcons.key(lift: name), size: size, color: color)
        if record {
            icon.bruutMedalPin(size: 12, ring: BruutColor.page, dx: -2, dy: 1)
        } else {
            icon
        }
    }
}

// MARK: - The small round remove key

/// The 28 pt − circle at a row's end (a lift in the editor).
struct TrnRemoveKey: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle().fill(BruutColor.raised)
                .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                .overlay {
                    BruutGlyphShape(d: "M3 7h8")
                        .stroke(BruutColor.grey1, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 11, height: 11)
                }
                .frame(width: 28, height: 28)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Words

enum TrnWords {
    /// "1 lift", "6 lifts".
    static func lifts(_ n: Int) -> String { "\(n) \(n == 1 ? "lift" : "lifts")" }

    /// "6 lifts · 55 min": the minutes only when the app can estimate them.
    static func liftsAndMinutes(_ lifts: [Lift]) -> String {
        var s = Self.lifts(lifts.count)
        if let m = TrainPace.estimate(lifts) { s += " · \(m) min" }
        return s
    }

    /// "3 × 10", with " · each hand" for a pair.
    static func scheme(_ lift: Lift) -> String {
        "\(lift.sets) × \(lift.reps)" + (lift.isPair ? " · each hand" : "")
    }

    /// A progression rule in a few words: "build to 12, then +5 lb",
    /// "+5 lb when all sets land", nil for none.
    static func rule(_ style: RepStyle?) -> String? {
        guard let style else { return nil }
        let setup = ProgressionSetup.migrated(style).setup
        return rule(setup, paused: style.paused == true)
    }

    static func rule(_ setup: ProgressionSetup, paused: Bool = false) -> String {
        if paused { return "held" }
        let step = setup.addWeight == nil ? "next step" : setup.weightWords
        if setup.isFixed { return "\(step) when all sets land" }
        return "build to \(setup.high), then \(step)"
    }
}

// MARK: - Quiet words in a card, and the page margin

/// Quiet words inside a card or a row: 13 grey, wrapping, no page margin
/// (`TrnNote` is the page's own, with the margin).
struct TrnSub: View {
    let text: String
    var color: Color = BruutColor.grey2
    var weight: Font.Weight = .medium
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Text(text)
            .font(BruutFont.text(13, weight, type))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TrnGutterModifier: ViewModifier {
    @Environment(\.trnMetrics) private var k
    func body(content: Content) -> some View { content.padding(.horizontal, k.gutter) }
}

extension View {
    /// The page's side margin for this phone (smaller on the small iPhone).
    func trnGutter() -> some View { modifier(TrnGutterModifier()) }
}
