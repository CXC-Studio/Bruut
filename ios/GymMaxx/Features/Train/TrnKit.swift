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
    /// What a row's glyph is drawn on, for its cut-outs (`TrnGlyph`): the
    /// page, or the card a `trnCard` puts it on. Home sets its own.
    @Entry var rowGround: Color = BruutColor.page
}

// MARK: - The pushed page

/// A full page pushed over a tab (UI.PAGE): the back circle top left, an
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
            .padding(.top, BruutPageLayout.contentTop)
            // The last line scrolls clear of the docked foot, or of the
            // floating nav when nothing docks.
            .padding(.bottom, Foot.self == EmptyView.self ? NavClearance.foot(navRoom: navRoom, rest: 24) : 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > BruutPageLayout.titleGone(small: k.m.small)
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
                    // The foot is solid, so the nav's fade stays off the key;
                    // the rows fade out over it instead of being cut.
                    .docksKey()
                    .overlay(alignment: .top) {
                        LinearGradient(colors: [BruutColor.page.opacity(0), BruutColor.page], startPoint: .top, endPoint: .bottom)
                            .frame(height: 24)
                            .offset(y: -24)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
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

    var body: some View {
        BruutPageHeader(title: title, titleShown: scrolled, gutter: k.gutter, backID: backID, back: {
            Feel.selection()
            if let onBack { onBack() } else { dismiss() }
        }, action: {
            if let action, let onAction {
                BruutHeaderAction(title: action, enabled: actionEnabled, action: onAction)
                    .accessibilityIdentifier(actionID ?? "pageAction")
            }
        })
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

/// A pushed page's title: the shared `BruutPageTitle` in the page's margin,
/// with the label and its note as the line of facts under the name.
struct TrnTitle<After: View>: View {
    let label: String
    var note: String = ""
    let title: String
    var labelColor: Color = BruutColor.grey1
    let after: After

    /// A title with something after the name (a medal, a tag).
    init(label: String, note: String = "", title: String, labelColor: Color = BruutColor.grey1,
         @ViewBuilder after: () -> After) {
        self.label = label
        self.note = note
        self.title = title
        self.labelColor = labelColor
        self.after = after()
    }
    @Environment(\.trnMetrics) private var k

    var body: some View {
        BruutPageTitle(title: title, facts: BruutPageLayout.facts(label, note), factsColor: labelColor,
                       size: k.title) { after }
            .padding(.horizontal, k.gutter)
    }
}

extension TrnTitle where After == EmptyView {
    init(label: String, note: String = "", title: String, labelColor: Color = BruutColor.grey1) {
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

/// A section head: Home's own (`BruutSectionHeader`), in a Train page's
/// gutter.
struct TrnSection: View {
    let title: String
    var note: String = ""
    var link: String? = nil
    var linkID: String? = nil
    var onLink: (() -> Void)? = nil
    var top: CGFloat? = nil
    /// The space under the head: 10 over a card, none over flat rows.
    var bottom: CGFloat = 0
    @Environment(\.trnMetrics) private var k

    var body: some View {
        BruutSectionHeader(title: title, link: link, note: note.isEmpty ? nil : note,
                           linkIdentifier: linkID ?? "sectionLink", action: onLink)
            .padding(.horizontal, k.gutter)
            .padding(.top, top ?? k.sectionTop)
            .padding(.bottom, bottom)
    }
}

// MARK: - Rows

/// A flat row's face (TK.ROW): the glyph column, the title (with an
/// optional tag) over an optional second line, a value, the chevron, and a
/// hairline under it from the text column. Wrap it in a Button or a
/// NavigationLink with `.buttonStyle(BruutPressStyle())`.
struct TrnRow<Glyph: View, Tag: View>: View {
    let title: String
    var sub: String = ""
    /// The second line with its least part left out, for when all of it
    /// doesn't fit on one: a number is never cut short.
    var subShort: String = ""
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
         last: Bool = false, dim: Bool = false, inset: Bool = false, subShort: String = "",
         @ViewBuilder glyph: () -> Glyph, @ViewBuilder tag: () -> Tag) {
        self.title = title
        self.sub = sub
        self.subShort = subShort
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
                        LiftNameText(title)
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(dim ? BruutColor.grey1 : BruutColor.text)
                            .lineLimit(large ? 3 : 1)
                            .truncationMode(.tail)
                        tag
                    }
                    if !sub.isEmpty {
                        Group {
                            if subShort.isEmpty || large {
                                Text(sub)
                            } else {
                                ViewThatFits(in: .horizontal) {
                                    Text(sub)
                                    Text(subShort)
                                }
                            }
                        }
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .lineLimit(large ? 3 : 1)
                    }
                }
                .padding(.vertical, sub.isEmpty ? 0 : (k.m.small ? 7 : 9))
                // No spacer: with nothing after them the words run to the edge.
                .frame(maxWidth: .infinity, alignment: .leading)
                if !value.isEmpty {
                    Text(value)
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(valueColor)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
                if chevron {
                    BruutEndChevron(size: 11, color: BruutColor.grey3)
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
         last: Bool = false, dim: Bool = false, inset: Bool = false, subShort: String = "",
         @ViewBuilder glyph: () -> Glyph) {
        self.title = title
        self.sub = sub
        self.subShort = subShort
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
            .environment(\.rowGround, BruutColor.surface)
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
            if chevron { BruutEndChevron(size: 9, color: BruutColor.grey3) }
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
        // The circles' edges, not their targets', meet the row's.
        .padding(.horizontal, -4)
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
            Feel.selection()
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
        .buttonStyle(BruutPressStyle())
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            Feel.selection()
            action()
        } label: {
            Text(text)
                .font(BruutFont.text(13, .semibold, type))
                .foregroundStyle(on ? BruutColor.ink : (dim ? BruutColor.grey2 : BruutColor.text))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(minHeight: 32)
                .background(Capsule().fill(on ? BruutColor.text : BruutColor.raised))
                .fixedSize()
                .animation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion), value: on)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id ?? "chip-\(text)")
    }
}

/// The segmented switch (UI.SEG), drawn as `MiniTrack` is: the picked one
/// white with ink words, sliding to the next choice.
struct TrnSegmented<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    let selected: Value
    var id: String = "segment"
    let select: (Value) -> Void
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let words = SwitchTrack.words(options.map { $0.title }, type)
        SwitchColumns(words: words) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, option in
                let on = option.value == selected
                Button {
                    guard !on else { return }
                    Feel.selection()
                    withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { select(option.value) }
                } label: {
                    Text(option.title)
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(on ? BruutColor.ink : BruutColor.grey1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, SwitchFit.pad)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("\(id)-\(i)")
            }
        }
        .frame(height: max(36, SwitchTrack.height(type)))
        .background { SwitchTrack(words: words, picked: options.firstIndex { $0.value == selected }) }
    }
}

