import ActivityKit
import Foundation

/// Shared by the app and the widget extension: the lock screen and
/// Dynamic Island rest timer.
nonisolated struct RestActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        /// Lift being trained, like "Bench Press".
        var lift: String
        /// What comes after rest, like "set 3" or the next lift.
        var next: String
        /// Rest window. When resting is false the timer shows workout time.
        var restStarts: Date
        var restEnds: Date
        var resting: Bool
    }

    var workoutName: String
    var workoutStart: Date
}
