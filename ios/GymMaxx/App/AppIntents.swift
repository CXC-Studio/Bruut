import AppIntents
import Foundation

// Bruut's App Shortcuts: Siri, Spotlight, Shortcuts and the Action button
// find these with no setup. Start Workout and the "+ glass" button live in
// Shared/AppShortcutIntents.swift, because the widget extension's controls
// run them too. These run in the app's process.

#if !BRUUT_LOG_ONLY
/// Log water: an amount in the unit Bruut shows water in, or the usual
/// glass when none is given. Runs in the app's process without opening
/// it, straight into WaterStore (and Apple Health, when that's on).
struct LogWaterIntent: AppIntent {
    static var title: LocalizedStringResource { "Log Water" }
    static var description: IntentDescription? {
        IntentDescription("Adds a drink to today's water. Leave the amount empty for your usual glass.")
    }

    @Parameter(title: "Amount", description: "In the unit Bruut shows water in: ounces or millilitres.")
    var amount: Double?

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard TrainingMode.adultConfirmed else { return .result(dialog: "Open Bruut to check your training mode.") }
        let amount = self.amount
        let line = try await HomeWidgets.logWater(amount)
        return .result(dialog: "\(line)")
    }
}

/// Remove water: takes the usual glass off today, newest drink first. Runs
/// in the app's process without opening it.
struct RemoveWaterIntent: AppIntent {
    static var title: LocalizedStringResource { "Remove a Glass of Water" }
    static var description: IntentDescription? {
        IntentDescription("Takes your usual glass off today's water, newest drink first.")
    }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard TrainingMode.adultConfirmed else { return .result(dialog: "Open Bruut to check your training mode.") }
        let line = await HomeWidgets.removeWater()
        return .result(dialog: "\(line)")
    }
}

/// Show today's plan: opens Bruut on the Start tab, today's workout laid out.
struct ShowTodayPlanIntent: OpenIntent {
    static var title: LocalizedStringResource { "Show Today's Plan" }
    static var description: IntentDescription? { IntentDescription("Opens Bruut on today's workout plan.") }

    @Parameter(title: "Open", default: .plan)
    var target: PlanScreen

    init() {}

    func perform() async throws -> some IntentResult {
        await AppLinks.open(.plan)
        return .result()
    }
}

/// What Show Today's Plan opens. Each intent that opens the app needs a
/// target type of its own, so this one can't share BruutScreen.
nonisolated enum PlanScreen: String, AppEnum, CaseIterable {
    case plan

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Bruut Plan" }

    static var caseDisplayRepresentations: [PlanScreen: DisplayRepresentation] {
        [.plan: DisplayRepresentation(title: "Today's Plan")]
    }
}

#endif

/// Why Log Water couldn't log, in words Siri can say.
nonisolated enum LogWaterError: Error, CustomLocalizedStringResourceConvertible {
    case invalidAmount

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .invalidAmount: "Bruut can log 1 ml to 5 litres at a time. Try another amount."
        }
    }
}

#if !BRUUT_LOG_ONLY
/// The phrases name the app, as Siri requires.
nonisolated struct BruutShortcuts: AppShortcutsProvider {
    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartWorkoutIntent(),
            phrases: [
                "Start my workout in \(.applicationName)",
                "Start today's workout in \(.applicationName)",
                "Start a \(.applicationName) workout",
                "Resume my \(.applicationName) workout",
            ],
            shortTitle: "Start Workout",
            systemImageName: "dumbbell.fill"
        )
        AppShortcut(
            intent: LogWaterIntent(),
            phrases: [
                "Log water in \(.applicationName)",
                "Log a glass of water in \(.applicationName)",
                "Add water in \(.applicationName)",
            ],
            shortTitle: "Log Water",
            systemImageName: "drop.fill"
        )
        AppShortcut(
            intent: RemoveWaterIntent(),
            phrases: [
                "Remove a glass of water in \(.applicationName)",
                "Take off a glass of water in \(.applicationName)",
            ],
            shortTitle: "Remove Water",
            systemImageName: "drop"
        )
        AppShortcut(
            intent: ShowTodayPlanIntent(),
            phrases: [
                "Show today's plan in \(.applicationName)",
                "Show my \(.applicationName) plan",
                "What's my workout today in \(.applicationName)",
            ],
            shortTitle: "Today's Plan",
            systemImageName: "list.bullet.clipboard"
        )
    }
}
#endif
