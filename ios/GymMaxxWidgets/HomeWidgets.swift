import SwiftUI
import WidgetKit

private let coral = Color(red: 1.0, green: 0.42, blue: 0.29)
private let green = Color(red: 0.37, green: 0.83, blue: 0.54)
private let amber = Color(red: 1.0, green: 0.70, blue: 0.25)
private let muted = Color(white: 0.6)

private func display(_ size: CGFloat) -> Font {
    .system(size: size, weight: .heavy).width(.condensed).italic()
}

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
}

/// One entry now and a refresh at 7 AM, when readiness changes.
struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: .now, snap: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: .now, snap: context.isPreview ? .sample : WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let cal = Calendar.current
        var next = cal.date(bySettingHour: 7, minute: 0, second: 0, of: .now) ?? .now
        if next <= .now { next = cal.date(byAdding: .day, value: 1, to: next) ?? next.addingTimeInterval(86_400) }
        completion(Timeline(entries: [SnapshotEntry(date: .now, snap: WidgetSnapshot.load())], policy: .after(next)))
    }
}

private struct Label2: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(muted)
    }
}

// MARK: Readiness

struct ReadinessWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "readiness", provider: SnapshotProvider()) { entry in
            ReadinessView(snap: entry.snap)
                .containerBackground(Color.black, for: .widget)
                .widgetURL(URL(string: "bruut://health"))
        }
        .configurationDisplayName("Readiness")
        .description("Today's score from your sleep and HRV.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

private struct ReadinessView: View {
    @Environment(\.widgetFamily) private var family
    let snap: WidgetSnapshot

    private var tint: Color {
        guard let r = snap.readiness else { return muted }
        // The app's one set of bands: green for Ready, amber for Hold and Back off.
        return ReadinessBand(score: r) == .ready ? green : amber
    }

    var body: some View {
        if family == .accessoryCircular {
            Gauge(value: Double(snap.readiness ?? 0), in: 0...100) {
                Text("R")
            } currentValueLabel: {
                Text(snap.readiness.map(String.init) ?? "–")
            }
            .gaugeStyle(.accessoryCircularCapacity)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Label2(text: "Readiness")
                Spacer(minLength: 0)
                ZStack {
                    Circle().stroke(Color.white.opacity(0.12), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: Double(snap.readiness ?? 0) / 100)
                        .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(snap.readiness.map(String.init) ?? "?")
                        .font(display(30)).monospacedDigit()
                }
                .frame(width: 70, height: 70)
                Spacer(minLength: 0)
                Text(snap.readiness == nil ? "No data yet" : snap.verdict)
                    .font(.caption.weight(.semibold)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: Streak

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "streak", provider: SnapshotProvider()) { entry in
            StreakView(snap: entry.snap)
                .containerBackground(Color.black, for: .widget)
                .widgetURL(URL(string: "bruut://home"))
        }
        .configurationDisplayName("Streak")
        .description("Weeks on target in a row, and this week's sessions.")
        .supportedFamilies([.systemSmall])
    }
}

private struct StreakView: View {
    let snap: WidgetSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label2(text: "Streak")
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: "flame.fill").font(.title3).foregroundStyle(coral)
                Text("\(snap.streak)").font(display(52)).monospacedDigit()
            }
            Text(snap.streak == 1 ? "week" : "weeks").font(.caption.weight(.semibold)).foregroundStyle(muted)
            if !snap.week.isEmpty {
                Text("\(snap.week.filter { $0 }.count) of \(snap.week.count) this week").font(.caption2.weight(.semibold)).foregroundStyle(muted)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                ForEach(Array(snap.week.enumerated()), id: \.offset) { _, on in
                    Capsule().fill(on ? coral : Color.white.opacity(0.16)).frame(height: 6)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Today

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: SnapshotProvider()) { entry in
            TodayView(snap: entry.snap)
                .containerBackground(Color.black, for: .widget)
                .widgetURL(URL(string: "bruut://start"))
        }
        .configurationDisplayName("Today's workout")
        .description("What's next, one tap from starting.")
        .supportedFamilies([.systemMedium])
    }
}

private struct TodayView: View {
    let snap: WidgetSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label2(text: "Today")
                Spacer()
                // Only a program that counts weeks has one to show.
                if snap.programWeek > 0 {
                    Text("WEEK \(snap.programWeek)").font(.caption2.weight(.bold)).foregroundStyle(coral)
                }
            }
            Spacer(minLength: 0)
            // Before the app has written today's plan, say so instead of guessing.
            Text(snap.workoutName.isEmpty ? "OPEN BRUUT" : snap.workoutName.uppercased()).font(display(34)).lineLimit(1).minimumScaleFactor(0.7)
            Text(snap.workoutDetail.isEmpty ? "Your plan shows here once the app has it." : snap.workoutDetail)
                .font(.caption.weight(.semibold)).foregroundStyle(muted).lineLimit(1)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Image(systemName: "dumbbell.fill")
                Text("Start")
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.black)
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(coral, in: .capsule)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
