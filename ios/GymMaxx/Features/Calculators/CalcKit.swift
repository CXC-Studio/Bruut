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
    /// The result in a few words, for the bar once the card has scrolled
    /// off: every choice further down still shows what it does.
    var result: String? = nil
    /// The fields in the order Next goes through them.
    let fields: [CalcField]
    @Binding var input: CalcInput
    @Binding var editing: CalcField?
    @Binding var m: BruutMetrics
    @ViewBuilder var content: Content
    @State private var numbers = BodyNumbers.shared
    @Environment(\.navRoom) private var navRoom
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// At the large text sizes the bar has room for the name only.
    private var barTitle: String { type > .xLarge ? kind.title : result ?? kind.title }

    var body: some View {
        ScrollViewReader { proxy in
            PrgPage(title: barTitle, identifier: "calcPage-\(kind.rawValue)") {
                PrgTitleBlock(label: "", title: kind.title, m: m)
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
                    // One pad for every field: Next changes what is in it,
                    // so it slides only as it opens and closes.
                    CalcPad(field: field, fields: fields, input: $input, editing: $editing, m: m)
                        .environment(\.navRoom, navRoom)
                        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: .bottom))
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
    /// The start of the number drawn grey: a range's low end, when it's the
    /// top that counts.
    var quiet: String? = nil
    /// The card's foot, when rows end it.
    var bottom: CGFloat? = nil
    let m: BruutMetrics
    @ViewBuilder var below: Below
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size: CGFloat = m.small ? 32 : 38
        PrgCard(m: m, bottom: bottom) {
            PrgCardLabel(label: label, note: note)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    number(-0.04 * size)
                        .font(BruutFont.wide(size, type))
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
                .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: value)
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

    /// The number, set tight with its last digit whole.
    private func number(_ tracking: CGFloat) -> Text {
        guard let value else { return Text(verbatim: "–").foregroundStyle(BruutColor.grey2) }
        guard let quiet, value.hasPrefix(quiet) else { return Text.tight(value, tracking).foregroundStyle(BruutColor.text) }
        let low = Text(verbatim: quiet).tracking(tracking).foregroundStyle(BruutColor.grey2)
        let top = Text.tight(String(value.dropFirst(quiet.count)), tracking).foregroundStyle(BruutColor.text)
        return Text("\(low)\(top)")
    }
}

extension CalcResult where Below == EmptyView {
    init(label: String = "Rough estimate", note: String? = nil, value: String?, unit: String = "", caption: String,
         identifier: String = "calcResult", spoken: String? = nil, quiet: String? = nil, m: BruutMetrics) {
        self.init(label: label, note: note, value: value, unit: unit, caption: caption, identifier: identifier,
                  spoken: spoken, quiet: quiet, m: m) { EmptyView() }
    }
}

