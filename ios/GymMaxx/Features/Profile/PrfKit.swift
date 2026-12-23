import SwiftUI

// The profile's page kit (mockups/app-v1 src/p-profile.js and the page kit
// it is built from, t-kit.js and ui.js), on top of Home's tokens and pieces
// (BruutTokens.swift, BruutKit.swift). One page shell with the back circle
// and a title that fades in once the page's own title has scrolled under
// it; flat rows under section heads (a glyph column, a short label, the
// current value, a chevron); switches, steppers and segmented controls on
// the right of a row. No glows, tints or gradients on containers.

// MARK: - Measures

/// The profile's measures for the standard and the small iPhone (the
/// prototype's TK.M over Home's MX). The small iPhone is anything under
/// 700 pt tall, as Home's.
nonisolated struct PrfMetrics: Equatable, Sendable {
    let small: Bool
    /// The page's side margin.
    var gutter: CGFloat { small ? 16 : 20 }
    /// The text column, from the screen's edge.
    var column: CGFloat { small ? 56 : 62 }
    /// A row glyph's box.
    var icon: CGFloat { small ? 24 : 26 }
    /// From the glyph's box to the text column.
    var glyphGap: CGFloat { column - gutter - icon }
    /// A one-line row, and a row with a control or a second line.
    var row1: CGFloat { small ? 44 : 48 }
    var row2: CGFloat { small ? 52 : 56 }
    /// Above a section head.
    var sectionTop: CGFloat { small ? 24 : 28 }
    /// A card's side padding.
    var pad: CGFloat { small ? 14 : 16 }
    /// A page's title.
    var title: CGFloat { small ? 26 : 30 }
    /// A key in a page's foot.
    var key: CGFloat { small ? BruutButton.secondaryHeight : BruutButton.primaryHeight }
    /// The avatar at the top of the profile.
    var avatar: CGFloat { small ? 54 : 68 }

    static func pick(height: CGFloat) -> PrfMetrics { PrfMetrics(small: height < 700) }
}

extension EnvironmentValues {
    @Entry var prfMetrics = PrfMetrics(small: false)
}

// MARK: - The page

/// A profile page: the back circle on the page's edge, a centred title that
/// shows once the page has scrolled, at most one action on the right, and
/// the content scrolling under the header band. A full page with back,
/// never a pull-up sheet.
struct PrfPage<Content: View, Action: View>: View {
    let title: String
    /// The page's id for UI tests.
    var id: String = "prfPage"
    var backID = "back"
    var backLabel = "Back"
    /// Back's action; the stack's dismiss when nil.
    var onBack: (() -> Void)? = nil
    /// Unsaved changes on the page: Back asks before it leaves, and the
    /// swipe back waits.
    var isDirty = false
    @ViewBuilder var action: Action
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var height: CGFloat = 874
    @State private var titleShown = false
    @State private var confirmsDiscard = false

    var body: some View {
        let m = PrfMetrics.pick(height: height)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, BruutPageLayout.contentTop)
            .clearsNav(else: 40)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: Bool.self) { g in
            g.contentOffset.y + g.contentInsets.top > BruutPageLayout.titleGone(small: m.small)
        } action: { _, shown in
            guard shown != titleShown else { return }
            withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { titleShown = shown }
        }
        .accessibilityIdentifier(id)
        .safeAreaInset(edge: .top, spacing: 0) { header(m) }
        .environment(\.prfMetrics, m)
        .background(BruutColor.page.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { p in
            p.size.height + p.safeAreaInsets.top + p.safeAreaInsets.bottom
        } action: { h in
            height = h
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .keepsSwipeBack(blocked: isDirty)
        .asksToDiscard(isPresented: $confirmsDiscard) { leave() }
    }

    private func leave() {
        if let onBack { onBack() } else { dismiss() }
    }

    private func header(_ m: PrfMetrics) -> some View {
        BruutPageHeader(title: title, titleShown: titleShown, gutter: m.gutter, backLabel: backLabel, backID: backID,
                        back: { if isDirty { confirmsDiscard = true } else { leave() } }, action: { action })
    }
}

extension PrfPage where Action == EmptyView {
    init(title: String, id: String = "prfPage", backID: String = "back", backLabel: String = "Back",
         onBack: (() -> Void)? = nil, isDirty: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.id = id
        self.backID = backID
        self.backLabel = backLabel
        self.onBack = onBack
        self.isDirty = isDirty
        self.action = EmptyView()
        self.content = content()
    }
}

