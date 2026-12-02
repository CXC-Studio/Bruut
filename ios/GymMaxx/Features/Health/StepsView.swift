import Charts
import SwiftUI

// MARK: - The dial

/// One coral ring that fills, then keeps lapping past the goal so 2x and 3x
/// still mean something. Gold only when today beats your best day.
struct StepDial: View {
    let steps: Int
    let goal: Int
    var gold = false
    var size: CGFloat = 220
    var compact = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: Double = Motion.uiTesting ? 1 : 0

    private var progress: Double { goal > 0 ? Double(steps) / Double(goal) : 0 }
    private var line: CGFloat { compact ? size * 0.12 : size * 0.075 }
    private var laps: Int { max(1, Int(progress.rounded(.up))) }

    var body: some View {
        ZStack {
            Circle().stroke(Sprint.s2, lineWidth: line)
            ForEach(0..<min(laps, 4), id: \.self) { lap in
                let fill = min(1, max(0, progress * drawn - Double(lap)))
                Circle()
                    .trim(from: 0, to: fill)
                    .stroke(tint(lap), style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    // A later lap casts a soft shadow so the overlap reads.
                    .shadow(color: .black.opacity(lap > 0 ? 0.5 : 0), radius: line * 0.3)
            }
            if !compact { center }
        }
        .frame(width: size, height: size)
        .padding(line / 2)
        .task {
            guard drawn == 0 else { return }
            if reduceMotion { drawn = 1; return }
            withAnimation(Motion.reveal) { drawn = 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(goal > 0 ? "\(steps.formatted()) steps of \(goal.formatted())" : "\(steps.formatted()) steps, goal paused")
    }

    private func tint(_ lap: Int) -> Color {
        if gold && lap == laps - 1 && progress >= 1 { return Sprint.gold }
        return lap == 0 ? Sprint.coral : Color(red: 1, green: 0.58, blue: 0.46)
    }

    private var center: some View {
        VStack(spacing: 2) {
            RollNumber(steps, from: 0, font: .numeral(size * 0.24), color: gold ? Sprint.gold : .white)
            Text(goal > 0 ? "of \(goal.formatted())" : "Goal paused").tCap()
            if progress >= 1 {
                Text(progress >= 2 ? "\(Int(progress))x goal" : "Goal hit")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(gold ? Sprint.gold : Sprint.coral)
                    .padding(.top, 2)
            }
        }
    }
}

// MARK: - Steps

__NEW__

/// The Health Today row for steps: a small ring, the number and why the
/// goal is what it is. Opens Steps.
struct StepsSummaryCard: View {
    @State private var store = StepsStore.shared

    var body: some View {
        NavigationLink(value: Route.steps) {
            HStack(spacing: Space.g4) {
                StepDial(steps: store.count, goal: store.goal.goal, gold: store.isNewBest, size: 52, compact: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Steps").tCap()
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        RollNumber(store.count, font: .numeral(28))
                        Text(store.goal.goal > 0 ? "of \(store.goal.goal.formatted())" : "paused").tCap()
                    }
                    Text(store.kind == .normal ? hourLine : store.goal.reason).tSub().lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
            }
            .panel()
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityIdentifier("stepsCard")
        .task { if !store.loaded { await store.connect() } }
    }

    private var hourLine: String {
        let h = Calendar.current.component(.hour, from: .now)
        let now = store.today.hours.indices.contains(h) ? store.today.hours[h] : 0
        return now >= StepRules.hourTarget ? "This hour's 250 is done." : "\(StepRules.hourTarget - now) more this hour keeps you moving."
    }
}
