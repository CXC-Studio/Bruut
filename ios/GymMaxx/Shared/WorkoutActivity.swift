import ActivityKit
import AppIntents
import Foundation

// The whole workout on the Lock Screen and in the Dynamic Island: the lift
// you're on, the set about to be logged and a LOG SET button, then rest
// with −15, +15 and Skip, then the next set. Compiled into the app and the
// widget extension: the extension draws it, and its buttons' intents run in
// the app's process, on the same WorkoutSession as the logger. Nothing here
// leans on the app's main-actor default; every isolation is written out.

/// One activity for the whole workout, started with it and ended when it's
/// finished or thrown away. It replaces the rest-only activity
/// (`RestActivityAttributes`, kept only so a launch can end leftovers).
nonisolated struct WorkoutActivityAttributes: ActivityAttributes {
    /// What the activity shows now. Small on purpose: an update is the
    /// whole state.
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        nonisolated enum Phase: String, Codable, Hashable, Sendable {
            /// A set to log: LOG SET is the button.
            case ready
            /// Resting before the set shown; LOG SET still logs it.
            case resting
            /// Every set is ticked, the workout isn't finished yet.
            case allIn
            /// Finished and saved: the last word before it ends.
            case finished
        }

        var phase: Phase
        /// "Bench Press"
        var lift: String
        /// The set about to be logged, from 1, and the lift's sets.
        var set: Int
        var of: Int
        /// What LOG SET logs: "230 × 6", "12 reps", "+25 × 6".
        var load: String
        /// The rest window while resting, for a countdown that ticks by itself.
        var restStarts: Date?
        var restEnds: Date?
        /// The last set logged was a record: that set, "235 × 5".
        var record: String?
        /// Sets ticked, of all the workout's sets.
        var done: Int
        var total: Int

        /// Rest is shown only while it hasn't run out.
        func isResting(at now: Date) -> Bool {
            guard phase == .resting, let end = restEnds else { return false }
            return end > now
        }
    }

    var workoutName: String
    var workoutStart: Date
}

/// When an activity goes stale, so iOS greys out a forgotten one: at the
/// end of rest (the view then shows the set as ready again), else a few
/// hours after the last change.
nonisolated enum WorkoutActivityTiming {
    static let forgottenAfter: TimeInterval = 3 * 60 * 60
    /// The finished card stays this long, then goes.
    static let finishedLingers: TimeInterval = 2 * 60

    static func staleDate(for state: WorkoutActivityAttributes.ContentState, now: Date) -> Date? {
        switch state.phase {
        case .finished: return nil
        case .resting:
            if let end = state.restEnds, end > now { return end }
            return now.addingTimeInterval(forgottenAfter)
        case .ready, .allIn: return now.addingTimeInterval(forgottenAfter)
        }
    }
}

// MARK: - Buttons

/// Hands the activity's buttons to the workout in the app. Live Activity
/// intents run in the app's process; the app's WorkoutSession sets the
/// handler as it's made, which on a cold launch from the Lock Screen can be
/// a moment after the intent starts, so the intent waits briefly for it.
/// In the widget extension the handler stays nil.
@MainActor
enum WorkoutControl {
    nonisolated enum Action: Sendable {
        case log, lessRest, moreRest, skipRest
    }

    static var handler: (@MainActor (Action) -> Void)?

    static func run(_ action: Action) async {
        var waited = 0
        while handler == nil, waited < 30 {
            try? await Task.sleep(for: .milliseconds(100))
            waited += 1
        }
        handler?(action)
    }
}

/// LOG SET: logs the set shown, exactly as the logger's button does.
nonisolated struct LogSetIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Log set" }
    static var isDiscoverable: Bool { false }
    init() {}
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.log)
        return .result()
    }
}

nonisolated struct LessRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "15 seconds less rest" }
    static var isDiscoverable: Bool { false }
    init() {}
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.lessRest)
        return .result()
    }
}

nonisolated struct MoreRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "15 seconds more rest" }
    static var isDiscoverable: Bool { false }
    init() {}
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.moreRest)
        return .result()
    }
}

nonisolated struct SkipWorkoutRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Skip rest" }
    static var isDiscoverable: Bool { false }
    init() {}
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.skipRest)
        return .result()
    }
}
