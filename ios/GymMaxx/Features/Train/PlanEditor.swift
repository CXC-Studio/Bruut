import SwiftUI

/// Today's plan before you start: drag to reorder, swipe or tap minus to
/// remove, change the sets, swap a lift for another from the library, add
/// lifts, rename it, and save it as a routine. Save makes it the plan Start
/// opens, now and next time. On a program's day it edits that day instead:
/// the change keeps for each time the day comes round, and a swapped lift
/// keeps its place's sets, reps and rest.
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

    /// What saving touches: the plan, or the program's day each time it comes round.
    private var liftsFooter: String {
        let how = "Drag to reorder. Swipe left to remove."
        guard let day = programDay else { return "\(how) A workout keeps at least one lift." }
        return "\(how) Saved to \(day.name) in \(day.program ?? "your program"), each time it comes round."
    }

    /// About how long the draft takes, from your pace.
    private var minutes: Int? { TrainPace.estimate(draft) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            List {
                Section {
                    ForEach(draft) { lift in row(lift) }
                        .onMove { from, to in draft.move(fromOffsets: from, toOffset: to) }
                        .onDelete { offsets in
                            guard draft.count - offsets.count >= 1 else { return }
                            draft.remove(atOffsets: offsets)
                        }
                    Button { picking = .add } label: {
                        HStack {
                            Label("Add a lift", systemImage: "plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("from \(ExerciseLibrary.all.count)")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Sprint.muted)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityIdentifier("planAddLift")
                } header: {
                    HStack {
                        Caps(text: "Lifts, in order")
                        Spacer()
                        Text("Hold to drag").font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                            .textCase(nil)
                    }
                } footer: {
                    Text(liftsFooter)
                }
                .listRowBackground(Sprint.s1)
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .listSectionSpacing(Space.g2)
            .contentMargins(.top, 4, for: .scrollContent)
        }
        .background(Sprint.bg)
        .safeAreaInset(edge: .bottom, spacing: 0) { saveFoot }
        .sheet(item: $picking) { pick in
            ExerciseLibraryView(onPick: { e in
                switch pick {
                case .add:
                    draft.append(Lift.fresh(e))
                case .replace(let id):
                    guard let i = draft.firstIndex(where: { $0.id == id }) else { return }
                    draft[i] = replacement(e, for: draft[i])
                }
                savedRoutine = false
            }, swapping: pick.isSwap)
        }
        .onChange(of: draft.map(\.id)) { savedRoutine = false }
        .onAppear {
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
            } else {
                draft = session.lifts
                name = session.title == TodayPlan.defaultName ? "" : session.title
            }
        }
        .bruutSheet([.large])
    }

    /// "Edit today" and ×, then the name in the wide face (type to rename)
    /// and the draft's numbers.
    private var top: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack {
                Text(newPlan ? "New plan" : "Edit today")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 32, height: 32)
                        .background(Sprint.s2, in: .circle)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel")
                .accessibilityIdentifier("planCancel")
            }
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                TextField("Workout name", text: $name)
                    .font(.wide(.sheet))
                    .tracking(Wide.sheet.tracking)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .accessibilityIdentifier("planName")
                    .fixedSize(horizontal: name.count < 18, vertical: false)
                Image(systemName: "pencil")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.muted)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            StatsRow(stats: stats)
        }
        .padding(.horizontal, Space.gutter + 4)
        .padding(.top, Space.g3)
        .padding(.bottom, Space.g2)
    }

    private var stats: [AheadStat] {
        var out = [AheadStat(value: "\(draft.count)", word: draft.count == 1 ? "lift" : "lifts"),
                   AheadStat(value: "\(sets)", word: sets == 1 ? "set" : "sets")]
        if let minutes, (minutes > 0) { out.append(AheadStat(value: "\(minutes)", word: "min")) }
        return out
    }

    /// The sentence, then Routine (grey) and Save (the one white button).
    private var saveFoot: some View {
        VStack(spacing: Space.g2) {
            Text(programDay == nil ? "Start opens this plan, today and next time." : "Start opens this day, each time it comes round.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.muted)
            HStack(spacing: Space.g2) {
                Button {
                    SavedRoutines.save(name: name, lifts: draft)
                    Feel.selection()
                    savedRoutine = true
                } label: {
                    Label(savedRoutine ? "Saved" : "Routine", systemImage: savedRoutine ? "checkmark" : "square.and.arrow.down")
                        .labelStyle(.titleAndIcon)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, Space.g4)
                        .frame(height: 56)
                        .background(Sprint.s2, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .disabled(draft.isEmpty || savedRoutine)
                .accessibilityLabel(savedRoutine ? "Saved to your routines" : "Save as a routine")
                .accessibilityHint("Routines sit on Train under Start from, ready for another day.")
                .accessibilityIdentifier("planSaveRoutine")
                Button {
                    if newPlan {
                        SavedRoutines.save(name: name, lifts: draft)
                    } else if programDay != nil {
                        session.applyProgramEdits(draft, name: name)
                    } else {
                        session.applyEdits(draft, name: name)
                    }
                    Feel.entered()
                    dismiss()
                } label: {
                    Text("Save \(draft.count) \(draft.count == 1 ? "lift" : "lifts")")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Sprint.primary, in: .capsule)
                        .contentShape(.capsule)
                }
                .pressFeel()
                .disabled(draft.isEmpty)
                .opacity(draft.isEmpty ? 0.4 : 1)
                .accessibilityIdentifier("planSave")
            }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g2)
        .padding(.bottom, Space.g2)
        .background(Sprint.bg)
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

    /// The lift, "sets of 8 · 185 lb", the sets stepper and swap.
    private func row(_ lift: Lift) -> some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(lift.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(detail(lift)).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: Space.g1)
            stepper(lift)
            Button { picking = .replace(lift.id) } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Sprint.muted)
                    .frame(width: 30, height: 30)
                    .background(Sprint.s2, in: .circle)
                    .frame(width: 40, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Swap \(lift.name) for another lift")
            .accessibilityIdentifier("planSwap-\(lift.id)")
        }
    }

    /// "sets of 8 · 185 lb", "sets of 10 · 70 lb each", "sets of 12".
    private func detail(_ lift: Lift) -> String {
        let reps = "sets of \(lift.reps)"
        guard lift.equipment.hasWeight, lift.today > 0 else { return reps }
        return "\(reps) · \(lift.weightText(lift.today))"
    }

    /// − 4 +: the sets, the number wide between the keys.
    private func stepper(_ lift: Lift) -> some View {
        HStack(spacing: 0) {
            Button { change(lift, by: -1) } label: {
                Image(systemName: "minus").font(.caption.weight(.bold)).frame(width: 32, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(lift.sets <= 1)
            .accessibilityLabel("One set fewer of \(lift.name)")
            Text("\(lift.sets)")
                .wide(.cell)
                .frame(minWidth: 20)
                .contentTransition(.numericText(value: Double(lift.sets)))
                .accessibilityLabel("\(lift.sets) sets")
            Button { change(lift, by: 1) } label: {
                Image(systemName: "plus").font(.caption.weight(.bold)).frame(width: 32, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(lift.sets >= 12)
            .accessibilityLabel("One more set of \(lift.name)")
        }
        .foregroundStyle(.white)
        .frame(height: 36)
        .background(Color.white.opacity(0.08), in: .capsule)
    }

    private func change(_ lift: Lift, by n: Int) {
        guard let i = draft.firstIndex(where: { $0.id == lift.id }) else { return }
        Feel.selection()
        draft[i] = draft[i].withSets(draft[i].sets + n)
    }
}
