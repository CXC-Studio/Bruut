import SwiftUI

/// The same stop control works above the keypad, during rest and inside
/// modal sheets. Pin the subject when tapped, even if a timer expires.
struct StopControl: View {
    @Environment(WorkoutSession.self) private var session
    let liftID: String
    var onStop: (() -> Void)? = nil
    @State private var subject: Lift?
    @State private var showing = false

    var body: some View {
        Button {
            subject = session.lifts.first { $0.id == liftID }
            showing = subject != nil
        } label: {
            Text("Stop")
                .font(.subheadline.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .foregroundStyle(.white)
        .accessibilityLabel("Stop exercise")
        .accessibilityHint("Choose whether to stop one exercise or the whole session.")
        .accessibilityIdentifier("stopExercise")
        .confirmationDialog(subject?.name ?? "Stop", isPresented: $showing, titleVisibility: .visible,
                            presenting: subject) { item in
            Button("Stop exercise") {
                session.stopExercise(item.id)
                onStop?()
            }
            Button("Stop workout") {
                session.stopExercise(item.id, pain: true)
                onStop?()
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Keep your completed sets. This exercise won’t earn an increase. Stopping the workout ends logging and coaching for this session.")
        }
    }
}

struct StoppedWorkoutView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var confirmDiscard = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                Text(session.pausedForSafety ? "Stop here" : "\(session.lift.name) stopped")
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                if session.pausedForSafety {
                    Text("Logging, workout cues and increases are off for this session.")
                } else {
                    Text("No increase for this exercise. Your other exercises are unchanged.")
                }
                Text("\(WorkoutSession.countText(sets: session.setsDone, drops: session.dropsDone)) logged")
                if session.hasLoggedWork {
                    Button("Finish and save") { session.finish() }
                        .buttonStyle(.sprint())
                        .accessibilityIdentifier("saveStoppedWorkout")
                    Button("Discard workout", role: .destructive) { confirmDiscard = true }
                        .frame(minHeight: 44)
                } else {
                    Button("End without saving") { session.discard() }
                        .buttonStyle(.sprint())
                }
                if !session.pausedForSafety {
                    Button("Stop workout") {
                        session.stopExercise(session.lift.id, pain: true)
                    }
                    .frame(minHeight: 44)
                    if session.lifts.contains(where: { session.canLog($0.id) }) {
                        Menu("Other exercises") {
                            ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, item in
                                if session.canLog(item.id) {
                                    Button(item.name) { session.select(i) }
                                }
                            }
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
            .padding(.vertical, Space.g5)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .accessibilityIdentifier("stoppedWorkout")
        .confirmationDialog("Discard all completed sets?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { session.discard() }
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// One optional action and a dismissible explanation. The sheet can
/// scroll independently at large text sizes without covering Stop.
struct LiveDecisionRow: View {
    @Environment(WorkoutSession.self) private var session
    let decision: LiveCoach.Decision
    @State private var why = false

    private var message: String {
        decision.advice == .rest ? "Rest timer · \(RestPolicy.duration(decision.restSeconds))" : decision.message
    }

    var body: some View {
        HStack(spacing: Space.g2) {
            Button { why = true } label: {
                Text(message + " Details")
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .accessibilityIdentifier("liveWhy")
            Button { session.reply(.dismissed, to: decision) } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Dismiss for this exercise")
            .accessibilityIdentifier("declineLiveHint")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Space.g3)
        .onAppear { session.markShown(decision) }
        .fullScreenCover(isPresented: $why) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g3) {
                    HeaderCircle(systemName: "xmark", label: "Close") { why = false }
                    Text(message).font(.headline)
                    Text(decision.at.formatted(date: .abbreviated, time: .shortened))
                    Text(decision.reason)
                    if decision.advice == .rest {
                        Button("Add 60 seconds to this timer") {
                            session.addMinute(to: decision)
                            why = false
                        }
                        .frame(minHeight: 44)
                        Button("Restart \(decision.restSeconds)-second timer") {
                            session.reply(.restartedRest, to: decision)
                            why = false
                        }
                        .buttonStyle(.sprint())
                        .accessibilityHint("Restarts only the timer. No set is logged.")
                    }
                    Button("Keep my timer and plan") {
                        session.reply(.dismissed, to: decision)
                        why = false
                    }
                    .frame(minHeight: 44)
                    StopControl(liftID: decision.liftID) { why = false }
                }
                .padding(Space.gutter)
            }
            .bruutBackground()
        }
    }
}

struct ShorterTodaySheet: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let entries = session.shorterCandidates
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("Shorter today").font(.title.bold()).accessibilityAddTraits(.isHeader)
                if entries.isEmpty {
                    Text("No matching sets to shorten. Only unchanged, repeated sets in a routine are eligible.")
                } else {
                    Text("Skip the last set of each exercise below. These exercises won’t earn increases. Your saved routine stays the same.")
                    ForEach(entries, id: \.id) { item in
                        let count = session.sets[item.id]?.count ?? 0
                        Text("\(item.name) · \(count) sets → \(count - 1)")
                    }
                    Text("Undo before logging or editing a set.").font(.footnote)
                    Button("Use \(session.setsTotal - entries.count) sets today") {
                        session.shortenToday(entries.map(\.id))
                        dismiss()
                    }
                    .buttonStyle(.sprint())
                    .accessibilityIdentifier("confirmShorterToday")
                }
                Button("Keep my plan") { dismiss() }
                    .frame(minHeight: 44)
            }
            .padding(Space.gutter)
        }
    }
}
