import SwiftUI

/// After the last set: the workout's name, four numbers for time, volume,
/// sets and lifts, then each lift's top set against its last session, with
/// any record in gold. Every number comes from the one summary worked out
/// when the workout was finished; nothing is filled in when it's missing.
/// No paywall, no confetti, no glow.
struct DoneView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spread = false
    @State private var sharing = false
    @State private var copied = false

    /// The finished workout. Set by finish() before this screen shows.
    private var summary: WorkoutSummary { session.summary ?? .empty }

    /// "Strong day" only when something measurably beat a real best.
    private var title: String { summary.records.isEmpty ? "Workout saved" : "Strong day" }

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
        .fullScreenCover(isPresented: $sharing) { ShareCardView(summary: shareSummary) }
        .task {
            // Pattern B and the chord, then the numbers rise in.
            Feel.finished()
            if session.lockedWeek != nil {
                Task { try? await Task.sleep(for: .seconds(1.4)); Feel.streak() }
            }
            guard !Motion.uiTesting, !reduceMotion else { spread = true; return }
            try? await Task.sleep(for: .seconds(0.25))
            withAnimation(Motion.calm) { spread = true }
        }
    }

    /// One card for the whole session: the name, the title, how many of
    /// the lifts got sets, and the four numbers underneath.
    private var hero: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            header
            Text("\(summary.liftsText) · \(summary.setsText)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .accessibilityIdentifier("doneProgress")
            tiles
        }
        .padding(Space.g4)
        .background { HeroBackground(glow: Sprint.coral, ghost: .plate) }
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }

    /// The workout and its records, then the day said big and left-aligned
    /// like the rest of the app.
    private var header: some View {
        let hasRecords = !summary.records.isEmpty
        return VStack(alignment: .leading, spacing: Space.g1) {
            Caps(text: hasRecords ? "\(summary.name) · \(summary.recordsText)" : "\(summary.name) · done",
                 color: hasRecords ? Sprint.gold : Sprint.coral)
            LetterReveal(title, delay: .milliseconds(100))
                .font(.display(52, .black))
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }

    /// Time, volume, sets and lifts in one tray.
    private var tiles: some View {
        let volume = summary.volume
        let big = volume >= 1000
        let volumeText = big ? String(format: "%.1f", Double(volume) / 1000) : volume.grouped
        let stats: [(value: String, unit: String, label: String, id: String)] = [
            (value: summary.minutesText, unit: "min", label: "Time", id: "doneTime"),
            (value: volumeText, unit: big ? "k lb" : "lb", label: "Volume", id: "doneVolume"),
            (value: "\(summary.sets)", unit: "", label: summary.sets == 1 ? "Set" : "Sets", id: "doneSets"),
            (value: "\(summary.liftsDone)/\(summary.liftsPlanned)", unit: "", label: "Lifts", id: "doneExercises"),
        ]
        return HStack(spacing: 0) {
            ForEach(stats.indices, id: \.self) { i in
                if i > 0 { Rectangle().fill(Sprint.line).frame(width: 1, height: 34) }
                VStack(spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        RollNumber(stats[i].value, from: RollNumber.zeroed(stats[i].value), delay: .milliseconds(380 + 120 * i),
                                   font: .display(26, .heavy), color: .white)
                        if !stats[i].unit.isEmpty { UnitText(stats[i].unit) }
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    Caps(text: stats[i].label, color: Sprint.muted)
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

    /// One row per lift: its sets and top set against its last session, a
    /// gold mark for a record, a green arrow for beating last time, and
    /// skipped lifts greyed out. Records come first.
    private var liftRows: some View {
        let records = summary.lines.filter(\.record)
        let done = summary.lines.filter { !$0.record && !$0.skipped }
        let skipped = summary.lines.filter(\.skipped)
        let lines = records + done + skipped
        let firstRecord = lines.firstIndex(where: \.record)
        return VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: "Lifts")
            ListCard {
                ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                    HStack(spacing: Space.g3) {
                        LiftThumb(name: line.lift, glyph: ExerciseLibrary.named(line.lift)?.glyph ?? .barbell, size: 40)
                            .opacity(line.skipped ? 0.45 : 1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.lift).font(.body.weight(.semibold)).lineLimit(1)
                                .foregroundStyle(line.skipped ? Sprint.muted : Color.white)
                            Text(line.detail).tSub().lineLimit(2).minimumScaleFactor(0.85)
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
                    .staggerIn(6 + min(i, 6), spread, step: 0.06)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(i == firstRecord ? "doneRecord" : "doneLift-\(i)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneReceipt")
    }

    /// Where the workout went, said once. Apple Health's answer comes in
    /// after the screen shows, so it says so until it does.
    private var savedLine: some View {
        HStack(spacing: Space.g2) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Sprint.coral)
            Text(healthText)
                .font(.footnote).foregroundStyle(Sprint.muted)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.g1)
        .padding(.vertical, Space.g1)
        .staggerIn(9, spread)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("doneSaved")
    }

    private var healthText: String {
        if session.healthSave == .saved { return "Saved on this iPhone and in Apple Health" }
        if session.healthSave == .failed { return "Saved on this iPhone" }
        return "Saved on this iPhone · sending to Apple Health"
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

    /// The share card reads the same summary as this screen.
    private var shareSummary: ShareCardView.Summary {
        let week = TrainingLog.summary()
        let lines: [(String, String)] = summary.lines.compactMap { line in
            guard let top = line.top else { return nil }
            return (line.lift, top)
        }
        return .init(
            workout: summary.name,
            date: Day.header(summary.finished),
            muscles: summary.muscles,
            volume: summary.volume.grouped,
            time: summary.duration.clock,
            lifts: summary.liftsDone,
            sets: summary.sets,
            records: summary.records.map { ($0.lift, $0.set) },
            liftLines: lines,
            streak: week.streak,
            weekDone: week.current?.sessions ?? 0,
            weekTarget: week.current?.target ?? 0
        )
    }
}
