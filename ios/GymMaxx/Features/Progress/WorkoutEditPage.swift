import SwiftUI

/// Build 28: a finished workout, corrected. A full page with back (never a
/// sheet), opened by Edit on the finished workout: when it started and how
/// long it took, each lift's sets (weight, reps, done or not), sets and
/// lifts added or taken away, lifts moved up or down, the note; Save at the
/// top, and Delete workout at the foot behind a confirmation. Saving goes
/// through `WorkoutEdit`, which rewrites the workout and replays records.
struct WorkoutEditPage: View {
    let original: WorkoutLog
    /// Saved: the workout's start now.
    let onSaved: (Date) -> Void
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

    init(original: WorkoutLog, draft: WorkoutDraft, onSaved: @escaping (Date) -> Void, onDeleted: @escaping () -> Void) {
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
            TrnHeaderBar(title: "Edit workout", scrolled: scrolled, action: "Save", actionID: "editSave",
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
    }

    /// Back: straight out, or a question first when something changed.
    private func leave() {
        if isDirty { confirmsDiscard = true } else { dismiss() }
    }

    @ViewBuilder private func fields(_ k: TrnMetrics) -> some View {
        TrnTitle(label: original.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()),
                 note: TrnWords.lifts(draft.lifts.count), title: "Edit workout")
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workoutEdit")
        when
            .padding(.top, 18)
        ForEach(Array(draft.lifts.enumerated()), id: \.element.id) { index, lift in
            liftCard(lift, at: index)
                .padding(.top, 12)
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
                TrnStepper(value: draft.minutes.map(String.init) ?? "—", unit: draft.minutes == nil ? "" : "min",
                           canDown: (draft.minutes ?? 2) > 1, canUp: (draft.minutes ?? 0) < 360,
                           label: "Length", id: "editMinutes",
                           down: { draft.minutes = WorkoutEditPage.step(draft.minutes, up: false) },
                           up: { draft.minutes = WorkoutEditPage.step(draft.minutes, up: true) })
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
                TrnRemoveKey(label: "Remove \(HomeLiftName.shown(lift.name))") { removeLift(at: l) }
                    .accessibilityIdentifier("editRemoveLift-\(l)")
            }
            // Each heading starts where its box's number does.
            HStack(spacing: 8) {
                Text("Set").frame(width: 30, alignment: .leading)
                Text(Units.current.symbol + (SetStyle.of(lift.name) == .pair ? " each hand" : ""))
                    .padding(.leading, EditNumberField.inset(tight: false))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(lift.oneSide ? "Reps L · R" : "Reps")
                    .padding(.leading, EditNumberField.inset(tight: lift.oneSide))
                    .frame(width: repsWidth(lift), alignment: .leading)
                    .frame(maxWidth: repsWidth(lift) == nil ? .infinity : nil, alignment: .leading)
                Text("Done").frame(width: 44)
                // The remove key's column: 28, and the room its target takes.
                Color.clear.frame(width: 36, height: 1)
            }
            // One size for the row: it stops growing where "Done" fills its
            // column, instead of each word shrinking on its own.
            .font(HomeType.font(13, .medium, type, cap: .xxLarge))
            .foregroundStyle(BruutColor.grey2)
            // One line each at every size: "Done", never "Do / ne".
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(minHeight: 22)
            .padding(.top, 6)
            .accessibilityHidden(true)
            ForEach(Array(lift.sets.enumerated()), id: \.element.id) { s, set in
                setRow(set, lift: lift, l: l, s: s)
            }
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
                .frame(width: 36, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel(up ? "Move \(HomeLiftName.shown(draft.lifts[l].name)) up" : "Move \(HomeLiftName.shown(draft.lifts[l].name)) down")
        .accessibilityIdentifier(up ? "editUp-\(l)" : "editDown-\(l)")
    }

    /// The reps' column at the accessibility sizes: two figures' width, so
    /// the weight has room for "182.5" as large as the logger shows it.
    /// Nil shares the row in half, as at every other size and for a
    /// one-side lift's two boxes.
    private func repsWidth(_ lift: EditLift) -> CGFloat? {
        type.isAccessibilitySize && !lift.oneSide ? 62 : nil
    }

    private func setRow(_ set: EditSet, lift: EditLift, l: Int, s: Int) -> some View {
        HStack(spacing: 8) {
            Text(String(s + 1))
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey2)
                .frame(width: 30, alignment: .leading)
            EditNumberField(text: Self.weightText(set), label: "Set \(s + 1) weight", decimal: true,
                            id: "editWeight-\(l)-\(s)") { typed in
                guard let load = EnteredLoad(typed, unit: Units.current) else { return false }
                let pounds = Units.pounds(Double(load.milliUnits) / 1000, Units.current)
                guard (0...100_000).contains(pounds) else { return false }
                draft.lifts[l].sets[s].weight = pounds
                draft.lifts[l].sets[s].entered = load
                return true
            }
            HStack(spacing: 4) {
                EditNumberField(text: String(set.reps), label: "Set \(s + 1) reps", decimal: false,
                                id: "editReps-\(l)-\(s)", tight: lift.oneSide) { typed in
                    guard let n = Int(typed), (0...9999).contains(n) else { return false }
                    draft.lifts[l].sets[s].reps = n
                    return true
                }
                if lift.oneSide {
                    EditNumberField(text: String(set.repsRight ?? set.reps), label: "Set \(s + 1) right side reps",
                                    decimal: false, id: "editRepsRight-\(l)-\(s)", tight: true) { typed in
                        guard let n = Int(typed), (0...9999).contains(n) else { return false }
                        draft.lifts[l].sets[s].repsRight = n
                        return true
                    }
                }
            }
            .frame(width: repsWidth(lift))
            .frame(maxWidth: repsWidth(lift) == nil ? .infinity : nil, alignment: .leading)
            Button {
                Feel.selection()
                draft.lifts[l].sets[s].done.toggle()
            } label: {
                // The logger's own tick: a set here looks like a set there.
                LgrTick(done: set.done, next: false)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityLabel("Set \(s + 1) done")
            .accessibilityValue(set.done ? "Done" : "Not done")
            .accessibilityIdentifier("editDone-\(l)-\(s)")
            TrnRemoveKey(label: "Delete set \(s + 1)") {
                Feel.selection()
                _ = withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { draft.lifts[l].sets.remove(at: s) }
            }
            .accessibilityIdentifier("editDeleteSet-\(l)-\(s)")
        }
        .frame(minHeight: 48)
        .overlay(alignment: .top) { BruutColor.hair.frame(height: 1) }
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

    private func removeLift(at l: Int) {
        Feel.selection()
        _ = withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { draft.lifts.remove(at: l) }
    }

    private func save() {
        switch WorkoutEdit.save(draft, over: original) {
        case .failure(let p):
            problem = p
            Feel.selection()
        case .success(let change):
            problem = nil
            session.historyChanged()
            if let after = change.after, let id = original.sessionID,
               after.date != original.date || after.finished != original.finished || after.volume != original.volume {
                // Bruut's own copy in Health follows the new times and numbers.
                let start = after.date
                let end = after.finished
                let export = change.export
                Task { _ = await WorkoutSaver.replace(id: id, start: start, end: end, export: export) }
            }
            onSaved(change.after?.date ?? draft.start)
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

/// A number on the edit page: a plain field that keeps its text while you
/// type and writes the draft whenever the text reads as a number.
private struct EditNumberField: View {
    let label: String
    let decimal: Bool
    let id: String
    /// Two boxes in one column (a one-side lift): smaller figures.
    let tight: Bool
    /// True when the typed text was taken.
    let take: (String) -> Bool
    @State private var text: String
    @Environment(\.dynamicTypeSize) private var type

    init(text: String, label: String, decimal: Bool, id: String, tight: Bool = false, take: @escaping (String) -> Bool) {
        self.label = label
        self.decimal = decimal
        self.id = id
        self.tight = tight
        self.take = take
        _text = State(initialValue: text)
    }

    /// From the box's edge to its number.
    static func inset(tight: Bool) -> CGFloat { tight ? 6 : 8 }

    var body: some View {
        TextField(label, text: $text)
            .keyboardType(decimal ? .decimalPad : .numberPad)
            // The logger's figures, at every size; smaller where two boxes
            // share the column.
            .font(tight ? BruutFont.wide(13, min(type, .xxxLarge)) : BruutFont.wide(LgrLook.number, type))
            .foregroundStyle(BruutColor.text)
            .monospacedDigit()
            .multilineTextAlignment(.leading)
            .padding(.horizontal, Self.inset(tight: tight))
            .frame(minWidth: 36, maxWidth: .infinity, minHeight: LgrLook.box)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BruutColor.raised))
            .accessibilityLabel(label)
            .accessibilityIdentifier(id)
            .onChange(of: text) { _, now in _ = take(now) }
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