/// A text action on the right of a page's header ("Edit").
struct PrfTextAction: View {
    let title: String
    let action: () -> Void

    var body: some View {
        BruutHeaderAction(title: title, action: action)
    }
}

// MARK: - Words

/// A page's title block: the shared `BruutPageTitle` in the page's margin.
struct PrfTitle: View {
    var facts = ""
    let title: String
    @Environment(\.prfMetrics) private var m

    var body: some View {
        BruutPageTitle(title: title, facts: facts, size: m.title)
            .padding(.horizontal, m.gutter)
    }
}

/// The shared section head with the profile's own space round it.
struct PrfSection: View {
    let title: String
    var note: String? = nil
    var top: CGFloat? = nil
    @Environment(\.prfMetrics) private var m

    var body: some View {
        BruutSectionHeader(title: title, note: note)
            .padding(.top, top ?? m.sectionTop)
            .padding(.bottom, 4)
            .padding(.horizontal, m.gutter)
    }
}

/// One quiet line under a group.
struct PrfNote: View {
    let text: String
    var top: CGFloat = 8
    var color: Color = BruutColor.grey2
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Text(text)
            .font(BruutFont.text(13, .medium, type))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, top)
            .padding(.horizontal, m.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The page's side margin, for a piece written in a page's own body: the
/// page hands its measures only to the views inside it.
struct PrfGutter: ViewModifier {
    @Environment(\.prfMetrics) private var m

    func body(content: Content) -> some View {
        content.padding(.horizontal, m.gutter)
    }
}

/// The hairline between rows.
struct PrfHair: View {
    var body: some View {
        Rectangle().fill(BruutColor.hair).frame(height: 1).accessibilityHidden(true)
    }
}

// MARK: - Rows

/// A row's look: the glyph column, the label, the current value and the
/// chevron, a hairline from the text column. At the accessibility sizes
/// the value goes under the label.
struct PrfRowLabel: View {
    var glyph: PrfGlyph? = nil
    var glyphColor: Color = BruutColor.grey1
    let title: String
    var sub: String? = nil
    var value: String? = nil
    var valueColor: Color = BruutColor.grey1
    var titleColor: Color = BruutColor.text
    var chevron = true
    var last = false
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        HStack(spacing: m.glyphGap) {
            if let glyph {
                PrfGlyphView(glyph: glyph, size: 22, color: glyphColor)
                    .frame(width: m.icon)
            }
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(titleColor)
                        .lineLimit(large ? 3 : 1)
                    if let sub {
                        Text(sub)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .lineLimit(large ? 3 : 1)
                    }
                    if large, let value, !value.isEmpty {
                        Text(value)
                            .font(BruutFont.text(15, .medium, type))
                            .foregroundStyle(valueColor)
                            .monospacedDigit()
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 8)
                if !large, let value, !value.isEmpty {
                    Text(value)
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(valueColor)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                if chevron {
                    BruutEndChevron()
                }
            }
        }
        .padding(.vertical, sub == nil ? 4 : 8)
        .frame(minHeight: sub == nil ? m.row1 : m.row2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .overlay(alignment: .bottom) {
            if !last { PrfHair().padding(.leading, glyph == nil ? 0 : m.icon + m.glyphGap) }
        }
        .padding(.horizontal, m.gutter)
        .accessibilityElement(children: .combine)
    }
}

/// A flat row's press: it dims while the finger is down.
struct PrfPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrfPressBody(configuration: configuration)
    }
}

private struct PrfPressBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(BruutSpring.pick(BruutSpring.press, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// A row that pushes a page.
struct PrfLinkRow<Destination: View>: View {
    var glyph: PrfGlyph? = nil
    var glyphColor: Color = BruutColor.grey1
    let title: String
    var sub: String? = nil
    var value: String? = nil
    var last = false
    let id: String
    @ViewBuilder var destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            PrfRowLabel(glyph: glyph, glyphColor: glyphColor, title: title, sub: sub, value: value, last: last)
        }
        .buttonStyle(PrfPress())
        .accessibilityIdentifier(id)
    }
}

