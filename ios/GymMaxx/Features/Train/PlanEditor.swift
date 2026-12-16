import SwiftUI

/// The plan editor (train-pages.html, `?shot=editor`): a sheet over Train
/// holding the same card as the preview. Rename it (the pencil), hold a lift
/// to drag it, step its sets, link it with the next lift into a superset
/// (Break undoes it), swipe it left to swap or remove it, add lifts, and
/// save it as a plan. Save makes it the plan Start opens, now and next
/// time. On a program's day it edits that day instead: the change keeps
/// for each time the day comes round, and a swapped lift keeps its place's
/// sets, reps and rest. Plans' "New plan" opens it empty and saves to Plans.
struct PlanEditorSheet: View {
    /// Plans' "New plan": an empty draft, saved to your plans, not today's.
    var newPlan = false
    var existing: SavedPlan? = nil
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var draft: [Lift] = []
    @State private var name = ""
    @State private var picking: Pick?
    @State private var editingStyle: Lift?
    @State private var pendingPace: RepPace?
    /// The routine's progression setup (routines only), and the one last
    /// written onto the lifts that follow it.
    @State private var progression: ProgressionSetup?
    @State private var appliedProgression: ProgressionSetup?
    @State private var editingRoutineSetup = false
    @State private var ranges: [String: ProgramRangeEdit] = [:]
    @State private var saveFailed = false
    @State private var replacementRoutine: SavedPlan?
    @State private var duplicate = false
    @State private var savedRoutine = false
    @State private var loaded = false
    /// Today is a program's day built from its days: edits go to that day.
    @State private var programDay: TodayWorkout?
    /// The draft's supersets (first lift to second) and the rest after both.
    @State private var pairs: [String: String] = [:]
    @State private var pairRest: [String: Int] = [:]
    @FocusState private var naming: Bool
    /// The last removal, for the toast's Undo (t-edit): the draft as it
    /// was. Nothing is saved until Save, so Undo only puts the draft back.
    @State private var undo: Undo?
    @State private var undoToken = 0

    private struct Undo {
        let message: String
        let draft: [Lift]
        let pairs: [String: String]
        let pairRest: [String: Int]
        let ranges: [String: ProgramRangeEdit]
    }

    /// What the library is open for: a new lift, or a swap for one.
    private enum Pick: Identifiable, Hashable {
        case add
        case replace(String)
        var isSwap: Bool {
            if case .replace = self { return true }
            return false
        }
        var id: String {
            switch self {
            case .add: "add"
            case .replace(let id): "replace-\(id)"
            }
        }
    }

    private var sets: Int { draft.reduce(0) { $0 + $1.sets } }

    private var routineTitle: String { SavedRoutines.title(name, lifts: draft) }

    private var canSave: Bool {
        (!newPlan || (TrainKit.valid(routineTitle) && (existing == nil || !TrainLayout.normalized(name).isEmpty))) && !draft.isEmpty && draft.allSatisfy { $0.repStyle?.isValid(count: $0.sets) ?? true }
    }

    private func canChooseStyle(_ lift: Lift) -> Bool {
        guard let programDay else { return true }
        guard !programDay.deload, programDay.comeback == 0 else { return false }
        guard let k = ProgramEngine.slotIndex(lift.id) else { return true }
        return programDay.open?.slots.first(where: { $0.slot == k })?.kind == .range
    }

    /// Supersets are yours to change on your plan; a program's day keeps
    /// the program's.
    private var pairsEditable: Bool { programDay == nil }

    @State private var scrolled = false
    @State private var height: CGFloat = 874
    /// Delete routine was tapped once: the next tap deletes.
    @State private var deleting = false
    /// A program day's lift open in the program's own rule sheet.
    @State private var editingProgramStyle: Lift?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pageTitle: String { newPlan ? (existing == nil ? "New routine" : "Edit routine") : "Edit today" }

    private var label: String {
        if newPlan { return existing == nil ? "New routine" : "Your routine" }
        return programDay == nil ? "Today" : "Program day · today"
    }

