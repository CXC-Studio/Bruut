import SwiftUI

/// Today's plan before you start: drag to reorder, swipe or tap minus to
/// remove, change the sets, swap a lift for another from the library, add
/// lifts, rename it, and save it as a routine. Save makes it the plan Start
/// opens, now and next time. On a program's day it edits that day instead:
/// the change keeps for each time the day comes round, and a swapped lift
/// keeps its place's sets, reps and rest.
struct PlanEditorSheet: View {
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

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Workout name", text: $name)
                        .font(.subheadline.weight(.semibold))
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("planName")
                } footer: {
                    Text("\(draft.count) \(draft.count == 1 ? "lift" : "lifts") · \(sets) \(sets == 1 ? "set" : "sets")")
                }
                .listRowBackground(Sprint.s1)

                Section {
                    ForEach(draft) { lift in row(lift) }
                        .onMove { from, to in draft.move(fromOffsets: from, toOffset: to) }
                        .onDelete { offsets in
                            guard draft.count - offsets.count >= 1 else { return }
                            draft.remove(atOffsets: offsets)
                        }
                    Button { picking = .add } label: {
                        Label("Add a lift", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityIdentifier("planAddLift")
                } header: {
                    Text("Lifts, in order")
                } footer: {
                    Text(liftsFooter)
                }
                .listRowBackground(Sprint.s1)

                Section {
                    Button {
                        SavedRoutines.save(name: name, lifts: draft)
                        Feel.selection()
                        savedRoutine = true
                    } label: {
                        Label(savedRoutine ? "Saved to your routines" : "Save as a routine",
                              systemImage: savedRoutine ? "checkmark" : "square.and.arrow.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(savedRoutine ? Sprint.done : .white)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .disabled(draft.isEmpty || savedRoutine)
                    .accessibilityIdentifier("planSaveRoutine")
                } footer: {
                    Text("Routines sit on Train under Start from, ready for another day.")
                }
                .listRowBackground(Sprint.s1)
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(Sprint.bg)
            .navigationTitle("Edit today")
            .navigationBarTitleDisplayMode(.inline)
            // A form sheet (design-system.md §3): Cancel on the leading
            // side, no trailing Done, and the save as the coral primary at
            // the foot.
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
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
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let today = session.today
            if !session.isActive, today.ownDays {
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

    /// The one coral action: saves the plan Start opens, now and next time.
    private var saveFoot: some View {
        Button("Save \(draft.count) \(draft.count == 1 ? "lift" : "lifts")") {
            if programDay != nil {
                session.applyProgramEdits(draft, name: name)
            } else {
                session.applyEdits(draft, name: name)
            }
            Feel.entered()
            dismiss()
        }
        .buttonStyle(.sprint(.primary))
        .disabled(draft.isEmpty)
        .opacity(draft.isEmpty ? 0.4 : 1)
        .accessibilityIdentifier("planSave")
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

    private func row(_ lift: Lift) -> some View {
        HStack(spacing: Space.g3) {
            LiftThumb(name: lift.name, glyph: lift.glyph, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(lift.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text("\(lift.sets) × \(lift.reps)").font(.footnote.weight(.medium)).foregroundStyle(Sprint.muted).monospacedDigit()
            }
            Spacer(minLength: Space.g1)
            stepper(lift)
            Button { picking = .replace(lift.id) } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Swap \(lift.name) for another lift")
            .accessibilityIdentifier("planSwap-\(lift.id)")
        }
    }

    private func stepper(_ lift: Lift) -> some View {
        HStack(spacing: 0) {
            Button { change(lift, by: -1) } label: {
                Image(systemName: "minus").font(.system(size: 12, weight: .bold)).frame(width: 34, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(lift.sets <= 1)
            .accessibilityLabel("One set fewer of \(lift.name)")
            Button { change(lift, by: 1) } label: {
                Image(systemName: "plus").font(.system(size: 12, weight: .bold)).frame(width: 34, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(lift.sets >= 12)
            .accessibilityLabel("One more set of \(lift.name)")
        }
        .foregroundStyle(.white)
        .background(Color.white.opacity(0.08), in: .capsule)
    }

    private func change(_ lift: Lift, by n: Int) {
        guard let i = draft.firstIndex(where: { $0.id == lift.id }) else { return }
        Feel.selection()
        draft[i] = draft[i].withSets(draft[i].sets + n)
    }
}
