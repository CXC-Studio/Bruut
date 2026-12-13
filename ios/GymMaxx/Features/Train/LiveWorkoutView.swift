import SwiftUI

/// The whole workout at a glance, opened from the workout line (name and
/// clock) under the logger's top bar: the workout's name, then one board
/// with "Under way" and the running time in its header, one segment per
/// lift, and every lift as a row with when it started and the one you're
/// on. Back to the lift is the one primary action; Pause sits beside it.
struct LiveWorkoutView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var confirmEnd = false
    @State private var adding = false
    @State private var picked = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack {
                IconButton(systemName: "chevron.down", label: "Back to the logger") { dismiss() }
                Spacer()
                if !session.isEmptyWorkout { StopControl(liftID: session.stopCandidate) { dismiss() } }
                IconButton(systemName: "xmark", label: "End workout") { confirmEnd = true }
                    .accessibilityIdentifier("endFromLive")
            }
            .padding(.top, Space.g2)

            ScrollView {
                VStack(alignment: .leading, spacing: Space.g4) {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Text(Motion.uiTesting ? "Monday · week 4" : Day.today).tCap()
                        Text(session.title)
                            .font(.displayScreen)
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .accessibilityAddTraits(.isHeader)
                    }
                    LiveBoard(adding: $adding) { i in
                        session.select(i)
                        dismiss()
                    }
                }
                .padding(.bottom, Space.g2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)

            HStack(spacing: Space.g2) {
                Button {
                    Feel.selection()
                    Motion.perform(Motion.settle, reduceMotion: reduceMotion) { session.togglePause() }
                } label: {
                    Label(session.isPaused ? "Resume" : "Pause", systemImage: session.isPaused ? "play.fill" : "pause.fill")
                        .contentTransition(.symbolEffect(.replace))
                        .minimumScaleFactor(0.8)
                }
                .buttonStyle(.sprint(.secondary, .large))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("pauseWorkout")
                Button { dismiss() } label: {
                    Label("Back to \(shortName)", systemImage: "dumbbell.fill")
                        .minimumScaleFactor(0.8)
                }
                .buttonStyle(.sprint(.primary, .large))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("backToLift")
            }
            .padding(.bottom, Space.g2)
        }
        .padding(.horizontal, Space.gutter)
        .bruutBackground()
        .sheet(isPresented: $adding, onDismiss: { if picked { dismiss() } }) {
            ExerciseLibraryView { e in
                session.addLift(e)
                picked = true
            }
        }
        // The same choices as the logger's Finish: save what's ticked, throw
        // the whole workout away, or carry on. Nothing ticked, nothing to save.
        .confirmationDialog(session.finishTitle, isPresented: $confirmEnd, titleVisibility: .visible) {
            if session.hasLoggedWork {
                Button("Finish and save") { dismiss(); session.finish() }
            }
            Button("Discard workout", role: .destructive) { dismiss(); session.discard() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text(session.finishMessage)
        }
    }

    /// "Cable Fly" reads better as "Fly" on a button.
    private var shortName: String {
        let words = session.lift.name.split(separator: " ")
        return words.count > 2 ? String(words.last ?? "") : session.lift.name
    }
}

/// The workout on one board: "Under way" (or "Paused") and the clock in the
/// header, one segment per lift with how far along it is, then every lift
/// as a row (tap one to go to it) and Add a lift at the foot.
private struct LiveBoard: View {
    @Environment(WorkoutSession.self) private var session
    @Binding var adding: Bool
    let pick: (Int) -> Void

    init(adding: Binding<Bool>, pick: @escaping (Int) -> Void) {
        _adding = adding
        self.pick = pick
    }

