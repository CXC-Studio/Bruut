import SwiftUI

/// What a note is on: a set of a lift, or the whole workout.
enum NoteTarget: Identifiable, Equatable {
    case onSet(lift: String, index: Int)
    case workout

    var id: String {
        switch self {
        case .onSet(let lift, let index): "set-\(lift)-\(index)"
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
    let onSave: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @FocusState private var focused: Bool

    init(title: String, detail: String?, initial: String?, onSave: @escaping (String?) -> Void) {
        self.title = title
        self.detail = detail
        self.initial = initial ?? ""
        self.onSave = onSave
        _text = State(initialValue: initial ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Color.white)
                        .accessibilityAddTraits(.isHeader)
                    if let detail {
                        Text(detail).tSub().lineLimit(1)
                    }
                }
                Spacer(minLength: Space.g2)
                Button("Cancel") { dismiss() }
                    .buttonStyle(.sprint(.quiet, .small))
                    .accessibilityIdentifier("noteCancel")
            }
            TextField("What to remember next time", text: $text, axis: .vertical)
                .lineLimit(3...6)
                .font(.body)
                .foregroundStyle(Color.white)
                .focused($focused)
                .submitLabel(.done)
                .padding(14)
                .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .accessibilityLabel(title)
                .accessibilityIdentifier("noteField")
                // A note keeps `Notes.limit` characters: the field stops
                // there, so nothing typed is cut off quietly on Save.
                .onChange(of: text) { _, new in
                    if new.count > Notes.limit { text = String(new.prefix(Notes.limit)) }
                }
            if text.count > Notes.limit - 40 {
                Text("\(max(0, Notes.limit - text.count)) characters left")
                    .tSub()
                    .accessibilityIdentifier("noteLeft")
            }
            HStack(spacing: Space.g2) {
                if !initial.isEmpty {
                    Button("Remove note", role: .destructive) {
                        onSave(nil)
                        dismiss()
                    }
                    .buttonStyle(.sprint(.quiet, .medium))
                    .foregroundStyle(Sprint.destructive)
                    .accessibilityIdentifier("noteRemove")
                }
                Spacer(minLength: 0)
                Button("Save") {
                    onSave(Notes.clean(text))
                    dismiss()
                }
                .buttonStyle(.sprint(.primary, .medium))
                .accessibilityIdentifier("noteSave")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g5)
        .onAppear {
            // The screenshot walk shows the sheet as it is, keyboard down.
            if !Motion.uiTesting { focused = true }
        }
        .bruutSheet([.height(300), .medium])
        .accessibilityIdentifier("noteSheet")
    }
}

/// A note as a quiet line under what it's on: the pencil, then the text,
/// at most two lines. Tapping it edits the note.
struct NoteLine: View {
    let text: String
    var lines: Int = 2
    var action: (() -> Void)? = nil

    var body: some View {
        let line = HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "pencil.line")
                .font(.caption.weight(.bold))
                .foregroundStyle(Sprint.muted)
                .accessibilityHidden(true)
            Text(Notes.oneLine(text))
                .font(.footnote.weight(.medium))
                .foregroundStyle(TrainLook.quietInk)
                .lineLimit(lines)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Note: \(text)")
        if let action {
            Button(action: action) { line.contentShape(.rect) }
                .buttonStyle(.plain)
                .accessibilityHint("Edits the note")
        } else {
            line
        }
    }
}
