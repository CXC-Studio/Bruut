import SwiftUI

/// What a note is on: a set of a lift, or the whole workout.
enum NoteTarget: Identifiable, Equatable {
    case onSet(lift: String, row: UUID)
    case workout

    var id: String {
        switch self {
        case .onSet(let lift, let row): "set-\(lift)-\(row)"
        case .workout: "workout"
        }
    }
}

/// A note on a set or a workout: the title, one field that grows to a few
/// lines, and Save. Short and dark, at the bottom of the screen, so it
/// never stands between you and the next set. Clearing the field and
/// saving (or Remove) takes the note off.
struct NoteSheet: View {
    /// "Note on set 2", "Workout note".
    let title: String
    /// What it's on: "Bench Press · 102.5 × 5", "Push Day".
    let detail: String?
    let initial: String
    let onSave: (String?) -> Bool
    let stopID: String?
    let draftOnly: Bool
    @State private var stopped = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var text: String
    @State private var failed = false
    @FocusState private var focused: Bool

    init(title: String, detail: String?, initial: String?, stopID: String? = nil, draftOnly: Bool = false, onSave: @escaping (String?) -> Bool) {
        self.title = title
        self.detail = detail
        self.initial = initial ?? ""
        self.onSave = onSave
        self.stopID = stopID
        self.draftOnly = draftOnly
        _text = State(initialValue: initial ?? "")
    }

    private func save(_ value: String?) {
        if onSave(value) { dismiss() }
        else { failed = true }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    LgrBackKey(label: "Cancel") { dismiss() }
                        .padding(.leading, -2)
                        .accessibilityIdentifier("noteCancel")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(BruutFont.wide(20, typeSize))
                            .foregroundStyle(BruutColor.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .accessibilityAddTraits(.isHeader)
                        if let detail {
                            Text(detail).lgrSub().lineLimit(1)
                        }
                    }
                    Spacer(minLength: 8)
                    if let stopID, !stopped {
                        StopControl(liftID: stopID) {
                            focused = false
                            stopped = true
                            if text == initial { dismiss() }
                        }
                    }
                }
                if draftOnly {
                    Text("Draft only while this set is unticked. Ending the workout removes this note unless you completed and logged the set.")
                        .font(BruutFont.text(13, .semibold, typeSize))
                        .foregroundStyle(BruutColor.grey1)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("draftSetNoteWarning")
                }
                if stopID != nil {
                    Text(stopped ? "Stopped. Save your note or cancel to leave it out." : "Notes aren’t monitored. Use End to stop an exercise.")
                        .lgrSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                TextField("What to remember next time", text: $text, axis: .vertical)
                    .lineLimit(3...6)
                    .font(BruutFont.text(17, .medium, typeSize))
                    .foregroundStyle(BruutColor.text)
                    .tint(BruutColor.text)
                    .focused($focused)
                    .submitLabel(.done)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(BruutColor.raised))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(focused ? BruutColor.rim2 : Color.clear, lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                    .accessibilityLabel(title)
                    .accessibilityIdentifier("noteField")
                    // A note keeps `Notes.limit` characters: the field stops
                    // there, so nothing typed is cut off quietly on Save.
                    .onChange(of: text) { _, new in
                        if new.count > Notes.limit { text = String(new.prefix(Notes.limit)) }
                    }
                if text.count > Notes.limit - 40 {
                    Text("\(max(0, Notes.limit - text.count)) characters left")
                        .lgrSub()
                        .accessibilityIdentifier("noteLeft")
                }
                Button("Save") {
                    save(Notes.clean(text))
                }
                .buttonStyle(LgrKey.primary(BruutButton.primaryHeight))
                .accessibilityIdentifier("noteSave")
                if !initial.isEmpty {
                    Button("Remove note", role: .destructive) {
                        save(nil)
                    }
                    .buttonStyle(BruutKeyStyle(height: 48, ink: BruutColor.redText))
                    .accessibilityIdentifier("noteRemove")
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, LgrLook.gutter)
            .padding(.top, 8)
        }
        .scrollIndicators(.hidden)
        .background(BruutColor.page)
        .onAppear {
            // The screenshot walk shows the sheet as it is, keyboard down.
            if !Motion.uiTesting { focused = true }
        }
        .alert("Note not saved", isPresented: $failed) {
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("Try saving again or copy your text. A failed save can leave this edit in the open workout. Closing the editor won’t undo it.")
        }
        .bruutSheet([.medium, .large])
        .accessibilityIdentifier("noteSheet")
    }
}

/// A note as a quiet line under what it's on: the pencil, then the text,
/// at most two lines. Tapping it edits the note.
struct NoteLine: View {
    let text: String
    var lines: Int = 2
    /// Its colour on a logged, green row.
    var ink: Color? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        let line = HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "pencil.line")
                .font(.caption.weight(.bold))
                .foregroundStyle(ink ?? BruutColor.grey2)
                .accessibilityHidden(true)
            Text(Notes.oneLine(text))
                .font(.footnote.weight(.medium))
                .foregroundStyle(ink ?? TrainLook.quietInk)
                .lineLimit(lines)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Note: \(text)")
        if let action {
            Button(action: action) { line.contentShape(.rect) }
                .buttonStyle(BruutPressStyle())
                .accessibilityHint("Edits the note")
        } else {
            line
        }
    }
}
