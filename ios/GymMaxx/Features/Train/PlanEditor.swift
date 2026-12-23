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
    /// The draft as it opened: Back asks first once it has changed.
    @State private var opened: Snapshot?
    @State private var confirmingDiscard = false

    /// What Save would keep. Two lifts are equal by id alone, so each one's
    /// editable parts are spelled out.
    private struct Snapshot: Equatable {
        struct Row: Equatable {
            let id: String
            let sets: Int
            let reps: Int
            let today: Int
            let repStyle: RepStyle?
            let restSeconds: Int
            let restOrigin: RestPolicy.Origin?
        }
        let name: String
        let rows: [Row]
        let progression: ProgressionSetup?
        let pairs: [String: String]
        let pairRest: [String: Int]
        let ranges: [String: ProgramRangeEdit]
        let pace: RepPace?
    }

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

    private var snapshot: Snapshot {
        Snapshot(name: name,
                 rows: draft.map { Snapshot.Row(id: $0.id, sets: $0.sets, reps: $0.reps, today: $0.today, repStyle: $0.repStyle,
                                                restSeconds: $0.restSeconds, restOrigin: $0.restOrigin) },
                 progression: progression, pairs: pairs, pairRest: pairRest, ranges: ranges, pace: pendingPace)
    }

    /// Leaving now would lose something.
    private var edited: Bool { opened.map { $0 != snapshot } ?? false }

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
                nameTitle(k)
                    .padding(.top, BruutPageLayout.contentTop)
                if newPlan { routineSetupRow.padding(.top, 8) }
                // The facts line says how many.
                TrnSection(title: "Lifts", top: k.m.small ? 20 : 24, bottom: 10)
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
                if draft.count > 1 {
                    TrnNote(text: "Hold a lift to move it")
                        .padding(.top, 10)
                }
                Button {
                    Feel.selection()
                    picking = .add
                } label: {
                    TrnRow(title: draft.isEmpty ? "Add lifts" : "Add a lift", value: "\(ExerciseLibrary.everything.count)",
                           valueColor: BruutColor.grey2, last: true) { TrnGlyph(kind: .plus) }
                }
                .buttonStyle(BruutPressStyle())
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
            geo.contentOffset.y + geo.contentInsets.top > BruutPageLayout.titleGone(small: k.m.small)
        } action: { _, now in
            guard now != scrolled else { return }
            withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { scrolled = now }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            TrnHeaderBar(title: pageTitle, scrolled: scrolled, action: "Save", actionEnabled: canSave, actionID: "planSave",
                         onAction: { save() }, backID: "planCancel", onBack: { leave() }, k: k)
        }
        .environment(\.trnMetrics, k)
        .background {
            BruutColor.page
                .ignoresSafeArea()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .trnDraftPage(edited: edited, asking: $confirmingDiscard) { dismiss() }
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
        .navigationDestination(item: $editingProgramStyle) { lift in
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
                      SavedRoutines.edit(original, name: routineTitle, lifts: draft, progression: progression,
                                         pairs: pairs, pairRest: pairRest) else {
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
                    .clearsNav(else: 12)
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
                let saved = existing?.supersets
                pairs = saved?.pairs ?? [:]
                pairRest = saved?.rest ?? [:]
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
            opened = snapshot
        }
    }

    /// Back: straight out, or a question first when the draft has changed.
    private func leave() {
        if edited { confirmingDiscard = true } else { dismiss() }
    }

    /// The library for a swap: one pick, then back.
    private func swapLibrary(_ pick: Pick) -> some View {
        var suggested: [Exercise] = []
        if case .replace(let id) = pick, let old = draft.first(where: { $0.id == id }) {
            suggested = ExerciseLibrary.alternatives(to: old.name, kit: KitFit.kit, without: draft.map(\.name))
        }
        return ExerciseLibraryView(onPick: { e in
            guard case .replace(let id) = pick, let i = draft.firstIndex(where: { $0.id == id }) else { return }
            let old = draft[i]
            var fresh = replacement(e, for: old)
            if newPlan { fresh = fresh.following(progression, previous: nil) }
            draft[i] = fresh
            ranges[old.id] = nil
            renamePair(old.id, to: fresh.id)
            savedRoutine = false
        }, title: "Swap a lift", swapping: true, suggested: suggested, taken: draft.map(\.name), pushed: true)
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

    /// The page's title is the name itself (planName): tap it, or the
    /// pencil, and type. A long name wraps, as any title does.
    private func nameTitle(_ k: TrnMetrics) -> some View {
        // The name's line and the facts under it are `BruutPageTitle`'s, so
        // both start where every other page has them.
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: 8) {
                TextField("Name it", text: $name, axis: .vertical)
                    .font(BruutFont.wide(k.title, type))
                    .foregroundStyle(BruutColor.text)
                    .tint(BruutColor.red)
                    .lineLimit(1...3)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .focused($naming)
                    // A field that wraps takes Return as a new line: here
                    // it means done.
                    .onChange(of: name) { _, now in
                        guard now.contains("\n") else { return }
                        name = now.replacingOccurrences(of: "\n", with: "")
                        naming = false
                    }
                    .accessibilityLabel("Routine name")
                    .accessibilityIdentifier("planName")
                if !naming {
                    Button { naming = true } label: {
                        Image(systemName: "pencil")
                            .font(BruutFont.text(17, .semibold, type))
                            .foregroundStyle(BruutColor.grey2)
                            .frame(width: 44, height: 44, alignment: .trailing)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    // A full target that takes no height from the line.
                    .padding(.vertical, -10)
                    // The field beside it already says it can be edited.
                    .accessibilityHidden(true)
                }
            }
            .frame(minHeight: k.title + 2)
            Text(BruutPageLayout.facts(label, draft.isEmpty ? nil : TrnWords.liftsAndMinutes(draft)))
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, k.gutter)
    }

    /// Progression for the whole routine: one setup every exercise follows
    /// unless it has its own.
    private var routineSetupRow: some View {
        Button {
            Feel.selection()
            editingRoutineSetup = true
        } label: {
            TrnRow(title: "Progression", sub: progression.map { TrnWords.rule($0) } ?? "Each lift sets its own", last: true) {
                TrnGlyph(kind: .ramp)
            }
        }
        .buttonStyle(BruutPressStyle())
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
    /// rule (a tap opens its progression), the sets stepper and its
    /// "···". A superset's first row carries its label and Break.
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
                            Feel.selection()
                            unlink(lift.id)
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
                    Feel.selection()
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
                                LiftNameText(lift.name)
                                    .font(BruutFont.text(15, .semibold, type))
                                    .foregroundStyle(BruutColor.text)
                                    .lineLimit(large ? 3 : 1)
                            }
                            Text(line)
                                .font(BruutFont.text(13, .medium, type))
                                .foregroundStyle(BruutColor.grey2)
                                .monospacedDigit()
                                .lineLimit(large ? 4 : 2)
                                .fixedSize(horizontal: false, vertical: true)
                            if lift.repStyle?.isValid(count: lift.sets) == false {
                                Text("Check the rep goal for this many sets.")
                                    .font(BruutFont.text(13, .semibold, type))
                                    .foregroundStyle(BruutColor.redText)
                            }
                        }
                        // A button centres its words when they wrap.
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, k.m.small ? 7 : 9)
                    .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(HomeLiftName.shown(lift.name))
                .accessibilityValue(line)
                .accessibilityHint(TrainingMode.canTrain ? "Reps and progression" : "")
                .accessibilityIdentifier("planStyle-\(lift.id)")
                setsStepper(lift)
                Menu {
                    options(lift, partner: p, canLink: canLink, index: index)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(BruutFont.text(15, .bold, type))
                        .foregroundStyle(BruutColor.grey1)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                // Half its target runs into the card's own padding: the dots
                // end on the margin and the name has the room.
                .padding(.trailing, -14)
                .menuOrder(.fixed)
                .buttonStyle(.borderless)
                .accessibilityLabel("Options for \(HomeLiftName.shown(lift.name))")
                .accessibilityIdentifier("planOptions-\(lift.id)")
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
            options(lift, partner: p, canLink: canLink, index: index)
        }
        .accessibilityElement(children: .contain)
        .accessibilityActions {
            if canLink { Button("Superset with the next lift") { link(lift, at: index) } }
            Button("Swap") { picking = .replace(lift.id) }
        }
    }

    /// What a lift's "···" and a long press both offer.
    @ViewBuilder
    private func options(_ lift: Lift, partner p: (other: String, isFirst: Bool)?, canLink: Bool, index: Int) -> some View {
        Button("Swap", systemImage: "arrow.left.arrow.right") { picking = .replace(lift.id) }
        if canLink {
            Button("Superset with the next lift", systemImage: "link") { link(lift, at: index) }
        }
        if pairsEditable, let p {
            Button("Break the superset", systemImage: "link") { unlink(p.isFirst ? lift.id : p.other) }
        }
        if draft.count > 1 || newPlan {
            Button("Remove", systemImage: "trash", role: .destructive) { remove(lift) }
        }
    }

    /// "sets of 8 · 185 lb", "8–12 reps · 70 lb each hand", "sets of 12".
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
        // The weight keeps together when the line has to wrap.
        let weight = lift.weightText(lift.today).replacingOccurrences(of: " ", with: "\u{00A0}")
        return "\(reps) · \(weight)"
    }

    /// − 3 +: the sets, 1 to 12. Each key takes a 44 pt tap in 30 pt of the
    /// capsule: the rest runs into the gap beside it and the number's edge.
    private func setsStepper(_ lift: Lift) -> some View {
        HStack(spacing: 0) {
            Button { change(lift, by: -1) } label: {
                BruutGlyphShape(d: "M2.5 7h9")
                    .stroke(lift.sets > 1 ? BruutColor.text : BruutColor.grey3, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .frame(width: 11, height: 11)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, -7)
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
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, -7)
            .disabled(lift.sets >= 12)
        }
        .frame(height: 34)
        .background(Capsule().fill(BruutColor.raised))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sets of \(HomeLiftName.shown(lift.name))")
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
                .buttonStyle(BruutPressStyle(dimsDisabled: true))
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
                            // A delete in the system's red, never the brand's.
                            .buttonStyle(BruutSecondaryStyle(ink: Color(uiColor: .systemRed)))
                            .accessibilityIdentifier("deleteRoutineConfirm")
                    } else {
                        Button {
                            Feel.selection()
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
            Color.clear.frame(height: 0).clearsNav()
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
            guard SavedRoutines.edit(existing, name: title, lifts: draft, progression: progression,
                                     pairs: pairs, pairRest: pairRest) else { saveFailed = true; return }
        } else if let prior = SavedRoutines.all.first(where: { RoutineReference.conflicts(title, with: $0.name) }) {
            replacementRoutine = prior
            duplicate = true
            return
        } else {
            guard SavedRoutines.save(name: title, lifts: draft, progression: progression,
                                     pairs: pairs, pairRest: pairRest) else { saveFailed = true; return }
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
            guard session.applyEdits(draft, name: name, pairs: pairs, pairRest: pairRest) else { saveFailed = true; return }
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
        let before = Undo(message: "\(HomeLiftName.shown(lift.name)) removed", draft: draft, pairs: pairs, pairRest: pairRest, ranges: ranges)
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
            draft.removeAll { $0.id == lift.id }
            ranges[lift.id] = nil
            prunePairs()
        }
        withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { undo = before }
        undoToken += 1
    }

    /// The toast's Undo: the draft, its supersets and ranges as they were.
    private func putBack(_ u: Undo) {
        Feel.selection()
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
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
            pairs[lift.id] = draft[index + 1].id
            pairRest[lift.id] = 90
        }
    }

    /// Breaks the superset that starts at `first`.
    private func unlink(_ first: String) {
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
            pairs[first] = nil
            pairRest[first] = nil
        }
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
    @Environment(\.dynamicTypeSize) private var type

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
        TrnPage(title: "Reps and rest", action: submit,
                actionEnabled: draft.result != nil && (editable || editRest), actionID: "saveRepStyle",
                onAction: save) {
            TrnTitle(label: "Reps and rest", title: HomeLiftName.shown(lift.name))
            TrnNote(text: scope, size: 15, color: BruutColor.grey1)
                .padding(.top, 8)
            if editable {
                TrnSection(title: "Progression")
                ObFlow(spacing: 8) {
                    TrnChip(text: program ? "Use the program rule" : "Use the routine rule", on: draft.choice == nil,
                            id: "repStyle-rule") { draft.choice = nil }
                    ForEach(RepStyle.Kind.allCases, id: \.self) { kind in
                        TrnChip(text: kind.title, on: draft.choice == kind, id: "repStyle-\(kind.rawValue)") { draft.choice = kind }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("repStyle")
                .trnGutter()
            } else {
                TrnNote(text: "The program controls this lift. Edit a range on a regular training day or create a separate routine.")
                    .padding(.top, 12)
            }
            if program && editable && draft.choice == nil { programRule }
            if editable, let style = draft.style {
                repControls(style)
                if draft.choice == .paced { paceControls(style) }
                if lift.equipment.hasWeight {
                    TrnSection(title: "Starting weight")
                    startingWeight
                }
                VStack(alignment: .leading, spacing: 6) {
                    if !style.maintaining {
                        TrnToggleRow(title: "Hold", sub: "Repeat the current target until I resume.",
                                     isOn: $draft.paused, id: "pauseProgression", last: true)
                    }
                    TrnNote(text: style.explain(count: lift.sets, perSide: lift.unilateral,
                                                permitsLoad: lift.equipment.hasWeight && lift.equipment != .assisted))
                    if style.kind != .paced {
                        TrnNote(text: "A new rule or starting weight begins at \(style.low) reps. Earlier workouts stay in your history.")
                    }
                    if program {
                        TrnNote(text: "This change applies to this exercise on this day of the program. A total goal or personal pace keeps the selected number of sets.")
                    }
                }
                .padding(.top, 12)
            }
            if editRest {
                TrnSection(title: "Rest after each set")
                rest
            } else if editable {
                TrnNote(text: "Superset rest follows the pair.")
                    .padding(.top, 12)
            }
            if failed {
                TrnNote(text: "The plan changed. Go back and open this again.", color: BruutColor.redText)
                    .padding(.top, 8)
            }
        }
    }

    private func save() {
        guard TrainingMode.canTrain, let change = draft.result,
              commit(change, draft.programRange, draft.choice == .paced && draft.remember ? draft.pace : nil) else {
            Feel.play(.nope)
            failed = true
            return
        }
        Feel.play(.done)
        dismiss()
    }

    /// A program day's own range for this lift.
    @ViewBuilder
    private var programRule: some View {
        TrnSection(title: "Program rule")
        VStack(spacing: 0) {
            TrnToggleRow(title: "Set a new program range", isOn: $draft.editRange, id: "customProgramRange",
                         last: !draft.editRange)
            if draft.editRange {
                line("Minimum") {
                    count(draft.low, in: 1...99, label: "Minimum reps", id: "programMinimum") { draft.low = $0 }
                }
                line("Maximum", last: true) {
                    count(draft.high, in: 2...100, label: "Maximum reps", id: "programMaximum") { draft.high = $0 }
                }
            }
        }
        if draft.editRange {
            VStack(alignment: .leading, spacing: 6) {
                if draft.high <= draft.low {
                    TrnNote(text: "Choose a maximum above the minimum.", color: BruutColor.redText)
                }
                TrnNote(text: "Restart this slot at the minimum. After a hit, build each set from the reps you logged. All sets at the top can earn one weight step.")
                TrnNote(text: "This program-specific rule applies to this exercise on this day. It stays separate from saved routines.")
            }
            .padding(.top, 8)
            if lift.equipment.hasWeight {
                TrnSection(title: "Starting weight")
                startingWeight
            }
        }
    }

    @ViewBuilder
    private func repControls(_ style: RepStyle) -> some View {
        TrnSection(title: "Targets", note: "\(lift.sets) sets")
        VStack(spacing: 0) {
            line(draft.isRange ? "Minimum" : "Reps", last: !draft.isRange && draft.choice != .together && draft.choice != .total) {
                count(draft.low, in: 1...100, label: draft.isRange ? "Minimum reps" : "Reps", id: "repMinimum") { draft.low = $0 }
            }
            if draft.isRange {
                line("Maximum", last: draft.choice != .together && draft.choice != .total) {
                    count(draft.high, in: 2...100, label: "Maximum reps", id: "repMaximum") { draft.high = $0 }
                }
            }
            if draft.choice == .together {
                let choices = TrainLayout.jumpSteps(low: draft.low, high: draft.high)
                if !choices.isEmpty {
                    let index = choices.firstIndex(where: { $0 <= draft.step }) ?? 0
                    line("\(style.rungs.count) jumps", sub: style.rungs.map(String.init).joined(separator: " → "), last: true) {
                        TrnStepper(value: "\(style.rungs.count)", canDown: index > 0, canUp: index < choices.count - 1,
                                   label: "Jumps", id: "repStep",
                                   down: { draft.step = choices[max(0, index - 1)] },
                                   up: { draft.step = choices[min(choices.count - 1, index + 1)] })
                    }
                }
            }
            if draft.choice == .total {
                line("Goal", last: true) {
                    count(draft.goal, in: 1...10_000, label: "Goal reps", id: "repGoal") { draft.goal = $0 }
                }
            }
        }
        VStack(alignment: .leading, spacing: 6) {
            if draft.choice == .together, draft.step > 1, style.isValid(count: lift.sets),
               let next = style.rungs.dropFirst().first {
                let added = lift.sets * (next - draft.low)
                TrnNote(text: "The first step adds \(added) reps across \(lift.sets) sets at the same weight.")
                quiet("Build one rep at a time", id: "repSmallerStep") { draft.step = 1 }
            }
            if style.isValid(count: lift.sets) {
                Text(style.summary)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                    .trnGutter()
            } else if draft.choice == .paced {
                TrnNote(text: "Choose a maximum above the minimum, up to 20, and one starting target in range per set.", color: BruutColor.redText)
            } else if draft.low >= draft.high {
                TrnNote(text: "Choose a maximum above the minimum.", color: BruutColor.redText)
            } else {
                let n = min(100, max(1, lift.sets))
                TrnNote(text: "Choose a total from \(draft.low * n) to \(draft.high * n).", color: BruutColor.redText)
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private func paceControls(_ style: RepStyle) -> some View {
        TrnSection(title: "Pace")
        VStack(alignment: .leading, spacing: 10) {
            ObFlow(spacing: 8) {
                ForEach([8, 10, 12], id: \.self) { low in
                    let high = low == 8 ? 12 : 15
                    TrnChip(text: "\(low)–\(high) reps", on: draft.low == low && draft.high == high, id: "repRange-\(low)") {
                        draft.low = low
                        draft.high = high
                    }
                }
            }
            ObFlow(spacing: 8) {
                ForEach(RepPace.allCases, id: \.self) { pace in
                    TrnChip(text: pace.title, on: draft.pace == pace, id: "repPace-\(pace.rawValue)") { draft.pace = pace }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("repPace")
        }
        .trnGutter()
        VStack(alignment: .leading, spacing: 6) {
            TrnNote(text: UserDefaults.standard.integer(forKey: "experience") >= 2
                    ? "If gains come less often, Gradual asks for one more rep across all sets."
                    : "Standard adds one per set. Accelerated adds up to two per set.")
            TrnToggleRow(title: "Remember this pace", sub: "For new paced ranges. Only saved when you save the plan. Existing lifts keep their own pace.",
                         isOn: $draft.remember, id: "rememberPace", last: true)
        }
        .padding(.top, 8)
        if let custom = draft.custom {
            if custom.count == lift.sets {
                VStack(spacing: 0) {
                    ForEach(custom.indices, id: \.self) { index in
                        line("Set \(index + 1)", last: index == custom.count - 1) {
                            count(custom[index], in: 1...100, label: "Set \(index + 1) starting reps", id: "setStart-\(index)") { value in
                                guard draft.custom?.indices.contains(index) == true else { return }
                                draft.custom?[index] = value
                            }
                        }
                    }
                }
            }
            quiet("Start every set at the minimum", id: "repEveryMinimum") { draft.custom = nil }
        } else if (1...100).contains(lift.sets) {
            quiet("Set different starting reps", id: "repDifferentStart") {
                draft.custom = Array(repeating: draft.low, count: lift.sets)
            }
        }
        if style.isValid(count: lift.sets) {
            let start = style.startReps(count: lift.sets)
            let side = lift.unilateral ? " per side" : ""
            VStack(alignment: .leading, spacing: 6) {
                TrnNote(text: "New rule or weight · \(start.map(String.init).joined(separator: "/"))\(side)", color: BruutColor.grey1)
                if let next = style.afterHit(start) {
                    let extra = next.reduce(0, +) - start.reduce(0, +)
                    TrnNote(text: "After matching · \(next.map(String.init).joined(separator: "/")) · +\(extra) \(extra == 1 ? "rep" : "reps")\(side)",
                            color: BruutColor.grey1)
                }
                if style.high == 15 {
                    TrnNote(text: "For a longer range, set the maximum to 18 or 20. Review the starting reps before saving.")
                }
            }
            .padding(.top, 8)
        }
    }

    private var startingWeight: some View {
        let label = lift.equipment == .assisted ? "Assistance" : (lift.isPair ? "Weight in each hand" : "Weight")
        let unchecked = draft.style?.isValid(count: lift.sets) == true || draft.programRange != nil
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Text(label)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                Spacer(minLength: 8)
                TextField("0", text: $draft.weight)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(BruutFont.wide(17, type))
                    .foregroundStyle(unchecked && draft.result == nil ? BruutColor.redText : BruutColor.text)
                    .tint(BruutColor.red)
                    .frame(maxWidth: 110, minHeight: 44)
                    .accessibilityLabel("\(label) in \(draft.unit.spoken)")
                    .accessibilityIdentifier("repStyleWeight")
                Text(draft.unit.symbol)
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.grey2)
            }
            .frame(minHeight: 52)
            .overlay(alignment: .bottom) { Rectangle().fill(BruutColor.hair).frame(height: 1) }
            .trnGutter()
            TrnNote(text: "Only set a familiar starting weight. Check the equipment before lifting.")
            if unchecked, draft.result == nil {
                TrnNote(text: "Check the unit, weight and available equipment.", color: BruutColor.redText)
            }
        }
    }

    private var rest: some View {
        let preview = draft.restPreview
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Rest")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Text(draft.restOrigin == .plan ? "Exactly this" : "\(preview.source.rawValue) · \(preview.seconds) s")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                }
                Spacer(minLength: 8)
                TrnStepper(value: TimeInterval(draft.rest).clock, canDown: draft.rest > 0, canUp: draft.rest < 3600,
                           label: "Rest after each set", id: "liftRestSeconds",
                           down: { draft.rest = max(0, draft.rest - 15); draft.restOrigin = .plan },
                           up: { draft.rest = min(3600, draft.rest + 15); draft.restOrigin = .plan })
                    .buttonRepeatBehavior(.enabled)
            }
            .frame(minHeight: 60)
            Button {
                Feel.selection()
                draft.restOrigin = draft.restOrigin == .plan ? .suggested : .plan
            } label: {
                Text(draft.restOrigin == .plan ? "Use the suggested timer" : "Use exactly \(TimeInterval(draft.rest).clock)")
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.grey1)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(BruutPressStyle())
        }
        .trnGutter()
    }

    /// A control row: its name (and a quiet line) at the left.
    private func line<C: View>(_ title: String, sub: String = "", last: Bool = false,
                               @ViewBuilder control: () -> C) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(2)
                if !sub.isEmpty {
                    Text(sub)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 8)
            control()
        }
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { if !last { Rectangle().fill(BruutColor.hair).frame(height: 1) } }
        .trnGutter()
    }

    /// − n + within a range; held down, it keeps stepping.
    private func count(_ value: Int, in range: ClosedRange<Int>, label: String, id: String,
                       set: @escaping (Int) -> Void) -> some View {
        TrnStepper(value: "\(value)", canDown: value > range.lowerBound, canUp: value < range.upperBound,
                   label: label, id: id,
                   down: { set(max(range.lowerBound, value - 1)) },
                   up: { set(min(range.upperBound, value + 1)) })
            .buttonRepeatBehavior(.enabled)
    }

    /// A quiet text button under a card.
    private func quiet(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button {
            Feel.selection()
            action()
        } label: {
            Text(title)
                .font(BruutFont.text(13, .semibold, type))
                .foregroundStyle(BruutColor.grey1)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityIdentifier(id)
        .trnGutter()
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
            // The plan's supersets stay as saved; with no plan yet, this
            // becomes one, with the workout's own.
            let prior = TodayPlan.load()
            TodayPlan.save(name: name, lifts: planned, pairs: prior == nil ? session.pairs : prior?.pairs ?? [:],
                           pairRest: prior == nil ? session.pairRest : prior?.pairRest ?? [:])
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
    /// The logger's row under the lift's name already opens this setup:
    /// then the button only shows when it has more to say than its name.
    var hidesPlain = false
    @Environment(WorkoutSession.self) private var session
    @State private var route: RepStyleRoute?

    var body: some View {
        if !(hidesPlain && title == "Reps and rest") { button }
    }

    private var button: some View {
        Button { route = RepStyleRoute(lift, in: session) } label: {
            Label(title, systemImage: "slider.horizontal.3")
                .font(.subheadline.weight(.medium))
                .frame(minHeight: 44)
        }
        .disabled(!session.canLog(lift.id))
        .accessibilityHint("Review the rep style for \(HomeLiftName.shown(lift.name)). Today’s scoring targets stay unchanged.")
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
    @Environment(\.dynamicTypeSize) private var type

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
            TrnPage(title: "Reps and rest", backID: "close") {
                TrnTitle(label: "Reps and rest", title: HomeLiftName.shown(lift.name))
                if let style = lift.repStyle {
                    TrnSection(title: "Now", bottom: 10)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(style.summary)
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                        TrnSub(text: style.explain(count: lift.sets, perSide: lift.unilateral,
                                                   permitsLoad: lift.equipment.hasWeight && lift.equipment != .assisted))
                    }
                    .trnCard()
                }
                TrnNote(text: text, size: 15, color: BruutColor.grey1)
                    .padding(.top, 12)
            }
        }
        .bruutSheet([.medium, .large])
    }
}

private extension View {
    /// `aheadPage` for a page with a draft: once it has changed, no swipe
    /// leaves the page and Back asks first.
    func trnDraftPage(edited: Bool, asking: Binding<Bool>, discard: @escaping () -> Void) -> some View {
        toolbarVisibility(.hidden, for: .navigationBar)
            .navigationBarBackButtonHidden(true)
            .keepsSwipeBack(blocked: edited)
            .asksToDiscard(isPresented: asking, discard: discard)
    }

    /// A List row with no inset, background or separator: the page draws
    /// its own.
    func trnPlainRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