    var body: some View {
        let k = TrnMetrics.pick(height: height)
        List {
            Group {
                TrnTitle(label: label, note: draft.isEmpty ? "" : TrnWords.liftsAndMinutes(draft),
                         title: name.isEmpty ? pageTitle : name)
                    .padding(.top, 4)
                nameField(k)
                    .padding(.top, k.m.small ? 12 : 16)
                if newPlan { routineSetupRow.padding(.top, 8) }
                TrnSection(title: "Lifts", note: draft.isEmpty ? "" : "\(draft.count)", top: k.m.small ? 20 : 24)
                    .padding(.bottom, 8)
                if draft.isEmpty {
                    TrnNote(text: "No lifts yet")
                        .padding(.bottom, 6)
                }
            }
            .trnPlainRow()
            ForEach(draft) { lift in
                row(lift, k)
                    .listRowInsets(EdgeInsets(top: 0, leading: k.gutter, bottom: 0, trailing: k.gutter))
                    .listRowBackground(slice(lift, k))
                    .listRowSeparator(.hidden)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if draft.count > 1 || newPlan {
                            Button(role: .destructive) { remove(lift) } label: { Label("Remove", systemImage: "trash") }
                        }
                        Button { picking = .replace(lift.id) } label: { Label("Swap", systemImage: "arrow.left.arrow.right") }
                            .tint(BruutColor.raised)
                    }
            }
            .onMove { from, to in
                draft.move(fromOffsets: from, toOffset: to)
                prunePairs()
            }
            Group {
                Button {
                    Feel.play(.tick)
                    picking = .add
                } label: {
                    TrnRow(title: draft.isEmpty ? "Add lifts" : "Add a lift", value: "\(ExerciseLibrary.everything.count)",
                           valueColor: BruutColor.grey2, last: true) { TrnGlyph(kind: .plus) }
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
                .accessibilityIdentifier("planAddLift")
                foot(k)
            }
            .trnPlainRow()
            .moveDisabled(true)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
        .environment(\.defaultMinListRowHeight, 1)
        .scrollDismissesKeyboard(.immediately)
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > (k.m.small ? 52 : 60)
        } action: { _, now in
            guard now != scrolled else { return }
            withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { scrolled = now }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            TrnHeaderBar(title: pageTitle, scrolled: scrolled, action: "Save", actionEnabled: canSave, actionID: "planSave",
                         onAction: { save() }, backID: "planCancel", k: k)
        }
        .environment(\.trnMetrics, k)
        .background {
            BruutColor.page
                .ignoresSafeArea()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .aheadPage()
        .background(BruutColor.page.ignoresSafeArea())
        .navigationDestination(item: $picking) { pick in
            if pick == .add {
                // Add lifts (t-lib): a tap adds or takes away; Done comes back.
                ExerciseLibraryView(title: "Add lifts", pushed: true,
                                    isAdded: { e in draft.contains { $0.name == e.name } },
                                    onToggle: { e in toggleLift(e) })
            } else {
                swapLibrary(pick)
            }
        }
        .navigationDestination(item: $editingStyle) { lift in
            ProgressionSheet(lift: lift, routineDefault: newPlan ? progression : nil,
                             editRest: partner(of: lift.id) == nil,
                             scope: "Kept when you save.", submit: "Done") { revised in
                guard let i = draft.firstIndex(where: { $0.id == lift.id }) else { return false }
                draft[i] = revised
                savedRoutine = false
                return true
            }
        }
        .sheet(item: $editingProgramStyle) { lift in
            // A program's day keeps the program's own range rule.
            RepStyleSheet(lift: lift, editable: canChooseStyle(lift), editRest: partner(of: lift.id) == nil,
                          program: true, scope: "This change stays in the draft until you save the plan.",
                          submit: "Apply", range: ranges[lift.id], preferred: pendingPace) { revised, range, preference in
                guard let i = draft.firstIndex(where: { $0.id == lift.id }) else { return false }
                if let preference { pendingPace = preference }
                draft[i] = revised
                ranges[lift.id] = range
                savedRoutine = false
                return true
            }
        }
        .navigationDestination(isPresented: $editingRoutineSetup) {
            RoutineProgressionSheet(initial: progression, lifts: draft, useSuggestions: {
                // Only exercises with no rule of their own; nothing is saved until the plan is.
                draft = draft.map { $0.takingSuggestion() }
                savedRoutine = false
            }) { value in applyRoutineSetup(value) }
        }
        .alert("Replace this routine?", isPresented: $duplicate, presenting: replacementRoutine) { original in
            Button("Replace routine", role: .destructive) {
                guard RoutineReference.conflicts(routineTitle, with: original.name),
                      SavedRoutines.edit(original, name: routineTitle, lifts: draft, progression: progression) else {
                    saveFailed = true
                    return
                }
                finishRoutineSave()
            }
            Button("Choose another name", role: .cancel) { naming = true }
        } message: { original in
            Text("“\(original.name)” is already saved. Replacing it changes its lifts and targets. Your logged workouts stay in history.")
        }
        .alert("Plan couldn’t be saved", isPresented: $saveFailed) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(programDay == nil ? "Your draft stays open. Check storage and try again." : "Check the selected program, equipment and workout day. Reopen Edit before trying again.")
        }
        .overlay(alignment: .bottom) {
            if let undo {
                UndoToast(message: undo.message) { putBack(undo) }
                    .padding(.horizontal, k.gutter)
                    .padding(.bottom, 12)
                    .transition(.opacity)
            }
        }
        .task(id: undoToken) {
            guard undoToken > 0 else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { undo = nil }
        }
        .onChange(of: name) { savedRoutine = false }
        .onChange(of: draft.map(\.id)) {
            savedRoutine = false
            deleting = false
        }
        .onAppear {
            // The screenshot walk's editor stop is up (StageTimer asks again
            // until it is).
            if !newPlan, ScreenStage.screen == "editor" {
                ScreenStage.coverUp = true
                ScreenStage.ready("editor")
            }
            guard !loaded else { return }
            loaded = true
            let today = session.today
            if newPlan {
                draft = existing?.liftList ?? []
                name = existing?.name ?? ""
                // A new routine starts with the setup chosen for new routines.
                progression = existing == nil ? ProgressionSetup.appDefault : existing?.progression
                appliedProgression = progression
            } else if !session.isActive, today.ownDays {
                programDay = today
                draft = today.items.map(\.shown)
                name = today.name
                pairs = today.pairs
                pairRest = today.pairRest
            } else {
                draft = session.lifts
                name = session.title == TodayPlan.defaultName ? "" : session.title
                pairs = session.pairs
                pairRest = session.pairRest
            }
            prunePairs()
        }
    }

    /// The library for a swap: one pick, then back.
    private func swapLibrary(_ pick: Pick) -> some View {
        ExerciseLibraryView(onPick: { e in
            guard case .replace(let id) = pick, let i = draft.firstIndex(where: { $0.id == id }) else { return }
            let old = draft[i]
            var fresh = replacement(e, for: old)
            if newPlan { fresh = fresh.following(progression, previous: nil) }
            draft[i] = fresh
            ranges[old.id] = nil
            renamePair(old.id, to: fresh.id)
            savedRoutine = false
        }, title: "Swap a lift", swapping: true, pushed: true)
    }

