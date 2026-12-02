import SwiftUI
import WidgetKit

private let coral = Color(red: 1.0, green: 0.42, blue: 0.29)
private let muted = Color(white: 0.6)

private func display(_ size: CGFloat) -> Font {
    .system(size: size, weight: .heavy).width(.condensed).italic()
}

/// Re-reads the steps the app last saved every 30 minutes.
struct StepsProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: .now, snap: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: .now, snap: context.isPreview ? .sample : WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        completion(Timeline(entries: [SnapshotEntry(date: .now, snap: WidgetSnapshot.load())],
                            policy: .after(.now.addingTimeInterval(30 * 60))))
    }
}

/// Steps on the Lock Screen and Home Screen: the ring, what's left, and
/// the day by the hour.
struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "steps", provider: StepsProvider()) { entry in
            StepsWidgetView(snap: entry.snap)
                .containerBackground(Color.black, for: .widget)
                .widgetURL(URL(string: "bruut://health"))
        }
        .configurationDisplayName("Steps")
        .description("Today's steps against a goal that knows you lift.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct StepsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let snap: WidgetSnapshot

    /// No count until the app has read Apple Health: a dash, never a sample.
    private var known: Bool { snap.steps != nil }
    private var steps: Int { snap.steps ?? 0 }
    private var goal: Int { snap.stepGoal ?? 0 }
    private var progress: Double { goal > 0 ? Double(steps) / Double(goal) : 0 }
    private var count: String { known ? steps.formatted() : "–" }
    private var short: String {
        guard known else { return "–" }
        return steps >= 1_000 ? String(format: "%.1fk", Double(steps) / 1_000) : "\(steps)"
    }
    private var left: String {
        guard known else { return "Open Bruut" }
        guard goal > 0 else { return "Goal paused" }
        return steps >= goal ? (progress >= 2 ? "\(Int(progress))x goal" : "Goal hit") : "\((goal - steps).formatted()) to go"
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: min(progress, 1)) {
                Image(systemName: "figure.walk")
            } currentValueLabel: {
                Text(short)
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("Steps · \(left)").font(.caption.weight(.semibold))
                Text(count).font(display(26)).monospacedDigit()
                Gauge(value: min(progress, 1)) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
            }
        case .accessoryInline:
            Text("\(count) steps · \(left)")
        default:
            small
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("STEPS").font(.caption2.weight(.bold)).foregroundStyle(muted)
                    Text(count).font(display(30)).monospacedDigit().minimumScaleFactor(0.7)
                    Text(left).font(.caption2.weight(.semibold)).foregroundStyle(muted)
                }
                Spacer(minLength: 0)
                ZStack {
                    Circle().stroke(Color.white.opacity(0.12), lineWidth: 5)
                    Circle().trim(from: 0, to: min(progress, 1))
                        .stroke(coral, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    if progress > 1 {
                        Circle().trim(from: 0, to: min(progress - 1, 1))
                            .stroke(Color(red: 1, green: 0.58, blue: 0.46), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                }
                .frame(width: 34, height: 34)
            }
            Spacer(minLength: 0)
            let hours = snap.stepHours ?? []
            let top = max(250, hours.max() ?? 0)
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(Array(hours.enumerated()), id: \.offset) { _, v in
                    Capsule()
                        .fill(v >= 250 ? coral : Color.white.opacity(0.25))
                        .frame(maxWidth: .infinity)
                        .frame(height: max(2, CGFloat(v) / CGFloat(top) * 40))
                }
            }
            .frame(height: 40, alignment: .bottom)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(known ? "\(count) steps. \(left)." : "No steps yet. Open Bruut to read Apple Health.")
    }
}
