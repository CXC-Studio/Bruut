import SwiftUI

/// Make a lift of your own, or change one you made (the library's
/// "Create your own lift", or Edit on one of yours): the name, the kit,
/// the muscles it works most and the ones it works some, and whether it's
/// one side at a time. Flat boards like Settings, the white Save at the
/// foot. Delete (yours only) takes it off the library; the sets you logged
/// with it stay in your history.
struct CustomExerciseSheet: View {
    /// Saved: the lift as it was kept.
    let onSaved: (CustomExercise) -> Void
    /// Deleted: its id.
    var onDeleted: ((String) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var draft: CustomExercise
    @State private var problem: CustomExercises.Problem?
    @State private var confirmDelete = false
    @FocusState private var naming: Bool
    private let isNew: Bool

    /// The kits offered, in the library's order, weighted and assisted
    /// bodyweight after plain bodyweight.
    private static let kits: [Equipment] = [.barbell, .dumbbell, .kettlebell, .cable, .machine, .bodyweight, .weighted, .assisted]

    /// A new lift (its name from the search, when there was one), or one of
    /// yours to change.
    init(editing: CustomExercise? = nil, name: String = "", onSaved: @escaping (CustomExercise) -> Void,
         onDeleted: ((String) -> Void)? = nil) {
        self.onSaved = onSaved
        self.onDeleted = onDeleted
        isNew = editing == nil
        var start = editing ?? CustomExercise(id: CustomExercise.newID(), name: name, kit: Equipment.barbell.rawValue, primary: [])
        // The screenshot walk's sheet, filled in as someone would.
        if editing == nil, ScreenStage.screen == "customExercise" {
            start.primary = [Muscle.upperback.rawValue, Muscle.lats.rawValue]
            start.secondary = [Muscle.biceps.rawValue, Muscle.reardelts.rawValue]
        }
        _draft = State(initialValue: start)
    }

    private var kit: Equipment { draft.equipment }

    var body: some View {
        VStack(spacing: 0) {
            top
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g3) {
                    nameBoard
                    kitBoard
                    musclesBoard(title: "Works most", foot: nil, primary: true)
                    musclesBoard(title: "Also works", foot: "Optional. The muscle map counts a set as 1 for each muscle it works most and ½ for each it also works.", primary: false)
                    howBoard
                    if !isNew { deleteRow }
                }
                .padding(.horizontal, Space.gutter)
                .padding(.bottom, Space.g8)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Sprint.bg)
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .onAppear {
            if isNew, draft.name.isEmpty, !Motion.uiTesting { naming = true }
        }
        .bruutSheet([.large])
        .accessibilityIdentifier("customExerciseSheet")
    }

    /// "New lift" or "Edit lift", and the × to leave without saving.
    private var top: some View {
        HStack {
            Text(isNew ? "New lift" : "Edit lift")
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
            .accessibilityIdentifier("customCancel")
        }
        .padding(.horizontal, Space.gutter + 4)
        .padding(.top, Space.g4)
        .padding(.bottom, Space.g3)
    }

