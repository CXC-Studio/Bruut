import SwiftUI

// The pieces every calculator is built from: the page with its result
// first and the number pad docked at its foot, the result card, a row per
// input, and the tile that shows a result on Health and the hub.

// MARK: - The calculators

nonisolated enum CalcKind: String, CaseIterable, Hashable, Sendable {
    case maintenance, protein, macros, bmi, bodyFat, ffmi, max, score

    var title: String {
        switch self {
        case .maintenance: "Maintenance"
        case .protein: "Protein"
        case .macros: "Macros"
        case .bmi: "BMI"
        case .bodyFat: "Body fat"
        case .ffmi: "FFMI"
        case .max: "One-rep max"
        case .score: "Strength score"
        }
    }

    /// The tile's caps label, short enough for half a small screen.
    var short: String { self == .score ? "Strength" : title }

    /// The four on Health, the ones used most.
    static let onHealth: [CalcKind] = [.maintenance, .protein, .macros, .max]
}

extension CalcKind {
    var glyph: PrgGlyph {
        switch self {
        case .maintenance: .flame
        case .protein: .egg
        case .macros: .pie
        case .bmi: .scale
        case .bodyFat: .percent
        case .ffmi: .muscle
        case .max: .bar
        case .score: .podium
        }
    }
}

// MARK: - The page

/// A calculator: a pushed page with the result at the top and the inputs
/// under it. Tapping a value docks the number pad at the foot and brings
/// the result back into view, so it moves as you type.
struct CalcPage<Content: View>: View {
    let kind: CalcKind
    /// The fields in the order Next goes through them.
    let fields: [CalcField]
    @Binding var input: CalcInput
    @Binding var editing: CalcField?
    @Binding var m: BruutMetrics
    @ViewBuilder var content: Content
    @State private var numbers = BodyNumbers.shared
    @Environment(\.navRoom) private var navRoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            PrgPage(title: kind.title, identifier: "calcPage-\(kind.rawValue)") {
                PrgTitleBlock(label: "Calculator", title: kind.title, m: m)
                    .id("calcTop")
                    .padding(.horizontal, m.gutter)
                VStack(alignment: .leading, spacing: 0) { content }
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.small ? 12 : 16)
            }
            // The docked pad leaves the nav's room itself.
            .environment(\.navRoom, editing == nil ? navRoom : 0)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let field = editing {
                    CalcPad(field: field, fields: fields, input: $input, editing: $editing, m: m)
                        .id(field)
                        .environment(\.navRoom, navRoom)
                        .transition(.move(edge: .bottom))
                }
            }
            .onChange(of: editing) { old, now in
                guard old == nil, now != nil else { return }
                withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
                    proxy.scrollTo("calcTop", anchor: .top)
                }
            }
        }
        .prgMetrics($m)
        .task {
            // Reads only, and only fills what is still empty on screen.
            await numbers.refresh()
            input.fill(from: .known())
        }
    }
}

// MARK: - The result

/// The result card: "Rough estimate", the number large, a quiet line, and
/// anything that goes under it.
struct CalcResult<Below: View>: View {
    var label = "Rough estimate"
    var note: String? = nil
    /// Nil shows a dash and what is still missing.
    let value: String?
    var unit = ""
    let caption: String
    var identifier = "calcResult"
    /// What VoiceOver reads for the number, when the text alone won't do.
    var spoken: String? = nil
    let m: BruutMetrics
    @ViewBuilder var below: Below
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let size: CGFloat = m.small ? 32 : 38
        PrgCard(m: m) {
            PrgCardLabel(label: label, note: note)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(value ?? "–")
                        .font(BruutFont.wide(size, type))
                        .tracking(-0.04 * size)
                        .foregroundStyle(value == nil ? BruutColor.grey2 : BruutColor.text)
                        .contentTransition(.numericText())
                        .minimumScaleFactor(0.5)
                    if value != nil, !unit.isEmpty {
                        Text(unit)
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.grey2)
                    }
                }
                .lineLimit(1)
                .frame(minHeight: m.small ? 40 : 46)
                PrgCaption(caption)
            }
            .padding(.top, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(value == nil ? caption : "\(label): \(spoken ?? "\(value ?? "") \(unit)")\(note.map { " " + $0 } ?? "")")
            .accessibilityValue(value == nil ? "" : caption)
            .accessibilityIdentifier(identifier)
            below
        }
    }
}

extension CalcResult where Below == EmptyView {
    init(label: String = "Rough estimate", note: String? = nil, value: String?, unit: String = "", caption: String,
         identifier: String = "calcResult", spoken: String? = nil, m: BruutMetrics) {
        self.init(label: label, note: note, value: value, unit: unit, caption: caption, identifier: identifier,
                  spoken: spoken, m: m) { EmptyView() }
    }
}

