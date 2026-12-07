import SwiftUI

/// Log a weigh-in in a few taps: it opens on your last weight, so most
/// mornings are a nudge or two and Save. Also edits a weigh-in, and sets
/// the goal weight with the same keypad.
///
/// - The first digit replaces the number it opened with; ±0.1 and ±1 nudge it.
/// - When defaults to now; change it to log a weigh-in you missed.
/// - The unit follows the app's setting (`BodyUnits.app`).
/// - Save is the sheet's one primary action. Out of range, it's off and the
///   line under the number says the range in amber.
struct WeightEntrySheet: View {
    enum Mode: Equatable {
        case new
        case edit(UUID)
        case goal
    }

    let store: BodyStore
    let mode: Mode
    /// Switches the sheet to measurements (the Weight · Measurements
    /// switch); nil hides the switch.
    var measure: (() -> Void)? = nil

    @State private var draft: BodyDraft
    @State private var date: Date
    @State private var confirmDelete = false
    @State private var pickingDate = false
    @Environment(\.dismiss) private var dismiss

    /// What it opened with, as shown, to tell a real edit from none.
    private let original: String?

    init(store: BodyStore, mode: Mode, measure: (() -> Void)? = nil) {
        self.store = store
        self.mode = mode
        self.measure = measure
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
        var draft = BodyDraft(start)
        // The screenshot walk shows a weigh-in being typed, as the mockup does.
        if mode == .new, Motion.uiTesting, UserDefaults.standard.string(forKey: "screen") == "logSheet" {
            for key in ["1", "8", "3", ".", "8"] { draft.press(key) }
        }
        _draft = State(initialValue: draft)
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
        // The sheet's own height, whatever its content asks for: a small
        // phone gets smaller keys so everything fits.
        GeometryReader { geo in
            content(compact: geo.size.height < 700)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Ahead.sheet)
        .presentationCornerRadius(34)
        .confirmationDialog("Delete this weigh-in?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if case .edit(let id) = mode, store.deleteWeight(id) { dismiss() }
            }
        } message: {
            Text(store.healthSyncEnabled ? "It's deleted from Apple Health too." : "This can't be undone.")
        }
        .onAppear { Feel.prepareLogger() }
        .sheet(isPresented: $pickingDate) {
            VStack(alignment: .leading, spacing: Space.g3) {
                SheetTopRow(title: "When") { pickingDate = false }
                DatePicker("When", selection: $date, in: BodyLimits.earliest...Date.now,
                           displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(Sprint.green)
                    .accessibilityIdentifier("weightDatePicker")
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g3)
            .presentationDetents([.large])
            .presentationBackground(Ahead.sheet)
        }
    }