/// A row that does something in place (or opens a sheet).
struct PrfActionRow: View {
    var glyph: PrfGlyph? = nil
    var glyphColor: Color = BruutColor.grey1
    let title: String
    var sub: String? = nil
    var value: String? = nil
    var titleColor: Color = BruutColor.text
    var chevron = true
    var last = false
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PrfRowLabel(glyph: glyph, glyphColor: glyphColor, title: title, sub: sub, value: value,
                        titleColor: titleColor, chevron: chevron, last: last)
        }
        .buttonStyle(PrfPress())
        .accessibilityIdentifier(id)
    }
}

/// A plain row with a control on the right: the label left, the switch,
/// stepper, segmented control or value right. At the accessibility sizes
/// the control goes under the label.
struct PrfControlRow<Control: View>: View {
    var glyph: PrfGlyph? = nil
    let title: String
    var titleColor: Color = BruutColor.text
    var tall = true
    var last = false
    @ViewBuilder var control: Control
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                           : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        HStack(spacing: m.glyphGap) {
            if let glyph {
                PrfGlyphView(glyph: glyph, size: 22, color: BruutColor.grey1)
                    .frame(width: m.icon)
            }
            layout {
                Text(title)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(titleColor)
                    .lineLimit(large ? 3 : 1)
                    .minimumScaleFactor(0.85)
                if !large { Spacer(minLength: 0) }
                control
            }
        }
        .padding(.vertical, large ? 10 : 4)
        .frame(minHeight: tall ? m.row2 : m.row1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            if !last { PrfHair().padding(.leading, glyph == nil ? 0 : m.icon + m.glyphGap) }
        }
        .padding(.horizontal, m.gutter)
    }
}

/// A row with a switch (`BruutSwitchStyle`: white when on, plays Tick).
struct PrfSwitchRow: View {
    let title: String
    @Binding var isOn: Bool
    var enabled = true
    var last = false
    let id: String
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { on in
            guard on != isOn else { return }
            isOn = on
        })) {
            Text(title)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(enabled ? BruutColor.text : BruutColor.grey1)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)
        }
        .toggleStyle(.bruutSwitch)
        .disabled(!enabled)
        .frame(minHeight: m.row1)
        .overlay(alignment: .bottom) { if !last { PrfHair() } }
        .padding(.horizontal, m.gutter)
        .accessibilityIdentifier(id)
    }
}

/// The destructive row, red words, last on the page, behind a confirmation.
struct PrfRedRow: View {
    let glyph: PrfGlyph
    let title: String
    var last = false
    let id: String
    let action: () -> Void

    var body: some View {
        PrfActionRow(glyph: glyph, glyphColor: BruutColor.redText, title: title, titleColor: BruutColor.redText,
                     chevron: false, last: last, id: id, action: action)
    }
}

// MARK: - Controls

/// − value +: two 36 pt round keys (44 to tap) around the value in
/// Unbounded. One adjustable element for VoiceOver. Each step plays Tick
/// and the value rolls.
struct PrfStepper: View {
    let value: String
    var unit: String? = nil
    let label: String
    var canDown = true
    var canUp = true
    var width: CGFloat = 56
    let id: String
    let down: () -> Void
    let up: () -> Void
    /// A tap on the number types it, in the box the calculators' numbers
    /// have; nil: the number is only read.
    var edit: (() -> Void)? = nil
    var editID = ""
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let edit {
            HStack(spacing: 6) {
                key(minus: true, enabled: canDown, action: down)
                    .accessibilityLabel("Less, \(label)")
                Button {
                    Feel.selection()
                    edit()
                } label: {
                    number
                        .padding(.horizontal, 8)
                        .frame(minHeight: 36)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BruutColor.raised))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(BruutColor.rim2, lineWidth: 1)
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityLabel(label)
                .accessibilityValue(spoken)
                .accessibilityHint("Type a number")
                .accessibilityAdjustableAction(adjust)
                .accessibilityIdentifier(editID)
                key(minus: false, enabled: canUp, action: up)
                    .accessibilityLabel("More, \(label)")
            }
            .fixedSize()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(id)
        } else {
            reading
        }
    }

    private var spoken: String { unit.map { "\(value) \($0)" } ?? value }

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(BruutFont.wide(17, type))
                .tracking(-0.5)
                .foregroundStyle(BruutColor.text)
                .monospacedDigit()
                .contentTransition(.numericText())
            if let unit {
                Text(unit)
                    .font(BruutFont.text(11, .semibold, type))
                    .foregroundStyle(BruutColor.grey2)
            }
        }
        .lineLimit(1)
        .frame(minWidth: width)
        .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: value)
    }

    /// The number with its two keys, one element to VoiceOver.
    private var reading: some View {
        HStack(spacing: 6) {
            key(minus: true, enabled: canDown, action: down)
            number
            key(minus: false, enabled: canUp, action: up)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction(adjust)
        .accessibilityIdentifier(id)
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection) {
        switch direction {
        case .increment: if canUp { step(up) }
        case .decrement: if canDown { step(down) }
        @unknown default: break
        }
    }

    private func step(_ action: () -> Void) {
        Feel.selection()
        action()
    }

    private func key(minus: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            guard enabled else { Feel.play(.lock); return }
            step(action)
        } label: {
            PrfGlyphView(glyph: minus ? .minus : .plus, size: 12, color: BruutColor.text)
                .frame(width: 36, height: 36)
                .background(Circle().fill(BruutColor.raised))
                .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                .opacity(enabled ? 1 : 0.38)
                .contentShape(MinHitShape())
        }
        .buttonStyle(BruutPressStyle())
    }
}

