import SwiftUI

/// A quiet capsule that says what just changed and offers to put it back:
/// "Set 3 removed · Undo". It stands in for a confirm dialog on anything
/// that can be undone, so the change happens at once and a slip costs one
/// tap. White 10% on black, never the primary: Undo is a way back, not the
/// screen's action. VoiceOver announces it when it appears.
///
/// The owner shows it for a few seconds and takes it away; this view only
/// draws it. Place it just above the thing it belongs to (the logger puts
/// it on top of the dock).
struct UndoToast: View {
    let message: String
    var action: String = "Undo"
    let onUndo: () -> Void

    var body: some View {
        Button(action: onUndo) {
            HStack(spacing: Space.g2) {
                Text(message)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text("·")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .accessibilityHidden(true)
                HStack(spacing: Space.g1) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.caption.weight(.bold))
                    Text(action)
                        .font(.footnote.weight(.bold))
                }
                .foregroundStyle(Color.white)
                .fixedSize()
            }
            .padding(.horizontal, Space.g4)
            .padding(.vertical, Space.g2)
            .frame(minHeight: 40)
            // Black under the white 10%, so it reads over whatever scrolls behind.
            .background {
                ZStack {
                    Capsule().fill(Sprint.bg)
                    Capsule().fill(Color.white.opacity(0.10))
                }
            }
            .contentShape(MinHitShape())
        }
        .pressFeel()
        .accessibilityLabel("\(message). \(action)")
        .accessibilityHint("Puts it back as it was")
        .accessibilityIdentifier("undoToast")
        .onAppear {
            let spoken: String = "\(message). \(action) is available."
            AccessibilityNotification.Announcement(spoken).post()
        }
    }
}

#Preview("Undo toast") {
    UndoToast(message: "Set 3 removed") {}
        .padding()
        .background(Sprint.bg)
}
