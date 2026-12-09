import SwiftUI
import UIKit

/// One set in the logger. Codable so the workout in progress can be saved.
nonisolated struct SetEntry: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var weight: Int
    var reps: Int
    let prevWeight: Int
    let prevReps: Int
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

    /// The drop written as a set, for volume and the way sets read.
    var asSet: SetEntry {
        var s = SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0, repsRight: repsRight)
        s.done = done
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
                             repsRight: gone.repsRight, done: gone.done)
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
                                     repsRight: d.repsRight, rpe: nil, record: false, dropOf: i))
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
    var activeSet = 0
    var field: Field = .weight
    var buffer = ""

    var restEndsAt: Date?
    var restTotal = 150
    /// Set label shown for 2.5 s after rest ends ("Go: set 3").
    var goLabel: String?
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
        /// Which set it was, for the right of the row: "Bench Press · set 2".
        var detail: String? = nil
        static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    }

    /// Off in unit tests, which drive a session without touching the saved
    /// workout, the Live Activity, Apple Health or notifications.
    static var persists = true

    /// Today's readiness from `Recovery`, the app's one source. Nil with no
    /// recent Apple Health data: the logger shows none and the sets start
    /// from last time's progression with nothing eased.
    var readiness: TodayReadiness? { Recovery.shared.today }
    /// Where each lift's sets start: Repeat, Progress or Lighter, worked
    /// out at the start (see `Progression`) or picked in Targets.
    var picks: [String: Progression.Choice] = [:]
    /// Why each lift's sets start where they do, by lift id: one quiet line
    /// under the lift until its first set is in.
    var targetNotes: [String: String] = [:]
    /// Lifts whose sets a program set. Targets leaves them alone.
    var programLifts: Set<String> = []
    /// Program lifts whose sets differ set to set (waves, ramps). A change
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
    static let undoSeconds: Double = 4

    struct UndoOffer: Identifiable, Equatable {
        let id = UUID()
        /// "Set 3 removed", "Drop set, just for today".
        let message: String
        let state: Restorable
        static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    }

    /// Everything a removed set, a drop set, a move, a swap or a skip can
    /// change, as it was just before.
    struct Restorable {
        let lifts: [Lift]
        let sets: [String: [SetEntry]]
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
    private var ratingTask: Task<Void, Never>?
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
    /// The set just ticked, for Undo, as (lift position, set). Clears after
    /// a few seconds or on the next tick.
    var undoable: (lift: Int, set: Int)?
    private var undoTask: Task<Void, Never>?
    /// Settings: rest starts by itself when a set is logged.
    static let autoRestKey = "autoRest"
    var autoRest: Bool { UserDefaults.standard.object(forKey: Self.autoRestKey) as? Bool ?? true }
    /// Auto-start is off and a set was just logged: the strip offers Start.
    var restPending = false
    /// The last set logged was a record: that set as the Live Activity
    /// shows it ("235 × 5"), until the next log.
    private var activityRecord: String?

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
        !skipped.contains(id) && (sets[id] ?? []).contains { !$0.done }
    }

    /// A set's drops, in order.
    func dropRows(of parent: UUID, lift id: String) -> [DropEntry] {
        DropSets.children(of: parent, in: drops[id] ?? [])
    }

    /// "First up · Bench Press, 4 sets" while nothing is logged yet.
    var firstUp: String? {
        guard !isEmptyWorkout, setsDone == 0 else { return nil }
        return Self.firstUpText(name: lift.name, sets: currentSets.count)
    }

    static func firstUpText(name: String, sets: Int) -> String {
        "First up · \(name), \(sets) \(sets == 1 ? "set" : "sets")"
    }

    /// The opt-in 3-2-1 plays once per workout, when the logger opens on a
    /// workout with nothing logged. True means play it now (and not again).
    func claimCountdown() -> Bool {
        guard countdownOn, !Motion.uiTesting, isActive, setsDone == 0, !isEmptyWorkout,
              let start = startedAt, countdownPlayedFor != start else { return false }
        countdownPlayedFor = start
        return true
    }

    /// While a working set's box is being typed into: how its number
    /// stands against the same set last time.
    var editComparison: LastTimeLine.Line? {
        guard warmupFocus == nil, dropFocus == nil, let s = currentSets[safe: activeSet], !s.done else { return nil }
        let last: Int? = s.hasLast ? Self.previousValue(s, field) : nil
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
        restoreSaved()
        // The Live Activity's buttons run in this process, even on a cold
        // launch from the Lock Screen, where this session is made (from the
        // saved workout) before any screen is.
        WorkoutControl.handler = { [weak self] action in self?.performLive(action) }
    }

    func reset() {
        // Last time, best and est. max from this phone's history, where a lift has any.
        lifts = lifts.map { Self.prepared($0) }
        picks = [:]; targetNotes = [:]; programLifts = []; rampedLifts = []; carry = nil
        var all: [String: [SetEntry]] = [:]
        for lift in lifts { all[lift.id] = prefilled(lift) }
        sets = all
        liftIndex = 0; activeSet = 0; buffer = ""; field = firstField
        restEndsAt = nil; goLabel = nil; newRecords = []; bests = [:]; undoable = nil; restPending = false
        startedAt = nil; finishedAt = nil
        liftStarts = [:]; pausedAt = nil; pausedTotal = 0
        warmupsDone = [:]; warmupsHidden = []; warmupSets = [:]; warmupFocus = nil
        drops = [:]; dropFocus = nil; skipped = []
        workoutNote = nil
        clearRestore()
        ratingTask?.cancel(); ratingFor = nil
        lockTask?.cancel(); logLocked = false; justLogged = nil; restFor = nil
        clearRecords()
        celebrated = []
        upNoteTask?.cancel(); upNote = nil; upNoted = []
        keepsPlan = false
    }

    /// A lift's sets for today, each with last time's numbers beside it.
    /// Weight and reps start from the last workout's same set where this
    /// phone has one, else from the plan.
    private static func entries(for lift: Lift) -> [SetEntry] {
        let last = LiftHistory.lastWorkout(for: lift.name)
        // A lift with no history has no last time, in UI tests too: a lift
        // added from the library never shows a made-up one.
        let hasLast = !lift.history.isEmpty
        return (0..<lift.sets).map { n in
            let before: LoggedSet? = last.isEmpty ? nil : last[min(n, last.count - 1)]
            let weight = before?.weight ?? lift.today
            var reps = lift.reps
            if let b = before, b.reps > 0 { reps = b.reps }
            let right = before?.repsRight ?? reps
            guard hasLast else {
                return SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0,
                                repsRight: lift.unilateral ? right : nil, prevRight: nil)
            }
            let p = lift.previous(n)
            let prevRight = before?.repsRight ?? p.1
            return SetEntry(weight: weight, reps: reps, prevWeight: p.0, prevReps: p.1,
                            repsRight: lift.unilateral ? right : nil, prevRight: lift.unilateral ? prevRight : nil)
        }
    }

    /// A lift's sets for today: last time's numbers beside each, and the
    /// weights and reps progression starts them on. A lift never logged
    /// starts from the plan with no line under it.
    private func prefilled(_ lift: Lift) -> [SetEntry] {
        let made = Self.planned(lift, readiness: readiness?.band)
        picks[lift.id] = made.plan?.choice
        targetNotes[lift.id] = made.plan?.reason
        return made.sets
    }

    /// A lift's sets as Start would open them now, and the progression
    /// plan behind them (nil when it made none). Changes nothing, so the
    /// boards that show today's workout and Start agree set for set.
    static func planned(_ lift: Lift, readiness: ReadinessBand?) -> (sets: [SetEntry], plan: Progression.Plan?) {
        var list = Self.entries(for: lift)
        let kit = Progression.kit(for: lift.equipment)
        guard let plan = Progression.plan(kit: kit, targetReps: lift.reps, count: list.count,
                                          last: Self.pastSets(for: lift, demoFallback: false),
                                          readiness: readiness) else { return (list, nil) }
        Self.apply(plan, to: &list, lift: lift)
        return (list, plan)
    }

    // MARK: Today's workout

    /// Today's plan as Start would open it now: each lift as the logger
    /// prepares it, with the sets progression opens it on. In plan order.
    func planItems() -> [TodayWorkout.Item] {
        let band = readiness?.band
        return lifts.map { lift in
            let ready = Self.preparedForPlan(lift)
            let list = Self.planned(ready, readiness: band).sets
            return TodayWorkout.Item(lift: ready, sets: list.map { TodayWorkout.PlannedSet(weight: $0.weight, reps: $0.reps) })
        }
    }

    /// Today's workout: the program's day where you're on a program your
    /// kit fits, else today's plan. Home, Train, the Start tab and the
    /// widget show this, and Start opens it.
    var today: TodayWorkout { TodayWorkout.current(plan: planItems(), planName: title) }

    /// Today's workout as Start opens it between workouts, whatever is under
    /// way now: the empty workout's "Or start from" offers it.
    var todayBetweenWorkouts: TodayWorkout {
        let plan = Self.todaysPlan()
        let band = readiness?.band
        let items = plan.lifts.map { lift in
            let ready = Self.preparedForPlan(lift)
            let list = Self.planned(ready, readiness: band).sets
            return TodayWorkout.Item(lift: ready, sets: list.map { TodayWorkout.PlannedSet(weight: $0.weight, reps: $0.reps) })
        }
        return TodayWorkout.current(plan: items, planName: plan.name)
    }

    /// Starts a workout `TodayWorkout` worked out: a program day with its
    /// own sets, or today's plan. A workout already under way just opens.
    func start(_ workout: TodayWorkout) {
        guard !isActive else { showsLogger = true; return }
        guard workout.source == .programDay else { startPlan(); return }
        // A waves day lightened by readiness or Welcome back: its top set
        // can't be the heavy week's test (ProgramState.finishDay).
        if workout.isWaves {
            ProgramState.defaults.set(workout.readiness != .green || (1...99).contains(workout.comeback),
                                      forKey: ProgramState.easedKey)
        }
        // A comeback percent is used up by the day it shaped.
        UserDefaults.standard.removeObject(forKey: TodayWorkout.comebackKey)
        start(program: workout.items.map { item in
            (lift: item.lift, sets: item.sets.map { (weight: $0.weight, reps: $0.reps) })
        }, name: workout.name, pairs: workout.pairs, pairRest: workout.pairRest)
        // A day built from the program's days: what it asked, for Finish.
        if let open = workout.open, let program = TodayWorkout.chosenProgram {
            ProgramRun.open(program, day: open)
        }
    }

    /// A waves day's main lift's ticked sets, not its volume work: for the
    /// heavy week's test.
    private func wavesMainSets() -> [(weight: Int, reps: Int)] {
        let name = ProgramState.lift.exercise
        guard let main = lifts.first(where: { $0.name == name }) else { return [] }
        return (sets[main.id] ?? []).filter(\.done).map { (weight: $0.weight, reps: $0.reps) }
    }

    /// The program lifts' ticked sets, by the slot each came from, for
    /// the program's memory. Lifts swapped in or added today have no slot.
    private func programSets() -> [Int: [DoneSet]] {
        var out: [Int: [DoneSet]] = [:]
        for lift in lifts {
            guard let k = ProgramEngine.slotIndex(lift.id) else { continue }
            let done: [DoneSet] = (sets[lift.id] ?? []).enumerated().compactMap { i, s in
                guard s.done else { return nil }
                return DoneSet(position: i, weight: s.weight, reps: min(s.reps, s.repsRight ?? s.reps))
            }
            if !done.isEmpty { out[k] = done }
        }
        return out
    }

    /// Last session's sets for a lift, from this phone's history. UI tests
    /// keep no history, so Targets falls back to the demo's last time there;
    /// the automatic prefill doesn't, so the demo starts on the plan.
    static func pastSets(for lift: Lift, demoFallback: Bool) -> [Progression.Numbers] {
        let logged = LiftHistory.lastWorkout(for: lift.name)
        if !logged.isEmpty {
            return logged.map { s in
                Progression.Numbers(weight: s.weight, reps: s.reps,
                                    repsRight: lift.unilateral ? (s.repsRight ?? s.reps) : nil)
            }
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
            list[i].weight = n.weight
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

    /// The lift starting from the heaviest weight of its last workout,
    /// where this phone has one.
    private static func fromLastTime(_ lift: Lift) -> Lift {
        guard let top = LiftHistory.lastWorkout(for: lift.name).max(by: { $0.weight < $1.weight }) else { return lift }
        return lift.startingAt(kitWeight(top.weight, lift.equipment))
    }

    /// A weight from history as the kit can make it today: a pair you own,
    /// a real bell. Other kit passes through.
    private static func kitWeight(_ w: Int, _ e: Equipment) -> Int {
        e == .dumbbell || e == .kettlebell ? Loading.snap(w, e) : w
    }

    /// Lifts with an id seen earlier are dropped: sets are kept by lift id.
    private static func unique(_ lifts: [Lift]) -> [Lift] {
        var seen: Set<String> = []
        return lifts.filter { seen.insert($0.id).inserted }
    }

    /// What Start opens when no workout is under way: the saved plan, else
    /// the lifts of the last workout this phone logged, else a starter day
    /// from the onboarding numbers. UI tests always get the demo.
    private static func todaysPlan() -> (name: String, lifts: [Lift]) {
        if Motion.uiTesting { return (Mock.workoutName, Mock.lifts) }
        if let saved = TodayPlan.load() {
            let lifts = saved.lifts.map { fromLastTime(Lift(saved: $0)) }
            return (saved.name, lifts)
        }
        let last = lastUsedLifts()
        if !last.isEmpty { return (TodayPlan.defaultName, last) }
        return (TodayPlan.defaultName, starterLifts())
    }

    /// The lifts of the newest workout in this phone's history, as a plan.
    private static func lastUsedLifts() -> [Lift] {
        let all = LiftHistory.all
        guard let newest = all.map(\.date).max() else { return [] }
        let names = Set(all.filter { $0.date == newest }.map(\.lift)).sorted()
        return names.compactMap { name -> Lift? in
            guard let e = ExerciseLibrary.named(name) else { return nil }
            let done = LiftHistory.lastWorkout(for: name)
            let top = done.max { $0.weight < $1.weight }
            let reps = max(1, done.first?.reps ?? e.defaultReps)
            return Lift.planned(e, scheme: "\(max(1, done.count)) × \(reps)", weight: top.map { kitWeight($0.weight, e.equipment) })
        }
    }

    /// A first day with nothing logged: from a bench you typed at setup
    /// (an older onboarding asked), else every lift on the empty bar.
    private static func starterLifts() -> [Lift] {
        let fiveRM = (UserDefaults.standard.object(forKey: "start-bench") as? Int).flatMap { $0 > 0 ? $0 : nil }
        let bench: Int? = fiveRM.map { Int((Double($0) * 0.85 / 5).rounded()) * 5 }
        var out: [Lift] = []
        if let e = ExerciseLibrary.named("Bench Press") {
            out.append(Lift.planned(e, scheme: "5 × 5", weight: bench ?? Loading.start(e)))
        }
        if let e = ExerciseLibrary.named("Barbell Row") {
            out.append(Lift.planned(e, scheme: "4 × 8", weight: bench.map { max(65, $0 - 40) } ?? Loading.start(e)))
        }
        if let e = ExerciseLibrary.named("Standing OHP") {
            out.append(Lift.planned(e, scheme: "3 × 8", weight: bench.map { max(45, $0 * 55 / 100 / 5 * 5) } ?? Loading.start(e)))
        }
        if let e = ExerciseLibrary.named("Pull-Up") {
            out.append(Lift.planned(e, scheme: "3 × 8", weight: nil))
        }
        return out
    }

    /// Makes a plan today's lifts, ready for Start.
    private func usePlan(_ plan: (name: String, lifts: [Lift])) {
        title = Motion.uiTesting ? Mock.workoutName : plan.name
        var list = Self.unique(plan.lifts)
        // Never empty: the logger always has a lift on screen. Outside the
        // screenshot walk that's the starter day, never the demo lifter's.
        if list.isEmpty { list = Motion.uiTesting ? Mock.lifts : Self.starterLifts() }
        lifts = list
        reset()
    }

    /// Onboarding's first workout becomes today's plan, kept for next time.
    func adoptPlan(_ planned: [Lift], name: String = TodayPlan.defaultName) {
        guard !isActive, !planned.isEmpty else { return }
        usePlan((name: name, lifts: planned.map { Self.fromLastTime($0) }))
        TodayPlan.save(name: title, lifts: lifts)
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
        let list = SmartSets.warmups(working: working, reps: reps, kind: kind, bar: Loading.bar, plates: Loading.plates,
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
        let weight = rows.last?.weight ?? (lift.equipment == .barbell ? Loading.barPounds : 0)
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
        let kit = lifts.first { $0.id == f.lift }?.equipment ?? lift.equipment
        var value = f.field == .weight ? rows[f.index].weight : rows[f.index].reps
        switch k {
        case "⌫":
            Feel.backspace()
            buffer = String(buffer.dropLast())
            // Like a set: emptied, the number stays as it was.
            if let v = typedValue(f.field) { value = v }
        case "+5", "−5":
            buffer = ""
            Feel.step(passedLast: false)
            let up = k == "+5"
            value = f.field == .weight ? Loading.nudge(value, up: up, kit) : max(0, value + (up ? 1 : -1))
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
        guard var list = drops[id], let i = list.firstIndex(where: { $0.id == dropID }) else { return }
        clearRestore()
        list[i].done.toggle()
        if list[i].done { Feel.entered() } else { Feel.skip() }
        if dropFocus?.id == dropID { dropFocus = nil }
        drops[id] = list
        saveSoon()
    }

    /// One drop set swiped away. Undo puts it back.
    func removeDrop(_ dropID: UUID, lift id: String) {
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
        let kit = lifts.first { $0.id == f.lift }?.equipment ?? lift.equipment
        var value = Self.value(list[i].asSet, f.field)
        switch k {
        case "⌫":
            Feel.backspace()
            buffer = String(buffer.dropLast())
            if let v = typedValue(f.field) { value = v }
        case "+5", "−5":
            buffer = ""
            Feel.step(passedLast: false)
            let up = k == "+5"
            value = f.field == .weight ? Loading.nudge(value, up: up, kit) : max(0, value + (up ? 1 : -1))
        default:
            guard appendKey(k, field: f.field) else { return }
            value = typedValue(f.field) ?? value
        }
        switch f.field {
        case .weight: list[i].weight = value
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
        guard let i = index(of: id), !skipped.contains(id) else { return }
        let before = restorable
        let name = lifts[i].name
        skipped.insert(id)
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

    /// Swaps a lift nothing has been logged on for another from the
    /// library, in the same place, with its own sets from last time. Undo
    /// puts the first one back. False when it can't (a set is in, or the
    /// other lift is already in the workout).
    @discardableResult
    func swapLift(_ id: String, for e: Exercise) -> Bool {
        guard let i = index(of: id), !started(id) else { Feel.error(); return false }
        let fresh = Self.prepared(Lift.fresh(e))
        guard fresh.id != id, index(of: fresh.id) == nil else { Feel.error(); return false }
        let before = restorable
        let name = lifts[i].name
        breakSuperset(id)
        lifts[i] = fresh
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
        Restorable(lifts: lifts, sets: sets, drops: drops, skipped: skipped, liftIndex: liftIndex, activeSet: activeSet,
                   bests: bests, newRecords: newRecords, pairs: pairs, pairRest: pairRest, warmupSets: warmupSets,
                   warmupsDone: warmupsDone, warmupsHidden: warmupsHidden, picks: picks, targetNotes: targetNotes,
                   programLifts: programLifts, rampedLifts: rampedLifts)
    }

    /// Shows the Undo toast for a change, with the workout as it was before it.
    private func offerRestore(_ message: String, _ state: Restorable) {
        undoOffer = UndoOffer(message: message, state: state)
        undoOfferTask?.cancel()
        undoOfferTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(WorkoutSession.undoSeconds))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.calm) { self?.undoOffer = nil }
        }
    }

    /// The toast goes: its time is up, or something else changed.
    func clearRestore() {
        undoOfferTask?.cancel()
        undoOfferTask = nil
        undoOffer = nil
    }

    /// Undo on the toast: the lifts, sets, drop sets, order, skips and the
    /// day's records go back to how they were just before the change.
    func undoChange() {
        guard let offer = undoOffer else { return }
        clearRestore()
        let s = offer.state
        lifts = s.lifts
        sets = s.sets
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
        restFor = nil
        justLogged = nil
        Feel.skip()
        saveSoon()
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

    /// Puts the effort row away without a rating.
    func dismissRating() {
        ratingTask?.cancel()
        ratingFor = nil
    }

    /// Shows the effort row for a set, and puts it away by itself after a
    /// few seconds, so it never waits on an answer.
    private func askRating(lift: String, set: Int) {
        ratingFor = (lift, set)
        ratingTask?.cancel()
        ratingTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.calm) { self?.ratingFor = nil }
        }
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
            }
            sets[item.lift.id] = list
            // The program planned these sets: no progression line, no
            // Targets, and a ramp never flattens.
            programLifts.insert(item.lift.id)
            picks[item.lift.id] = nil
            targetNotes[item.lift.id] = nil
            if Set(item.sets.map { "\($0.weight)x\($0.reps)" }).count > 1 { rampedLifts.insert(item.lift.id) }
        }
        // Not start(): that resets the sets and would wipe the program's weights.
        isActive = true
        startedAt = .now
        fromProgram = true
        RestAlerts.shared.prepare()
        showsLogger = true
        saveSoon()
    }

    /// The workout came from the program, so finishing moves it to the next day.
    var fromProgram = false
    /// Started without changing today's plan (an empty workout, a routine
    /// or a recent workout from Train): finishing logs it but leaves the
    /// plan Start opens next time as it was.
    private(set) var keepsPlan = false

    // MARK: Clock and pause

    var isPaused: Bool { pausedAt != nil }

    /// The start time the clock counts from, moved later by any pauses.
    var clockStart: Date? { startedAt.map { $0.addingTimeInterval(pausedTotal) } }

    /// Seconds trained so far, pauses left out.
    func elapsed(at now: Date = .now) -> TimeInterval {
        guard let start = clockStart else { return 0 }
        return max(0, (pausedAt ?? now).timeIntervalSince(start))
    }

    func togglePause() {
        if let p = pausedAt {
            pausedTotal += Date.now.timeIntervalSince(p)
            pausedAt = nil
        } else {
            pausedAt = .now
        }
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

    /// What a set of this lift has to beat right now.
    func best(for lift: Lift) -> LiftBest { bests[lift.id] ?? LiftHistory.seed(lift) }

    /// A set came off (unticked or undone): the lift's best for today goes
    /// back to history plus the sets still ticked, and the lift leaves the
    /// records list when none of its sets holds one.
    private func recountBest(_ id: String) {
        guard let lift = lifts.first(where: { $0.id == id }) else { return }
        let list = sets[id] ?? []
        var b = LiftHistory.seed(lift)
        for s in list where s.done { b = LiftHistory.raised(b, by: s, lift: lift) }
        bests[id] = b
        if !list.contains(where: { $0.isRecord }) { newRecords.removeAll { $0 == lift.name } }
    }

    /// Adds a lift from the library to today's workout and opens it.
    func addLift(_ e: Exercise) {
        clearRestore()
        let lift = Self.prepared(Lift.fresh(e))
        lifts.append(lift)
        sets[lift.id] = prefilled(lift)
        select(lifts.count - 1)
        saveSoon()
    }

    // MARK: Targets

    /// The three Targets choices for a lift, each with the sets it gives.
    /// None for a program's lift or a lift never logged.
    func targetOptions(for lift: Lift) -> [Progression.Option] {
        guard canSetTargets(lift) else { return [] }
        let past = Self.pastSets(for: lift, demoFallback: true)
        let count = (sets[lift.id] ?? []).count
        let kit = Progression.kit(for: lift.equipment)
        var out: [Progression.Option] = []
        for c in Progression.Choice.allCases {
            if let plan = Progression.plan(kit: kit, targetReps: lift.reps, count: count, last: past,
                                           readiness: readiness?.band, choice: c) {
                out.append(Progression.Option(choice: c, plan: plan))
            }
        }
        return out
    }

    /// Targets is for a lift with a last time that no program set.
    func canSetTargets(_ lift: Lift) -> Bool {
        !programLifts.contains(lift.id) && hasLast(lift)
    }

    /// Starts the current lift's open sets from a Targets choice. Sets
    /// already ticked keep their numbers; each open set moves from its own
    /// last value, so a ramp stays a ramp.
    func chooseTarget(_ choice: Progression.Choice, for id: String? = nil) {
        let target: Lift = id.flatMap { want in lifts.first { $0.id == want } } ?? lift
        guard let option = targetOptions(for: target).first(where: { $0.choice == choice }),
              var list = sets[target.id] else { return }
        clearRestore()
        if picks[target.id] != choice { Feel.selection() }
        Self.apply(option.plan, to: &list, lift: target)
        sets[target.id] = list
        picks[target.id] = choice
        targetNotes[target.id] = option.plan.reason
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

    func restAfter(_ id: String) -> Int {
        if let p = partner(of: id) { return pairRest[p.isFirst ? id : p.other] ?? 90 }
        // Big lifts use the rest you set in Settings; the rest keep their own.
        let main = UserDefaults.standard.object(forKey: "restMain") as? Int ?? 150
        guard let lift = lifts.first(where: { $0.id == id }) else { return main }
        return lift.restSeconds == 150 ? main : lift.restSeconds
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

    /// Start from a routine or a recent workout (Train's Start from): those
    /// lifts, from last time's weights, without becoming today's plan before
    /// or after. Use as today's plan, on a routine, is what changes the plan.
    func start(lifts planned: [Lift], name: String) {
        guard !isActive else { showsLogger = true; return }
        guard !planned.isEmpty else { startEmpty(); return }
        title = Motion.uiTesting ? Mock.workoutName : name
        lifts = Self.unique(planned.map { Self.fromLastTime($0) })
        pairs = [:]
        pairRest = [:]
        startPlan()
        fromProgram = false
        keepsPlan = true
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
        guard isActive, finishedAt == nil else { return }
        guard setsDone > 0 else { discard(); return }
        if pausedAt != nil { togglePause() }
        // HomeDemo.now is now, except in the screenshot walk (-homeNow, UI
        // tests only), whose workouts finish at its staged moment, 32 min
        // after they began as the logger's clock reads, not on the day the
        // walk happens to run.
        let stamp = HomeDemo.now
        if Motion.uiTesting, let began = startedAt, began > stamp {
            startedAt = stamp.addingTimeInterval(-(32 * 60 + 14))
        }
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
        summary = result
        // Next time Start opens these lifts again. A program day isn't
        // the plan: the program picks its own next day.
        if fromProgram {
            // A program run from its days moves itself; the waves move here,
            // keeping the heavy week's test first.
            if !ProgramRun.finish(TodayWorkout.chosenProgram, done: programSets()) {
                ProgramState.finishDay(sets: wavesMainSets())
                ProgramState.advance()
            }
            fromProgram = false
        } else if !keepsPlan {
            TodayPlan.save(name: planName, lifts: lifts)
        }
        keepsPlan = false
        let before = TrainingLog.summary().current
        // Dated by the start, so a workout past midnight counts on the day
        // it began, and the same workout can't be saved twice.
        let began = startedAt ?? stamp
        TrainingLog.add(WorkoutLog(date: began, volume: result.volume, records: result.records.map(\.lift),
                                   sleep: Recovery.shared.lastNight?.sleep,
                                   topSet: result.records.first.map { "\($0.lift) \($0.set)" },
                                   finished: stamp, name: title, note: workoutNote))
        // Every ticked set, for next time's Last, suggestions and records.
        var logged: [LoggedSet] = []
        for lift in lifts {
            for (i, s) in (sets[lift.id] ?? []).enumerated() where s.done {
                logged.append(LoggedSet(lift: lift.name, date: began, position: i, weight: s.weight, reps: s.reps,
                                        repsRight: s.repsRight, rpe: s.rpe, record: s.isRecord, note: s.note))
            }
            // Drop sets go to history under their sets, kept apart from the
            // working sets, so they never set a record or a last time.
            logged.append(contentsOf: DropSets.logged(lift: lift.name, date: began, sets: sets[lift.id] ?? [],
                                                      drops: drops[lift.id] ?? []))
        }
        LiftHistory.add(logged)
        // It's in the log now: nothing left to pick back up.
        discardSaved()
        // Heavy legs today: tomorrow's step goal bends down and still counts.
        let legSets = lifts.filter { ["quads", "hamstrings", "glutes"].contains($0.primary.lowercased()) }
            .reduce(0) { $0 + (sets[$1.id] ?? []).filter(\.done).count }
        if legSets >= 6 { UserDefaults.standard.set(Date.now, forKey: StepsStore.heavyLegsKey) }
        let after = TrainingLog.summary()
        if let b = before, let c = after.current, b.sessions < b.target, c.sessions >= c.target {
            lockedWeek = after.streak
        } else {
            lockedWeek = nil
        }
        if Self.persists {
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
        WorkoutLiveActivity.shared.end(final: activityState(finished: true))
        // Done's numbers, once, now that the workout is in the log.
        doneSummary = DoneSummary.make(session: self)
        showsLogger = false
        showsDone = true
    }

    func saveToHealth() {
        healthSave = .waiting
        let start = startedAt ?? .now, end = finishedAt ?? .now
        let export = healthExport
        Task { healthSave = await WorkoutSaver.save(start: start, end: end, export: export) }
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
        guard isActive, finishedAt == nil else { return }
        // Not active first, so nothing below saves the workout again.
        isActive = false
        restTask?.cancel()
        tickTask?.cancel()
        goTask?.cancel()
        undoTask?.cancel()
        restEndsAt = nil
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
    var liftsTouched: Int { lifts.filter { (sets[$0.id] ?? []).contains(where: \.done) }.count }

    /// Whether Finish should ask first: nothing ticked, or sets left.
    var finishNeedsConfirm: Bool { setsDone == 0 || setsOpen > 0 }

    /// The finish question, said for what's been logged.
    var finishTitle: String {
        if setsDone == 0 { return "Nothing logged" }
        if setsOpen > 0 { return "Finish with \(setsOpen) \(setsOpen == 1 ? "set" : "sets") left?" }
        return "Finish workout?"
    }

    var finishMessage: String {
        if setsDone == 0 { return "No sets are ticked, so there's nothing to save. Discard ends this workout without counting it." }
        let sets = "\(setsDone) \(setsDone == 1 ? "set" : "sets")"
        return "Saves \(sets) from \(liftsTouched) of \(lifts.count) \(lifts.count == 1 ? "lift" : "lifts"). Sets you didn't tick aren't saved. Discard deletes the whole workout."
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
                lines.append(WorkoutSummary.LiftLine(lift: lift.name, sets: 0, planned: list.count, top: nil,
                                                     detail: "Skipped", record: false, up: false))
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
                lines.append(WorkoutSummary.LiftLine(lift: lift.name, sets: done.count, planned: list.count, top: line,
                                                     detail: "\(count) · \(beat.line)", record: true, up: true))
            } else {
                let against = Self.againstLastTime(top, lift: lift)
                lines.append(WorkoutSummary.LiftLine(lift: lift.name, sets: done.count, planned: list.count, top: line,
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
    static func setLine(_ s: SetEntry, lift: Lift) -> String {
        let reps = lift.unilateral ? "\(s.reps)/\(s.repsRight ?? s.reps)" : "\(s.reps)"
        let w = Units.number(s.weight)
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
        switch lift.equipment {
        case .bodyweight:
            return list.max { $0.totalReps < $1.totalReps }
        case .assisted:
            return list.min { a, b in a.weight != b.weight ? a.weight < b.weight : a.reps > b.reps }
        default:
            return list.max { a, b in a.weight != b.weight ? a.weight < b.weight : a.reps < b.reps }
        }
    }

    /// The top set said against the top set of the lift's last session.
    /// Outside UI tests that history is only what this phone logged.
    private static func againstLastTime(_ s: SetEntry, lift: Lift) -> (text: String, up: Bool) {
        guard let last = lift.history.first, !last.sets.isEmpty else { return ("first time: your baseline", false) }
        let parsed: [(weight: Int, reps: Int)] = last.sets.map { (text: String) -> (weight: Int, reps: Int) in
            let parts = text.split(separator: "×")
            let w = Int(parts.first ?? "") ?? 0
            let r = Int(parts.last ?? "") ?? 0
            return (weight: w, reps: r)
        }
        let reps = lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps
        switch lift.equipment {
        case .bodyweight:
            let was = parsed.map(\.reps).max() ?? 0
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
        SavedWorkout.save(snapshot)
        // Whatever was saved is what the Lock Screen shows.
        publishActivity()
    }

    private func discardSaved() {
        saveTask?.cancel()
        saveTask = nil
        SavedWorkout.delete()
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
                        keepsPlan: keepsPlan, drops: drops, skipped: skipped, workoutNote: workoutNote)
    }

    /// Launch: picks up a workout iOS ended while it was under way, sets,
    /// clock, rest and all, on the Live Activity it already had.
    private func restoreSaved() {
        guard !Motion.uiTesting else { return }
        // An empty workout (no lift added yet) is still a workout to pick up.
        guard UserDefaults.standard.bool(forKey: "onboarded"), let s = SavedWorkout.load(),
              !s.lifts.isEmpty || s.startedAt != nil else {
            SavedWorkout.delete()
            // Nothing to pick up, so a rest timer an earlier launch left on
            // the Lock Screen has no workout behind it.
            RestAlerts.shared.reattach(workoutStart: nil)
            return
        }
        lifts = s.lifts.map { Lift(saved: $0) }
        sets = s.sets
        // Records already earned stay gold in their rows but never drop again.
        clearRecords()
        celebrated = Set(s.sets.values.flatMap { $0 }.filter(\.isRecord).map(\.id))
        // Records logged (say from the Lock Screen) but never seen before iOS
        // ended the app still get their drop when the logger is next up.
        let pending = Set(s.pendingRecords ?? [])
        for lift in lifts {
            let list = sets[lift.id] ?? []
            for (n, set) in list.enumerated() where pending.contains(set.id) && set.done && set.isRecord {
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
        restPending = s.restPending
        newRecords = s.newRecords
        bests = s.bests
        picks = s.picks.compactMapValues { Progression.Choice(rawValue: $0) }
        targetNotes = s.targetNotes ?? [:]
        programLifts = s.programLifts ?? []
        rampedLifts = s.rampedLifts ?? []
        warmupsDone = s.warmupsDone
        warmupSets = s.warmupSets ?? [:]
        drops = s.drops ?? [:]
        skipped = s.skipped ?? []
        workoutNote = s.workoutNote
        warmupsHidden = s.warmupsHidden
        pairs = s.pairs
        pairRest = s.pairRest
        fromProgram = s.fromProgram
        keepsPlan = s.keepsPlan ?? false
        if let saved = s.title, !Motion.uiTesting { title = saved }
        isActive = true
        RestAlerts.shared.reattach(workoutStart: start)
        if let end = s.restEndsAt, end > .now {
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
        let next = max(0, min(lifts.count - 1, index))
        if next != liftIndex { Feel.selection() }
        liftIndex = next
        // Picking a skipped lift brings it back.
        if let id = lifts[safe: next]?.id { skipped.remove(id) }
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
        guard lifts.indices.contains(index), index != liftIndex else { return }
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
        guard !skipped.contains(lift.id) else { return nil }
        if let set = currentSets[safe: activeSet], !set.done { return activeSet }
        return currentSets.firstIndex { !$0.done }
    }

    /// A button on the Lock Screen or in the Dynamic Island. LOG SET logs
    /// the set shown exactly as the logger's button does: the same
    /// double-tap lockout, records, rest and auto-advance. The workout is
    /// written to disk at once (the app may be suspended again straight
    /// after) and the activity shows the result.
    func performLive(_ action: WorkoutControl.Action) {
        guard isActive, finishedAt == nil else { return }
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

    /// Sends what the Live Activity should show now. Starts it the first
    /// time (with the app in front), and sends nothing when nothing changed.
    /// `renew` sends it even so, for a fresh stale date (Keep going).
    func publishActivity(renew: Bool = false) {
        guard isActive, finishedAt == nil, !Motion.uiTesting, let start = startedAt else { return }
        noteActivityLog()
        WorkoutLiveActivity.shared.publish(activityState(finished: false), workoutName: title, workoutStart: start,
                                           renew: renew, codes: lifts.map { WidgetText.code($0.name) })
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

    /// The lift the record in `activityRecord` was set on: the one shown,
    /// or else the lift holding that record set.
    private var activityRecordLift: String? {
        guard let record = activityRecord else { return nil }
        let holding = lifts.filter { l in
            (sets[l.id] ?? []).contains { $0.done && $0.isRecord && Self.setLine($0, lift: l) == record }
        }
        return (holding.first { $0.id == lift.id } ?? holding.last)?.name
    }

    private func activityState(finished: Bool, now: Date = .now) -> WorkoutActivityAttributes.ContentState {
        let duration = finished ? summary.map { Int($0.duration.rounded()) } : nil
        let records = finished ? (summary?.records.count ?? newRecords.count) : newRecords.count
        // Working sets only: warm-ups are kept apart and never on the track.
        let track = WorkoutTrack.encode(lifts.map { l in (sets[l.id] ?? []).map { (done: $0.done, record: $0.isRecord) } },
                                        current: openSet.map { (lift: liftIndex, set: $0) })
        return Self.activityState(lift: lift, sets: currentSets, activeSet: activeSet, restEndsAt: restEndsAt,
                                  restTotal: restTotal, record: activityRecord, done: setsDone, total: setsTotal,
                                  finished: finished, now: now, recordLift: activityRecordLift, volume: volume,
                                  records: records, duration: duration, lastLogged: activityLogged?.at,
                                  track: track, bar: Loading.bar, plates: Loading.plates)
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
        let load = open.flatMap { list[safe: $0] }.map { setLine($0, lift: lift) } ?? ""
        let restStart = restEnd.map { $0.addingTimeInterval(-TimeInterval(max(1, restTotal))) }
        // A barbell load the bar and plates make exactly: its plates a side.
        var perSide: [Double]? = nil
        if lift.equipment.usesPlates, let bar, !plates.isEmpty, let w = open.flatMap({ list[safe: $0] })?.weight,
           Units.value(w) > bar {
            let split = Plates.perSide(Units.value(w), bar: bar, plates: plates)
            if split.left < 0.01 { perSide = split.list }
        }
        return WorkoutActivityAttributes.ContentState(
            phase: phase, lift: lift.name, set: emptyWorkout ? 0 : shown + 1, of: list.count, load: load,
            restStarts: restStart, restEnds: restEnd, record: record, done: done, total: total,
            liftDone: list.filter(\.done).count, recordLift: record == nil ? nil : (recordLift ?? lift.name),
            volume: volume, records: records, duration: finished ? duration : nil, lastLogged: lastLogged,
            glyph: emptyWorkout ? nil : LiftGlyph.key(kit: lift.kit, name: lift.name),
            track: emptyWorkout ? nil : track, plates: perSide)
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
        let undoID: String? = undoable.flatMap { u in lifts[safe: u.lift]?.id }
        lifts = Self.moved(lifts, from: from, to: to)
        liftIndex = index(of: currentID) ?? 0
        if let u = undoable, let uid = undoID, let now = index(of: uid) {
            undoable = (lift: now, set: u.set)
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
        let lastTime = lift.history.first?.sets.count ?? 0
        guard n < lastTime else {
            return SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0, repsRight: right, prevRight: nil)
        }
        let p = lift.previous(n)
        return SetEntry(weight: weight, reps: reps, prevWeight: p.0, prevReps: p.1,
                        repsRight: right, prevRight: lift.unilateral ? p.1 : nil)
    }

    /// A lift's ticked sets checked again, in order, after one was taken
    /// out: each is a record only if it beats the best from history plus
    /// the ticked sets before it, and today's best follows.
    static func recounted(_ list: [SetEntry], lift: Lift) -> (sets: [SetEntry], best: LiftBest) {
        var out = list
        var best = LiftHistory.seed(lift)
        for i in out.indices where out[i].done {
            out[i].isRecord = LiftHistory.beats(out[i], lift: lift, best: best)
            best = LiftHistory.raised(best, by: out[i], lift: lift)
        }
        return (out, best)
    }

    /// Adds a set to the end of a lift. With everything else in, it's the
    /// set the dock logs next.
    func addSet(to id: String) {
        guard let li = index(of: id) else { return }
        clearRestore()
        var list = sets[id] ?? []
        list.append(Self.addedSet(after: list, lift: lifts[li]))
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
            let again = Self.recounted(list, lift: lift)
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
            if let s = Self.shifted(u.set, removing: n) { undoable = (lift: li, set: s) } else { clearUndo() }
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
        return gone
    }

    // MARK: Number pad

    func focus(_ set: Int, _ f: Field) {
        commitBuffer()
        warmupFocus = nil
        dropFocus = nil
        activeSet = set
        field = f
        carry = nil
    }

    func key(_ k: String) {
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
        buffer = (buffer == "0" && k != "." ? "" : buffer) + k
        return true
    }

    /// What's typed so far as the field's number: reps, or a weight typed
    /// in your unit as the whole pounds it's stored as. Nil when empty.
    func typedValue(_ f: Field) -> Int? {
        guard !buffer.isEmpty else { return nil }
        if f == .weight { return Units.typed(buffer).map { Units.pounds($0) } }
        return Int(buffer)
    }

    private func nudge(up: Bool) {
        buffer = ""
        guard let s = currentSets[safe: activeSet] else { return }
        // A firmer tick only when the number passes last session's.
        let before = field == .weight ? s.weight : field == .reps ? s.reps : (s.repsRight ?? s.reps)
        let last = field == .weight ? s.prevWeight : field == .reps ? s.prevReps : (s.prevRight ?? s.prevReps)
        let after = field == .weight ? Loading.nudge(s.weight, up: up, lift.equipment) : max(0, before + (up ? 1 : -1))
        // A lift with no last time has nothing to pass.
        let passed = up ? (before <= last && after > last) : (before >= last && after < last)
        Feel.step(passedLast: s.hasLast && passed)
        switch field {
        case .weight: write(Loading.nudge(s.weight, up: up, lift.equipment))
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
        if carry?.lift != lift.id || carry?.set != n || carry?.field != field {
            let to = rampedLifts.contains(lift.id) ? [] : Self.followers(after: n, in: list, field: field)
            carry = (lift: lift.id, set: n, field: field, to: to)
        }
        Self.put(v, field, in: &list[n])
        list[n].edited = true
        let followers: [Int] = carry?.to ?? []
        for j in followers where list.indices.contains(j) && !list[j].done && list[j].edited != true {
            Self.put(v, field, in: &list[j])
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
        guard var list = sets[lift.id], list.indices.contains(n), !list[n].done else { return }
        guard list[n].hasLast else { Feel.error(); return }
        clearRestore()
        buffer = ""
        carry = nil
        list[n].weight = list[n].prevWeight
        list[n].reps = list[n].prevReps
        if lift.unilateral { list[n].repsRight = list[n].prevRight ?? list[n].prevReps }
        list[n].edited = true
        sets[lift.id] = list
        Feel.entered()
        saveSoon()
    }

    // MARK: Notes

    /// Writes (or with blank text, clears) the note on a set. Works on a
    /// ticked set too: a note never changes the set's numbers or record.
    func setNote(_ text: String?, lift id: String, set n: Int) {
        guard var list = sets[id], list.indices.contains(n) else { return }
        let clean = Notes.clean(text)
        guard list[n].note != clean else { return }
        list[n].note = clean
        sets[id] = list
        Feel.selection()
        saveSoon()
    }

    /// Writes (or clears) the note on the whole workout. Once it's finished
    /// (the Done screen), the workout in the log gets it too.
    func setWorkoutNote(_ text: String?) {
        let clean = Notes.clean(text)
        guard workoutNote != clean else { return }
        workoutNote = clean
        Feel.selection()
        if finishedAt != nil, let began = startedAt {
            TrainingLog.setNote(clean, forWorkoutAt: began)
        } else {
            saveSoon()
        }
    }

    /// The note left on this lift last time it was logged, for the logger
    /// to show when it comes up again. Nil when there's none, or when it was
    /// this workout's.
    func lastNote(for lift: Lift) -> String? {
        guard let last = LiftHistory.lastNote(for: lift.name), last.date != startedAt else { return nil }
        return last.text
    }

    /// A weight picked outside the pad (the load sheet): written into the
    /// set you're on the way a typed one is, carrying into later sets that
    /// held the same weight. A logged set keeps its numbers.
    func pickWeight(_ v: Int) {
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
            drops[f.lift] = list
            saveSoon()
            return
        }
        guard currentSets[safe: activeSet]?.done == false else { Feel.error(); return }
        buffer = ""
        field = .weight
        carry = nil
        write(max(0, v))
    }

    // MARK: Logging

    /// Ticks the set, flags a record, starts rest.
    @discardableResult
    func log(_ n: Int? = nil) -> Bool {
        let n = n ?? activeSet
        guard var list = sets[lift.id], list.indices.contains(n) else { return false }
        // The second tap of a double tap on the same check would untick the
        // set it just logged: ignored while the first one lands.
        if logLocked, let j = justLogged, j.lift == lift.id, j.set == n { return false }
        commitBuffer()
        carry = nil
        clearRestore()
        skipped.remove(lift.id)
        list[n].done.toggle()
        var record = false
        if list[n].done {
            let before = best(for: lift)
            record = LiftHistory.beats(list[n], lift: lift, best: before)
            list[n].isRecord = record
            // The bar goes up with every ticked set, so only a better one fires again.
            bests[lift.id] = LiftHistory.raised(before, by: list[n], lift: lift)
            if record, !newRecords.contains(lift.name) { newRecords.append(lift.name) }
            activityRecord = record ? Self.setLine(list[n], lift: lift) : nil
            // The bigger moment wins: a record's banner lands with its own
            // hit in place of the set-done feedback. Otherwise the tock
            // climbs a step for each set of this lift already in.
            let tock = Self.tockStep(list, logged: n)
            if record {
                celebrate(list[n], number: n, over: before, of: list.count, tock: tock)
            } else {
                SetSounds.setDone(step: tock.step, lastOfLift: tock.last)
                noteIfUp(list[n], number: n + 1)
            }
        } else {
            list[n].isRecord = false
            list[n].rpe = nil
            withdrawRecord(for: list[n].id)
            activityRecord = nil
        }
        sets[lift.id] = list
        saveSoon()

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
        if effortOn { askRating(lift: lift.id, set: n) }

        if let p = partner(of: lift.id), let other = index(of: p.other) {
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
        undoable = (lift, set)
        undoTask?.cancel()
        undoTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.calm) { self?.undoable = nil }
        }
    }

    private func clearUndo() {
        undoTask?.cancel()
        undoable = nil
    }

    /// Puts the last ticked set back: not done, no record, rest cancelled,
    /// and the set active again with its numbers as they were.
    func undoLast() {
        guard let u = undoable, lifts.indices.contains(u.lift) else { return }
        clearUndo()
        carry = nil
        liftIndex = u.lift
        guard var list = sets[lift.id], list.indices.contains(u.set) else { return }
        list[u.set].done = false
        list[u.set].isRecord = false
        list[u.set].rpe = nil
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
        goTask?.cancel()
        goLabel = nil
        if restEndsAt != nil { cancelRest() }
        restPending = false
        Feel.skip()
        saveSoon()
    }

    // MARK: Rest

    /// Rest after a logged set, unless auto-start is off in Settings; then
    /// the strip offers Start instead.
    private func restIfAuto(label: String, seconds: Int) {
        pendingLabel = label
        if autoRest {
            startRest(label: label, seconds: seconds)
        } else {
            if restEndsAt != nil { cancelRest() }
            restPending = true
        }
    }

    /// Starts the rest that auto-start would have, from the strip's button.
    func startPendingRest() {
        startRest(label: pendingLabel.isEmpty ? "set \(activeSet + 1)" : pendingLabel)
    }

    func startRest(label: String, seconds: Int? = nil) {
        restPending = false
        restTotal = seconds ?? restAfter(lift.id)
        restEndsAt = .now.addingTimeInterval(TimeInterval(restTotal))
        goLabel = nil
        scheduleRestEnd(label: label)
        saveSoon()
    }

    func adjustRest(_ seconds: Int) {
        guard let end = restEndsAt else { return }
        let newEnd = max(Date.now.addingTimeInterval(1), end.addingTimeInterval(TimeInterval(seconds)))
        restTotal = max(1, restTotal + seconds)
        restEndsAt = newEnd
        // A light tick up for more rest, a duller one down for less.
        Feel.restNudge(up: seconds > 0)
        scheduleRestEnd(label: pendingLabel)
        saveSoon()
    }

    func skipRest() {
        Feel.skip()
        cancelRest()
        showGo(pendingLabel)
    }

    private var pendingLabel = ""

    private func scheduleRestEnd(label: String) {
        pendingLabel = label
        restTask?.cancel()
        tickTask?.cancel()
        guard let end = restEndsAt else { return }
        tickTask = Task { [weak self] in
            for mark in [10, 3, 2, 1] {
                let wait = end.timeIntervalSinceNow - TimeInterval(mark)
                guard wait > 0 else { continue }
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled, self?.restEndsAt == end else { return }
                Feel.restTick(mark)
            }
        }
        RestAlerts.shared.restStarted(lift: lift.name, next: label, ends: end, total: restTotal, workoutStart: startedAt ?? .now,
                                      workoutName: title)
        restTask = Task { [weak self] in
            let wait = end.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled, let self else { return }
            self.restEndsAt = nil
            // Woken late after the app was away: the alarm already rang.
            if Date.now.timeIntervalSince(end) < 2 { RestAlerts.shared.restEndedInForeground() }
            self.showGo(label)
            self.publishActivity()
        }
    }

    private func cancelRest() {
        restTask?.cancel()
        tickTask?.cancel()
        restEndsAt = nil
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
        guard !upNoted.contains(lift.id), !lift.history.isEmpty else { return }
        let trend = CompletionReport.trend(set, lift: lift)
        guard trend.kind == .up else { return }
        upNoted.insert(lift.id)
        withAnimation(Motion.brisk) { upNote = UpNote(text: "Up on last time · \(trend.short)", detail: "\(lift.name) · set \(number)") }
        upNoteTask?.cancel()
        upNoteTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.calm) { self?.upNote = nil }
        }
    }

    /// Puts the next waiting record in the banner, if the banner is free
    /// and someone can see it drop.
    private func showNextRecord() {
        guard recordBanner == nil, !recordsHeld, !recordQueue.isEmpty, recordsVisible else { return }
        let next = recordQueue.removeFirst()
        // A bit shorter when another is waiting, so they queue briefly. UI
        // tests keep it up long enough to screenshot and tap.
        let hold: Duration = Motion.uiTesting ? .seconds(20) : (recordQueue.isEmpty ? .seconds(5) : .milliseconds(3500))
        withAnimation(Motion.brisk) { recordBanner = next }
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
        withAnimation(Motion.calm) { recordBanner = nil }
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
        withAnimation(Motion.calm) { recordBanner = nil }
        return moment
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
        if let i = recordQueue.firstIndex(where: { $0.setID == setID }) {
            recordQueue.remove(at: i)
            celebrated.remove(setID)
        }
        if recordBanner?.setID == setID {
            bannerTask?.cancel()
            withAnimation(Motion.calm) { recordBanner = nil }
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
