import SwiftUI

/// Adds a custom amount, takes a custom amount off today, or edits or
/// deletes one drink: a big number with the system keypad (decimals for
/// ounces, whole numbers for millilitres), a step either side, the time
/// (not when removing), and one confirm button. Medium detent.
struct WaterEntrySheet: View {
    nonisolated enum Mode: Identifiable {
        case add
        /// Take an amount off today, newest drinks first (`removeAmount`).
        case remove
        case edit(WaterEntry)

        var id: String {
            switch self {
            case .add: "add"
            case .remove: "remove"
            case .edit(let entry): entry.id.uuidString
            }
        }
    }

    let mode: Mode
    /// Called with the new entry after an add, so the screen can offer Undo.
    var onAdded: (WaterEntry) -> Void
    /// Called with the millilitres taken off after a removal.
    var onRemoved: (Double) -> Void

    @State private var water = WaterStore.shared
    @State private var text: String
    @State private var time: Date
    @State private var timeTouched = false
    @State private var failed = false
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    /// The amount as the sheet opened, so an untouched amount is saved
    /// exactly as it was rather than through its rounded text.
    private let startText: String

    init(mode: Mode,
         onAdded: @escaping (WaterEntry) -> Void = { _ in },
         onRemoved: @escaping (Double) -> Void = { _ in }) {
        self.mode = mode
        self.onAdded = onAdded
        self.onRemoved = onRemoved
        let unit = WaterStore.shared.unit
        let initial: String
        let when: Date
        switch mode {
        case .add, .remove:
            initial = ""
            when = Date()
        case .edit(let entry):
            initial = Self.text(for: unit.amount(fromMilliliters: entry.milliliters), unit: unit)
            when = entry.date
        }
        self.startText = initial
        _text = State(initialValue: initial)
        _time = State(initialValue: when)
    }

    private var editing: WaterEntry? {
        if case .edit(let entry) = mode { return entry }
        return nil
    }

    private var removing: Bool {
        if case .remove = mode { return true }
        return false
    }

    /// One step of the − and + keys.
    private var step: Double { water.unit == .ounces ? 1 : 50 }

    private var amount: Double? { Self.parse(text) }

    /// From the start of the entry's day (today for a new one) to now.
    private var timeRange: ClosedRange<Date> {
        let start = water.calendar.startOfDay(for: editing?.date ?? Date())
        return start...max(start, Date())
    }

    /// Why the confirm button is off, in plain words. Nil while the field
    /// is empty: an empty field just isn't ready yet.
    private var problem: String? {
        if failed { return "That didn’t save. Check the amount and the time." }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        guard let value = amount else { return "Enter a number, like 12." }
        if value <= 0 || !WaterStore.isValid(value, unit: water.unit) {
            if water.unit.inMilliliters(value) > WaterStore.entryRange.upperBound {
                return "Enter an amount up to \(water.format(WaterStore.entryRange.upperBound))."
            }
            return "Enter an amount above 0."
        }
        if removing {
            return water.canRemove ? nil : "Nothing logged today to take off."
        }
        if time.timeIntervalSinceNow > WaterStore.futureTolerance {
            return "Pick a time that has already passed."
        }
        return nil
    }

    private var canConfirm: Bool {
        guard let value = amount, WaterStore.isValid(value, unit: water.unit) else { return false }
        if removing { return water.canRemove }
        return time.timeIntervalSinceNow <= WaterStore.futureTolerance
    }

    private var title: String {
        if removing { return "Remove water" }
        return editing == nil ? "Add water" : "Edit drink"
    }