/// Numbers side by side under a result, each centred in an equal share:
/// protein, fat, carbs. A row each at the accessibility sizes.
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                        .accessibilityLabel(spoken(part))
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
                        .accessibilityLabel(spoken(parts[i]))
                    }
                }
                .padding(.top, 12)
            }
        }
        .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: parts.map(\.value))
        .padding(.top, 12)
    }

    /// "Protein, 125 to 175 g".
    private func spoken(_ part: Part) -> String {
        "\(part.label), \(part.value.replacingOccurrences(of: "–", with: " to ")) \(part.unit)"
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
                // 36 pt circles in 44 pt targets: 4 out, so the outer one
                // ends on the page's text edge.
                stepKey(up: false)
                    .padding(.leading, large ? -4 : 0)
                valueKey
                stepKey(up: true)
                    .padding(.trailing, large ? 0 : -4)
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
            Feel.selection()
            input.move(field, up: up)
        }
        .buttonRepeatBehavior(.enabled)
        .accessibilityIdentifier("\(up ? "more" : "less")-\(field.rawValue)")
    }

    private var valueKey: some View {
        let on = editing == field
        let shown = input.text(field)
        return Button {
            Feel.selection()
            withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { editing = field }
        } label: {
            // A percent sign is part of the number, at its size.
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(shown.map { MsrWords.figure($0, input.unit(field)) } ?? "Add")
                    .font(shown == nil ? BruutFont.text(15, .semibold, type) : BruutFont.wide(16, type))
                    .tracking(shown == nil ? 0 : -0.5)
                    .foregroundStyle(BruutColor.text)
                    .contentTransition(.numericText())
                    .animation(BruutSpring.pick(BruutSpring.rollFast, reduceMotion: reduceMotion), value: shown)
                if shown != nil, let unit = MsrWords.unitApart(input.unit(field)), !unit.isEmpty {
                    Text(unit)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            BruutEyebrow(text: label)
            MiniTrack(options: options.map { $0.0 }, selected: selected, title: { words($0) },
                      identifier: identifier, label: label) { pick in
                withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { selected = pick }
            }
        }
        .padding(.top, 16)
    }

    private func words(_ option: Option) -> String {
        options.first { $0.0 == option }?.1 ?? ""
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
    /// The field's number as the pad came to it, to put back.
    @State private var opened: Double?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(field: CalcField, fields: [CalcField], input: Binding<CalcInput>, editing: Binding<CalcField?>, m: BruutMetrics) {
        self.field = field
        self.fields = fields
        _input = input
        _editing = editing
        self.m = m
        let start = input.wrappedValue.values[field]
        _opened = State(initialValue: start)
        _draft = State(initialValue: CalcDraft(start, field: field, units: input.wrappedValue.units))
    }

    private var range: ClosedRange<Double> { input.range(field) }

    private var valid: Bool { draft.value.map { range.contains($0) } ?? false }

    private var next: CalcField? {
        guard let i = fields.firstIndex(of: field), i + 1 < fields.count else { return nil }
        return fields[i + 1]
    }

    /// Build 29: the set pad. The field being typed and the next one sit on
    /// top; the line under them warns when the number is out of range.
    var body: some View {
        SetPad(fields: padFields, pick: { id in
                   if let to = fields.first(where: { $0.rawValue == id }), to != field { leave(to: to) }
               },
               decimal: draft.decimals > 0, steps: (down: "−\(stepText)", up: "+\(stepText)"),
               stepsSpoken: (down: "\(stepText) less", up: "\(stepText) more"),
               next: (title: next == nil ? "Done" : "Next", detail: next?.title),
               nextID: next == nil ? "calcPadDone" : "calcPadNext",
               hideID: next == nil ? "calcPadHide" : "calcPadDone",
               small: m.small, tap: { press($0) }) {
            if bad {
                Text(rangeText)
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.redText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("calcPadRange")
            }
        }
        .padding(.horizontal, m.gutter)
        .padding(.top, m.small ? 8 : 10)
        .clearsNav(else: 12)
        .background {
            BruutColor.surface
                .overlay(alignment: .top) { BruutColor.hair.frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calcPad")
        // The pad stays up from field to field; what is in it doesn't.
        .onChange(of: field) { _, now in load(now) }
    }

    /// Starts on a field with its own number, as a pad just opened would.
    private func load(_ field: CalcField) {
        let start = input.values[field]
        opened = start
        draft = CalcDraft(start, field: field, units: input.units)
    }

    private var padFields: [PadField] {
        var list = [PadField(id: field.rawValue, label: label(field), value: draft.display, active: true,
                             spoken: "\(field.title), \(draft.display) \(input.unit(field))", identifier: "calcPadValue")]
        if let next {
            list.append(PadField(id: next.rawValue, label: label(next),
                                 value: input.values[next].map { input.text($0, next) } ?? "–"))
        }
        return list
    }

    /// "WEIGHT · LB", "AGE IN YEARS".
    private func label(_ f: CalcField) -> String {
        let unit = input.unit(f)
        return (unit.isEmpty ? f.title : "\(f.title) · \(unit)").uppercased()
    }

    /// A step: one of the field's unit; a lift's load by the smallest
    /// plate pair.
    private var step: Double {
        field == .load ? (input.unit(.load) == "kg" ? 2.5 : 5) : 1
    }

    private var stepText: String { Units.trim(step) }

    /// Out of range, once there is enough typed to tell.
    private var bad: Bool {
        guard !draft.fresh, !draft.text.isEmpty else { return false }
        guard let v = draft.value else { return true }
        return v > range.upperBound || (v < range.lowerBound && draft.text.count >= input.text(range.lowerBound, field).count)
    }

    /// "78–551 lb".
    private var rangeText: String {
        MsrWords.amount("\(input.text(range.lowerBound, field))–\(input.text(range.upperBound, field))", input.unit(field))
            .trimmingCharacters(in: .whitespaces)
    }

    private func press(_ key: String) {
        switch key {
        case "next": leave(to: next); return
        case "hide": leave(to: nil); return
        case "down", "up":
            draft.step(key == "up" ? step : -step)
            Feel.selection()
            if valid { input.values[field] = draft.value }
            return
        default: break
        }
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
            Feel.selection()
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
        // One size on every tile, the one a range fits at.
        let size: CGFloat = m.tileNumber - 5
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                PrgGlyphView(glyph: kind.glyph, size: HomeType.size(16, type), color: BruutColor.grey1)
                BruutEyebrow(text: kind.short)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                BruutEndChevron(size: 9)
            }
            .frame(minHeight: 16)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text.tight(fact.value ?? "–", -0.03 * size)
                    .font(BruutFont.wide(size, type))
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
        // As tall as its neighbour in the row.
        .frame(maxWidth: .infinity, minHeight: m.smallTile, maxHeight: .infinity, alignment: .topLeading)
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
