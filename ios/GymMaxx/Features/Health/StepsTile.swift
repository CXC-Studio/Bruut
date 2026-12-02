import SwiftUI

/// Today's steps as a half tile: the count, a thin bar to the goal and the
/// goal under it, a chevron to the Steps screen. The one steps tile, on
/// Home beside the water card and on Health's Today, so both read the
/// same. The screen that shows it decides where a tap goes.
struct StepsTile: View {
    var open: () -> Void
    /// Home's is "stepsTile"; Health's is "stepsCard", which the UI tests use.
    var identifier = "stepsTile"

    @State private var steps = StepsStore.shared
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        let goal = steps.goal.goal
        Button(action: open) {
            StatCard(icon: .symbol("figure.walk"), label: "Steps",
                     value: steps.loaded ? steps.count.grouped : "–", unit: nil, minHeight: 118) {
                VStack(alignment: .leading, spacing: 6) {
                    Bar(value: goal > 0 ? Double(steps.count) / Double(goal) : 0, tint: Sprint.coral, height: 4)
                    Text(subline(goal))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Sprint.faint)
                    .padding(.top, 15)
                    .padding(.trailing, 12)
            }
            .contentShape(.rect)
            .zoomSource(ZoomID.steps, in: zoom, cornerRadius: 18)
        }
        .pressFeel()
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }

    private func subline(_ goal: Int) -> String {
        if !steps.loaded { return "From Apple Health" }
        if steps.count == 0 { return "None from Apple Health yet" }
        return goal > 0 ? "Goal \(goal.grouped)" : "Goal paused"
    }
}
