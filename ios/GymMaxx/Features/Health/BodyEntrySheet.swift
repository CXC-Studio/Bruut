import SwiftUI

/// Log a weigh-in in a few taps: it opens on your last weight, so most
/// mornings are a nudge or two and Save. Also edits a weigh-in, and sets
/// the goal weight with the same keypad.
///
/// - The first digit replaces the number it opened with; ±0.1 and ±1 nudge it.
/// - When defaults to now; change it to log a weigh-in you missed.
/// - The unit follows the app's setting (`BodyUnits.app`).
/// - Save is the sheet's one coral action. Out of range, it's off and the
///   line under the number says the range in amber.
struct WeightEntrySheet: View {
    enum Mode: Equatable {
        case new
        case edit(UUID)
        case goal
    }

    let store: BodyStore
    let mode: Mode

    @State private var draft: BodyDraft
    @State private var date: Date
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    /// What it opened with, as shown, to tell a real edit from none.
    private let original: String?

    init(store: BodyStore, mode: Mode) {
        self.store = store
        self.mode = mode
        let u = store.units
        var start: Double?
        var when = Date.now
        switch mode {
        case .new:
            start = store.latest.map { u.mass($0.value) }
        case .edit(let id):
            let e = store.weight(id)
            start = e.map { u.mass($0.kilograms) }
            when = e?.date ?? .now
        case .goal:
            start = (store.goal ?? store.trend).map { u.mass($0) }
        }
        _draft = State(initialValue: BodyDraft(start))
        _date = State(initialValue: when)
        original = start.map(BodyFormat.one)
    }

    private var units: BodyUnits { store.units }

    private var kilograms: Double? { draft.value.map(units.kilograms) }

    private var isValid: Bool {
        guard let kilograms else { return false }
        return mode == .goal ? BodyLimits.goalKilograms.contains(kilograms) : BodyLimits.isValidWeight(kilograms)
    }

    private var title: String {
        switch mode {
        case .new: "Log weight"
        case .edit: "Edit weigh-in"
        case .goal: "Goal weight"
        }
    }

