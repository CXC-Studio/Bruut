import SwiftUI

/// After the last set: the workout's name, the bar filled to the end, four
/// tiles for time, volume, lifts and records, then each lift's top set on
/// its own row with the record in gold. No paywall, no confetti.
struct DoneView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spread = false
    @State private var sharing = false
    @State private var copied = false

    struct TopSet: Hashable {
        let lift: String
        let line: String
        let record: Bool
        /// "Best set 230 × 5, a record" or "60 × 12, up 2 reps".
        var detail: String
        /// Beat last time on weight or reps.
        var up = false
    }

    private var duration: TimeInterval {
        guard session.startedAt != nil else { return 0 }
        return max(1, session.elapsed(at: session.finishedAt ?? .now))
    }

    private var minutes: Int { duration < 60 ? (demo ? 56 : 1) : Int((duration / 60).rounded()) }

    /// No sets ticked in a screenshot run: the screen shows the demo numbers.
    /// A real workout with nothing ticked shows its real zeros instead.
    private var demo: Bool { session.setsDone == 0 && Motion.uiTesting }

    /// Each lift's heaviest done set, records first.
    private var topSets: [TopSet] {
        let found: [TopSet] = session.lifts.compactMap { lift in
            let done = (session.sets[lift.id] ?? []).filter(\.done)
            guard let top = done.max(by: { $0.weight * $0.reps < $1.weight * $1.reps }) else { return nil }
            return Self.topSet(lift.name, top, record: session.newRecords.contains(lift.name))
        }
        guard !found.isEmpty, !demo else {
            guard demo else { return [] }
            return [TopSet(lift: "Bench Press", line: "230 × 5", record: true, detail: "Best set 230 × 5, a record"),
                    TopSet(lift: "Incline DB Press", line: "60 × 12", record: false, detail: "60 × 12, up 2 reps", up: true),
                    TopSet(lift: "Seated OHP", line: "135 × 8", record: false, detail: "Best set 135 × 8")]
        }
        return found.sorted { $0.record && !$1.record }
    }

    /// The top set said against last time's set in the same slot.
    private static func topSet(_ name: String, _ s: SetEntry, record: Bool) -> TopSet {
        let line = "\(s.weight) × \(s.reps)"
        if record { return TopSet(lift: name, line: line, record: true, detail: "Best set \(line), a record") }
        if s.prevWeight > 0, s.weight > s.prevWeight {
            return TopSet(lift: name, line: line, record: false, detail: "\(line), up \(s.weight - s.prevWeight) lb", up: true)
        }
        if s.weight == s.prevWeight, s.reps > s.prevReps {
            let d = s.reps - s.prevReps
            return TopSet(lift: name, line: line, record: false, detail: "\(line), up \(d) \(d == 1 ? "rep" : "reps")", up: true)
        }
        return TopSet(lift: name, line: line, record: false, detail: "Best set \(line)")
    }

    private var recordCount: Int { max(session.newRecords.count, demo ? 1 : 0) }
    private var sets: Int { demo ? 19 : session.setsDone }
    private var volume: Int { demo ? 13_900 : session.volume }

    /// Lifts with at least one set ticked.
    private var exercises: Int {
        demo ? session.lifts.count : session.lifts.filter { (session.sets[$0.id] ?? []).contains(where: \.done) }.count
    }

    /// Lifts with every set ticked.
    private var liftsComplete: Int {
        if demo { return session.lifts.count }
        return session.lifts.filter { lift in
            let list = session.sets[lift.id] ?? []
            return !list.isEmpty && !list.contains { !$0.done }
        }.count
    }

    /// The same measure as the logger's bar: each lift counts the same.
    private var progress: Double {
        if demo { return 1 }
        let parts = session.lifts.map { lift -> Double in
            let list = session.sets[lift.id] ?? []
            return list.isEmpty ? 0 : Double(list.filter(\.done).count) / Double(list.count)
        }
        return parts.isEmpty ? 1 : parts.reduce(0, +) / Double(parts.count)
    }

    private var title: String { topSets.contains(where: \.record) ? "Strong day" : "Good session" }

    private var whoSees: String {
        switch session.crew.count {
        case 0: "Only you can see it"
        case 1: "\(session.crew[0].name) can see it"
        default: "\(session.crew[0].name) and \(session.crew.count - 1) more can see it"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g5) {
                    hero
                    liftRows
                    VStack(alignment: .leading, spacing: Space.g3) {
                        streakRow.staggerIn(10, spread)
                        savedLine
                    }
                    if session.healthSave == .failed { notSavedCard }
                }
                .padding(.top, Space.g5)
                .padding(.bottom, Space.g4)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)

            HStack(spacing: Space.g2) {
                Button { sharing = true } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, Space.g5)
                        .frame(minHeight: 52)
                        .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Radius.control, style: .continuous))
                .accessibilityLabel("Share")
                .accessibilityIdentifier("shareWorkout")
                Button("Done") { session.close() }
                    .buttonStyle(.sprint())
                    .accessibilityIdentifier("saveWorkout")
            }
            .padding(.bottom, Space.g2)
        }
        .sprintScreen()
        .background(Sprint.bg)
        .fullScreenCover(isPresented: $sharing) { ShareCardView(summary: summary) }
        .task {
            // Pattern B and the chord, then the bar fills and the tiles rise.
            Feel.finished()
            if session.lockedWeek != nil {
                Task { try? await Task.sleep(for: .seconds(1.4)); Feel.streak() }
            }
            guard !Motion.uiTesting, !reduceMotion else { spread = true; return }
            try? await Task.sleep(for: .seconds(0.25))
            withAnimation(Motion.celebrate) { spread = true }
        }
    }

    /// One card for the whole session: the day said big, the bar filled to
    /// the end, and the four numbers rolling in underneath.
    private var hero: some View {
        let record = recordCount > 0
        return VStack(alignment: .leading, spacing: Space.g4) {
            header
            GlowProgressBar(label: "Workout", value: spread ? progress : 0,
                            detail: "\(liftsComplete) of \(session.lifts.count) exercises · \(sets) \(sets == 1 ? "set" : "sets")",
                            fillAnimation: .timingCurve(0.2, 0.8, 0.2, 1, duration: 1))
                .accessibilityIdentifier("doneProgress")
            tiles
        }
        .padding(Space.g4)
        .background { HeroBackground(glow: record ? Sprint.gold : Sprint.coral, ghost: .plate) }
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }

    /// The workout, then the day said big and left-aligned like the rest of the app.
    private var header: some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            Caps(text: "\(Mock.workoutName) · done", color: recordCount > 0 ? Sprint.gold : Sprint.coral)
            LetterReveal(title, delay: .milliseconds(100))
                .font(.display(52, .black))
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }

    /// Time, volume, exercises and records in one tray, each rolling in a
    /// beat after the last.
    private var tiles: some View {
        let big = volume >= 1000
        let volumeText = big ? String(format: "%.1f", Double(volume) / 1000) : volume.grouped
        let stats: [(value: String, unit: String, label: String, gold: Bool, id: String)] = [
            (value: "\(minutes)", unit: "min", label: "Time", gold: false, id: "doneTime"),
            (value: volumeText, unit: big ? "k lb" : "lb", label: "Volume", gold: false, id: "doneVolume"),
            (value: "\(exercises)", unit: "", label: "Exercises", gold: false, id: "doneExercises"),
            (value: "\(recordCount)", unit: "", label: recordCount == 1 ? "Record" : "Records", gold: recordCount > 0, id: "doneRecords"),
        ]
        return HStack(spacing: 0) {
            ForEach(stats.indices, id: \.self) { i in
                if i > 0 { Rectangle().fill(Sprint.line).frame(width: 1, height: 34) }
                VStack(spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        RollNumber(stats[i].value, from: RollNumber.zeroed(stats[i].value), delay: .milliseconds(380 + 120 * i), font: .display(26, .heavy),
                                   color: stats[i].gold ? Sprint.gold : .white, tick: { Feel.rollTick() })
                        if !stats[i].unit.isEmpty { UnitText(stats[i].unit) }
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    Caps(text: stats[i].label, color: stats[i].gold ? Sprint.gold : Sprint.muted)
                }
                .frame(maxWidth: .infinity)
                .staggerIn(2 + i, spread)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(stats[i].id)
            }
        }
        .padding(.vertical, Space.g3)
        .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneTiles")
    }

    /// One row per lift with its top set: a gold mark for a record, a green
    /// arrow for beating last time.
    private var liftRows: some View {
        let lines = Array(topSets.prefix(6))
        let firstRecord = lines.firstIndex(where: \.record)
        return VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: "Top sets")
            ListCard {
                if lines.isEmpty {
                    Text("No sets ticked this time. Nothing changes in your plan.").tSub()
                        .padding(.vertical, Space.g4)
                }
                ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                    HStack(spacing: Space.g3) {
                        LiftThumb(name: line.lift, glyph: ExerciseLibrary.named(line.lift)?.glyph ?? .barbell, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.lift).font(.body.weight(.semibold)).lineLimit(1)
                            Text(line.detail).tSub().lineLimit(1).minimumScaleFactor(0.85)
                        }
                        Spacer(minLength: Space.g2)
                        if line.record {
                            RecordMark(size: 18, outline: true)
                                .frame(width: 32, height: 32)
                                .background(Sprint.goldSoft, in: .circle)
                        } else if line.up {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundStyle(Sprint.green)
                                .frame(width: 32, height: 32)
                                .background(Sprint.green.opacity(0.14) as Color, in: .circle)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.vertical, Space.g3)
                    .overlay(alignment: .bottom) { if i < lines.count - 1 { Rectangle().fill(Sprint.line).frame(height: 1) } }
                    .staggerIn(6 + i, spread, step: 0.06)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(i == firstRecord ? "doneRecord" : "doneLift-\(i)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneReceipt")
    }

    /// Where the workout went, said once.
    private var savedLine: some View {
        HStack(spacing: Space.g2) {
            Image(systemName: "heart.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Sprint.coral)
            Text("Saved · about \(Int(duration < 60 ? 412 : duration / 60 * 7.4)) kcal · \(whoSees)")
                .font(.footnote).foregroundStyle(Sprint.muted)
                .lineLimit(2)
            Spacer(minLength: 0)
            if !session.crew.isEmpty {
                HStack(spacing: -8) {
                    ForEach(session.crew.prefix(3)) { f in
                        Text(f.initial).font(.caption2.weight(.bold)).foregroundStyle(.black)
                            .frame(width: 24, height: 24)
                            .background(f.tone, in: .circle)
                            .overlay(Circle().stroke(Sprint.bg, lineWidth: 2))
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Space.g1)
        .padding(.vertical, Space.g1)
        .staggerIn(9, spread)
        .accessibilityElement(children: .combine)
    }

    /// Where this workout leaves the week, said once.
    private var streakRow: some View {
        let s = TrainingLog.summary()
        let week = s.current
        let locked = session.lockedWeek
        let left = max(0, (week?.target ?? 0) - (week?.sessions ?? 0))
        return HStack(spacing: Space.g3) {
            StreakFlame(state: locked != nil ? .lit : .building(Double(week?.sessions ?? 0) / Double(max(1, week?.target ?? 1))),
                        size: 18, tint: locked != nil ? Sprint.coralInk : Sprint.coral)
                .frame(width: 28, height: 28)
                .background(locked != nil ? Sprint.coral : Sprint.coralSoft, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(locked.map { "Week locked in · \($0)-week streak" } ?? "This week: \(week?.sessions ?? 0) of \(week?.target ?? 0)").tTitle()
                Text(locked != nil ? "Anything more this week is a bonus." : left == 0 ? "Week's target already hit." : left == 1 ? "One more by Sunday keeps the streak going." : "\(left) more by Sunday keeps the streak going.").tSub()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
        .background(Sprint.s1, in: .rect(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("doneStreak")
    }

    /// Shown when Apple Health didn't take the workout. The log itself is
    /// already safe on the phone.
    private var notSavedCard: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(spacing: Space.g3) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Sprint.amber)
                    .frame(width: 28, height: 28)
                    .background(Sprint.amber.opacity(0.16), in: .circle)
                Text("Didn't reach Apple Health").tTitle()
            }
            Text("Your workout is safe in Bruut. Health didn't take it, so it won't count in Fitness until it does.").tSub()
            HStack(spacing: Space.g2) {
                Button { session.saveToHealth() } label: { Label("Try again", systemImage: "arrow.clockwise") }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityIdentifier("retryHealthSave")
                Button { UIPasteboard.general.string = session.summaryText; copied = true } label: {
                    Label(copied ? "Copied" : "Copy as text", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.sprint(.secondary, .small))
            }
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Sprint.amber.opacity(0.35), lineWidth: 1))
        .sensoryFeedback(.success, trigger: copied)
        .accessibilityIdentifier("notSavedCard")
    }

    private var summary: ShareCardView.Summary {
        let lines: [(String, String)] = session.lifts.compactMap { lift in
            let done = (session.sets[lift.id] ?? []).filter(\.done)
            guard let top = done.max(by: { $0.weight * $0.reps < $1.weight * $1.reps }) else { return nil }
            return (lift.name, "\(top.weight) × \(top.reps)")
        }
        let records: [(String, String)] = topSets.filter(\.record).map { ($0.lift, "New best: \($0.line)") }
        return .init(
            workout: Mock.workoutName,
            date: Day.today,
            muscles: "Chest, shoulders, triceps",
            volume: volume.grouped,
            time: duration < 60 ? "56:08" : duration.clock,
            lifts: lines.isEmpty ? session.lifts.count : lines.count,
            sets: sets,
            records: records,
            liftLines: lines.isEmpty ? session.lifts.map { ($0.name, $0.target) } : lines,
            streak: TrainingLog.summary().streak
        )
    }
}