/// Numbers side by side under a result, each centred in an equal share:
/// Lose, Maintain, Gain. A row each at the accessibility sizes.
struct CalcSplit: View {
    struct Part: Identifiable {
        let label: String
        let value: String
        var unit = ""
        var strong = true
        var id: String { label }
    }

    let parts: [Part]
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: 0) {
            BruutColor.hair.frame(height: 1)
            if type.isAccessibilitySize {
                VStack(spacing: 8) {
                    ForEach(parts) { part in
                        HStack(alignment: .firstTextBaseline) {
                            label(part)
                            Spacer(minLength: 8)
                            number(part)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(part.label), \(part.value) \(part.unit)")
                    }
                }
                .padding(.top, 12)
            } else {
                HStack(spacing: 0) {
                    ForEach(parts.indices, id: \.self) { i in
                        if i > 0 { BruutColor.hair.frame(width: 1, height: 32) }
                        VStack(spacing: 2) {
                            number(parts[i])
                            label(parts[i])
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(parts[i].label), \(parts[i].value) \(parts[i].unit)")
                    }
                }
                .padding(.top, 12)
            }
        }
        .padding(.top, 12)
    }

    private func number(_ part: Part) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(part.value)
                .font(BruutFont.wide(m.small ? 15 : 17, type))
                .tracking(-0.5)
                .foregroundStyle(part.strong ? BruutColor.text : BruutColor.grey1)
                .contentTransition(.numericText())
            if !part.unit.isEmpty {
                Text(part.unit)
                    .font(BruutFont.text(11, .semibold, type))
                    .foregroundStyle(BruutColor.grey2)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func label(_ part: Part) -> some View {
        Text(part.label)
            .font(BruutFont.text(13, .medium, type))
            .foregroundStyle(BruutColor.grey2)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

// MARK: - Inputs

/// The inputs under their head, one row each.
struct CalcFields: View {
    let fields: [CalcField]
    @Binding var input: CalcInput
    @Binding var editing: CalcField?
    /// Fields the result works without.
    var optional: Set<CalcField> = []
    let m: BruutMetrics

    var body: some View {
        VStack(spacing: 0) {
            ForEach(fields, id: \.self) { field in
                CalcFieldRow(field: field, input: $input, editing: $editing, optional: optional.contains(field),
                             last: field == fields.last, m: m)
            }
        }
    }
}

/// One input: its name, − and + for a fine step, and the value between
/// them, which opens the number pad.
struct CalcFieldRow: View {
    let field: CalcField
    @Binding var input: CalcInput
    @Binding var editing: CalcField?
    var optional = false
    var last = false
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let large = type.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(field.title)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                if optional {
                    Text("Optional")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityHidden(true)
            if !large { Spacer(minLength: 4) }
            HStack(spacing: 0) {
                stepKey(up: false)
                valueKey
                stepKey(up: true)
            }
        }
        .padding(.vertical, large ? 8 : 0)
        .frame(maxWidth: .infinity, minHeight: m.prgRow2, alignment: .leading)
        .overlay(alignment: .bottom) {
            if !last { BruutColor.hair.frame(height: 1).allowsHitTesting(false) }
        }
    }

    private func stepKey(up: Bool) -> some View {
        PrgRoundKey(systemName: up ? "plus" : "minus", label: "\(up ? "More" : "Less"), \(field.title)",
                    disabled: !input.canStep(field, up: up)) {
            Feel.play(.tick)
            input.move(field, up: up)
        }
        .buttonRepeatBehavior(.enabled)
        .accessibilityIdentifier("\(up ? "more" : "less")-\(field.rawValue)")
    }

    private var valueKey: some View {
        let on = editing == field
        let shown = input.text(field)
        return Button {
            Feel.play(.tick)
            withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { editing = field }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(shown ?? "Add")
                    .font(shown == nil ? BruutFont.text(15, .semibold, type) : BruutFont.wide(16, type))
                    .tracking(shown == nil ? 0 : -0.5)
                    .foregroundStyle(BruutColor.text)
                    .contentTransition(.numericText())
                if shown != nil, !input.unit(field).isEmpty {
                    Text(input.unit(field))
                        .font(BruutFont.text(11, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .frame(width: type.isAccessibilitySize ? 140 : 92)
            .frame(minHeight: 36)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BruutColor.raised))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(on ? BruutColor.text : BruutColor.rim2, lineWidth: on ? 1.5 : 1)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityLabel(field.title)
        .accessibilityValue(input.spoken(field))
        .accessibilityHint("Opens the number pad")
        .accessibilityIdentifier(field.identifier)
    }
}

/// A switch with its caps label over it.
struct CalcChoice<Option: Hashable>: View {
    let label: String
    let options: [(Option, String)]
    @Binding var selected: Option
    let identifier: (Option) -> String
    let m: BruutMetrics

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            BruutEyebrow(text: label)
            PrgSegment(options: options, selected: $selected, identifier: identifier, label: label)
        }
        .padding(.top, 16)
    }
}

/// Male, Female or Skip (the middle of the two).
struct CalcSexChoice: View {
    @Binding var input: CalcInput
    let m: BruutMetrics

    var body: some View {
        CalcChoice(label: "Sex", options: CalcSex.allCases.map { ($0, $0.title) },
                   selected: Binding(get: { input.sex }, set: { input.sex = $0; input.sexPicked = true }),
                   identifier: { "calcSex-\($0.rawValue)" }, m: m)
    }
}

/// The five activity levels as training days, and the picked one in words.
struct CalcActivityChoice: View {
    @Binding var input: CalcInput
    let m: BruutMetrics

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CalcChoice(label: "Training days a week", options: TDEE.Activity.allCases.map { ($0, $0.days) },
                       selected: $input.activity, identifier: { "calcActivity-\($0.rawValue)" }, m: m)
            PrgCaption("\(input.activity.title) · \(input.activity.plain)")
                .padding(.top, 2)
                .accessibilityIdentifier("calcActivityWords")
        }
    }
}

