import SwiftUI
import UIKit

/// One set in the logger. Codable so the workout in progress can be saved.
nonisolated struct SetEntry: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var weight: Int
    var reps: Int
    var prevWeight: Int
    var prevReps: Int
    var done = false
    var isRecord = false
    /// One-side lifts: reps on the right. `reps` holds the left.
    var repsRight: Int? = nil
    var prevRight: Int? = nil
    /// Optional effort rating, 6 to 10 in half steps.
    var rpe: Double? = nil
    /// True once you typed into this set or copied last time into it, so a
    /// change to an earlier set no longer carries forward into it. Optional
    /// so a workout saved before it existed still reads.
    var edited: Bool? = nil
    /// A note on the set ("felt the left hip", "belt on"), from its hold
    /// menu. Nil without one, and in workouts saved before notes existed.
    var note: String? = nil
    var enteredLoad: EnteredLoad? = nil
    var replacementFor: UUID? = nil
    var timing: LiveCoach.Timing? = nil
    var origin: LiveCoach.Origin? = nil
    var previousDate: Date? = nil

    /// Whether there's a last time to show beside the set. A lift never
    /// logged has none (0 and 0): the Last column shows a dash and the
    /// first set ticked is its baseline.
    var hasLast: Bool { prevWeight != 0 || prevReps != 0 }
}

/// A warm-up row in the logger. Warm-ups live apart from the working sets
/// (`WorkoutSession.warmupSets`), so they can never count toward volume,
/// records, set numbers, history or the Live Activity.
nonisolated struct WarmupEntry: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var weight: Int
    var reps: Int
    var done = false
    /// The plates a side from the suggestion, like "45 · 25"; empty for one
    /// you added yourself.
    var plates: String = ""
}

/// A drop set: done straight after a working set, lighter, with no rest
/// between. It belongs to that set (`parent`, the set's id) and lives apart
/// from the working sets (`WorkoutSession.drops`), so it never takes a set
/// number, never counts as a record, starts no rest and isn't on the set
/// track. It goes when its set goes. Made for today only: the plan keeps
/// its sets.
nonisolated struct DropEntry: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    /// The working set it hangs off.
    var parent: UUID
    var weight: Int
    var reps: Int
    /// One-side lifts: reps on the right. `reps` holds the left.
    var repsRight: Int? = nil
    var done = false
    var enteredLoad: EnteredLoad? = nil

    /// Optional for drafts created before drop rows carried annotations and clocks.
    var note: String? = nil
    var loggedAt: Date? = nil

    /// The drop written as a set, for volume and the way sets read.
    var asSet: SetEntry {
        var s = SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0, repsRight: repsRight)
        s.done = done
        s.note = note
        return s
    }
}

/// The rules for drop sets, kept pure so they can be tested.
nonisolated enum DropSets {
    /// Set n can become a drop set of the set above it: there is one, and
    /// the lift still keeps a working set.
    static func canMake(_ n: Int, in list: [SetEntry]) -> Bool {
        (n > 0) && list.indices.contains(n) && (list.count > 1)
    }

    /// Set n made a drop set of set n − 1, for today: it leaves the working
    /// sets with its numbers and its tick (never its record mark) and joins
    /// the end of that set's drops. Drops it had of its own move with it,
    /// onto the same set. It keeps its id, so it stays the same row on screen.
    static func make(_ n: Int, in list: [SetEntry], drops: [DropEntry]) -> (sets: [SetEntry], drops: [DropEntry])? {
        guard canMake(n, in: list) else { return nil }
        var sets = list
        let gone = sets.remove(at: n)
        let parent = sets[n - 1].id
        let made = DropEntry(id: gone.id, parent: parent, weight: gone.weight, reps: gone.reps,
                             repsRight: gone.repsRight, done: gone.done, enteredLoad: gone.enteredLoad,
                             note: gone.note, loggedAt: gone.timing?.loggedAt)
        let carried: [DropEntry] = drops.filter { $0.parent == gone.id }.map { d in
            var c = d
            c.parent = parent
            return c
        }
        var out = drops.filter { $0.parent != gone.id }
        out.append(made)
        out.append(contentsOf: carried)
        return (sets, out)
    }

    /// A set's drops, in the order they were made.
    static func children(of parent: UUID, in drops: [DropEntry]) -> [DropEntry] {
        drops.filter { $0.parent == parent }
    }

    /// Only the drops whose set is still there.
    static func pruned(_ drops: [DropEntry], keeping list: [SetEntry]) -> [DropEntry] {
        let ids = Set(list.map(\.id))
        return drops.filter { ids.contains($0.parent) }
    }

    /// "D1", "D2": a drop's name under its set.
    static func label(_ k: Int) -> String { "D\(k + 1)" }

    /// The drops ticked in a finished workout, for history: each placed
    /// under its set's position (`dropOf`) and never a record.
    static func logged(lift: String, date: Date, sets list: [SetEntry], drops: [DropEntry]) -> [LoggedSet] {
        var out: [LoggedSet] = []
        for (i, s) in list.enumerated() {
            for (k, d) in children(of: s.id, in: drops).enumerated() where d.done {
                out.append(LoggedSet(lift: lift, date: date, position: k, weight: d.weight, reps: d.reps,
                                     repsRight: d.repsRight, rpe: nil, record: false, dropOf: i, note: d.note, rowID: d.id, enteredLoad: d.enteredLoad, parentRowID: d.parent))
            }
        }
        return out
    }
}

/// What a finished workout tells Apple Health beyond its start and end:
/// the working sets, the drop sets apart from them, the volume (drops
/// included: it's work done) and the records (working sets only). Saved as
/// the workout's metadata.
nonisolated struct WorkoutHealthExport: Equatable, Sendable {
    var workingSets: Int
    var dropSets: Int
    /// Pounds moved, drop sets included.
    var volume: Int
    var records: Int

    static let workingSetsKey = "BruutWorkingSets"
    static let dropSetsKey = "BruutDropSets"
    static let volumeKey = "BruutVolumeLb"
    static let recordsKey = "BruutRecords"

    /// From the workout's sets and drops. A drop set is counted as a drop,
    /// never as a working set or a record.
    static func make(sets: [SetEntry], drops: [DropEntry], volume: Int) -> WorkoutHealthExport {
        WorkoutHealthExport(workingSets: sets.filter(\.done).count,
                      dropSets: drops.filter(\.done).count,
                      volume: volume,
                      records: sets.filter { $0.done && $0.isRecord }.count)
    }

    /// The numbers by metadata key. Drop sets only when there are any.
    var metadata: [String: Int] {
        var out = [Self.workingSetsKey: workingSets, Self.volumeKey: volume, Self.recordsKey: records]
        if dropSets > 0 { out[Self.dropSetsKey] = dropSets }
        return out
    }
}

/// The dock's live line while a weight or reps box is being typed into:
/// how the number stands against the same set last time. "5 lb over last
/// time", "Same as last time", "10 lb under last time", "First time on
/// this lift". Pure, so the wording can be tested.
enum LastTimeLine {
    enum Tone: Equatable {
        /// Heavier or more reps (less help on an assisted lift): green.
        case over
        case same
        /// Lighter or fewer reps: plain white, never a warning.
        case under
        /// Nothing to compare with.
        case first
    }

    struct Line: Equatable {
        let tone: Tone
        /// "5 lb", or the whole sentence when there's no state word.
        let lead: String
        /// The state word: "over", "under", "more", "less". Empty for none.
        let word: String
        /// "last time", "assist than last time".
        let tail: String

        var text: String { [lead, word, tail].filter { !$0.isEmpty }.joined(separator: " ") }
    }

    /// `last` is the same set's number last time, nil when there isn't one.
    /// `liftIsNew`: the lift was never logged. `setNumber` from 1.
    static func make(field: WorkoutSession.Field, value: Int, last: Int?, kit: Equipment,
                     liftIsNew: Bool, setNumber: Int, unit: WeightUnit = Units.current) -> Line {
        guard let last else {
            let words = liftIsNew ? "First time on this lift" : "No set \(setNumber) last time"
            return Line(tone: .first, lead: words, word: "", tail: "")
        }
        if value == last { return Line(tone: .same, lead: "Same as last time", word: "", tail: "") }
        let diff = abs(value - last)
        let up = value > last
        let amount = field == .weight ? "\(Units.gap(value, last, unit)) \(unit.symbol)" : "\(diff) \(diff == 1 ? "rep" : "reps")"
        if field == .weight && kit == .assisted {
            // More help is easier: it reads the other way round.
            return Line(tone: up ? .under : .over, lead: amount, word: up ? "more" : "less", tail: "assist than last time")
        }
        return Line(tone: up ? .over : .under, lead: amount, word: up ? "over" : "under", tail: "last time")
    }
}

/// One finished workout's numbers, worked out once when it's finished.
/// The Done screen, the share card and the workout log all read this, so
/// they always agree. Nothing in it is made up: a workout with no sets
/// ticked is never finished, it's discarded.
struct WorkoutSummary {
    /// One lift of the workout: its top set against its last real session.
    struct LiftLine {
        let lift: String
        /// Sets ticked, and sets the lift had.
        let sets: Int
        let planned: Int
        /// "230 × 6", or nil when the lift was skipped.
        let top: String?
        /// "4 sets · 230 × 6 · up 5 lb on last time", "Skipped".
        let detail: String
        let record: Bool
        /// Beat last time on weight or reps.
        let up: Bool
        var skipped: Bool { sets == 0 }
    }

    /// A set that beat the lift's best from before this workout.
    struct Record {
        let lift: String
        /// "235 × 5"
        let set: String
        /// What it beat: "Heaviest yet: 5 lb over your best of 230 × 5 (Nov 18)".
        let detail: String
    }

    let name: String
    let finished: Date
    /// Time trained, pauses left out.
    let duration: TimeInterval
    let sets: Int
    let volume: Int
    /// Lifts with at least one set ticked, of the lifts in the workout.
    let liftsDone: Int
    let liftsPlanned: Int
    let records: [Record]
    let lines: [LiftLine]
    /// "Chest, back, shoulders", from the lifts trained.
    let muscles: String

    static let empty = WorkoutSummary(name: "", finished: .now, duration: 0, sets: 0, volume: 0, liftsDone: 0,
                                      liftsPlanned: 0, records: [], lines: [], muscles: "")

    /// "3 of 4 lifts": one definition, used everywhere.
    var liftsText: String { "\(liftsDone) of \(liftsPlanned) \(liftsPlanned == 1 ? "lift" : "lifts")" }
    var setsText: String { "\(sets) \(sets == 1 ? "set" : "sets")" }
    var recordsText: String { "\(records.count) \(records.count == 1 ? "record" : "records")" }
    /// Whole minutes, or "<1" for a workout under a minute.
    var minutesText: String { duration < 60 ? "<1" : "\(Int((duration / 60).rounded()))" }
}

/// The workout in progress. Lives at the root so the tab bar accessory,
/// the logger and the Live Activity all read the same state.
@Observable
final class WorkoutSession {
    enum Field: Hashable { case weight, reps, repsRight }

    /// Today's lifts: the plan while no workout is under way, then the
    /// workout itself. Only UI tests use the demo's.
    var lifts: [Lift] = Mock.lifts
    /// The workout's name: the plan's, the program day's, or the demo's in UI tests.
    var title = Mock.workoutName
    /// The finished workout, set once by finish().
    var summary: WorkoutSummary?
    /// Everything the Done screen shows, worked out once by finish() after
    /// the workout is in the log, so Done's first frame does no log-wide work.
    @ObservationIgnored var doneSummary: DoneSummary?
    var isActive = false
    var showsLogger = false
    var showsDone = false
    /// The Monday recap, opened from Home or its notification.
    var showsRecap = false
    var startedAt: Date?
    var finishedAt: Date?
    /// When each lift's first set was logged, for the live checklist.
    var liftStarts: [String: Date] = [:]
    /// Pause stops the workout clock; time paused is left out of the total.
    var pausedAt: Date?
    var pausedTotal: TimeInterval = 0
    /// Who you're lifting with tonight (Train together), by handle. Nobody
    /// until you add someone; the demo friends are for UI tests only.
    var crew: [GymFriend] = Motion.uiTesting ? GymFriend.sample.filter(\.joined) : []

    var liftIndex = 0
    var sets: [String: [SetEntry]] = [:]
    private(set) var prescriptions: [String: LiftPrescription] = [:]
    private var replacements: [LiftAttempt] = []
    private var programID: String?
    private var programDay: OpenDay?
    private var wavePosition: [Int]?
    @ObservationIgnored private var savedBytes: Data?
    /// A logged workout whose day cannot yet be reconciled. Never treat
    /// another session's in-progress draft as ours to replace.
    @ObservationIgnored private var pendingRecovery: Data?
    private var sessionID = UUID()
    private(set) var liveState = LiveCoach.State()
    private var previousLog: (id: UUID, instant: ContinuousClock.Instant)?
    private var activeDecisionID: UUID?
    private var heldRows: [String: SetEntry] = [:]
    var hasStoppedWork: Bool { pausedForSafety || !liveState.stopped.isEmpty }
    var pausedForSafety: Bool { liveState.pausedForSafety }
    func canLog(_ id: String) -> Bool { !recoveryConflict && liveState.canCue(id) && finishedAt == nil }
    var stoppedHere: Bool { !liveState.canCue(lift.id) }
    static let declineKey = "liveDeclineAdviceV1"
    var declineAdviceEnabled = UserDefaults.standard.bool(forKey: WorkoutSession.declineKey) {
        didSet {
            UserDefaults.standard.set(declineAdviceEnabled, forKey: Self.declineKey)
            if !declineAdviceEnabled { activeDecisionID = nil }
        }
    }
    // Acknowledging an alert never confirms a write. Keep Finish pending
    // through successful draft retries until history confirms the receipt.
    private(set) var draftSaveFailed = false
    private(set) var finishPending = false
    private var pendingHistory: PendingHistory?
    private(set) var recoveryConflict = false
    var historySaveFailed = false  // alert presentation only
    var saveWarning: String? {
        if recoveryConflict {
            return draftSaveFailed ? "Couldn’t verify the recovery copy. Keep this workout open and retry." :
                "History differs from this draft. Coaching and workout credit are on hold."
        }
        if draftSaveFailed && finishPending { return "Finish incomplete. Latest edits may be unsaved." }
        if draftSaveFailed { return "Latest edits may be unsaved. Retry saving." }
        if finishPending && hasTick(after: HomeDemo.now) {
            return "Finish is earlier than a logged set. Check your clock and retry Finish."
        }
        if finishPending { return "Finish incomplete. Check history and retry Finish." }
        return nil
    }
    private(set) var planWriteFailed = false
    private(set) var programAdvancePending = false
    var activeSet = 0
    var field: Field = .weight
    // Keep the pre-edit snapshot only for the lifetime of one typed number.
    @ObservationIgnored private var padOrigin: (rows: [SetEntry], note: String?, id: String, field: Field)?
    @ObservationIgnored private var originalWarmup: WarmupEntry?
    @ObservationIgnored private var originalDrop: DropEntry?
    var buffer = "" {
        didSet {
            if buffer.isEmpty {
                padOrigin = nil
                originalWarmup = nil
                originalDrop = nil
            }
        }
    }

    var restEndsAt: Date?
    var restTotal = 150
    /// Set label shown for 2.5 s after rest ends ("Go: set 3").
    var goLabel: String?
    /// Rest ran out with the app open (build 29): the logger's dock and the
    /// rest pill turn white and say Go until the next set is ticked, another
    /// set is opened, or rest starts again.
    var restOver = false
    var newRecords: [String] = []
    /// Each lift's best so far today, by lift id: history's (or the demo's),
    /// raised by every set ticked, so only a better set is a record again.
    var bests: [String: LiftBest] = [:]
    /// The record in the dock's banner, for a few seconds after its set.
    private(set) var recordBanner: RecordMoment?
    /// Records waiting for the banner, oldest first: one drop at a time.
    private(set) var recordQueue: [RecordMoment] = []
    private var bannerTask: Task<Void, Never>?
    /// The full record sheet is up, so waiting records hold until it closes.
    private var recordsHeld = false
    /// Sets already celebrated this workout, by set id. A set gets one
    /// banner: unticked and ticked again it keeps its gold mark but doesn't
    /// drop again. A restored workout counts its record sets here, so
    /// nothing replays after iOS ends the app.
    private var celebrated: Set<UUID> = []
    /// Records wait here, unshown, while the app isn't in front or the
    /// logger isn't up: a set logged from the Lock Screen gets its drop
    /// when you come back, instead of playing to nobody and timing out.
    /// Every record still to be seen, the one in the banner first.
    var recordsWaiting: [RecordMoment] { (recordBanner.map { [$0] } ?? []) + recordQueue }
    /// A quiet, non-gold note when a set beats last time without being a
    /// record: "Up on last time · +5 lb". Once per lift per workout, and
    /// it goes by itself.
    private(set) var upNote: UpNote?
    private var upNoted: Set<String> = []
    private var upNoteTask: Task<Void, Never>?

    struct UpNote: Equatable {
        let id = UUID()
        let text: String
        let rowID: UUID
        /// Which set it was, for the right of the row: "Bench Press · set 2".
        var detail: String? = nil
        static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    }

    /// Off in unit tests, which drive a session without touching the saved
    /// workout, the Live Activity, Apple Health or notifications.
    static var persists = true

    /// Where each lift's sets start, worked
    /// out at the start (see `Progression`) or picked in Targets.
    var picks: [String: Progression.Choice] = [:]
    /// Why each lift's sets start where they do, by lift id: one quiet line
    /// under the lift until its first set is in.
    var targetNotes: [String: String] = [:]
    /// Lifts whose sets a program set. Targets leaves them alone.
    var programLifts: Set<String> = []
    /// Lifts whose sets differ set to set (waves, ramps). A change
    /// to one set never carries into the others.
    var rampedLifts: Set<String> = []
    /// The later sets a change to one set carries into, worked out when the
    /// change starts: sets not ticked, not typed into, holding the same number.
    private var carry: (lift: String, set: Int, field: Field, to: [Int])?

    /// Suggested warm-ups ticked, by lift and position. They never count
    /// toward volume or records.
    var warmupsDone: [String: Set<Int>] = [:]
    /// Lifts whose suggested warm-ups are hidden for this workout.
    var warmupsHidden: Set<String> = []
    /// Warm-ups added to a lift for this workout (from its ••• menu or Add
    /// warm-up set), or suggested ones you changed: real rows, shown open,
    /// typed into and ticked like sets. A lift without an entry shows the
    /// suggestion only with Suggest warm-up sets on in Settings.
    var warmupSets: [String: [WarmupEntry]] = [:]
    /// The warm-up the number pad is filling in, when it's one.
    private(set) var warmupFocus: WarmupFocus?

    struct WarmupFocus: Equatable {
        let lift: String
        let index: Int
        let field: Field
    }

    /// Drop sets made today, by lift id. Each hangs off a working set (see
    /// `DropEntry`); none of them is a working set.
    var drops: [String: [DropEntry]] = [:]
    /// The drop set the number pad is filling in, when it's one.
    private(set) var dropFocus: DropFocus?

    struct DropFocus: Equatable {
        let lift: String
        let id: UUID
        let field: Field
    }

    /// Lifts skipped for today: folded as Skipped, their open sets left out
    /// of what's left to do. Picking one again brings it back.
    var skipped: Set<String> = []

    /// A note on the whole workout, from the logger's top bar or Done.
    /// Saved with the workout in the log when it's finished.
    var workoutNote: String?

    /// The Undo toast: what was just changed, and the workout as it was
    /// before. Goes by itself after `undoSeconds`, or as soon as anything
    /// else changes, so Undo never takes later work with it.
    private(set) var undoOffer: UndoOffer?
    private var undoOfferTask: Task<Void, Never>?
    private(set) var layoutUndoNotice: String?
    static let undoSeconds: Double = 4

    struct UndoOffer: Identifiable, Equatable {
        let id = UUID()
        let session: UUID
        let deadline: ContinuousClock.Instant
        /// "Set 3 removed", "Drop set, just for today".
        let message: String
        var state: Restorable
        static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    }

    /// Everything a removed set, a drop set, a move, a swap or a skip can
    /// change, as it was just before.
    struct Restorable {
        let lifts: [Lift]
        // A later feedback edit may update just its own field, by stable identity.
        var sets: [String: [SetEntry]]
        var prescriptions: [String: LiftPrescription]
        let replacements: [LiftAttempt]
        let keepsPlan: Bool
        let drops: [String: [DropEntry]]
        let skipped: Set<String>
        let liftIndex: Int
        let activeSet: Int
        let bests: [String: LiftBest]
        let newRecords: [String]
        let pairs: [String: String]
        let pairRest: [String: Int]
        let warmupSets: [String: [WarmupEntry]]
        let warmupsDone: [String: Set<Int>]
        let warmupsHidden: Set<String>
        let picks: [String: Progression.Choice]
        let targetNotes: [String: String]
        let programLifts: Set<String>
        let rampedLifts: Set<String>
        let timerOwner: (lift: String, row: UUID)?
    }

    /// Settings: a 3-2-1 before a workout's first set. Off unless turned on
    /// (a missing key reads as off). The Settings toggle writes this key.
    static let countdownKey = "startCountdown"
    var countdownOn: Bool { UserDefaults.standard.bool(forKey: Self.countdownKey) }
    /// The workout (by its start) the countdown already played for.
    @ObservationIgnored private var countdownPlayedFor: Date?

    /// Settings: suggest warm-up sets for every lift. Off unless turned on:
    /// a missing key reads as off, so nobody gets warm-ups they didn't ask for.
    static let warmupsKey = "suggestWarmups"
    /// (`bool(forKey:)` also reads a UI test's `-suggestWarmups YES`.)
    var warmupsSuggested: Bool { UserDefaults.standard.bool(forKey: Self.warmupsKey) }
    /// The set the optional effort row is asking about. Only with "Log
    /// effort" on in Settings, and the row goes by itself after a few seconds.
    var ratingFor: (lift: String, set: Int)?
    private var effortOffered: Set<String> = []
    /// Settings: the effort row after a set. Off unless the user turns it on.
    static let effortKey = "rpeOn"
    var effortOn: Bool { UserDefaults.standard.object(forKey: Self.effortKey) as? Bool ?? false }

    /// A double tap logs one set. For a moment after a tick the dock's
    /// button, now showing the next set, ignores taps, and the same check
    /// can't untick the set it just logged.
    private(set) var logLocked = false
    private var justLogged: (lift: String, set: Int)?
    /// When the lockout began. The app can be suspended mid-lockout after a
    /// Lock Screen log, before its timer clears it: a later tap checks the
    /// clock instead.
    private var lockedAt: Date?
    private var lockTask: Task<Void, Never>?
    /// The set whose tick started the rest that's running, so unticking it
    /// stops that rest.
    private var restFor: (lift: String, set: Int)?

    var pairs: [String: String] = ["lateral": "push"]
    var pairRest: [String: Int] = ["lateral": 90]

    private var restTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?
    private var goTask: Task<Void, Never>?
    /// Positions can shift while the toast is visible. Only the original
    /// session, occurrence and row may be reopened.
    struct UndoTarget {
        let id = UUID()
        let deadline: ContinuousClock.Instant
        var lift: Int
        var set: Int
        let session: UUID
        let occurrence: String
        let row: UUID
    }
    private(set) var undoable: UndoTarget?
    private var undoTask: Task<Void, Never>?
    /// Settings: rest starts by itself when a set is logged.
    static let autoRestKey = "autoRest"
    var autoRest: Bool { UserDefaults.standard.object(forKey: Self.autoRestKey) as? Bool ?? true }
    /// Auto-start is off and a set was just logged: the strip offers Start.
    var restPending = false
    // Labels can coincide across lifts or change with the display unit.
    // Keep only transient proof of the log event. A restore never guesses it.
    private struct RecordSource {
        let session: UUID
        let occurrence: String
        let exercise: String?
        let name: String
        let kit: String
        let rowID: UUID
        let weight: Int
        let reps: Int
        let right: Int?
        let entered: EnteredLoad?

        init(session: UUID, lift: Lift, row: SetEntry) {
            self.session = session
            occurrence = lift.id
            exercise = lift.exerciseID
            name = lift.name
            kit = lift.kit
            rowID = row.id
            weight = row.weight
            reps = row.reps
            right = row.repsRight
            entered = row.enteredLoad
        }
    }
    private var activityRecord: RecordSource?

    /// The lift you're on. An empty workout (no lift added yet) has none:
    /// this stand-in, with no sets, so nothing reads past the end.
    var lift: Lift { lifts[safe: liftIndex] ?? Self.noLift }

    /// The stand-in for "no lift yet" in an empty workout.
    static let noLift: Lift = {
        var s = Mock.lifts[0].withoutHistory.saved
        s.id = "no-lift"
        s.name = "Add your first lift"
        s.sets = 0
        s.today = 0
        s.steps = []
        s.cue = ""
        s.mistake = ""
        return Lift(saved: s)
    }()

    /// No lift added yet: an empty workout's start.
    var isEmptyWorkout: Bool { lifts.isEmpty }
    var currentSets: [SetEntry] { sets[lift.id] ?? [] }
    /// Working sets ticked. Drop sets aren't working sets.
    var setsDone: Int { sets.values.reduce(0) { $0 + $1.filter(\.done).count } }
    /// Sets in the workout as it stands: added sets count, removed ones
    /// don't, and a skipped lift counts only the sets it got done.
    var setsTotal: Int {
        var total = 0
        for lift in lifts {
            if let list = sets[lift.id] {
                total += skipped.contains(lift.id) ? list.filter(\.done).count : list.count
            } else {
                total += lift.sets
            }
        }
        return total
    }
    var isResting: Bool { (restEndsAt ?? .distantPast) > .now }
    /// Counts both hands for a dumbbell pair, and body weight for bodyweight
    /// lifts. Drop sets ticked count too: they're work done.
    var volume: Int {
        var total = 0
        for lift in lifts {
            for s in (sets[lift.id] ?? []) where s.done { total += lift.volume(of: s) }
            for d in (drops[lift.id] ?? []) where d.done { total += lift.volume(of: d.asSet) }
        }
        return total
    }

    /// Drop sets ticked across the workout.
    var dropsDone: Int { drops.values.reduce(0) { $0 + $1.filter(\.done).count } }

    /// A lift still has sets to do: some not ticked, and it isn't skipped.
    func hasOpenSets(_ id: String) -> Bool {
        canLog(id) && !skipped.contains(id) && (sets[id] ?? []).contains { !$0.done }
    }

    /// A set's drops, in order.
    func dropRows(of parent: UUID, lift id: String) -> [DropEntry] {
        DropSets.children(of: parent, in: drops[id] ?? [])
    }

    /// "First up · Bench Press, 4 sets" while nothing is logged yet.
    var firstUp: String? {
        guard !hasStoppedWork, !isEmptyWorkout, setsDone == 0 else { return nil }
        return Self.firstUpText(name: HomeLiftName.shown(lift.name), sets: currentSets.count)
    }

