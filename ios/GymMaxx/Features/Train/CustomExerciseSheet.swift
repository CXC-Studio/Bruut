import SwiftUI

/// Make a lift of your own, or change one you made (the library's
/// "Create your own lift", or Edit on one of yours): the name, the kit,
/// the muscles it works most and the ones it works some, and whether it's
/// one side at a time. A page in Train's kit with Save docked at the foot.
/// Delete (yours only) takes it off the library; the sets you logged with
/// it stay in your history.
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
    @Environment(\.dynamicTypeSize) private var type
    private let isNew: Bool
    /// Leaves on Save and Delete by itself; false when the page that pushed
    /// it does the leaving (the library, which may close with it).
    private let leaves: Bool

    /// The kits offered, in the library's order, weighted and assisted
    /// bodyweight after plain bodyweight.
    private static let kits: [Equipment] = [.barbell, .dumbbell, .kettlebell, .cable, .machine, .bodyweight, .weighted, .assisted]

    /// A new lift (its name from the search, when there was one), or one of
    /// yours to change.
    init(editing: CustomExercise? = nil, name: String = "", onSaved: @escaping (CustomExercise) -> Void,
         onDeleted: ((String) -> Void)? = nil, leaves: Bool = true) {
        self.leaves = leaves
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
        TrnPage(title: isNew ? "New lift" : "Edit lift", backID: "customCancel") {
            TrnTitle(label: isNew ? "Your own lift" : "Yours", title: draft.name.isEmpty ? (isNew ? "New lift" : "Edit lift") : draft.name)
            nameField
                .padding(.top, 14)
            TrnSection(title: "Done with", bottom: 10)
            chips(Self.kits.map { (raw: $0.rawValue, title: $0.label) }, picked: [kit.rawValue], dimmed: [], id: { "customKit-\($0)" }) { raw in
                guard kit.rawValue != raw else { return }
                Feel.selection()
                draft.kit = raw
            }
            TrnNote(text: kitNote)
                .padding(.top, 10)
            musclesSection(title: "Works most", primary: true)
            musclesSection(title: "Also works", primary: false)
            TrnNote(text: draft.primary.isEmpty ? "Optional." : "Optional. Dim ones are already in Works most. Tap to move one.")
                .padding(.top, 10)
            TrnNote(text: "The muscle map counts a set as 1 for each muscle it works most and ½ for each it also works.")
                .padding(.top, 6)
            TrnSection(title: "How it's done")
            TrnToggleRow(title: "One side at a time", sub: "Logs left and right reps", isOn: $draft.unilateral,
                         id: "customUnilateral", last: !(kit == .dumbbell || kit == .kettlebell))
            if kit == .dumbbell || kit == .kettlebell {
                HStack {
                    Text("Held")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Spacer(minLength: 12)
                    TrnSegmented(options: [(value: 2, title: "A pair"), (value: 1, title: "One")],
                                 selected: draft.hands == 1 ? 1 : 2, id: "customHeld") { draft.hands = $0 }
                        .frame(width: 170)
                }
                .frame(minHeight: 52)
                .padding(.horizontal, TrnMetrics(m: .phone).gutter)
            }
            if !isNew { deleteRow.padding(.top, 28) }
        } foot: {
            VStack(spacing: 8) {
                if let problem {
                    Text(problem.message)
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.redText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("customProblem")
                }
                Button { save() } label: { Text(isNew ? "Save lift" : "Save changes") }
                    .buttonStyle(BruutKeyStyle(height: 54, ink: BruutColor.text))
                    .accessibilityIdentifier("customSave")
            }
        }
        .onAppear {
            if isNew, draft.name.isEmpty, !Motion.uiTesting { naming = true }
        }
        .accessibilityIdentifier("customExerciseSheet")
    }

    private var nameField: some View {
        TextField("Like \u{201C}Landmine Row\u{201D}", text: $draft.name)
            .font(BruutFont.text(17, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .tint(BruutColor.red)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .focused($naming)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BruutColor.surface))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BruutColor.rim, lineWidth: 1) }
            .padding(.horizontal, TrnMetrics(m: .phone).gutter)
            .onChange(of: draft.name) { problem = nil }
            .accessibilityLabel("Name")
            .accessibilityIdentifier("customName")
    }

    /// Chips that wrap: the picked ones white, the dimmed ones taken by the
    /// other list.
    private func chips(_ options: [(raw: String, title: String)], picked: Set<String>, dimmed: Set<String>,
                       id: @escaping (String) -> String, tap: @escaping (String) -> Void) -> some View {
        ObFlow(spacing: 8) {
            ForEach(options, id: \.raw) { option in
                TrnChip(text: option.title, on: picked.contains(option.raw), dim: dimmed.contains(option.raw),
                        id: id(option.raw)) { tap(option.raw) }
                    // Rows sit 40 apart: the 44 pt taps overlap by a hair.
                    .padding(.vertical, type.isAccessibilitySize ? 0 : -6)
            }
        }
        .padding(.horizontal, TrnMetrics(m: .phone).gutter)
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
    private func musclesSection(title: String, primary: Bool) -> some View {
        let picked = Set(primary ? draft.primary : draft.secondary)
        let other = Set(primary ? draft.secondary : draft.primary)
        return VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: title, note: picked.isEmpty ? "" : "\(picked.count)", bottom: 10)
            chips(Muscle.allCases.map { (raw: $0.rawValue, title: $0.name) }, picked: picked, dimmed: other,
                  id: { "customMuscle-\(primary ? "main" : "also")-\($0)" }) { raw in
                guard let m = Muscle(rawValue: raw) else { return }
                Feel.selection()
                toggle(m, primary: primary)
                problem = nil
            }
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

    /// Delete, then a second tap to be sure.
    @ViewBuilder
    private var deleteRow: some View {
        VStack(spacing: 8) {
            if confirmDelete {
                Button {
                    Feel.play(.nope)
                    CustomExercises.delete(id: draft.id)
                    onDeleted?(draft.id)
                    if leaves { dismiss() }
                } label: { Text("Delete this lift") }
                    // A delete in the system's red, never the brand's.
                    .buttonStyle(BruutSecondaryStyle(ink: Color(uiColor: .systemRed)))
                    .accessibilityIdentifier("customDelete")
                TrnNote(text: "Tap again · logged sets stay in your history")
                Button("Keep it") { confirmDelete = false }
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.grey1)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("customDeleteCancel")
            } else {
                Button {
                    Feel.play(.tick)
                    confirmDelete = true
                } label: { Text("Delete lift") }
                    .buttonStyle(BruutKeyStyle(height: 48, ink: BruutColor.grey1))
                    .accessibilityIdentifier("customDelete")
            }
        }
        .padding(.horizontal, TrnMetrics(m: .phone).gutter)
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
        if leaves { dismiss() }
    }
}
