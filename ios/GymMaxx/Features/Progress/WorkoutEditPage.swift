import SwiftUI

/// Build 28: a finished workout, corrected. A full page with back (never a
/// sheet), opened by Edit on the finished workout: when it started and how
/// long it took, each lift's sets (weight, reps, done or not), sets and
/// lifts added or taken away, lifts moved up or down, the note; Save at the
/// top, and Delete workout at the foot behind a confirmation. Saving goes
/// through `WorkoutEdit`, which rewrites the workout and replays records.
struct WorkoutEditPage: View {
    let original: WorkoutLog
    let onSaved: (WorkoutEdit.Change) -> Void
    /// Deleted: the finished workout's page closes too, after this one.
    let onDeleted: () -> Void
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.navRoom) private var navRoom
    @State private var draft: WorkoutDraft
    /// The workout as it opened: Back asks first once the draft differs.
    @State private var opened: WorkoutDraft
    @State private var confirmsDiscard = false
    @State private var scrolled = false
    @State private var height: CGFloat = 874
    @State private var problem: WorkoutEdit.Problem?
    @State private var picking = false
    @State private var confirmDelete = false
    @State private var pendingRemoval: Removal?

    private struct Removal {
        let lift: String
        let set: UUID?
    }

    init(original: WorkoutLog, draft: WorkoutDraft, onSaved: @escaping (WorkoutEdit.Change) -> Void, onDeleted: @escaping () -> Void) {
        self.original = original
        self.onSaved = onSaved
        self.onDeleted = onDeleted
        _draft = State(initialValue: draft)
        _opened = State(initialValue: draft)
    }

    private var isDirty: Bool { draft != opened }

    // `TrnPage`'s layout around its own header bar, whose Back can ask
    // before unsaved corrections go (the routine editor does the same).
    var body: some View {
        let k = TrnMetrics.pick(height: height)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                fields(k)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, BruutPageLayout.contentTop)
            .padding(.bottom, NavClearance.foot(navRoom: navRoom, rest: 24))
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > BruutPageLayout.titleGone(small: k.m.small)
        } action: { _, now in
            guard now != scrolled else { return }
            withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { scrolled = now }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            TrnHeaderBar(title: "Edit workout", scrolled: scrolled || original.name != nil, action: "Save",
                         actionEnabled: !draft.hasInvalidEntry, actionID: "editSave",
                         onAction: { save() }, onBack: { leave() }, k: k)
        }
        .environment(\.trnMetrics, k)
        .background {
            BruutColor.page
                .ignoresSafeArea()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .keepsSwipeBack(blocked: isDirty)
        .asksToDiscard(isPresented: $confirmsDiscard) { dismiss() }
        .navigationDestination(isPresented: $picking) {
            ExerciseLibraryView(onPick: { e in add(e) }, title: "Add a lift", pushed: true)
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete workout", role: .destructive) { delete() }
                .accessibilityIdentifier("editConfirmDelete")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its sets and records go with it. You can undo for a few seconds.")
        }
        .confirmationDialog("Remove the logged drops too?", isPresented: Binding(
            get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }
        ), titleVisibility: .visible, presenting: pendingRemoval) { item in
            Button("Remove with drops", role: .destructive) { remove(item) }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text(item.set == nil ? "This removes the lift and all its sets." :
                 "To keep the drops, cancel and untick only the working set.")
        }
    }

    /// Back: straight out, or a question first when something changed.
    private func leave() {
        if isDirty { confirmsDiscard = true } else { dismiss() }
    }

    @ViewBuilder private func fields(_ k: TrnMetrics) -> some View {
        TrnTitle(label: draft.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()),
                 note: TrnWords.lifts(draft.lifts.count), title: original.name ?? "Edit workout")
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workoutEdit")
        when
            .padding(.top, 18)
        ForEach(Array(draft.lifts.enumerated()), id: \.element.id) { index, lift in
            liftCard(lift, at: index)
                .padding(.top, 12)
        }
        if let line = draftSummary {
            TrnNote(text: line, color: BruutColor.grey1)
                .padding(.top, 8)
                .accessibilityIdentifier("editTotals")
        }
        Button {
            Feel.selection()
            picking = true
        } label: {
            TrnRow(title: "Add a lift", last: true) { TrnGlyph(kind: .plus) }
        }
        .buttonStyle(BruutPressStyle())
        .padding(.top, 6)
        .accessibilityIdentifier("editAddLift")
        note
            .padding(.top, 12)
        if let problem {
            TrnNote(text: problem.message, color: BruutColor.text)
                .padding(.top, 12)
                .accessibilityIdentifier("editProblem")
        }
        // System style: the one destructive action, behind a confirmation.
        Button(role: .destructive) { confirmDelete = true } label: {
            Text("Delete workout")
                .font(BruutFont.text(17, .semibold, type))
                .frame(maxWidth: .infinity, minHeight: 50)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, k.gutter)
        .padding(.top, 28)
        .accessibilityIdentifier("editDeleteWorkout")
    }

    /// Share the save calculation. Never show a partial volume under a
    /// blank field or silently substitute today's weight for a past visit.
    private var draftSummary: String? {
        guard let source = draft.source, !draft.hasInvalidEntry else { return nil }
        let work: Int
        let drops: Int
        let volume: Int
        if draft.rowsUnchanged {
            work = source.rows.count
            drops = source.drops.count
            volume = original.volume
        } else {
            guard case let .success((_, rows, extras)) = WorkoutEdit.build(draft, from: original, now: .now),
                  let total = WorkoutEdit.editedVolume(original, before: source.rows + source.drops, after: rows + extras)
            else { return nil }
            work = rows.count
            drops = extras.count
            volume = total
        }
        guard work > 0 || drops > 0 else { return nil }
        let count = countLabel(work, "set") + (drops > 0 ? " and " + countLabel(drops, "drop") : "")
        return volume > 0 ? "\(count) · \(Units.total(volume)) \(Units.current.symbol)" : count
    }

    // MARK: When

    private var when: some View {
        VStack(alignment: .leading, spacing: 8) {
            TrnLabel(text: "When")
            // At accessibility sizes the date, the time and the stepper take
            // their own lines, all from the left edge, so "Started" never
            // breaks and the minutes never shrink to dots.
            if type.isAccessibilitySize {
                Text("Started")
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .accessibilityHidden(true)
                started([.date], label: "Started, date", id: "editStart")
                    .labelsHidden()
                started([.hourAndMinute], label: "Started, time", id: "editStartTime")
                    .labelsHidden()
            } else {
                started([.date, .hourAndMinute], label: "Started", id: "editStart")
            }
            let stack = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout())
            stack {
                Text("Length")
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                if !type.isAccessibilitySize { Spacer(minLength: 8) }
                if let minutes = draft.minutes {
                    let exact = draft.lengthEdited ? nil : original.trainingDuration
                    let seconds = exact.map { max(1, Int($0)) }
                    let short = (seconds ?? 60) < 60
                    TrnStepper(value: short ? String(seconds ?? 0) : String(minutes), unit: short ? "sec" : "min",
                               canDown: minutes > 1, canUp: minutes < 360,
                               label: "Length", id: "editMinutes",
                               down: { draft.minutes = Self.step(minutes, up: false) },
                               up: { draft.minutes = short ? 1 : Self.step(minutes, up: true) })
                } else if let duration = original.trainingDuration, duration <= Double(Int.max / 2) {
                    Text("\(Int(duration / 60)) min")
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                } else {
                    Button("Add time") { draft.minutes = Self.step(nil, up: true) }
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("editAddTime")
                }
            }
            if let pause = original.pausedSeconds, pause > 0, pause.isFinite, pause <= 86_400 {
                Text("Length excludes \(WorkoutText.duration(pause)) of paused time.")
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
            }
        }
        .trnCard()
    }

    private func started(_ parts: DatePickerComponents, label: String, id: String) -> some View {
        DatePicker(label, selection: $draft.start, in: ...Date.now, displayedComponents: parts)
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .tint(BruutColor.text)
            .accessibilityIdentifier(id)
    }

    /// Minutes by fives (the first step off an odd time lands on a five).
    static func step(_ minutes: Int?, up: Bool) -> Int {
        guard let m = minutes else { return 45 }
        if up { return min(360, (m / 5 + 1) * 5) }
        return max(1, m % 5 == 0 ? m - 5 : m - m % 5)
    }

    // MARK: A lift

    private func liftCard(_ lift: EditLift, at l: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                TrnLiftGlyph(name: lift.name)
                Text(ProgressInk.name(lift.name))
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(type.isAccessibilitySize ? 3 : 1)
                    .layoutPriority(1)
                Spacer(minLength: 4)
                moveKey(up: true, at: l)
                moveKey(up: false, at: l)
                TrnRemoveKey(label: "Remove \(HomeLiftName.shown(lift.name))") {
                    let item = Removal(lift: lift.id, set: nil)
                    if lift.drops.isEmpty { remove(item) } else { pendingRemoval = item }
                }
                    .accessibilityIdentifier("editRemoveLift-\(l)")
            }
            if !lift.sets.isEmpty && !type.isAccessibilitySize && (!lift.oneSide || type < .xxLarge) {
                headings(lift)
            }
            ForEach(Array(lift.sets.enumerated()), id: \.element.id) { s, set in
                setRow(set, lift: lift, l: l, s: s)
                savedDrops(lift.drops(for: set), parentLogged: set.done, position: s)
            }
            savedDrops(lift.independentDrops, parentLogged: false, position: nil)
            Button {
                Feel.selection()
                WorkoutEdit.addSet(to: &draft.lifts[l])
            } label: {
                HStack(spacing: 6) {
                    BruutGlyphShape(d: "M2.5 7h9M7 2.5v9")
                        .stroke(BruutColor.grey1, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 12, height: 12)
                    Text("Add set")
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityIdentifier("editAddSet-\(l)")
        }
        .trnCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("editLift-\(l)")
    }

    private func moveKey(up: Bool, at l: Int) -> some View {
        let enabled = up ? l > 0 : l < draft.lifts.count - 1
        return Button {
            guard enabled else { return }
            Feel.selection()
            withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { draft.lifts.swapAt(l, up ? l - 1 : l + 1) }
        } label: {
            BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey1)
                .rotationEffect(.degrees(up ? -90 : 90))
                .opacity(enabled ? 1 : 0.3)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .disabled(!enabled)
        .accessibilityLabel(up ? "Move \(HomeLiftName.shown(draft.lifts[l].name)) up" : "Move \(HomeLiftName.shown(draft.lifts[l].name)) down")
        .accessibilityIdentifier(up ? "editUp-\(l)" : "editDown-\(l)")
    }

    private func weightHeading(_ lift: EditLift) -> String? {
        let unit = Units.current.symbol
        switch SetStyle.of(lift.name) {
        case .bodyweight: return nil
        case .pair: return "\(unit) each hand"
        case .weighted: return "Added \(unit)"
        case .assisted: return "Assist \(unit)"
        case .load: return unit
        }
    }

    private func headings(_ lift: EditLift) -> some View {
        HStack(spacing: 8) {
            Text("Set").frame(width: 30)
            if let heading = weightHeading(lift) {
                Text(heading).frame(maxWidth: .infinity)
            }
            if lift.oneSide {
                Text("Left").frame(maxWidth: .infinity)
                Text("Right").frame(maxWidth: .infinity)
            } else {
                Text(FullBodyRules.timedLifts.contains(lift.name) ? "Seconds" : "Reps")
                    .frame(maxWidth: .infinity)
            }
            Text("Done").frame(width: 44)
            Color.clear.frame(width: 36, height: 1)
        }
        .font(HomeType.font(13, .medium, type, cap: .xxLarge))
        .foregroundStyle(BruutColor.grey2)
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .frame(minHeight: 22)
        .padding(.top, 6)
        .accessibilityHidden(true)
    }

    private func savedDrops(_ drops: [LoggedSet], parentLogged: Bool, position: Int?) -> some View {
        ForEach(Array(drops.enumerated()), id: \.offset) { _, drop in
            VStack(alignment: .leading, spacing: 3) {
                if !parentLogged {
                    if let index = position ?? drop.dropOf {
                        Text("Set \(index + 1) · Not logged")
                    } else {
                        Text("Working set not logged")
                    }
                }
                Text("Drop \(drop.position + 1) · \(WorkoutEdit.savedLine(drop))")
                    .foregroundStyle(BruutColor.text)
                    .monospacedDigit()
            }
            .font(BruutFont.text(13, .medium, type))
            .foregroundStyle(BruutColor.grey1)
            .padding(.leading, type.isAccessibilitySize ? 0 : 38)
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("editDrop-\(drop.position)")
        }
    }

    private func setRow(_ set: EditSet, lift: EditLift, l: Int, s: Int) -> some View {
        let large = type.isAccessibilitySize || (lift.oneSide && type >= .xxLarge)
        let timed = FullBodyRules.timedLifts.contains(lift.name)
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                           : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 4) {
            layout {
                if large {
                    HStack {
                        Text("Set \(s + 1)").font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                        Spacer()
                        setActions(set, lift: lift, l: l, s: s)
                    }
                } else {
                    Text(String(s + 1))
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .frame(width: 30)
                }
                if let heading = weightHeading(lift) {
                    numberField(.weight, set: set, lift: lift, l: l, s: s, heading: heading,
                                label: "weight, \(heading)", value: Self.weightText(set))
                }
                let heading = lift.oneSide ? "Left reps" : (timed ? "Seconds" : "Reps")
                numberField(.reps, set: set, lift: lift, l: l, s: s, heading: heading,
                            label: heading.lowercased(), value: String(set.reps))
                if lift.oneSide {
                    numberField(.right, set: set, lift: lift, l: l, s: s, heading: "Right reps",
                                label: "right side reps", value: String(set.repsRight ?? set.reps))
                }
                if !large { setActions(set, lift: lift, l: l, s: s) }
            }
            if !set.invalidText.isEmpty {
                let field = set.invalidText[.weight] != nil ? "weight" :
                    (set.invalidText[.right] != nil ? "right reps" : (timed ? "seconds" : (lift.oneSide ? "left reps" : "reps")))
                Text("Set \(s + 1) · Enter a valid number for \(field).")
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.redText)
                    .padding(.bottom, 6)
                    .accessibilityIdentifier("editInvalid-\(l)-\(s)")
            }
        }
        .padding(.vertical, large ? 6 : 0)
        .frame(minHeight: 48)
        .overlay(alignment: .top) { BruutColor.hair.frame(height: 1) }
    }

    /// Resolve both stable identifiers at write time. A delayed field
    /// callback after moving or deleting a lift cannot update a neighbor.
    private func numberField(_ field: EditSet.Field, set: EditSet, lift: EditLift, l: Int, s: Int,
                             heading: String, label: String, value: String) -> some View {
        let name = field == .weight ? "Weight" : (field == .right ? "RepsRight" : "Reps")
        let input = Binding<String>(get: {
            guard let live = draft.lifts.first(where: { $0.id == lift.id })?.sets.first(where: { $0.id == set.id })
            else { return value }
            if let invalid = live.invalidText[field] { return invalid }
            switch field {
            case .weight: return Self.weightText(live)
            case .reps: return String(live.reps)
            case .right: return String(live.repsRight ?? live.reps)
            }
        }, set: { text in
            guard let i = draft.lifts.firstIndex(where: { $0.id == lift.id }),
                  let j = draft.lifts[i].sets.firstIndex(where: { $0.id == set.id }) else { return }
            draft.lifts[i].sets[j].enter(text, in: field, unit: Units.current)
            problem = nil
        })
        return VStack(alignment: .leading, spacing: 4) {
            if type.isAccessibilitySize || (lift.oneSide && type >= .xxLarge) {
                Text(heading).font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .accessibilityHidden(true)
            }
            EditNumberField(text: input, label: "Set \(s + 1) \(label)", decimal: field == .weight,
                            id: "edit\(name)-\(l)-\(s)", tight: lift.oneSide && type < .xxLarge,
                            invalid: set.invalidText[field] != nil)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func setActions(_ set: EditSet, lift: EditLift, l: Int, s: Int) -> some View {
        Button {
            Feel.selection()
            draft.lifts[l].sets[s].done.toggle()
        } label: {
            LgrTick(done: set.done, next: false)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel("Set \(s + 1) done")
        .accessibilityValue(set.done ? "Done" : "Not done")
        .accessibilityIdentifier("editDone-\(l)-\(s)")
        TrnRemoveKey(label: "Delete set \(s + 1)") {
            let item = Removal(lift: lift.id, set: set.id)
            if lift.drops(for: set).isEmpty { remove(item) } else { pendingRemoval = item }
        }
        .accessibilityIdentifier("editDeleteSet-\(l)-\(s)")
    }

    /// The weight as it was typed, or the stored pounds in today's unit.
    static func weightText(_ set: EditSet) -> String {
        if let entered = set.entered, entered.unit == Units.current { return entered.token }
        return Units.number(set.weight)
    }

    // MARK: Note

    private var note: some View {
        VStack(alignment: .leading, spacing: 8) {
            TrnLabel(text: "Note")
            TextField("How it went", text: $draft.note, axis: .vertical)
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(1...6)
                .accessibilityIdentifier("editNote")
        }
        .trnCard()
    }

    // MARK: Changes

    private func add(_ e: Exercise) {
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { draft.lifts.append(WorkoutEdit.newLift(e)) }
    }

    private func remove(_ item: Removal) {
        guard let l = draft.lifts.firstIndex(where: { $0.id == item.lift }) else { return }
        Feel.selection()
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
            if let id = item.set {
                draft.lifts[l].sets.removeAll { $0.id == id }
            } else {
                draft.lifts.remove(at: l)
            }
        }
    }

    private func save() {
        switch WorkoutEdit.save(draft, over: original) {
        case .failure(let p):
            problem = p
            Feel.selection()
        case .success(let change):
            problem = nil
            session.historyChanged()
            onSaved(change)
            dismiss()
        }
    }

    private func delete() {
        switch WorkoutEdit.delete(original) {
        case .failure(let p):
            problem = p
        case .success(let undo):
            session.workoutDeleted(undo)
            onDeleted()
            // This page closes first; the workout's page follows once it has.
            dismiss()
        }
    }
}

/// The draft owns even invalid input as soon as it reaches the field.
private struct EditNumberField: View {
    @Binding var text: String
    let label: String
    let decimal: Bool
    let id: String
    let tight: Bool
    let invalid: Bool
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        TextField("", text: $text)
            .keyboardType(decimal ? .decimalPad : .numberPad)
            // The logger's figures, at every size; smaller where two boxes
            // share the column.
            .font(tight ? BruutFont.wide(13, min(type, .xxxLarge)) : BruutFont.wide(LgrLook.number, type))
            .foregroundStyle(BruutColor.text)
            .monospacedDigit()
            .multilineTextAlignment(.center)
            .padding(.horizontal, tight ? 3 : 6)
            .frame(minWidth: 36, maxWidth: .infinity, minHeight: LgrLook.box)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BruutColor.raised))
            .accessibilityLabel(label)
            .accessibilityIdentifier(id)
            .accessibilityHint(invalid ? "Enter a valid number before saving." : "")
            .overlay {
                if invalid {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(BruutColor.redText, lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
    }
}

/// The screenshot walk's edit page (`-screen workoutEdit`, UI tests only):
/// the demo's latest finished workout, as Edit opens it.
struct WorkoutEditStage: View {
    var body: some View {
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: HomeDemo.now)
        if let last = logs.last, let lists = WorkoutEdit.current(), let receipt = WorkoutEdit.receipt(at: last.date) {
            WorkoutEditPage(original: receipt, draft: WorkoutEdit.draft(receipt, sets: lists.sets, drops: lists.drops),
                            onSaved: { _ in }, onDeleted: {})
        } else {
            Text("No workout to edit")
                .foregroundStyle(BruutColor.grey2)
        }
    }
}