    static func firstUpText(name: String, sets: Int) -> String {
        "First up · \(name), \(sets) \(sets == 1 ? "set" : "sets")"
    }

    /// The opt-in 3-2-1 plays once per workout, when the logger opens on a
    /// workout with nothing logged. True means play it now (and not again).
    func claimCountdown() -> Bool {
        guard !hasStoppedWork, countdownOn, !Motion.uiTesting, isActive, setsDone == 0, !isEmptyWorkout,
              let start = startedAt, countdownPlayedFor != start else { return false }
        countdownPlayedFor = start
        return true
    }

    /// While a working set's box is being typed into: how its number
    /// stands against the same set last time.
    var editComparison: LastTimeLine.Line? {
        guard !lift.isTimedHold, warmupFocus == nil, dropFocus == nil, let s = currentSets[safe: activeSet], !s.done else { return nil }
        let last: Int? = s.hasLast && (field != .repsRight || s.prevRight != nil) ? Self.previousValue(s, field) : nil
        return LastTimeLine.make(field: field, value: Self.value(s, field), last: last, kit: lift.equipment,
                                 liftIsNew: !hasLast(lift), setNumber: activeSet + 1)
    }

    /// Last time's number for a set's field. Right reps fall back to the left's.
    static func previousValue(_ s: SetEntry, _ f: Field) -> Int {
        switch f {
        case .weight: s.prevWeight
        case .reps: s.prevReps
        case .repsRight: s.prevRight ?? s.prevReps
        }
    }

    /// The field a set starts on: weight, or reps for plain bodyweight.
    var firstField: Field { lift.equipment.hasWeight ? .weight : .reps }
    /// What one tap of the +/− key moves: "5", or "2.5" in kilograms.
    var weightStep: String { Loading.stepText(lift.equipment) }

    init() {
        usePlan(Self.todaysPlan())
        // Install before restore publishes the first fresh action.
        WorkoutControl.handler = { [weak self] action, expected in
            guard let self, self.isActive, self.finishedAt == nil, let start = self.startedAt else { return }
            guard expected.matches(self.liveRequest(start: start), action: action, now: .now) else {
                self.publishActivity(renew: true)
                return
            }
            self.performLive(action)
        }
        restoreSaved()
    }

    func reset() {
        // Stage the whole read before changing session state. The history
        // snapshot may retry once if another writer changes the inputs.
        let staged = LiftHistory.withSnapshot {
            lifts.map { lift in
                let ready = Self.prepared(lift)
                return (ready, Self.planned(ready, readiness: nil))
            }
        }
        lifts = staged.count == lifts.count ? staged.map { $0.0 } : lifts.map(\.withoutHistory)
        picks = [:]; targetNotes = [:]; programLifts = []; rampedLifts = []; carry = nil
        pendingLoadCheck = nil
        prescriptions = [:]
        replacements = []
        programID = nil
        programDay = nil
        wavePosition = nil
        sessionID = UUID()
        previousLog = nil
        activeDecisionID = nil
        liveState = .init()
        heldRows = [:]
        restTask?.cancel()
        tickTask?.cancel()
        goTask?.cancel()
        activityRecord = nil
        historySaveFailed = false
        draftSaveFailed = false
        finishPending = false
        pendingHistory = nil
        recoveryConflict = false
        planWriteFailed = false
        programAdvancePending = false
        var all: [String: [SetEntry]] = [:]
        for (i, lift) in lifts.enumerated() {
            if staged.indices.contains(i) {
                all[lift.id] = prefilled(lift, using: staged[i].1)
            } else {
                // Both reads raced. Keep the editable routine intact without
                // presenting an increase or claiming a comparable visit.
                let rows = (0..<lift.sets).map { _ in
                    SetEntry(weight: lift.today, reps: lift.reps, prevWeight: 0, prevReps: 0,
                             repsRight: lift.unilateral ? lift.reps : nil)
                }
                all[lift.id] = rows
                prescriptions[lift.id] = LiftPrescription(lift: lift, rows: rows, temporary: true)
                targetNotes[lift.id] = "History changed. Check these routine values or skip. No progression today."
            }
        }
        sets = all
        liftIndex = 0; activeSet = 0; buffer = ""; field = firstField
        restEndsAt = nil; goLabel = nil; restOver = false; newRecords = []; bests = [:]; undoable = nil; restPending = false
        startedAt = nil; finishedAt = nil
        liftStarts = [:]; pausedAt = nil; pausedTotal = 0
        warmupsDone = [:]; warmupsHidden = []; warmupSets = [:]; warmupFocus = nil
        drops = [:]; dropFocus = nil; skipped = []
        workoutNote = nil
        clearRestore()
        effortOffered.removeAll(); ratingFor = nil
        lockTask?.cancel(); logLocked = false; justLogged = nil; restFor = nil
        clearRecords()
        celebrated = []
        upNoteTask?.cancel(); upNote = nil; upNoted = []
        keepsPlan = false
    }

    /// Start from the plan. A missing set in Previous stays blank. Reusing
    /// the final logged row or collapsing a gap would fabricate a result.
    private static func entries(for lift: Lift) -> [SetEntry] {
        let candidates = LiftHistory.previousRoutineRows(for: lift)
        let newest = candidates.map(\.date).max()
        let last = candidates.filter { $0.date == newest }
        return (0..<lift.sets).map { n in
            let rows = last.filter { $0.targetPosition == n }
            let before = rows.count == 1 ? rows.first : nil
            let demo = Motion.uiTesting && n < (lift.history.first?.sets.count ?? 0) ? lift.previous(n) : (0, 0)
            return SetEntry(weight: lift.today, reps: lift.reps, prevWeight: before?.weight ?? demo.0,
                            prevReps: before?.reps ?? demo.1, repsRight: lift.unilateral ? lift.reps : nil,
                            prevRight: before?.repsRight ?? (lift.unilateral && demo.1 > 0 ? demo.1 : nil),
                            previousDate: before?.date)
        }
    }

    /// A lift's sets for today: last time's numbers beside each, and the
    /// weights and reps progression starts them on.
    private func prefilled(_ lift: Lift, using staged: (sets: [SetEntry], plan: Progression.Plan?)? = nil) -> [SetEntry] {
        let made = staged ?? Self.planned(lift, readiness: nil)
        let unsupported = made.plan.map {
            Progression.startIfUnavailable($0.sets, kit: Progression.kit(for: lift)) != nil
        } ?? false
        let temporary = !Progression.supportsRoutine(lift) || unsupported
        if let plan = made.plan, Set(plan.sets).count > 1 { rampedLifts.insert(lift.id) }
        prescriptions[lift.id] = LiftPrescription(lift: lift, rows: made.sets, temporary: temporary)
        picks[lift.id] = made.plan?.choice
        targetNotes[lift.id] = made.plan?.reason
        if let request = prescriptions[lift.id], let order = lifts.firstIndex(where: { $0.id == lift.id }),
           partner(of: lift.id) == nil {
            prescriptions[lift.id]?.plateau = Plateau.offer(for: lift, request: request, order: order,
                                                            rest: Self.baseRest(for: lift).seconds, now: .now)
        }
        return made.sets
    }

