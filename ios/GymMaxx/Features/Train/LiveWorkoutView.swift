import SwiftUI

/// The whole workout at a glance, opened from the workout line (name and
/// clock) under the logger's top bar:
/// a Live pill with the running time, one segment per lift, and a
/// checklist with when each lift started and the one you're on.
struct LiveWorkoutView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var confirmEnd = false
    @State private var adding = false
    @State private var picked = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack {
                IconButton(systemName: "chevron.down", label: "Back to the logger") { dismiss() }
                Spacer()
                LivePill()
                Spacer()
                IconButton(systemName: "xmark", label: "End workout") { confirmEnd = true }
                    .accessibilityIdentifier("endFromLive")
            }
            .padding(.top, Space.g2)

            VStack(alignment: .leading, spacing: Space.g1) {
                Text(Motion.uiTesting ? "Monday · week 4" : Day.today).tCap()
                Text(session.title).tXL()
            }

            VStack(alignment: .leading, spacing: Space.g2) {
                LiftSegments()
                HStack {
                    Text("Lift \(session.liftIndex + 1) of \(session.lifts.count)").font(.caption.weight(.semibold))
                    Spacer()
                    Text(session.minutesLeft > 0 ? "About \(session.minutesLeft) min left" : "Last set").tCap()
                }
            }

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, lift in
                        Button {
                            session.select(i)
                            dismiss()
                        } label: {
                            LiveLiftRow(lift: lift, index: i, last: i == session.lifts.count - 1)
                        }
                        .pressFeel()
                        .accessibilityIdentifier("live-\(lift.id)")
                    }
                    Button { adding = true } label: {
                        Label("Add a lift", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Sprint.coral)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("addLift")
                }
            }
            .scrollIndicators(.hidden)

            HStack(spacing: Space.g2) {
                Button { Motion.perform(Motion.settle, reduceMotion: reduceMotion) { session.togglePause() } } label: {
                    Label(session.isPaused ? "Resume" : "Pause", systemImage: session.isPaused ? "play.fill" : "pause.fill")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(PillButton(fill: Sprint.s2, ink: .white))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("pauseWorkout")
                Button { dismiss() } label: {
                    Label("Back to \(shortName)", systemImage: "dumbbell.fill")
                }
                .buttonStyle(PillButton(fill: Sprint.coral, ink: Sprint.coralInk))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("backToLift")
            }
            .padding(.bottom, Space.g2)
        }
        .padding(.horizontal, Space.gutter)
        .background(Sprint.bg)
        .sensoryFeedback(.selection, trigger: session.isPaused)
        .sheet(isPresented: $adding, onDismiss: { if picked { dismiss() } }) {
            ExerciseLibraryView { e in
                session.addLift(e)
                picked = true
            }
        }
        // The same choices as the logger's Finish: save what's ticked, throw
        // the whole workout away, or carry on. Nothing ticked, nothing to save.
        .confirmationDialog(session.finishTitle, isPresented: $confirmEnd, titleVisibility: .visible) {
            if session.setsDone > 0 {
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

/// Live dot, the word and the clock, on glass.
private struct LivePill: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var beat = false

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(session.isPaused ? Sprint.muted : Sprint.coral)
                .frame(width: 8, height: 8)
                .background {
                    Circle().stroke(Sprint.coral.opacity(beat ? 0 : 0.6), lineWidth: 2)
                        .scaleEffect(beat ? 2.6 : 1)
                }
            Text(session.isPaused ? "Paused" : "Live").font(.footnote.weight(.semibold))
            WorkoutClock()
                .font(.numeral(19))
                .frame(minWidth: 44, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .frame(height: 36)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .combine)
        // The live beat keeps its own slow, looping timing (off under Reduce
        // Motion): it marks a running workout, so it isn't a motion token.
        .onAppear {
            guard !reduceMotion, !Motion.uiTesting else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { beat = true }
        }
        .onChange(of: session.isPaused) { _, paused in
            if paused { beat = false } else if !reduceMotion && !Motion.uiTesting {
                withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { beat = true }
            }
        }
    }
}

/// One bar segment per lift: done, now, or still to come.
private struct LiftSegments: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, lift in
                GeometryReader { geo in
                    let sets = session.sets[lift.id] ?? []
                    let part = sets.isEmpty ? 0 : CGFloat(sets.filter(\.done).count) / CGFloat(sets.count)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Sprint.s3)
                        Capsule().fill(Sprint.coral)
                            .frame(width: geo.size.width * (i == session.liftIndex ? max(part, 0.08) : part))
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

private struct LiveLiftRow: View {
    @Environment(WorkoutSession.self) private var session
    let lift: Lift
    let index: Int
    let last: Bool

    private var done: Bool { session.isLiftDone(lift.id) }
    private var now: Bool { index == session.liftIndex && !done }
    private var sets: [SetEntry] { session.sets[lift.id] ?? [] }

    var body: some View {
        HStack(spacing: Space.g3) {
            mark
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(lift.name).font(.subheadline.weight(.semibold))
                        .foregroundStyle(done || now ? Color.white : Sprint.muted)
                    if session.newRecords.contains(lift.name) {
                        RecordTag()
                    }
                }
                Text(detail).tSub()
            }
            Spacer(minLength: 0)
            Text(now ? "now" : session.startOffset(of: lift.id) ?? "")
                .font(.caption.weight(.semibold)).monospacedDigit()
                .foregroundStyle(now ? Sprint.coral : Sprint.faint)
        }
        .frame(minHeight: 52)
        .overlay(alignment: .bottom) { if !last { Rectangle().fill(Sprint.line).frame(height: 1) } }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : now ? "Now" : "To do")
    }

    private var detail: String {
        let top = sets.filter(\.done).map(\.weight).max() ?? lift.today
        if now {
            let next = (sets.firstIndex { !$0.done } ?? 0) + 1
            return "Set \(next) of \(sets.count) · \(top)"
        }
        // The sets it has today: added sets count, removed ones don't.
        return "\(sets.count) × \(lift.reps) · \(top)"
    }

    @ViewBuilder private var mark: some View {
        if done {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(Sprint.coralInk)
                .frame(width: 24, height: 24)
                .background(Sprint.coral, in: .circle)
                .transition(.scale.combined(with: .opacity))
        } else if now {
            ProgressView()
                .progressViewStyle(.circular)
                .controlSize(.mini)
                .tint(Sprint.coral)
                .frame(width: 24, height: 24)
                .overlay(Circle().stroke(Sprint.s3, lineWidth: 2.5))
        } else {
            Circle().stroke(Sprint.s3, lineWidth: 2).frame(width: 24, height: 24)
        }
    }
}

/// Big round-ended buttons used on Live and Done.
struct PillButton: ButtonStyle {
    var fill: Color
    var ink: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.display(19, .heavy))
            .textCase(.uppercase)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(fill, in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.snap, value: configuration.isPressed)
    }
}
