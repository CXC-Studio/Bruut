import SwiftUI

/// The set pad (build 29, keypad C): one pad for every number typed in the
/// app: the logger, Calculators, Body weight and Measurements.
///
/// - The top row shows every field of what is being typed, large ("LB 230",
///   "REPS 6"), the one being typed with a white ring and a caret. A field
///   is a button: tap it to type into it.
/// - Under the fields, one line the caller owns: the plates of a bar, the
///   rack of a dumbbell, the effort chips, a range warning.
/// - Then a 4 × 4 grid with one map for every field: digits 1–9 in three
///   columns; down the right ⌫, −step, +step and Next; along the bottom
///   ".", 0, hide and Next. Next is white with ink words and says where it
///   goes under its name ("Reps"). In the logger it logs the set from its
///   last field, and says so: "Log" over "Set 2".
///
/// Keys are 56 pt tall (50 on the SE). While a pad is on screen the
/// floating nav steps aside (`PadPresence`).
struct SetPad<Line: View>: View {
    typealias Field = PadField

    /// The column before the fields: "SET" over "3". Nil: no column.
    var lead: (label: String, value: String)? = nil
    let fields: [Field]
    /// A field was tapped.
    var pick: (String) -> Void = { _ in }
    /// The "." key; nil leaves its place blank (pounds, reps, whole numbers).
    var decimal = false
    /// The step keys' faces ("−5", "+5"); nil leaves them blank.
    var steps: (down: String, up: String)? = nil
    var stepsSpoken: (down: String, up: String)? = nil
    /// Next's name and the line under it ("Next / Reps", "Log / Set 2").
    let next: (title: String, detail: String?)
    var nextID = "key-next"
    /// The hide key's identifier; nil draws no hide key.
    var hideID: String? = "key-hide"
    var secondary: String?
    var canProceed: Bool
    var small = false
    /// "0"…"9", ".", "⌫", "down", "up", "hide" or "next".
    let tap: (String) -> Void
    let line: () -> Line

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The white ring slides from one field to the next.
    @Namespace private var fieldSpace

    init(lead: (label: String, value: String)? = nil, fields: [Field], pick: @escaping (String) -> Void = { _ in },
         decimal: Bool = false, steps: (down: String, up: String)? = nil,
         stepsSpoken: (down: String, up: String)? = nil,
         next: (title: String, detail: String?), nextID: String = "key-next", hideID: String? = "key-hide",
         secondary: String? = nil, canProceed: Bool = true,
         small: Bool = false, tap: @escaping (String) -> Void, @ViewBuilder line: @escaping () -> Line) {
        self.lead = lead
        self.fields = fields
        self.pick = pick
        self.decimal = decimal
        self.steps = steps
        self.stepsSpoken = stepsSpoken
        self.next = next
        self.nextID = nextID
        self.hideID = hideID
        self.secondary = secondary
        self.canProceed = canProceed
        self.small = small
        self.tap = tap
        self.line = line
    }

    /// Key and row sizes (notes §2 layout): 17 Pro, then SE.
    private var keyHeight: CGFloat { small ? 50 : 56 }
    private var gap: CGFloat { small ? 6 : 8 }
    private var fieldHeight: CGFloat { small ? 54 : 62 }

