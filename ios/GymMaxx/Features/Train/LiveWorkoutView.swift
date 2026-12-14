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
                IconButton(systemName: "xmark", label: "Back to the logger") { dismiss() }
                Spacer()
                if !session.isEmptyWorkout { StopControl(liftID: session.stopCandidate) { dismiss() } }
                Button("Finish") { confirmEnd = true }.frame(minHeight: 44)
                    .accessibilityIdentifier("endFromLive")
            }
            .padding(.top, Space.g2)

            ScrollView {
                VStack(alignment: .leading, spacing: Space.g4) {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Text(Day.header(session.startedAt ?? .now)).tCap()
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
        .fullScreenCover(isPresented: $adding, onDismiss: { if picked { dismiss() } }) {
            ExerciseLibraryView { e in
                session.addLift(e)
                picked = true
            }
        }
        .fullScreenCover(isPresented: $confirmEnd) { LoggerFinishPage() }
        .onChange(of: session.historySaveFailed) { _, failed in
            if failed { dismiss() }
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
                    LiveLiftRow(lift: lift, index: i)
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

    private var done: Bool { LoggerLayout.finished(sets, drops: session.drops[lift.id] ?? [], skipped: session.skipped.contains(lift.id)) }
    private var now: Bool { index == session.liftIndex && !done }
    private var sets: [SetEntry] { session.sets[lift.id] ?? [] }
    private var record: Bool { session.canLog(lift.id) && session.newRecords.contains(lift.name) }

    var body: some View {
        LoggerLiftResult(name: lift.name, glyph: lift.glyph, scheme: scheme, weight: weight,
                         unit: CompletionReport.unit(lift), done: done, record: record)
            .overlay(alignment: .bottom) { if index < session.lifts.count - 1 { BoardRule() } }
            .accessibilityLabel(spoken)
            .accessibilityValue(!session.canLog(lift.id) ? "Stopped" : done ? "Done" : now ? "Now" : "To do")
    }

    /// "Set 2 of 4 · now", or "4 × 10 · 12:40" with when it started.
    private var scheme: String {
        guard session.canLog(lift.id) else { return "Stopped" }
        if session.skipped.contains(lift.id) { return "Skipped" }
        if !done && sets.allSatisfy(\.done) { return "Drop set left" }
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


/// Shared by the live overview and the saved receipt. Keep units beside
/// the number and enough height for a second line on compact phones.
struct LoggerLiftResult: View {
    let name: String
    let glyph: EquipmentGlyph.Kind
    let scheme: String
    let weight: String
    var unit: String?
    var done = false
    var record = false

    private var detail: String {
        guard let unit, !unit.isEmpty else { return scheme }
        return scheme + " · " + (unit == "each" ? "each hand" : unit)
    }

    var body: some View {
        HStack(spacing: 12) {
            LiftThumb(name: name, glyph: glyph, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                if !detail.isEmpty { Text(detail).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !weight.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(weight).font(.custom(AheadFont.bold, size: 16, relativeTo: .callout))
                        .foregroundStyle(record ? Sprint.gold : Color.white)
                    if weight != "BW" && weight != "–" {
                        Text(Units.current.symbol).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.75)
            }
            if done { Image(systemName: "checkmark").foregroundStyle(Sprint.green) }
        }
        .multilineTextAlignment(.leading).padding(.horizontal, 14)
        .frame(minHeight: 64).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The confirmation uses the live session, including edits arriving from
/// the lock screen while this page is open. Only the session commits data.
struct LoggerFinishPage: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var discard = false

    private var pendingDrops: Int {
        session.lifts.filter { !session.skipped.contains($0.id) }.reduce(0) { count, lift in
            count + (session.drops[lift.id] ?? []).filter { !$0.done }.count
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                HeaderCircle(systemName: "xmark", label: "Back to the logger") { dismiss() }
                Spacer()
                if let end = session.restEndsAt {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text("REST \(max(0, end.timeIntervalSince(context.date)).clock)")
                            .font(.caption.bold()).monospacedDigit().foregroundStyle(Sprint.steelInk)
                    }
                }
                if !session.isEmptyWorkout {
                    StopControl(liftID: session.stopCandidate) { dismiss() }
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(session.title.uppercased()).font(LoggerStyle.caps).foregroundStyle(Sprint.muted)
                    Text(session.finishTitle)
                        .font(.custom(AheadFont.bold, size: 28, relativeTo: .title)).tracking(-1.12)
                        .accessibilityAddTraits(.isHeader)
                    Text(session.finishMessage).font(.subheadline).foregroundStyle(Sprint.muted)
                    HStack(spacing: 8) {
                        stat("\(session.setsDone)", "Sets")
                        stat(Units.total(session.volume), "Volume · \(Units.current.symbol)")
                    }
                    if session.setsOpen > 0 || pendingDrops > 0 {
                        Text("LEFT OUT").font(LoggerStyle.caps).foregroundStyle(Sprint.muted)
                        VStack(spacing: 0) {
                            ForEach(session.lifts, id: \.id) { lift in
                                let left = (session.sets[lift.id] ?? []).filter { !$0.done }.count
                                let drops = (session.drops[lift.id] ?? []).filter { !$0.done }.count
                                if !session.skipped.contains(lift.id), left > 0 || drops > 0 {
                                    HStack {
                                        Text(lift.name)
                                        Spacer()
                                        Text(WorkoutSession.countText(sets: left, drops: drops)).foregroundStyle(Sprint.muted)
                                    }
                                    .frame(minHeight: 52)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity)
                        .background(LoggerStyle.card, in: .rect(cornerRadius: 22))
                        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(LoggerStyle.line) }
                    }
                    Button { discard = true } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Discard this workout")
                                Text("Nothing will be saved.").font(.caption).foregroundStyle(Sprint.muted)
                            }
                            Spacer()
                            Text("Discard")
                            Image(systemName: "chevron.right")
                        }
                        .padding(16)
                        .background(LoggerStyle.card, in: .rect(cornerRadius: 22))
                        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(LoggerStyle.line) }
                    }
                    .accessibilityIdentifier("discardWorkout")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: 12) {
                Button { dismiss() } label: {
                    Text("Keep going").frame(maxWidth: .infinity, minHeight: 52)
                        .background(Sprint.s2, in: .rect(cornerRadius: 14))
                }
                if session.hasLoggedWork {
                    Button {
                        dismiss()
                        session.finish()
                    } label: {
                        Text("Finish and save").textCase(.uppercase).foregroundStyle(Sprint.onRed)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Sprint.finishAction, in: .rect(cornerRadius: 14))
                    }
                    .accessibilityLabel("Finish and save")
                    .accessibilityIdentifier("confirmFinishAndSave")
                    .disabled(session.logLocked)
                }
            }
        }
        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
        .buttonStyle(.plain).padding(.horizontal, 16).padding(.bottom, 8).bruutBackground()
        .confirmationDialog("Discard this workout permanently?", isPresented: $discard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { dismiss(); session.discard() }
            Button("Keep going", role: .cancel) {}
        } message: { Text("All completed sets and notes in this workout will be deleted.") }
        .onChange(of: session.stoppedHere) { _, stopped in if stopped { dismiss() } }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 8) {
            Text(value).font(LoggerStyle.number).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
        }
        .padding(16).frame(maxWidth: .infinity)
        .background(LoggerStyle.card, in: .rect(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(LoggerStyle.line) }
    }
}
