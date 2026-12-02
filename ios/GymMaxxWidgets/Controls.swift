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

/// Adds the usual glass of water without opening Bruut (AddGlassIntent).
struct LogWaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.skyhuddle.bruut.control.log-water") {
            ControlWidgetButton(action: AddGlassIntent()) {
                Label("Add a Glass", systemImage: "drop.fill")
            }
        }
        .displayName("Log Water")
        .description("Adds your usual glass to today's water without opening Bruut.")
    }
}

/// Takes the usual glass off today without opening Bruut (RemoveGlassIntent).
struct RemoveWaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.skyhuddle.bruut.control.remove-water") {
            ControlWidgetButton(action: RemoveGlassIntent()) {
                Label("Remove a Glass", systemImage: "drop")
            }
        }
        .displayName("Remove Water")
        .description("Takes your usual glass off today's water without opening Bruut.")
    }
}