/// The range / mode switch, drawn as `MiniTrack` is: a 32 pt track, the
/// picked one white with ink words. The pick slides; it plays Tick.
struct PrfSegmented<Value: Hashable>: View {
    let options: [Value]
    let selected: Value
    let title: (Value) -> String
    let label: String
    var width: CGFloat? = nil
    var enabled = true
    var ident: ((Value) -> String)? = nil
    let pick: (Value) -> Void
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let words = SwitchTrack.words(options.map(title), type)
        SwitchColumns(words: words) {
            ForEach(options, id: \.self) { v in
                segment(v)
            }
        }
        .background { SwitchTrack(words: words, picked: options.firstIndex(of: selected)) }
        .frame(width: type.isAccessibilitySize ? nil : width)
        .opacity(enabled ? 1 : 0.45)
        .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion), value: selected)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func segment(_ v: Value) -> some View {
        let on = v == selected
        return Button {
            guard enabled, v != selected else { return }
            Feel.selection()
            pick(v)
        } label: {
            Text(title(v))
                .font(BruutFont.text(13, .semibold, type))
                .foregroundStyle(on ? BruutColor.ink : BruutColor.grey1)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, SwitchFit.pad)
                .frame(maxWidth: .infinity, minHeight: SwitchTrack.height(type))
                .contentShape(MinHitShape())
        }
        .buttonStyle(PrgRowButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel(title(v))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(ident?(v) ?? "")
    }
}

/// The face of a size you own or don't (plates, dumbbells): owned is the
/// strong grey fill with white words and a tick in the corner, missing a
/// dashed outline with grey words. White is kept for a pick, one of several,
/// so a page of owned sizes stays quiet. 44 tall.
struct PrfOwnTile: View {
    let title: String
    let on: Bool
    @Environment(\.dynamicTypeSize) private var type

    /// The narrowest tile that holds "2.5" beside the tick, before Dynamic
    /// Type: six plates fit one row on every iPhone.
    static let narrow: CGFloat = 50
    static let gap: CGFloat = 6

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
        Text(title)
            .font(BruutFont.text(15, .semibold, type))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(on ? BruutColor.text : BruutColor.grey2)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                if on {
                    shape.fill(BruutSecondaryStyle.strongFill)
                } else {
                    shape.strokeBorder(BruutColor.grey3, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .overlay(alignment: .topTrailing) {
                if on {
                    Image(systemName: "checkmark")
                        .font(BruutFont.text(8, .heavy, .large))
                        .foregroundStyle(BruutColor.grey1)
                        .padding(6)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(shape)
    }
}

/// A chip: white with ink when it's on, the raised fill when not. 36 tall,
/// 44 to tap.
struct PrfChip: View {
    let title: String
    let on: Bool
    var dim = false
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(BruutFont.text(15, .semibold, type))
                .monospacedDigit()
                .foregroundStyle(ink)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minWidth: 52, minHeight: 36)
                .background(Capsule().fill(on ? BruutColor.text : BruutColor.raised))
                .contentShape(MinHitShape())
        }
        .buttonStyle(PrfPress())
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private var ink: Color {
        on ? BruutColor.ink : (dim ? BruutColor.grey2 : BruutColor.text)
    }
}

/// A value with a chevron on the right of a control row.
struct PrfValue: View {
    let text: String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 8) {
            Text(text)
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .monospacedDigit()
                .lineLimit(1)
            BruutEndChevron()
        }
    }
}

