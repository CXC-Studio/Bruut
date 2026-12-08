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
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var draft: [Lift] = []
    @State private var name = ""
    @State private var picking: Pick?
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
                    draft.append(Lift.fresh(e))
                case .replace(let id):
                    guard let i = draft.firstIndex(where: { $0.id == id }) else { return }
                    let old = draft[i]
                    let fresh = replacement(e, for: old)
                    draft[i] = fresh
                    renamePair(old.id, to: fresh.id)
                }
                savedRoutine = false
            }, swapping: pick.isSwap)
        }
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
                draft = []
                name = ""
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
            Text(newPlan ? "New plan" : "Edit today")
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
        let eyebrow = newPlan ? "New plan" : TrainCardWords.eyebrow(weekday: weekday, day: cal.component(.day, from: now), tail: "Today")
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
        }
        .accessibilityElement(children: .contain)
    }

    /// "sets of 8 · 185 lb", "sets of 10 · 70 lb each", "sets of 12".
    private func detail(_ lift: Lift) -> String {
        let reps = "sets of \(lift.reps)"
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
                if !newPlan {
                    Button {
                        SavedRoutines.save(name: name, lifts: draft)
                        Feel.selection()
                        savedRoutine = true
                    } label: {
                        Text(savedRoutine ? "Saved" : "Routine")
                            .font(TrainLook.quiet)
                            .foregroundStyle(HomeLook.quietInk)
                            .frame(width: 132, height: 56)
                            .background(Sprint.s2, in: .capsule)
                            .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .disabled(draft.isEmpty || savedRoutine)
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
                .disabled(draft.isEmpty)
                .opacity(draft.isEmpty ? 0.4 : 1)
                .accessibilityIdentifier("planSave")
            }
            Text(newPlan ? "Saved to Plans, to start any day." : programDay == nil ? "Start opens this plan, today and next time." : "Start opens this day, each time it comes round.")
                .font(TrainLook.statWord)
                .foregroundStyle(TrainLook.quietInk)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g2)
        .padding(.bottom, Space.g2)
        .background(Ahead.sheet)
    }

    private func save() {
        if newPlan {
            SavedRoutines.save(name: name, lifts: draft)
        } else if programDay != nil {
            session.applyProgramEdits(draft, name: name)
        } else {
            let ids = Set(draft.map(\.id))
            let kept = pairs.filter { ids.contains($0.key) && ids.contains($0.value) }
            session.pairs = kept
            session.pairRest = pairRest.filter { kept[$0.key] != nil }
            session.applyEdits(draft, name: name)
        }
        Feel.entered()
        dismiss()
    }

    // MARK: Edits

    private func change(_ lift: Lift, by n: Int) {
        guard let i = draft.firstIndex(where: { $0.id == lift.id }) else { return }
        Feel.selection()
        draft[i] = draft[i].withSets(draft[i].sets + n)
    }

    private func remove(_ lift: Lift) {
        guard draft.count > 1 else { return }
        draft.removeAll { $0.id == lift.id }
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
