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
/// A full page with a back key: the stats, a gold "New best" pill when a
/// record was set, what isn't logged, Keep going and Discard, and the red
/// FINISH key that turns to a check before the Done page comes up.
struct LoggerFinishPage: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var discard = false
    /// FINISH has been pressed: the key shows the check while it holds.
    @State private var sealed = false

    private var pendingDrops: Int {
        session.lifts.filter { !session.skipped.contains($0.id) }.reduce(0) { count, lift in
            count + (session.drops[lift.id] ?? []).filter { !$0.done }.count
        }
    }

    /// Lifts with sets or drops not ticked, in order, with what's left.
    private var notLogged: [(name: String, left: String)] {
        session.lifts.compactMap { lift in
            guard !session.skipped.contains(lift.id) else { return nil }
            let left = (session.sets[lift.id] ?? []).filter { !$0.done }.count
            let drops = (session.drops[lift.id] ?? []).filter { !$0.done }.count
            guard left > 0 || drops > 0 else { return nil }
            return (lift.name, WorkoutSession.countText(sets: left, drops: drops))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    BruutGlyphView(glyph: .back, size: 16, color: BruutColor.text)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(BruutColor.raised))
                        .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(LgrPress())
                .accessibilityLabel("Back to the logger")
                Spacer(minLength: 0)
                if let end = session.restEndsAt {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text("REST \(max(0, end.timeIntervalSince(context.date)).clock)")
                            .font(BruutFont.text(12, .bold, typeSize)).monospacedDigit()
                            .tracking(BruutFont.capsTracking)
                            .foregroundStyle(BruutColor.grey1)
                    }
                }
                if !session.isEmptyWorkout {
                    StopControl(liftID: session.stopCandidate) { dismiss() }
                }
            }
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        BruutEyebrow(text: session.title)
                        Text(session.finishTitle)
                            .font(BruutFont.wide(26, typeSize))
                            .foregroundStyle(BruutColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text(session.finishMessage)
                            .font(BruutFont.text(14, .medium, typeSize))
                            .foregroundStyle(BruutColor.grey2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    statsCard
                    if let lift = session.newRecords.first, !session.recoveryConflict {
                        HStack(spacing: 8) {
                            BruutMedal(size: 15)
                            Text(session.newRecords.count > 1 ? "\(session.newRecords.count) new bests" : "New best · \(lift)")
                                .font(BruutFont.text(13, .semibold, typeSize))
                                .foregroundStyle(BruutColor.gold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(Capsule().fill(BruutColor.raised))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(session.newRecords.count > 1 ? "\(session.newRecords.count) new bests" : "New best, \(lift)")
                        .accessibilityIdentifier("finishRecord")
                    }
                    if !notLogged.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            BruutEyebrow(text: "Not logged")
                                .padding(.top, 14)
                                .padding(.bottom, 4)
                            ForEach(Array(notLogged.enumerated()), id: \.offset) { i, row in
                                HStack(spacing: 12) {
                                    Text(row.name)
                                        .font(BruutFont.text(15, .semibold, typeSize))
                                        .foregroundStyle(BruutColor.text)
                                        .lineLimit(2)
                                    Spacer(minLength: 8)
                                    Text(row.left)
                                        .font(BruutFont.text(14, .medium, typeSize))
                                        .foregroundStyle(BruutColor.grey2)
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                                .frame(minHeight: 48)
                                .overlay(alignment: .bottom) {
                                    if i < notLogged.count - 1 { Rectangle().fill(BruutColor.hair).frame(height: 1) }
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: BruutRadius.card).fill(BruutColor.surface))
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("finishNotLogged")
                    } else if session.setsDone > 0 {
                        HStack(spacing: 8) {
                            BruutDoneDisc(size: 18)
                            Text("All sets in")
                                .font(BruutFont.text(14, .semibold, typeSize))
                                .foregroundStyle(BruutColor.grey1)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button("Keep going") { dismiss() }
                        .buttonStyle(BruutKeyStyle(height: 48))
                    Button { discard = true } label: { Text("Discard") }
                        .buttonStyle(BruutKeyStyle(height: 48, ink: BruutColor.red))
                        .accessibilityLabel("Discard this workout")
                        .accessibilityHint("Nothing will be saved")
                        .accessibilityIdentifier("discardWorkout")
                }
                if session.hasLoggedWork {
                    Button(action: finish) {
                        HStack(spacing: 8) {
                            if sealed {
                                BruutGlyphView(glyph: .check, size: 18, color: BruutColor.ink)
                                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                            }
                            Text(sealed ? "DONE" : "FINISH")
                                .contentTransition(.opacity)
                        }
                    }
                    .buttonStyle(BruutRedKeyStyle(height: 56))
                    .accessibilityLabel("Finish and save")
                    .accessibilityIdentifier("confirmFinishAndSave")
                    .disabled(session.logLocked || sealed)
                    .opacity(session.logLocked ? 0.4 : 1)
                }
            }
            .padding(.top, 12)
        }
        .padding(.horizontal, LgrLook.gutter).padding(.bottom, 8)
        .bruutBackground(BruutColor.page)
        .confirmationDialog("Discard this workout permanently?", isPresented: $discard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { dismiss(); session.discard() }
            Button("Keep going", role: .cancel) {}
        } message: { Text("All completed sets and notes in this workout will be deleted.") }
        .onChange(of: session.stoppedHere) { _, stopped in if stopped { dismiss() } }
    }

    /// Time, sets and volume, in one card.
    private var statsCard: some View {
        let minutes = Int((session.elapsed() / 60).rounded())
        return HStack(alignment: .top, spacing: 8) {
            stat("Time", "\(minutes)", "min")
            stat("Sets", "\(session.setsDone)", session.setsTotal > 0 ? "of \(session.setsTotal)" : nil)
            stat("Volume", Units.total(session.volume), Units.current.symbol)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: BruutRadius.card).fill(BruutColor.surface))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("finishStats")
    }

    private func stat(_ title: String, _ value: String, _ unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            BruutEyebrow(text: title)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(BruutFont.wide(21, typeSize))
                    .foregroundStyle(BruutColor.text)
                    .monospacedDigit()
                if let unit {
                    Text(unit)
                        .font(BruutFont.text(12, .semibold, typeSize))
                        .foregroundStyle(BruutColor.grey2)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// FINISH turns to a check and holds 450 ms, then the session saves and
    /// the Done page comes up (it plays the Done haptic). Straight through
    /// in UI tests. The save is the session's; nothing is lost if the page
    /// goes away during the hold, since the session is untouched until then.
    private func finish() {
        guard !sealed else { return }
        if Motion.uiTesting {
            dismiss()
            session.finish()
            return
        }
        withAnimation(BruutSpring.pick(BruutSpring.confirm, reduceMotion: reduceMotion)) { sealed = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            // A lock that came in during the hold (another device saving)
            // wins: the key comes back and nothing is finished twice.
            guard !session.logLocked else { sealed = false; return }
            dismiss()
            session.finish()
        }
    }
}