    /// A lift's sets as Start would open them now, and the progression
    /// plan behind them (nil when it made none). Changes nothing, so the
    /// boards that show today's workout and Start agree set for set.
    static func planned(_ lift: Lift, readiness _: ReadinessBand?) -> (sets: [SetEntry], plan: Progression.Plan?) {
        var list = Self.entries(for: lift)
        let original = list.map { Progression.Numbers(weight: $0.weight, reps: $0.reps, repsRight: $0.repsRight) }
        guard Progression.supportsRoutine(lift) else {
            return (list, .init(sets: original, reason: "Check your setup. Swap or skip this lift. No automatic increase.", choice: nil))
        }
        let kit = Progression.kit(for: lift)
        let baseline = LiftHistory.routineBaseline(for: lift)
        let prior = baseline?.prescription?.targets.map(\.numbers)
        let now: Date = .now
        let today = Calendar.current.startOfDay(for: now)
        let gap = baseline.map {
            guard $0.date <= now else { return -1 }
            return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: $0.date),
                                                   to: today).day ?? -1
        } ?? 0
        // 22.5 kg stores as 50 lb. A 55 lb next step would exceed the
        // ten-percent cap on the original mark. Reconfirm in the new unit
        // before automatic progression. An explicit Targets choice is separate.
        let unitChanged = baseline?.prescription?.displayUnit != Units.current.rawValue
            && prior?.contains(where: { $0.weight > 0 }) == true
        // Build 21: a break is counted from the last workout of any kind
        // (`BreakRule`); a lift away for more than four weeks still repeats.
        let held = gap >= 0 && BreakRule.holds(liftGap: gap, sinceAnyWorkout: TrainingLog.daysSinceLast(now: now))
        let qualified = !unitChanged && gap >= 0 && !held && baseline?.qualified == true
        let stall = baseline != nil && !unitChanged && gap >= 0 && !held
        let reason: String
        if unitChanged {
            reason = "Check the weight unit before increasing."
        } else if gap < 0 {
            reason = "Check the last workout date. Targets stay the same."
        } else if held {
            if let review = rotationReview(lift, now: now), let next = review.plan.sets.first {
                reason = review.gap <= 17
                    ? "You earned \(Units.text(next.weight)) last time. Review in Targets or repeat today."
                    : "You earned \(Units.text(next.weight)) last time. After \(gap) days, repeat before increasing."
            } else {
                reason = "\(gap) days since this target. No increase today."
            }
        } else if let baseline {
            reason = LiftHistory.routineFeedback(for: lift, baseline: baseline, now: now)?.detail ??
                "Repeat the planned sets before increasing."
        } else if StationBook.requires(lift.kit),
                  StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID) == nil {
            reason = "No station selected. Check the load. Automatic increases are off."
        } else {
            reason = "Starting targets. Adjust the numbers or skip this lift."
        }
        if let style = lift.repStyle {
            let proposed = Progression.routineStyle(style, lift: lift, kit: kit, baseline: baseline, original: original,
                                                     eligible: qualified, reason: reason, stall: stall)
            let plan = LiftHistory.reviewed(proposed, for: lift, baseline: baseline, original: original, kit: kit, now: now)
            Self.apply(plan, to: &list, lift: lift)
            return (list, plan)
        }
        let past = prior ?? Self.pastSets(for: lift, demoFallback: false)
        var proposed = Progression.plan(kit: kit, targetReps: lift.reps, count: list.count,
                                          last: past, readiness: nil, qualified: qualified,
                                          holdReason: reason) ?? Progression.startIfUnavailable(
                                            list.map { .init(weight: $0.weight, reps: $0.reps, repsRight: $0.repsRight) },
                                            kit: kit)
        // Build 21: three scored visits short of the same target, about 10% lighter.
        if stall, baseline?.qualified != true, let prior, proposed?.choice == .repeatLast {
            let visits = LiftHistory.routineVisits(for: lift, now: now)
            if visits.first?.requested == prior, let drop = RoutineStall.drop(kit: kit, visits: visits) {
                proposed = drop
            }
        }
        guard !list.isEmpty, proposed != nil || !Motion.uiTesting else { return (list, nil) }
        let plan = LiftHistory.reviewed(proposed ?? .init(sets: original, reason: reason, choice: nil),
                                        for: lift, baseline: baseline, original: original, kit: kit, now: now)
        Self.apply(plan, to: &list, lift: lift)
        return (list, plan)
    }

    static func rotationReview(_ lift: Lift, now: Date) -> (gap: Int, plan: Progression.Plan)? {
        guard lift.equipment == .barbell, !lift.unilateral,
              lift.repStyle == nil || (lift.repStyle?.kind == .fixed && lift.repStyle?.paused != true),
              Progression.supportsRoutine(lift), let baseline = LiftHistory.routineBaseline(for: lift),
              baseline.qualified == true, let request = baseline.prescription,
              request.displayUnit == Units.current.rawValue, request.exerciseID == lift.exerciseID,
              let gap = ProgramEngine.rotationGap(since: baseline.date, occurrence: lift.id, now: now),
              LiftHistory.verifiedReview(request, on: baseline.date, for: lift,
                                         exactSetCount: true, now: now)?.qualified == true else { return nil }
        let prior = request.targets.map(\.numbers)
        guard let old = prior.first, Set(prior).count == 1, old.weight > 0,
              let plan = Progression.plan(kit: Progression.kit(for: lift), targetReps: lift.reps,
                                           count: prior.count, last: prior, readiness: nil, qualified: true),
              plan.choice == .progress, plan.sets.count == prior.count,
              plan.sets.allSatisfy({ $0.weight > old.weight && $0.reps == old.reps }),
              LiftHistory.reviewContext(for: lift, baseline: baseline, proposed: plan.sets, now: now) == nil
        else { return nil }
        return (gap, plan)
    }

    // Confirmation is for today only. Re-evaluate at tap time, then use
    // the normal reversible choice rather than editing the saved routine.
    func rotationOption(for lift: Lift) -> Int? {
        guard let request = prescriptions[lift.id], !request.program, !request.temporary, request.stopped != true,
              partner(of: lift.id) == nil, sets[lift.id]?.allSatisfy({ !$0.done && $0.edited != true }) == true,
              let review = Self.rotationReview(lift, now: .now), review.gap <= 17,
              targetOptions(for: lift).first(where: { $0.choice == .progress })?.plan.sets == review.plan.sets
        else { return nil }
        return review.plan.sets.first?.weight
    }

    /// Optional practice leaves the original working vector intact. On a
    /// one-side lift use the same reduction on both sides of an affected set.
    static func practicePlan(for lift: Lift, request: LiftPrescription, now: Date = .now) -> Progression.Plan? {
        guard Progression.supportsRoutine(lift), let baseline = LiftHistory.routineBaseline(for: lift),
              let previous = baseline.prescription, previous.sameRoutineTargets(as: request),
              let feedback = LiftHistory.routineFeedback(for: lift, baseline: baseline, now: now),
              !feedback.practiceSets.isEmpty else { return nil }
        var numbers = request.targets.map(\.numbers)
        guard Progression.startIfUnavailable(numbers, kit: Progression.kit(for: lift)) == nil else { return nil }
        for i in feedback.practiceSets {
            numbers[i].reps -= 1
            if let right = numbers[i].repsRight { numbers[i].repsRight = right - 1 }
        }
        return Progression.Plan(sets: numbers, reason: "Practice for today. Your original targets stay in place.",
                                choice: .practice)
    }

    // MARK: Today's workout

    /// Today's plan as Start would open it now: each lift as the logger
    /// prepares it, with the sets progression opens it on. In plan order.
    func planItems() -> [TodayWorkout.Item] {
        LiftHistory.withSnapshot {
            lifts.map { lift in
                let ready = Self.preparedForPlan(lift)
                let list = Self.planned(ready, readiness: nil).sets
                return TodayWorkout.Item(lift: ready, sets: list.map { TodayWorkout.PlannedSet(weight: $0.weight, reps: $0.reps) })
            }
        }
    }

    /// Today's workout: the program's day where you're on a program your
    /// kit fits, else today's plan. Home, its workout page and the
    /// widget show this, and Start opens it.
    var today: TodayWorkout { TodayWorkout.current(plan: planItems(), planName: title) }

    /// Today's workout as Start opens it between workouts, whatever is under
    /// way now: the empty workout's "Or start from" offers it.
    var todayBetweenWorkouts: TodayWorkout {
        let plan = Self.todaysPlan()
        let items = LiftHistory.withSnapshot {
            plan.lifts.map { lift in
                let ready = Self.preparedForPlan(lift)
                let list = Self.planned(ready, readiness: nil).sets
                return TodayWorkout.Item(lift: ready, sets: list.map { TodayWorkout.PlannedSet(weight: $0.weight, reps: $0.reps) })
            }
        }
        return TodayWorkout.current(plan: items, planName: plan.name)
    }

    /// Starts a workout `TodayWorkout` worked out: a program day with its
    /// own sets, or today's plan. A workout already under way just opens.
    func start(_ incoming: TodayWorkout) {
        // Recheck a deferred day before issuing a new program token.
        if !isActive, let pendingRecovery {
            do { self.pendingRecovery = try SavedWorkout.pendingIfPresent(pendingRecovery) }
            catch { historySaveFailed = true; return }
            if self.pendingRecovery != nil { restoreSaved() }
        }
        guard !isActive else { showsLogger = true; return }
        guard incoming.source == .programDay else { startPlan(); return }
        // Do not attach an old preview to a newly selected program.
        guard let selected = TodayWorkout.chosenProgram, selected.name == incoming.program,
              KitFit.fits(selected) else { return }
        // The cursor, kit, working weight, day edits or gap may have
        // changed under a cached preview. Preserve an explicit lighter
        // choice as a ceiling, never compound it with a new return.
        let live = ProgramToday.comeback
        let requested = [80, 90, 100].contains(incoming.comeback) ? incoming.comeback : 0
        let adjustment = min(live, requested) > 0 ? min(live, requested) : max(live, requested)
        let workout = TodayWorkout.current(plan: [], planName: title,
                                           readiness: .green, comeback: adjustment)
        guard workout.source == .programDay, selected.name == workout.program,
              !workout.items.isEmpty, workout.open?.matchesCurrentEquipment != false else { return }
        // A rejected or unsaved Start must not open an unscorable workout
        // or consume the user's one-off adjustment.
        var acceptedDay: OpenDay?
        if !workout.isWaves {
            guard let open = workout.open,
                  let accepted = ProgramRun.open(selected, day: open) else { return }
            acceptedDay = accepted
        }
        // A waves day lightened by Welcome back: its top set
        // can't be the heavy week's test (ProgramState.finishDay).
        if workout.isWaves {
            ProgramState.beginDay()
            ProgramState.defaults.set((1...100).contains(workout.comeback),
                                      forKey: ProgramState.easedKey)
        }
        // A comeback percent is used up by the day it shaped.
        UserDefaults.standard.removeObject(forKey: TodayWorkout.comebackKey)
        start(program: workout.items.map { item in
            (lift: item.lift, sets: item.sets.map { (weight: $0.weight, reps: $0.reps) })
        }, name: workout.name, pairs: workout.pairs, pairRest: workout.pairRest)
        programID = selected.id
        wavePosition = workout.isWaves ? [ProgramState.wave, ProgramState.week, ProgramState.day] : nil
        for id in programLifts {
            let slot = ProgramEngine.slotIndex(id)
            let asked = workout.open?.slots.first(where: { $0.slot == slot })
            if let asked, let note = ProgramEngine.coachingLine(asked) { targetNotes[id] = note }
            prescriptions[id]?.repStyle = asked?.repStyle
            prescriptions[id]?.rangeKey = asked?.historyKey
            prescriptions[id]?.rangeHigh = asked?.rangeHigh
            prescriptions[id]?.rangeProgram = selected.id
            if let asked, let item = lifts.first(where: { $0.id == id }), let rows = sets[id] {
                sets[id] = LiftHistory.previousProgramRows(rows, for: item, program: selected.id, key: asked.historyKey)
            }
            let eased = asked?.eased == true
            prescriptions[id]?.temporary = eased || workout.deload ||
                (1...100).contains(workout.comeback)
            if let asked, asked.kind == .range, let i = lifts.firstIndex(where: { $0.id == id }),
               partner(of: id) == nil, let request = prescriptions[id] {
                let reviewed = Plateau.program(request, slot: asked, program: selected.id, lift: lifts[i],
                                               order: i, now: .now)
                prescriptions[id] = reviewed.request
                if let detail = reviewed.note { targetNotes[id] = detail }
            }
        }
        // A day built from the program's days: what it asked, for Finish.
        programDay = acceptedDay
    }

    // Only the original setup can establish a program record or estimate.
    // Keep a changed or missing setup in the raw workout history.
    private func currentProgramSetup(_ lift: Lift) -> Bool {
        if wavePosition != nil { return ProgramState.startMatchesCurrentSetup }
        guard let k = ProgramEngine.slotIndex(lift.id),
              let slot = programDay?.slots.first(where: { $0.slot == k }) else { return false }
        return slot.matchesCurrentEquipment
    }

    // A saved record must still refer to the exact machine used at Start.
    // Unknown or stale setups retain raw sets without a comparison.
    private func mayCompare(_ lift: Lift) -> Bool {
        guard !lift.isTimedHold else { return false }
        guard let request = prescriptions[lift.id] else { return !StationBook.requires(lift.kit) }
        guard request.displayUnit == Units.current.rawValue, request.equipment == lift.kit,
              request.exerciseID == lift.exerciseID, request.hasCurrentStation else { return false }
        // A restored label can belong to a different exercise even when
        // the ID agrees with the frozen request. Keep the raw set, not the award.
        guard request.occurrence == lift.id else { return false }
        if request.program || lift.exerciseID != nil {
            let volume = request.program && wavePosition != nil && !lift.keepsRecords &&
                lift.id.hasSuffix("-volume") && lift.name.hasSuffix(", volume")
            let name = volume ? String(lift.name.dropLast(", volume".count)) : lift.name
            guard let exercise = ExerciseLibrary.named(name), exercise.id == lift.exerciseID,
                  exercise.equipment == lift.equipment else { return false }
        }
        if request.program { return currentProgramSetup(lift) }
        return Progression.supportsRoutine(lift) &&
            Progression.startIfUnavailable(request.targets.map(\.numbers), kit: Progression.kit(for: lift)) == nil
    }

    private func invalidateUnmatchedRecords() {
        for index in lifts.indices {
            let lift = lifts[index]
            guard !mayCompare(lift) else { continue }
            lifts[index] = lift.withoutHistory
            bests[lift.id] = nil
            picks[lift.id] = nil
            targetNotes[lift.id] = nil
            if let request = prescriptions[lift.id], !request.program,
               request.displayUnit == Units.current.rawValue, request.exerciseID == lift.exerciseID,
               request.equipment == lift.kit {
                if !Progression.supportsRoutine(lift) {
                    targetNotes[lift.id] = "Check your setup. Swap or skip this lift. No automatic increase."
                } else if request.hasCurrentStation,
                          Progression.startIfUnavailable(request.targets.map(\.numbers), kit: Progression.kit(for: lift)) != nil {
                    targetNotes[lift.id] = "Check your equipment. These targets may not fit. Edit the weight or skip this lift."
                } else if request.stationID == nil, StationBook.requires(lift.kit),
                          request.gymKind == LiftPrescription.currentGym(for: lift.kit),
                          StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID) == nil {
                    targetNotes[lift.id] = "No station selected. Check the load. Automatic increases are off."
                }
            }
            newRecords.removeAll { $0 == lift.name }
            guard var rows = sets[lift.id] else { continue }
            for i in rows.indices {
                rows[i].previousDate = nil
                rows[i].prevWeight = 0
                rows[i].prevReps = 0
                rows[i].prevRight = nil
                guard rows[i].isRecord else { continue }
                rows[i].isRecord = false
                withdrawRecord(for: rows[i].id)
                activityRecord = nil
            }
            sets[lift.id] = rows
        }
    }

    /// A waves day's main lift's ticked sets, not its volume work: for the
    /// heavy week's test.
    private func wavesMainSets() -> [(weight: Int, reps: Int)] {
        let name = ProgramState.lift.exercise
        // A same-name exercise added after a swap has its own targets.
        // Only the original program occurrence can supply the wave test.
        guard let main = lifts.first(where: { $0.name == name && programLifts.contains($0.id) }) else { return [] }
        let rows = sets[main.id] ?? []
        guard let request = prescriptions[main.id], request.program, request.occurrence == main.id,
              request.exerciseID == main.exerciseID, request.equipment == main.kit,
              request.displayUnit == Units.current.rawValue, request.hasCurrentStation,
              request.qualifies(rows) else { return [] }
        return request.targets.compactMap { target in
            rows.first { $0.id == target.id }.map { (weight: $0.weight, reps: $0.reps) }
        }
    }

    /// Build 21: the waves main lift's sets as logged, one per planned set in
    /// order (0 × 0 where a set was not done), whatever their weight, so a
    /// lift still on the empty bar can start from the lifter's own weight.
    private func wavesLoggedSets() -> [(weight: Int, reps: Int)] {
        let name = ProgramState.lift.exercise
        guard let main = lifts.first(where: { $0.name == name && programLifts.contains($0.id) }) else { return [] }
        let rows = sets[main.id] ?? []
        guard let request = prescriptions[main.id], request.program, !request.temporary, request.occurrence == main.id,
              request.exerciseID == main.exerciseID, request.equipment == main.kit,
              request.displayUnit == Units.current.rawValue, request.hasCurrentStation else { return [] }
        return request.targets.map { target in
            rows.first { $0.id == target.id && $0.done }.map { (weight: $0.weight, reps: $0.reps) } ?? (weight: 0, reps: 0)
        }
    }

    /// The program lifts' ticked sets, by the slot each came from, for
    /// the program's memory. Lifts swapped in or added today have no slot.
    private static func programSets(lifts: [Lift], sets: [String: [SetEntry]],
                                    prescriptions: [String: LiftPrescription], day: OpenDay) -> [Int: [DoneSet]] {
        var out: [Int: [DoneSet]] = [:]
        // A slot suffix alone is not ownership. A restored snapshot can carry
        // two claims to one slot or share a row ID with a different lift.
        let owners = Dictionary(grouping: lifts.filter { prescriptions[$0.id]?.program == true },
                                by: { ProgramEngine.slotIndex($0.id) })
        let slots = Dictionary(grouping: day.slots, by: \.slot)
        var claims: [UUID: String] = [:]
        var ambiguous = Set<String>()
        func claim(_ row: UUID, for id: String) {
            if let other = claims[row], other != id {
                ambiguous.insert(other)
                ambiguous.insert(id)
            } else {
                claims[row] = id
            }
        }
        for (id, request) in prescriptions { for target in request.targets { claim(target.id, for: id) } }
        for (id, list) in sets { for row in list { claim(row.id, for: id) } }
        for lift in lifts {
            guard let k = ProgramEngine.slotIndex(lift.id), k >= 0, owners[k]?.count == 1,
                  !ambiguous.contains(lift.id), let matching = slots[k], matching.count == 1,
                  let slot = matching.first, let exercise = lift.exerciseID,
                  lift.id == "\(exercise)-p\(k)", slot.liveExerciseID == exercise,
                  slot.liveLift == lift.name else { continue }
            let rows = sets[lift.id] ?? []
            guard let request = prescriptions[lift.id], request.program, !request.temporary,
                  request.repStyle == slot.repStyle, request.occurrence == lift.id, request.unilateral == lift.unilateral,
                  request.hands == lift.hands, request.role == (lift.keepsRecords ? "working" : "volume"),
                  request.displayUnit == Units.current.rawValue, request.hasCurrentStation,
                  request.equipment == lift.kit, request.exerciseID == lift.exerciseID,
                  Set(rows.map(\.id)).count == rows.count,
                  Set(request.targets.map(\.id)).count == request.targets.count,
                  request.targets.allSatisfy({ ($0.numbers.repsRight != nil) == lift.unilateral }) else { continue }
            let done: [DoneSet] = rows.compactMap { s in
                guard s.done, (s.repsRight != nil) == lift.unilateral, let original = request.targets.firstIndex(where: { $0.id == s.id }) else { return nil }
                if let entered = s.enteredLoad,
                   !entered.matchesTarget(pounds: s.weight, displayUnit: request.displayUnit) { return nil }
                return DoneSet(position: original, weight: s.weight, reps: min(s.reps, s.repsRight ?? s.reps),
                               left: s.repsRight == nil ? nil : s.reps, right: s.repsRight)
            }
            if !done.isEmpty { out[k] = done }
        }
        return out
    }

    /// Last session's sets for a lift, from this phone's history. UI tests
    /// keep no history, so Targets falls back to the demo's last time there;
    /// the automatic prefill doesn't, so the demo starts on the plan.
    static func pastSets(for lift: Lift, demoFallback: Bool) -> [Progression.Numbers] {
        if let request = LiftHistory.routineBaseline(for: lift)?.prescription {
            return request.targets.map(\.numbers)
        }
        // A different routine, changed scheme or legacy log can show
        // previous results, but the selected plan owns today's targets.
        if !LiftHistory.sets(for: lift.name).isEmpty {
            let requested = Progression.Numbers(weight: lift.today, reps: lift.reps,
                                                repsRight: lift.unilateral ? lift.reps : nil)
            return Array(repeating: requested, count: lift.sets)
        }
        guard demoFallback, let count = lift.history.first?.sets.count, count > 0 else { return [] }
        return (0..<count).map { n in
            let p = lift.previous(n)
            return Progression.Numbers(weight: p.0, reps: p.1, repsRight: lift.unilateral ? p.1 : nil)
        }
    }

    /// Writes a plan into the sets not yet ticked. Ticked sets keep theirs.
    private static func apply(_ plan: Progression.Plan, to list: inout [SetEntry], lift: Lift) {
        for i in list.indices where !list[i].done {
            guard let n = plan.sets[safe: i] else { continue }
            list[i].origin = .accepted
            list[i].weight = n.weight
            list[i].enteredLoad = nil
            list[i].reps = n.reps
            if lift.unilateral { list[i].repsRight = n.repsRight ?? n.reps }
            list[i].edited = nil
        }
    }

    // MARK: Today's plan

    /// A lift as today's workout shows it. Outside UI tests nothing of the
    /// demo's comes along: last time, best and est. max are only what this
    /// phone logged, so a lift with none starts as new and can't set a record.
    /// A plan lift as Start will prepare it, for the boards that show it.
    static func preparedForPlan(_ lift: Lift) -> Lift { prepared(lift) }

    private static func prepared(_ lift: Lift) -> Lift {
        guard !Motion.uiTesting else { return LiftHistory.apply(lift) }
        return LiftHistory.apply(lift.withoutHistory)
    }

    /// Lifts with an id seen earlier are dropped: sets are kept by lift id.
    private static func unique(_ lifts: [Lift]) -> [Lift] {
        var seen: Set<String> = []
        return lifts.filter { seen.insert($0.id).inserted }
    }

    /// What Start opens when no workout is under way: the saved plan, else
    /// the lifts of the last workout this phone logged, else a starter day
    /// from the onboarding numbers. UI tests always get the demo.
    private static func todaysPlan() -> PlanToday {
        if Motion.uiTesting { return PlanToday(name: Mock.workoutName, lifts: Mock.lifts) }
        if let saved = TodayPlan.load() {
            let lifts = saved.lifts.map { Lift(saved: $0) }
            return PlanToday(name: saved.name, lifts: lifts, pairs: saved.pairs ?? [:], pairRest: saved.pairRest ?? [:])
        }
        let last = lastUsedLifts()
        if !last.isEmpty { return PlanToday(name: TodayPlan.defaultName, lifts: last) }
        return PlanToday(name: TodayPlan.defaultName, lifts: starterLifts())
    }

    /// Today's plan as the session takes it up: its lifts and its supersets.
    private struct PlanToday {
        let name: String
        let lifts: [Lift]
        var pairs: [String: String] = [:]
        var pairRest: [String: Int] = [:]
    }

    /// The lifts of the newest workout in this phone's history, as a plan.
    private static func lastUsedLifts() -> [Lift] {
        guard let past = PastWorkout.recent(limit: 1).first else { return [] }
        return past.lifts.filter { lift in
            Progression.supportsRoutine(lift) && (!StationBook.requires(lift.kit) ||
                StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID) != nil)
        }
    }

    /// First run can create a session before equipment has been chosen.
    /// Never replace an active workout, saved plan or history.
    func refreshStarter() {
        guard !isActive, !Motion.uiTesting, TodayPlan.load() == nil,
              TrainingLog.logs.isEmpty, LiftHistory.all.isEmpty else { return }
        usePlan(PlanToday(name: TodayPlan.defaultName, lifts: Self.starterLifts()))
    }

    private static func starterLifts() -> [Lift] {
        ProgramEngine.starterLifts()
    }

    /// Makes a plan today's lifts, ready for Start.
    private func usePlan(_ plan: PlanToday) {
        title = Motion.uiTesting ? Mock.workoutName : plan.name
        var list = Self.unique(plan.lifts)
        // Never empty: the logger always has a lift on screen. Outside the
        // screenshot walk that's the starter day, never the demo lifter's.
        if list.isEmpty { list = Motion.uiTesting ? Mock.lifts : Self.starterLifts() }
        lifts = list
        // The plan's own supersets, not the last workout's. UI tests save no
        // plan, so the demo day keeps the one it starts with.
        if !Motion.uiTesting {
            let ids = list.map(\.id)
            let kept = PlanPairs.renamed(plan.pairs, rest: plan.pairRest, from: ids, to: ids)
            pairs = kept.pairs
            pairRest = kept.rest
        }
        reset()
    }

    /// Onboarding's first workout becomes today's plan, kept for next time.
    @discardableResult func adoptPlan(_ planned: [Lift], name: String = TodayPlan.defaultName) -> Bool {
        guard !isActive, !planned.isEmpty else { return false }
        let uniqueLifts = Self.unique(planned)
        guard !uniqueLifts.isEmpty, Motion.uiTesting || TodayPlan.save(name: name, lifts: uniqueLifts) else { return false }
        usePlan(PlanToday(name: name, lifts: uniqueLifts))
        return true
    }

    // MARK: Warm-ups and effort

    /// The suggested warm-ups for a lift, with Suggest warm-up sets on in
    /// Settings; none with it off.
    func warmups(for lift: Lift) -> [SmartSets.Warmup] {
        warmupsSuggested ? suggestedWarmups(for: lift) : []
    }

    /// Warm-ups for a lift, built for the plates and dumbbells you own and
    /// aimed at its first working set, whatever the setting says (Add
    /// warm-up sets asks for them).
    func suggestedWarmups(for lift: Lift) -> [SmartSets.Warmup] {
        let first = sets[lift.id]?.first
        let working = first?.weight ?? lift.today
        let reps = first?.reps ?? lift.reps
        if lift.equipment == .kettlebell { return bellWarmups(working: working) }
        let kind: SmartSets.LiftKind
        switch lift.equipment {
        case .barbell: kind = lift.name.contains("Deadlift") && !lift.name.contains("Romanian") ? .floorPull : .rackBarbell
        case .dumbbell, .machine: kind = .dumbbellOrMachine
        default: kind = .isolation
        }
        let rack: DumbbellRack? = lift.equipment == .dumbbell ? Loading.dumbbellRack : nil
        let list = SmartSets.warmups(working: working, reps: reps, kind: kind, bar: LiftBars.bar(for: lift).weight, plates: Loading.plates,
                                     step: Loading.step(lift.equipment), rack: rack, unit: Loading.unit)
        guard lift.equipment == .dumbbell || lift.equipment == .machine else { return list }
        // Only weights the kit can make: a pair you own, a pin on the stack.
        // Nothing at or over the working weight, and nothing twice.
        var out: [SmartSets.Warmup] = []
        for w in list {
            let snapped = Loading.snap(w.weight, lift.equipment)
            guard snapped > 0, (snapped < working), snapped > (out.last?.weight ?? 0) else { continue }
            out.append(SmartSets.Warmup(weight: snapped, reps: w.reps, plates: w.plates))
        }
        return out
    }

    /// Kettlebells come in fixed sizes, so warm-ups use real bells: about
    /// half and three quarters of the working bell, each moved to the
    /// nearest bell lighter than it.
    private func bellWarmups(working weight: Int) -> [SmartSets.Warmup] {
        let working = Loading.kettlebell(for: weight)
        var out: [SmartSets.Warmup] = []
        for (share, reps) in [(0.5, 8), (0.75, 4)] {
            let aim = Double(working) * share
            let lighter = Loading.kettlebells.filter { $0 < working }
            guard let bell = lighter.min(by: { abs(Double($0) - aim) < abs(Double($1) - aim) }) else { continue }
            if bell > (out.last?.weight ?? 0) { out.append(SmartSets.Warmup(weight: bell, reps: reps, plates: "")) }
        }
        return out
    }

    /// A lift's warm-up rows now, and whether they're the suggestion
    /// (folded into one row until opened) rather than rows added for this
    /// workout. The suggestion shows only with the setting on, until the
    /// lift's first working set is in, and not when hidden.
    func warmupRows(for lift: Lift) -> (rows: [WarmupEntry], suggested: Bool) {
        if let mine = warmupSets[lift.id] { return (mine, false) }
        guard warmupsSuggested, !warmupsHidden.contains(lift.id), !started(lift.id) else { return ([], false) }
        return (Self.suggestionRows(suggestedWarmups(for: lift), done: warmupsDone[lift.id] ?? [], lift: lift.id), true)
    }

    /// Suggested warm-ups as rows. Their ids are worked out from the lift
    /// and position, so a row keeps its identity from one look to the next.
    static func suggestionRows(_ list: [SmartSets.Warmup], done: Set<Int>, lift: String) -> [WarmupEntry] {
        let h = UInt32(truncatingIfNeeded: lift.hashValue)
        return list.enumerated().map { i, w in
            let id = UUID(uuidString: String(format: "%08X-5741-4000-8000-%012X", h, UInt32(i))) ?? UUID()
            return WarmupEntry(id: id, weight: w.weight, reps: w.reps, done: done.contains(i), plates: w.plates)
        }
    }

    /// The rows a lift shows, made the lift's own so they can change.
    private func ownWarmups(_ id: String) -> [WarmupEntry] {
        if let mine = warmupSets[id] { return mine }
        guard let lift = lifts.first(where: { $0.id == id }) else { return [] }
        return warmupRows(for: lift).rows
    }

    /// Ticks or unticks a warm-up of a lift (the current one when no id is given).
    func toggleWarmup(_ i: Int, lift id: String? = nil) {
        guard canLog(id ?? lift.id) else { return }
        let key = id ?? lift.id
        clearRestore()
        if var mine = warmupSets[key] {
            guard mine.indices.contains(i) else { return }
            mine[i].done.toggle()
            if mine[i].done { Feel.warmupDone() }
            warmupSets[key] = mine
        } else {
            var done = warmupsDone[key] ?? []
            if done.contains(i) { done.remove(i) } else { done.insert(i); Feel.warmupDone() }
            warmupsDone[key] = done
        }
        saveSoon()
    }

    /// The lift's ••• menu, Add warm-up sets: the suggested warm-ups for
    /// this workout only, open and ready to tick, whatever the setting. A
    /// lift with nothing to suggest (bodyweight) gets one row to fill in.
    func addWarmups(to id: String) {
        guard let lift = lifts.first(where: { $0.id == id }) else { return }
        clearRestore()
        var rows = Self.suggestionRows(suggestedWarmups(for: lift), done: warmupsDone[id] ?? [], lift: id)
        if rows.isEmpty { rows = [Self.blankWarmup(for: lift, after: [])] }
        warmupSets[id] = rows
        warmupsHidden.remove(id)
        Feel.selection()
        saveSoon()
    }

    /// Add warm-up set, beside Add set: one more W row to fill in.
    func addWarmup(to id: String) {
        guard let lift = lifts.first(where: { $0.id == id }) else { return }
        clearRestore()
        var rows = ownWarmups(id)
        rows.append(Self.blankWarmup(for: lift, after: rows))
        warmupSets[id] = rows
        warmupsHidden.remove(id)
        Feel.selection()
        saveSoon()
    }

    /// A new warm-up row: the last warm-up's weight, else the empty bar
    /// on a barbell and nothing on other kit; five reps.
    static func blankWarmup(for lift: Lift, after rows: [WarmupEntry]) -> WarmupEntry {
        let weight = rows.last?.weight ?? (lift.equipment == .barbell ? LiftBars.barPounds(for: lift) : 0)
        return WarmupEntry(weight: weight, reps: rows.last?.reps ?? 5)
    }

    /// Remove warm-up sets (or Hide warm-ups, for the suggestion): none for
    /// this lift for the rest of the workout.
    func removeWarmups(from id: String) {
        clearRestore()
        warmupSets[id] = nil
        warmupsDone[id] = nil
        warmupsHidden.insert(id)
        if warmupFocus?.lift == id { warmupFocus = nil }
        saveSoon()
    }

    /// One warm-up row swiped away. The last one gone means none.
    func removeWarmup(_ i: Int, from id: String) {
        var rows = ownWarmups(id)
        guard rows.indices.contains(i) else { return }
        rows.remove(at: i)
        clearRestore()
        if warmupFocus?.lift == id { warmupFocus = nil }
        Feel.skip()
        if rows.isEmpty {
            removeWarmups(from: id)
        } else {
            warmupSets[id] = rows
            saveSoon()
        }
    }

    /// The warm-up being filled in, if the pad is on one.
    var focusedWarmup: WarmupEntry? {
        guard let f = warmupFocus else { return nil }
        return warmupSets[f.lift]?[safe: f.index]
    }

    /// The field the pad is filling in: a warm-up's or a drop set's, else the set's.
    var editingField: Field { warmupFocus?.field ?? dropFocus?.field ?? field }

    /// A warm-up's weight or reps was tapped: the pad fills that in. A
    /// suggested row becomes the lift's own as it changes.
    func focusWarmup(_ i: Int, _ f: Field, lift id: String) {
        commitBuffer()
        carry = nil
        dropFocus = nil
        let rows = ownWarmups(id)
        guard rows.indices.contains(i) else { return }
        warmupSets[id] = rows
        warmupFocus = WarmupFocus(lift: id, index: i, field: f == .weight ? .weight : .reps)
    }

    /// The pad went away: nothing of a warm-up is being typed any more.
    func endWarmupEdit() {
        warmupFocus = nil
    }

    /// A key on the pad while a warm-up is being filled in: digits, ⌫ and
    /// the ± steps, the same as on a set. A ticked warm-up keeps its numbers.
    private func keyWarmup(_ k: String, _ f: WarmupFocus) {
        guard var rows = warmupSets[f.lift], rows.indices.contains(f.index), !rows[f.index].done else { Feel.error(); return }
        clearRestore()
        let owner = lifts.first { $0.id == f.lift } ?? lift
        var value = f.field == .weight ? rows[f.index].weight : rows[f.index].reps
        if buffer.isEmpty && k != "⌫" { originalWarmup = rows[f.index] }
        switch k {
        case "⌫":
            Feel.backspace()
            if buffer.count == 1, let old = originalWarmup, old.id == rows[f.index].id {
                rows[f.index] = old
                warmupSets[f.lift] = rows
                buffer = ""
                saveSoon()
                return
            }
            buffer = String(buffer.dropLast())
            // Like a set: emptied, the number stays as it was.
            if let v = typedValue(f.field) { value = v }
        case "+5", "−5":
            buffer = ""
            Feel.step(passedLast: false)
            let up = k == "+5"
            value = f.field == .weight ? Self.nudged(value, up: up, owner) : max(0, value + (up ? 1 : -1))
        default:
            guard appendKey(k, field: f.field) else { return }
            value = typedValue(f.field) ?? value
        }
        if f.field == .weight { rows[f.index].weight = value } else { rows[f.index].reps = value }
        warmupSets[f.lift] = rows
        saveSoon()
    }

    // MARK: Drop sets

    /// Set n of a lift becomes a drop set of the set above it, for today
    /// (long-press and drag it onto that set, or its menu). It leaves the
    /// working sets the way a removed set does: a record it held is taken
    /// back and the lift's records counted again, since a drop set is
    /// never a record. Undo puts it back.
    @discardableResult
    func makeDrop(_ n: Int, of id: String) -> Bool {
        guard canLog(id) else { return false }
        guard let list = sets[id], let made = DropSets.make(n, in: list, drops: drops[id] ?? []) else { return false }
        let before = restorable
        guard takeOut(n, from: id) != nil else { return false }
        drops[id] = made.drops
        Feel.entered()
        saveSoon()
        offerRestore("Drop set, just for today", before)
        return true
    }

    /// Ticks or unticks a drop set. No rest, no record, no moving on: it's
    /// part of the set it hangs off.
    func toggleDrop(_ dropID: UUID, lift id: String) {
        guard canLog(id) else { return }
        guard var list = drops[id], let i = list.firstIndex(where: { $0.id == dropID }) else { return }
        clearRestore()
        list[i].done.toggle()
        list[i].loggedAt = list[i].done ? Date.now : nil
        if list[i].done { Feel.entered() } else { Feel.skip() }
        if dropFocus?.id == dropID { dropFocus = nil }
        drops[id] = list
        saveNow()
    }

    /// One drop set swiped away. Undo puts it back.
    func removeDrop(_ dropID: UUID, lift id: String) {
        guard canLog(id) else { return }
        guard var list = drops[id], let i = list.firstIndex(where: { $0.id == dropID }) else { return }
        let before = restorable
        let k = DropSets.children(of: list[i].parent, in: list).firstIndex { $0.id == dropID } ?? 0
        list.remove(at: i)
        drops[id] = list.isEmpty ? nil : list
        if dropFocus?.id == dropID { dropFocus = nil }
        Feel.skip()
        saveSoon()
        offerRestore("Drop set \(DropSets.label(k)) removed", before)
    }

    /// The drop set being filled in, if the pad is on one.
    var focusedDrop: DropEntry? {
        guard let f = dropFocus else { return nil }
        return drops[f.lift]?.first { $0.id == f.id }
    }

    /// A drop set's weight or reps was tapped: the pad fills that in.
    func focusDrop(_ dropID: UUID, _ f: Field, lift id: String) {
        commitBuffer()
        carry = nil
        warmupFocus = nil
        guard (drops[id] ?? []).contains(where: { $0.id == dropID }) else { return }
        dropFocus = DropFocus(lift: id, id: dropID, field: f)
    }

    /// The pad went away: no drop set is being typed into any more.
    func endDropEdit() {
        dropFocus = nil
    }

    /// A key on the pad while a drop set is being filled in: digits, ⌫ and
    /// the ± steps, as on a set. A ticked drop keeps its numbers.
    private func keyDrop(_ k: String, _ f: DropFocus) {
        guard var list = drops[f.lift], let i = list.firstIndex(where: { $0.id == f.id }), !list[i].done else {
            Feel.error()
            return
        }
        clearRestore()
        let owner = lifts.first { $0.id == f.lift } ?? lift
        var value = Self.value(list[i].asSet, f.field)
        if buffer.isEmpty && k != "⌫" { originalDrop = list[i] }
        switch k {
        case "⌫":
            Feel.backspace()
            if buffer.count == 1, let old = originalDrop, old.id == list[i].id {
                list[i] = old
                drops[f.lift] = list
                buffer = ""
                saveSoon()
                return
            }
            buffer = String(buffer.dropLast())
            if let v = typedValue(f.field) { value = v }
        case "+5", "−5":
            buffer = ""
            Feel.step(passedLast: false)
            let up = k == "+5"
            value = f.field == .weight ? Self.nudged(value, up: up, owner) : max(0, value + (up ? 1 : -1))
        default:
            guard appendKey(k, field: f.field) else { return }
            value = typedValue(f.field) ?? value
        }
        switch f.field {
        case .weight:
            list[i].weight = value
            list[i].enteredLoad = EnteredLoad(buffer, unit: Units.current)
        case .reps: list[i].reps = value
        case .repsRight: list[i].repsRight = value
        }
        drops[f.lift] = list
        saveSoon()
    }

    // MARK: Skip and swap

    /// Skips a lift for today: it folds as Skipped, its open sets leave
    /// what's left to do, and if it was the lift you're on the dock moves to
    /// the next lift with sets left. Sets already ticked stay logged. Undo
    /// (or opening it again) brings it back.
    func skipLift(_ id: String) {
        guard canLog(id) else { return }
        guard let i = index(of: id), !skipped.contains(id) else { return }
        let before = restorable
        let name = lifts[i].name
        skipped.insert(id)
        clearOrphanedRest()
        if warmupFocus?.lift == id { warmupFocus = nil }
        if dropFocus?.lift == id { dropFocus = nil }
        if i == liftIndex, let next = nextOpenLift() {
            liftIndex = next
            activeSet = currentSets.firstIndex { !$0.done } ?? 0
            field = firstField
            buffer = ""
            carry = nil
        }
        Feel.skip()
        saveSoon()
        offerRestore("\(name) skipped", before)
    }

    // A checked drop can be the only work on this lift. A draft annotation
    // also needs its original row until the user clears it or finishes.
    func canSwap(_ id: String) -> Bool {
        canLog(id) && index(of: id) != nil &&
            !(sets[id] ?? []).contains { $0.done || $0.note != nil } &&
            !(drops[id] ?? []).contains { $0.done || $0.note != nil }
    }

    /// Swaps a lift nothing has been logged on for another from the
    /// library, in the same place, with its own sets from last time. Undo
    /// puts the first one back. False when it can't (a set is in, or the
    /// other lift is already in the workout).
    @discardableResult
    func swapLift(_ id: String, for e: Exercise) -> Bool {
        guard canLog(id) else { return false }
        guard let i = index(of: id), canSwap(id) else { Feel.error(); return false }
        guard !ExerciseLibrary.offered([e], without: lifts.map(\.name)).isEmpty else { Feel.error(); return false }
        let fresh = Self.prepared(Lift.fresh(e))
        let before = restorable
        let name = lifts[i].name
        breakSuperset(id)
        lifts[i] = fresh
        keepsPlan = true
        if let request = prescriptions[id] {
            replacements.append(LiftAttempt(name: name, request: request, rows: sets[id] ?? [],
                                            skipped: skipped.contains(id), replacedBy: fresh.id))
        }
        prescriptions[id] = nil
        sets[id] = nil
        drops[id] = nil
        warmupSets[id] = nil
        warmupsDone[id] = nil
        warmupsHidden.remove(id)
        skipped.remove(id)
        picks[id] = nil
        targetNotes[id] = nil
        programLifts.remove(id)
        rampedLifts.remove(id)
        bests[id] = nil
        sets[fresh.id] = prefilled(fresh)
        if i == liftIndex {
            activeSet = 0
            field = firstField
            buffer = ""
            carry = nil
            warmupFocus = nil
            dropFocus = nil
        }
        Feel.selection()
        saveSoon()
        offerRestore("\(name) swapped for \(fresh.name)", before)
        return true
    }

    // MARK: Undo toast

    /// The workout as it stands, for the Undo toast.
    private var restorable: Restorable {
        Restorable(lifts: lifts, sets: sets, prescriptions: prescriptions, replacements: replacements, keepsPlan: keepsPlan, drops: drops, skipped: skipped, liftIndex: liftIndex, activeSet: activeSet,
                   bests: bests, newRecords: newRecords, pairs: pairs, pairRest: pairRest, warmupSets: warmupSets,
                   warmupsDone: warmupsDone, warmupsHidden: warmupsHidden, picks: picks, targetNotes: targetNotes,
                   programLifts: programLifts, rampedLifts: rampedLifts, timerOwner: activeTimerOwner)
    }

    private var activeTimerOwner: (lift: String, row: UUID)? {
        guard restEndsAt != nil || restPending, let r = restFor,
              let list = sets[r.lift], list.indices.contains(r.set), list[r.set].done else { return nil }
        return (r.lift, list[r.set].id)
    }

    /// Shows the Undo toast for a change, with the workout as it was before it.
    private func offerRestore(_ message: String, _ state: Restorable) {
        dismissLayoutUndo()
        undoOffer = UndoOffer(session: sessionID,
                              deadline: ContinuousClock().now.advanced(by: .seconds(Self.undoSeconds)),
                              message: message, state: state)
        undoOfferTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(WorkoutSession.undoSeconds))
            guard !Task.isCancelled else { return }
            Motion.run(Motion.travel) { self?.undoOffer = nil }
        }
    }

    /// The toast goes: its time is up, or something else changed.
    func clearRestore() {
        if !heldRows.isEmpty { heldRows = [:] }
        dismissLayoutUndo()
    }

    // Retiring a layout snapshot must not consume the separate Shorter today choice.
    private func dismissLayoutUndo() {
        undoOfferTask?.cancel()
        undoOfferTask = nil
        undoOffer = nil
        layoutUndoNotice = nil
    }

    private func supersedeLayoutUndo() {
        guard let offer = undoOffer else { return }
        dismissLayoutUndo()
        guard offer.session == sessionID, ContinuousClock().now < offer.deadline else { return }
        showLayoutNotice("Set undone. The layout change stayed.")
    }

    private func showLayoutNotice(_ message: String) {
        Motion.run(Motion.change) { layoutUndoNotice = message }
        undoOfferTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(WorkoutSession.undoSeconds))
            guard !Task.isCancelled else { return }
            Motion.run(Motion.fade) { self?.layoutUndoNotice = nil }
        }
    }

    /// Undo on the toast: the lifts, sets, drop sets, order, skips and the
    /// day's records go back to how they were just before the change.
    @discardableResult
    func undoChange(offerID: UUID? = nil) -> Bool {
        guard isActive, finishedAt == nil, !pausedForSafety,
              let offer = undoOffer, offer.session == sessionID,
              offerID == nil || offer.id == offerID else { return false }
        guard ContinuousClock().now < offer.deadline else {
            dismissLayoutUndo()
            showLayoutNotice("That layout change can’t be undone now. Your sets are unchanged.")
            return false
        }
        clearRestore()
        var s = offer.state
        // Undo changes layout only. Keep subsequent timing evidence with its
        // original checked row, even when an earlier set shifted its index.
        // Never start a timer or reconstruct elapsed time from a deadline.
        var restoredRest: (lift: String, set: Int)?
        if let owner = s.timerOwner, let old = s.sets[owner.lift],
           let index = old.firstIndex(where: { $0.id == owner.row && $0.done }) {
            let live = sets[owner.lift]?.first { $0.id == owner.row && $0.done }
            if let live, let timing = live.timing,
               timing.loggedAt == old[index].timing?.loggedAt,
               uniqueRecordSource(owner.row, occurrence: owner.lift),
               s.sets.values.joined().lazy.filter({ $0.id == owner.row }).prefix(2).count == 1,
               !s.drops.values.joined().contains(where: { $0.id == owner.row }) {
                s.sets[owner.lift]?[index].timing = timing
                if let active = activeTimerOwner, active.lift == owner.lift, active.row == owner.row {
                    restoredRest = (owner.lift, index)
                }
            } else {
                // Removing the timer owner cancels its rest. Restoring the
                // checked set cannot turn that cancellation into evidence.
                s.sets[owner.lift]?[index].timing?.interrupted = true
            }
        }
        lifts = s.lifts
        sets = s.sets
        prescriptions = s.prescriptions
        replacements = s.replacements
        keepsPlan = s.keepsPlan
        drops = s.drops
        skipped = s.skipped
        bests = s.bests
        newRecords = s.newRecords
        pairs = s.pairs
        pairRest = s.pairRest
        warmupSets = s.warmupSets
        warmupsDone = s.warmupsDone
        warmupsHidden = s.warmupsHidden
        picks = s.picks
        targetNotes = s.targetNotes
        invalidateUnmatchedRecords()
        programLifts = s.programLifts
        rampedLifts = s.rampedLifts
        liftIndex = max(0, min(s.liftIndex, lifts.count - 1))
        activeSet = min(max(0, s.activeSet), max(0, currentSets.count - 1))
        field = firstField
        buffer = ""
        carry = nil
        warmupFocus = nil
        dropFocus = nil
        // What pointed at a set by position may point elsewhere now.
        clearUndo()
        dismissRating()
        restFor = restoredRest
        justLogged = nil
        Feel.skip()
        saveSoon()
        return true
    }

    /// The optional effort rating, kept with the set it's for. It's a note
    /// only: no weight changes because of it, and skipping it changes nothing.
    func rate(_ rpe: Double) {
        guard let r = ratingFor, var list = sets[r.lift], list.indices.contains(r.set) else { return }
        clearRestore()
        Feel.selection()
        list[r.set].rpe = rpe
        sets[r.lift] = list
        dismissRating()
        saveSoon()
    }

    /// Build 29: the effort chips on the set pad's reps field, for the set
    /// being typed. Tapping the chosen one again clears it.
    func setEffort(_ rpe: Double?, lift id: String, set n: Int) {
        guard canLog(id), var list = sets[id], list.indices.contains(n) else { return }
        clearRestore()
        Feel.selection()
        list[n].rpe = list[n].rpe == rpe ? nil : rpe
        sets[id] = list
        saveSoon()
    }

    /// Puts the effort row away without a rating.
    func dismissRating() {
        ratingFor = nil
    }

    /// Optional RPE remains attached to the set which completed the lift.
    /// Keep the offer available through rest. A later tick clears it.
    private func offerEffort(for id: String, set: Int, completed: Bool) {
        dismissRating()
        guard completed, effortOn, activeDecisionID == nil, effortOffered.insert(id).inserted else { return }
        ratingFor = (id, set)
    }

    /// Starts a workout a program built, with each set's weight and reps.
    /// The plan Start opens next time stays as it was.
    func start(program plan: [(lift: Lift, sets: [(weight: Int, reps: Int)])], name: String? = nil,
               pairs dayPairs: [String: String] = [:], pairRest dayRest: [String: Int] = [:]) {
        guard !isActive else { showsLogger = true; return }
        guard !plan.isEmpty else { startPlan(); return }
        lifts = Self.unique(plan.map(\.lift))
        // The program's supersets, by its lifts' own ids; none left from another day.
        pairs = dayPairs
        pairRest = dayRest
        if Motion.uiTesting {
            title = Mock.workoutName
        } else {
            title = name ?? "\(plan[0].lift.name) day"
        }
        reset()
        for item in plan {
            guard var list = sets[item.lift.id] else { continue }
            for (i, s) in item.sets.enumerated() where list.indices.contains(i) {
                list[i].weight = s.weight
                list[i].reps = s.reps
                if item.lift.unilateral { list[i].repsRight = s.reps }
            }
            sets[item.lift.id] = list
            prescriptions[item.lift.id] = LiftPrescription(lift: item.lift, rows: list,
                                                            temporary: false, program: true)
            // The program owns these targets. A ramp never flattens.
            programLifts.insert(item.lift.id)
            picks[item.lift.id] = nil
            targetNotes[item.lift.id] = "These are today’s program targets."
            if Set(item.sets.map { "\($0.weight)x\($0.reps)" }).count > 1 { rampedLifts.insert(item.lift.id) }
        }
        // Not start(): that resets the sets and would wipe the program's weights.
        isActive = true
        startedAt = .now
        fromProgram = true
        if Self.persists, !Motion.uiTesting { NotificationPlanner.resumeAfterStop() }
        RestAlerts.shared.prepare()
        showsLogger = true
        saveSoon()
    }

    /// The workout came from the program, so finishing moves it to the next day.
    var fromProgram = false

    /// The active flag is cleared when Finish consumes the day. Done
    /// still belongs to that program, even if every slot was swapped.
    var isProgramSession: Bool { fromProgram || programID != nil || !programLifts.isEmpty }

    /// Set rows no longer record which target allowed extra reps. Never
    /// flatten a wave, tier, ladder or an unidentified program into fixed reps.
    var hasShareableProgramTargets: Bool {
        guard isProgramSession else { return true }
        guard wavePosition == nil, let day = programDay, !day.slots.isEmpty else { return false }
        return day.slots.allSatisfy {
            $0.kind != .tier && $0.kind != .trainingMax && $0.trainingMax == nil && $0.testSet == nil
        }
    }

    /// Started without changing today's plan (an empty workout, a routine
    /// or a recent workout from Train): finishing logs it but leaves the
    /// plan Start opens next time as it was.
    private(set) var keepsPlan = false

    /// A prospective edit was already saved outside this workout.
    func protectEditedPlan(_ id: String? = nil, today: Bool = false) {
        if let id {
            prescriptions[id]?.nextPlanEdited = true
            if today { prescriptions[id]?.editedTodayPlan = true }
        }
        keepsPlan = true
        saveNow()
    }

    // MARK: Clock and pause

    var isPaused: Bool { pausedAt != nil }

    /// The start time the clock counts from, moved later by any pauses.
    var clockStart: Date? { startedAt.map { $0.addingTimeInterval(pausedTotal) } }

    /// Seconds trained so far, pauses left out.
    func elapsed(at now: Date = .now) -> TimeInterval {
        guard let start = clockStart else { return 0 }
        return max(0, (pausedAt ?? now).timeIntervalSince(start))
    }

    // A backward wall clock can still be after Start but before Pause.
    // Never resume with a negative pause or count more than wall time.
    private func acceptsClock(_ stamp: Date) -> Bool {
        guard pausedTotal >= 0 else { return false }
        if let clockStart, (pausedAt ?? stamp) < clockStart { return false }
        return pausedAt.map { $0 <= stamp } ?? true
    }

    private func hasTick(after stamp: Date) -> Bool {
        sets.values.joined().contains { $0.done && ($0.timing?.loggedAt ?? .distantPast) > stamp } ||
            drops.values.joined().contains { $0.done && ($0.loggedAt ?? .distantPast) > stamp }
    }

    private func resumeClock(at stamp: Date) {
        guard let pausedAt else { return }
        pausedTotal += stamp.timeIntervalSince(pausedAt)
        self.pausedAt = nil
    }

    func togglePause() {
        let stamp = Date.now
        guard acceptsClock(stamp) else { historySaveFailed = true; return }
        interruptLiveTiming()
        if pausedAt == nil { pausedAt = stamp }
        else { resumeClock(at: stamp) }
        saveSoon()
    }

    /// Minutes left at about 2.5 min a set, rest included.
    var minutesLeft: Int { Int((Double(setsTotal - setsDone) * 2.5).rounded()) }

    /// Where a lift started, as time into the workout.
    func startOffset(of id: String) -> String? {
        guard let t = liftStarts[id], let start = clockStart else { return nil }
        return max(0, t.timeIntervalSince(start)).clock
    }

    func isLiftDone(_ id: String) -> Bool { !(sets[id] ?? []).contains { !$0.done } }

    // MARK: Last time and best

    var liftStarted: Bool { currentSets.contains(where: \.done) }

    /// Whether any of a lift's sets is ticked.
    func started(_ id: String) -> Bool { (sets[id] ?? []).contains(where: \.done) }

    /// Whether the lift has a real last time. A lift never logged has none,
    /// so nothing in the logger may say "last time" for it.
    func hasLast(_ lift: Lift) -> Bool { !lift.history.isEmpty }

    /// Last time's top set for a lift. With no history this is only the
    /// plan's numbers: check hasLast(_:) before calling it last time.
    func last(_ lift: Lift) -> (weight: Int, reps: Int) {
        let p = lift.previous(0)
        return (p.0, p.1)
    }

    /// The best a record today beat, as the logger's gold line says it:
    /// "225 × 6", or "11 reps". Nil when history kept none.
    func bestBefore(_ lift: Lift) -> String? {
        guard mayCompare(lift) else { return nil }
        let b = LiftHistory.seed(lift)
        guard !b.isEmpty else { return nil }
        if lift.isTimedHold { return b.reps > 0 ? "\(b.reps) sec" : nil }
        if !lift.equipment.hasWeight { return b.reps > 0 ? "\(b.reps) reps" : nil }
        guard b.weight > 0, b.reps > 0 else { return nil }
        return "\(Units.number(b.weight)) × \(b.reps)"
    }

    /// What a record set beat, in the banner's own words: "est. max 276,
    /// was 270", "was 225 × 6". Empty when history can't say.
    func recordWords(_ n: Int, lift: Lift) -> String {
        guard mayCompare(lift), let list = sets[lift.id], list.indices.contains(n) else { return "" }
        return RecordWording.describe(set: list[n], lift: lift, over: Self.bestBefore(n, in: list, lift: lift)).was
    }

    /// What a set of this lift has to beat right now.
    func best(for lift: Lift) -> LiftBest {
        guard mayCompare(lift) else { return .empty }
        return bests[lift.id] ?? LiftHistory.seed(lift)
    }

    /// A set came off (unticked or undone): the lift's best for today goes
    /// back to history plus the sets still ticked, and the lift leaves the
    /// records list when none of its sets holds one.
    private func recountBest(_ id: String) {
        guard let lift = lifts.first(where: { $0.id == id }) else { return }
        let list = sets[id] ?? []
        let replay = Self.recounted(list, lift: lift, eligible: mayCompare(lift))
        for (before, after) in zip(list, replay.sets) where before.isRecord && !after.isRecord {
            withdrawRecord(for: before.id)
        }
        sets[id] = replay.sets
        bests[id] = replay.best
        if replay.sets.contains(where: { $0.isRecord }) {
            if !newRecords.contains(lift.name) { newRecords.append(lift.name) }
        } else {
            newRecords.removeAll { $0 == lift.name }
        }
    }

    /// Adds a lift from the library to today's workout and opens it.
    func addLift(_ e: Exercise) {
        guard !pausedForSafety else { return }
        clearRestore()
        let lift = Self.prepared(Lift.fresh(e))
        lifts.append(lift)
        sets[lift.id] = prefilled(lift)
        select(lifts.count - 1)
        saveSoon()
    }

    // MARK: Targets

    /// Suggestions are tied to the original rows, station and unit. If a
    /// row was removed or replaced, index-based bulk edits could move a
    /// heavy top-set target into a backoff slot. Individual editing stays on.
    func canSetTargets(_ lift: Lift) -> Bool {
        guard canLog(lift.id), !programLifts.contains(lift.id), hasLast(lift), mayCompare(lift),
              let request = prescriptions[lift.id], !request.program, request.shortenedBy == nil,
              !request.temporary || picks[lift.id] != nil,
              let rows = sets[lift.id], rows.contains(where: { !$0.done }),
              request.targets.map(\.id) == rows.map(\.id) else { return false }
        return Motion.uiTesting || LiftHistory.routineBaseline(for: lift)?.prescription?.displayUnit == Units.current.rawValue
    }

    func targetOptions(for lift: Lift) -> [Progression.Option] {
        guard canSetTargets(lift), let request = prescriptions[lift.id], let list = sets[lift.id] else { return [] }
        let past = Self.pastSets(for: lift, demoFallback: true)
        let kit = Progression.kit(for: lift)
        guard Progression.startIfUnavailable(past, kit: kit) == nil,
              LiftHistory.stationHold(for: lift, proposed: past, kit: kit, now: .now) == nil else { return [] }
        if lift.repStyle != nil {
            guard !list.contains(where: { $0.done || $0.edited == true }) else { return [] }
            var options = Progression.styleOptions(kit: kit, prior: past, requested: request.targets.map(\.numbers), lift: lift)
            if lift.repStyle?.kind == .fixed, partner(of: lift.id) == nil, !request.temporary,
               request.stopped != true, past == request.targets.map(\.numbers),
               let review = Self.rotationReview(lift, now: .now), review.gap <= 17 {
                options.append(.init(choice: .progress, plan: review.plan))
            }
            return options
        }
        var out: [Progression.Option] = []
        for c in Progression.Choice.allCases {
            if c == .practice {
                guard !list.contains(where: { $0.done || $0.edited == true }) else { continue }
                var original = request
                // Allow the user to see or undo the choice before logging.
                if picks[lift.id] == .practice { original.temporary = false }
                if let plan = Self.practicePlan(for: lift, request: original, now: startedAt ?? .now) {
                    out.append(.init(choice: c, plan: plan))
                }
            } else if let plan = Progression.plan(kit: kit, targetReps: lift.reps, count: list.count, last: past,
                                                  readiness: nil, choice: c),
                      plan.choice == c, c == .repeatLast || plan.sets != past {
                out.append(.init(choice: c, plan: plan))
            }
        }
        return out
    }

    /// A manual override changes open rows only. Keep the original targets
    /// frozen. A temporary choice can be undone before the first set.
    func chooseTarget(_ choice: Progression.Choice, for id: String? = nil) {
        guard let target = id == nil ? lift : lifts.first(where: { $0.id == id }),
              let option = targetOptions(for: target).first(where: { $0.choice == choice }),
              var list = sets[target.id], let request = prescriptions[target.id] else { return }
        clearRestore()
        if picks[target.id] != choice { Feel.selection() }
        Self.apply(option.plan, to: &list, lift: target)
        sets[target.id] = list
        if Set(option.plan.sets).count > 1 { rampedLifts.insert(target.id) }
        let temporary = option.plan.sets != request.targets.map(\.numbers) ||
            (request.temporary && list.contains(where: \.done))
        prescriptions[target.id]?.temporary = temporary
        prescriptions[target.id]?.accepted = temporary ? request.targets.enumerated().map { i, item in
            guard list.indices.contains(i), !list[i].done, option.plan.sets.indices.contains(i) else {
                return request.accepted?.first(where: { $0.id == item.id }) ?? item
            }
            return LiftPrescription.Target(id: item.id, numbers: option.plan.sets[i])
        } : nil
        picks[target.id] = choice
        targetNotes[target.id] = temporary && choice != .practice ?
            "For today only. Your original targets stay in place." : option.plan.reason
        buffer = ""
        carry = nil
        saveSoon()
    }

    /// Weight of the set being entered.
    var activeWeight: Int { focusedWarmup?.weight ?? focusedDrop?.weight ?? currentSets[safe: activeSet]?.weight ?? lift.today }

    // MARK: Supersets

    /// The lift paired with this one, and whether this one goes first (A1).
    func partner(of id: String) -> (other: String, isFirst: Bool)? {
        if let second = pairs[id] { return (second, true) }
        if let first = pairs.first(where: { $0.value == id })?.key { return (first, false) }
        return nil
    }

    var inSuperset: Bool { partner(of: lift.id) != nil }

    /// The A1 lift of the current superset.
    var supersetFirst: String? {
        guard let p = partner(of: lift.id) else { return nil }
        return p.isFirst ? lift.id : p.other
    }

    /// Round of the current superset, counted from A1's next open set.
    var supersetRound: (now: Int, of: Int)? {
        guard let first = supersetFirst, let second = pairs[first] else { return nil }
        let a = sets[first] ?? [], b = sets[second] ?? []
        let total = max(a.count, b.count)
        let open = min(a.firstIndex { !$0.done } ?? a.count, b.firstIndex { !$0.done } ?? b.count)
        return (min(open + 1, total), total)
    }

    func updatePlateau(_ response: Plateau.Trial?, for id: String) {
        guard canLog(id), let exercise = lifts.first(where: { $0.id == id }),
              var current = plateauSuggestion(for: exercise), let response,
              current.outcome == nil, !started(id) else { return }
        var submitted = response
        submitted.choice = current.choice
        submitted.shown = current.shown
        guard submitted == current else { return }
        dismissLayoutUndo()
        current.shown = current.shown ?? .now
        current.choice = response.choice
        prescriptions[id]?.plateau = current
        saveNow()
    }

    // Manual review may reveal a suggestion. Only a separate tap can accept it.
    func reopenPlateau(for id: String) -> Bool {
        guard !started(id), let exercise = lifts.first(where: { $0.id == id }),
              let trial = manualPlateau(for: exercise) else { return false }
        dismissLayoutUndo()
        prescriptions[id]?.plateau = trial
        saveNow()
        return true
    }

    /// A choice applies only to future timers on this occurrence. It never
    /// changes a running clock, including one restored from a draft.
    func chooseRestToday(_ seconds: Int?, for id: String) {
        guard isActive, canLog(id), partner(of: id) == nil, prescriptions[id] != nil,
              seconds.map({ (15...3600).contains($0) }) ?? true else { return }
        if liveState.todayRest == nil { liveState.todayRest = [:] }
        liveState.todayRest?[id] = seconds
        if prescriptions[id]?.plateau?.choice == .accepted {
            prescriptions[id]?.plateau?.outcome = .undone
        }
        activeDecisionID = nil
        saveNow()
    }

    func confirmTrialRest(for id: String, confirmed: Bool) {
        guard canLog(id), trialIsCurrent(id), let trial = prescriptions[id]?.plateau, trial.timer != nil,
              let rows = sets[id], rows.count == trial.reps.count, rows.allSatisfy(\.done) else { return }
        prescriptions[id]?.plateau?.confirmedSeconds = confirmed ? trial.seconds : nil
        saveNow()
    }

    private func trialInvalid(_ item: Lift, order: Int) -> Bool {
        guard let request = prescriptions[item.id], let trial = request.plateau else { return true }
        let usual = Self.baseRest(for: item)
        guard lifts.indices.contains(order), lifts[order].id == item.id, trial.order == order,
              !request.temporary, request.stopped != true, request.technique != .changedTechnique,
              request.hasCurrentStation, partner(of: item.id) == nil,
              usual.seconds == trial.originalRest, usual.source == trial.originalSource,
              request.restContext?.intent == (UserDefaults.standard.object(forKey: "goal") as? Int),
              (sets[item.id] ?? []).map(\.id) == request.targets.map(\.id) else { return true }
        let preceding = lifts.prefix(order)
        if let expected = trial.earlier, expected != preceding.map({ sets[$0.id]?.filter(\.done).count ?? 0 }) { return true }
        if let expected = trial.earlierExercises, expected != preceding.map({ $0.exerciseID ?? $0.id }) { return true }
        return false
    }

    func trialIsCurrent(_ id: String) -> Bool {
        guard let order = lifts.firstIndex(where: { $0.id == id }) else { return false }
        return !trialInvalid(lifts[order], order: order)
    }

    func restChoice(_ id: String) -> RestPolicy.Selection {
        if let p = partner(of: id), !skipped.contains(p.other) {
            return .init(seconds: pairRest[p.isFirst ? id : p.other] ?? 90, source: .pair)
        }
        if let request = prescriptions[id], !request.temporary, request.stopped != true,
           let longer = request.plateau?.timer, request.hasCurrentStation,
           trialIsCurrent(id) {
            return .init(seconds: longer, source: .trial)
        }
        if let seconds = liveState.todayRest?[id], (15...3600).contains(seconds) {
            return .init(seconds: seconds, source: .today)
        }
        guard let item = lifts.first(where: { $0.id == id }) else {
            return .init(seconds: Self.individualRest(150), source: .inherited)
        }
        return Self.baseRest(for: item)
    }

    func restAfter(_ id: String) -> Int { restChoice(id).seconds }

    static func baseRest(for lift: Lift) -> RestPolicy.Selection {
        let suggestion = lift.restOrigin == .suggested
            ? ExerciseLibrary.named(lift.name)?.suggestedRestWork.rawValue : nil
        return RestPolicy.base(seconds: suggestion ?? lift.restSeconds, origin: lift.restOrigin,
                        preference: UserDefaults.standard.object(forKey: "restMain") as? Int)
    }

    /// Compatibility for untagged saves only.
    static func individualRest(_ seconds: Int) -> Int {
        RestPolicy.base(seconds: seconds, origin: nil,
                        preference: UserDefaults.standard.object(forKey: "restMain") as? Int).seconds
    }

    func makeSuperset(_ a: String, with b: String, rest: Int) {
        clearRestore()
        breakSuperset(a); breakSuperset(b)
        let ia = lifts.firstIndex { $0.id == a } ?? 0, ib = lifts.firstIndex { $0.id == b } ?? 0
        let (first, second) = ia <= ib ? (a, b) : (b, a)
        pairs[first] = second
        pairRest[first] = max(15, rest)
        saveSoon()
    }

    func breakSuperset(_ id: String) {
        guard let p = partner(of: id) else { return }
        let first = p.isFirst ? id : p.other
        pairs[first] = nil
        pairRest[first] = nil
        saveSoon()
    }

    /// The first lift after the current one (and its partner) with sets left.
    private func nextOpenLift() -> Int? {
        var group = [liftIndex]
        if let p = partner(of: lift.id), let i = lifts.firstIndex(where: { $0.id == p.other }) { group.append(i) }
        let after = (group.max() ?? liftIndex) + 1
        let open: (Int) -> Bool = { i in self.hasOpenSets(self.lifts[i].id) }
        if after < lifts.count, let i = (after..<lifts.count).first(where: open) { return i }
        return lifts.indices.first(where: open)
    }

    private func index(of id: String) -> Int? { lifts.firstIndex { $0.id == id } }

    // MARK: Lifecycle

    /// Start: today's workout, whichever it is (`today`). On a program day
    /// that's the program's day; else today's plan.
    func start() {
        if !isActive, TodayWorkout.programChosen {
            let workout = today
            if workout.source == .programDay {
                start(workout)
                return
            }
        }
        startPlan()
    }

    /// Today's plan in the logger, from the weights progression opens it on.
    private func startPlan() {
        if !isActive {
            reset()
            isActive = true
            startedAt = .now
            keepsPlan = false
            if Self.persists, !Motion.uiTesting { NotificationPlanner.resumeAfterStop() }
            RestAlerts.shared.prepare()
            saveSoon()
        }
        showsLogger = true
    }

    /// Empty workout: the logger opens with no lifts and asks for the
    /// first; you add the rest as you go. It's logged (named from what you
    /// trained) when it's finished, and today's plan stays as it was.
    func startEmpty() {
        guard !isActive else { showsLogger = true; return }
        lifts = []
        title = TodayPlan.defaultName
        pairs = [:]
        pairRest = [:]
        reset()
        isActive = true
        startedAt = .now
        fromProgram = false
        keepsPlan = true
        if Self.persists, !Motion.uiTesting { NotificationPlanner.resumeAfterStop() }
        RestAlerts.shared.prepare()
        showsLogger = true
        saveSoon()
    }

    /// Empty workout's "Or start from": before its first set, the empty
    /// workout gives way to the one `open` starts, as if that had been
    /// started instead. Nothing was logged, so nothing is saved for it.
    func replaceEmpty(with open: () -> Void) {
        guard isActive, isEmptyWorkout, setsDone == 0, finishedAt == nil else { return }
        isActive = false
        restEndsAt = nil
        discardSaved()
        usePlan(Self.todaysPlan())
        open()
    }

    /// Start from a routine or a recent workout (the logger's Start from): those
    /// lifts, from last time's weights, without becoming today's plan before
    /// or after. Use as today's plan, on a routine, is what changes the plan.
    func start(lifts planned: [Lift], name: String, comeback: Bool = false) {
        guard !isActive else { showsLogger = true; return }
        guard !planned.isEmpty else { startEmpty(); return }
        title = Motion.uiTesting ? Mock.workoutName : name
        lifts = Self.unique(planned)
        // A routine's lifts carry its slots' ids, so its supersets come
        // back whichever screen started it. Other lifts have none.
        let saved = SavedRoutines.supersets(for: lifts)
        pairs = saved.pairs
        pairRest = saved.rest
        startPlan()
        if comeback {
            for lift in lifts {
                var rows = sets[lift.id] ?? []
                for i in rows.indices {
                    rows[i].weight = lift.today
                    rows[i].reps = lift.reps
                    if lift.unilateral { rows[i].repsRight = lift.reps }
                }
                sets[lift.id] = rows
                prescriptions[lift.id] = LiftPrescription(lift: lift, rows: rows, temporary: true)
                targetNotes[lift.id] = "Comeback targets for today only."
                picks[lift.id] = nil
            }
        }
        fromProgram = false
        keepsPlan = true
        saveSoon()
    }

    /// Repeat the selected visit's original targets, even when a newer
    /// workout exists. Use fresh slot IDs so this separate workout cannot
    /// update the source routine's memory or apply a second increase.
    func start(repeating past: PastWorkout) {
        guard !isActive else { showsLogger = true; return }
        let items = past.templates
        let copies = items.map { item -> Lift in
            var stored = item.lift.saved
            stored.id = UUID().uuidString
            return Lift(saved: stored)
        }
        start(lifts: copies, name: past.name)
        for (item, lift) in zip(items, copies) {
            guard var rows = sets[lift.id] else { continue }
            picks[lift.id] = nil
            guard let request = item.request else {
                prescriptions[lift.id]?.temporary = true
                if Progression.supportsRoutine(lift) {
                    targetNotes[lift.id] = "Previous targets unavailable. Check these starting values or skip."
                }
                continue
            }
            let original = request.targets.map(\.numbers)
            let kit = Progression.kit(for: lift)
            let adjustment = Progression.startIfUnavailable(original, kit: kit)
            let plan = adjustment ?? Progression.Plan(sets: original, reason: "Repeating the original targets. Check each set.", choice: nil)
            Self.apply(plan, to: &rows, lift: lift)
            sets[lift.id] = rows
            if Set(plan.sets).count > 1 { rampedLifts.insert(lift.id) }
            prescriptions[lift.id] = LiftPrescription(lift: lift, rows: rows, temporary: adjustment != nil)
            targetNotes[lift.id] = plan.reason
        }
        saveSoon()
    }

    /// Whether the finished workout reached Apple Health.
    var healthSave: WorkoutSaver.Status = .waiting

    /// Set when this workout hit the week's target: the streak it made.
    var lockedWeek: Int?

    /// Saves the workout: the log, every ticked set, the program day, the
    /// streak and Apple Health. Runs once: a second tap does nothing. With
    /// no set ticked there's nothing to save, so the workout is discarded.
    func finish() {
        guard isActive, finishedAt == nil, releasePartialIfNeeded() else { return }
        guard hasLoggedWork else { discard(); return }
        for lift in lifts where !mayCompare(lift) {
            prescriptions[lift.id]?.temporary = true
        }
        for (i, lift) in lifts.enumerated() {
            prescriptions[lift.id]?.order = i
            let seconds = restAfter(lift.id)
            prescriptions[lift.id]?.prescribedRest = seconds
            var context = prescriptions[lift.id]?.restContext
            context?.earlier = lifts.prefix(i).map { sets[$0.id]?.filter(\.done).count ?? 0 }
            context?.earlierExercises = lifts.prefix(i).map { $0.exerciseID ?? $0.id }
            context?.totalSets = setsDone
            context?.paired = partner(of: lift.id) != nil
            context?.timerSource = restChoice(lift.id).source
            prescriptions[lift.id]?.restContext = context
            if var trial = prescriptions[lift.id]?.plateau {
                trial.close(rows: sets[lift.id] ?? [], valid: !trialInvalid(lift, order: i))
                prescriptions[lift.id]?.plateau = trial
            }
        }
        invalidateUnmatchedRecords()
        // Pin intent too. An interrupted Finish either finds its exact
        // receipt on restore or leaves an explicit retry on the open draft.
        finishPending = true
        // Pin the complete final payload before the first defaults write.
        if Self.persists, !Motion.uiTesting {
            do { try pinSnapshot() }
            catch { draftWriteFailed(); return }
        }
        // HomeDemo.now is now, except in the screenshot walk (-homeNow, UI
        // tests only), whose workouts finish at its staged moment, 32 min
        // after they began as the logger's clock reads, not on the day the
        // walk happens to run.
        let stamp = HomeDemo.now
        if Motion.uiTesting, let began = startedAt, began > stamp {
            startedAt = stamp.addingTimeInterval(-(32 * 60 + 14))
        }
        // The wall clock can move backwards. Leave the pinned draft and
        // program day open. Never turn this into a zero-duration receipt.
        guard acceptsClock(stamp), Motion.uiTesting || !hasTick(after: stamp) else {
            historySaveFailed = true
            return
        }
        resumeClock(at: stamp)
        finishedAt = stamp
        // An ad-hoc workout still has the stand-in name: the log, calendar
        // and share card get one from what was trained instead. A name the
        // user or a program gave is kept. Today's plan keeps the stand-in,
        // so next time's lifts aren't named after these.
        let planName = title
        if !fromProgram, title == TodayPlan.defaultName {
            title = Self.autoName(lifts.filter { started($0.id) }.map(\.name))
        }
        let result = makeSummary(finished: stamp)
        let before = TrainingLog.summary().current
        // Dated by the start, so a workout past midnight counts on the day
        // it began, and the same workout can't be saved twice.
        let began = startedAt ?? stamp
        let attempts = replacements + lifts.compactMap { lift -> LiftAttempt? in
            guard let request = prescriptions[lift.id] else { return nil }
            return LiftAttempt(name: lift.name, request: request, rows: sets[lift.id] ?? [],
                               skipped: skipped.contains(lift.id))
        }
        let finishToken = fromProgram && setsDone > 0 && !pausedForSafety ? Self.finishToken(programDay, programID: programID) : nil
        let workout = WorkoutLog(date: began, volume: result.volume, records: result.records.map(\.lift),
                                   sleep: nil,
                                   topSet: result.records.first.map { "\($0.lift) \($0.set)" },
                                   finished: stamp, name: title, attempts: attempts, note: workoutNote,
                                   sessionID: sessionID, programID: fromProgram ? programID : nil,
                                   programStartID: finishToken,
                                   liveDecisions: liveState.decisions.isEmpty ? nil : liveState.decisions,
                                   stopped: hasStoppedWork ? true : nil,
                                   stepLegRows: lifts.filter {
                                       ["quads", "glutes", "hamstrings"].contains($0.primary.lowercased())
                                   }.flatMap { (sets[$0.id] ?? []).filter(\.done).map(\.id) },
                                   pausedSeconds: pausedTotal > 0 ? pausedTotal : nil,
                                   bodyWeightAtFinish: lifts.contains {
                                       !$0.isTimedHold && [.bodyweight, .weighted, .assisted].contains($0.equipment)
                                   } ? (Loading.bodyweight ?? 0) : nil)
        // Every ticked set, for next time's Last, suggestions and records.
        var logged: [LoggedSet] = []
        for lift in lifts {
            let rows = sets[lift.id] ?? []
            let request = prescriptions[lift.id]
            let qualified = request.map { mayCompare(lift) && $0.qualifies(rows) }
            let comparable = mayCompare(lift)
            let station = comparable ? request?.stationID : nil
            var first = true
            for (i, s) in rows.enumerated() where s.done {
                let index = request?.targets.firstIndex { $0.id == s.id }
                let matched = index.map { request?.targets[$0].numbers.weight == s.weight } ?? false
                logged.append(LoggedSet(lift: lift.name, date: began, position: i, weight: s.weight, reps: s.reps,
                                        repsRight: s.repsRight, rpe: s.rpe, record: s.isRecord, note: s.note,
                                        prescription: first ? request : nil, qualified: qualified,
                                        targetPosition: index, matchedTarget: matched && comparable && request?.temporary == false,
                                        rowID: s.id, enteredLoad: s.enteredLoad, exerciseID: lift.exerciseID,
                                        equipment: lift.kit, hands: lift.hands, unilateral: lift.unilateral,
                                        gymKind: request?.gymKind, occurrence: lift.id, stationID: station,
                                        replacementFor: s.replacementFor, timing: s.timing, origin: s.origin))
                first = false
            }
            // Drop sets go to history under their sets, kept apart from the
            // working sets, so they never set a record or a last time.
            let extras = DropSets.logged(lift: lift.name, date: began, sets: rows, drops: drops[lift.id] ?? [])
            for var extra in extras {
                extra.occurrence = lift.id
                extra.exerciseID = lift.exerciseID
                extra.equipment = lift.kit
                extra.hands = lift.hands
                extra.unilateral = lift.unilateral
                extra.gymKind = request?.gymKind
                extra.stationID = station
                logged.append(extra)
            }
        }
        // Never consume a program day or discard the recovery snapshot on a failed write.
        let recordedCount = setsDone + dropsDone
        if Self.persists, !Motion.uiTesting, logged.count == recordedCount, !logged.isEmpty,
           Set(logged.compactMap(\.rowID)).count == logged.count {
            pendingHistory = PendingHistory(receipt: workout, rows: logged)
            do { try pinSnapshot() }
            catch {
                pendingHistory = nil
                title = planName
                finishedAt = nil
                draftWriteFailed()
                return
            }
        }
        guard logged.count == recordedCount, HistoryCommit.finish(workout, rows: logged) == .saved else {
            title = planName
            finishedAt = nil
            historySaveFailed = true
            saveNow()
            return
        }
        SavedWorkout.release(sessionID)
        pendingHistory = nil
        finishPending = false
        historySaveFailed = false
        clearUndo()
        summary = result
        if fromProgram {
            // A changed program or stale snapshot cannot advance another day.
            if pausedForSafety, let programDay, ProgramRun.saved?.open == programDay,
               let program = TodayWorkout.chosenProgram, program.id == programID {
                ProgramRun.cancelOpen(program)
            } else if !pausedForSafety, setsDone > 0, let program = TodayWorkout.chosenProgram, program.id == programID {
                if program.kind == .waves {
                    if !hasStoppedWork, wavePosition == [ProgramState.wave, ProgramState.week, ProgramState.day] {
                        ProgramState.finishDay(sets: wavesMainSets(), logged: wavesLoggedSets())
                        ProgramState.advance()
                    }
                } else if finishToken != nil, let programDay {
                    let rows = Self.programSets(lifts: lifts, sets: sets, prescriptions: prescriptions, day: programDay)
                    if !ProgramRun.finish(program, done: rows, sessionID: sessionID, matching: programDay) {
                        // The history marker is final. Let launch retry only the
                        // day and keep Done.close from deleting its evidence.
                        programAdvancePending = true
                        pendingRecovery = savedBytes
                        savedBytes = nil
                    }
                }
            }
            fromProgram = false
        } else if !keepsPlan, !shorterToday {
            // Stopping an exercise breaks its superset for today only: the
            // plan keeps the supersets it was saved with.
            let plan = hasStoppedWork ? TodayPlan.load() : nil
            planWriteFailed = !Motion.uiTesting && !TodayPlan.save(name: planName, lifts: lifts, pairs: plan?.pairs ?? pairs,
                                                                   pairRest: plan?.pairRest ?? pairRest)
        }
        keepsPlan = false
        // It's in the log now: nothing left to pick back up.
        discardSaved()
        // Heavy legs today: adjust the current step goal for 36 hours only if opted in.
        StepsStore.shared.updateLegGoal()
        let after = TrainingLog.summary()
        if let b = before, let c = after.current, b.sessions < b.target, c.sessions >= c.target {
            lockedWeek = after.streak
        } else {
            lockedWeek = nil
        }
        if Self.persists, !pausedForSafety {
            // The hour you train, learned from the log, then the nudges at it:
            // the comeback, the reminder, and Monday's recap with this workout in.
            let real = !Motion.uiTesting
            if real { NotificationPlanner.learnUsualHour() }
            Task {
                await NotificationPlanner.scheduleComeback(lastWorkout: .now)
                if real { await NotificationPlanner.refreshRecurring() }
            }
        }
        UserDefaults.standard.set(true, forKey: "firstWorkoutDone")
        if Self.persists { saveToHealth() }
        cancelRest()
        clearRecords()
        RestAlerts.shared.endActivity()
        // The Lock Screen says it's saved for a couple of minutes, then goes.
        if hasStoppedWork { WorkoutLiveActivity.shared.endAll() }
        else { WorkoutLiveActivity.shared.end(final: activityState(finished: true)) }
        // Done's numbers, once, now that the workout is in the log.
        doneSummary = DoneSummary.make(session: self)
        showsLogger = false
        showsDone = true
    }

    // MARK: Edited history (build 28)

    /// Bumped when a finished workout is edited or deleted, so Home and
    /// Progress read the log again.
    var historyRevision = 0

    /// The workout under way, which the edit page never opens.
    var runningSessionID: UUID? { isActive && finishedAt == nil ? sessionID : nil }

    /// After a finished workout was edited or deleted: today's plan and
    /// its suggested weights worked out again from the log, the widgets'
    /// snapshots rewritten, the leg-day step goal and the comeback nudge
    /// moved to the log as it is now.
    func historyChanged() {
        historyRevision += 1
        if !isActive { usePlan(Self.todaysPlan()) }
        WidgetSync.historyEdited(self)
        guard Self.persists, !Motion.uiTesting else { return }
        StepsStore.shared.updateLegGoal()
        let last = TrainingLog.lastVisit()
        Task {
            if let last { await NotificationPlanner.scheduleComeback(lastWorkout: last) }
            await NotificationPlanner.refreshRecurring()
        }
    }

    /// A finished workout just deleted, while its Undo shows: ten seconds
    /// from when its page has closed, at the foot of the page on top
    /// (`WorkoutDeletedToast`).
    private(set) var deletedWorkout: DeletedWorkout?
    /// Takes the toast away when its time is up (`DeletedToastClock`).
    @ObservationIgnored private var deletedTimer: Task<Void, Never>?
    /// A delete undone before Health finished removing its copy.
    @ObservationIgnored private var restoredEarly: UUID?

    struct DeletedWorkout: Identifiable {
        let id = UUID()
        let undo: WorkoutEdit.Undo
        let at = Date.now
        /// Bruut's own copy in Health was deleted with it.
        var healthRemoved = false
        /// Undo was tapped and the log had moved on.
        var failed = false
        /// New words are a new toast, so VoiceOver hears them.
        var toastID: String { id.uuidString + (failed ? "-failed" : "") }
    }

    /// After a delete: the history moves on, Bruut's own copy in Health
    /// goes, and Undo shows for a few seconds.
    func workoutDeleted(_ undo: WorkoutEdit.Undo) {
        let shown = DeletedWorkout(undo: undo)
        deletedWorkout = shown
        // Until its page says it has closed.
        timeDeletedToast(closed: nil)
        historyChanged()
        let removed = undo.removed
        Task {
            if let id = removed.sessionID {
                let status = await WorkoutSaver.replace(id: id, start: nil, end: nil, export: nil)
                if status == .saved {
                    if deletedWorkout?.id == shown.id {
                        deletedWorkout?.healthRemoved = true
                    } else if restoredEarly == shown.id, let end = removed.finished {
                        // Undo came before Health had answered: save it again now.
                        restoredEarly = nil
                        _ = await WorkoutSaver.saveAgain(id: id, start: removed.date, end: end,
                                                         export: WorkoutEdit.export(at: removed.date))
                    }
                }
            }
        }
    }

    /// The deleted workout's page is off screen: the toast's time starts.
    func deletedPageClosed() {
        guard deletedWorkout?.failed == false else { return }
        timeDeletedToast(closed: .now)
    }

    private func timeDeletedToast(closed: Date?) {
        guard let shown = deletedWorkout else { return }
        // UI tests: long enough for a slow simulator to check the pages first.
        hideDeletedToast(shown.id, at: DeletedToastClock.ends(deleted: shown.at, closed: closed,
                                                              stays: Motion.uiTesting ? 20 : DeletedToastClock.stays))
    }

    private func hideDeletedToast(_ id: UUID, at end: Date) {
        deletedTimer?.cancel()
        deletedTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled, let self, self.deletedWorkout?.id == id else { return }
            self.deletedWorkout = nil
        }
    }

    /// Undo on the toast: the workout and its rows back as they were, and
    /// its copy in Health saved again if it was deleted. When the log has
    /// changed since, nothing is written and the toast says so.
    func undoDelete() {
        guard let shown = deletedWorkout, !shown.failed else { return }
        guard WorkoutEdit.undo(shown.undo) else {
            deletedWorkout?.failed = true
            hideDeletedToast(shown.id, at: .now.addingTimeInterval(DeletedToastClock.failedStays))
            return
        }
        deletedTimer?.cancel()
        deletedWorkout = nil
        historyChanged()
        let log = shown.undo.removed
        guard shown.healthRemoved else {
            // Health may still be removing it: the delete's task saves it again.
            restoredEarly = shown.id
            return
        }
        guard let id = log.sessionID, let end = log.finished else { return }
        let export = WorkoutEdit.export(at: log.date)
        Task { _ = await WorkoutSaver.saveAgain(id: id, start: log.date, end: end, export: export) }
    }

    func saveToHealth() {
        guard ExternalAccess.featuresOn, Motion.uiTesting || HealthAccess.shared.workoutsAsked else {
            healthSave = .localOnly
            return
        }
        healthSave = .waiting
        let start = startedAt ?? .now, end = finishedAt ?? .now
        let export = healthExport
        let id = sessionID
        Task {
            let status = await WorkoutSaver.save(id: id, start: start, end: end, export: export)
            guard sessionID == id, finishedAt == end else { return }
            healthSave = ExternalAccess.featuresOn ? status : .localOnly
        }
    }

    /// What goes to Apple Health with the workout: working sets, drop sets
    /// on their own, volume and records.
    var healthExport: WorkoutHealthExport {
        let all: [SetEntry] = lifts.flatMap { sets[$0.id] ?? [] }
        let allDrops: [DropEntry] = lifts.flatMap { drops[$0.id] ?? [] }
        return WorkoutHealthExport.make(sets: all, drops: allDrops, volume: volume)
    }

    /// The workout as plain text, for when it couldn't be saved anywhere else.
    var summaryText: String {
        var out = ["\(title), \((finishedAt ?? .now).formatted(date: .abbreviated, time: .shortened))"]
        for lift in lifts {
            let done = (sets[lift.id] ?? []).filter(\.done)
            guard !done.isEmpty else { continue }
            let mine = drops[lift.id] ?? []
            let parts: [String] = done.map { s in
                let after = DropSets.children(of: s.id, in: mine).filter(\.done).map { "↳ \(Units.number($0.weight))×\($0.reps)" }
                return (["\(Units.number(s.weight))×\(s.reps)"] + after).joined(separator: " ")
            }
            out.append("\(lift.name): " + parts.joined(separator: ", "))
        }
        if let note = workoutNote { out.append("Note: \(note)") }
        return out.joined(separator: "\n")
    }

    /// Leaves the Done screen (or Erase all data): today's plan is ready
    /// for the next Start, with the weights from the workout just logged.
    func close() {
        isActive = false
        showsDone = false
        showsLogger = false
        discardSaved()
        usePlan(Self.todaysPlan())
    }

    /// Ends the workout without keeping any of it: nothing is logged, the
    /// streak and the program day don't move, nothing goes to Apple Health,
    /// and the saved copy, the rest timer and the Live Activity go.
    func discard() {
        guard isActive, finishedAt == nil, releasePartialIfNeeded() else { return }
        // Not active first, so nothing below saves the workout again.
        isActive = false
        if fromProgram, let programID, TodayWorkout.chosenProgram?.id == programID,
           let programDay, ProgramRun.saved?.open == programDay {
            ProgramRun.cancelOpen(TodayWorkout.chosenProgram)
        }
        restTask?.cancel()
        tickTask?.cancel()
        goTask?.cancel()
        undoTask?.cancel()
        restEndsAt = nil
        restOver = false
        clearRecords()
        discardSaved()
        RestAlerts.shared.endActivity()
        WorkoutLiveActivity.shared.end(final: nil)
        fromProgram = false
        showsLogger = false
        showsDone = false
        Feel.skip()
        usePlan(Self.todaysPlan())
    }

    // MARK: Finish choices

    /// Sets not yet ticked across the whole workout.
    /// A skipped lift has none left.
    var setsOpen: Int {
        lifts.reduce(0) { total, lift in
            skipped.contains(lift.id) ? total : total + (sets[lift.id] ?? []).filter { !$0.done }.count
        }
    }

    /// Lifts with at least one set ticked.
    var liftsTouched: Int {
        lifts.filter { (sets[$0.id] ?? []).contains(where: \.done) || (drops[$0.id] ?? []).contains(where: \.done) }.count
    }

    var hasLoggedWork: Bool { setsDone > 0 || dropsDone > 0 }

    var hasDraftSetNotes: Bool {
        sets.values.joined().contains { !$0.done && $0.note != nil } ||
            drops.values.joined().contains { !$0.done && $0.note != nil }
    }

    var draftNoteWarning: String? {
        hasDraftSetNotes ? "Notes on unticked sets are draft only. Ending this workout deletes those notes." : nil
    }

    // Skipped rows and drop sets can have notes even when setsOpen is zero.
    var openDrops: Int { drops.values.joined().count { !$0.done } }
    var finishNeedsConfirm: Bool { setsDone == 0 || setsOpen > 0 || hasDraftSetNotes || openDrops > 0 }

    /// The finish question, said for what's been logged.
    var finishTitle: String {
        if !hasLoggedWork { return "Nothing logged" }
        if setsDone == 0 { return "Save drop sets only?" }
        if openDrops > 0 { return "Finish with unlogged drop sets?" }
        if setsOpen > 0 { return "Finish with \(setsOpen) \(setsOpen == 1 ? "set" : "sets") left?" }
        return "Finish workout?"
    }

    var finishMessage: String {
        guard let draftNoteWarning else { return finishDetails }
        return draftNoteWarning + " " + finishDetails
    }

    private var finishDetails: String {
        if !hasLoggedWork { return "No sets are ticked, so there's nothing to save. Discard ends this workout without counting it." }
        if setsDone == 0 { return "Saves the ticked drop sets and counts this workout. No program day will advance." }
        let sets = "\(setsDone) \(setsDone == 1 ? "set" : "sets")"
        return "Saves \(sets) from \(liftsTouched) of \(lifts.count) \(lifts.count == 1 ? "lift" : "lifts"). Unticked sets stay in the plan history and do not count as completed. Discard deletes the whole workout."
    }

    // MARK: Summary

    /// The finished workout's numbers, worked out once.
    private func makeSummary(finished: Date) -> WorkoutSummary {
        var lines: [WorkoutSummary.LiftLine] = []
        var records: [WorkoutSummary.Record] = []
        var muscles: [String] = []
        for lift in lifts {
            let list = sets[lift.id] ?? []
            let done = list.filter(\.done)
            guard let top = Self.topSet(done, lift: lift) else {
                let dropCount = (drops[lift.id] ?? []).filter(\.done).count
                lines.append(WorkoutSummary.LiftLine(lift: lift.name, sets: 0, planned: prescriptions[lift.id]?.accepted?.count ?? prescriptions[lift.id]?.targets.count ?? list.count, top: nil,
                                                     detail: dropCount > 0 ? "\(dropCount) \(dropCount == 1 ? "drop set" : "drop sets") only" : "Skipped", record: false, up: false))
                continue
            }
            let muscle = lift.primary.lowercased()
            if !muscle.isEmpty, !muscles.contains(muscle) { muscles.append(muscle) }
            let line = Self.setLine(top, lift: lift)
            let count = Self.countText(sets: done.count, drops: (drops[lift.id] ?? []).filter(\.done).count)
            // A record only against the best from before today, which
            // outside UI tests is only ever this phone's own history.
            if let best = Self.topSet(done.filter(\.isRecord), lift: lift) {
                let beat = RecordWording.describe(set: best, lift: lift, over: LiftHistory.seed(lift))
                records.append(WorkoutSummary.Record(lift: lift.name, set: Self.setLine(best, lift: lift), detail: beat.line))
                lines.append(WorkoutSummary.LiftLine(lift: lift.name, sets: done.count, planned: prescriptions[lift.id]?.accepted?.count ?? prescriptions[lift.id]?.targets.count ?? list.count, top: line,
                                                     detail: "\(count) · \(beat.line)", record: true, up: true))
            } else {
                let against = Self.againstLastTime(top, lift: lift)
                lines.append(WorkoutSummary.LiftLine(lift: lift.name, sets: done.count, planned: prescriptions[lift.id]?.targets.count ?? list.count, top: line,
                                                     detail: "\(count) · \(line) · \(against.text)", record: false, up: against.up))
            }
        }
        var musclesText = muscles.joined(separator: ", ")
        if let first = musclesText.first { musclesText = first.uppercased() + String(musclesText.dropFirst()) }
        return WorkoutSummary(name: title, finished: finished, duration: elapsed(at: finished), sets: setsDone, volume: volume,
                              liftsDone: liftsTouched, liftsPlanned: lifts.count, records: records, lines: lines,
                              muscles: musclesText)
    }

    /// A finished workout's name from the lifts trained, in order: "Bench
    /// Press", "Bench Press & Back Squat", "Bench Press + 2 more". With
    /// none, the stand-in name.
    static func autoName(_ trained: [String]) -> String {
        switch trained.count {
        case 0: return TodayPlan.defaultName
        case 1: return trained[0]
        case 2: return "\(trained[0]) & \(trained[1])"
        default: return "\(trained[0]) + \(trained.count - 1) more"
        }
    }

    /// "4 sets", "4 sets + 1 drop", "1 set + 2 drops".
    static func countText(sets: Int, drops: Int) -> String {
        let base = "\(sets) \(sets == 1 ? "set" : "sets")"
        guard drops > 0 else { return base }
        return "\(base) + \(drops) \(drops == 1 ? "drop" : "drops")"
    }

    /// A set the way the app writes it: 230 × 6, 12 reps, +25 × 6, 40 assist × 8.
    static func setLine(_ s: SetEntry, lift: Lift, unit: WeightUnit = Units.current) -> String {
        if lift.isTimedHold { return "\(s.reps) sec" }
        let reps = lift.unilateral ? "\(s.reps)/\(s.repsRight ?? s.reps)" : "\(s.reps)"
        let w = Units.number(s.weight, unit)
        switch lift.equipment {
        case .bodyweight: return "\(reps) reps"
        case .weighted: return "+\(w) × \(reps)"
        case .assisted: return "\(w) assist × \(reps)"
        default: return "\(w) × \(reps)"
        }
    }

    /// The set that best shows the lift: most reps for bodyweight, least
    /// help for assisted, else the heaviest (then the most reps).
    static func topSet(_ list: [SetEntry], lift: Lift) -> SetEntry? {
        CompletionReport.topSet(list, lift: lift)
    }

    /// The top set said against the top set of the lift's last session.
    /// Outside UI tests that history is only what this phone logged.
    private static func againstLastTime(_ s: SetEntry, lift: Lift) -> (text: String, up: Bool) {
        guard let last = lift.history.first, !last.sets.isEmpty else { return ("first time: your baseline", false) }
        let parsed: [(weight: Int, reps: Int)] = last.sets.enumerated().map { index, text in
            let parts = text.split(separator: "×")
            let w = Int(parts.first ?? "") ?? 0
            let r = last.comparisonReps?[safe: index] ?? Int(parts.last ?? "") ?? 0
            return (weight: w, reps: r)
        }
        let reps = lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps
        switch lift.equipment {
        case .bodyweight:
            let was = parsed.map(\.reps).max() ?? 0
            if lift.isTimedHold {
                if reps > was { return ("up \(reps - was) sec on last time", true) }
                return reps == was ? ("same as last time", false) : ("last time \(was) sec", false)
            }
            if reps > was { return ("up \(reps - was) \(reps - was == 1 ? "rep" : "reps") on last time", true) }
            if reps == was { return ("same as last time", false) }
            return ("last time \(was) reps", false)
        case .assisted:
            guard let was = parsed.min(by: { a, b in a.weight != b.weight ? a.weight < b.weight : a.reps > b.reps }) else { return ("", false) }
            if s.weight < was.weight { return ("\(Units.gap(was.weight, s.weight)) \(Units.current.symbol) less help than last time", true) }
            if s.weight == was.weight, reps > was.reps { return ("up \(reps - was.reps) \(reps - was.reps == 1 ? "rep" : "reps") on last time", true) }
            if s.weight == was.weight, reps == was.reps { return ("same as last time", false) }
            return ("last time \(Units.number(was.weight)) assist × \(was.reps)", false)
        default:
            guard let was = parsed.max(by: { a, b in a.weight != b.weight ? a.weight < b.weight : a.reps < b.reps }) else { return ("", false) }
            if s.weight > was.weight { return ("up \(Units.gap(s.weight, was.weight)) \(Units.current.symbol) on last time", true) }
            if s.weight == was.weight, reps > was.reps { return ("up \(reps - was.reps) \(reps - was.reps == 1 ? "rep" : "reps") on last time", true) }
            if s.weight == was.weight, reps == was.reps { return ("same as last time", false) }
            return ("last time \(Units.number(was.weight)) × \(was.reps)", false)
        }
    }

    // MARK: Saved in progress

    private var saveTask: Task<Void, Never>?

    /// Saves the workout in progress a moment from now, so a run of key taps
    /// writes once. Leaving the app saves straight away with saveNow().
    func saveSoon() {
        guard Self.persists, isActive, finishedAt == nil, !Motion.uiTesting else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Writes the workout in progress now: the app is going to the
    /// background or the app switcher, where iOS may end it.
    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard Self.persists, isActive, finishedAt == nil, !Motion.uiTesting else { return }
        do { try pinSnapshot() }
        catch { draftWriteFailed(); return }
        // Whatever was saved is what the Lock Screen shows.
        publishActivity()
    }

    /// Explicit exit for a conflicting history revision. No row or receipt
    /// is replaced, no program day is consumed and no workout is published.
    func archiveConflictedDraft() {
        guard isActive, finishedAt == nil, recoveryConflict, Self.persists, !Motion.uiTesting else { return }
        saveTask?.cancel()
        // Do not rewrite a rival's bytes, including a snapshot that lost its
        // optional ownership proof. Keep older fields exactly as recovered.
        guard let began = startedAt, let prior = savedBytes else { draftWriteFailed(); return }
        guard let file = SavedWorkout.owned(prior),
              file.sessionID == sessionID, file.startedAt == began else {
            SavedWorkout.preserveDisplaced(prior, session: sessionID, start: began)
            draftWriteFailed()
            return
        }
        if let pin = pendingHistory {
            guard file.pendingHistory?.receipt == pin.receipt,
                  file.pendingHistory?.rows == pin.rows else { draftWriteFailed(); return }
            do { try pinSnapshot() } catch { draftWriteFailed(); return }
        }
        guard let savedBytes, SavedWorkout.archiveConflict(savedBytes, session: sessionID, start: began)
        else { draftWriteFailed(); return }
        SavedWorkout.clearStop(sessionID: sessionID)
        self.savedBytes = nil
        fromProgram = false
        isActive = false
        restTask?.cancel()
        tickTask?.cancel()
        goTask?.cancel()
        clearUndo()
        clearRestore()
        cancelCelebrations()
        WorkoutControl.invalidate()
        RestAlerts.shared.endActivity()
        WorkoutLiveActivity.shared.stop()
        showsLogger = false
        showsDone = false
        historySaveFailed = false
        recoveryConflict = false
        pendingHistory = nil
        finishPending = false
        usePlan(Self.todaysPlan())
    }

    private func releasePartialIfNeeded() -> Bool {
        guard let pendingHistory else {
            if recoveryConflict { historySaveFailed = true }
            return !recoveryConflict
        }
        guard let began = startedAt, let savedBytes,
              !SavedWorkout.archived.ids.contains(sessionID), !SavedWorkout.archived.dates.contains(began),
              let file = SavedWorkout.owned(savedBytes),
              file.sessionID == sessionID,
              let pinned = file.pendingHistory, pinned.receipt == pendingHistory.receipt,
              pinned.rows == pendingHistory.rows,
              HistoryCommit.withdrawPartial(pinned, session: sessionID, start: began) else {
            recoveryConflict = true
            historySaveFailed = true
            SavedWorkout.holdDraft(snapshot)
            cancelStopCues()
            return false
        }
        SavedWorkout.release(sessionID)
        self.pendingHistory = nil
        recoveryConflict = false
        return true
    }

    private func pinSnapshot() throws {
        if recoveryConflict && pendingHistory == nil { throw CocoaError(.fileWriteFileExists) }
        var pending: Data?
        if savedBytes == nil, let pendingRecovery {
            pending = try SavedWorkout.pendingIfPresent(pendingRecovery)
        }
        savedBytes = try SavedWorkout.save(snapshot, replacing: savedBytes ?? pending,
                                           preservingPrior: pending != nil)
        pendingRecovery = nil
        if draftSaveFailed {
            draftSaveFailed = false
            if !finishPending { historySaveFailed = false }
        }
    }

    private func draftWriteFailed() {
        draftSaveFailed = true
        historySaveFailed = true
        // Revoke the previous snapshot and controls immediately. Other
        // callbacks cannot republish until the current draft is confirmed.
        WorkoutControl.invalidate()
        WorkoutLiveActivity.shared.stop()
    }

    private func discardSaved() {
        saveTask?.cancel()
        saveTask = nil
        SavedWorkout.delete(replacing: savedBytes)
        if Self.persists, !Motion.uiTesting { SavedWorkout.clearStop(sessionID: sessionID) }
        savedBytes = nil
    }

    private var snapshot: WorkoutSnapshot {
        WorkoutSnapshot(lifts: lifts.map { $0.saved }, sets: sets, liftIndex: liftIndex, activeSet: activeSet,
                        startedAt: startedAt, liftStarts: liftStarts, pausedAt: pausedAt, pausedTotal: pausedTotal,
                        restEndsAt: restEndsAt, restTotal: restTotal, restLabel: pendingLabel, restPending: restPending,
                        newRecords: newRecords, bests: bests, picks: picks.mapValues { $0.rawValue },
                        warmupsDone: warmupsDone, warmupsHidden: warmupsHidden, pairs: pairs, pairRest: pairRest,
                        fromProgram: fromProgram, title: title, targetNotes: targetNotes,
                        programLifts: programLifts, rampedLifts: rampedLifts,
                        pendingRecords: recordsWaiting.map(\.setID), warmupSets: warmupSets,
                        keepsPlan: keepsPlan, drops: drops, skipped: skipped, workoutNote: workoutNote,
                        prescriptions: prescriptions, replacements: replacements, programID: programID,
                        programDay: programDay, wavePosition: wavePosition, sessionID: sessionID, liveState: liveState,
                        heldRows: heldRows.isEmpty ? nil : heldRows,
                        restSource: restFor.flatMap { sets[$0.lift]?[safe: $0.set]?.id },
                        finishPending: finishPending ? true : nil, pendingHistory: pendingHistory)
    }

    // Bind the transition at Finish. Switching the program back after a crash
    // cannot make a previously ineligible day eligible during recovery.
    private static func finishToken(_ day: OpenDay?, programID: String?) -> UUID? {
        guard let day, let token = day.startID, let program = TodayWorkout.chosenProgram,
              program.kind != .waves, program.id == programID else { return nil }
        // If the active bytes disappeared after Start, keep the exact
        // intended token. Both writers still require the full original day.
        guard let run = ProgramRun.saved else { return token }
        guard run.program == program.id, run.open == day,
              run.done == day.session, (0..<Int.max).contains(run.done) else { return nil }
        return token
    }

    // Only after alreadySaved verified the complete payload. A crash between
    // the history marker and a non-Waves day commit leaves a unique Start open.
    // Never replay Health, notifications, or a Waves cursor without such a token.
    private func reconcileProgram(_ s: WorkoutSnapshot, bytes: Data) -> Bool {
        guard s.fromProgram, let session = s.sessionID, let start = s.startedAt,
              let day = s.programDay, let token = day.startID,
              let prescriptions = s.prescriptions,
              s.sets.values.contains(where: { $0.contains(where: \.done) }),
              let programID = s.programID,
              let receipt = TrainingLog.logs.first(where: {
                  $0.date == start && $0.sessionID == session && $0.programID == programID && $0.programStartID == token
              }) else { return true }
        // A token-bearing receipt always has a Finish. Check before the
        // current token, which a subsequent interrupted Start can replace.
        guard receipt.finished != nil, TrainingLog.occurred(receipt, by: .now) else {
            pendingRecovery = bytes
            return false
        }
        // A switch or a new Start can replace the token before its first
        // draft save. Retain the old proof without awarding a different day.
        pendingRecovery = bytes
        guard let program = TodayWorkout.chosenProgram, program.kind != .waves,
              program.id == programID else { return SavedWorkout.archivePending(bytes) }
        guard let current = ProgramRun.saved else { return false }
        if current.program == program.id, current.done > day.session { return true }
        guard current.program == program.id, current.done == day.session,
              current.open == day, (0..<Int.max).contains(current.done) else {
            return SavedWorkout.archivePending(bytes)
        }
        guard TrainingMode.canTrain else { return false }
        let done = Self.programSets(lifts: s.lifts.map { Lift(saved: $0) }, sets: s.sets, prescriptions: prescriptions, day: day)
        guard ProgramRun.finish(program, done: done, sessionID: session, matching: day), let after = ProgramRun.saved else { return false }
        return after.program == program.id && after.open == nil && after.done == current.done + 1
    }

    /// Launch: picks up a workout iOS ended while it was under way, sets,
    /// clock, rest and all, on the Live Activity it already had.
    private func restoreSaved() {
        guard !Motion.uiTesting else { return }
        // An empty workout (no lift added yet) is still a workout to pick up.
        guard UserDefaults.standard.bool(forKey: "onboarded"), let file = SavedWorkout.load(),
              !file.snapshot.lifts.isEmpty || file.snapshot.startedAt != nil else {
            // Nothing to pick up, so a rest timer an earlier launch left on
            // the Lock Screen has no workout behind it.
            RestAlerts.shared.reattach(workoutStart: nil)
            return
        }
        let s = file.snapshot
        let recoveredAttempts = s.prescriptions.map { requests in
            (s.replacements ?? []) + s.lifts.compactMap { lift -> LiftAttempt? in
                guard let request = requests[lift.id] else { return nil }
                return LiftAttempt(name: lift.name, request: request, rows: s.sets[lift.id] ?? [],
                                   skipped: s.skipped?.contains(lift.id) == true)
            }
        }
        let pinnedStop = s.sessionID.map { SavedWorkout.restoreStop(sessionID: $0, state: s.liveState ?? .init()) }
        let sameStop = pinnedStop == nil || pinnedStop == (s.liveState ?? .init())
        // A disputed receipt can predate Stop, even when the latest Stop
        // itself was saved correctly. Never reconcile it from matching totals.
        let matching = TrainingLog.storedLogs.filter { log in
            log.date == s.startedAt || (s.sessionID != nil && log.sessionID == s.sessionID)
        }
        let stopped = pinnedStop?.pausedForSafety == true || pinnedStop?.stopped.isEmpty == false
        let contested = s.sessionID.map { SavedWorkout.archived.ids.contains($0) } == true ||
            s.startedAt.map { SavedWorkout.archived.dates.contains($0) } == true
        let compatibleStop = !stopped || (matching.count == 1 && matching.first?.stopped == true)
        if !contested, sameStop, compatibleStop, let began = s.startedAt, HistoryCommit.alreadySaved(start: began, sets: s.sets,
                                                               drops: s.drops ?? [:], note: s.workoutNote,
                                                               attempts: recoveredAttempts, sessionID: s.sessionID, pending: s.pendingHistory) {
            if let id = s.sessionID { SavedWorkout.release(id) }
            if reconcileProgram(s, bytes: file.bytes) {
                SavedWorkout.delete(replacing: file.bytes)
                if let id = s.sessionID { SavedWorkout.clearStop(sessionID: id) }
                pendingRecovery = nil
            }
            RestAlerts.shared.reattach(workoutStart: nil)
            return
        }
        savedBytes = file.bytes
        sessionID = s.sessionID ?? UUID()
        activityRecord = nil
        draftSaveFailed = false
        finishPending = s.finishPending == true
        pendingHistory = s.pendingHistory
        // An older writer may have dropped the optional pin. Neither a retry
        // nor Discard may destroy or adopt orphaned rows on that evidence.
        let orphan = s.pendingHistory == nil && s.startedAt.map { date in
            LiftHistory.hasStoredRows(at: date)
        } == true
        recoveryConflict = contested || !matching.isEmpty || orphan
        if s.pendingHistory != nil || recoveryConflict { SavedWorkout.holdDraft(s) }
        historySaveFailed = finishPending || recoveryConflict
        heldRows = s.heldRows ?? [:]
        liveState = SavedWorkout.restoreStop(sessionID: sessionID, state: s.liveState ?? .init())
        previousLog = nil
        activeDecisionID = nil
        lifts = s.lifts.map { Lift(saved: $0) }
        sets = s.sets
        prescriptions = s.prescriptions ?? [:]
        replacements = s.replacements ?? []
        programID = s.programID
        programDay = s.programDay
        wavePosition = s.wavePosition
        // Records already earned stay gold in their rows but never drop again.
        clearRecords()
        celebrated = Set(s.sets.values.flatMap { $0 }.filter(\.isRecord).map(\.id))
        // Records logged (say from the Lock Screen) but never seen before iOS
        // ended the app still get their drop when the logger is next up.
        let pending = Set(hasStoppedWork ? [] : (s.pendingRecords ?? []))
        for lift in lifts where mayCompare(lift) {
            let list = sets[lift.id] ?? []
            for (n, set) in list.enumerated() where pending.contains(set.id) && set.done && set.isRecord {
                guard uniqueRecordSource(set.id, occurrence: lift.id) else { continue }
                recordQueue.append(RecordMoment(lift: lift, set: set, best: Self.bestBefore(n, in: list, lift: lift),
                                                number: n, ofSets: list.count))
            }
        }
        liftIndex = max(0, min(s.liftIndex, lifts.count - 1))
        activeSet = min(max(0, s.activeSet), max(0, currentSets.count - 1))
        field = firstField
        buffer = ""
        let start = s.startedAt ?? .now
        startedAt = start
        liftStarts = s.liftStarts
        pausedAt = s.pausedAt
        pausedTotal = s.pausedTotal
        restTotal = s.restTotal
        pendingLabel = s.restLabel
        newRecords = s.newRecords
        bests = s.bests
        picks = s.picks.compactMapValues { Progression.Choice(rawValue: $0) }
        targetNotes = s.targetNotes ?? [:]
        invalidateUnmatchedRecords()
        programLifts = s.programLifts ?? []
        rampedLifts = s.rampedLifts ?? []
        warmupsDone = s.warmupsDone
        warmupSets = s.warmupSets ?? [:]
        drops = s.drops ?? [:]
        skipped = s.skipped ?? []
        restPending = s.restPending && lifts.contains { hasOpenSets($0.id) }
        workoutNote = s.workoutNote
        warmupsHidden = s.warmupsHidden
        pairs = s.pairs
        pairRest = s.pairRest
        fromProgram = s.fromProgram
        keepsPlan = s.keepsPlan ?? false
        if let saved = s.title, !Motion.uiTesting { title = saved }
        isActive = true
        if hasStoppedWork || recoveryConflict {
            if hasStoppedWork { applyStops() }
            cancelStopCues()
            return
        }
        RestAlerts.shared.reattach(workoutStart: start)
        if let row = s.restSource {
            for item in lifts {
                if let n = sets[item.id]?.firstIndex(where: { $0.id == row && $0.done }) {
                    restFor = (item.id, n)
                    break
                }
            }
        }
        if let end = s.restEndsAt, end > .now, end.timeIntervalSince(Date.now) <= Double(s.restTotal) + 1 {
            restEndsAt = end
            scheduleRestEnd(label: s.restLabel)
        } else if s.restEndsAt != nil {
            // Rest ran out while the app was gone: the Lock Screen goes back to the clock.
            cancelRest()
        }
        publishActivity()
    }

    // MARK: Lifts

    func select(_ index: Int) {
        guard !pausedForSafety else { return }
        let next = max(0, min(lifts.count - 1, index))
        if next != liftIndex {
            activeDecisionID = nil
            Feel.selection()
        }
        liftIndex = next
        // Picking a skipped lift brings it back.
        if let id = lifts[safe: next]?.id, canLog(id) { skipped.remove(id) }
        activeSet = currentSets.firstIndex { !$0.done } ?? max(0, currentSets.count - 1)
        field = firstField
        buffer = ""
        carry = nil
        warmupFocus = nil
        dropFocus = nil
        saveSoon()
    }

    /// A row of another lift was used on the logger's page: that lift
    /// becomes the one the dock and pad act on, quietly (no haptic), on its
    /// first open set. The caller then focuses or logs the row itself.
    func makeCurrent(_ index: Int) {
        guard lifts.indices.contains(index), index != liftIndex, canLog(lifts[index].id) else { return }
        activeDecisionID = nil
        liftIndex = index
        skipped.remove(lift.id)
        activeSet = currentSets.firstIndex { !$0.done } ?? max(0, currentSets.count - 1)
        field = firstField
        buffer = ""
        carry = nil
        warmupFocus = nil
        dropFocus = nil
        saveSoon()
    }

    // MARK: Live Activity

    /// The set the dock's button (and the Lock Screen's) logs: the one
    /// you're on, or else the lift's first one not ticked. None on a
    /// skipped lift.
    var openSet: Int? {
        guard canLog(lift.id), !skipped.contains(lift.id) else { return nil }
        if let set = currentSets[safe: activeSet], !set.done { return activeSet }
        return currentSets.firstIndex { !$0.done }
    }

    /// A button on the Lock Screen or in the Dynamic Island. LOG SET logs
    /// the set shown exactly as the logger's button does: the same
    /// double-tap lockout, records, rest and auto-advance. The workout is
    /// written to disk at once (the app may be suspended again straight
    /// after) and the activity shows the result.
    func performLive(_ action: WorkoutControl.Action) {
        guard isActive, finishedAt == nil, !hasStoppedWork else { return }
        switch action {
        case .log:
            if logLocked, let at = lockedAt, Date.now.timeIntervalSince(at) >= 0.7 {
                logLocked = false
                justLogged = nil
            }
            // The lift you're on is all in but another isn't: go on to it.
            if openSet == nil, let next = nextOpenLift() { makeCurrent(next) }
            if !logLocked, let n = openSet {
                _ = log(n)
            }
        case .lessRest:
            if restEndsAt != nil { adjustRest(-15) }
        case .moreRest:
            if restEndsAt != nil { adjustRest(15) }
        case .skipRest:
            if restEndsAt != nil { skipRest() }
        case .keepGoing:
            break
        case .finish:
            // Only with every set ticked: anything else asks first, in the app.
            if !finishNeedsConfirm {
                finish()
                return
            }
        }
        saveNow()
        publishActivity(renew: action == .keepGoing)
    }

    private func liveRequest(start: Date) -> WorkoutControl.Request {
        let rowID = openSet.flatMap { currentSets[safe: $0]?.id }
        return .init(sessionID: sessionID, startedAt: start, liftID: lift.id,
                     rowID: rowID, state: activityState(finished: false))
    }

    /// Sends what the Live Activity should show now. Starts it the first
    /// time (with the app in front), and sends nothing when nothing changed.
    /// `renew` sends it even so, for a fresh stale date (Keep going).
    func publishActivity(renew: Bool = false) {
        guard isActive, finishedAt == nil, !draftSaveFailed, !recoveryConflict, !hasStoppedWork, !Motion.uiTesting, let start = startedAt else { return }
        noteActivityLog()
        let request = liveRequest(start: start)
        if renew { WorkoutControl.invalidate() }
        var state = request.state
        state.controlToken = WorkoutControl.issue(request)
        state.controlExpiry = WorkoutControl.expiry
        WorkoutLiveActivity.shared.publish(state, workoutName: title, workoutStart: start,
                                           renew: renew, codes: trackedLifts.map { WidgetText.code($0.name) })
    }

    /// Sets ticked at the last publish, and when that count last changed:
    /// the Live Activity's "No set logged for 45 min". Unknown (nil) until
    /// a change is seen after a launch, rather than guessed.
    @ObservationIgnored private var activityLogged: (done: Int, at: Date?)?

    private func noteActivityLog(now: Date = .now) {
        let done = setsDone
        if let seen = activityLogged {
            // More ticked: just now. Fewer: unticked, or a new workout at 0.
            if seen.done != done { activityLogged = (done, done > seen.done ? now : (done == 0 ? nil : seen.at)) }
        } else {
            activityLogged = (done, nil)
        }
    }

    private func uniqueRecordSource(_ rowID: UUID, occurrence: String) -> Bool {
        lifts.lazy.filter { $0.id == occurrence }.prefix(2).count == 1 &&
            sets.values.joined().lazy.filter { $0.id == rowID }.prefix(2).count == 1 &&
            !drops.values.joined().contains { $0.id == rowID }
    }

    private var verifiedActivityRecord: (line: String, owner: String)? {
        guard let source = activityRecord, sessionID == source.session,
              uniqueRecordSource(source.rowID, occurrence: source.occurrence),
              let owner = lifts.first(where: { $0.id == source.occurrence }),
              owner.exerciseID == source.exercise, owner.name == source.name, owner.kit == source.kit,
              let row = sets[owner.id]?.first(where: { $0.id == source.rowID }),
              row.done, row.isRecord, row.weight == source.weight,
              row.reps == source.reps, row.repsRight == source.right,
              row.enteredLoad == source.entered else { return nil }
        return (Self.setLine(row, lift: owner), owner.name)
    }

    #if DEBUG
    var debugActivityState: WorkoutActivityAttributes.ContentState {
        activityState(finished: false)
    }
    #endif

    private var trackedLifts: [Lift] {
        lifts.filter { item in
            let rows = sets[item.id] ?? []
            return skipped.contains(item.id) ? rows.contains(where: \.done) : !rows.isEmpty
        }
    }

    private func activityState(finished: Bool, now: Date = .now) -> WorkoutActivityAttributes.ContentState {
        let duration = finished ? summary.map { Int($0.duration.rounded()) } : nil
        let records = finished ? (summary?.records.count ?? newRecords.count) : newRecords.count
        // A record is a fact about the row just logged. Do not frame an
        // edited entry for the next row as part of that achievement.
        let pending = openSet.flatMap { currentSets[safe: $0] }
        let hideRecord = pending?.edited == true || pending?.origin == .carried ||
            pendingLoadCheck != nil || liveDecision != nil || hasStoppedWork
        let cue = hideRecord ? nil : verifiedActivityRecord
        // Working sets only: warm-ups are kept apart and never on the track.
        let visible = trackedLifts
        let groups = visible.map { item -> [(done: Bool, record: Bool)] in
            let rows = sets[item.id] ?? []
            let kept = skipped.contains(item.id) ? rows.filter(\.done) : rows
            return kept.map { (done: $0.done, record: $0.isRecord) }
        }
        let current = visible.firstIndex { $0.id == lift.id }.flatMap { index in
            openSet.map { (lift: index, set: $0) }
        }
        let track = WorkoutTrack.encode(groups, current: current)
        var state = Self.activityState(lift: lift, sets: currentSets, activeSet: activeSet, restEndsAt: restEndsAt,
                                  restTotal: restTotal, record: cue?.line, done: setsDone, total: setsTotal,
                                  finished: finished, now: now, recordLift: cue?.owner, volume: volume,
                                  records: records, duration: duration, lastLogged: activityLogged?.at,
                                  track: track, bar: LiftBars.bar(for: lift).weight, plates: Loading.plates)
        if !finished {
            state.trainingStart = clockStart
            if isPaused { state.pausedElapsed = Int(elapsed(at: now)) }
            if state.total > 0 && (isPaused || (openSet == nil && finishNeedsConfirm)) {
                state.resumeOnly = true
                state.plates = nil
                state.load = ""
                state.loadUnit = nil
            }
        }
        return state
    }

    /// What the Live Activity shows, from the workout as it stands: the
    /// lift you're on, its set about to be logged ("set 2 of 4", "230 × 6"),
    /// rest while it's running, a record just logged, and sets done of all;
    /// for the finished card the volume, records and time trained.
    /// Pure, so it can be tested without ActivityKit.
    static func activityState(lift: Lift, sets list: [SetEntry], activeSet: Int, restEndsAt: Date?, restTotal: Int,
                              record: String?, done: Int, total: Int, finished: Bool,
                              now: Date, recordLift: String? = nil, volume: Int? = nil, records: Int? = nil,
                              duration: Int? = nil, lastLogged: Date? = nil, track: String? = nil,
                              bar: Double? = nil, plates: [Double] = []) -> WorkoutActivityAttributes.ContentState {
        let open: Int? = (list[safe: activeSet]?.done == false) ? activeSet : list.firstIndex { !$0.done }
        let restEnd: Date? = restEndsAt.flatMap { $0 > now ? $0 : nil }
        // An empty workout (no lift added yet) is a calm "add your first
        // lift": set 0 of 0, never "all sets in".
        let emptyWorkout = list.isEmpty && total == 0
        let phase: WorkoutActivityAttributes.ContentState.Phase
        if finished {
            phase = .finished
        } else if emptyWorkout {
            phase = .ready
        } else if restEnd != nil {
            phase = .resting
        } else if open == nil {
            phase = .allIn
        } else {
            phase = .ready
        }
        let shown = open ?? max(0, list.count - 1)
        let pending = open.flatMap { list[safe: $0] }
        let entered = lift.equipment.hasWeight ? pending?.enteredLoad : nil
        let unit = entered?.unit ?? Units.current
        let load = pending.map { row -> String in
            let raw = setLine(row, lift: lift, unit: unit)
            guard let entered, let space = raw.firstIndex(of: " ") else { return raw }
            let prefix = lift.equipment == .weighted ? "+" : ""
            return prefix + entered.token + String(raw[space...])
        } ?? ""
        let restStart = restEnd.map { $0.addingTimeInterval(-TimeInterval(max(1, restTotal))) }
        // A barbell load the bar and plates make exactly: its plates a side.
        var perSide: [Double]? = nil
        if lift.equipment.usesPlates, unit == Units.current, let bar, !plates.isEmpty, let w = pending?.weight,
           entered?.matchesTarget(pounds: w, displayUnit: unit.rawValue) ?? true,
           Units.value(w, unit) > bar {
            let split = Plates.perSide(Units.value(w, unit), bar: bar, plates: plates)
            if split.left < 0.01, split.list.count <= WorkoutActivityAttributes.ContentState.drawingLimit {
                perSide = split.list
            }
        }
        return WorkoutActivityAttributes.ContentState(
            phase: phase, lift: lift.name, set: emptyWorkout ? 0 : shown + 1, of: list.count, load: load,
            restStarts: restStart, restEnds: restEnd, record: record, done: done, total: total,
            liftDone: list.filter(\.done).count, recordLift: record == nil ? nil : (recordLift ?? lift.name),
            volume: volume, records: records, duration: finished ? duration : nil, lastLogged: lastLogged,
            glyph: emptyWorkout ? nil : LiftGlyph.key(kit: lift.kit, name: lift.name),
            track: emptyWorkout ? nil : track, plates: perSide,
            loadUnit: lift.equipment.hasWeight && !load.isEmpty ? unit : nil)
    }

    // MARK: Order

    /// A list with one item moved to a new place, the others closing up
    /// behind it. Out-of-range positions leave it as it was.
    static func moved<T>(_ list: [T], from: Int, to: Int) -> [T] {
        guard list.indices.contains(from), list.indices.contains(to), from != to else { return list }
        var out = list
        let item = out.remove(at: from)
        out.insert(item, at: to)
        return out
    }

    /// Moves a lift to another place in the workout (a bench was taken).
    /// The lift you're on stays the one you're on, sets and all. The new
    /// order is saved with the workout and becomes the plan's order when
    /// it's finished.
    func moveLift(_ id: String, to target: Int) {
        guard let from = index(of: id), !lifts.isEmpty else { return }
        let to = min(max(0, target), lifts.count - 1)
        guard from != to else { return }
        let before = restorable
        let name = lifts[from].name
        let currentID = lift.id
        lifts = Self.moved(lifts, from: from, to: to)
        liftIndex = index(of: currentID) ?? 0
        if let u = undoable, let now = index(of: u.occurrence) {
            undoable?.lift = now
        }
        Feel.selection()
        saveSoon()
        offerRestore("\(name) moved to \(to + 1)", before)
    }

    // MARK: Adding and removing sets

    /// A lift always keeps one set.
    static func canRemove(from list: [SetEntry]) -> Bool { list.count > 1 }

    /// Where a set's position lands once the set at `n` is taken out: one
    /// up when it was after it, nil when it was that set.
    static func shifted(_ i: Int, removing n: Int) -> Int? {
        if i == n { return nil }
        return i > n ? i - 1 : i
    }

    /// A set added at the end of a lift: the last set's weight and reps,
    /// not ticked. Last time's numbers sit beside it only where last time
    /// had that many sets; past them it shows a dash.
    static func addedSet(after list: [SetEntry], lift: Lift) -> SetEntry {
        let n = list.count
        let last = list.last
        let weight = last?.weight ?? lift.today
        let reps = last?.reps ?? lift.reps
        let right: Int? = lift.unilateral ? (last?.repsRight ?? reps) : nil
        // The summary history is a single string per set. It cannot
        // reconstruct independent left and right performance. An extra
        // set has no matching requested position, so leave Previous empty.
        if lift.unilateral {
            return SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0, repsRight: right)
        }
        let lastTime = lift.history.first?.sets.count ?? 0
        guard n < lastTime else {
            return SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0, repsRight: right, prevRight: nil)
        }
        let p = lift.previous(n)
        return SetEntry(weight: weight, reps: reps, prevWeight: p.0, prevReps: p.1,
                        repsRight: right, prevRight: nil)
    }

    /// A lift's ticked sets checked again, in order, after one was taken
    /// out: each is a record only if it beats the best from history plus
    /// the ticked sets before it, and today's best follows.
    static func recounted(_ list: [SetEntry], lift: Lift, eligible: Bool = true) -> (sets: [SetEntry], best: LiftBest) {
        var out = list
        var best: LiftBest = eligible ? LiftHistory.seed(lift) : .empty
        for i in out.indices where out[i].done {
            out[i].isRecord = eligible && LiftHistory.beats(out[i], lift: lift, best: best)
            if eligible { best = LiftHistory.raised(best, by: out[i], lift: lift) }
        }
        return (out, best)
    }

    /// Adds a set to the end of a lift. With everything else in, it's the
    /// set the dock logs next.
    func addSet(to id: String) {
        guard canLog(id) else { return }
        guard let li = index(of: id) else { return }
        clearRestore()
        var list = sets[id] ?? []
        var extra = Self.addedSet(after: list, lift: lifts[li])
        extra.origin = .extra
        list.append(extra)
        sets[id] = list
        Feel.selection()
        if li == liftIndex, currentSets[safe: activeSet]?.done != false {
            activeSet = list.count - 1
            field = firstField
        }
        saveSoon()
    }

    /// Takes a set off a lift, for a workout with fewer sets: it's gone from
    /// the table, the volume, the summary, history and records, and the
    /// saved workout. A logged set is un-logged first: its record banner,
    /// effort row, Undo and the rest it started go with it, and the lift's
    /// other ticked sets are checked again for records. A lift keeps at
    /// least one set.
    @discardableResult
    func removeSet(_ n: Int, from id: String) -> Bool {
        guard canLog(id) else { return false }
        let before = restorable
        guard takeOut(n, from: id) != nil else { return false }
        Feel.skip()
        saveSoon()
        offerRestore("Set \(n + 1) removed", before)
        return true
    }

    /// Takes set n out of a lift's working sets, with everything that
    /// pointed at it: removing a set, or making it a drop set. Its own drop
    /// sets go with it. Nil when the lift would be left with none.
    private func takeOut(_ n: Int, from id: String) -> SetEntry? {
        guard let li = index(of: id), var list = sets[id], list.indices.contains(n),
              Self.canRemove(from: list) else { return nil }
        clearRestore()
        let lift = lifts[li]
        let wasActive = li == liftIndex && activeSet == n
        let gone = list.remove(at: n)
        activeDecisionID = nil
        if let i = liveState.decisions.firstIndex(where: { $0.nextRow == gone.id }) {
            liveState.decisions[i].completedNext = nil
        }
        buffer = ""
        carry = nil
        if gone.done {
            withdrawRecord(for: gone.id)
            if let r = restFor, r.lift == id, r.set == n {
                if restEndsAt != nil { cancelRest() }
                restPending = false
                goTask?.cancel()
                goLabel = nil
            }
            let again = Self.recounted(list, lift: lift, eligible: mayCompare(lift))
            list = again.sets
            bests[id] = again.best
            if list.contains(where: \.isRecord) {
                if !newRecords.contains(lift.name) { newRecords.append(lift.name) }
            } else {
                newRecords.removeAll { $0 == lift.name }
            }
        }
        sets[id] = list
        if let mine = drops[id] {
            let kept = DropSets.pruned(mine, keeping: list)
            drops[id] = kept.isEmpty ? nil : kept
        }
        if dropFocus?.lift == id, focusedDrop == nil { dropFocus = nil }
        // Everything that pointed at a set after it moves up one.
        if let u = undoable, u.lift == li {
            if let s = Self.shifted(u.set, removing: n) { undoable?.set = s } else { clearUndo() }
        }
        if let r = ratingFor, r.lift == id {
            if let s = Self.shifted(r.set, removing: n) { ratingFor = (lift: id, set: s) } else { dismissRating() }
        }
        if let r = restFor, r.lift == id {
            restFor = Self.shifted(r.set, removing: n).map { s in (lift: id, set: s) }
        }
        if let j = justLogged, j.lift == id {
            justLogged = Self.shifted(j.set, removing: n).map { s in (lift: id, set: s) }
        }
        if li == liftIndex {
            let moved = min(max(0, Self.shifted(activeSet, removing: n) ?? n), list.count - 1)
            if list[safe: moved]?.done == false {
                activeSet = moved
            } else {
                activeSet = list.firstIndex { !$0.done } ?? moved
            }
            if wasActive { field = firstField }
        }
        clearOrphanedRest()
        return gone
    }

    // MARK: Number pad

    /// A correction has no logging side effects. Keep the set ID, rest deadline,
    /// original timestamp, effort, note, children and active set unchanged.
    @discardableResult
    func correctLoggedSet(lift id: String, original: SetEntry, weight: Int, reps: Int,
                          right: Int?, entered: EnteredLoad?, confirmed: Bool = false) -> Bool {
        guard isActive, !finishPending, canLog(id), original.done,
              let item = lifts.first(where: { $0.id == id }),
              uniqueRecordSource(original.id, occurrence: id),
              var rows = sets[id], let i = rows.firstIndex(of: original),
              (1...9999).contains(reps), !item.unilateral || (1...9999).contains(right ?? 0),
              weight >= 0, item.equipment.hasWeight || weight == original.weight else { return false }
        if weight != original.weight {
            if let entered {
                guard entered.unit == Units.current, let value = Units.typed(entered.token, entered.unit),
                      Units.pounds(value, entered.unit) == weight else { return false }
            }
            guard weight > 0 || item.equipment == .weighted,
                  confirmed || !Self.needsLoadCheck(weight, reference: original.weight,
                                                    unit: Units.current, entered: entered) else { return false }
        }
        var corrected = original
        corrected.reps = reps
        if item.unilateral { corrected.repsRight = right }
        if weight != original.weight {
            corrected.weight = weight
            corrected.enteredLoad = entered
        }
        guard corrected != original else {
            if draftSaveFailed { saveNow() }
            return true
        }
        corrected.edited = true
        corrected.origin = .typed
        clearRestore()
        withdrawRecord(for: original.id)
        rows[i] = corrected
        updateDecisionOutcome(corrected)
        sets[id] = rows
        activeDecisionID = nil
        activityRecord = nil
        recountBest(id)
        saveNow()
        return true
    }

    func focus(_ set: Int, _ f: Field) {
        commitBuffer()
        if set != activeSet { restOver = false }
        warmupFocus = nil
        dropFocus = nil
        activeSet = set
        field = f
        carry = nil
    }

    func key(_ k: String) {
        guard canLog(lift.id) else { return }
        if let f = warmupFocus {
            keyWarmup(k, f)
            return
        }
        if let f = dropFocus {
            keyDrop(k, f)
            return
        }
        // A logged set keeps its numbers until it's unticked, so its record
        // and today's best never go stale.
        guard currentSets[safe: activeSet]?.done != true else { Feel.error(); return }
        switch k {
        case "⌫":
            Feel.backspace()
            if buffer.count == 1, let start = padOrigin, start.id == lift.id, start.field == field,
               var list = sets[lift.id], start.rows[safe: activeSet]?.id == list[safe: activeSet]?.id {
                for j in [activeSet] + (carry?.to ?? []) {
                    guard let old = start.rows[safe: j], list.indices.contains(j), list[j].id == old.id,
                          !list[j].done, j == activeSet || list[j].edited != true else { continue }
                    switch field {
                    case .weight:
                        list[j].weight = old.weight
                        list[j].enteredLoad = old.enteredLoad
                    case .reps: list[j].reps = old.reps
                    case .repsRight: list[j].repsRight = old.repsRight
                    }
                    list[j].origin = old.origin
                    list[j].edited = old.edited
                }
                sets[lift.id] = list
                targetNotes[lift.id] = start.note
                carry = nil
                buffer = ""
                saveSoon()
                return
            }
            buffer = String(buffer.dropLast())
        case "+5": nudge(up: true)
        case "−5": nudge(up: false)
        default:
            guard appendKey(k, field: field) else { return }
        }
        if let v = typedValue(field) { write(v) }
    }

    /// One more key on what's typed, when it fits: up to four digits, and a
    /// weight in kilograms one point then 0 or 5 (the half-kilo grid every
    /// weight is shown on, so what's typed is what reads back). False, with
    /// the error buzz, when it doesn't.
    private func appendKey(_ k: String, field f: Field) -> Bool {
        let unit: WeightUnit = f == .weight ? Units.current : .lb
        guard Units.accepts(k, after: buffer, unit) else { Feel.error(); return false }
        Feel.key()
        buffer = buffer.isEmpty && k == "." ? "0." : (buffer == "0" && k != "." ? "" : buffer) + k
        return true
    }

    /// What's typed so far as the field's number: reps, or a weight typed
    /// in your unit as the whole pounds it's stored as. Nil when empty.
    func typedValue(_ f: Field) -> Int? {
        guard !buffer.isEmpty else { return nil }
        if f == .weight { return Units.typed(buffer).map { Units.pounds($0) } }
        return Int(buffer)
    }

    /// One step of a lift's weight, on the bar that lift uses.
    static func nudged(_ w: Int, up: Bool, _ lift: Lift) -> Int {
        Loading.nudge(w, up: up, lift.equipment,
                      bar: lift.equipment == .barbell ? LiftBars.bar(for: lift).weight : nil)
    }

    /// Bumped when the bar, plates or dumbbells change in the logger, so the
    /// rows that name plates are drawn again.
    var kitRevision = 0

    private func nudge(up: Bool) {
        buffer = ""
        guard let s = currentSets[safe: activeSet] else { return }
        // A firmer tick only when the number passes last session's.
        let before = field == .weight ? s.weight : field == .reps ? s.reps : (s.repsRight ?? s.reps)
        let last = field == .weight ? s.prevWeight : field == .reps ? s.prevReps : (s.prevRight ?? s.prevReps)
        let after = field == .weight ? Self.nudged(s.weight, up: up, lift) : max(0, before + (up ? 1 : -1))
        // A lift with no last time has nothing to pass.
        let passed = up ? (before <= last && after > last) : (before >= last && after < last)
        Feel.step(passedLast: s.hasLast && passed)
        switch field {
        case .weight: write(Self.nudged(s.weight, up: up, lift))
        case .reps: write(max(0, s.reps + (up ? 1 : -1)))
        case .repsRight: write(max(0, (s.repsRight ?? s.reps) + (up ? 1 : -1)))
        }
    }

    /// Writes a typed or stepped number into the set being entered, and
    /// carries it into the later sets that held the same number: not ticked,
    /// not typed into, and not a program's ramp. The followers are fixed
    /// when the change starts, so each key moves the same sets.
    private func write(_ v: Int) {
        guard var list = sets[lift.id], list.indices.contains(activeSet) else { return }
        clearRestore()
        let n = activeSet
        if !buffer.isEmpty && padOrigin == nil {
            padOrigin = (list, targetNotes[lift.id], lift.id, field)
        }
        if carry?.lift != lift.id || carry?.set != n || carry?.field != field {
            let to = rampedLifts.contains(lift.id) ? [] : Self.followers(after: n, in: list, field: field)
            carry = (lift: lift.id, set: n, field: field, to: to)
        }
        activeDecisionID = nil
        targetNotes[lift.id] = "Edited for this workout."
        let entered = field == .weight ? EnteredLoad(buffer, unit: Units.current) : nil
        Self.put(v, field, in: &list[n])
        if field == .weight { list[n].enteredLoad = entered }
        list[n].edited = true
        list[n].origin = .typed
        let followers: [Int] = carry?.to ?? []
        for j in followers where list.indices.contains(j) && !list[j].done && list[j].edited != true {
            Self.put(v, field, in: &list[j])
            list[j].origin = .carried
            if field == .weight { list[j].enteredLoad = entered }
        }
        sets[lift.id] = list
        saveSoon()
    }

    /// A set's number in one field. Right reps fall back to the left's.
    static func value(_ s: SetEntry, _ f: Field) -> Int {
        switch f {
        case .weight: s.weight
        case .reps: s.reps
        case .repsRight: s.repsRight ?? s.reps
        }
    }

    private static func put(_ v: Int, _ f: Field, in s: inout SetEntry) {
        switch f {
        case .weight: s.weight = v
        case .reps: s.reps = v
        case .repsRight: s.repsRight = v
        }
    }

    /// The later sets a change to set n carries into: not ticked, not typed
    /// into, and holding the same number in that field as set n does now.
    static func followers(after n: Int, in list: [SetEntry], field: Field) -> [Int] {
        guard list.indices.contains(n) else { return [] }
        let old = value(list[n], field)
        return list.indices.filter { j in
            j > n && !list[j].done && list[j].edited != true && value(list[j], field) == old
        }
    }

    private func commitBuffer() { buffer = "" }

    /// Copies last time's numbers into the set. A logged set is left alone,
    /// and what was being typed is dropped so the next key starts fresh.
    /// A lift with no last time has nothing to copy.
    func fillFromLast(_ n: Int) {
        guard canLog(lift.id) else { return }
        guard var list = sets[lift.id], list.indices.contains(n), !list[n].done else { return }
        guard list[n].hasLast, !lift.unilateral || list[n].prevRight != nil else { Feel.error(); return }
        clearRestore()
        buffer = ""
        carry = nil
        activeDecisionID = nil
        targetNotes[lift.id] = "Copied from last time."
        list[n].origin = .previous
        list[n].weight = list[n].prevWeight
        list[n].enteredLoad = nil
        list[n].reps = list[n].prevReps
        if lift.unilateral { list[n].repsRight = list[n].prevRight }
        list[n].edited = true
        sets[lift.id] = list
        Feel.entered()
        saveSoon()
    }

    // MARK: Notes

    /// Writes (or with blank text, clears) the note on a set. Works on a
    /// ticked set too: a note never changes the set's numbers or record.
    @discardableResult
    func setNote(_ text: String?, lift id: String, set n: Int) -> Bool {
        guard var list = sets[id], list.indices.contains(n) else { return false }
        let clean = Notes.clean(text)
        guard list[n].note != clean else { return confirmNoteSaved() }
        list[n].note = clean
        sets[id] = list
        preserveNoteForLayoutUndo(clean, lift: id, row: list[n].id)
        Feel.selection()
        return confirmNoteSaved(changed: true)
    }

    /// Keep the sheet open after a failed draft write. Retrying the same
    /// text must attempt the write again, even if memory already matches.
    private func confirmNoteSaved(changed: Bool = false) -> Bool {
        guard finishedAt == nil else { return true }
        if changed || draftSaveFailed { saveNow() }
        return !draftSaveFailed
    }

    /// Resolve at Save. The row number may have changed while the sheet was open.
    func setNote(_ text: String?, lift id: String, row: UUID) -> Bool {
        if var children = drops[id], let child = children.firstIndex(where: { $0.id == row }) {
            guard lifts.filter({ $0.id == id }).count == 1,
                  drops.values.joined().lazy.filter({ $0.id == row }).prefix(2).count == 1,
                  !sets.values.joined().contains(where: { $0.id == row }) else { return false }
            let clean = Notes.clean(text)
            guard children[child].note != clean else { return confirmNoteSaved() }
            children[child].note = clean
            drops[id] = children
            keepFeedbackInsteadOfLayoutUndo("Drop note updated. The layout change stayed.")
            Feel.selection()
            return confirmNoteSaved(changed: true)
        }
        guard let index = sets[id]?.firstIndex(where: { $0.id == row }),
              uniqueRecordSource(row, occurrence: id) else { return false }
        return setNote(text, lift: id, set: index)
    }

    // A full layout restore must preserve later annotations, including explicit clears.
    // Never match by position, exercise name, or the logged numbers.
    private func preserveNoteForLayoutUndo(_ note: String?, lift id: String, row: UUID) {
        guard let offer = undoOffer else { return }
        let prior = offer.state
        guard offer.session == sessionID, uniqueRecordSource(row, occurrence: id),
              prior.lifts.filter({ $0.id == id }).count == 1,
              let index = prior.sets[id]?.firstIndex(where: { $0.id == row }),
              prior.sets.values.joined().lazy.filter({ $0.id == row }).prefix(2).count == 1,
              !prior.drops.values.joined().contains(where: { $0.id == row }) else {
            // A note on a new replacement has no row in the old layout.
            keepFeedbackInsteadOfLayoutUndo("Note kept. The layout change stayed.")
            return
        }
        undoOffer?.state.sets[id]?[index].note = note
    }

    private func keepFeedbackInsteadOfLayoutUndo(_ message: String) {
        guard let offer = undoOffer else { return }
        dismissLayoutUndo()
        if offer.session == sessionID, ContinuousClock().now < offer.deadline {
            showLayoutNotice(message)
        }
    }

    /// Optional self-report only, never inferred from the load or rep count.
    func reportTechnique(_ value: LiftTechnique?, for id: String) {
        guard isActive, canLog(id), sets[id]?.contains(where: { $0.done }) == true,
              let request = prescriptions[id], !request.temporary, request.technique != value else { return }
        prescriptions[id]?.technique = value
        if value == .changedTechnique {
            if liveState.decisions.last?.liftID == id { activeDecisionID = nil }
            if prescriptions[id]?.plateau?.choice == .accepted {
                prescriptions[id]?.plateau?.outcome = .undone
            }
        }
        if let offer = undoOffer {
            // Only the same occurrence and original prescription can carry the report.
            if offer.session == sessionID, request.occurrence == id,
               let prior = offer.state.prescriptions[id], prior.occurrence == id,
               prior.exerciseID == request.exerciseID, prior.targets == request.targets,
               prior.stationID == request.stationID, prior.equipment == request.equipment,
               !prior.temporary, offer.state.lifts.filter({ $0.id == id }).count == 1,
               lifts.filter({ $0.id == id }).count == 1 {
                undoOffer?.state.prescriptions[id]?.technique = value
                // A layout reversal cannot restore withdrawn timer consent.
                if value == .changedTechnique, prior.plateau?.choice == .accepted {
                    undoOffer?.state.prescriptions[id]?.plateau?.outcome = .undone
                }
            } else {
                keepFeedbackInsteadOfLayoutUndo("Technique feedback kept. The layout change stayed.")
            }
        }
        if value == .changedTechnique, request.plateau?.choice == .accepted { saveNow() }
        else { saveSoon() }
    }

    /// A finished note is only visible on Done once its own workout was
    /// updated. Keep the previous text on a stale or failed write.
    @discardableResult
    func setWorkoutNote(_ text: String?) -> Bool {
        // The pending draft must still match the committed note on launch.
        guard !programAdvancePending else { return false }
        let clean = Notes.clean(text)
        if finishedAt != nil {
            guard let began = startedAt,
                  TrainingLog.setNote(clean, forWorkoutAt: began, sessionID: sessionID, previousNote: workoutNote)
            else { return false }
        }
        guard workoutNote != clean else { return confirmNoteSaved() }
        workoutNote = clean
        Feel.selection()
        return confirmNoteSaved(changed: true)
    }

    /// The note left on this lift last time it was logged, for the logger
    /// to show when it comes up again. Nil when there's none, or when it was
    /// this workout's.
    func lastNote(for lift: Lift) -> String? {
        guard let last = LiftHistory.lastNote(for: lift), last.date != startedAt else { return nil }
        return last.text
    }

    /// Pair edits in the active dock apply to this set only. Other callers
    /// keep their usual carry into untouched matching sets.
    func pickWeight(_ v: Int, carryForward: Bool = true) {
        guard canLog(lift.id) else { return }
        if let f = warmupFocus, var rows = warmupSets[f.lift], rows.indices.contains(f.index), !rows[f.index].done {
            buffer = ""
            rows[f.index].weight = max(0, v)
            warmupSets[f.lift] = rows
            saveSoon()
            return
        }
        if let f = dropFocus, var list = drops[f.lift], let i = list.firstIndex(where: { $0.id == f.id }), !list[i].done {
            clearRestore()
            buffer = ""
            list[i].weight = max(0, v)
            list[i].enteredLoad = nil
            drops[f.lift] = list
            saveSoon()
            return
        }
        guard currentSets[safe: activeSet]?.done == false else { Feel.error(); return }
        buffer = ""
        field = .weight
        carry = nil
        if !carryForward { carry = (lift: lift.id, set: activeSet, field: .weight, to: []) }
        write(max(0, v))
        if !carryForward { carry = nil }
    }

    // MARK: Live decisions

    // MARK: Shorter today

    var shorterToday: Bool { prescriptions.values.contains { $0.shortenedBy != nil } }

    /// Keep a complete, directly restorable final row. Only an unchanged
    /// series can be shortened. Never alter a fixed program or a paired lift.
    var shorterCandidates: [Lift] {
        guard TrainingMode.featuresOn, isActive, finishedAt == nil, !hasStoppedWork, !hasLoggedWork,
              !isProgramSession, !shorterToday else { return [] }
        return lifts.filter { item in
            guard !skipped.contains(item.id), !rampedLifts.contains(item.id), partner(of: item.id) == nil,
                  (drops[item.id] ?? []).isEmpty, let request = prescriptions[item.id], !request.program,
                  !request.temporary, request.role == "working", request.accepted == nil,
                  request.repStyle?.kind != .total, request.plateau?.choice != .accepted,
                  let rows = sets[item.id], (2...100).contains(rows.count),
                  request.targets.map(\.id) == rows.map(\.id), Set(rows.map(\.id)).count == rows.count,
                  let first = request.targets.first?.numbers, first.reps > 0, first.weight >= 0,
                  request.targets.allSatisfy({ $0.numbers == first }) else { return false }
            return rows.allSatisfy {
                !$0.done && $0.edited != true && $0.replacementFor == nil && $0.note == nil &&
                $0.weight == first.weight && $0.reps == first.reps && $0.repsRight == first.repsRight
            }
        }
    }

    var canUndoShorter: Bool {
        guard isActive, !hasLoggedWork, !hasStoppedWork, !heldRows.isEmpty else { return false }
        return heldRows.allSatisfy { id, row in
            guard let request = prescriptions[id], let current = sets[id],
                  request.shortenedBy == row.id, request.targets.last?.id == row.id,
                  request.accepted?.map(\.id) == current.map(\.id), !row.done else { return false }
            return current.allSatisfy { !$0.done && $0.edited != true }
        }
    }

    func shortenToday(_ expected: [String]) {
        let eligible = shorterCandidates
        guard !eligible.isEmpty, eligible.map(\.id) == expected else { return }
        clearRestore()
        for item in eligible {
            guard var list = sets[item.id], let last = list.popLast(), let request = prescriptions[item.id] else { continue }
            heldRows[item.id] = last
            sets[item.id] = list
            prescriptions[item.id]?.shortenedBy = last.id
            prescriptions[item.id]?.temporary = true
            prescriptions[item.id]?.accepted = Array(request.targets.dropLast())
        }
        activeSet = min(activeSet, max(0, currentSets.count - 1))
        carry = nil
        buffer = ""
        saveNow()
    }

    func undoShorterToday() {
        guard canUndoShorter else { return }
        for (id, row) in heldRows {
            sets[id]?.append(row)
            prescriptions[id]?.temporary = false
            prescriptions[id]?.accepted = nil
            prescriptions[id]?.shortenedBy = nil
        }
        heldRows = [:]
        saveNow()
    }

    // MARK: Stop and save

    /// Bind this action to the lift that actually generated the event.
    /// A final set can already have moved the logger to another lift.
    var stopCandidate: String {
        if let banner = recordBanner { return banner.liftID }
        if let r = restFor, restPending || restEndsAt != nil || goLabel != nil { return r.lift }
        return lift.id
    }

    func stopExercise(_ id: String, wholeWorkout: Bool = false) {
        guard isActive, finishedAt == nil, let i = index(of: id),
              !pausedForSafety, wholeWorkout || liveState.canCue(id) else { return }
        liveState.stop(id, wholeWorkout: wholeWorkout)
        liftIndex = i
        breakSuperset(id)
        applyStops()
        // An explicit stop preempts the 600 ms typing debounce. The narrow
        // fallback also covers a failed draft write or a kill during the save.
        if Self.persists, !Motion.uiTesting {
            SavedWorkout.pinStop(sessionID: sessionID, state: liveState)
        }
        cancelStopCues()
        saveNow()
    }

    private func applyStops() {
        for item in lifts where !liveState.canCue(item.id) {
            prescriptions[item.id]?.temporary = true
            prescriptions[item.id]?.stopped = true
            skipped.insert(item.id)
        }
    }

    private func cancelCelebrations() {
        upNoteTask?.cancel()
        upNote = nil
        clearRecords()
        activityRecord = nil
    }

    private func cancelStopCues() {
        restTask?.cancel()
        tickTask?.cancel()
        goTask?.cancel()
        lockTask?.cancel()
        restEndsAt = nil
        restPending = false
        pendingLabel = ""
        restFor = nil
        goLabel = nil
        activeDecisionID = nil
        previousLog = nil
        pendingLoadCheck = nil
        logLocked = false
        justLogged = nil
        carry = nil
        buffer = ""
        warmupFocus = nil
        dropFocus = nil
        clearUndo()
        clearRestore()
        dismissRating()
        cancelCelebrations()
        if Self.persists, !Motion.uiTesting {
            if pausedForSafety { NotificationPlanner.suppressAfterStop() }
            WorkoutControl.invalidate()
            RestAlerts.shared.endActivity()
            // A disputed draft takes the widgets' plan with it; ending an
            // exercise or the workout doesn't.
            if recoveryConflict { WorkoutLiveActivity.shared.stop() } else { WorkoutLiveActivity.shared.endAll() }
            SetSounds.cancelWorkoutCues()
            Feel.cancelWorkoutCues()
        }
    }

    var liveDecision: LiveCoach.Decision? {
        guard RestPolicy.hints, declineAdviceEnabled, TrainingMode.featuresOn, canLog(lift.id), pendingLoadCheck == nil,
              !isPaused, !inSuperset, let request = prescriptions[lift.id],
              !request.temporary, request.technique != .changedTechnique, request.hasCurrentStation,
              request.targets.map(\.id) == currentSets.map(\.id),
              let activeDecisionID, let decision = liveState.decisions.last,
              decision.restSeconds == restAfter(lift.id),
              decision.afterRow == activeDecisionID, decision.liftID == lift.id, decision.response == nil,
              let open = openSet, currentSets[open].id == decision.nextRow,
              currentSets.filter(\.done).map(\.reps) == decision.actual else { return nil }
        return decision
    }

    func markShown(_ decision: LiveCoach.Decision) {
        guard decision.afterRow == liveDecision?.afterRow, let i = liveState.decisions.indices.last,
              liveState.decisions[i].shownAt == nil else { return }
        liveState.decisions[i].shownAt = .now
        saveSoon()
    }

    /// Keep the V9 response value decodable. The optional delta distinguishes
    /// an explicit extension from simply closing the suggestion.
    func addMinute(to decision: LiveCoach.Decision) {
        guard decision.afterRow == liveDecision?.afterRow, decision.advice == .rest,
              let i = liveState.decisions.indices.last, isResting, restFor?.lift == lift.id else { return }
        adjustRest(60)
        liveState.decisions[i].response = .dismissed
        liveState.decisions[i].addedSeconds = 60
        saveNow()
    }

    func reply(_ response: LiveCoach.Response, to decision: LiveCoach.Decision) {
        guard decision.afterRow == liveDecision?.afterRow, let i = liveState.decisions.indices.last else { return }
        if response == .stopped { stopExercise(decision.liftID); return }
        if response == .restartedRest {
            guard decision.advice == .rest, decision.restSeconds == restAfter(lift.id), isResting, restFor?.lift == lift.id, let next = openSet else { return }
            interruptTiming()
            startRest(label: "set \(next + 1)", seconds: decision.restSeconds)
        }
        liveState.decisions[i].response = response
        activeDecisionID = nil
        saveNow()
    }

    func interruptLiveTiming() {
        previousLog = nil
        interruptTiming()
    }

    private func interruptTiming() {
        guard let r = restFor, sets[r.lift]?.indices.contains(r.set) == true else { return }
        sets[r.lift]?[r.set].timing?.interrupted = true
    }

    private func stampTiming(in list: inout [SetEntry], at n: Int) {
        let stamp = Date.now
        let instant = ContinuousClock().now
        var timing = LiveCoach.Timing(loggedAt: stamp, prescribed: restAfter(lift.id))
        if n > 0, let previousLog, previousLog.id == list[n - 1].id, let before = list[n - 1].timing,
           before.prescribed == timing.prescribed, before.deadline == restEndsAt, !isPaused {
            let delta = previousLog.instant.duration(to: instant).components
            let elapsed = Double(delta.seconds) + Double(delta.attoseconds) * 1e-18
            timing.shortGapBefore = before.shortGap(to: stamp, elapsed: elapsed)
        }
        previousLog = (list[n].id, instant)
        list[n].timing = timing
    }

    private func assessDecline(in list: [SetEntry], at n: Int) {
        guard RestPolicy.hints, declineAdviceEnabled, TrainingMode.featuresOn, !isPaused,
              n >= 2, n + 1 < list.count, !lift.unilateral, !inSuperset,
              !rampedLifts.contains(lift.id), (drops[lift.id] ?? []).isEmpty,
              let request = prescriptions[lift.id], !request.temporary, request.role == "working",
              request.repStyle?.selfDirected != true, request.technique != .changedTechnique, mayCompare(lift),
              request.targets.map(\.id) == list.map(\.id), Set(list.map(\.id)).count == list.count,
              let planned = request.targets.first?.numbers, request.targets.allSatisfy({ $0.numbers == planned }),
              list.indices.allSatisfy({ list[$0].done == ($0 <= n) }),
              !liveState.decisions.contains(where: { $0.liftID == lift.id }) else { return }
        if request.program {
            guard let slot = ProgramEngine.slotIndex(lift.id),
                  let matched = programDay?.slots.first(where: { $0.slot == slot }),
                  matched.testSet == nil, !matched.eased, matched.recheck != true, matched.reviewLoad != true,
                  matched.contextReview == nil, matched.kind != .tier, matched.kind != .trainingMax else { return }
        }
        let rows = list.prefix(n + 1)
        let load = planned.weight
        guard let unit = request.displayUnit, unit == Units.current.rawValue,
              request.technique != .changedTechnique, request.shortenedBy == nil, request.accepted == nil, request.stopped != true,
              list.allSatisfy({ $0.replacementFor == nil }),
              rows.allSatisfy({ $0.weight == load && $0.timing != nil &&
            ($0.enteredLoad.map { $0.unit.rawValue == unit &&
                $0.matchesTarget(pounds: load, displayUnit: unit) } ?? true)
        }), list[n + 1].weight == load, list[n + 1].edited != true,
              let timing = list[n].timing else { return }
        let date = rows.first?.previousDate
        let prior: [Int]? = rows.allSatisfy {
            $0.hasLast && $0.prevWeight == load && date != nil && $0.previousDate == date
        } ? rows.map(\.prevReps) : nil
        let reps = rows.map(\.reps)
        let gaps = rows.dropFirst().map { $0.timing?.shortGapBefore }
        let advice = LiveCoach.decide(targets: request.targets.map { $0.numbers.reps }, completed: reps,
                                      comparable: prior, intervals: gaps, restSeconds: timing.prescribed,
                                      eligible: true, dismissed: false, stopped: !liveState.canCue(lift.id), automatic: true)
        guard advice == .rest || advice == .review else { return }
        cancelCelebrations()
        dismissRating()
        goTask?.cancel()
        goLabel = nil
        activeDecisionID = list[n].id
        liveState.decisions.append(.init(version: 1, liftID: lift.id, afterRow: list[n].id, nextRow: list[n + 1].id,
                                         at: timing.loggedAt, target: planned.reps, actual: reps, prior: prior,
                                         intervals: gaps, restSeconds: timing.prescribed,
                                         precedingSets: max(0, setsDone - n), advice: advice,
                                         referenceDate: prior == nil ? nil : date))
    }

    private func updateDecisionOutcome(_ row: SetEntry) {
        for i in liveState.decisions.indices where liveState.decisions[i].nextRow == row.id {
            liveState.decisions[i].completedNext = row.done ? row.reps : nil
        }
    }

    // MARK: Logging

    // Catch common transcription mistakes before the set affects a record
    // or badge. Confirmation is scoped to one unchanged row. It never
    // rewrites the prescription or relaxes the progression ceiling.
    struct LoadCheck: Equatable {
        let liftID: String
        let row: SetEntry
        let reference: Int
    }

    var pendingLoadCheck: LoadCheck?

    static func needsLoadCheck(_ weight: Int, reference: Int, unit: WeightUnit = .lb,
                               entered: EnteredLoad? = nil) -> Bool {
        guard reference > 0, weight > 0 else { return false }
        // Protect the exact 30% boundary in the marks shown at Start.
        // A matching typed value also survives a display-unit change.
        let target = Units.value(reference, unit)
        if let entered, Units.pounds(Double(entered.milliUnits) / 1000, entered.unit) == weight {
            let scale = unit == .kg ? 100_000_000_000.0 : 45_359_237_000.0
            return Double(entered.scaledKilograms) * 10 > target * scale * 13
        }
        return Units.value(weight, unit) * 10 > target * 13
    }

    func confirmLoad(_ check: LoadCheck) {
        pendingLoadCheck = nil
        guard isActive, finishedAt == nil, lift.id == check.liftID,
              let i = currentSets.firstIndex(of: check.row), !check.row.done else { return }
        _ = logChecked(i, confirmed: check)
    }

    /// Ticks the set, flags a record, starts rest.
    @discardableResult
    func log(_ n: Int? = nil) -> Bool {
        logChecked(n ?? activeSet, confirmed: nil)
    }

    private func logChecked(_ n: Int, confirmed: LoadCheck?) -> Bool {
        guard canLog(lift.id) else { return false }
        restOver = false
        guard var list = sets[lift.id], list.indices.contains(n) else { return false }
        let row = list[n]
        let asked = prescriptions[lift.id]?.targets.first { $0.id == row.id }?.numbers.weight ?? 0
        let reference = lift.equipment == .assisted && row.prevWeight > 0 ? row.prevWeight :
            (row.prevWeight > 0 && asked > 0 ? min(asked, row.prevWeight) : (asked > 0 ? asked : row.prevWeight))
        let unit = prescriptions[lift.id]?.displayUnit.flatMap(WeightUnit.init(rawValue:)) ?? .lb
        if !row.done, Self.needsLoadCheck(row.weight, reference: reference, unit: unit, entered: row.enteredLoad)
            || LiftHistory.restoredLoadNeedsConfirmation(row, target: asked, unit: unit, assisted: lift.equipment == .assisted) {
            let check = LoadCheck(liftID: lift.id, row: row, reference: reference)
            if confirmed != check {
                activeDecisionID = nil
                cancelCelebrations()
                pendingLoadCheck = check
                return false
            }
        }
        pendingLoadCheck = nil
        // The second tap of a double tap on the same check would untick the
        // set it just logged: ignored while the first one lands.
        if logLocked, let j = justLogged, j.lift == lift.id, j.set == n { return false }
        commitBuffer()
        carry = nil
        clearRestore()
        skipped.remove(lift.id)
        list[n].done.toggle()
        activeDecisionID = nil
        updateDecisionOutcome(list[n])
        var record = false
        if list[n].done {
            stampTiming(in: &list, at: n)
            assessDecline(in: list, at: n)
            let before = best(for: lift)
            record = mayCompare(lift) && LiftHistory.beats(list[n], lift: lift, best: before) &&
                uniqueRecordSource(list[n].id, occurrence: lift.id)
            list[n].isRecord = record
            // The bar goes up with every ticked set, so only a better one fires again.
            bests[lift.id] = mayCompare(lift) ? LiftHistory.raised(before, by: list[n], lift: lift) : .empty
            if record, !newRecords.contains(lift.name) { newRecords.append(lift.name) }
            activityRecord = record ? RecordSource(session: sessionID, lift: lift, row: list[n]) : nil
            // The bigger moment wins: a record's banner lands with its own
            // hit in place of the set-done feedback. Otherwise the tock
            // climbs a step for each set of this lift already in.
            let tock = Self.tockStep(list, logged: n)
            if activeDecisionID != nil {
                activityRecord = nil
            } else if record {
                celebrate(list[n], number: n, over: before, of: list.count, tock: tock)
            } else {
                SetSounds.setDone(step: tock.step, lastOfLift: tock.last)
                noteIfUp(list[n], number: n + 1)
            }
        } else {
            // Taking a set back answers the tap too, softly.
            Feel.skip()
            previousLog = nil
            list[n].timing = nil
            list[n].isRecord = false
            list[n].rpe = nil
            withdrawRecord(for: list[n].id)
            activityRecord = nil
        }
        sets[lift.id] = list
        // A completed row and its rest owner must survive an immediate exit.
        // Draft keystrokes still use the debounce.
        defer { saveNow() }

        guard list[n].done else {
            recountBest(lift.id)
            if undoable?.lift == liftIndex && undoable?.set == n { clearUndo() }
            if let r = ratingFor, r.lift == lift.id, r.set == n { dismissRating() }
            // The rest this set's tick started is for a set that's no longer
            // done, so it stops and won't ring.
            if let r = restFor, r.lift == lift.id, r.set == n {
                restFor = nil
                if restEndsAt != nil { cancelRest() }
                restPending = false
                goTask?.cancel()
                goLabel = nil
            }
            return record
        }
        offerUndo(lift: liftIndex, set: n)
        lockLogging(lift: lift.id, set: n)
        restFor = (lift.id, n)
        if liftStarts[lift.id] == nil { liftStarts[lift.id] = .now }
        offerEffort(for: lift.id, set: n, completed: list.allSatisfy(\.done))

        if let p = partner(of: lift.id), hasOpenSets(p.other), let other = index(of: p.other) {
            let otherSets = sets[p.other] ?? []
            if p.isFirst, let next = otherSets.firstIndex(where: { !$0.done }) {
                // A1 logged: straight to A2, same round, no rest. A pair rest
                // still running from the last round ends here, so it can't
                // ring in the middle of A2.
                if restEndsAt != nil { cancelRest() }
                restPending = false
                restFor = nil
                liftIndex = other
                activeSet = next
                field = firstField
                showGo("A2 · \(lifts[other].name)")
                return record
            }
            if !p.isFirst, let next = otherSets.firstIndex(where: { !$0.done }) {
                // A2 logged: rest once for the pair, then A1 next round.
                restIfAuto(label: "A1 · round \(next + 1)", seconds: pairRest[p.other] ?? 90)
                liftIndex = other
                activeSet = next
                field = firstField
                return record
            }
        }

        if let next = list.firstIndex(where: { !$0.done }) {
            activeSet = next
            field = firstField
            restIfAuto(label: "set \(next + 1)", seconds: restAfter(lift.id))
        } else if let nextLift = nextOpenLift() {
            restIfAuto(label: lifts[nextLift].name, seconds: restAfter(lift.id))
            liftIndex = nextLift
            activeSet = (sets[lifts[nextLift].id] ?? []).firstIndex { !$0.done } ?? 0
            field = firstField
        } else {
            restFor = nil
            cancelRest()
        }
        return record
    }

    /// Where a just-ticked set's tock sits: one step up for each other set
    /// of the lift already in, and whether it was the lift's last open set.
    static func tockStep(_ list: [SetEntry], logged n: Int) -> (step: Int, last: Bool) {
        let others = list.indices.filter { $0 != n && list[$0].done }.count
        let open = list.indices.contains { $0 != n && !list[$0].done }
        return (others, !open)
    }

    /// Blocks a second log for a moment after a tick: the dock's button now
    /// shows the next set, and a double tap must not log that one too.
    private func lockLogging(lift: String, set: Int) {
        justLogged = (lift, set)
        logLocked = true
        lockedAt = .now
        lockTask?.cancel()
        lockTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            self?.logLocked = false
            self?.justLogged = nil
        }
    }

    // MARK: Undo

    private func offerUndo(lift: Int, set: Int) {
        guard let id = lifts[safe: lift]?.id, let row = sets[id]?[safe: set], row.done else {
            clearUndo()
            return
        }
        undoable = UndoTarget(deadline: ContinuousClock().now.advanced(by: .seconds(6)),
                              lift: lift, set: set, session: sessionID, occurrence: id, row: row.id)
        undoTask?.cancel()
        undoTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            Motion.run(Motion.travel) { self?.undoable = nil }
        }
    }

    private func clearUndo() {
        undoTask?.cancel()
        undoable = nil
    }

    /// Puts the last ticked set back: not done, no record, rest cancelled,
    /// and the set active again with its numbers as they were.
    func undoLast(targetID: UUID? = nil) {
        guard let u = undoable, targetID == nil || u.id == targetID else { return }
        clearUndo()
        guard isActive, finishedAt == nil, ContinuousClock().now < u.deadline,
              canLog(u.occurrence), u.session == sessionID,
              lifts[safe: u.lift]?.id == u.occurrence,
              var list = sets[u.occurrence], list.indices.contains(u.set),
              list[u.set].id == u.row, list[u.set].done,
              uniqueRecordSource(u.row, occurrence: u.occurrence) else { return }
        // The older layout snapshot still contains this checked row and its PR.
        // Only a validated revocation invalidates the snapshot, before saving.
        supersedeLayoutUndo()
        carry = nil
        liftIndex = u.lift
        list[u.set].done = false
        list[u.set].isRecord = false
        list[u.set].rpe = nil
        list[u.set].timing = nil
        updateDecisionOutcome(list[u.set])
        previousLog = nil
        activeDecisionID = nil
        sets[lift.id] = list
        recountBest(lift.id)
        activeSet = u.set
        field = firstField
        dismissRating()
        restFor = nil
        // The set is open again, so ticking it straight back is allowed.
        lockTask?.cancel()
        logLocked = false
        justLogged = nil
        withdrawRecord(for: list[u.set].id)
        activityRecord = nil
        goTask?.cancel()
        goLabel = nil
        if restEndsAt != nil { cancelRest() }
        restPending = false
        Feel.skip()
        saveNow()
    }

    // MARK: Rest

    /// Rest after a logged set, unless auto-start is off in Settings; then
    /// the strip offers Start instead.
    private func restIfAuto(label: String, seconds: Int) {
        liveState.timerSource = restChoice(restFor?.lift ?? lift.id).source
        pendingLabel = label
        if autoRest {
            startRest(label: label, seconds: seconds)
        } else {
            if restEndsAt != nil { cancelRest() }
            restTotal = seconds
            restPending = true
        }
    }

    private func clearOrphanedRest() {
        guard restPending, !lifts.contains(where: { hasOpenSets($0.id) }) else { return }
        restPending = false
        restFor = nil
    }

    /// Starts the rest that auto-start would have, from the strip's button.
    func startPendingRest() {
        guard restPending else { return }
        guard upNext != nil else {
            restPending = false
            restFor = nil
            saveSoon()
            return
        }
        startRest(label: pendingLabel.isEmpty ? "set \(activeSet + 1)" : pendingLabel, seconds: restTotal)
    }

    func startRest(label: String, seconds: Int? = nil) {
        guard canLog(lift.id) else { return }
        restPending = false
        restOver = false
        restTotal = seconds ?? restAfter(lift.id)
        let started = Date.now
        restEndsAt = started.addingTimeInterval(TimeInterval(restTotal))
        if let r = restFor, sets[r.lift]?.indices.contains(r.set) == true {
            sets[r.lift]?[r.set].timing?.timerStarted = started
            sets[r.lift]?[r.set].timing?.deadline = restEndsAt
        }
        goLabel = nil
        scheduleRestEnd(label: label)
        saveSoon()
    }

    func adjustRest(_ seconds: Int) {
        guard canLog(lift.id) else { return }
        guard let end = restEndsAt else { return }
        activeDecisionID = nil
        interruptTiming()
        liveState.timerSource = .adjusted
        let newEnd = max(Date.now.addingTimeInterval(1), end.addingTimeInterval(TimeInterval(seconds)))
        restTotal = max(1, restTotal + seconds)
        restEndsAt = newEnd
        // A light tick up for more rest, a duller one down for less.
        Feel.restNudge(up: seconds > 0)
        scheduleRestEnd(label: pendingLabel)
        saveSoon()
    }

    func skipRest() {
        guard canLog(lift.id), restEndsAt != nil else { return }
        activeDecisionID = nil
        interruptTiming()
        Feel.skip()
        cancelRest()
        showGo(pendingLabel)
    }

    private var pendingLabel = ""

    /// The screenshot walk's Go stops: rest ran out with the app open.
    /// Only the staged screens (UI tests) call it.
    func stageRestOver() {
        guard Motion.uiTesting else { return }
        cancelRest()
        showGo(pendingLabel)
        restOver = true
    }

    private func scheduleRestEnd(label: String) {
        guard canLog(lift.id) else { return }
        pendingLabel = label
        restTask?.cancel()
        tickTask?.cancel()
        guard let end = restEndsAt else { return }
        tickTask = Task { [weak self] in
            for mark in [10, 3, 2, 1] {
                let wait = end.timeIntervalSinceNow - TimeInterval(mark)
                guard wait > 0 else { continue }
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled, self?.restEndsAt == end, self?.stoppedHere == false else { return }
                Feel.restTick(mark)
            }
        }
        RestAlerts.shared.restStarted(lift: lift.name, next: label, ends: end, total: restTotal, workoutStart: startedAt ?? .now,
                                      workoutName: title)
        restTask = Task { [weak self] in
            let wait = end.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled, let self, !self.stoppedHere, self.restEndsAt == end else { return }
            self.restEndsAt = nil
            let hadDecision = self.activeDecisionID != nil
            self.activeDecisionID = nil
            // Neither a late background wake nor a backward wall clock
            // should ring early or reannounce an old set.
            let delay = Date.now.timeIntervalSince(end)
            if (-0.1..<2).contains(delay), self.pendingLoadCheck == nil {
                RestAlerts.shared.restEndedInForeground()
                if !hadDecision {
                    self.showGo(label)
                    self.restOver = true
                }
            } else {
                self.interruptTiming()
                RestAlerts.shared.endActivity()
            }
            self.publishActivity()
        }
    }

    private func cancelRest() {
        restTask?.cancel()
        tickTask?.cancel()
        restEndsAt = nil
        restPending = false
        restOver = false
        RestAlerts.shared.restCancelled(workoutStart: startedAt ?? .now, lift: lift.name, workoutName: title)
        saveSoon()
    }

    // MARK: Records

    /// A record set: queues its banner, once per set, and only against a
    /// real best. A lift with no history has nothing to beat, so its
    /// baseline sets never get here. No haptic now: the banner's award
    /// lands with one firm hit.
    private func celebrate(_ set: SetEntry, number: Int, over best: LiftBest, of count: Int,
                           tock: (step: Int, last: Bool)) {
        guard !best.isEmpty, !celebrated.contains(set.id) else {
            SetSounds.setDone(step: tock.step, lastOfLift: tock.last)
            return
        }
        celebrated.insert(set.id)
        // A record's tick plays Medal in place of Set (motion spec S5).
        Feel.lgrSet(record: true)
        // The award lands with its clank in about 0.6 s: no tock over it.
        SetSounds.hush(for: 1.2)
        // Worded against today's best so far, not the one the workout started with.
        recordQueue.append(RecordMoment(lift: lift, set: set, best: best, number: number, ofSets: count))
        showNextRecord()
    }

    /// Where the record a set beat came from, rebuilt for a restored
    /// record: history's best raised by the lift's ticked sets before it.
    static func bestBefore(_ n: Int, in list: [SetEntry], lift: Lift) -> LiftBest {
        var best = LiftHistory.seed(lift)
        for i in list.indices where i < n && list[i].done {
            best = LiftHistory.raised(best, by: list[i], lift: lift)
        }
        return best
    }

    /// Records can be seen now: the app is in front with the logger up.
    /// UI tests always can.
    private var recordsVisible: Bool {
        Motion.uiTesting || (showsLogger && UIApplication.shared.applicationState == .active)
    }

    /// The logger came up, or the app came back to the front: a record
    /// that waited (logged from the Lock Screen) drops now.
    func resumeRecords() {
        showNextRecord()
    }

    /// A set that beats last time's top set without being a record: the
    /// quiet note, once per lift. Nothing for a lift with no last time.
    private func noteIfUp(_ set: SetEntry, number: Int) {
        guard !lift.isTimedHold, mayCompare(lift), !upNoted.contains(lift.id), !lift.history.isEmpty else { return }
        // A heavier short set is not unqualified progress. Avoid a conflicting
        // note when a planned row, either side, or the intended load is missed.
        guard let request = prescriptions[lift.id], !request.temporary, request.stopped != true,
              let goal = request.targets.first(where: { $0.id == set.id })?.numbers,
              set.weight == goal.weight, set.reps >= goal.reps,
              (set.repsRight ?? 0) >= (goal.repsRight ?? 0) else { return }
        let trend = CompletionReport.trend(set, lift: lift)
        guard trend.kind == .up else { return }
        upNoted.insert(lift.id)
        Motion.run(Motion.change) { upNote = UpNote(text: "Up on last time · \(trend.short)", rowID: set.id, detail: "\(lift.name) · set \(number)") }
        upNoteTask?.cancel()
        upNoteTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            Motion.run(Motion.travel) { self?.upNote = nil }
        }
    }

    /// Puts the next waiting record in the banner, if the banner is free
    /// and someone can see it drop.
    private func showNextRecord() {
        guard !pausedForSafety, pendingLoadCheck == nil, activeDecisionID == nil, recordBanner == nil, !recordsHeld, !recordQueue.isEmpty, recordsVisible else { return }
        let next = recordQueue.removeFirst()
        // A bit shorter when another is waiting, so they queue briefly. UI
        // tests keep it up long enough to screenshot and tap.
        let hold: Duration = Motion.uiTesting ? .seconds(20) : (recordQueue.isEmpty ? .seconds(5) : .milliseconds(3500))
        Motion.run(Motion.change) { recordBanner = next }
        let id = next.id
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: hold)
            guard !Task.isCancelled else { return }
            self?.endBanner(id)
        }
    }

    private func endBanner(_ id: UUID) {
        guard recordBanner?.id == id else { return }
        Motion.run(Motion.travel) { recordBanner = nil }
        nextRecordSoon()
    }

    /// The next waiting record after a short gap, so two drops never overlap.
    private func nextRecordSoon() {
        guard !recordQueue.isEmpty else { return }
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            self?.showNextRecord()
        }
    }

    /// The banner was tapped: it gives way to the full record, and any
    /// waiting record holds until that's closed.
    func openRecordBanner() -> RecordMoment? {
        guard let moment = recordBanner else { return nil }
        bannerTask?.cancel()
        recordsHeld = true
        Motion.run(Motion.travel) { recordBanner = nil }
        return moment
    }

    /// A record opened from its own row, for the rest of the workout: the
    /// one in the banner as the banner opens it, one still waiting in its
    /// place, and an older one worded again from what it beat. Nil when the
    /// set isn't a record any more.
    func openRecord(of setID: UUID, in lift: Lift) -> RecordMoment? {
        guard !recoveryConflict, let list = sets[lift.id],
              let n = list.firstIndex(where: { $0.id == setID }), list[n].done, list[n].isRecord else { return nil }
        if recordBanner?.setID == setID { return openRecordBanner() }
        // It has been seen now.
        let waiting = recordQueue.first { $0.setID == setID }
        recordQueue.removeAll { $0.setID == setID }
        recordsHeld = true
        return waiting ?? RecordMoment(lift: lift, set: list[n], best: Self.bestBefore(n, in: list, lift: lift),
                                       number: n, ofSets: list.count)
    }

    /// The full record closed: waiting records carry on.
    func recordSheetClosed() {
        recordsHeld = false
        nextRecordSoon()
    }

    /// A set came off (unticked or undone): its banner goes, shown or
    /// waiting. One that never got its turn doesn't count as celebrated,
    /// so ticking the set again can still celebrate it.
    private func withdrawRecord(for setID: UUID) {
        if upNote?.rowID == setID {
            upNoteTask?.cancel()
            upNote = nil
        }
        if let i = recordQueue.firstIndex(where: { $0.setID == setID }) {
            recordQueue.remove(at: i)
            celebrated.remove(setID)
        }
        if recordBanner?.setID == setID {
            bannerTask?.cancel()
            Motion.run(Motion.travel) { recordBanner = nil }
            nextRecordSoon()
        }
    }

    private func clearRecords() {
        bannerTask?.cancel()
        bannerTask = nil
        recordBanner = nil
        recordQueue = []
        recordsHeld = false
    }

    private func showGo(_ label: String) {
        guard canLog(lift.id), activeDecisionID == nil, pendingLoadCheck == nil, recordBanner == nil else { return }
        goLabel = "Go: \(label)"
        goTask?.cancel()
        goTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.goLabel = nil
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
