import SwiftUI

/// Log a weigh-in in a few taps: it opens on your last weight, so most
/// mornings are a nudge or two and Save. Also edits a weigh-in.
///
/// - The first digit replaces the number it opened with; ±0.1 and ±1 nudge it.
/// - When defaults to now and always names its day; change it to log a
///   weigh-in you missed, which is then compared with the one before it.
/// - The unit follows the app's setting (`BodyUnits.app`).
/// - Save is the sheet's one primary action. Out of range, it's off and the
///   line under the number says the range in amber.
struct WeightEntrySheet: View {
    enum Mode: Equatable {
        case new
        case edit(UUID)
    }

    let store: BodyStore
    let mode: Mode

    @State private var failedDelete: BodyDeleteAttempt?
    @State private var failedSave = false
    @State private var units: BodyUnits
    @State private var draft: BodyDraft
    @State private var date: Date
    @State private var confirmDelete = false
    @State private var pickingDate = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    /// What it opened with, as shown, to tell a real edit from none.
    private let original: String?

    init(store: BodyStore, mode: Mode) {
        _units = State(initialValue: store.units)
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



    private var kilograms: Double? { draft.value.map(units.kilograms) }

    private var isValid: Bool {
        guard let kilograms else { return false }
        return BodyLimits.isValidWeight(kilograms)
    }

    private var title: String {
        switch mode {
        case .new: "Log weight"
        case .edit: "Edit weigh-in"
        }
    }

    var body: some View {
        // The sheet's own height, whatever its content asks for: a small
        // phone gets smaller keys so everything fits.
        GeometryReader { geo in
            content(compact: geo.size.height < 660)
        }
        .safeAreaInset(edge: .top) {
            BodyDeleteRetry(attempt: $failedDelete, currentUnits: store.units,
                            remove: { store.deleteWeight($0.id, screenUnits: $0.units) }, done: { dismiss() })
        }
        // Tall enough for the number and the pad with no gap between them;
        // the whole screen on a small phone, at large text and for a warning.
        .presentationDetents(type > .xLarge || failedSave || ObLayout.compact ? [.large] : [.height(680), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Ahead.sheet)
        .presentationCornerRadius(34)
        .confirmationDialog("Delete this weigh-in?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                guard case .edit(let id) = mode else { return }
                if store.deleteWeight(id, screenUnits: units) { dismiss() } else { failedDelete = BodyDeleteAttempt(id: id, units: units) }
            }
        } message: {
            Text(store.healthSyncEnabled ? "Bruut will also try to delete its linked Apple Health entry. Check Health separately." : "This removes the local entry only. Check Apple Health separately.")
        }
        .onAppear { Feel.prepareLogger() }
        .sheet(isPresented: $pickingDate) {
            VStack(alignment: .leading, spacing: Space.g3) {
                SheetTopRow(title: "When") { pickingDate = false }
                DatePicker("When", selection: $date, in: BodyLimits.earliest...Date.now,
                           displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(BruutColor.green)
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
            SheetTopRow(title: title) { dismiss() }
            numberBlock
                .padding(.top, Space.g2)
            Spacer(minLength: 0)
            if failedSave { BodySaveWarning(changedUnits: units != store.units) }
            // Build 29: the set pad, as everywhere a number is typed. The
            // weight and the time on top; steps of 0.2; Next saves.
            SetPad(fields: [
                       PadField(id: "weight", label: units.massSymbol.uppercased(), value: draft.display, active: true,
                                spoken: "Weight, \(draft.display) \(units.massSpoken)", identifier: "padWeight"),
                       PadField(id: "time", label: HltWeighInWords.whenLabel(date, calendar: store.calendar),
                                value: date.formatted(date: .omitted, time: .shortened),
                                spoken: "When, \(BodyDates.spoken(date))", identifier: "padTime"),
                   ],
                   pick: { id in if id == "time" { pickingDate = true } },
                   decimal: true,
                   steps: (down: "−0.2", up: "+0.2"),
                   stepsSpoken: (down: "Take off 0.2 \(units.massSpoken)", up: "Add 0.2 \(units.massSpoken)"),
                   next: (title: failedSave ? "Retry" : "Save", detail: nil), nextID: "saveWeight", hideID: nil,
                   small: compact, tap: { key in
                       switch key {
                       case "next": save()
                       case "down": nudge(-SetPadRules.bodyWeightStep)
                       case "up": nudge(SetPadRules.bodyWeightStep)
                       default: press(key)
                       }
                   })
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
    /// Unbounded 56 with the unit where the verdict sits, then the change as
    /// the sentence and what it opened on in grey. The caret is in the pad.
    private var numberBlock: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    // The last digit keeps its width, or its edge is cut.
                    Text.tight(draft.display, -0.05 * Wide.verdict.rawValue)
                        .font(.wide(.verdict))
                        .foregroundStyle(draft.value == nil ? Sprint.faint : isValid ? Color.white : Sprint.amber)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(units.massSymbol)
                        .wide(.liftLong)
                        .foregroundStyle(Color.white)
                        .padding(.leading, 10)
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

    /// Describe the change without judging its direction.
    private var maths: Text? {
        guard mode == .new, let last = store.reading(before: date), let v = draft.value, isValid else { return nil }
        let change = v - units.mass(last.value)
        let when = HltWeighInWords.before(last.date, weighed: date, calendar: store.calendar)
        if abs(change) < 0.05 { return Text("Same as \(when).") }
        let amount = Text("\(BodyFormat.one(abs(change))) \(units.massSymbol)").foregroundStyle(Color.white)
        return Text("\(amount) \(change < 0 ? "under" : "over") \(when).")
    }

    /// The grey line: what it opened on, or the range in amber.
    private var reference: String {
        if draft.value != nil, !isValid {
            return "Between \(BodyLimits.weightRangeText(units))"
        }
        switch mode {
        case .new:
            guard let last = store.reading(before: date) else {
                return store.hasWeights ? "Nothing logged before this day." : "Your first weigh-in. Type it in."
            }
            let lastShown = units.mass(last.value)
            let line = "Last \(BodyFormat.one(lastShown)) · \(BodyDates.short(last.date, calendar: store.calendar))"
            // Only while the number is still the one it opened with.
            return draft.fresh ? line + ". Type to replace it." : line
        case .edit:
            return store.healthSyncEnabled ? "Check changes in Apple Health" : "Logged in Bruut"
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
                    .foregroundStyle(BruutColor.grey1)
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
                Label("Also saves to Apple Health", systemImage: "heart.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.faint)
                    .frame(minHeight: 32)
            }
        case .edit:
            // It asks first, and the page behind offers Undo after.
            Button("Delete weigh-in", role: .destructive) { confirmDelete = true }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Sprint.destructive)
                .frame(minHeight: 44)
                .accessibilityIdentifier("deleteWeight")
        }
    }

    private var saveTitle: String {
        guard let v = draft.value, isValid else { return "Save" }
        let text = "\(BodyFormat.one(v)) \(units.massSymbol)"
        return "Save \(text)"
    }

    // MARK: Input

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
            ok = store.addWeight(kilograms: kg, at: date, screenUnits: units) != nil
        case .edit(let id):
            // Untouched, the number keeps its exact stored value.
            let changed = draft.value.map(BodyFormat.one) != original
            ok = store.updateWeight(id, kilograms: changed ? kg : nil, date: date, screenUnits: units)
        }
        failedSave = !ok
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

    @State private var failedDelete: BodyDeleteAttempt?

    var body: some View {
        NavigationStack {
            List {
                ForEach(months) { month in
                    Section {
                        ForEach(month.rows) { r in
                            let units = store.units
                            WeighInRow(reading: r, previous: store.previous(before: r), units: units,
                                       calendar: store.calendar, divider: false) { open(r) }
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Sprint.s1)
                                .listRowSeparatorTint(Color.white.opacity(0.10))
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    if let id = r.entryID {
                                        Button("Delete", systemImage: "trash", role: .destructive) {
                                            failedDelete = store.deleteWeight(id, screenUnits: units) ? nil : BodyDeleteAttempt(id: id, units: units)
                                        }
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
                                .foregroundStyle(BruutColor.grey1)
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
                    EmptyState(systemImage: "scalemass", title: "No weigh-ins", message: "Log one from Health › Body weight.")
                }
            }
        }
        .safeAreaInset(edge: .top) {
            BodyDeleteRetry(attempt: $failedDelete, currentUnits: store.units,
                            remove: { store.deleteWeight($0.id, screenUnits: $0.units) })
        }
        .sheet(item: $editing) { WeightEntrySheet(store: store, mode: .edit($0.id)) }
        .sheet(item: $viewing) { HealthReadingSheet(reading: $0, units: store.units, isWeight: true) }
        .bruutSheet()
    }

    private func open(_ r: BodyReading) {
        if let id = r.entryID { editing = EditTarget(id: id) } else { viewing = r }
    }
}
