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
        // Added for the state set (Dec 2026). Optional with no value by
        // default, so a state from an older build still decodes and the
        // memberwise init keeps its old shape.
        /// The shown lift's sets ticked, for its own dots on its last set.
        var liftDone: Int? = nil
        /// The lift the record in `record` was set on: the shown lift can
        /// already be the next one.
        var recordLift: String? = nil
        /// Weight moved so far, ticked sets only, in lb.
        var volume: Int? = nil
        /// Records set in this workout.
        var records: Int? = nil
        /// Time trained once finished, pauses left out, in seconds.
        var duration: Int? = nil
        /// When the last set was ticked, for "No set logged for 45 min".
        var lastLogged: Date? = nil
        // Round 2 (Dec 2026), optional for the same reason.
        /// The shown lift's kit as a glyph key (LiftGlyph): barbell,
        /// dumbbell, stack, body.
        var glyph: String? = nil
        /// The whole workout's working sets grouped by lift (WorkoutTrack).
        var track: String? = nil
        /// A barbell load's plates for one side, heaviest first, from the
        /// app's bar and plate settings. Nil for anything else.
        var plates: [Double]? = nil

        /// Rest is shown only while it hasn't run out.
        func isResting(at now: Date) -> Bool {
            guard phase == .resting, let end = restEnds else { return false }
            return end > now
        }
    }

    var workoutName: String
    var workoutStart: Date
}

/// When an activity goes stale: at the end of rest (the view then shows
/// GO, the set to log now), else 45 minutes after the last change, when it
/// asks "Still training?" with Keep going and Finish.
nonisolated enum WorkoutActivityTiming {
    static let forgottenAfter: TimeInterval = 45 * 60
    /// The finished card stays this long, then goes: within the HIG's
    /// 15–30 minutes for a summary.
    static let finishedLingers: TimeInterval = 15 * 60

    /// The update that ends a rest by itself (not Skip, not a log): it
    /// carries an alert, so the screen wakes for GO.
    static func restRanOut(from old: WorkoutActivityAttributes.ContentState?,
                           to new: WorkoutActivityAttributes.ContentState, now: Date) -> Bool {
        guard let old, (old.phase == .resting), let end = old.restEnds, (end <= now.addingTimeInterval(1)) else { return false }
        return (new.phase == .ready) && (new.lift == old.lift) && (new.set == old.set) && (new.done == old.done)
    }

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

// MARK: - Looks

/// Which of the activity's looks to draw, from its state and whether it has
/// gone stale. Pure, so the choice is tested without ActivityKit.
nonisolated enum LiveLook: Hashable, Sendable {
    /// A set to log, LOG SET beside it.
    case setReady
    /// The lift's last set: its own dots, the tag reads LAST SET.
    case lastSet
    /// Rest running: the steel band and its countdown.
    case resting
    /// Rest between lifts: the countdown and the next lift's first set.
    case nextLift
    /// Rest ran out: the primary band that is LOG SET.
    case go
    /// The last set logged was a record: the gold band, the next set under it.
    case record
    /// Every set ticked: FINISH.
    case allIn
    /// Nothing changed for a while: Keep going or Finish.
    case stillTraining
    /// Finished and saved: the green band and the numbers.
    case complete
    /// A workout with no lift yet: "add your first lift", calm, no band.
    case empty

    /// This lift's sets done, for the ring inside LOG SET: liftDone (or
    /// what "set n" implies) over the lift's sets, clamped to 0...1.
    static func liftProgress(_ s: WorkoutActivityAttributes.ContentState) -> Double {
        let done = Double(s.liftDone ?? max(0, s.set - 1))
        let p = done / Double(max(1, s.of))
        return p.isFinite ? min(1, max(0, p)) : 0
    }

    static func pick(_ s: WorkoutActivityAttributes.ContentState, isStale: Bool) -> LiveLook {
        if s.phase != .finished, s.total == 0, s.of == 0 { return .empty }
        switch s.phase {
        case .finished:
            return .complete
        case .resting:
            // The activity goes stale at the end of rest.
            if isStale || s.restEnds == nil { return .go }
            if s.record != nil { return .record }
            return (s.set == 1 && s.done > 0) ? .nextLift : .resting
        case .allIn:
            return isStale ? .stillTraining : .allIn
        case .ready:
            if isStale { return .stillTraining }
            if s.record != nil { return .record }
            return (s.of > 1 && s.set == s.of) ? .lastSet : .setReady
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
        /// "Still training?" answered yes: the activity is sent again, fresh.
        case keepGoing
        /// Finish, from the activity: only a workout with every set ticked
        /// is finished there; any other opens Bruut to ask first.
        case finish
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

nonisolated struct KeepGoingIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Keep going" }
    static var isDiscoverable: Bool { false }
    init() {}
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.keepGoing)
        return .result()
    }
}

/// FINISH, shown only once every set is ticked, so nothing needs asking.
nonisolated struct FinishWorkoutIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Finish workout" }
    static var isDiscoverable: Bool { false }
    init() {}
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.finish)
        return .result()
    }
}
