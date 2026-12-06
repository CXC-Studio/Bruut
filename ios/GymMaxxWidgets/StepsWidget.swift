import AppIntents
import SwiftUI
import WidgetKit

// Steps on the Home Screen and the Lock Screen (DESIGN.md "Widgets",
// Steps; steps-final.jpg). The small widget has a Style in Edit Widget,
// Track (the default, walker A riding the lane), Hourly or Stride, and a
// Walker switch; the medium is Hourly, the large adds the week and three
// insights. The Lock Screen's are the 20 segments as a ring, as a bar, and
// one line. The faces are Shared/WidgetFaces.swift and LockFaces.swift, so
// the app's screenshot gallery draws the same views. The app writes the
// numbers (StepsSnapshot) after reading Apple Health; the extension never
// queries Health itself.

/// The small widget's Style option: the same three names (and raw values)
/// as the in-app tile's (StepsTileStyle).
enum StepsStyleOption: String, AppEnum {
    case track, hourly, stride

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Style" }
    static var caseDisplayRepresentations: [StepsStyleOption: DisplayRepresentation] {
        [.track: DisplayRepresentation(title: "Track"), .hourly: DisplayRepresentation(title: "Hourly"),
         .stride: DisplayRepresentation(title: "Stride")]
    }

    var style: StepsTileStyle { StepsTileStyle(rawValue: rawValue) ?? .standard }
}

/// Edit Widget for the small Steps widget: Style and Walker.
struct StepsWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Steps" }
    static var description: IntentDescription? { IntentDescription("Pick how the small Steps widget draws your day.") }

    @Parameter(title: "Style", default: .track)
    var style: StepsStyleOption

    @Parameter(title: "Walker", default: true)
    var walker: Bool

    init() {}
}

struct StepsEntry: TimelineEntry {
    let date: Date
    let steps: StepsSnapshot?
    var style: StepsTileStyle = .standard
    var walker = true
    /// Which of the walker's three poses this refresh shows.
    var step = 0
}

/// The walker on a widget: no animation, but each refresh moves him to
/// the new spot (the system slides him) and on to the next of three poses,
/// Walk 2, Walk 4, Stand (steps-widget.html, round 2).
enum StepsWidgetWalker {
    static func pose(_ step: Int, met: Bool = false) -> (phase: Double, pose: WalkerPose) {
        // At the goal he holds his arms up (the art turns any walk into the
        // cheer there), so he never just stands.
        if met { return (.pi / 2, .walk) }
        return switch ((step % 3) + 3) % 3 {
        case 0: (.pi / 3, .walk)
        case 1: (.pi, .walk)
        default: (0, .stand)
        }
    }
}

/// Re-reads what the app last saved every 30 minutes, and at midnight.
enum StepsTimeline {
    static func load() -> StepsSnapshot? {
        if let s = StepsSnapshot.load() { return s }
        // An earlier build's WidgetSnapshot fields: today only, no week.
        let w = WidgetSnapshot.load()
        guard let steps = w.steps else { return nil }
        let day = Calendar.autoupdatingCurrent.startOfDay(for: .now)
        return StepsSnapshot(asOf: .distantPast, day: day, steps: steps, goal: w.stepGoal ?? 10_000,
                             hours: w.stepHours ?? Array(repeating: 0, count: 24), week: [])
    }

    static func entries(style: StepsTileStyle, walker: Bool) -> [StepsEntry] {
        let now = Date.now
        let snap = load()
        let cal = Calendar.autoupdatingCurrent
        var dates = [now, now.addingTimeInterval(StepsSnapshot.freshFor)]
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) { dates.append(midnight) }
        let first = Int(now.timeIntervalSince1970 / StepsSnapshot.freshFor)
        return dates.sorted().enumerated().map { i, d in
            StepsEntry(date: d, steps: snap, style: style, walker: walker, step: first + i)
        }
    }
}

struct StepsSmallProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StepsEntry { StepsEntry(date: .now, steps: .sample(now: .now)) }

    func snapshot(for configuration: StepsWidgetIntent, in context: Context) async -> StepsEntry {
        StepsEntry(date: .now, steps: context.isPreview ? .sample(now: .now) : StepsTimeline.load(),
                   style: configuration.style.style, walker: configuration.walker)
    }

    func timeline(for configuration: StepsWidgetIntent, in context: Context) async -> Timeline<StepsEntry> {
        Timeline(entries: StepsTimeline.entries(style: configuration.style.style, walker: configuration.walker),
                 policy: .atEnd)
    }
}

struct StepsMoreProvider: TimelineProvider {
    func placeholder(in context: Context) -> StepsEntry { StepsEntry(date: .now, steps: .sample(now: .now)) }

    func getSnapshot(in context: Context, completion: @escaping (StepsEntry) -> Void) {
        completion(StepsEntry(date: .now, steps: context.isPreview ? .sample(now: .now) : StepsTimeline.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StepsEntry>) -> Void) {
        completion(Timeline(entries: StepsTimeline.entries(style: .standard, walker: true), policy: .atEnd))
    }
}

/// The small Steps widget, with its Style.
struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: StepsSnapshot.widgetKind, intent: StepsWidgetIntent.self,
                               provider: StepsSmallProvider()) { entry in
            StepsWidgetView(entry: entry)
                .containerBackground(for: .widget) { FaceInk.surface }
                .widgetURL(URL(string: "bruut://health"))
        }
        .configurationDisplayName("Steps")
        .description("Today's steps: Track, Hourly or Stride.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

/// Steps medium (Hourly), large, and on the Lock Screen.
struct StepsMoreWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "steps-more", provider: StepsMoreProvider()) { entry in
            StepsWidgetView(entry: entry)
                .containerBackground(for: .widget) { FaceInk.surface }
                .widgetURL(URL(string: "bruut://health"))
        }
        .configurationDisplayName("Steps")
        .description("Today's steps by the hour, over the week, and on the Lock Screen.")
        .supportedFamilies([.systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

private struct StepsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StepsEntry

    var body: some View {
        let face = StepsFace.make(entry.steps, now: entry.date, calendar: .autoupdatingCurrent)
        switch family {
        case .accessoryCircular: StepsCircularFace(face: face)
        case .accessoryRectangular: StepsRectangularFace(face: face)
        case .accessoryInline: StepsInlineFace(face: face)
        case .systemMedium: StepsMediumFace(face: face)
        case .systemLarge: StepsLargeFace(face: face)
        default:
            let walk = StepsWidgetWalker.pose(entry.step, met: face.met)
            StepsSmallFace(face: face, style: entry.style, walker: entry.walker, phase: walk.phase, pose: walk.pose)
        }
    }
}