    var body: some View {
        VStack(spacing: Space.g3) {
            HStack(alignment: .center) {
                Text(title)
                    .font(.display(20, .heavy))
                    .textCase(.uppercase)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                CloseButton { dismiss() }
            }
            Spacer(minLength: Space.g2)
            numberBlock
            nudges
            Spacer(minLength: Space.g2)
            if mode != .goal { whenRow }
            NumberPad(keys: Self.keys, columns: 3, height: 52) { press($0) }
            Button(saveTitle) { save() }
                .buttonStyle(.sprint(.primary, .large))
                .disabled(!isValid)
                .opacity(isValid ? 1 : 0.45)
                .accessibilityIdentifier("saveWeight")
            secondaryAction
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g5)
        .padding(.bottom, Space.g2)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .bruutBackground()
        .confirmationDialog("Delete this weigh-in?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if case .edit(let id) = mode, store.deleteWeight(id) { dismiss() }
            }
        } message: {
            Text(store.healthSyncEnabled ? "It's deleted from Apple Health too." : "This can't be undone.")
        }
        .onAppear { Feel.prepareLogger() }
    }

    // MARK: Number

    private var numberBlock: some View {
        VStack(spacing: Space.g1) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(draft.display)
                    .font(.numeral(92))
                    .foregroundStyle(draft.value == nil ? Sprint.faint : isValid ? Color.white : Sprint.amber)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(units.massSymbol)
                    .font(.display(TypeScale.m, .heavy))
                    .foregroundStyle(Sprint.muted)
            }
            .animation(.snappy(duration: 0.16), value: draft)
            Text(reference)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(draft.value != nil && !isValid ? Sprint.amber : Sprint.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(draft.value.map { "\(BodyFormat.one($0)) \(units.massSpoken)" } ?? "empty")
        .accessibilityHint("Swipe up or down to change it by a tenth.")
        .accessibilityAdjustableAction { d in nudge(d == .increment ? 0.1 : -0.1) }
        .accessibilityIdentifier("weightValue")
    }

    /// The line under the number: what it opened on, the change, or the range.
    private var reference: String {
        if draft.value != nil, !isValid {
            return "Between \(BodyLimits.weightRangeText(units))"
        }
        switch mode {
        case .new:
            guard let last = store.latest else { return "Your first weigh-in. Type it in." }
            let lastShown = units.mass(last.value)
            if draft.fresh || draft.value == nil {
                return "Last \(BodyFormat.one(lastShown)) · \(BodyDates.short(last.date, calendar: store.calendar)). Type to replace."
            }
            let change = (draft.value ?? lastShown) - lastShown
            return "\(BodyFormat.signed(change)) \(units.massSymbol) since \(BodyDates.short(last.date, calendar: store.calendar))"
        case .edit:
            return store.healthSyncEnabled ? "Changes in Apple Health too" : "Logged in Bruut"
        case .goal:
            guard let trend = store.trend else { return "Your goal weight" }
            let shown = units.mass(trend)
            guard let v = draft.value else { return "Trend now \(BodyFormat.one(shown))" }
            let gap = abs(v - shown)
            return gap < 0.05 ? "That's your trend now" : "\(BodyFormat.one(gap)) \(units.massSymbol) \(v < shown ? "below" : "above") your trend of \(BodyFormat.one(shown))"
        }
    }

    private var nudges: some View {
        HStack(spacing: Space.g2) {
            ForEach([-1.0, -0.1, 0.1, 1.0], id: \.self) { step in
                Button { nudge(step) } label: {
                    Text(step > 0 ? "+\(stepText(step))" : "\u{2212}\(stepText(step))")
                        .font(.numeral(20))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Sprint.s2, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .pressFeel()
                .accessibilityLabel("\(step > 0 ? "Add" : "Take off") \(stepText(step)) \(units.massSpoken)")
            }
        }
    }

    private func stepText(_ step: Double) -> String { abs(step) < 1 ? "0.1" : "1" }

    private var whenRow: some View {
        HStack {
            Label("When", systemImage: "clock")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Sprint.muted)
            Spacer()
            DatePicker("When", selection: $date, in: BodyLimits.earliest...Date.now,
                       displayedComponents: [.date, .hourAndMinute])
                .labelsHidden()
                .tint(Sprint.green)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weightDate")
    }

    @ViewBuilder private var secondaryAction: some View {
        switch mode {
        case .new:
            if store.healthSyncEnabled {
                Label("Saved to Apple Health too", systemImage: "heart.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.faint)
                    .frame(minHeight: 32)
            }
        case .edit:
            Button("Delete weigh-in", role: .destructive) { confirmDelete = true }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Sprint.destructive)
                .frame(minHeight: 44)
                .accessibilityIdentifier("deleteWeight")
        case .goal:
            if store.goal != nil {
                Button("Clear goal") {
                    store.setGoal(nil)
                    Feel.selection()
                    dismiss()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .frame(minHeight: 44)
            }
        }
    }

    private var saveTitle: String {
        guard let v = draft.value, isValid else { return mode == .goal ? "Set goal" : "Save" }
        let text = "\(BodyFormat.one(v)) \(units.massSymbol)"
        return mode == .goal ? "Set goal \(text)" : "Save \(text)"
    }

    // MARK: Input

    static let keys: [NumberPad.Key] =
        (1...9).map { NumberPad.Key(id: "\($0)") }
        + [NumberPad.Key(id: ".", label: ".", role: .fn, spoken: "Decimal point"),
           NumberPad.Key(id: "0"),
           NumberPad.Key(id: "⌫", role: .fn, symbol: "delete.left", spoken: "Delete")]

    private func press(_ key: String) {
        if draft.press(key) {
            if key == "⌫" { Feel.backspace() } else { Feel.key() }
        } else {
            Feel.error()
        }
    }

    private func nudge(_ step: Double) {
        draft.nudge(step)
        Feel.selection()
    }

    private func save() {
        guard isValid, let kg = kilograms else { Feel.error(); return }
        var ok = false
        switch mode {
        case .new:
            ok = store.addWeight(kilograms: kg, at: date) != nil
        case .edit(let id):
            // Untouched, the number keeps its exact stored value.
            let changed = draft.value.map(BodyFormat.one) != original
            ok = store.updateWeight(id, kilograms: changed ? kg : nil, date: date)
        case .goal:
            ok = store.setGoal(kg)
        }
        if ok {
            Feel.entered()
            dismiss()
        } else {
            Feel.error()
        }
    }
}

// MARK: - All weigh-ins

/// Every weigh-in, newest first, by month. Swipe a logged one to edit or
/// delete it; Health's own open where they came from.
struct AllWeighInsSheet: View {
    let store: BodyStore
    @State private var editing: EditTarget?
    @State private var viewing: BodyReading?
    @Environment(\.dismiss) private var dismiss

    struct EditTarget: Identifiable { let id: UUID }

    private struct Month: Identifiable {
        let id: Date
        let rows: [BodyReading]
    }

    private var months: [Month] {
        let cal = store.calendar
        var out: [Month] = []
        for r in store.readings.reversed() {
            let m = cal.dateInterval(of: .month, for: r.date)?.start ?? r.date
            if out.last?.id == m {
                out[out.count - 1] = Month(id: m, rows: out[out.count - 1].rows + [r])
            } else {
                out.append(Month(id: m, rows: [r]))
            }
        }
        return out
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(months) { month in
                    Section {
                        ForEach(month.rows) { r in
                            WeighInRow(reading: r, previous: store.previous(before: r), units: store.units,
                                       calendar: store.calendar, divider: false) { open(r) }
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Sprint.s1)
                                .listRowSeparatorTint(Color.white.opacity(0.10))
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    if let id = r.entryID {
                                        Button("Delete", systemImage: "trash", role: .destructive) { store.deleteWeight(id) }
                                        Button("Edit", systemImage: "pencil") { editing = EditTarget(id: id) }
                                            .tint(Sprint.s3)
                                    }
                                }
                        }
                    } header: {
                        HStack {
                            Text(month.id.formatted(.dateTime.month(.wide).year()))
                                .font(.display(16, .heavy))
                                .textCase(.uppercase)
                                .foregroundStyle(Color.white)
                            Spacer()
                            Text("\(month.rows.count) weigh-ins")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Sprint.muted)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .bruutBackground()
            .navigationTitle("Weigh-ins")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
            .overlay {
                if store.readings.isEmpty {
                    EmptyState(systemImage: "scalemass", title: "No weigh-ins", message: "Log one from Health › Body.")
                }
            }
        }
        .sheet(item: $editing) { WeightEntrySheet(store: store, mode: .edit($0.id)) }
        .sheet(item: $viewing) { HealthReadingSheet(reading: $0, units: store.units, isWeight: true) }
        .presentationDragIndicator(.visible)
    }

    private func open(_ r: BodyReading) {
        if let id = r.entryID { editing = EditTarget(id: id) } else { viewing = r }
    }
}
