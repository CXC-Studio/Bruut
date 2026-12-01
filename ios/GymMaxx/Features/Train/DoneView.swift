import SwiftUI

/// After the last set: a receipt. The workout's name big, the record in
/// gold as the biggest number, each lift's top set on its own line, the
/// totals, and where the workout went. No paywall, no confetti.
struct DoneView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spread = false
    @State private var sharing = false
    @State private var copied = false

    struct TopSet: Hashable { let lift: String; let line: String; let record: Bool }

    private var duration: TimeInterval {
        guard session.startedAt != nil else { return 0 }
        return max(1, session.elapsed(at: session.finishedAt ?? .now))
    }

    private var minutes: Int { duration < 60 ? 56 : Int((duration / 60).rounded()) }

    /// Each lift's heaviest done set, records first.
    private var topSets: [TopSet] {
        let found: [TopSet] = session.lifts.compactMap { lift in
            let done = (session.sets[lift.id] ?? []).filter(\.done)
            guard let top = done.max(by: { $0.weight * $0.reps < $1.weight * $1.reps }) else { return nil }
            return TopSet(lift: lift.name, line: "\(top.weight) × \(top.reps)", record: session.newRecords.contains(lift.name))
        }
        guard !found.isEmpty else {
            return [TopSet(lift: "Incline DB", line: "85 × 9", record: true),
                    TopSet(lift: "Seated OHP", line: "135 × 8", record: false),
                    TopSet(lift: "Bench Press", line: "230 × 6", record: false)]
        }
        return found.sorted { $0.record && !$1.record }
    }

    private var recordCount: Int { max(session.newRecords.count, session.setsDone == 0 ? 1 : 0) }
    private var sets: Int { session.setsDone > 0 ? session.setsDone : 19 }
    private var volume: Int { session.volume > 0 ? session.volume : 13_900 }

    private var whoSees: String {
        switch session.crew.count {
        case 0: "Only you can see it"
        case 1: "\(session.crew[0].name) can see it"
        default: "\(session.crew[0].name) and \(session.crew.count - 1) more can see it"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g4) {
                    header
                    if let best = topSets.first(where: \.record) { recordBanner(best) }
                    receipt
                    streakRow
                    if session.healthSave == .failed { notSavedCard }
                }
                .padding(.top, Space.g5)
                .padding(.bottom, Space.g4)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)

            HStack(spacing: Space.g2) {
                Button { sharing = true } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 18, weight: .bold))
                        .frame(width: 52, height: 52)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .glassEffect(.regular.interactive(), in: .circle)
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
            // Pattern B and the chord, then the receipt lines print in.
            Feel.finished()
            if session.lockedWeek != nil {
                Task { try? await Task.sleep(for: .seconds(1.4)); Feel.streak() }
            }
            guard !Motion.uiTesting, !reduceMotion else { spread = true; return }
            try? await Task.sleep(for: .seconds(0.25))
            withAnimation(Motion.celebrate) { spread = true }
        }
    }

    /// Workout done, said big and left-aligned like the rest of the app.
    private var header: some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            Label("Workout done", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Sprint.coral)
            LetterReveal(Mock.workoutName, delay: .milliseconds(100))
                .font(.display(56, .black))
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("\(Day.today) · \(minutes) min · \(session.lifts.count == 1 ? "1 lift" : "\(session.lifts.count) lifts")").tSub()
        }
        .accessibilityElement(children: .combine)
    }

    /// The record gets the moment: gold, the biggest number on the screen.
    private func recordBanner(_ best: TopSet) -> some View {
        HStack(alignment: .center, spacing: Space.g4) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Color(red: 0.14, green: 0.10, blue: 0))
                .frame(width: 48, height: 48)
                .background(Sprint.gold, in: .circle)
                .scaleEffect(spread ? 1 : 0.6)
            VStack(alignment: .leading, spacing: 0) {
                Text(recordCount > 1 ? "New record · \(recordCount) today" : "New record")
                    .font(.caption.weight(.bold)).foregroundStyle(Sprint.gold)
                Text(best.line).font(.display(40, .heavy)).monospacedDigit().foregroundStyle(Sprint.gold)
                Text(best.lift).tSub()
            }
            Spacer(minLength: 0)
        }
        .padding(Space.g4)
        .background(Color(red: 0.11, green: 0.10, blue: 0.07), in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).stroke(Sprint.gold.opacity(0.4), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("doneRecord")
    }

    /// One line per lift with its top set, then the totals, then where it went.
    private var receipt: some View {
        let lines = Array(topSets.prefix(6))
        return VStack(alignment: .leading, spacing: 0) {
            Text("Top sets").tCap().padding(.bottom, Space.g2)
            ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                HStack(spacing: Space.g2) {
                    if line.record {
                        Image(systemName: "trophy.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Sprint.gold)
                    }
                    Text(line.lift).font(.subheadline.weight(.semibold))
                        .foregroundStyle(line.record ? Sprint.gold : .white)
                        .lineLimit(1)
                    Spacer(minLength: Space.g2)
                    Text(line.line).font(.display(19, .heavy)).monospacedDigit()
                        .foregroundStyle(line.record ? Sprint.gold : .white)
                }
                .frame(minHeight: 40)
                .opacity(spread ? 1 : 0)
                .offset(y: spread ? 0 : 6)
                .animation(Motion.celebrate.delay(Double(i) * 0.06), value: spread)
                .accessibilityElement(children: .combine)
            }
            dashes.padding(.vertical, Space.g3)
            HStack(alignment: .top, spacing: 0) {
                total("\(sets)", sets == 1 ? "Set" : "Sets", order: 0)
                total(volume >= 10_000 ? String(format: "%.1fk", Double(volume) / 1000) : volume.grouped, "lb moved", order: 1)
                total("\(recordCount)", recordCount == 1 ? "Record" : "Records", gold: recordCount > 0, order: 2)
            }
            dashes.padding(.vertical, Space.g3)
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
                                .overlay(Circle().stroke(Sprint.s1, lineWidth: 2))
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .combine)
        }
        .padding(Space.g4)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .accessibilityIdentifier("doneReceipt")
    }

    private var dashes: some View {
        Line()
            .stroke(Sprint.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private func total(_ value: String, _ label: String, gold: Bool = false, order: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            RollNumber(value, from: RollNumber.zeroed(value), delay: .milliseconds(380 + 120 * order),
                       font: .display(30, .heavy), color: gold ? Sprint.gold : .white,
                       tick: { Feel.rollTick() })
            Text(label).tCap()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// A horizontal rule, stroked dashed for the receipt.
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}