    private var nameBoard: some View {
        BoardGroup(title: "Name") {
            TextField("Like \u{201C}Landmine Row\u{201D}", text: $draft.name)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.white)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($naming)
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .onChange(of: draft.name) { problem = nil }
                .accessibilityLabel("Name")
                .accessibilityIdentifier("customName")
        }
    }

    /// Every kit as a chip, the picked one white.
    private var kitBoard: some View {
        BoardGroup(title: "Done with", foot: kitNote) {
            ObFlow(spacing: 6) {
                ForEach(Self.kits) { e in
                    Chip(title: e.label, selected: kit == e) {
                        guard kit != e else { return }
                        Feel.selection()
                        draft.kit = e.rawValue
                    }
                    .accessibilityIdentifier("customKit-\(e.rawValue)")
                }
            }
            .padding(14)
        }
    }

    /// What the kit means for logging.
    private var kitNote: String {
        switch kit {
        case .bodyweight: "Logs reps only."
        case .weighted: "Logs the weight you add to your body weight."
        case .assisted: "Logs how much help the machine or band gives."
        case .dumbbell, .kettlebell: draft.hands == 2 && !draft.unilateral ? "Logs the weight of one, per hand." : "Logs the weight of the one you hold."
        default: "Logs the weight on it."
        }
    }

    /// The map's muscles as chips. A muscle is primary or secondary, not both.
    private func musclesBoard(title: String, foot: String?, primary: Bool) -> some View {
        let picked = Set(primary ? draft.primary : draft.secondary)
        let other = Set(primary ? draft.secondary : draft.primary)
        return BoardGroup(title: title, foot: foot) {
            ObFlow(spacing: 6) {
                ForEach(Muscle.allCases) { m in
                    Chip(title: m.name, selected: picked.contains(m.rawValue), small: true) {
                        Feel.selection()
                        toggle(m, primary: primary)
                        problem = nil
                    }
                    .opacity(other.contains(m.rawValue) ? 0.45 : 1)
                    .accessibilityIdentifier("customMuscle-\(primary ? "main" : "also")-\(m.rawValue)")
                }
            }
            .padding(14)
        }
    }

    private func toggle(_ m: Muscle, primary: Bool) {
        let raw = m.rawValue
        if primary {
            if draft.primary.contains(raw) { draft.primary.removeAll { $0 == raw } } else { draft.primary.append(raw) }
            draft.secondary.removeAll { $0 == raw }
        } else {
            if draft.secondary.contains(raw) { draft.secondary.removeAll { $0 == raw } } else { draft.secondary.append(raw) }
            draft.primary.removeAll { $0 == raw }
        }
    }

    /// One side at a time, and for dumbbells and bells, a pair or one.
    private var howBoard: some View {
        BoardGroup(title: "How it's done") {
            BoardToggleRow(title: "One side at a time", sub: "Logs left and right reps", isOn: $draft.unilateral,
                           divider: kit == .dumbbell || kit == .kettlebell)
                .accessibilityIdentifier("customUnilateral")
            if kit == .dumbbell || kit == .kettlebell {
                BoardControlRow(title: "Held", divider: false) {
                    SegmentedTrack(options: [2, 1], selected: draft.hands == 1 ? 1 : 2,
                                   title: { $0 == 2 ? "A pair" : "One" }, label: "Held") { draft.hands = $0 }
                        .frame(width: 150)
                }
            }
        }
    }

    private var deleteRow: some View {
        VStack(spacing: 8) {
            Button {
                if confirmDelete {
                    CustomExercises.delete(id: draft.id)
                    onDeleted?(draft.id)
                    dismiss()
                } else { confirmDelete = true }
            } label: {
                Text(confirmDelete ? "Tap again to delete" : "Delete lift").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(confirmDelete ? Color.black : Color.white)
                    .background(confirmDelete ? TrainKit.red : TrainKit.key, in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain).accessibilityIdentifier("customDelete")
            if confirmDelete {
                Text("Logged sets stay in your history.").font(.footnote)
                Button("Cancel") { confirmDelete = false }.frame(minHeight: 44)
            }
        }
    }

    /// What's missing, then Save.
    private var foot: some View {
        VStack(spacing: Space.g2) {
            if let problem {
                Text(problem.message)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.amber)
                    .accessibilityIdentifier("customProblem")
            }
            Button(isNew ? "Save lift" : "Save changes") { save() }
                .buttonStyle(.sprint(.primary, .large))
                .accessibilityIdentifier("customSave")
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g2)
        .padding(.bottom, Space.g3)
        .background(Sprint.bg)
    }

    private func save() {
        if let p = CustomExercises.problem(with: draft) {
            problem = p
            Feel.error()
            return
        }
        guard let kept = CustomExercises.save(draft) else {
            problem = .taken
            Feel.error()
            return
        }
        Feel.entered()
        onSaved(kept)
        dismiss()
    }
}
