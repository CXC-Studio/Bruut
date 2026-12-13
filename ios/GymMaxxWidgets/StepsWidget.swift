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
// numbers (StepsSnapshot) after reading Apple Health, also when Health
// wakes it in the background (StepsWake); the extension reads today's
// steps itself when the phone is unlocked (TodaySteps). A missing query
// hides the count. The widget never asks for Health access.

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

/// What the Steps widgets show: the app's snapshot (goal, week, usual day)
/// with today read fresh from Apple Health when the phone lets the widget
/// read it (`TodaySteps`). Read again every 30 minutes in the day, hourly
/// overnight, and at midnight (`TodaySteps.nextRefresh`).
enum StepsTimeline {
    /// Require current access and a dated snapshot with a fresh reading.
    static func current(now: Date = .now) async -> StepsSnapshot? {
        guard TrainingMode.adultConfirmed, TrainingMode.stepsRequested else { return nil }
        let cal = Calendar.autoupdatingCurrent
        let fresh = await TodaySteps.read(now: now, calendar: cal)
        guard TrainingMode.adultConfirmed, TrainingMode.stepsRequested, !Task.isCancelled, cal.isDateInToday(now) else { return nil }
        return TodaySteps.merged(fresh, into: StepsSnapshot.load(), now: now, calendar: cal)
    }

    /// At midnight hide the previous day's readings until the next query.
    static func timeline(style: StepsTileStyle, walker: Bool) async -> Timeline<StepsEntry> {
        let now = Date.now
        let snap = await current(now: now)
        let cal = Calendar.autoupdatingCurrent
        var dates = [now]
        var refresh = TodaySteps.nextRefresh(after: now, calendar: cal)
        if snap?.adjustAfterLegs == true, let end = snap?.legFinish?.addingTimeInterval(StepAdjustment.window),
           end > now, cal.isDate(end, inSameDayAs: now) {
            dates.append(end)
            refresh = min(refresh, end)
        }
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) { dates.append(midnight) }
        // Each refresh moves the walker on to his next pose.
        let first = Int(now.timeIntervalSince1970 / StepsSnapshot.freshFor)
        let entries = dates.enumerated().map { i, d in
            StepsEntry(date: d, steps: i == 0 ? snap : nil, style: style, walker: walker, step: first + i)
        }
        return Timeline(entries: entries, policy: .after(refresh))
    }
}

struct StepsSmallProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StepsEntry { StepsEntry(date: .now, steps: TrainingMode.adultConfirmed ? .sample(now: .now) : nil) }

    func snapshot(for configuration: StepsWidgetIntent, in context: Context) async -> StepsEntry {
        let steps: StepsSnapshot?
        if context.isPreview { steps = TrainingMode.adultConfirmed ? .sample(now: .now) : nil } else { steps = await StepsTimeline.current() }
        return StepsEntry(date: .now, steps: steps, style: configuration.style.style, walker: configuration.walker)
    }

    func timeline(for configuration: StepsWidgetIntent, in context: Context) async -> Timeline<StepsEntry> {
        await StepsTimeline.timeline(style: configuration.style.style, walker: configuration.walker)
    }
}

struct StepsMoreProvider: TimelineProvider {
    func placeholder(in context: Context) -> StepsEntry { StepsEntry(date: .now, steps: TrainingMode.adultConfirmed ? .sample(now: .now) : nil) }

    func getSnapshot(in context: Context, completion: @escaping (StepsEntry) -> Void) {
        if context.isPreview {
            completion(StepsEntry(date: .now, steps: TrainingMode.adultConfirmed ? .sample(now: .now) : nil))
            return
        }
        // WidgetKit's handler, called once from the read.
        nonisolated(unsafe) let done = completion
        Task {
            let steps = await StepsTimeline.current()
            done(StepsEntry(date: .now, steps: steps))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StepsEntry>) -> Void) {
        nonisolated(unsafe) let done = completion
        Task {
            let timeline = await StepsTimeline.timeline(style: .standard, walker: true)
            done(timeline)
        }
    }
}

/// The small Steps widget, with its Style.
struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: StepsSnapshot.widgetKind, intent: StepsWidgetIntent.self,
                               provider: StepsSmallProvider()) { entry in
            StepsWidgetView(entry: entry)
                .privacySensitive()
                .containerBackground(for: .widget) { FaceInk.surface }
                .widgetURL(URL(string: "bruut://steps"))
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
                .privacySensitive()
                .containerBackground(for: .widget) { FaceInk.surface }
                .widgetURL(URL(string: "bruut://steps"))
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
        // Treat an expired reduction or a later opt-out as a stale timeline.
        let reduced = entry.steps?.adjustAfterLegs == true &&
            StepAdjustment.active(finish: entry.steps?.legFinish, at: entry.date)
        let eligible = !reduced || (StepAdjustment.enabled(in: TrainingMode.store) &&
            StepAdjustment.active(finish: entry.steps?.legFinish, at: .now))
        let current = TrainingMode.adultConfirmed && TrainingMode.stepsRequested && eligible &&
            Calendar.autoupdatingCurrent.isDateInToday(entry.date)
        let face = StepsFace.make(current ? entry.steps : nil, now: entry.date, calendar: .autoupdatingCurrent)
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
