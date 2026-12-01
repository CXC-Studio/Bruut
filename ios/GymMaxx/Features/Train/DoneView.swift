import SwiftUI

/// After the last set, said as one sentence: a fan of your top sets with
/// the record on top in gold, three numbers, and a receipt for where the
/// workout went. No paywall, no confetti.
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
        VStack(spacing: Space.g4) {
            fan
                .padding(.top, Space.g6)

            VStack(spacing: Space.g2) {
                Text("\(Mock.workoutName),\ndone in \(minutes) min")
                    .font(.display(40))
                    .textCase(.uppercase)
                    .multilineTextAlignment(.center)
                    .lineSpacing(-6)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text("\(Day.today) · \(session.lifts.count == 1 ? "1 lift" : "\(session.lifts.count) lifts") · \(sets == 1 ? "1 set" : "\(sets) sets")").tSub()
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)

            HStack(spacing: Space.g2) {
                // Totals roll up in order, 120 ms apart, one soft tick each.
                // Records lands last, in gold.
                tile("\(sets)", sets == 1 ? "Set" : "Sets", order: 0)
                tile(volume >= 10_000 ? String(format: "%.1fk", Double(volume) / 1000) : volume.grouped, "lb moved", order: 1)
                tile("\(recordCount)", recordCount == 1 ? "Record" : "Records", gold: recordCount > 0, order: 2)
            }

            HStack(spacing: Space.g3) {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Sprint.coral)
                    .frame(width: 28, height: 28)
                    .background(Sprint.coralSoft, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Workout logged").tTitle()
                    Text("About \(Int(duration < 60 ? 412 : duration / 60 * 7.4)) kcal · \(whoSees)").tSub()
                }
                Spacer(minLength: 0)
                if !session.crew.isEmpty {
                    HStack(spacing: -8) {
                        ForEach(session.crew.prefix(3)) { f in
                            Text(f.initial).font(.caption.weight(.bold)).foregroundStyle(.black)
                                .frame(width: 28, height: 28)
                                .background(f.tone, in: .circle)
                                .overlay(Circle().stroke(Sprint.s1, lineWidth: 2))
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            .background(Sprint.s1, in: .rect(cornerRadius: 18, style: .continuous))
            .accessibilityElement(children: .combine)

            streakRow

            if session.healthSave == .failed { notSavedCard }

            Spacer(minLength: 0)

            HStack(spacing: Space.g2) {
                Button { sharing = true } label: { Label("Share", systemImage: "square.and.arrow.up") }
                    .buttonStyle(PillButton(fill: Sprint.s2, ink: .white))
                    .accessibilityIdentifier("shareWorkout")
                Button("Done") { session.close() }
                    .buttonStyle(PillButton(fill: Sprint.coral, ink: Sprint.coralInk))
                    .accessibilityIdentifier("saveWorkout")
            }
            .padding(.bottom, Space.g2)
        }
        .sprintScreen()
        .background(Sprint.bg)
        .fullScreenCover(isPresented: $sharing) { ShareCardView(summary: summary) }
        .task {
            // Pattern B and the chord, then the cards fan out on the seal tap.
            Feel.finished()
            if session.lockedWeek != nil {
                Task { try? await Task.sleep(for: .seconds(1.4)); Feel.streak() }
            }
            guard !Motion.uiTesting, !reduceMotion else { spread = true; return }
            try? await Task.sleep(for: .seconds(0.25))
            withAnimation(Motion.celebrate) { spread = true }
        }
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

    /// Three cards fanned out, the record (or best set) in the middle and on top.
    private var fan: some View {
        let cards = Array(topSets.prefix(3))
        let order: [Int] = cards.count == 3 ? [1, 2, 0] : Array(cards.indices.reversed())
        return ZStack(alignment: .bottom) {
            ForEach(order, id: \.self) { i in
                FanCard(card: cards[i], side: Self.side(i, of: cards.count), spread: spread)
            }
            if recordCount > 0 {
                Label(recordCount == 1 ? "1 record" : "\(recordCount) records", systemImage: "trophy.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(red: 0.14, green: 0.10, blue: 0))
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(Sprint.gold, in: .capsule)
                    .scaleEffect(spread ? 1 : 0.6)
                    .opacity(spread ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 150)
        .accessibilityElement()
        .accessibilityLabel(cards.map { "\($0.lift) \($0.line)\($0.record ? ", record" : "")" }.joined(separator: ". "))
    }

    /// Middle card first in the list, then left, then right.
    private static func side(_ i: Int, of count: Int) -> CGFloat {
        if count == 3 { return [0, -1, 1][i] }
        return CGFloat(i) - CGFloat(count - 1) / 2
    }

    private func tile(_ value: String, _ label: String, gold: Bool = false, order: Int) -> some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            RollNumber(value, from: RollNumber.zeroed(value), delay: .milliseconds(380 + 120 * order),
                       font: .display(24, .heavy), color: gold ? Sprint.gold : .white,
                       tick: { Feel.rollTick() })
            Text(label).tCap()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.g3)
        .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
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

/// One top set in the fan. side is -1 left, 0 middle, 1 right.
private struct FanCard: View {
    let card: DoneView.TopSet
    let side: CGFloat
    let spread: Bool

    private var fill: Color {
        if card.record { return Color(red: 0.11, green: 0.10, blue: 0.07) }
        return side == 0 ? Sprint.s2 : Sprint.s1
    }

    var body: some View {
        let align: HorizontalAlignment = side > 0 ? .trailing : .leading
        VStack(alignment: align, spacing: 2) {
            Spacer(minLength: 0)
            Text(card.lift).font(.caption.weight(.semibold))
                .foregroundStyle(card.record ? Sprint.gold : Sprint.muted)
                .lineLimit(1)
            Text(card.line).font(.display(26, .heavy)).monospacedDigit()
                .foregroundStyle(card.record ? Sprint.gold : Color.white)
        }
        .padding(Space.g3)
        .frame(width: 132, height: 112, alignment: side > 0 ? .trailing : .leading)
        .background(fill, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Sprint.gold.opacity(card.record ? 0.45 : 0), lineWidth: 1.5)
        }
        .shadow(color: .black.opacity(0.5), radius: 12, y: 8)
        .rotationEffect(.degrees(spread ? Double(side) * 10 : 0))
        .offset(x: spread ? side * 76 : 0, y: side == 0 ? -18 : -14)
    }
}