    var body: some View {
        let anyRecord = !session.recoveryConflict && !session.newRecords.isEmpty
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text(session.isPaused ? "Paused" : "Under way").boardTag()
            } trailing: {
                HStack(spacing: 4) {
                    if session.isPaused {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Sprint.muted)
                            .accessibilityHidden(true)
                    }
                    WorkoutClock()
                        .font(.numeralStat)
                        .foregroundStyle(session.isPaused ? Sprint.muted : Color.white)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: Space.g2) {
                LiftSegments()
                HStack {
                    Text("Lift \(session.liftIndex + 1) of \(session.lifts.count)")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(session.minutesLeft > 0 ? "About \(session.minutesLeft) min left" : "Last set").tCap()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            BoardRule()

            ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, lift in
                Button { pick(i) } label: {
                    LiveLiftRow(lift: lift, index: i, markSlot: anyRecord)
                }
                .pressFeel()
                .accessibilityIdentifier("live-\(lift.id)")
            }
            Button { adding = true } label: {
                QuietButton(title: "Add a lift", icon: "plus")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g2)
            .accessibilityIdentifier("addLift")
        }
        .boardCard()
    }
}

/// One bar segment per lift: green for what's done, white for the lift
/// you're on, white 12% still to come.
private struct LiftSegments: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, lift in
                let sets = session.sets[lift.id] ?? []
                let part: CGFloat = sets.isEmpty ? 0 : CGFloat(sets.filter(\.done).count) / CGFloat(sets.count)
                let now = (i == session.liftIndex) && (part < 1)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(now ? Color.white : Sprint.done)
                            .frame(width: geo.size.width * (now ? max(part, 0.08) : part))
                    }
                }
                .frame(height: 6)
            }
        }
        .animation(Motion.glide, value: session.setsDone)
        .accessibilityElement()
        .accessibilityLabel("Lift \(session.liftIndex + 1) of \(session.lifts.count)")
    }
}

/// A lift of the workout as the kit's lift row: its thumbnail and name,
/// the set it's on (or its sets × reps) and when it started, the top weight
/// so far, a green tick once it's done and the gold plate on a record.
private struct LiveLiftRow: View {
    @Environment(WorkoutSession.self) private var session
    let lift: Lift
    let index: Int
    /// Some lift set a record: every row keeps room for the plate.
    let markSlot: Bool

    private var done: Bool { session.isLiftDone(lift.id) }
    private var now: Bool { index == session.liftIndex && !done }
    private var sets: [SetEntry] { session.sets[lift.id] ?? [] }
    private var record: Bool { session.canLog(lift.id) && session.newRecords.contains(lift.name) }

    var body: some View {
        LiftRow(name: lift.name, glyph: lift.glyph, scheme: scheme, weight: weight,
                done: done, record: record, markSlot: markSlot,
                divider: index < session.lifts.count - 1,
                spoken: spoken)
            .accessibilityValue(!session.canLog(lift.id) ? "Stopped" : done ? "Done" : now ? "Now" : "To do")
    }

    /// "Set 2 of 4 · now", or "4 × 10 · 12:40" with when it started.
    private var scheme: String {
        guard session.canLog(lift.id) else { return "Stopped" }
        if now {
            let next = (sets.firstIndex { !$0.done } ?? 0) + 1
            return "Set \(next) of \(sets.count) · now"
        }
        // The sets it has today: added sets count, removed ones don't.
        let same = sets.allSatisfy { $0.reps == sets.first?.reps && ($0.repsRight ?? $0.reps) == $0.reps }
        let base = same ? "\(sets.count) × \(sets.first?.reps ?? lift.reps)" : "\(sets.count) sets"
        if let started = session.startOffset(of: lift.id) { return "\(base) · \(started)" }
        return base
    }

    /// The heaviest set ticked so far, else today's weight.
    private var top: Int {
        let logged = sets.filter(\.done)
        return WorkoutSession.topSet(logged, lift: lift)?.weight ?? sets.first?.weight ?? lift.today
    }

    private var weight: String {
        switch lift.equipment {
        case .bodyweight: return "BW"
        case .weighted: return top > 0 ? "+\(Units.number(top))" : "BW"
        default: return top > 0 ? Units.number(top) : "–"
        }
    }

    private var spoken: String {
        let tag = record ? ", Record" : ""
        return "\(lift.name)\(tag), \(scheme), \(lift.equipment.hasWeight ? lift.weightText(top) : "body weight")"
    }
}
