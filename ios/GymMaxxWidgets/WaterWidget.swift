import AppIntents
import SwiftUI
import WidgetKit

// Today's water on the Home Screen and the Lock Screen (DESIGN.md "Water
// styles"; water-styles-1.jpg, water-styles-2.jpg). The small widget has a
// Style in Edit Widget: Bottle (the default), Loop or Glasses; the medium
// keeps the bottle with "−" and "Add 12 oz". Every add is your drink, the
// one size the app saves (WaterSnapshot.glass): AddGlassIntent and
// RemoveGlassIntent log it without opening the app. The faces are
// Shared/WidgetFaces.swift and LockFaces.swift, so the app's screenshot
// gallery draws the same views. The total is the app's WaterStore as it
// last wrote it, plus any drinks tapped here since.

/// The small widget's Style option: the same names (and raw values) as the
/// in-app tile's (WaterTileStyle). Your drink is not an option: it is the
/// app's, so every widget adds the same amount.
enum WaterStyleOption: String, AppEnum {
    case bottle, loop, glasses

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Style" }
    static var caseDisplayRepresentations: [WaterStyleOption: DisplayRepresentation] {
        [.bottle: DisplayRepresentation(title: "Bottle"), .loop: DisplayRepresentation(title: "Loop"),
         .glasses: DisplayRepresentation(title: "Glasses")]
    }

    var style: WaterTileStyle { WaterTileStyle(rawValue: rawValue) ?? .standard }
}

/// Edit Widget for the small Water widget: Style only.
struct WaterWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Water" }
    static var description: IntentDescription? { IntentDescription("Pick how the small Water widget draws your day.") }

    @Parameter(title: "Style", default: .bottle)
    var style: WaterStyleOption

    init() {}
}

struct WaterWidgetEntry: TimelineEntry {
    let date: Date
    /// Nil until the app has written one.
    let snap: WaterSnapshot?
    var style: WaterTileStyle = .standard
}

/// The saved total now, and an empty day at midnight.
enum WaterTimeline {
    static func entries(style: WaterTileStyle) -> [WaterWidgetEntry] {
        let snap = WaterSnapshot.load()
        let now = Date.now
        let cal = Calendar.autoupdatingCurrent
        var entries = [WaterWidgetEntry(date: now, snap: snap, style: style)]
        if let next = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) {
            entries.append(WaterWidgetEntry(date: cal.startOfDay(for: next), snap: snap, style: style))
        }
        return entries
    }
}

struct WaterSmallProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WaterWidgetEntry {
        WaterWidgetEntry(date: .now, snap: TrainingMode.adultConfirmed ? WaterSnapshot.sample(now: .now) : nil)
    }

    func snapshot(for configuration: WaterWidgetIntent, in context: Context) async -> WaterWidgetEntry {
        let now = Date.now
        return WaterWidgetEntry(date: now, snap: context.isPreview && TrainingMode.adultConfirmed ? WaterSnapshot.sample(now: now) : WaterSnapshot.load(),
                                style: configuration.style.style)
    }

    func timeline(for configuration: WaterWidgetIntent, in context: Context) async -> Timeline<WaterWidgetEntry> {
        Timeline(entries: WaterTimeline.entries(style: configuration.style.style), policy: .atEnd)
    }
}

struct WaterMoreProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterWidgetEntry {
        WaterWidgetEntry(date: .now, snap: TrainingMode.adultConfirmed ? WaterSnapshot.sample(now: .now) : nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (WaterWidgetEntry) -> Void) {
        let now = Date.now
        completion(WaterWidgetEntry(date: now, snap: context.isPreview && TrainingMode.adultConfirmed ? WaterSnapshot.sample(now: now) : WaterSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterWidgetEntry>) -> Void) {
        completion(Timeline(entries: WaterTimeline.entries(style: .standard), policy: .atEnd))
    }
}

/// The small Water widget, with its Style.
struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WaterSnapshot.widgetKind, intent: WaterWidgetIntent.self,
                               provider: WaterSmallProvider()) { entry in
            WaterWidgetView(entry: entry)
                .containerBackground(for: .widget) { FaceInk.surface }
                .widgetURL(BruutScreen.water.url)
        }
        .configurationDisplayName("Water")
        .description("Today's water: Bottle, Loop or Glasses, and your drink in one tap.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

/// Water medium and on the Lock Screen.
struct WaterMoreWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "water-more", provider: WaterMoreProvider()) { entry in
            WaterWidgetView(entry: entry)
                .containerBackground(for: .widget) { FaceInk.surface }
                .widgetURL(BruutScreen.water.url)
        }
        .configurationDisplayName("Water")
        .description("Today's water in the bottle, your drink on or off in one tap, and on the Lock Screen.")
        .supportedFamilies([.systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

private struct WaterWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WaterWidgetEntry

    var body: some View {
        let face = WaterFace.make(entry.snap, now: entry.date, calendar: .autoupdatingCurrent)
        switch family {
        case .accessoryCircular:
            if face.loaded && !face.met {
                // The whole disc adds your drink.
                Button(intent: AddGlassIntent()) { WaterCircularFace(face: face) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(WaterWidgetSpeech.line(face)) Add \(face.drinkText).")
            } else {
                WaterCircularFace(face: face)
            }
        case .accessoryRectangular: WaterRectangularFace(face: face)
        case .accessoryInline: WaterInlineFace(face: face)
        case .systemMedium: WaterMediumFace(face: face, interactive: true)
        default: WaterSmallFace(face: face, style: entry.style, interactive: true)
        }
    }
}
