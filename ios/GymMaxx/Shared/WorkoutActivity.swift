import ActivityKit
import AppIntents
import Foundation

// The whole workout on the Lock Screen and in the Dynamic Island: the lift
// you're on, the set about to be logged and a LOG SET button, then rest
// with −15, +15 and Skip, then the next set. Compiled into the app and the
// widget extension: the extension draws it, and its buttons' intents run in
// the app's process, on the same WorkoutSession as the logger. Let AppIntents
// infer isolation for the mutable parameters. WorkoutControl stays on MainActor.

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
        /// The unit used when formatting this specific live update. Cached
        /// numbers must never pick up a newer unit from shared preferences.
        var loadUnit: WeightUnit? = nil
        /// A single-use reference to the exact action context in the app.
        /// No session, exercise, or set identifier is sent as an intent parameter.
        var controlToken: String? = nil
        var controlExpiry: Date? = nil
        // Optional so that an older notification or widget snapshot still decodes.
        var trainingStart: Date? = nil
        var pausedElapsed: Int? = nil
        var resumeOnly: Bool? = nil

        /// The small widget has room for eight plates. Fall back to the
        /// complete numeric set if drawing it would lose a plate or a unit.
        static let drawingLimit = 8
        var drawablePlates: [Double]? {
            guard loadUnit != nil, let plates, (1...Self.drawingLimit).contains(plates.count),
                  plates.allSatisfy({ $0.isFinite && (0.25...1000).contains($0) }) else { return nil }
            return plates
        }

        var labeledLoad: String {
            guard let loadUnit, let space = load.firstIndex(of: " ") else { return load }
            return "\(load[..<space]) \(loadUnit.symbol)\(load[space...])"
        }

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
    /// The finished card stays this long, then goes: the owner's call
    /// (motion spec S11), so the result is still there an hour after Done.
    static let finishedLingers: TimeInterval = 60 * 60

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

/// Bound only in the owning process. Cold launch restores the workout and
/// publishes a fresh token. Never replay an old action against a new handler.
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

    struct Request: Equatable {
        var sessionID: UUID
        var startedAt: Date
        var liftID: String
        var rowID: UUID?
        var state: WorkoutActivityAttributes.ContentState

        /// The current lift can be skipped or complete while other lifts remain.
        /// Never offer a log button for a row the app cannot identify.
        var hasTarget: Bool {
            guard state.resumeOnly != true, state.total > 0, state.done >= 0, state.done <= state.total else { return false }
            switch state.phase {
            case .finished: return false
            case .allIn: return rowID == nil && state.done == state.total
            case .ready, .resting: return rowID != nil && state.done < state.total
            }
        }

        /// Expiration alone may change the displayed phase between drawing Go
        /// and tapping it. No other difference (including a new row) is safe.
        func matches(_ current: Self, action: Action, now: Date) -> Bool {
            guard allows(action, at: now), current.allows(action, at: now) else { return false }
            if self == current { return true }
            guard action == .log, state.phase == .resting,
                  let end = state.restEnds, end <= now, current.state.phase == .ready else { return false }
            var expired = self
            expired.state.phase = .ready
            expired.state.restStarts = nil
            expired.state.restEnds = nil
            return expired == current
        }

        func allows(_ action: Action, at now: Date) -> Bool {
            guard startedAt <= now, hasTarget else { return false }
            switch action {
            case .log:
                return rowID != nil && (state.phase == .ready || state.phase == .resting)
            case .lessRest, .moreRest, .skipRest:
                return state.isResting(at: now)
            case .finish:
                return rowID == nil && state.phase == .allIn && state.done == state.total
            case .keepGoing:
                return true
            }
        }
    }

    static var handler: (@MainActor (Action, Request) -> Void)? {
        didSet { invalidate() }
    }
    private static var ticket: (request: Request, token: String, issued: Date)?
    static var expiry: Date? { ticket?.issued.addingTimeInterval(3 * 3600) }
    static func invalidate() { ticket = nil }

    static func issue(_ request: Request, now: Date = .now) -> String? {
        guard TrainingMode.featuresOn, handler != nil, request.startedAt <= now,
              request.hasTarget else {
            invalidate()
            return nil
        }
        if let prior = ticket, prior.issued <= now, let expiry, now < expiry {
            if prior.request == request { return prior.token }
            // A background wake can publish Ready before the old Go card
            // disappears. Preserve its one use and original expiration.
            if prior.request.matches(request, action: .log, now: now) {
                ticket = (request, prior.token, prior.issued)
                return prior.token
            }
        }
        let token = UUID().uuidString
        ticket = (request, token, now)
        return token
    }

    static func run(_ action: Action, token: String?, now: Date = .now) async {
        guard TrainingMode.featuresOn else { invalidate(); return }
        guard !Task.isCancelled, let token, let ticket, ticket.token == token,
              ticket.issued <= now, let expiry, now < expiry,
              ticket.request.allows(action, at: now), let handler else { return }
        invalidate()
        handler(action, ticket.request)
    }
}

/// LOG SET: logs the set shown, exactly as the logger's button does.
struct LogSetIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Log set" }
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Workout action") var token: String?
    init() {}
    init(token: String?) { self.token = token }
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.log, token: token)
        return .result()
    }
}

struct LessRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "15 seconds less rest" }
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Workout action") var token: String?
    init() {}
    init(token: String?) { self.token = token }
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.lessRest, token: token)
        return .result()
    }
}

struct MoreRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "15 seconds more rest" }
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Workout action") var token: String?
    init() {}
    init(token: String?) { self.token = token }
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.moreRest, token: token)
        return .result()
    }
}

struct SkipWorkoutRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Skip rest" }
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Workout action") var token: String?
    init() {}
    init(token: String?) { self.token = token }
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.skipRest, token: token)
        return .result()
    }
}

struct KeepGoingIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Keep going" }
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Workout action") var token: String?
    init() {}
    init(token: String?) { self.token = token }
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.keepGoing, token: token)
        return .result()
    }
}

/// FINISH, shown only once every set is ticked, so nothing needs asking.
struct FinishWorkoutIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Finish workout" }
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Workout action") var token: String?
    init() {}
    init(token: String?) { self.token = token }
    func perform() async throws -> some IntentResult {
        await WorkoutControl.run(.finish, token: token)
        return .result()
    }
}
