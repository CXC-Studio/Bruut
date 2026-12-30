import SwiftUI

/// A quiet capsule that says what just changed and offers to put it back:
/// "Set 3 removed · Undo". It stands in for a confirm dialog on anything
/// that can be undone, so the change happens at once and a slip costs one
/// tap. White 10% on the page's colour, never the primary: Undo is a way back, not the
/// screen's action. VoiceOver announces it when it appears.
///
/// The owner shows it for a few seconds and takes it away; this view only
/// draws it. Place it just above the thing it belongs to (the logger puts
/// it on top of the dock). With no `action` it only says something: "Couldn’t
/// put it back".
struct UndoToast: View {
    let message: String
    var action: String? = "Undo"
    let onUndo: () -> Void

    var body: some View {
        if let action {
            Button(action: onUndo) { face(action) }
                .pressFeel()
                .accessibilityLabel("\(message). \(action)")
                .accessibilityHint("Puts it back as it was")
                .accessibilityIdentifier("undoToast")
                .onAppear { announce("\(message). \(action) is available.") }
        } else {
            face(nil)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(message)
                .accessibilityIdentifier("undoToast")
                .onAppear { announce(message) }
        }
    }

    private func announce(_ spoken: String) {
        AccessibilityNotification.Announcement(spoken).post()
    }

    private func face(_ action: String?) -> some View {
        HStack(spacing: Space.g2) {
            Text(message)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let action {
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
        }
        .padding(.horizontal, Space.g4)
        .padding(.vertical, Space.g2)
        .frame(minHeight: 40)
        // The page's colour under the white 10%, so it reads over whatever scrolls behind.
        .background {
            ZStack {
                Capsule().fill(Sprint.bg)
                Capsule().fill(Color.white.opacity(0.10))
            }
        }
        .contentShape(MinHitShape())
    }
}

// MARK: - A workout deleted

/// Which foot draws "Workout deleted · Undo". Profile and Done are covers
/// over the tabs, so the one on top has it and no other does. A cover closed
/// before the time is up hands it to the tabs.
nonisolated enum DeletedToastPlace: Equatable, Sendable {
    case tabs, profile, done

    static func top(profile: Bool, done: Bool) -> DeletedToastPlace {
        done ? .done : profile ? .profile : .tabs
    }
}

/// How long the toast stays. Its clock starts when the deleted workout's
/// page has closed: until then the page is still on its way out over it.
nonisolated enum DeletedToastClock {
    static let stays: TimeInterval = 10
    /// "Couldn’t put it back" has nothing to tap.
    static let failedStays: TimeInterval = 5
    /// The page should be gone within a second. If nobody said so by now,
    /// the clock starts anyway, so the toast can't stay for good.
    static let latestClose: TimeInterval = 3

    static func ends(deleted: Date, closed: Date?, stays: TimeInterval = stays) -> Date {
        // A clock set back in between can't shorten it.
        let start = closed.map { max($0, deleted) } ?? deleted.addingTimeInterval(latestClose)
        return start.addingTimeInterval(stays)
    }
}

nonisolated enum DeletedToastWords {
    static func message(failed: Bool) -> String { failed ? "Couldn’t put it back" : "Workout deleted" }
    /// Undo is offered once. After it failed the log has moved on, so a
    /// second try would fail as well.
    static func action(failed: Bool) -> String? { failed ? nil : "Undo" }
}

/// The toast at one of its places: nothing unless a workout was just deleted
/// and this place is the one on top. Its owner animates it on `shownID`.
struct WorkoutDeletedToast: View {
    let place: DeletedToastPlace
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let gone = Self.shown(at: place, session) {
            UndoToast(message: DeletedToastWords.message(failed: gone.failed),
                      action: DeletedToastWords.action(failed: gone.failed)) { session.undoDelete() }
                .id(gone.toastID)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    private static func shown(at place: DeletedToastPlace, _ session: WorkoutSession) -> WorkoutSession.DeletedWorkout? {
        let profile = ProfilePresenter.shared
        guard DeletedToastPlace.top(profile: profile.isShown || profile.staged, done: session.showsDone) == place else { return nil }
        return session.deletedWorkout
    }

    /// Changes when the toast comes, goes or says something else here.
    static func shownID(at place: DeletedToastPlace, _ session: WorkoutSession) -> String? {
        shown(at: place, session)?.toastID
    }
}

#Preview("Undo toast") {
    UndoToast(message: "Set 3 removed") {}
        .padding()
        .background(Sprint.bg)
}
