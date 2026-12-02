import SwiftUI

/// Today's steps as a half board: the tag with its icon, the count, the
/// steps ring on the right of it (it closes on a green check at the goal;
/// none while the goal is paused) and the goal under it, a chevron to the
/// Steps screen. The one steps tile, on Home beside the water card and on
/// Health's Today, so both read the same. The screen that shows it decides
/// where a tap goes.
struct StepsTile: View {
    var open: () -> Void
    /// Home's is "stepsTile"; Health's is "stepsCard", which the UI tests use.
    var identifier = "stepsTile"

    @State private var steps = StepsStore.shared
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        let goal = steps.goal.goal
        let progress: Double? = (steps.loaded && (goal > 0)) ? Double(steps.count) / Double(goal) : nil
        Button(action: open) {
            HalfBoard(icon: "figure.walk", title: "Steps") {
                HStack(alignment: .center, spacing: Space.g2) {
                    Text(steps.loaded ? steps.count.grouped : "–")
                        .font(.numeralTile)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Spacer(minLength: 0)
                    if let progress {
                        ProgressRing(progress: progress, value: "\(Self.percent(progress))", size: .row)
                    }
                }
                Spacer(minLength: 0)
                Text(subline(goal))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Steps")
            .accessibilityValue(spokenValue(goal, progress: progress))
            .zoomSource(ZoomID.steps, in: zoom, cornerRadius: Radius.card)
        }
        .pressFeel()
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }

    /// The ring's numeral: the percent of the goal, 99 at most while open.
    private static func percent(_ progress: Double) -> Int {
        min(99, max(0, Int((progress * 100).rounded(.down))))
    }

    private func subline(_ goal: Int) -> String {
        if !steps.loaded { return "From Apple Health" }
        if steps.count == 0 { return "None from Apple Health yet" }
        if goal <= 0 { return "Goal paused" }
        return steps.count >= goal ? "Goal \(goal.grouped) · met" : "Goal \(goal.grouped)"
    }

    private func spokenValue(_ goal: Int, progress: Double?) -> String {
        guard steps.loaded else { return "From Apple Health" }
        var bits = ["\(steps.count.grouped) today"]
        if let progress {
            bits.append(progress >= 1 ? "goal met" : "\(Self.percent(progress)) percent of \(goal.grouped)")
        } else {
            bits.append("goal paused")
        }
        return bits.joined(separator: ", ")
    }
}