    private func content(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? Space.g2 : Space.g4) {
            SheetTopRow(title: mode == .new ? "Log" : title, close: { dismiss() }) {
                if mode == .new, let measure {
                    MiniTrack(options: ["Weight", "Measurements"], selected: "Weight", title: { $0 },
                              identifier: { "logKind-\($0)" }, label: "Log") { kind in
                        if kind == "Measurements" { measure() }
                    }
                }
            }
            numberBlock
                .padding(.top, Space.g2)
            nudges
            if mode != .goal { whenRow }
            Spacer(minLength: 0)
            NumberPad(keys: Self.keys, columns: 3, height: compact ? 40 : 52) { press($0) }
            Button { save() } label: {
                Label(saveTitle, systemImage: "checkmark")
                    .frame(maxWidth: .infinity)
            }
                .buttonStyle(.sprint(.primary, .large))
                .disabled(!isValid)
                .opacity(isValid ? 1 : 0.45)
                .accessibilityIdentifier("saveWeight")
            secondaryAction
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g3)
        .padding(.bottom, Space.g2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: Number

    /// The hero pattern (health-pages.html, Log sheet): the number in
    /// Unbounded 56 with the caret and the unit where the verdict sits, the
    /// trend at the right where the score sits, then the change as the
    /// sentence and what it opened on in grey.
    private var numberBlock: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(draft.display)
                        .font(.wide(.verdict))
                        .tracking(-0.05 * Wide.verdict.rawValue)
                        .foregroundStyle(draft.value == nil ? Sprint.faint : isValid ? Color.white : Sprint.amber)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Capsule().fill(Color.white).frame(width: 3, height: 44)
                        .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
                        .padding(.leading, 4)
                        .padding(.trailing, 6)
                        .opacity(draft.fresh ? 0 : 1)
                        .accessibilityHidden(true)
                    Text(units.massSymbol)
                        .wide(.liftLong)
                        .foregroundStyle(Color.white)
                }
                .unboundedLine(Wide.verdict.rawValue, 0.85)
                .animation(.snappy(duration: 0.16), value: draft)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(draft.value.map { "\(BodyFormat.one($0)) \(units.massSpoken)" } ?? "empty")
                .accessibilityHint("Swipe up or down to change it by a tenth.")
                .accessibilityAdjustableAction { d in nudge(d == .increment ? 0.1 : -0.1) }
                .accessibilityIdentifier("weightValue")
                Spacer(minLength: 0)
                if mode != .goal, let trend = store.trend {
                    HealthFigure(caps: "Trend", value: BodyFormat.one(units.mass(trend)), unit: units.massSymbol)
                } else if mode == .goal, let trend = store.trend {
                    HealthFigure(caps: "Trend now", value: BodyFormat.one(units.mass(trend)), unit: units.massSymbol)
                }
            }
            if let maths {
                HealthSentence(maths)
            }
            Text(reference)
                .font(HealthLook.why)
                .foregroundStyle(draft.value != nil && !isValid ? Sprint.amber : Sprint.faint)
                .lineLimit(2)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "0.8 lb under yesterday." while typing a new weigh-in, the amount
    /// green when it heads toward your goal.
    private var maths: Text? {
        guard mode == .new, let last = store.latest, let v = draft.value, isValid else { return nil }
        let change = v - units.mass(last.value)
        let when = store.calendar.isDateInYesterday(last.date) ? "yesterday"
            : store.calendar.isDateInToday(last.date) ? "this morning" : "last time"
        if abs(change) < 0.05 { return Text("Same as \(when).") }
        let toward = store.tone(units.kilograms(change)) == .toward
        let amount = Text("\(BodyFormat.one(abs(change))) \(units.massSymbol)").foregroundStyle(toward ? Sprint.green : Color.white)
        return Text("\(amount) \(change < 0 ? "under" : "over") \(when).")
    }

    /// The grey line: what it opened on, or the range in amber.
    private var reference: String {
        if draft.value != nil, !isValid {
            return "Between \(BodyLimits.weightRangeText(units))"
        }
        switch mode {
        case .new:
            guard let last = store.latest else { return "Your first weigh-in. Type it in." }
            let lastShown = units.mass(last.value)
            return "Last \(BodyFormat.one(lastShown)) · \(BodyDates.short(last.date, calendar: store.calendar)). Type to replace it."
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
                    AheadChip(title: step > 0 ? "+\(stepText(step))" : "\u{2212}\(stepText(step))")
                }
                .buttonStyle(.plain)
                .pressFeel()
                .accessibilityLabel("\(step > 0 ? "Add" : "Take off") \(stepText(step)) \(units.massSpoken)")
            }
        }
    }

    private func stepText(_ step: Double) -> String { abs(step) < 1 ? "0.1" : "1" }

    /// "When · Today, 7:42 AM ›" between hairlines; change it to log a
    /// weigh-in you missed.
    private var whenRow: some View {
        Button { pickingDate = true } label: {
            HStack(spacing: Space.g2) {
                Label("When", systemImage: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                Spacer(minLength: Space.g2)
                Text(BodyDates.short(date, calendar: store.calendar))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 50)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { TileRule() }
        .overlay(alignment: .bottom) { TileRule() }
        .accessibilityLabel("When, \(BodyDates.spoken(date))")
        .accessibilityHint("Changes the date and time")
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
        .bruutSheet()
    }

    private func open(_ r: BodyReading) {
        if let id = r.entryID { editing = EditTarget(id: id) } else { viewing = r }
    }
}
