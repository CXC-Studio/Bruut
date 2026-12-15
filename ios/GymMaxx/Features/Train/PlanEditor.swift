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
    /// The card's width, so the name and its numbers share a line only
    /// when they fit.
    @State private var cardWidth: CGFloat = 340

    /// What the library is open for: a new lift, or a swap for one.
    private enum Pick: Identifiable {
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            card
                .padding(.horizontal, Space.gutter)
            Text("Swipe a lift left to swap or remove it.")
                .font(TrainLook.statWord)
                .foregroundStyle(TrainLook.quietInk)
                .frame(maxWidth: .infinity)
                .padding(.top, 14)
                .padding(.bottom, 6)
        }
        .background(Ahead.sheet)
        .safeAreaInset(edge: .bottom, spacing: 0) { saveFoot }
        .sheet(item: $picking) { pick in
            ExerciseLibraryView(onPick: { e in
                switch pick {
                case .add:
                    draft.append(newPlan ? Lift.fresh(e).following(progression, previous: nil) : Lift.fresh(e))
                case .replace(let id):
                    guard let i = draft.firstIndex(where: { $0.id == id }) else { return }
                    let old = draft[i]
                    var fresh = replacement(e, for: old)
                    if newPlan { fresh = fresh.following(progression, previous: nil) }
                    draft[i] = fresh
                    ranges[old.id] = nil
                    renamePair(old.id, to: fresh.id)
                }
                savedRoutine = false
            }, swapping: pick.isSwap)
        }
        .sheet(item: $editingStyle) { lift in
            if programDay != nil {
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
            } else {
                ProgressionSheet(lift: lift, routineDefault: newPlan ? progression : nil,
                                 editRest: partner(of: lift.id) == nil,
                                 scope: "This change stays in the draft until you save the plan.", submit: "Apply") { revised in
                    guard let i = draft.firstIndex(where: { $0.id == lift.id }) else { return false }
                    draft[i] = revised
                    savedRoutine = false
                    return true
                }
            }
        }
        .sheet(isPresented: $editingRoutineSetup) {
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
        .onChange(of: name) { savedRoutine = false }
        .onChange(of: draft.map(\.id)) { savedRoutine = false }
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
        .bruutSheet([.large])
    }

    /// "Edit today" and the × top right of the sheet.
    private var top: some View {
        HStack {
            Text(newPlan ? (existing == nil ? "New routine" : "Edit routine") : "Edit today")
                .font(TrainLook.sheetTitle)
                .foregroundStyle(Color.white)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 36, height: 36)
                    .background(Sprint.s2, in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel")
            .accessibilityIdentifier("planCancel")
        }
        .padding(.horizontal, Space.gutter + 4)
        .padding(.top, Space.g4)
        .padding(.bottom, Space.g3)
    }

    // MARK: The card

    /// The day card: its eyebrow and "Hold to drag", the name with a pencil,
    /// the lifts and sets, then every lift and Add a lift.
    private var card: some View {
        let now = HomeDemo.now
        let cal = TrainingLog.calendar
        let weekday = (cal.component(.weekday, from: now) + 5) % 7
        let eyebrow = newPlan ? (existing == nil ? "New routine" : "Edit routine") : TrainCardWords.eyebrow(weekday: weekday, day: cal.component(.day, from: now), tail: "Today")
        // The name at its width, the pencil after it, the numbers on the
        // same line when they fit, else under it.
        let inner = cardWidth - 32
        let titleWidth = min(max(80, inner - 34), HomeLook.titleWidth(name.isEmpty ? "Name it" : name, size: TrainLook.titleSize) + 12)
        let inline = titleWidth + 34 + 150 <= inner
        let stats = TrainStats(stats: [TrainStat(value: "\(draft.count)", word: draft.count == 1 ? "lift" : "lifts"),
                                       TrainStat(value: "\(sets)", word: sets == 1 ? "set" : "sets")])
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                TrainCaps(text: eyebrow)
                Spacer()
                TrainCaps(text: "Hold to drag", color: TrainLook.second)
            }
            .frame(height: 14)
            .padding(.horizontal, 18)
            .padding(.top, 18)
            HStack(alignment: .lastTextBaseline, spacing: Space.g2) {
                TextField("Name it", text: $name)
                    .font(TrainLook.title)
                    .tracking(-0.045 * TrainLook.titleSize)
                    .foregroundStyle(Color.white)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .focused($naming)
                    .frame(width: titleWidth, height: 40)
                    .accessibilityIdentifier("planName")
                Button { naming = true } label: {
                    Image(systemName: "pencil")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(TrainLook.quietInk)
                        .frame(width: 30, height: 40)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rename")
                Spacer(minLength: 0)
                if inline { stats }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            if !inline {
                stats
                    .padding(.horizontal, 18)
                    .padding(.top, 2)
            }
            if newPlan { routineSetupRow }
            List {
                ForEach(draft) { lift in
                    row(lift)
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                        .listRowBackground(pairBackground(lift))
                        .listRowSeparatorTint(TrainLook.hairline)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if draft.count > 1 {
                                Button(role: .destructive) { remove(lift) } label: { Label("Remove", systemImage: "trash") }
                            }
                            Button { picking = .replace(lift.id) } label: { Label("Swap", systemImage: "arrow.left.arrow.right") }
                                .tint(Sprint.s3)
                        }
                }
                .onMove { from, to in
                    draft.move(fromOffsets: from, toOffset: to)
                    prunePairs()
                }
                Button { picking = .add } label: {
                    HStack(spacing: 11) {
                        Image(systemName: "plus").font(.subheadline.weight(.bold)).frame(width: 22)
                        Text("Add a lift").font(TrainLook.rowName)
                        Spacer()
                        Text("from \(ExerciseLibrary.all.count)").font(TrainLook.statWord).foregroundStyle(Ahead.columnInk)
                    }
                    .foregroundStyle(TrainLook.second)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden, edges: .bottom)
                .moveDisabled(true)
                .accessibilityIdentifier("planAddLift")
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 44)
            .padding(.top, 10)
        }
        .background(TrainCardBackground())
        .clipShape(.rect(cornerRadius: HomeLook.cardRadius, style: .continuous))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cardWidth = $0 }
    }

    /// Progression for the whole routine: one setup every exercise follows
    /// unless it has its own.
    private var routineSetupRow: some View {
        Button { editingRoutineSetup = true } label: {
            HStack(spacing: 11) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(TrainLook.second)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Progression").font(TrainLook.rowName).foregroundStyle(Color.white)
                    Text(progression?.summary ?? "Each exercise sets its own")
                        .font(TrainLook.rowScheme).foregroundStyle(TrainLook.quietInk).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: Space.g1)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(TrainLook.quietInk)
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .accessibilityLabel("Progression for this routine")
        .accessibilityValue(progression?.summary ?? "Each exercise sets its own")
        .accessibilityIdentifier("routineProgression")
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

    /// "10–12 reps · +1 rep · next step · routine", an older style's
    /// summary, or "Reps and rest".
    private func styleLabel(_ lift: Lift) -> String {
        guard let style = lift.repStyle else { return "Reps and rest" }
        let paused = style.paused == true ? " · paused" : ""
        if newPlan, lift.follows(progression) { return "\(style.summary) · routine\(paused)" }
        return style.summary + paused
    }

    /// A superset's rows sit on white 3.5%.
    private func pairBackground(_ lift: Lift) -> Color {
        partner(of: lift.id) == nil ? Color.clear : Color.white.opacity(0.035)
    }

    private func partner(of id: String) -> (other: String, isFirst: Bool)? {
        if let second = pairs[id] { return (second, true) }
        if let first = pairs.first(where: { $0.value == id })?.key { return (first, false) }
        return nil
    }

    /// Grip, the lift (A1 or A2 in a superset) over "sets of 8 · 155 lb",
    /// the sets stepper and the link circle; a superset's first row carries
    /// its caps and Break.
    private func row(_ lift: Lift) -> some View {
        let p = partner(of: lift.id)
        let index = draft.firstIndex(where: { $0.id == lift.id }) ?? 0
        let canLink = pairsEditable && p == nil && index + 1 < draft.count && partner(of: draft[index + 1].id) == nil
        return VStack(alignment: .leading, spacing: 0) {
            if let p, p.isFirst {
                HStack {
                    TrainCaps(text: "Superset · rest \(TimeInterval(pairRest[lift.id] ?? 90).clock) after both")
                    Spacer()
                    if pairsEditable {
                        Button("Break") {
                            pairs[lift.id] = nil
                            pairRest[lift.id] = nil
                        }
                        .font(TrainLook.chip)
                        .foregroundStyle(TrainLook.second)
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("planBreak-\(lift.id)")
                    }
                }
                .padding(.leading, 30)
                .frame(minHeight: 34)
            }
            HStack(spacing: 10) {
                Image(systemName: "line.3.horizontal")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(TrainLook.quietInk)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                if let p {
                    Text(p.isFirst ? "A1" : "A2")
                        .font(TrainLook.rowCaps)
                        .foregroundStyle(TrainLook.quietInk)
                        .frame(width: 22, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(lift.name).font(TrainLook.rowName).foregroundStyle(Color.white).lineLimit(1).minimumScaleFactor(0.8)
                    Text(detail(lift)).font(TrainLook.rowScheme).foregroundStyle(TrainLook.quietInk).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: Space.g1)
                stepper(lift)
                if pairsEditable {
                    Button { link(lift, at: index) } label: {
                        Image(systemName: "link")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(TrainLook.second)
                            .frame(width: 30, height: 30)
                            .background(Sprint.s2, in: .circle)
                            .frame(width: 34, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .opacity(canLink ? 1 : 0)
                    .disabled(!canLink)
                    .accessibilityHidden(!canLink)
                    .accessibilityLabel("Superset \(lift.name) with the next lift")
                    .accessibilityIdentifier("planLink-\(lift.id)")
                }
            }
            .frame(minHeight: 56)
            if TrainingMode.canTrain {
                Button { editingStyle = lift } label: {
                    Label(styleLabel(lift), systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(TrainLook.second)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Edit reps and rest for \(lift.name)")
                .accessibilityValue(lift.repStyle?.summary ?? "Plan rule")
                .accessibilityIdentifier("planStyle-\(lift.id)")
                if lift.repStyle?.isValid(count: lift.sets) == false {
                    Text("Review the rep goal for this set count before saving.").tSub()
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// "sets of 8 · 185 lb", "sets of 10 · 70 lb each", "sets of 12".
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

    /// − 3 +: the sets, 1 to 12, on #232327.
    private func stepper(_ lift: Lift) -> some View {
        HStack(spacing: 0) {
            Button { change(lift, by: -1) } label: {
                Image(systemName: "minus").font(.caption.weight(.bold)).frame(width: 30, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(lift.sets <= 1)
            .accessibilityLabel("One set fewer of \(lift.name)")
            Text("\(lift.sets)")
                .font(TrainLook.stepper)
                .frame(minWidth: 18)
                .contentTransition(.numericText(value: Double(lift.sets)))
                .accessibilityLabel("\(lift.sets) sets")
            Button { change(lift, by: 1) } label: {
                Image(systemName: "plus").font(.caption.weight(.bold)).frame(width: 30, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(lift.sets >= 12)
            .accessibilityLabel("One more set of \(lift.name)")
        }
        .foregroundStyle(.white)
        .frame(height: 34)
        .background(HomeLook.planned, in: .capsule)
    }

    // MARK: Save

    /// Routine (grey) and Save (the one white button), and what Save does.
    private var saveFoot: some View {
        VStack(spacing: Space.g2) {
            HStack(spacing: 10) {
                if !newPlan && ranges.isEmpty {
                    Button { saveRoutine() } label: {
                        Text(savedRoutine ? "Saved" : "Routine")
                            .font(TrainLook.quiet)
                            .foregroundStyle(HomeLook.quietInk)
                            .frame(width: 132, height: 56)
                            .background(Sprint.s2, in: .capsule)
                            .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSave || savedRoutine || !TrainKit.valid(routineTitle))
                    .accessibilityLabel(savedRoutine ? "Saved to your plans" : "Save as a plan")
                    .accessibilityHint("Your plans sit on Train under Plans, ready for another day.")
                    .accessibilityIdentifier("planSaveRoutine")
                }
                Button { save() } label: {
                    Text("Save \(draft.count) \(draft.count == 1 ? "lift" : "lifts")")
                        .font(TrainLook.go)
                        .foregroundStyle(Sprint.onPrimary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Sprint.primary, in: .capsule)
                        .contentShape(.capsule)
                }
                .pressFeel()
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.4)
                .accessibilityIdentifier("planSave")
            }
            if !TrainKit.valid(routineTitle) {
                Text("Use a shorter routine name that fits three lines and 42 characters.").font(.footnote)
            }
            Text(newPlan ? "Save to Routines to start any day." : programDay == nil ? "Start opens this plan, today and next time." : "Start opens this day, each time it comes round.")
                .font(TrainLook.statWord)
                .foregroundStyle(TrainLook.quietInk)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g2)
        .padding(.bottom, Space.g2)
        .background(Ahead.sheet)
    }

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
        guard draft.count > 1 else { return }
        draft.removeAll { $0.id == lift.id }
        ranges[lift.id] = nil
        prunePairs()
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
