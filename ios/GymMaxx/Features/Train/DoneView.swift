import SwiftUI

/// After the last set: named records first, then the streak fills and rolls.
/// No paywall, no confetti.
struct DoneView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var streak = Mock.streak
    @State private var filled = false
    @State private var sharing = false

    private var duration: TimeInterval {
        guard let a = session.startedAt else { return 0 }
        return max(1, (session.finishedAt ?? .now).timeIntervalSince(a))
    }

    private var records: [(String, String)] {
        let named = session.newRecords.map { name -> (String, String) in
            let lift = session.lifts.first { $0.name == name }
            let best = session.sets[lift?.id ?? ""]?.filter(\.isRecord).max { $0.weight < $1.weight }
            return (name, best.map { "New best: \($0.weight) lb × \($0.reps)" } ?? "New best")
        }
        return named.isEmpty ? [("Bench Press", "Estimated max now 272 lb"), ("Incline DB Press", "New best: 85 lb × 9")] : named
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g6) {
            VStack(alignment: .leading, spacing: Space.g1) {
                Text("\(Mock.workoutName) · Mon, Nov 30").tCap()
                Text("Done").font(.display(72)).textCase(.uppercase)
            }
            .padding(.top, Space.g6)

            HStack(spacing: Space.g4) {
                fact("Time", duration < 60 ? "56:08" : duration.clock)
                fact("Volume", session.volume > 0 ? session.volume.grouped : "13,900")
            }

            VStack(spacing: 0) {
                ForEach(Array(records.enumerated()), id: \.offset) { i, r in
                    Row(divider: i < records.count - 1) {
                        TitleSub(title: r.0, sub: r.1)
                    } trailing: {
                        Tag(text: "Record")
                    }
                }
            }

            VStack(alignment: .leading, spacing: Space.g3) {
                WeekStrip(todayDone: filled)
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    Text("\(streak)").nL().contentTransition(.numericText(value: Double(streak)))
                    Text("day streak").tTitle()
                }
            }
            .accessibilityElement(children: .combine)

            Spacer()

            HStack(spacing: Space.g3) {
                Button { sharing = true } label: {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 18, weight: .bold))
                        .frame(width: 56, height: 52)
                        .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Share")
                .accessibilityIdentifier("shareWorkout")
                Button("Save workout") { session.close() }
                    .buttonStyle(.sprint())
                    .accessibilityIdentifier("saveWorkout")
            }
            .padding(.bottom, Space.g2)
        }
        .sprintScreen()
        .background(Sprint.bg)
        .sensoryFeedback(.success, trigger: streak)
        .fullScreenCover(isPresented: $sharing) { ShareCardView(summary: summary) }
        .task {
            guard !Motion.uiTesting else { filled = true; streak = Mock.streak + 1; return }
            try? await Task.sleep(for: .seconds(0.6))
            withAnimation(Motion.celebrate) { filled = true; streak = Mock.streak + 1 }
        }
    }

    private var summary: ShareCardView.Summary {
        let lines: [(String, String)] = session.lifts.compactMap { lift in
            let done = (session.sets[lift.id] ?? []).filter(\.done)
            guard let top = done.max(by: { $0.weight * $0.reps < $1.weight * $1.reps }) else { return nil }
            return (lift.name, "\(top.weight) × \(top.reps)")
        }
        let doneSets = session.setsDone
        return .init(
            workout: Mock.workoutName,
            date: "Mon, Nov 30",
            muscles: "Chest, shoulders, triceps",
            volume: session.volume > 0 ? session.volume.grouped : "13,900",
            time: duration < 60 ? "56:08" : duration.clock,
            lifts: lines.isEmpty ? session.lifts.count : lines.count,
            sets: doneSets > 0 ? doneSets : session.setsTotal,
            records: records,
            liftLines: lines.isEmpty ? session.lifts.map { ($0.name, $0.target) } : lines,
            streak: Mock.streak + 1
        )
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            Text(label).tCap()
            Text(value).nL()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel()
    }
}