    /// Add lifts' tap: in, or out again (a routine can lose its last lift
    /// before Save; today's workout keeps one). Answers whether it is in.
    private func toggleLift(_ e: Exercise) -> Bool {
        if let lift = draft.first(where: { $0.name == e.name }) {
            guard draft.count > 1 || newPlan else { return true }
            draft.removeAll { $0.id == lift.id }
            ranges[lift.id] = nil
            prunePairs()
            savedRoutine = false
            return false
        }
        draft.append(newPlan ? Lift.fresh(e).following(progression, previous: nil) : Lift.fresh(e))
        savedRoutine = false
        return true
    }

    // MARK: Pieces

    /// The name in its field (planName).
    private func nameField(_ k: TrnMetrics) -> some View {
        TextField("Name it, like “Arms and abs”", text: $name)
            .font(BruutFont.text(17, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .tint(BruutColor.red)
            .textInputAutocapitalization(.words)
            .submitLabel(.done)
            .focused($naming)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BruutColor.surface))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BruutColor.rim, lineWidth: 1) }
            .padding(.horizontal, k.gutter)
            .accessibilityLabel("Routine name")
            .accessibilityIdentifier("planName")
    }

    /// Progression for the whole routine: one setup every exercise follows
    /// unless it has its own.
    private var routineSetupRow: some View {
        Button {
            Feel.play(.tick)
            editingRoutineSetup = true
        } label: {
            TrnRow(title: "Progression", sub: progression.map { TrnWords.rule($0) } ?? "Each lift sets its own", last: true) {
                TrnGlyph(kind: .ramp)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Progression for this routine")
        .accessibilityValue(progression?.summary ?? "Each exercise sets its own")
        .accessibilityIdentifier("routineProgression")
    }

    /// The routine's lifts sit on one card: each row's slice of it.
    private func slice(_ lift: Lift, _ k: TrnMetrics) -> some View {
        let first = draft.first?.id == lift.id
        let last = draft.last?.id == lift.id
        return UnevenRoundedRectangle(topLeadingRadius: first ? 20 : 0, bottomLeadingRadius: last ? 20 : 0,
                                      bottomTrailingRadius: last ? 20 : 0, topTrailingRadius: first ? 20 : 0,
                                      style: .continuous)
            .fill(BruutColor.surface)
            .padding(.horizontal, k.gutter)
            .padding(.top, first ? 0 : -1)
    }

    /// "10–12 reps · +1 rep · next step · routine", an older style's
    /// summary, or nil.
    private func styleLabel(_ lift: Lift) -> String? {
        guard let style = lift.repStyle else { return nil }
        let paused = style.paused == true ? " · held" : ""
        let words = TrnWords.rule(style) ?? style.summary
        if newPlan, lift.follows(progression) { return "\(words) · routine\(paused)" }
        return words + paused
    }

    private func partner(of id: String) -> (other: String, isFirst: Bool)? {
        if let second = pairs[id] { return (second, true) }
        if let first = pairs.first(where: { $0.value == id })?.key { return (first, false) }
        return nil
    }

    /// A lift: its figure, name (A1 or A2 in a superset) over its sets and
    /// rule (a tap opens its progression), the sets stepper and the remove
    /// key. A superset's first row carries its label and Break.
    private func row(_ lift: Lift, _ k: TrnMetrics) -> some View {
        let p = partner(of: lift.id)
        let index = draft.firstIndex(where: { $0.id == lift.id }) ?? 0
        let canLink = pairsEditable && p == nil && index + 1 < draft.count && partner(of: draft[index + 1].id) == nil
        let large = type.isAccessibilitySize
        let line = [detail(lift), styleLabel(lift)].compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 0) {
            if let p, p.isFirst {
                HStack {
                    BruutEyebrow(text: "Superset · rest \(TimeInterval(pairRest[lift.id] ?? 90).clock) after both")
                    Spacer(minLength: 8)
                    if pairsEditable {
                        Button("Break") {
                            Feel.play(.tick)
                            pairs[lift.id] = nil
                            pairRest[lift.id] = nil
                        }
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                        .frame(minHeight: 44)
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("planBreak-\(lift.id)")
                    }
                }
                .padding(.top, 6)
            }
            HStack(spacing: 8) {
                Button {
                    guard TrainingMode.canTrain else { return }
                    Feel.play(.tick)
                    if programDay != nil { editingProgramStyle = lift } else { editingStyle = lift }
                } label: {
                    HStack(spacing: 12) {
                        BruutLiftIcon(key: BruutIcons.key(lift: lift.name), size: 22, color: BruutColor.grey1)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                if let p {
                                    Text(p.isFirst ? "A1" : "A2")
                                        .font(BruutFont.text(11, .bold, type))
                                        .foregroundStyle(BruutColor.grey2)
                                }
                                Text(lift.name)
                                    .font(BruutFont.text(15, .semibold, type))
                                    .foregroundStyle(BruutColor.text)
                                    .lineLimit(large ? 3 : 1)
                            }
                            Text(line)
                                .font(BruutFont.text(13, .medium, type))
                                .foregroundStyle(BruutColor.grey2)
                                .monospacedDigit()
                                .lineLimit(large ? 4 : 2)
                            if lift.repStyle?.isValid(count: lift.sets) == false {
                                Text("Check the rep goal for this many sets.")
                                    .font(BruutFont.text(13, .semibold, type))
                                    .foregroundStyle(BruutColor.redText)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, k.m.small ? 7 : 9)
                    .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(lift.name)
                .accessibilityValue(line)
                .accessibilityHint(TrainingMode.canTrain ? "Reps and progression" : "")
                .accessibilityIdentifier("planStyle-\(lift.id)")
                setsStepper(lift)
                if draft.count > 1 || newPlan {
                    TrnRemoveKey(label: "Remove \(lift.name)") {
                        Feel.play(.tick)
                        remove(lift)
                    }
                    .buttonStyle(.borderless)
                    .padding(.trailing, -8)
                }
            }
            .frame(minHeight: k.m.small ? 52 : 56)
        }
        .padding(.horizontal, k.pad)
        .overlay(alignment: .bottom) {
            if draft.last?.id != lift.id {
                Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, k.pad + 36).padding(.trailing, k.pad)
            }
        }
        .contextMenu {
            Button("Swap", systemImage: "arrow.left.arrow.right") { picking = .replace(lift.id) }
            if canLink {
                Button("Superset with the next lift", systemImage: "link") { link(lift, at: index) }
            }
            if pairsEditable, p != nil {
                Button("Break the superset", systemImage: "link") {
                    let first = (p?.isFirst ?? false) ? lift.id : (p?.other ?? "")
                    pairs[first] = nil
                    pairRest[first] = nil
                }
            }
            if draft.count > 1 || newPlan {
                Button("Remove", systemImage: "minus.circle", role: .destructive) { remove(lift) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityActions {
            if canLink { Button("Superset with the next lift") { link(lift, at: index) } }
            Button("Swap") { picking = .replace(lift.id) }
        }
    }

    /// "sets of 8 · 185 lb", "8–12 reps · 70 lb each", "sets of 12".
    private func detail(_ lift: Lift) -> String {
        let reps: String
        if let range = ranges[lift.id] {
            reps = "\(range.low)–\(range.high) reps"
        } else if lift.repStyle == nil, let k = ProgramEngine.slotIndex(lift.id),
                  let p = programDay?.open?.slots.first(where: { $0.slot == k }),
                  let low = p.rangeLow, let high = p.rangeHigh {
            reps = "\(low)–\(high) reps"
        } else {
            reps = "sets of \(lift.reps)"
        }
        guard lift.equipment.hasWeight, lift.today > 0 else { return reps }
        return "\(reps) · \(lift.weightText(lift.today))"
    }

    /// − 3 +: the sets, 1 to 12.
    private func setsStepper(_ lift: Lift) -> some View {
        HStack(spacing: 0) {
            Button { change(lift, by: -1) } label: {
                BruutGlyphShape(d: "M2.5 7h9")
                    .stroke(lift.sets > 1 ? BruutColor.text : BruutColor.grey3, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .frame(width: 11, height: 11)
                    .frame(width: 30, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .disabled(lift.sets <= 1)
            Text("\(lift.sets)")
                .font(BruutFont.wide(15, type))
                .foregroundStyle(BruutColor.text)
                .frame(minWidth: 18)
                .contentTransition(.numericText(value: Double(lift.sets)))
            Button { change(lift, by: 1) } label: {
                BruutGlyphShape(d: "M2.5 7h9M7 2.5v9")
                    .stroke(lift.sets < 12 ? BruutColor.text : BruutColor.grey3, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .frame(width: 11, height: 11)
                    .frame(width: 30, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .disabled(lift.sets >= 12)
        }
        .frame(height: 34)
        .background(Capsule().fill(BruutColor.raised))
        .overlay { Capsule().strokeBorder(BruutColor.rim2, lineWidth: 1).allowsHitTesting(false) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sets of \(lift.name)")
        .accessibilityValue("\(lift.sets)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if lift.sets < 12 { change(lift, by: 1) }
            case .decrement: if lift.sets > 1 { change(lift, by: -1) }
            @unknown default: break
            }
        }
    }

    // MARK: The foot

    /// What Save does, save as a routine (today's edit), and delete (a
    /// saved routine).
    @ViewBuilder
    private func foot(_ k: TrnMetrics) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !TrainKit.valid(routineTitle) {
                TrnNote(text: "Use a shorter name: three lines and 42 characters at most.", color: BruutColor.redText)
                    .padding(.top, 12)
            }
            TrnNote(text: newPlan ? "Save keeps it in Your routines." : programDay == nil
                    ? "Save makes it what Start opens, today and next time." : "Save keeps it for this day, each time it comes round.")
                .padding(.top, 12)
            if !newPlan && ranges.isEmpty {
                Button { saveRoutine() } label: {
                    TrnRow(title: savedRoutine ? "Saved to your routines" : "Also save as a routine", chevron: false, last: true,
                           dim: savedRoutine) { TrnGlyph(kind: .plus) }
                }
                .buttonStyle(.plain)
                .disabled(!canSave || savedRoutine || !TrainKit.valid(routineTitle))
                .accessibilityHint("Your routines sit on Train, ready for another day.")
                .accessibilityIdentifier("planSaveRoutine")
                .padding(.top, 8)
            }
            if let existing {
                Group {
                    if deleting {
                        Button {
                            Feel.play(.nope)
                            deleting = false
                            // The routine's page closes itself (and this one) once it is gone.
                            if !SavedRoutines.remove(existing) { saveFailed = true }
                        } label: { Text("Delete this routine") }
                            .buttonStyle(BruutRedKeyStyle(height: 48))
                            .accessibilityIdentifier("deleteRoutineConfirm")
                    } else {
                        Button {
                            Feel.play(.tick)
                            deleting = true
                        } label: { Text("Delete routine") }
                            .buttonStyle(BruutKeyStyle(height: 48, ink: BruutColor.grey1))
                            .accessibilityIdentifier("deleteRoutine")
                    }
                }
                .padding(.horizontal, k.gutter)
                .padding(.top, k.m.small ? 20 : 28)
                if deleting {
                    TrnNote(text: "Tap again · past workouts stay")
                        .padding(.top, 8)
                }
            }
            Color.clear.frame(height: 24)
        }
    }

    /// The routine's setup changed: lifts that follow it take the new one.
    private func applyRoutineSetup(_ value: ProgressionSetup?) {
        progression = value
        if let value {
            draft = draft.map { $0.following(value, previous: appliedProgression) }
        }
        appliedProgression = value
        savedRoutine = false
    }

    // MARK: Save

    private func saveRoutine() {
        let title = routineTitle
        guard canSave, TrainKit.valid(title) else { return }
        if let existing {
            guard SavedRoutines.edit(existing, name: title, lifts: draft, progression: progression) else { saveFailed = true; return }
        } else if let prior = SavedRoutines.all.first(where: { RoutineReference.conflicts(title, with: $0.name) }) {
            replacementRoutine = prior
            duplicate = true
            return
        } else {
            guard SavedRoutines.save(name: title, lifts: draft, progression: progression) else { saveFailed = true; return }
        }
        finishRoutineSave()
    }

    private func finishRoutineSave() {
        if let pendingPace { UserDefaults.standard.set(pendingPace.rawValue, forKey: RepPace.preferenceKey) }
        if newPlan {
            Feel.entered()
            dismiss()
        } else {
            Feel.selection()
            savedRoutine = true
        }
    }

    private func save() {
        guard canSave else { return }
        if newPlan {
            saveRoutine()
            return
        } else if programDay != nil {
            guard session.applyProgramEdits(draft, name: name, expected: programDay?.open, ranges: ranges) else {
                saveFailed = true
                return
            }
        } else {
            let ids = Set(draft.map(\.id))
            let kept = pairs.filter { ids.contains($0.key) && ids.contains($0.value) }
            guard session.applyEdits(draft, name: name) else { saveFailed = true; return }
            session.pairs = kept
            session.pairRest = pairRest.filter { kept[$0.key] != nil }
        }
        if let pendingPace { UserDefaults.standard.set(pendingPace.rawValue, forKey: RepPace.preferenceKey) }
        Feel.entered()
        dismiss()
    }

    // MARK: Edits

    private func change(_ lift: Lift, by n: Int) {
        guard let i = draft.firstIndex(where: { $0.id == lift.id }) else { return }
        Feel.selection()
        draft[i] = draft[i].withSets(draft[i].sets + n)
        savedRoutine = false
    }

    private func remove(_ lift: Lift) {
        guard draft.count > 1 || newPlan else { return }
        let before = Undo(message: "\(lift.name) removed", draft: draft, pairs: pairs, pairRest: pairRest, ranges: ranges)
        draft.removeAll { $0.id == lift.id }
        ranges[lift.id] = nil
        prunePairs()
        withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { undo = before }
        undoToken += 1
    }

    /// The toast's Undo: the draft, its supersets and ranges as they were.
    private func putBack(_ u: Undo) {
        Feel.play(.tick)
        draft = u.draft
        pairs = u.pairs
        pairRest = u.pairRest
        ranges = u.ranges
        savedRoutine = false
        withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { undo = nil }
    }

    /// The lift and the one after it become a superset, 1:30 after both.
    private func link(_ lift: Lift, at index: Int) {
        guard index + 1 < draft.count else { return }
        Feel.selection()
        pairs[lift.id] = draft[index + 1].id
        pairRest[lift.id] = 90
    }

    /// A swapped lift keeps its place in a superset.
    private func renamePair(_ old: String, to new: String) {
        guard old != new else { return }
        if let second = pairs[old] {
            pairs[old] = nil
            pairs[new] = second
            pairRest[new] = pairRest[old]
            pairRest[old] = nil
        }
        if let first = pairs.first(where: { $0.value == old })?.key { pairs[first] = new }
    }

    /// Only neighbours stay paired: a move or a removal that splits a
    /// superset breaks it.
    private func prunePairs() {
        let ids = draft.map(\.id)
        for (first, second) in pairs {
            if let i = ids.firstIndex(of: first), i + 1 < ids.count, ids[i + 1] == second { continue }
            pairs[first] = nil
            pairRest[first] = nil
        }
    }

    /// A swap: the library lift with the sets of the one it replaces. On a
    /// program day it keeps that lift's place (its id), so the day keeps
    /// the place's reps and rest.
    private func replacement(_ e: Exercise, for old: Lift) -> Lift {
        let fresh = Lift.fresh(e)
        guard programDay != nil else { return fresh.withSets(old.sets) }
        return fresh.programmed(id: old.id, name: e.name, sets: old.sets, reps: old.reps, today: fresh.today,
                                rest: old.restSeconds)
    }
}

// MARK: - Per-lift progression

/// Separate draft so cancelling a sheet leaves the active and saved plans intact.
struct RepStyleDraft {
    let source: Lift
    let unit: WeightUnit
    let revision = UUID()
    var choice: RepStyle.Kind?
    var editRange = false
    var low: Int
    var high: Int
    var step: Int
    var goal: Int
    var paused: Bool
    var weight: String
    var rest: Int
    var restOrigin: RestPolicy.Origin?
    var pace: RepPace
    var remember = false
    var custom: [Int]?

    init(_ lift: Lift, range: ProgramRangeEdit? = nil) {
        source = lift
        unit = Units.current
        choice = lift.repStyle?.kind
        low = min(100, max(1, lift.repStyle?.low ?? 8))
        high = min(100, max(2, lift.repStyle?.high ?? 12))
        step = min(100, max(1, lift.repStyle?.step ?? 1))
        goal = min(10_000, max(1, lift.repStyle?.goal ?? (10 * min(100, max(1, lift.sets)))))
        paused = lift.repStyle?.paused == true
        weight = (0...100_000).contains(lift.today) ? Units.number(lift.today, unit) : ""
        rest = lift.restSeconds
        restOrigin = lift.restOrigin
        let saved = UserDefaults.standard.string(forKey: RepPace.preferenceKey) ?? ""
        pace = lift.repStyle?.pace ?? RepPace(rawValue: saved) ?? .standard
        custom = lift.repStyle?.initialReps
        if let range {
            editRange = true
            low = range.low
            high = range.high
        }
    }

    var programRange: ProgramRangeEdit? {
        guard choice == nil, editRange else { return nil }
        return ProgramRangeEdit(low: low, high: high, revision: revision, unit: unit)
    }

    var restPreview: RestPolicy.Selection {
        var lift = source
        lift.restSeconds = rest
        lift.restOrigin = restOrigin
        return WorkoutSession.baseRest(for: lift)
    }

    var isRange: Bool { choice == .paced || choice == .together || choice == .flexible || choice == .total }

    var style: RepStyle? {
        guard let choice else { return nil }
        return RepStyle(kind: choice, low: low, high: isRange ? high : low,
                        step: choice == .together ? step : 1, goal: choice == .total ? goal : nil,
                        paused: choice != .maintain && !(choice == .paced && pace == .maintain) && paused ? true : nil,
                        pace: choice == .paced ? pace : nil, initialReps: choice == .paced ? custom : nil)
    }

    var result: Lift? {
        guard unit == Units.current, (0...3600).contains(rest) || rest == source.restSeconds else { return nil }
        var pounds = source.today
        if style != nil || programRange != nil, source.equipment.hasWeight {
            guard let mark = Units.typed(weight, unit), mark >= 0, mark <= 9999 else { return nil }
            pounds = Units.pounds(mark, unit)
        }
        if let range = programRange {
            // Validate identical input bounds and kit before passing the range
            // to the program. The stock program keeps its original scoring.
            guard var edited = source.choosingStyle(RepStyle(kind: .flexible, low: range.low, high: range.high),
                                                   weight: pounds, unit: unit, revision: revision) else { return nil }
            edited.repStyle = nil
            edited.restOrigin = restOrigin
            edited.restSeconds = rest
            return edited
        }
        guard var edited = source.choosingStyle(style, weight: pounds, unit: unit, revision: revision) else { return nil }
        edited.restOrigin = restOrigin
        edited.restSeconds = rest
        return edited
    }
}

private struct RepStyleSheet: View {
    let lift: Lift
    let editable: Bool
    let editRest: Bool
    let program: Bool
    let scope: String
    let submit: String
    let commit: (Lift, ProgramRangeEdit?, RepPace?) -> Bool
    @State private var draft: RepStyleDraft
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    init(lift: Lift, editable: Bool, editRest: Bool, program: Bool, scope: String,
         submit: String, range: ProgramRangeEdit? = nil, preferred: RepPace? = nil,
         commit: @escaping (Lift, ProgramRangeEdit?, RepPace?) -> Bool) {
        self.lift = lift
        self.editable = editable
        self.editRest = editRest
        self.program = program
        self.scope = scope
        self.submit = submit
        self.commit = commit
        var initial = RepStyleDraft(lift, range: range)
        if let preferred, lift.repStyle?.pace == nil { initial.pace = preferred }
        _draft = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(lift.name).font(.headline)
                    Text(scope)
                    if editable {
                        Picker("Progression", selection: $draft.choice) {
                            Text(program ? "Use the program rule" : "Use the routine rule").tag(RepStyle.Kind?.none)
                            ForEach(RepStyle.Kind.allCases, id: \.self) { kind in
                                Text(kind.title).tag(Optional(kind))
                            }
                        }
                        .accessibilityIdentifier("repStyle")
                    } else {
                        Text("The program controls this lift. Edit a range on a regular training day or create a separate routine.")
                    }
                }
                if program && editable && draft.choice == nil {
                    Section("Program rule") {
                        Toggle("Set a new program range", isOn: $draft.editRange)
                            .accessibilityIdentifier("customProgramRange")
                        if draft.editRange {
                            Stepper("Minimum \(draft.low)", value: $draft.low, in: 1...99)
                                .accessibilityIdentifier("programMinimum")
                            Stepper("Maximum \(draft.high)", value: $draft.high, in: 2...100)
                                .accessibilityIdentifier("programMaximum")
                            if draft.high <= draft.low { Text("Choose a maximum above the minimum.") }
                            Text("Restart this slot at the minimum. After a hit, build each set from the reps you logged. All sets at the top can earn one weight step.")
                            Text("This program-specific rule applies to this exercise on this day. It stays separate from saved routines.")
                        }
                    }
                    if draft.editRange && lift.equipment.hasWeight { startingWeight }
                }
                if editable, let style = draft.style {
                    repControls(style)
                    if lift.equipment.hasWeight { startingWeight }
                    Section {
                        if !style.maintaining {
                            Toggle("Repeat the current target until I resume", isOn: $draft.paused)
                                .accessibilityIdentifier("pauseProgression")
                        }
                        Text(style.explain(count: lift.sets, perSide: lift.unilateral,
                                           permitsLoad: lift.equipment.hasWeight && lift.equipment != .assisted))
                        if style.kind != .paced {
                            Text("A new rule or starting weight begins at \(style.low) reps. Earlier workouts stay in your history.")
                        }
                        if program {
                            Text("This change applies to this exercise on this day of the program. A total goal or personal pace keeps the selected number of sets.")
                        }
                    }
                }
                if editRest {
                    Section("Rest after each set") {
                        let preview = draft.restPreview
                        Text("\(preview.source.rawValue) · \(preview.seconds) seconds")
                        Stepper("\(draft.rest) seconds", value: Binding(get: { draft.rest }, set: {
                            draft.rest = $0
                            draft.restOrigin = .plan
                        }), in: 0...3600, step: 15)
                        .accessibilityIdentifier("liftRestSeconds")
                        if draft.restOrigin != .plan {
                            Button("Use exactly \(draft.rest) seconds") { draft.restOrigin = .plan }
                        } else {
                            Button("Use the suggested timer") { draft.restOrigin = .suggested }
                        }
                    }
                } else if editable {
                    Text("Superset rest follows the pair.")
                }
                if failed { Text("The plan changed. Close and reopen this sheet to check it.") }
            }
            .navigationTitle("Reps and rest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(submit) {
                        guard TrainingMode.canTrain, let change = draft.result, commit(change, draft.programRange, draft.choice == .paced && draft.remember ? draft.pace : nil) else {
                            failed = true
                            return
                        }
                        dismiss()
                    }
                    .disabled(draft.result == nil || (!editable && !editRest))
                    .accessibilityIdentifier("saveRepStyle")
                }
            }
        }
        .bruutSheet([.large])
    }

    private func repControls(_ style: RepStyle) -> some View {
        Section("Targets for \(lift.sets) sets") {
            Stepper(draft.isRange ? "Minimum \(draft.low)" : "\(draft.low) reps", value: $draft.low, in: 1...100)
                .accessibilityIdentifier("repMinimum")
            if draft.isRange {
                Stepper("Maximum \(draft.high)", value: $draft.high, in: 2...100)
                    .accessibilityIdentifier("repMaximum")
            }
            if draft.choice == .paced { paceControls(style) }
            if draft.choice == .together {
                let choices = TrainLayout.jumpSteps(low: draft.low, high: draft.high)
                if !choices.isEmpty {
                    let index = choices.firstIndex(where: { $0 <= draft.step }) ?? 0
                    Stepper("\(style.rungs.count) jumps · \(style.rungs.map(String.init).joined(separator: " → "))",
                            value: Binding(get: { index }, set: { draft.step = choices[$0] }),
                            in: 0...(choices.count - 1))
                        .accessibilityIdentifier("repStep")
                }
                if draft.step > 1, style.isValid(count: lift.sets), let next = style.rungs.dropFirst().first {
                    let added = lift.sets * (next - draft.low)
                    Text("The first step adds \(added) reps across \(lift.sets) sets at the same weight.")
                    Button("Build one rep at a time") { draft.step = 1 }
                        .accessibilityIdentifier("repSmallerStep")
                }
            }
            if draft.choice == .total {
                Stepper("Goal \(draft.goal) reps", value: $draft.goal, in: 1...10_000)
                    .accessibilityIdentifier("repGoal")
            }
            if style.isValid(count: lift.sets) {
                Text(style.summary).font(.headline).monospacedDigit()
            } else if draft.choice == .paced {
                Text("Choose a maximum above the minimum, up to 20, and one starting target in range per set.")
            } else if draft.low >= draft.high {
                Text("Choose a maximum above the minimum.")
            } else {
                let count = min(100, max(1, lift.sets))
                Text("Choose a total from \(draft.low * count) to \(draft.high * count).")
            }
        }
    }

    @ViewBuilder
    private func paceControls(_ style: RepStyle) -> some View {
        Menu("Range presets") {
            ForEach([8, 10, 12], id: \.self) { low in
                let high = low == 8 ? 12 : 15
                Button("\(low)–\(high) reps") {
                    draft.low = low
                    draft.high = high
                }
            }
        }
        Picker("Pace for this lift", selection: $draft.pace) {
            ForEach(RepPace.allCases, id: \.self) { pace in Text(pace.title).tag(pace) }
        }
        .accessibilityIdentifier("repPace")
        if UserDefaults.standard.integer(forKey: "experience") >= 2 {
            Text("If gains come less often, Gradual asks for one more rep across all sets.")
        } else {
            Text("Standard adds one per set. Accelerated adds up to two per set.")
        }
        Toggle("Remember this pace for new paced ranges", isOn: $draft.remember)
        Text("Only saved when you save the plan. Existing lifts keep their own pace.")
        if let custom = draft.custom {
            if custom.count == lift.sets {
                ForEach(custom.indices, id: \.self) { index in
                    Stepper("Set \(index + 1) · \(custom[index]) reps", value: Binding(
                        get: { custom[index] },
                        set: { value in
                            guard draft.custom?.indices.contains(index) == true else { return }
                            draft.custom?[index] = value
                        }), in: 1...100)
                }
            }
            Button("Start every set at the minimum") { draft.custom = nil }
        } else if (1...100).contains(lift.sets) {
            Button("Set different starting reps") { draft.custom = Array(repeating: draft.low, count: lift.sets) }
        }
        if style.isValid(count: lift.sets) {
            let start = style.startReps(count: lift.sets)
            let side = lift.unilateral ? " per side" : ""
            Text("New rule or weight · \(start.map(String.init).joined(separator: "/"))\(side)")
            if let next = style.afterHit(start) {
                let extra = next.reduce(0, +) - start.reduce(0, +)
                Text("After matching · \(next.map(String.init).joined(separator: "/")) · +\(extra) \(extra == 1 ? "rep" : "reps")\(side)")
            }
            if style.high == 15 {
                Text("For a longer range, set the maximum to 18 or 20. Review the starting reps before saving.")
            }
        }
    }

    private var startingWeight: some View {
        Section {
            let label = lift.equipment == .assisted ? "Assistance" : (lift.isPair ? "Weight per hand" : "Weight")
            TextField("\(label) in \(draft.unit.spoken)", text: $draft.weight)
                .keyboardType(.decimalPad)
                .accessibilityLabel("\(label) in \(draft.unit.spoken)")
                .accessibilityIdentifier("repStyleWeight")
            Text("\(label) · \(draft.unit.symbol). Only set a familiar starting weight. Check the equipment before lifting.")
            if draft.style?.isValid(count: lift.sets) == true || draft.programRange != nil, draft.result == nil {
                Text("Check the unit, weight and available equipment.")
            }
        } header: {
            Text("Starting weight")
        }
    }
}

/// Captured only when the lifter opens the sheet. A preview is read-only.
/// A style edit may update a future plan, never this workout's scored rows.
struct RepStyleRoute: Identifiable {
    let lift: Lift
    let id: String

    enum Target {
        case today(name: String, planned: [Lift], bytes: Data?)
        case routine(name: String)
        case program
        case unsaved
    }

    let target: Target
    /// The saved routine's setup, so the sheet can offer to follow it.
    private(set) var routineDefault: ProgressionSetup? = nil

    init(_ active: Lift, in session: WorkoutSession) {
        id = active.id
        if session.isProgramSession {
            lift = active
            target = .program
            return
        }
        let plan = TodayPlan.load()
        let stored = plan?.lifts.map { Lift(saved: $0) } ?? []
        let matches = stored.filter { $0.id == active.id && $0.exerciseID == active.exerciseID }
        let editsToday = !session.keepsPlan || session.prescriptions.values.contains { $0.editedTodayPlan == true }
        if let plan, editsToday, matches.count == 1, let current = matches.first {
            lift = current
            target = .today(name: plan.name, planned: stored, bytes: UserDefaults.standard.data(forKey: TodayPlan.key))
            return
        }
        if !session.keepsPlan, plan == nil, UserDefaults.standard.object(forKey: TodayPlan.key) == nil {
            lift = active
            target = .today(name: session.title, planned: session.lifts, bytes: nil)
            return
        }
        if !editsToday {
            for routine in SavedRoutines.all where routine.routineID != nil {
                if let current = routine.liftList.first(where: { $0.id == active.id && $0.exerciseID == active.exerciseID }) {
                    lift = current
                    target = .routine(name: routine.name)
                    routineDefault = routine.progression
                    return
                }
            }
        }
        lift = active
        target = .unsaved
    }

    func save(_ change: Lift, in session: WorkoutSession) -> Bool {
        guard TrainingMode.canTrain, session.isActive, session.canLog(lift.id), !session.isProgramSession,
              session.lifts.contains(where: { $0.id == lift.id && $0.exerciseID == lift.exerciseID }),
              change.id == lift.id, change.exerciseID == lift.exerciseID, change.sets == lift.sets else { return false }
        let today: Bool
        switch target {
        case .today(let name, var planned, let bytes):
            today = true
            guard UserDefaults.standard.data(forKey: TodayPlan.key) == bytes,
                  let index = planned.firstIndex(where: { $0.id == lift.id }) else { return false }
            planned[index] = change
            TodayPlan.save(name: name, lifts: planned)
            guard let saved = TodayPlan.load()?.lifts.first(where: { $0.id == lift.id }),
                  saved.repStyle == change.repStyle, saved.reps == change.reps,
                  saved.today == change.today, saved.restSeconds == change.restSeconds,
                  saved.restOrigin == change.restOrigin else { return false }
        case .routine:
            today = false
            guard SavedRoutines.updateStyle(from: lift, to: change) else { return false }
        case .program, .unsaved: return false
        }
        session.protectEditedPlan(lift.id, today: today)
        return true
    }
}

struct RepStyleButton: View {
    let lift: Lift
    @Environment(WorkoutSession.self) private var session
    @State private var route: RepStyleRoute?

    var body: some View {
        Button { route = RepStyleRoute(lift, in: session) } label: {
            Label(title, systemImage: "slider.horizontal.3")
                .font(.subheadline.weight(.medium))
                .frame(minHeight: 44)
        }
        .disabled(!session.canLog(lift.id))
        .accessibilityHint("Review the rep style for \(lift.name). Today’s scoring targets stay unchanged.")
        .accessibilityIdentifier("loggerStyle-\(lift.id)")
        .sheet(item: $route) { edit in
            RepStyleRouteSheet(edit: edit, lift: lift) { route = nil }
        }
    }

    private var title: String {
        if session.prescriptions[lift.id]?.nextPlanEdited == true { return "Next plan updated" }
        if !session.isProgramSession, lift.repStyle?.kind == .together, (lift.repStyle?.step ?? 1) > 1,
           let trial = session.prescriptions[lift.id]?.plateau, !trial.followUp, trial.choice == nil {
            return "Review smaller rep steps"
        }
        return "Reps and rest"
    }
}

/// What Reps and rest opens from the logger (its button and the lift's
/// menu): the setup sheet for a routine or today's plan, else a note.
struct RepStyleRouteSheet: View {
    let edit: RepStyleRoute
    let lift: Lift
    let close: () -> Void
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        switch edit.target {
        case .today(let name, _, _), .routine(let name):
            ProgressionSheet(lift: edit.lift, routineDefault: edit.routineDefault,
                             editRest: session.partner(of: lift.id) == nil,
                             scope: "Saves to \(name) for next time, even if you discard this workout. Today’s sets stay unchanged.",
                             submit: "Save") { change in edit.save(change, in: session) }
        case .program:
            guidance("To change a range, choose Edit on this program day between workouts. For a fixed program, create a separate routine in Plans.")
        case .unsaved:
            guidance("This workout has no matching saved plan. To set up progression, create a routine in Plans.")
        }
    }

    private func guidance(_ text: String) -> some View {
        NavigationStack {
            Form {
                Text(lift.name).font(.headline)
                if let style = lift.repStyle {
                    Text(style.summary)
                    Text(style.explain(count: lift.sets, perSide: lift.unilateral,
                                       permitsLoad: lift.equipment.hasWeight && lift.equipment != .assisted))
                }
                Text(text)
            }
            .navigationTitle("Reps and rest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Close") { close() } }
            }
        }
        .bruutSheet([.medium, .large])
    }
}

private extension View {
    /// A List row with no inset, background or separator: the page draws
    /// its own.
    func trnPlainRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
