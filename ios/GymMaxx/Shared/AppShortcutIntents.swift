import AppIntents
import Foundation
import WidgetKit

// Intents the widget extension's controls and buttons run, so they're
// compiled into both targets. The app-only ones (Log water with an
// amount, today's plan, the App Shortcuts list) are in App/AppIntents.swift.

/// The places in Bruut an intent or a widget opens. The bruut:// host
/// each one has is the same one GymMaxxApp.route reads.
nonisolated enum BruutScreen: String, AppEnum, CaseIterable {
    case workout
    case plan
    case calendar
    case water
    case muscles
    case home
    case progress
    // Keep the serialized identifier used by existing shortcuts.
    case steps = "health"
    case healthHub

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Bruut Screen" }

    static var caseDisplayRepresentations: [BruutScreen: DisplayRepresentation] {
        [
            .workout: DisplayRepresentation(title: "Today's Workout"),
            .plan: DisplayRepresentation(title: "Today's Plan"),
            .calendar: DisplayRepresentation(title: "Workout Calendar"),
            .water: DisplayRepresentation(title: "Water"),
            .muscles: DisplayRepresentation(title: "Muscle Map"),
            .home: DisplayRepresentation(title: "Home"),
            .progress: DisplayRepresentation(title: "Progress"),
            .steps: DisplayRepresentation(title: "Steps"),
            .healthHub: DisplayRepresentation(title: "Health"),
        ]
    }

    var host: String {
        switch self {
        case .workout: "start"
        case .plan: "plan"
        case .calendar: "calendar"
        case .water: "water"
        case .muscles: "muscles"
        case .home: "home"
        case .progress: "progress"
        case .steps: "steps"
        case .healthHub: "health"
        }
    }

    var url: URL? { URL(string: "bruut://" + host) }
}

/// Hands a screen an intent asked for to the app. An intent that opens the
/// app can run before the app's views are up (a cold launch), so the
/// request waits until the app connects.
@MainActor
enum AppLinks {
    private static var handler: (@MainActor (BruutScreen) -> Void)?
    private static var pending: BruutScreen?

    static func open(_ screen: BruutScreen) {
        guard TrainingMode.adultConfirmed else { return }
        if let handler {
            handler(screen)
        } else {
            pending = screen
        }
    }

    /// The app calls this once its views are up; a request that came
    /// first is handled now.
    static func disconnect() { handler = nil; pending = nil }

    static func connect(_ handle: @escaping @MainActor (BruutScreen) -> Void) {
        handler = handle
        if let waiting = pending {
            pending = nil
            handle(waiting)
        }
    }
}

/// Start workout: opens Bruut straight into today's workout in the logger,
/// or back into the one under way. Siri, Spotlight, Shortcuts, the Action
/// button and the Control Centre control all run this. An OpenIntent in
/// both targets, as WidgetKit needs for a control that opens the app.
struct StartWorkoutIntent: OpenIntent {
    #if BRUUT_LOG_ONLY
    static var isDiscoverable: Bool { false }
    #endif
    static var title: LocalizedStringResource { "Start Workout" }
    static var description: IntentDescription? {
        IntentDescription("Opens Bruut straight into today's workout. A workout already under way picks up where you left it.")
    }

    @Parameter(title: "Open", default: .workout)
    var target: BruutScreen

    init() {}

    func perform() async throws -> some IntentResult {
        let screen = target
        await AppLinks.open(screen)
        return .result()
    }
}

/// The water widget's and control's "+ glass": your usual glass, without
/// opening the app. Run in the app (once it has connected) it goes
/// straight into WaterStore; run in the widget extension, which can't
/// reach WaterStore, it waits in the App Group inbox and the widget's
/// total moves on at once.
nonisolated struct AddGlassIntent: AppIntent {
    static var title: LocalizedStringResource { "Add a Glass of Water" }
    static var description: IntentDescription? { IntentDescription("Adds your usual glass to today's water.") }
    /// Shortcuts and Siri use Log Water, which takes an amount.
    static var isDiscoverable: Bool { false }

    init() {}

    func perform() async throws -> some IntentResult {
        if TrainingMode.adultConfirmed { await WaterIntake.addGlass() }
        return .result()
    }
}

/// The water widget's "−": takes the usual glass off today, the same way
/// as + glass: straight into WaterStore in the app, else via the inbox.
nonisolated struct RemoveGlassIntent: AppIntent {
    static var title: LocalizedStringResource { "Remove a Glass of Water" }
    static var description: IntentDescription? { IntentDescription("Takes your usual glass off today's water.") }
    static var isDiscoverable: Bool { false }

    init() {}

    func perform() async throws -> some IntentResult {
        if TrainingMode.adultConfirmed { await WaterIntake.removeGlass() }
        return .result()
    }
}

@MainActor
enum WaterIntake {
    /// Set by the app: logs the usual glass in WaterStore. Nil in the
    /// widget extension.
    static var handler: (@MainActor () -> Void)?
    /// Set by the app: takes the usual glass off in WaterStore.
    static var removeHandler: (@MainActor () -> Void)?

    static func removeGlass(now: Date = .now) {
        guard TrainingMode.adultConfirmed else { return }
        if let removeHandler {
            removeHandler()
            return
        }
        let snapshot = WaterSnapshot.load()
        // Nothing to take off today: nothing waits in the inbox either.
        guard let snapshot, snapshot.total(on: now, calendar: .autoupdatingCurrent) > 0.5 else { return }
        let ml = min(snapshot.glass, snapshot.total(on: now, calendar: .autoupdatingCurrent))
        WaterInbox.append(PendingWater(id: UUID(), date: now, milliliters: ml, remove: true))
        snapshot.adding(-ml, at: now, calendar: .autoupdatingCurrent).save()
        for kind in WaterSnapshot.widgetKinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
    }

    static func addGlass(now: Date = .now) {
        guard TrainingMode.adultConfirmed else { return }
        if let handler {
            handler()
            return
        }
        let snapshot = WaterSnapshot.load()
        WaterInbox.append(PendingWater(id: UUID(), date: now, milliliters: snapshot?.glass))
        if let snapshot {
            snapshot.adding(snapshot.glass, at: now, calendar: .autoupdatingCurrent).save()
        }
        for kind in WaterSnapshot.widgetKinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
    }
}