/// "Remember my details": the only thing that saves age, height, sex and
/// training. Gone once what is on screen is what is saved.
struct CalcRemember: View {
    let input: CalcInput
    let m: BruutMetrics
    @State private var details = CalcDetails.shared

    var body: some View {
        let same = details.saved == input.details
        CalcKey(title: "Remember my details", doneTitle: "Details remembered", done: same, identifier: "calcRemember", m: m) {
            details.save(input.details)
        }
        .padding(.top, 24)
    }
}

/// A calculator's one key. Done, it goes quiet with a green tick.
struct CalcKey: View {
    let title: String
    let doneTitle: String
    let done: Bool
    let identifier: String
    let m: BruutMetrics
    let action: () -> Void

    var body: some View {
        Button {
            guard !done else { return }
            Feel.entered()
            action()
        } label: {
            HStack(spacing: 8) {
                if done { BruutGlyphView(glyph: .check, size: 14, color: BruutColor.green) }
                Text(done ? doneTitle : title)
            }
        }
        .buttonStyle(BruutKeyStyle(height: m.key, ink: done ? BruutColor.grey1 : BruutColor.text))
        .accessibilityIdentifier(identifier)
    }
}

/// One line naming the formula.
struct CalcHow: View {
    let text: String

    var body: some View {
        PrgNote(text: text)
            .padding(.top, 16)
            .accessibilityIdentifier("calcHow")
    }
}

// MARK: - The number pad

/// The docked pad: the field and its number, Next and Done, and the keys.
/// What is typed goes to the page as soon as it is in range; leaving it
/// unfinished puts the old number back.
struct CalcPad: View {
    let field: CalcField
    let fields: [CalcField]
    @Binding var input: CalcInput
    @Binding var editing: CalcField?
    let m: BruutMetrics
    @State private var draft: CalcDraft
    private let opened: Double?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(field: CalcField, fields: [CalcField], input: Binding<CalcInput>, editing: Binding<CalcField?>, m: BruutMetrics) {
        self.field = field
        self.fields = fields
        _input = input
        _editing = editing
        self.m = m
        let start = input.wrappedValue.values[field]
        opened = start
        _draft = State(initialValue: CalcDraft(start, field: field, units: input.wrappedValue.units))
    }

    private var range: ClosedRange<Double> { input.range(field) }

    private var valid: Bool { draft.value.map { range.contains($0) } ?? false }

    private var next: CalcField? {
        guard let i = fields.firstIndex(of: field), i + 1 < fields.count else { return nil }
        return fields[i + 1]
    }