    private var confirmTitle: String {
        if removing { return "Remove" }
        return editing == nil ? "Add" : "Save"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Space.g4) {
                amountRow

                if removing {
                    Text("Comes off today’s newest drinks first, never below zero. \(water.todayText) \(water.unit.label) logged today.")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(BruutColor.grey1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    DatePicker("Time", selection: $time, in: timeRange, displayedComponents: .hourAndMinute)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, Space.g4)
                        .frame(minHeight: 52)
                        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
                        .accessibilityIdentifier("waterTime")
                }

                Text(problem ?? " ")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(problem == nil ? 0 : 1)
                    .accessibilityHidden(problem == nil)
                    .accessibilityIdentifier("waterProblem")

                if let entry = editing {
                    Button(role: .destructive) { delete(entry) } label: {
                        Label("Delete this drink", systemImage: "trash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Sprint.destructive)
                            .frame(maxWidth: .infinity, minHeight: Space.minHit)
                            .contentShape(.rect)
                    }
                    .buttonStyle(WaterPress())
                    .accessibilityIdentifier("waterDelete")
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g2)
            // The save is the sheet's one white action, at its foot.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button(confirmTitle) { confirm() }
                    .buttonStyle(.sprint(.primary, .large))
                    .disabled(!canConfirm)
                    .opacity(canConfirm ? 1 : 0.45)
                    .padding(.horizontal, Space.gutter)
                    .padding(.top, Space.g2)
                    .padding(.bottom, Space.g3)
                    .accessibilityIdentifier("waterSave")
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("waterCancel")
                }
            }
            .onChange(of: text) { failed = false }
            .onChange(of: time) {
                failed = false
                timeTouched = true
            }
        }
        .bruutSheet([.medium])
        .onAppear {
            // A new amount starts typed; an edit waits for a tap.
            if editing == nil {
                if removing { text = Self.text(for: water.unit.amount(fromMilliliters: water.quickAddMilliliters), unit: water.unit) }
                focused = true
            }
        }
    }

    /// − , the number and its unit, + .
    private var amountRow: some View {
        HStack(spacing: Space.g3) {
            stepButton("minus", by: -step, label: "Minus")
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: Space.g1) {
                TextField("0", text: $text)
                    .keyboardType(water.unit == .ounces ? .decimalPad : .numberPad)
                    .focused($focused)
                    .font(.numeral(56, .black))
                    .multilineTextAlignment(.center)
                    .fixedSize()
                    .accessibilityLabel("Amount in \(water.unit == .ounces ? "ounces" : "milliliters")")
                    .accessibilityIdentifier("waterAmountField")
                Text(water.unit.label.uppercased())
                    .font(.numeral(20))
                    .foregroundStyle(BruutColor.grey1)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 72)
            .contentShape(.rect)
            .onTapGesture { focused = true }
            Spacer(minLength: 0)
            stepButton("plus", by: step, label: "Plus")
        }
    }

    private func stepButton(_ symbol: String, by delta: Double, label: String) -> some View {
        Button {
            let next = max(0, (amount ?? 0) + delta)
            text = next > 0 ? Self.text(for: next, unit: water.unit) : ""
            Feel.selection()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(Sprint.s2, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(WaterPress())
        .accessibilityLabel("\(label), \(water.unit.format(water.unit.inMilliliters(step)))")
        .accessibilityIdentifier("waterStep-\(symbol)")
    }

    // MARK: Saving

    private func confirm() {
        guard canConfirm, let value = amount else { return }
        let moments = WaterMoments.shared
        if removing {
            let removed: Double = moments.perform({ water.removeAmount(value) })
            if removed > 0 {
                onRemoved(removed)
                dismiss()
            } else {
                failed = true
            }
            return
        }
        if let entry = editing {
            let changedAmount = text != startText
            let changedTime = time != entry.date
            let saved: Bool = moments.perform({
                water.update(entry.id, amount: changedAmount ? value : nil, date: changedTime ? time : nil)
            })
            if saved { dismiss() } else { failed = true }
        } else {
            let added: WaterEntry? = moments.perform({ water.add(value, at: timeTouched ? time : nil) })
            if let added {
                onAdded(added)
                dismiss()
            } else {
                failed = true
            }
        }
    }

    private func delete(_ entry: WaterEntry) {
        // The page behind says so, with Undo, as when a row is held.
        let removed: Bool = WaterMoments.shared.perform { water.remove(entry.id) }
        if removed { onRemoved(entry.milliliters) }
        dismiss()
    }

    // MARK: Text

    /// What was typed, as a number. Takes a comma or a point for decimals.
    static func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, cleaned.filter({ $0 == "." }).count <= 1,
              let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }

    /// An amount for the field: whole millilitres, or ounces to a tenth,
    /// with the phone's decimal mark. No grouping, so it parses back.
    static func text(for amount: Double, unit: WaterUnit) -> String {
        // Int() traps out of range; nothing this big is a drink anyway.
        guard amount.isFinite, abs(amount) < 1_000_000 else { return "" }
        switch unit {
        case .milliliters:
            return String(Int(amount.rounded()))
        case .ounces:
            let tenths = (amount * 10).rounded() / 10
            if tenths == tenths.rounded() { return String(Int(tenths)) }
            let mark = Locale.current.decimalSeparator ?? "."
            return String(format: "%.1f", tenths).replacingOccurrences(of: ".", with: mark)
        }
    }
}
