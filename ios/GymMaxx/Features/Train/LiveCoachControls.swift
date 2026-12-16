import SwiftUI

/// The same end control works above the keypad, during rest and inside
/// modal sheets: end one exercise early, or end the workout. Pin the subject
/// when tapped, even if a timer expires.
struct StopControl: View {
    @Environment(WorkoutSession.self) private var session
    let liftID: String
    var onStop: (() -> Void)? = nil
    @State private var subject: Lift?
    @State private var showing = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button {
            subject = session.lifts.first { $0.id == liftID }
            showing = subject != nil
        } label: {
            Text("End")
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel("End exercise")
        .accessibilityHint("Choose whether to end one exercise or the whole workout.")
        .accessibilityIdentifier("stopExercise")
        .confirmationDialog(subject?.name ?? "End", isPresented: $showing, titleVisibility: .visible,
                            presenting: subject) { item in
            Button("End exercise") {
                session.stopExercise(item.id)
                onStop?()
            }
            Button("End workout") {
                session.stopExercise(item.id, wholeWorkout: true)
                onStop?()
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Your completed sets stay. An exercise you end early won’t earn an increase.")
        }
    }
}

struct StoppedWorkoutView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var type
    @State private var confirmDiscard = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    BruutEyebrow(text: session.title)
                    Text(session.pausedForSafety ? "Workout ended" : "\(HomeLiftName.shown(session.lift.name)) ended")
                        .font(BruutFont.wide(26, type))
                        .foregroundStyle(BruutColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(session.pausedForSafety ? "Save what you did, or discard it."
                         : "No increase for this exercise this time. Your other exercises are unchanged.")
                        .lgrSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    if session.hasLoggedWork { BruutDoneDisc(size: 18) }
                    Text("\(WorkoutSession.countText(sets: session.setsDone, drops: session.dropsDone)) logged")
                        .lgrTitle()
                }
                .accessibilityElement(children: .combine)
                VStack(spacing: 10) {
                    if session.hasLoggedWork {
                        Button { session.finish() } label: { Text("FINISH") }
                            .buttonStyle(BruutRedKeyStyle(height: 56))
                            .accessibilityLabel("Finish and save")
                            .accessibilityIdentifier("saveStoppedWorkout")
                    } else {
                        Button("End without saving") { session.discard() }
                            .buttonStyle(LgrKey.primary())
                    }
                    if !session.pausedForSafety {
                        Button("End workout") {
                            session.stopExercise(session.lift.id, wholeWorkout: true)
                        }
                        .buttonStyle(LgrKey.plain())
                        if session.lifts.contains(where: { session.canLog($0.id) }) {
                            Menu {
                                ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, item in
                                    if session.canLog(item.id) {
                                        Button(item.name) { session.select(i) }
                                    }
                                }
                            } label: {
                                Text("Other exercises")
                                    .font(BruutFont.text(15, .semibold, type))
                                    .foregroundStyle(BruutColor.text)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(Capsule().fill(BruutColor.raised))
                                    .overlay { Capsule().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                            }
                        }
                    }
                    if session.hasLoggedWork {
                        Button("Discard workout", role: .destructive) { confirmDiscard = true }
                            .buttonStyle(BruutKeyStyle(height: 48, ink: BruutColor.redText))
                    }
                }
            }
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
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
    @Environment(\.dynamicTypeSize) private var type

    private var message: String {
        decision.advice == .rest ? "Rest timer · \(RestPolicy.duration(decision.restSeconds))" : decision.message
    }

    var body: some View {
        HStack(spacing: Space.g2) {
            Button { why = true } label: {
                HStack(spacing: 6) {
                    Text(message)
                        .font(BruutFont.text(14, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .multilineTextAlignment(.leading)
                    Text("Why ›")
                        .font(BruutFont.text(14, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(message + " Details")
            .accessibilityIdentifier("liveWhy")
            Button { session.reply(.dismissed, to: decision) } label: {
                Image(systemName: "xmark")
                    .font(BruutFont.text(12, .bold, type))
                    .foregroundStyle(BruutColor.grey2)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss for this exercise")
            .accessibilityIdentifier("declineLiveHint")
        }
        .padding(.horizontal, 12)
        .onAppear { session.markShown(decision) }
        .fullScreenCover(isPresented: $why) {
            LgrPage(title: "Why", back: "Close") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(message)
                        .font(BruutFont.wide(20, type))
                        .foregroundStyle(BruutColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(decision.at.formatted(date: .abbreviated, time: .shortened)).lgrSub()
                    Text(decision.reason)
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous).fill(BruutColor.surface))
                if decision.advice == .rest {
                    Button("Restart \(decision.restSeconds)-second timer") {
                        session.reply(.restartedRest, to: decision)
                        why = false
                    }
                    .buttonStyle(LgrKey.primary())
                    .accessibilityHint("Restarts only the timer. No set is logged.")
                    Button("Add 60 seconds to this timer") {
                        session.addMinute(to: decision)
                        why = false
                    }
                    .buttonStyle(LgrKey.plain())
                }
                Button("Keep my timer and plan") {
                    session.reply(.dismissed, to: decision)
                    why = false
                }
                .buttonStyle(LgrKey.plain())
                HStack {
                    Spacer()
                    StopControl(liftID: decision.liftID) { why = false }
                }
            }
            .environment(session)
        }
    }
}

struct ShorterTodaySheet: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let entries = session.shorterCandidates
        LgrPage(title: "Shorter today", back: "Keep my plan") {
            if entries.isEmpty {
                Text("No matching sets to shorten. Only unchanged, repeated sets in a routine are eligible.")
                    .lgrSub()
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Skip the last set of each exercise below. These exercises won’t earn increases. Your saved routine stays the same.")
                    .lgrSub()
                    .fixedSize(horizontal: false, vertical: true)
                LgrCard {
                    ForEach(entries, id: \.id) { item in
                        let count = session.sets[item.id]?.count ?? 0
                        LgrRowFace(label: HomeLiftName.shown(item.name), detail: "\(count) sets → \(count - 1)", chevron: false)
                    }
                }
                Text("Undo before logging or editing a set.").lgrSub()
                Button("Use \(session.setsTotal - entries.count) sets today") {
                    session.shortenToday(entries.map(\.id))
                    dismiss()
                }
                .buttonStyle(LgrKey.primary())
                .accessibilityIdentifier("confirmShorterToday")
            }
            Button("Keep my plan") { dismiss() }
                .buttonStyle(LgrKey.plain())
        }
    }
}
