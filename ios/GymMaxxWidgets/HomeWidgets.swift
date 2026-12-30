import SwiftUI
import WidgetKit

// Steps shortcut and Streak on the Lock Screen.

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
}

/// The streak on each day's own date (`WidgetSnapshot.current`).
struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: .now, snap: TrainingMode.featuresOn ? .sample : .empty) }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: .now, snap: context.isPreview && TrainingMode.featuresOn ? .sample : WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date.now
        let snapshot = WidgetSnapshot.stored() ?? .empty
        let entries = DayClock.marks(after: now).map { SnapshotEntry(date: $0, snap: snapshot.current(on: $0)) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// The legacy kind keeps installed Lock Screen shortcuts working.
struct StepShortcutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "readiness", provider: SnapshotProvider()) { _ in
            StepShortcut()
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(URL(string: "bruut://steps"))
        }
        .configurationDisplayName("Steps")
        .description("Open your Steps page in Bruut.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct StepShortcut: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    LabelText("Bruut", color: WS.vibrantGrey)
                    DisplayText("Steps", size: WS.name)
                    BodyText("Open steps", weight: .semibold, color: WS.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("Bruut Steps", systemImage: "figure.walk")
            default:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "figure.walk")
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Open Steps in Bruut")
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
                // Nothing known yet is a dash, never "0 weeks".
                NumberText(snap.knowsWeek ? "\(snap.streak)" : "–", size: WS.numberAccessory)
                LabelText(snap.streak == 1 ? "week" : "weeks", color: WS.vibrantGrey)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(snap.knowsWeek ? "Streak, \(snap.streak) \(snap.streak == 1 ? "week" : "weeks") on target"
                            : "Streak. Open Bruut to load it")
    }
}