// MARK: - Glyphs

/// The rows' solid glyphs (TK.GL): program, plus, watch, calendar, the
/// progression ramp, a pencil and the share arrow. Cut-outs are drawn in
/// the colour behind the row (`rowGround`): the page's or a card's.
struct TrnGlyph: View {
    enum Kind { case program, plus, watch, calendar, ramp, log, share, minus }
    let kind: Kind
    var size: CGFloat = 22
    var color: Color = BruutColor.grey1
    @Environment(\.rowGround) private var ground

    var body: some View {
        let cut = ground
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
    @Environment(\.rowGround) private var ground

    var body: some View {
        let icon = BruutLiftIcon(key: BruutIcons.key(lift: name), size: size, color: color)
        if record {
            icon.bruutMedalPin(size: 12, ring: ground, dx: -2, dy: 1)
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
        .buttonStyle(BruutPressStyle())
        // The circle's edge, not its target's, meets the row's.
        .padding(.trailing, -8)
        .accessibilityLabel(label)
    }
}

// MARK: - Words

enum TrnWords {
    /// Under Quick log, in the Library and on Home's day with no program.
    static let quickLog = "A set done without the logger"

    /// "1 lift", "6 lifts".
    static func lifts(_ n: Int) -> String { "\(n) \(n == 1 ? "lift" : "lifts")" }

    /// "6 lifts · 55 min": the minutes only when the app can estimate them.
    static func liftsAndMinutes(_ lifts: [Lift]) -> String {
        var s = Self.lifts(lifts.count)
        if let m = TrainPace.estimate(lifts) { s += " · \(m) min" }
        return s
    }

    /// A recent workout's second line, "Mon, Nov 30 · 56 min · 25,520 lb",
    /// and the same without its minutes for a narrow row.
    static func recent(day: String, minutes: Int?, amount: String) -> (full: String, short: String) {
        let short = "\(day) · \(amount)"
        guard let minutes, (1...300).contains(minutes) else { return (short, short) }
        return ("\(day) · \(minutes) min · \(amount)", short)
    }

    /// "3 × 10", with " · each hand" for a pair.
    static func scheme(_ lift: Lift) -> String {
        lift.eachHand("\(lift.sets) × \(lift.reps)")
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
    let edges: Edge.Set
    @Environment(\.trnMetrics) private var k
    func body(content: Content) -> some View { content.padding(edges, k.gutter) }
}

extension View {
    /// The page's side margin for this phone (smaller on the small iPhone).
    func trnGutter(_ edges: Edge.Set = .horizontal) -> some View { modifier(TrnGutterModifier(edges: edges)) }
}
