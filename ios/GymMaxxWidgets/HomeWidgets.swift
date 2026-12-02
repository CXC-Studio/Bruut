import SwiftUI
import WidgetKit

// Readiness and Streak on the round-2 grid: on the Home Screen they're the
// State widget's bands (one look for one state); on the Lock Screen,
// brightness and shape only.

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

/// "Nothing yet" on the card.
private struct Calm: View {
    let tag: String
    let title: String
    let line: String

    var body: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: tag) }
            VStack(alignment: .leading, spacing: 7) {
                Spacer(minLength: 0)
                DisplayText(title, size: WS.d32)
                BodyText(line)
            }
            .padding(WS.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }
}

// MARK: Readiness

struct ReadinessWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "readiness", provider: SnapshotProvider()) { entry in
            ReadinessView(snap: entry.snap, date: entry.date)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(URL(string: "bruut://health"))
        }
        .configurationDisplayName("Readiness")
        .description("Today's score from your sleep and HRV: Ready, Hold or Back off.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

private struct ReadinessView: View {
    @Environment(\.widgetFamily) private var family
    let snap: WidgetSnapshot
    let date: Date

    var body: some View {
        let band = snap.readiness.map { ReadinessBand(score: $0) }
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(snap.readiness ?? 0), in: 0...100) {
                Glyph("gauge2", size: 10)
            } currentValueLabel: {
                VStack(spacing: 0) {
                    DisplayText(snap.readiness.map { "\($0)" } ?? "–", size: WS.d22)
                    if let band { Text(band.word.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(WS.vibrantGrey) }
                }
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    LabelText(snap.readiness.map { "Readiness \($0)" } ?? "Readiness", color: WS.vibrantGrey)
                    DisplayText(band?.word ?? "No data", size: WS.d32)
                    BodyText(band.map { ReadinessCopy.line($0) } ?? "Check in in Bruut", color: WS.vibrantGrey)
                }
                Spacer(minLength: 2)
                if let band { GaugeGlyph(size: 24, color: .white, band: band) }
            }
        case .accessoryInline:
            Text(band.map { "\($0.word) · \(snap.readiness ?? 0)" } ?? "Readiness · check in")
        default:
            if let score = snap.readiness, let band {
                StateCard(state: .readiness(band, score: score), today: nil, date: date, size: .systemSmall)
            } else {
                Calm(tag: "Ready?", title: "No data", line: "Wear your Watch to bed")
            }
        }
    }
}

/// The one line under a readiness band.
enum ReadinessCopy {
    static func line(_ band: ReadinessBand) -> String {
        switch band {
        case .ready: "Train as planned"
        case .hold: "Same weights, less volume"
        case .backOff: "10% lighter, or rest"
        }
    }
}

// MARK: Streak

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "streak", provider: SnapshotProvider()) { entry in
            StreakView(snap: entry.snap, date: entry.date)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(URL(string: "bruut://home"))
        }
        .configurationDisplayName("Streak")
        .description("Weeks on target in a row.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

private struct StreakView: View {
    @Environment(\.widgetFamily) private var family
    let snap: WidgetSnapshot
    let date: Date

    var body: some View {
        if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Glyph("chev", size: 12)
                    DisplayText("\(snap.streak)", size: WS.d22)
                    LabelText("Wks", color: WS.vibrantGrey)
                }
            }
        } else if snap.streak > 0 {
            StateCard(state: .streak(weeks: snap.streak), today: nil, date: date, size: .systemSmall)
        } else {
            let done = snap.week.filter { $0 }.count
            Calm(tag: "Streak", title: "Week one",
                 line: snap.week.isEmpty ? "Your streak starts here" : "\(done) of \(snap.week.count) this week")
        }
    }
}