/// Wraps chips onto as many lines as they need.
struct PrfFlow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                y += line + spacing
                x = 0
                line = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            line = max(line, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += line + spacing
                x = bounds.minX
                line = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

// MARK: - The confirmation

/// A short confirmation as a sheet (erase): the title, two lines, and a
/// grey key with red words; the first tap arms it solid red, the second
/// does it. Cancel at the top right.
struct PrfConfirmSheet: View {
    let title: String
    let line: String
    let sub: String
    let key: String
    let armedKey: String
    var id: String = "confirmSheet"
    /// A safer thing to do first, on a grey key over the red one.
    var firstKey: String? = nil
    var firstID = "confirmFirst"
    var first: () -> Void = {}
    let confirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var armed = false
    /// The content's own height, which is the sheet's.
    @State private var fit: CGFloat?

    /// Between the words and the keys.
    static let keyGap: CGFloat = 24
    /// The sheet's height at the standard text size with two lines of each:
    /// what it opens at before its own content is measured.
    static func height(keys: Int, line: CGFloat = 36, sub: CGFloat = 32) -> CGFloat {
        18 + BruutPageLayout.target + 6 + line + 2 + sub + keyGap
            + CGFloat(keys) * BruutButton.primaryHeight + CGFloat(keys - 1) * 8 + 12
    }

    var body: some View {
        let large = type.isAccessibilitySize
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(title)
                    .font(BruutFont.text(17, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                PrfTextAction(title: "Cancel") { dismiss() }
                    .accessibilityIdentifier("confirmCancel")
                    .padding(.trailing, -BruutPageLayout.inset)
            }
            .padding(.top, 18)
            Text(line)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Text(sub)
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            // The keys follow the words; at the accessibility sizes they hold
            // the sheet's foot.
            if large { Spacer(minLength: Self.keyGap) } else { Color.clear.frame(height: Self.keyGap) }
            if let firstKey {
                Button(action: first) { PrfGreyKeyLabel(title: firstKey, height: BruutButton.primaryHeight) }
                    .buttonStyle(PrfPress())
                    .accessibilityIdentifier(firstID)
                    .padding(.bottom, 8)
            }
            Button {
                if armed {
                    Feel.play(.lock)
                    confirm()
                } else {
                    Feel.play(.lock)
                    withAnimation(BruutSpring.pick(BruutSpring.confirm, reduceMotion: reduceMotion)) { armed = true }
                }
            } label: {
                Text(armed ? armedKey : key)
                    .font(BruutFont.text(17, .bold, type))
                    .foregroundStyle(armed ? BruutColor.ink : BruutColor.redText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: BruutButton.primaryHeight)
                    .background(Capsule().fill(armed ? BruutColor.red : BruutColor.raised))
                    .contentShape(.capsule)
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityIdentifier(id)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 20)
        .fixedSize(horizontal: false, vertical: !large)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit = $0 }
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents(large ? [.height(firstKey == nil ? 420 : 600), .large]
                             : [.height(fit ?? Self.height(keys: firstKey == nil ? 1 : 2))])
        .presentationDragIndicator(.visible)
        .presentationBackground(BruutColor.surface)
    }
}

// MARK: - Glyphs

/// The profile's solid glyphs (p-profile.js GL and t-kit.js TK.GL), on a
/// 24 grid, the nav's weight. A cut is drawn in the colour behind.
nonisolated enum PrfGlyphPart: Sendable {
    case fill(String)
    case stroke(String, CGFloat)
    case circle(CGFloat, CGFloat, CGFloat)
    case rect(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
    /// The same, drawn in the colour behind (a cut).
    case cutFill(String)
    case cutStroke(String, CGFloat)
    case cutCircle(CGFloat, CGFloat, CGFloat)
    case cutRect(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
}

enum PrfGlyph: String, CaseIterable {
    case weight, target, timer, ramp, barbell, person, heart, bell, speaker, lock, appIcon, home, export, shield, doc
    case restore, trash, star, check, minus, plus, book, tape, calculator, drop

    var parts: [PrfGlyphPart] {
        switch self {
        case .weight:
            return [.stroke("M8.6 7.4a3.4 3.4 0 1 1 6.8 0", 2.2),
                    .fill("M6.6 8.6h10.8l3 11.4a1.2 1.2 0 0 1-1.2 1.4H4.8a1.2 1.2 0 0 1-1.2-1.4z")]
        case .target:
            return [.rect(3, 4, 18, 17, 3.4), .cutRect(5.4, 9, 13.2, 1.8, 0.9), .rect(7, 2, 2.4, 4.4, 1.2), .rect(14.6, 2, 2.4, 4.4, 1.2)]
        case .timer:
            return [.rect(9.4, 1.4, 5.2, 2.8, 1.2), .circle(12, 13.4, 8.6), .cutStroke("M12 13.4V8.4", 2.3), .cutCircle(12, 13.4, 1.6)]
        case .ramp:
            return [.rect(2.8, 14, 5, 7.2, 1.6), .rect(9.5, 9.4, 5, 11.8, 1.6), .rect(16.2, 3.6, 5, 17.6, 1.6)]
        case .barbell:
            return [.rect(1.4, 10.8, 21.2, 2.4, 1.2), .rect(3.8, 5.8, 3.6, 12.4, 1.5), .rect(16.6, 5.8, 3.6, 12.4, 1.5),
                    .rect(8, 8, 2.4, 8, 1), .rect(13.6, 8, 2.4, 8, 1)]
        case .person:
            return [.circle(12, 6.8, 4.2), .fill("M3.8 21.2C3.8 16.4 7.5 13 12 13C16.5 13 20.2 16.4 20.2 21.2Z")]
        case .heart:
            return [.fill("M12 21C12 21 3 15.6 3 9.4A4.8 4.8 0 0 1 12 6.6A4.8 4.8 0 0 1 21 9.4C21 15.6 12 21 12 21Z")]
        case .bell:
            return [.fill("M12 2.4c-3.8 0-6.4 2.9-6.4 6.7v3.7L3.7 16a1 1 0 0 0 .9 1.5h14.8a1 1 0 0 0 .9-1.5l-1.9-3.2V9.1c0-3.8-2.6-6.7-6.4-6.7z"),
                    .fill("M9.1 19.2a2.9 2.9 0 0 0 5.8 0z")]
        case .speaker:
            return [.fill("M3.2 8.8h3.9l5.1-4.3a.8.8 0 0 1 1.3.6v13.8a.8.8 0 0 1-1.3.6l-5.1-4.3H3.2a1 1 0 0 1-1-1v-4.4a1 1 0 0 1 1-1z"),
                    .stroke("M16.6 8.6a4.8 4.8 0 0 1 0 6.8M19.2 6a8.4 8.4 0 0 1 0 12", 2.1)]
        case .lock:
            return [.rect(5.2, 1.6, 13.6, 20.8, 3.4), .cutRect(8.5, 12.2, 7, 5.4, 1.3),
                    .cutStroke("M9.8 12.4v-1.5a2.2 2.2 0 0 1 4.4 0v1.5", 1.6)]
        case .appIcon:
            return [.rect(2.8, 2.8, 18.4, 18.4, 5.4),
                    .cutStroke("M9 7.4h3.6a2.3 2.3 0 0 1 0 4.6H9zM9 12h4.2a2.3 2.3 0 0 1 0 4.6H9z", 2.1)]
        case .home:
            return [.fill("M2.8 11.4L12 3.2l9.2 8.2V20a1.2 1.2 0 0 1-1.2 1.2h-5V15.6H9v5.6H4a1.2 1.2 0 0 1-1.2-1.2z")]
        case .export:
            return [.rect(3.4, 9.6, 17.2, 11.6, 3.2), .cutStroke("M12 16V3.4", 5.6),
                    .stroke("M12 15.6V3.6M7.8 7.6L12 3.4l4.2 4.2", 2.4)]
        case .shield:
            return [.fill("M12 2L4 5.1v6.3c0 5.1 3.4 8.9 8 10.6 4.6-1.7 8-5.5 8-10.6V5.1z"),
                    .cutStroke("M8.6 12.1l2.4 2.4 4.6-5", 2.1)]
        case .doc:
            return [.fill("M6 2.2h8.4l4.8 4.8V20a1.8 1.8 0 0 1-1.8 1.8H6A1.8 1.8 0 0 1 4.2 20V4A1.8 1.8 0 0 1 6 2.2z"),
                    .cutStroke("M8 12.2h8M8 16.2h5.6", 1.9)]
        case .drop:
            return [.fill("M12 2.6C12 2.6 5.4 9.8 5.4 14.4a6.6 6.6 0 0 0 13.2 0C18.6 9.8 12 2.6 12 2.6Z")]
        case .restore:
            return [.stroke("M12.2 3.4a8.6 8.6 0 1 1-8.5 10.2", 2.7), .fill("M1.9 4.2l1.5 7.2 6.6-3z")]
        case .trash:
            return [.rect(3.2, 4.4, 17.6, 3.1, 1.5), .rect(8.8, 1.8, 6.4, 3.6, 1.5),
                    .fill("M5.2 9h13.6l-1 11.1a1.9 1.9 0 0 1-1.9 1.7H8.1a1.9 1.9 0 0 1-1.9-1.7z")]
        case .star:
            return [.fill("M12 2.2l2.8 6.3 6.8.7-5.1 4.6 1.5 6.7L12 17l-6 3.5 1.5-6.7-5.1-4.6 6.8-.7z")]
        case .check:
            return [.circle(12, 12, 10), .cutStroke("M7.4 12.4l3 3 6.2-6.6", 2.4)]
        case .minus:
            return [.stroke("M3.6 12h16.8", 4)]
        case .plus:
            return [.stroke("M12 3.2v17.6M3.2 12h17.6", 4)]
        case .book:
            return [.fill("M4 4.2A2.2 2.2 0 0 1 6.2 2h12.4a1.4 1.4 0 0 1 1.4 1.4v15.4a1.4 1.4 0 0 1-1.4 1.4H6.4a1.4 1.4 0 0 0 0 2.8h12.2v-1.2"),
                    .rect(4, 4, 2.4, 17.6, 1.2), .cutStroke("M9 7.2h7.2", 1.8)]
        case .tape:
            return [.circle(10.4, 11, 8), .cutCircle(10.4, 11, 2.5), .rect(10.4, 15.8, 11.4, 3.2, 1.2)]
        case .calculator:
            return [.rect(4.4, 2, 15.2, 20, 3.2), .cutRect(7.2, 5, 9.6, 4, 1.2), .cutCircle(8.6, 13.2, 1.3), .cutCircle(12, 13.2, 1.3),
                    .cutCircle(15.4, 13.2, 1.3), .cutCircle(8.6, 17.6, 1.3), .cutCircle(12, 17.6, 1.3), .cutCircle(15.4, 17.6, 1.3)]
        }
    }
}

/// A profile glyph at `size`, in one colour, its cuts in `behind`.
struct PrfGlyphView: View {
    let glyph: PrfGlyph
    var size: CGFloat = 22
    var color: Color = BruutColor.grey1
    var behind: Color = BruutColor.page

    var body: some View {
        let parts = glyph.parts
        let color = color
        let behind = behind
        Canvas { c, box in
            let k = box.width / 24
            let t = CGAffineTransform(scaleX: k, y: k)
            for part in parts {
                switch part {
                case .fill(let d):
                    c.fill(SVGPath.parse(d).applying(t), with: .color(color))
                case .cutFill(let d):
                    c.fill(SVGPath.parse(d).applying(t), with: .color(behind))
                case .stroke(let d, let w):
                    c.stroke(SVGPath.parse(d).applying(t), with: .color(color),
                             style: StrokeStyle(lineWidth: w * k, lineCap: .round, lineJoin: .round))
                case .cutStroke(let d, let w):
                    c.stroke(SVGPath.parse(d).applying(t), with: .color(behind),
                             style: StrokeStyle(lineWidth: w * k, lineCap: .round, lineJoin: .round))
                case .circle(let x, let y, let r):
                    c.fill(Path(ellipseIn: CGRect(x: (x - r) * k, y: (y - r) * k, width: 2 * r * k, height: 2 * r * k)),
                           with: .color(color))
                case .cutCircle(let x, let y, let r):
                    c.fill(Path(ellipseIn: CGRect(x: (x - r) * k, y: (y - r) * k, width: 2 * r * k, height: 2 * r * k)),
                           with: .color(behind))
                case .rect(let x, let y, let w, let h, let r):
                    c.fill(Path(roundedRect: CGRect(x: x * k, y: y * k, width: w * k, height: h * k), cornerRadius: r * k),
                           with: .color(color))
                case .cutRect(let x, let y, let w, let h, let r):
                    c.fill(Path(roundedRect: CGRect(x: x * k, y: y * k, width: w * k, height: h * k), cornerRadius: r * k),
                           with: .color(behind))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