    var body: some View {
        VStack(spacing: m.small ? 8 : 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    BruutEyebrow(text: bad ? rangeText : field.title, color: bad ? BruutColor.redText : BruutColor.grey2)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(draft.display)
                            .font(BruutFont.wide(m.small ? 22 : 26, type))
                            .tracking(-0.8)
                            .foregroundStyle(draft.fresh ? BruutColor.grey1 : BruutColor.text)
                        if !input.unit(field).isEmpty {
                            Text(input.unit(field))
                                .font(BruutFont.text(13, .semibold, type))
                                .foregroundStyle(BruutColor.grey2)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(field.title)
                .accessibilityValue("\(draft.display) \(input.unit(field))")
                .accessibilityIdentifier("calcPadValue")
                Spacer(minLength: 8)
                if let next {
                    Button("Next") { leave(to: next) }
                        .buttonStyle(BruutPillStyle())
                        .accessibilityIdentifier("calcPadNext")
                }
                Button("Done") { leave(to: nil) }
                    .buttonStyle(BruutPillStyle(ink: BruutColor.ink, fill: BruutColor.text, outline: nil))
                    .accessibilityIdentifier("calcPadDone")
            }
            .frame(minHeight: 44)
            NumberPad(keys: keys, columns: 3, height: m.small ? 42 : 48) { press($0) }
        }
        .padding(.horizontal, m.gutter)
        .padding(.top, m.small ? 10 : 12)
        .clearsNav(else: 12)
        .background {
            BruutColor.surface
                .overlay(alignment: .top) { BruutColor.rim.frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calcPad")
    }

    /// Out of range, once there is enough typed to tell.
    private var bad: Bool {
        guard !draft.fresh, !draft.text.isEmpty else { return false }
        guard let v = draft.value else { return true }
        return v > range.upperBound || (v < range.lowerBound && draft.text.count >= input.text(range.lowerBound, field).count)
    }

    /// "78–551 lb".
    private var rangeText: String {
        "\(input.text(range.lowerBound, field))–\(input.text(range.upperBound, field)) \(input.unit(field))"
            .trimmingCharacters(in: .whitespaces)
    }

    private var keys: [NumberPad.Key] {
        (1...9).map { NumberPad.Key(id: "\($0)") }
            + [NumberPad.Key(id: ".", label: ".", role: .fn, spoken: "Decimal point"),
               NumberPad.Key(id: "0"),
               NumberPad.Key(id: "⌫", role: .fn, symbol: "delete.left", spoken: "Delete")]
    }

    private func press(_ key: String) {
        guard draft.press(key) else { Feel.error(); return }
        if key == "⌫" { Feel.backspace() } else { Feel.key() }
        if valid { input.values[field] = draft.value }
        // Body fat can be cleared: the result works without it.
        if draft.text.isEmpty, field == .bodyFat { input.values[field] = nil }
    }

    private func leave(to next: CalcField?) {
        let cleared = draft.text.isEmpty && field == .bodyFat
        if !draft.fresh, !valid, !cleared {
            input.values[field] = opened
            Feel.error()
        } else {
            Feel.play(.tick)
        }
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { editing = next }
    }
}

// MARK: - Tiles

/// A calculator on Health and the hub: its icon and name, your number, and
/// the few words behind it.
struct CalcTile: View {
    let kind: CalcKind
    let fact: CalcFact
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let size: CGFloat = fact.long ? m.tileNumber - 5 : m.tileNumber
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                PrgGlyphView(glyph: kind.glyph, size: 16, color: BruutColor.grey1)
                BruutEyebrow(text: kind.short)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                BruutGlyphView(glyph: .chevron, size: 9, color: BruutColor.grey3)
            }
            .frame(minHeight: 16)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(fact.value ?? "–")
                    .font(BruutFont.wide(size, type))
                    .tracking(-0.03 * size)
                    .foregroundStyle(fact.value == nil ? BruutColor.grey2 : BruutColor.text)
                if fact.value != nil, !fact.unit.isEmpty {
                    Text(fact.unit)
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(minHeight: 28)
            .padding(.top, 6)
            PrgCaption(fact.caption)
                .padding(.top, 1)
        }
        .padding(.top, m.pad - 2)
        .padding(.horizontal, m.pad)
        .padding(.bottom, m.pad - 2)
        .frame(maxWidth: .infinity, minHeight: m.smallTile, alignment: .topLeading)
        .bruutSurface()
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.title)
        .accessibilityValue(fact.value == nil ? fact.caption : "\(fact.spoken ?? "\(fact.value ?? "") \(fact.unit)"), \(fact.caption)")
        .accessibilityAddTraits(.isButton)
    }
}

/// Tiles two to a row, one at the accessibility sizes.
struct CalcGrid: View {
    let kinds: [CalcKind]
    let facts: CalcFacts
    let m: BruutMetrics
    /// The tile's id, by calculator.
    var identifier: (CalcKind) -> String = { "calcTile-\($0.rawValue)" }
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: m.gap, alignment: .top), count: type.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: m.gap) {
            ForEach(kinds, id: \.self) { kind in
                NavigationLink { CalcRoutePage(kind: kind) } label: {
                    CalcTile(kind: kind, fact: facts[kind], m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier(identifier(kind))
            }
        }
    }
}
