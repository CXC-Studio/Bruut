import SwiftUI
import WidgetKit

// Readiness and Streak on the Lock Screen. On the Home Screen the State
// widget shows them (round 3 dropped their small sizes). Brightness and
// shape only: a disc with the gauge (up, pause, down + hatch) and the
// score; never a ring, since readiness can't close.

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

/// The readiness kind for a band.
func readinessKind(_ band: ReadinessBand) -> WidgetStateKind {
    switch band {
    case .ready: .ready
    case .hold: .hold
    case .backOff: .backOff
    }
}

/// The one line under a readiness word.
enum ReadinessCopy {
    static func line(_ band: ReadinessBand) -> String {
        switch band {
        case .ready: "Train as planned"
        case .hold: "Less volume today"
        case .backOff: "10% lighter, or rest"
        }
    }
}

// MARK: Readiness

struct ReadinessWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "readiness", provider: SnapshotProvider()) { entry in
            ReadinessView(snap: entry.snap)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(URL(string: "bruut://health"))
        }
        .configurationDisplayName("Readiness")
        .description("Today's score from your sleep and HRV: Ready, Hold or Back off.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct ReadinessView: View {
    @Environment(\.widgetFamily) private var family
    let snap: WidgetSnapshot

    var body: some View {
        let band = snap.readiness.map { ReadinessBand(score: $0) }
        Group {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        IconMarkView(height: 10)
                        LabelText(snap.readiness.map { "Readiness \($0)" } ?? "Readiness", color: WS.vibrantGrey)
                    }
                    HStack {
                        DisplayText(band?.word ?? "No data", size: 26)
                        Spacer(minLength: 2)
                        if let band { DiscMark(kind: readinessKind(band), diameter: WS.slotAccessoryRow) }
                    }
                    BodyText(band.map { ReadinessCopy.line($0) } ?? "Check in in Bruut", weight: .semibold, color: WS.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label(band.map { "\($0.word) · \(snap.readiness ?? 0)" } ?? "Readiness · check in",
                      systemImage: "gauge.with.dots.needle.67percent")
            default:
                ZStack {
                    AccessoryWidgetBackground()
                    if let band, band == .backOff {
                        DiscHatch().stroke(Color.white.opacity(0.22), lineWidth: 3).clipShape(Circle())
                    }
                    VStack(spacing: 1) {
                        Glyph(band.map { StateTint.glyph(readinessKind($0)) } ?? "gauge1", size: 18)
                        NumberText(snap.readiness.map { "\($0)" } ?? "–", size: 22)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(band.map { "Readiness \(snap.readiness ?? 0), \($0.word)" } ?? "Readiness, no data yet")
    }
}

// MARK: Streak

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "streak", provider: SnapshotProvider()) { entry in
            StreakView(snap: entry.snap)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(URL(string: "bruut://home"))
        }
        .configurationDisplayName("Streak")
        .description("Weeks on target in a row.")
        .supportedFamilies([.accessoryCircular])
    }
}

private struct StreakView: View {
    let snap: WidgetSnapshot

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Glyph("chev", size: 12)
                NumberText("\(snap.streak)", size: 22)
                LabelText("Wks", color: WS.vibrantGrey)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Streak, \(snap.streak) \(snap.streak == 1 ? "week" : "weeks") on target")
    }
}
