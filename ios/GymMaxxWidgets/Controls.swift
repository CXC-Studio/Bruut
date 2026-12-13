import AppIntents
import SwiftUI
import WidgetKit

// Control Centre, Lock Screen and Action button controls.

/// Opens Bruut straight into today's workout (StartWorkoutIntent, an
/// OpenIntent compiled into the app and this extension).
struct StartWorkoutControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.skyhuddle.bruut.control.start-workout") {
            ControlWidgetButton(action: StartWorkoutIntent()) {
                Label("Start Workout", systemImage: "dumbbell.fill")
            }
        }
        .displayName("Start Workout")
        .description("Opens Bruut straight into today's workout.")
    }
}

/// Your drink as the app saved it ("12 oz"), so the controls say what one
/// tap adds. The app reloads the controls when it changes.
nonisolated struct DrinkSizeProvider: ControlValueProvider {
    var previewValue: String { "12 oz" }

    func currentValue() async throws -> String {
        WaterSnapshot.load()?.drinkText ?? "12 oz"
    }
}

/// Adds your drink without opening Bruut (AddGlassIntent): "Add 12 oz".
struct LogWaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WaterSnapshot.addControlKind, provider: DrinkSizeProvider()) { drink in
            ControlWidgetButton(action: AddGlassIntent()) {
                Label("Add \(drink)", systemImage: "drop.fill")
            }
        }
        .displayName("Log Water")
        .description("Adds your drink to today's water without opening Bruut.")
    }
}

/// Takes your drink off today without opening Bruut (RemoveGlassIntent).
struct RemoveWaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WaterSnapshot.removeControlKind, provider: DrinkSizeProvider()) { drink in
            ControlWidgetButton(action: RemoveGlassIntent()) {
                Label("Take off \(drink)", systemImage: "drop")
            }
        }
        .displayName("Remove Water")
        .description("Takes your drink off today's water without opening Bruut.")
    }
}
