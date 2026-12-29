import SwiftUI

/// Local until Save. An empty edited field must stay empty, even across
/// focus changes. A reps-only edit must retain the exact original pounds.
struct LoggedSetCorrection: Identifiable {
    typealias Field = WorkoutSession.Field
    let lift: Lift
    let row: SetEntry
    let index: Int
    var field: Field
    var unit: WeightUnit = Units.current
    var inputs: [Field: String] = [:]

    var id: UUID { row.id }

    func value(_ f: Field) -> String {
        if let text = inputs[f] { return text }
        switch f {
        case .weight: return Units.number(row.weight, unit)
        case .reps: return String(row.reps)
        case .repsRight: return String(row.repsRight ?? row.reps)
        }
    }

    var weight: Int? {
        guard let text = inputs[.weight] else { return row.weight }
        guard let typed = Units.typed(text, unit) else { return nil }
        // Distinct stored pounds can share one rounded kilogram label.
        // Re-entering that label is a no-op, including on a reps correction.
        return typed == Units.value(row.weight, unit) ? row.weight : Units.pounds(typed, unit)
    }

    var entered: EnteredLoad? {
        guard let text = inputs[.weight] else { return row.enteredLoad }
        return EnteredLoad(text, unit: unit)
    }

    var reps: Int? { Int(value(.reps)) }
    var right: Int? { lift.unilateral ? Int(value(.repsRight)) : nil }

    var valid: Bool {
        guard let weight, weight >= 0, let reps, (1...9999).contains(reps),
              !lift.unilateral || (1...9999).contains(right ?? 0) else { return false }
        return !lift.equipment.hasWeight || weight > 0 || lift.equipment == .weighted || weight == row.weight
    }

    mutating func type(_ key: String) {
        if key == "⌫" {
            inputs[field] = String(value(field).dropLast())
            return
        }
        let token = inputs[field] ?? ""
        guard Units.accepts(key, after: token, field == .weight ? unit : .lb) else { return }
        inputs[field] = token.isEmpty && key == "." ? "0." : (token == "0" && key != "." ? "" : token) + key
    }

    func stepped(up: Bool) -> String? {
        if field == .weight {
            guard let weight, unit == Units.current else { return nil }
            let next = WorkoutSession.nudged(weight, up: up, lift)
            guard next != weight else { return nil }
            return Units.number(next, unit)
        }
        guard let count = Int(value(field)) else { return nil }
        let next = count + (up ? 1 : -1)
        return (1...9999).contains(next) ? String(next) : nil
    }
}

struct LoggedSetEditor: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Units.key) private var preference = Units.current.rawValue
    @State private var draft: LoggedSetCorrection
    @State private var checking = false
    @State private var error: String?

    init(edit: LoggedSetCorrection) { _draft = State(initialValue: edit) }

    var body: some View {
        VStack(spacing: 0) {
            if let end = session.restEndsAt {
                LgrRestLine(end: end, total: session.restTotal, hint: "Cancels this correction") { dismiss() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Edit set \(draft.index + 1) · \(HomeLiftName.shown(draft.lift.name))")
                        .font(.headline).accessibilityAddTraits(.isHeader)
                    if let error { Text(error).font(.callout).foregroundStyle(BruutColor.grey1) }
                    SetPad(lead: LoggerStyle.last(draft.row, draft.lift), fields: fields, pick: { key in
                        if let field = WorkoutSession.Field(padID: key) { draft.field = field }
                    }, decimal: draft.field == .weight && draft.unit == .kg,
                           steps: (step(false), step(true)),
                           next: ("Save", nil), nextID: "saveSetCorrection", hideID: "cancelSetCorrection",
                           secondary: "Cancel", canProceed: draft.valid && preference == draft.unit.rawValue,
                           small: true, tap: tap) { EmptyView() }
                }
                .padding(LgrLook.gutter)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(BruutColor.text)
        .background(BruutColor.surface.ignoresSafeArea())
        .onChange(of: preference) { _, _ in dismiss() }
        .alert("Check the weight and unit", isPresented: $checking) {
            Button("Use \(draft.value(.weight)) \(draft.unit.symbol)") { save(confirmed: true) }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("This set was logged at \(Units.text(draft.row.weight, draft.unit)).")
        }
    }

    private var fields: [PadField] {
        let lift = draft.lift
        func input(_ key: String, _ field: WorkoutSession.Field, _ label: String, _ name: String) -> PadField {
            let text = draft.value(field)
            let spoken = text.isEmpty ? "\(name), empty" : "\(text) \(name)"
            return PadField(id: key, label: label, value: text.isEmpty ? " " : text,
                            active: draft.field == field, spoken: spoken, identifier: "correction-\(key)")
        }
        var result: [PadField] = []
        if lift.equipment.hasWeight {
            result.append(input("weight", .weight, lift.weightHeader, draft.unit.spoken))
        }
        if lift.unilateral {
            result.append(input("reps", .reps, "LEFT", "reps left"))
            result.append(input("repsRight", .repsRight, "RIGHT", "reps right"))
        } else {
            result.append(input("reps", .reps, lift.isTimedHold ? "SEC" : "REPS",
                                lift.isTimedHold ? "seconds" : "reps"))
        }
        return result
    }

    private func step(_ up: Bool) -> String {
        guard let next = draft.stepped(up: up), let after = Double(next),
              let before = Double(draft.value(draft.field)) else { return "0" }
        return (up ? "+" : "−") + Units.trim(abs(after - before))
    }

    private func tap(_ key: String) {
        switch key {
        case "hide": dismiss()
        case "next": save(confirmed: false)
        case "up", "down":
            if let next = draft.stepped(up: key == "up") { draft.inputs[draft.field] = next }
        default: draft.type(key)
        }
    }

    private func save(confirmed: Bool) {
        guard draft.valid, draft.unit == Units.current, let weight = draft.weight, let reps = draft.reps else { return }
        if !confirmed, weight != draft.row.weight,
           WorkoutSession.needsLoadCheck(weight, reference: draft.row.weight, unit: draft.unit, entered: draft.entered) {
            checking = true
            return
        }
        guard session.correctLoggedSet(lift: draft.lift.id, original: draft.row, weight: weight, reps: reps,
                                       right: draft.right, entered: draft.entered, confirmed: confirmed) else {
            error = "This set has changed. Cancel and reopen it to check the latest numbers."
            return
        }
        if session.draftSaveFailed, let latest = session.sets[draft.lift.id]?.first(where: { $0.id == draft.id }) {
            draft = LoggedSetCorrection(lift: draft.lift, row: latest, index: draft.index, field: draft.field)
            error = "The change is on screen. Tap Save again to retry saving this workout."
            return
        }
        Feel.entered()
        dismiss()
    }
}