    var body: some View {
        VStack(spacing: small ? 6 : 8) {
            if stackLead, let lead {
                Text("Last  \(lead.value)")
                    .font(BruutFont.text(14, .semibold, type)).monospacedDigit()
                    .foregroundStyle(BruutColor.grey1).frame(maxWidth: .infinity, alignment: .leading)
            }
            fieldRow
            line()
            grid
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear { PadPresence.shared.shown() }
        .onDisappear { PadPresence.shared.hidden() }
    }

    // MARK: Fields

    private var stackLead: Bool { lead?.label == "LAST" && (small || type >= .xxLarge || fields.count > 2) }

    private var fieldRow: some View {
        HStack(spacing: 8) {
            if let lead, !stackLead {
                VStack(alignment: .center, spacing: 2) {
                    Text(lead.label)
                        .font(BruutFont.text(11, .semibold, wordType)).tracking(BruutFont.capsTracking)
                        .foregroundStyle(BruutColor.grey2)
                    Text(lead.value)
                        .font(BruutFont.wide(lead.label == "LAST" ? 14 : 20, type)).monospacedDigit()
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(width: lead.label == "LAST" ? 80 : 44, alignment: .center)
                .accessibilityElement(children: .combine)
            }
            ForEach(fields) { field in
                fieldButton(field)
            }
        }
        // At least `fieldHeight` tall (each field's own frame), and taller
        // when large text needs it.
        .fixedSize(horizontal: false, vertical: true)
        // Only a move to another field: digits land the moment they're typed.
        .animation(Motion.animation(Motion.press, reduceMotion: reduceMotion), value: fields.first { $0.active }?.id)
    }

    /// The small words (a field's caps, the line under Next) stop growing
    /// before the numbers do: at the largest sizes they'd push them out.
    private var wordType: DynamicTypeSize { min(type, .xLarge) }

    private func fieldButton(_ field: Field) -> some View {
        Button { pick(field.id) } label: {
            VStack(alignment: .center, spacing: 1) {
                Text(field.label)
                    .font(BruutFont.text(11, .semibold, wordType)).tracking(BruutFont.capsTracking)
                    // grey2 is too dim on the active field's lighter fill.
                    .foregroundStyle(field.active ? BruutColor.grey1 : BruutColor.grey2)
                    .lineLimit(1)
                Text.tight(field.value, -0.8)
                    .font(BruutFont.wide(small ? 22 : 26, type))
                    .monospacedDigit()
                    .foregroundStyle(field.active && !field.placeholder ? BruutColor.text : BruutColor.grey2)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .overlay(alignment: .trailing) {
                        if field.active {
                            Capsule().fill(BruutColor.text)
                                .frame(width: 2.5, height: small ? 22 : 26)
                                .offset(x: 4.5).accessibilityHidden(true)
                        }
                    }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: fieldHeight, alignment: .center)
            .background(field.active ? BruutColor.key : BruutColor.raised,
                        in: .rect(cornerRadius: 14, style: .continuous))
            .overlay {
                if field.active {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(BruutColor.text, lineWidth: 2)
                        // Under Reduce Motion each field has its own ring,
                        // so it fades instead of sliding.
                        .matchedGeometryEffect(id: reduceMotion ? "ring-\(field.id)" : "ring", in: fieldSpace)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel(field.spoken ?? "\(field.label.capitalized) \(field.value)")
        .accessibilityAddTraits(field.active ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(field.identifier ?? "padField-\(field.id)")
    }

    // MARK: Keys

    private var grid: some View {
        Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            GridRow {
                digit("1"); digit("2"); digit("3")
                fn("⌫", glyph: "delete.left", spoken: "Delete")
            }
            GridRow {
                digit("4"); digit("5"); digit("6")
                if let steps { fn("down", text: steps.down, spoken: stepsSpoken?.down ?? steps.down) } else { blank }
            }
            GridRow {
                digit("7"); digit("8"); digit("9")
                if let steps { fn("up", text: steps.up, spoken: stepsSpoken?.up ?? steps.up) } else { blank }
            }
            GridRow {
                if decimal { digit(".", spoken: "Point") } else { blank }
                digit("0")
                if let hideID {
                    if let secondary {
                        fn("hide", text: secondary, spoken: secondary, id: hideID)
                    } else {
                        fn("hide", glyph: "keyboard.chevron.compact.down", spoken: "Hide number pad", id: hideID)
                    }
                    nextKey
                } else {
                    // Nothing to hide: the wide key takes both places.
                    nextKey.gridCellColumns(2)
                }
            }
        }
    }

    private var blank: some View {
        Color.clear.frame(maxWidth: .infinity).frame(height: keyHeight).accessibilityHidden(true)
    }

    private func digit(_ d: String, spoken: String? = nil) -> some View {
        Button { tap(d) } label: {
            Text(d)
                .font(BruutFont.wide(24, type)).monospacedDigit()
                .foregroundStyle(BruutColor.text)
                .frame(maxWidth: .infinity).frame(height: keyHeight)
                .background(BruutColor.key, in: .rect(cornerRadius: 16, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel(spoken ?? d)
        .accessibilityIdentifier("key-\(d)")
    }

    /// A step rolls the number to its new value; every other key acts at once.
    private func press(_ id: String) {
        if id == "down" || id == "up" {
            Motion.perform(Motion.rollFast, reduceMotion: reduceMotion) { tap(id) }
        } else {
            tap(id)
        }
    }

    private func fn(_ id: String, text: String? = nil, glyph: String? = nil, spoken: String, id custom: String? = nil) -> some View {
        Button { press(id) } label: {
            Group {
                if let glyph {
                    Image(systemName: glyph).font(BruutFont.text(17, .semibold, type))
                } else {
                    Text(text ?? id).font(BruutFont.text(17, .semibold, type)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(BruutColor.text)
            .frame(maxWidth: .infinity).frame(height: keyHeight)
            .background(BruutColor.raised, in: .rect(cornerRadius: 16, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel(spoken)
        .disabled(((id == "up" || id == "down") && text == "0") || (id == "hide" && secondary == "Save" && !canProceed))
        .opacity((id == "up" || id == "down") && text == "0" ? 0.4 : 1)
        .accessibilityIdentifier(custom ?? "key-\(id == "down" ? "−5" : id == "up" ? "+5" : id)")
    }

    private var nextKey: some View {
        Button { tap("next") } label: {
            VStack(spacing: 0) {
                Text(next.title)
                    .font(BruutFont.text(17, .bold, type))
                    .foregroundStyle(BruutColor.ink)
                if let detail = next.detail {
                    Text(detail)
                        .font(BruutFont.text(11, .semibold, wordType))
                        .foregroundStyle(BruutColor.grey3)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity).frame(height: keyHeight)
            .background(BruutColor.text, in: .rect(cornerRadius: 16, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel(next.detail.map { "\(next.title), \($0)" } ?? next.title)
        .disabled(!canProceed)
        .opacity(canProceed ? 1 : 0.45)
        .accessibilityIdentifier(nextID)
    }
}

extension SetPad where Line == EmptyView {
    init(lead: (label: String, value: String)? = nil, fields: [Field], pick: @escaping (String) -> Void = { _ in },
         decimal: Bool = false, steps: (down: String, up: String)? = nil,
         stepsSpoken: (down: String, up: String)? = nil,
         next: (title: String, detail: String?), nextID: String = "key-next", hideID: String? = "key-hide",
         small: Bool = false, tap: @escaping (String) -> Void) {
        self.init(lead: lead, fields: fields, pick: pick, decimal: decimal, steps: steps, stepsSpoken: stepsSpoken,
                  next: next, nextID: nextID, hideID: hideID, small: small, tap: tap) { EmptyView() }
    }
}

/// One field on the set pad's top row.
struct PadField: Identifiable, Equatable {
    let id: String
    /// Caps over the value: "LB", "KG", "LB EACH", "REPS", "TIME".
    let label: String
    let value: String
    var active = false
    /// The value is only a hint (last time's number) until something is
    /// typed: it stays grey, even in the field being typed in.
    var placeholder = false
    /// What VoiceOver reads for the field.
    var spoken: String? = nil
    /// The field's identifier, for UI tests.
    var identifier: String? = nil
}

extension WorkoutSession.Field {
    /// The pad's field ids: "weight", "reps", "repsRight".
    init?(padID: String) {
        switch padID {
        case "weight": self = .weight
        case "reps": self = .reps
        case "repsRight": self = .repsRight
        default: return nil
        }
    }
}

extension WorkoutSession {
    /// What a press of the pad's wide key did.
    enum PadStep: Equatable {
        /// On to the row's next field.
        case moved
        /// The row is in: the pad goes away.
        case logged
        /// Nothing left to type here (the row was already in).
        case closed
        /// Not logged, and the pad stays: the weight needs a check first, or
        /// this is the second tap of a double tap.
        case waiting
    }

    /// The pad's wide key: weight, reps (then right reps on a one-side
    /// lift), then the row is logged exactly as its own tick would log it. A
    /// working set starts its rest and hands over to the next set, or to the
    /// superset partner; a warm-up and a drop set are only ticked.
    func padAdvance() -> PadStep {
        if let warm = warmupFocus {
            guard focusedWarmup?.done == false else { return .closed }
            if warm.field == .weight {
                Feel.entered()
                focusWarmup(warm.index, .reps, lift: warm.lift)
                return .moved
            }
            toggleWarmup(warm.index, lift: warm.lift)
            guard focusedWarmup?.done == true else { return .waiting }
            endWarmupEdit()
            return .logged
        }
        if let drop = dropFocus {
            guard focusedDrop?.done == false else { return .closed }
            let oneSide = lifts.first { $0.id == drop.lift }?.unilateral == true
            if let after = SetPadRules.next(after: drop.field, oneSide: oneSide, hasWeight: true) {
                Feel.entered()
                focusDrop(drop.id, after, lift: drop.lift)
                return .moved
            }
            toggleDrop(drop.id, lift: drop.lift)
            guard drops[drop.lift]?.first(where: { $0.id == drop.id })?.done == true else { return .waiting }
            endDropEdit()
            return .logged
        }
        let id = lift.id, n = activeSet
        guard currentSets[safe: n]?.done == false else { return .closed }
        if let after = SetPadRules.next(after: field, oneSide: lift.unilateral, hasWeight: lift.equipment.hasWeight) {
            Feel.entered()
            focus(n, after)
            return .moved
        }
        guard !logLocked else { return .waiting }
        _ = log(n)
        return sets[id]?[safe: n]?.done == true ? .logged : .waiting
    }
}

/// Pure rules the pad follows, kept apart so they can be tested.
enum SetPadRules {
    /// The "." key shows only for a weight typed in kilograms: pounds are
    /// stored whole, and reps are whole.
    static func decimal(weight: Bool, unit: WeightUnit) -> Bool { weight && unit == .kg }

    /// Where Next goes from a field: weight, then reps (then right reps on
    /// a one-side lift). Nil on the last one: there the key logs the set.
    static func next(after field: WorkoutSession.Field, oneSide: Bool, hasWeight: Bool) -> WorkoutSession.Field? {
        switch field {
        case .weight: .reps
        case .reps: oneSide ? .repsRight : nil
        case .repsRight: nil
        }
    }

    struct Spot: Equatable {
        let lift: Int
        let set: Int
    }

    /// The open set after a set's last field, where Next went before the key
    /// logged the set (build 30). `done` holds each lift's
    /// rows, ticked or not (empty for a lift that can't be logged now).
    /// - In a superset, A1's set n goes to A2's set n, and A2's set n to
    ///   A1's set n + 1, while those are open.
    /// - Else the lift's next open set below this one,
    /// - else the first open set of the lifts after it, then before it.
    /// Nil when nothing else is open.
    static func nextSpot(done: [[Bool]], from: Spot, partner: (index: Int, isFirst: Bool)?) -> Spot? {
        func open(_ l: Int, _ n: Int) -> Bool { done.indices.contains(l) && done[l].indices.contains(n) && !done[l][n] }
        if let partner {
            let n = partner.isFirst ? from.set : from.set + 1
            if open(partner.index, n) { return Spot(lift: partner.index, set: n) }
        }
        if done.indices.contains(from.lift),
           let n = done[from.lift].indices.first(where: { $0 > from.set && !done[from.lift][$0] }) {
            return Spot(lift: from.lift, set: n)
        }
        if let partner, let n = done[safe: partner.index]?.firstIndex(of: false) {
            return Spot(lift: partner.index, set: n)
        }
        let order = Array(done.indices.dropFirst(from.lift + 1)) + Array(done.indices.prefix(from.lift))
        for l in order {
            if let n = done[l].firstIndex(of: false) { return Spot(lift: l, set: n) }
        }
        return nil
    }

    /// The smallest step a barbell can move by: a pair of the smallest
    /// plates owned (2 × 2.5 lb = 5 lb, 2 × 1.25 kg = 2.5 kg).
    static func barStep(smallestPlate: Double) -> Double { smallestPlate * 2 }

    /// The step a body weight moves by.
    static let bodyWeightStep = 0.2
}
