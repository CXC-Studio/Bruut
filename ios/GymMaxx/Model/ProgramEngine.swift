import Foundation

// The program engine: every program Bruut runs from its own days (all but
// Training Max Waves, which keeps `ProgramState` and `ProgramMath`).
//
// - Each program is a list of named days (`ProgramDay`), each day a list of
//   lifts with sets, a rep scheme, rest and any superset (`ProgramSlot`).
// - Where you are is a count of finished program workouts (`ProgramProgress`).
//   Day, week and block come from that count, so a missed week never breaks
//   anything: the program waits on its day, not on a date.
// - Today's numbers come from what you did last time on the same lift and
//   scheme (`SlotMemory`), by the program's rule: double progression, linear,
//   tiered stages, a weekly record, or a training max moved by an all-out set.
// - Finishing a program workout writes what you did into that memory and
//   moves to the next day. The log itself is never touched here.

// MARK: - The days

/// How a lift's sets and reps are set.
nonisolated enum ProgramScheme: Codable, Hashable, Sendable {
    /// Double progression: add reps inside the range, then the next weight.
    case range(low: Int, high: Int)
    /// Linear: every set this many reps; all of them done and the weight goes up.
    case fixed(reps: Int)
    /// Tiered stages: tier 1 runs 5 × 3, 6 × 2, 10 × 1; tier 2 runs 3 × 10, 3 × 8, 3 × 6.
    case tier(Int)
    /// The weekly volume, light or record day of one lift.
    case week(WeekDay)
    /// Sets at percentages of this lift's own max. Only the named primary can test.
    case ladder(of: String, sets: [LadderSet])

    nonisolated enum WeekDay: String, Codable, Hashable, Sendable { case volume, light, record }
}

/// One set of a ladder: a percentage of the training max and its reps.
nonisolated struct LadderSet: Codable, Hashable, Sendable {
    var percent: Int
    var reps: Int
    var allOut = false
}

/// A deliberate edit of the ordinary program rule. This draft never
/// travels as a routine style or changes the rule for other program days.
nonisolated struct ProgramRangeEdit: Hashable, Sendable {
    let low: Int
    let high: Int
    let revision: UUID
    let unit: WeightUnit
}

/// One lift in a program day.
nonisolated struct ProgramSlot: Codable, Hashable, Sendable {
    /// The lift, by its library name.
    var lift: String
    var sets: Int
    var scheme: ProgramScheme
    /// Rest after each set, in seconds.
    var rest: Int
    /// The library lift to do instead when your kit lacks a station this one
    /// needs (a bench, an incline). Nil: the slot is left out without it.
    var alt: String? = nil
    /// Two neighbouring slots with the same number are a superset.
    var pair: Int? = nil
    /// Pounds added on a success, for linear, tiered and record lifts. 0 is
    /// the kit's next step.
    var inc: Int = 0
    /// Keep a user-added exercise bound to its original definition.
    var customID: String? = nil
    /// Manually chosen set count. A block must not multiply it on Save.
    var fixedVolume: Bool? = nil
    /// Only range slots can opt in. The stock scheme stays available on Reset.
    var repStyle: RepStyle? = nil
    var restoredRule: UUID? = nil
    var restOrigin: RestPolicy.Origin? = nil
    /// Build 22: the lift by kit (Full Body). Nil: `lift`, else `alt`.
    var kits: ProgramKitLifts? = nil
    /// Build 22: a main lift, whose rep range follows the goal.
    var profile: ProgramSlotProfile? = nil

    /// Build 22: the slot names this lift: its own, its stand-in, one of its
    /// kit columns or a rung on the ladder of one of them.
    func names(_ name: String) -> Bool {
        if name == lift || name == alt { return true }
        guard let kits else { return false }
        return kits.all.contains(name) || kits.all.contains { ProgramLadders.ladder(containing: $0)?.contains(name) == true }
    }

    /// Persisted edits can bypass the editor. Check before allocating
    /// repeated rows, converting percentages or doing arithmetic on reps.
    var usableCounts: Bool {
        let count = 1...9999
        guard count.contains(sets), (0...86_400).contains(rest), (0...100_000).contains(inc) else { return false }
        if let repStyle {
            guard case .range = scheme, repStyle.isValid(count: sets) else { return false }
        }
        switch scheme {
        case .range(let low, let high): return count.contains(low) && count.contains(high) && low <= high
        case .fixed(let reps): return count.contains(reps)
        case .ladder(_, let list):
            return count.contains(list.count) && list.allSatisfy { (1...100).contains($0.percent) && count.contains($0.reps) }
        case .week, .tier: return true
        }
    }

    /// "4 × 6–10", "5 × 5", "5 × 3+", "9 sets".
    var target: String {
        if let repStyle { return "\(sets) sets · \(repStyle.summary)" }
        return switch scheme {
        case .range(let low, let high): low == high ? "\(sets) × \(low)" : "\(sets) × \(low)–\(high)"
        case .fixed(let reps): "\(sets) × \(reps)"
        case .tier(let t): t == 1 ? "5 × 3+" : "3 × 10"
        case .week: "\(sets) × 5"
        case .ladder(_, let list): "\(list.count) sets"
        }
    }

    /// The memory this slot reads and writes: the same lift under the same
    /// kind of prescription shares one, across days.
    func key(_ name: String) -> String {
        if let style = repStyle {
            let revision = style.revision?.uuidString ?? "unbound"
            let rule = "\(style.kind.rawValue):\(style.low):\(style.high):\(style.step):\(style.goal ?? 0)"
            return "style1|\(revision)|\(rule)|\(name)"
        }
        if let restoredRule { return "restored|\(restoredRule.uuidString)|\(name)" }
        return switch scheme {
        case .range(let low, let high): "range \(low)-\(high)|\(name)"
        case .fixed(let reps): "fixed \(reps)|\(name)"
        case .tier(let t): "tier \(t)|\(name)"
        case .week: "week|\(name)"
        case .ladder: "tm|\(name)"
        }
    }
}

/// Build 22: a slot's lift for each kit, each a ranked list: the first lift
/// the kit allows wins. A gym (cables and machines) reads `gym`, then the
/// other two; a kit with dumbbells reads `dumbbells`, then `bands`; a kit
/// with neither reads `bands` (bands and body weight).
nonisolated struct ProgramKitLifts: Codable, Hashable, Sendable {
    var gym: [String]
    var dumbbells: [String]
    var bands: [String]

    var all: [String] { gym + dumbbells + bands }
}

/// Build 22: what a slot is in its program.
nonisolated enum ProgramSlotProfile: String, Codable, Hashable, Sendable {
    /// A main lift: the goal sets its rep range (`FullBodyRules.mainRange`).
    case main
}

/// Build 22: body-weight progressions, easiest first. A slot on a rung
/// builds reps to the top of its range on every set, then moves to the
/// next rung; two visits in a row with every set under the range on the
/// next rung send it back one (`ProgramEngine.rung`).
nonisolated enum ProgramLadders {
    static let ladders: [[String]] = [
        ["Incline Push-Up", "Push-Up", "Decline Push-Up"],
        ["Bodyweight Squat", "Split Squat"],
        ["Glute Bridge", "Couch Hip Thrust", "Single-Leg Glute Bridge"],
        ["Assisted Pull-Up", "Negative Pull-Up", "Pull-Up"],
    ]
    /// Visits in a row with every set under the range on a new rung before going back.
    static let backAfter = 2

    static func ladder(containing name: String) -> [String]? { ladders.first { $0.contains(name) } }

    static func next(after name: String) -> String? {
        guard let ladder = ladder(containing: name), let i = ladder.firstIndex(of: name), i + 1 < ladder.count else { return nil }
        return ladder[i + 1]
    }
}

/// A named day of a program, like "Upper · power".
nonisolated struct ProgramDay: Codable, Hashable, Sendable {
    var name: String
    var slots: [ProgramSlot]
}

/// A program's days and shape.
nonisolated struct ProgramPlan: Sendable {
    let days: [ProgramDay]
    /// The length of one block in weeks; nil for a program that runs on.
    var weeks: Int? = nil
    /// A shorter week uses only the first days (a 4-day week of a 5-day plan).
    var trims = false
    /// Sets climb week by week through the block, and its last week is lighter.
    var block = false

    var threeDaySplit: [ProgramDay]? = nil

    /// Unedited starting template for a new run.
    func rotation(perWeek: Int) -> [ProgramDay] {
        if perWeek == 3, let threeDaySplit { return threeDaySplit }
        return trims ? Array(days.prefix(max(1, min(days.count, perWeek)))) : days
    }

    /// Saved runs can predate the split. An edited day takes precedence
    /// in slots(), even when the rest of this rotation has extra sets.
    func rotation(for run: ProgramProgress) -> [ProgramDay] {
        guard threeDaySplit != nil else { return rotation(perWeek: run.perWeek) }
        guard let volume = run.foundationVolume, run.foundations == true else { return days }
        var result = rotation(perWeek: run.perWeek)
        guard let count = volume.validatedExtras else { return result }
        let extras = FoundationVolume.lifts.prefix(count)
        for d in result.indices {
            for s in result[d].slots.indices where extras.contains(result[d].slots[s].lift) {
                result[d].slots[s].sets += 1
            }
        }
        return result
    }
}

/// Where a run is: the day it's on, the week and the block. Days are
/// counted in finished workouts, weeks in that count over days a week.
nonisolated struct ProgramCursor: Hashable, Sendable {
    /// The day it's on, from 0, in the rotation.
    let day: Int
    let dayCount: Int
    /// The week, from 0: within the block when the program has a length,
    /// else since the start.
    let week: Int
    /// Weeks in a block, nil for a program that runs on.
    let weeks: Int?
    /// The block, from 1. Always 1 for a program that runs on.
    let cycle: Int
    /// Weeks since the start, from 0.
    let totalWeek: Int

    init(done: Int, perWeek: Int, dayCount: Int, weeks: Int?) {
        let count = max(0, done)
        let days = max(1, dayCount)
        day = count % days
        self.dayCount = days
        totalWeek = count / max(1, perWeek)
        if let weeks, weeks > 0 {
            week = totalWeek % weeks
            cycle = totalWeek / weeks + 1
            self.weeks = weeks
        } else {
            week = totalWeek
            cycle = 1
            self.weeks = nil
        }
    }

    /// "Week 2 of 5", or "Week 3" for a program that runs on.
    var weekText: String { weeks.map { "Week \(week + 1) of \($0)" } ?? "Week \(week + 1)" }
}

// MARK: - The run

/// What one slot did last time it counted: the weight, the reps of each
/// set, whether every set made its target, and the rule's own count.
nonisolated struct SlotMemory: Codable, Hashable, Sendable {
    var weight: Int
    var reps: [Int]
    var hit: Bool
    /// Sets that were planned that day.
    var planned: Int = 0
    /// Sessions in a row that missed (linear and record lifts).
    var misses: Int = 0
    /// Retry the actual targets after a miss, even if a set fell far short.
    var retry: [Int]? = nil
    /// The tier stage it ran on.
    var stage: Int = 0
    /// Legacy memory combined sets by peak load and allowed eased sessions
    /// to count. Keep the saved baseline but wait for new matched work.
    var scoreVersion: Int? = 1
    /// Whole pounds plus this unit identify the original kit mark, including
    /// half kilograms. Missing on older decoded records. Never infer a hit.
    var loadUnit: WeightUnit? = Units.current
    var stationID: UUID? = nil

    /// Missing on older runs. Date of the scored workout, never the
    /// date of a preview, temporary adjustment or unrelated workout.
    var scoredAt: Date? = nil
    var targets: [Int]? = nil
    var baseSets: Int? = nil
    var testedMax: Int? = nil
    var bar: Int? = nil
    var plates: [Double]? = nil
    var belowRange: Int? = nil
    /// Check the workout that earned this score again when it is used.
    /// Absent in older runs and when scoring an isolated model example.
    nonisolated struct Source: Codable, Hashable, Sendable {
        let session: UUID
        let start: UUID
        let occurrence: String
        let key: String
        let weight: Int
        let testedMax: Int?
        var targets: [Int]? = nil
    }
    var source: Source? = nil
    var repStyle: RepStyle? = nil
    /// Keep both sides only where an aggregate per side needs them.
    var sideRows: [Progression.Numbers]? = nil
    /// Build 21: visits that wrote this memory, for `StartingWeights.window`.
    /// Absent in older runs, which count as past the window.
    var visits: Int? = nil
    /// Build 21: the weight the lifter logged when it became this working
    /// weight (or set this training max), for the reason line.
    var adoptedFrom: Int? = nil

    var comparable: SlotMemory {
        let metTargets = targets.map { requested in
            requested.count == reps.count && zip(reps, requested).allSatisfy { $1 > 0 && $0 >= $1 }
        } ?? true
        guard scoreVersion == 1,
              !hit || (!reps.isEmpty && (reps.count == planned || planned == 0) &&
                       reps.allSatisfy({ $0 > 0 }) && metTargets) else {
            return SlotMemory(weight: weight, reps: [], hit: false, stage: stage, loadUnit: loadUnit, stationID: stationID)
        }
        return self
    }
}

/// One set as it was logged, for the program's memory.
nonisolated struct DoneSet: Hashable, Sendable {
    /// The set's place in the lift, from 0.
    var position: Int
    var weight: Int
    var reps: Int
    var left: Int? = nil
    var right: Int? = nil
}

/// What a program workout asked of one slot, kept until it's finished.
nonisolated struct Prescribed: Codable, Hashable, Sendable {
    nonisolated enum Kind: String, Codable, Hashable, Sendable { case range, linear, tier, record, trainingMax, none }

    var slot: Int
    var key: String
    var kind: Kind
    /// The heaviest planned set.
    var weight: Int
    /// The planned reps of each set.
    var reps: [Int]
    var stage = 0
    /// Lightened for readiness or a lighter week: it never counts either way.
    var eased = false
    var lower = false
    /// For a training max lift: the max that day, and which set was the all-out test.
    var trainingMax: Int? = nil
    var testSet: Int? = nil
    /// Optional fields preserve runs already in progress on upgrade.
    var weights: [Int]? = nil
    var amber: Bool? = nil
    // Record the bar context used to build this ladder, including secondary slots.
    var ladderUnit: WeightUnit? = nil
    var ladderBar: Int? = nil
    var ladderPlates: [Double]? = nil
    /// Freeze the display context at prescription time, before any edits.
    var loadUnit: WeightUnit? = Units.current
    var stationKit: String? = nil
    var stationExerciseID: String? = nil
    var stationID: UUID? = nil
    var reviewLoad: Bool? = nil
    var baseSets: Int? = nil
    var provisional: Bool? = nil
    var recheck: Bool? = nil
    var previousMiss: String? = nil
    var replaces: String? = nil
    var weeklyBase: Int? = nil
    /// One shared record score, separate comparison histories for derived days.
    /// Older weekly requests remain untagged and cannot prove a specific role.
    var weeklyRole: ProgramScheme.WeekDay? = nil
    var historyKey: String { weeklyRole.map { key + "|day:" + $0.rawValue } ?? key }
    var livePair: Int? = nil
    var progressReason: String? = nil
    var rotationReview: String? = nil
    var rangeLow: Int? = nil
    var rangeHigh: Int? = nil
    var liveLift: String? = nil
    var liveExerciseID: String? = nil
    var livePin: Double? = nil
    var repStyle: RepStyle? = nil
    var contextReview: String? = nil
    /// Build 22: the band level for a band lift.
    var band: Int? = nil
    /// Build 22: a timed hold, logged as seconds in the reps.
    var timed: Bool? = nil
    /// Build 22: a body-weight slot moved to another rung, and why.
    var ladder: String? = nil

    @MainActor var matchesCurrentEquipment: Bool {
        guard loadUnit == Units.current else { return false }
        if let liveLift {
            guard let exercise = ExerciseLibrary.named(liveLift), liveExerciseID == exercise.id,
                  KitFit.kit.allows(exercise) else { return false }
            if let livePin, Loading.stepValue(exercise.equipment) != livePin { return false }
        }
        if let livePair, !Loading.hasValidRack(Units.current) || !Loading.dumbbellRack.owns(livePair) { return false }
        if let ladderUnit, ladderUnit != Units.current || ladderBar != Loading.barPounds || ladderPlates != Loading.plates {
            return false
        }
        guard let kit = stationKit else { return stationID == nil }
        return StationBook.requires(kit) && stationID == StationBook.currentID(kit: kit, exerciseID: stationExerciseID)
    }
}

/// A preview may outlive an edit, restart or weight change even when
/// the displayed session number stays the same. Share the value snapshots
/// until Start, then discard them before saving the active workout.
nonisolated struct ProgramPreview: Hashable, Sendable {
    let program: String
    let started: Date
    let perWeek: Int
    let memory: [String: SlotMemory]
    let edits: [String: ProgramDay]
    let foundations: Bool?
    let volume: FoundationVolume?
    let live: Bool
    let gentle: Bool?

    init(_ run: ProgramProgress, live: Bool) {
        program = run.program
        started = run.started
        perWeek = run.perWeek
        memory = run.memory
        edits = run.edits
        foundations = run.foundations
        volume = run.foundationVolume
        self.live = live
        gentle = run.gentle
    }
}

/// Bind the exact targets and the age of the scores used at preview.
/// Saved workouts resume through the original Start token instead.
nonisolated struct ProgramStartPreview: Hashable, Sendable {
    let run: ProgramPreview
    let slots: [Prescribed]
    let evaluatedAt: Date
}

/// A program workout started and not yet finished.
nonisolated struct OpenDay: Codable, Hashable, Sendable {
    /// Which finished-workout count it was started on.
    var session: Int
    var slots: [Prescribed]
    /// Bound at Start. A previous snapshot of this same day has a different token.
    var startID: UUID? = nil
    var startedAt: Date? = nil
    var preview: ProgramStartPreview? = nil
    private enum CodingKeys: String, CodingKey { case session, slots, startID, startedAt }

    @MainActor var matchesCurrentEquipment: Bool { slots.allSatisfy { $0.matchesCurrentEquipment } }
}

/// Product defaults for new Foundations runs. Only single-visit lifts
/// get an optional set, so one choice always adds exactly one weekly set.
nonisolated struct FoundationVolume: Codable, Hashable, Sendable {
    static let lifts = ["Bench Press", "Barbell Row", "Standing OHP"]
    var extraSets = 0
    var changedAt: Date?
    var doneAtChange = 0

    // A damaged count must not discard progress or silently add work.
    var validatedExtras: Int? { (0...Self.lifts.count).contains(extraSets) ? extraSets : nil }

    func lift(adding: Bool) -> String? {
        guard let extraSets = validatedExtras else { return nil }
        let index = adding ? extraSets : extraSets - 1
        return Self.lifts.indices.contains(index) ? Self.lifts[index] : nil
    }
}

/// Your run of one program: how far in, the memory of each lift, the days
/// you edited, and the workout under way.
nonisolated struct ProgramProgress: Codable, Hashable, Sendable {
    /// The program's id.
    var program: String
    /// Program workouts finished since it was started.
    var done = 0
    /// Training days a week, for counting weeks.
    var perWeek: Int
    var started: Date
    var memory: [String: SlotMemory] = [:]
    /// Days you changed with Edit, by day number ("0", "1").
    var edits: [String: ProgramDay] = [:]
    var open: OpenDay? = nil
    /// Missing on older runs, whose original five-set novice plan is retained.
    var foundations: Bool? = true
    /// Missing on saved A/B plans, including the two-set version.
    var foundationVolume: FoundationVolume?
    /// Build 22: the gentle start (Full Body), chosen by the lifter. Nil: off.
    var gentle: Bool? = nil

    init(program: String, done: Int = 0, perWeek: Int, started: Date) {
        self.program = program
        self.done = done
        self.perWeek = perWeek
        self.started = started
        if program == "novice" { foundationVolume = FoundationVolume() }
    }
}

// MARK: - The rules

/// The progression rules, pure, so the maths is tested on its own.
enum ProgramRules {
    /// Double progression. Every planned set at the top of the range: the
    /// next weight up (when there is one), every set back at the bottom.
    /// A single miss holds. Only repeated complete misses can reduce load.
    /// Otherwise the same weight and one more rep a set, inside the range.
    static func doubleProgression(weight: Int, reps: [Int], planned: Int, sets: Int, low: Int, high: Int,
                                  heavier: Int?, lighter: Int?, misses: Int = 0, unit: WeightUnit = .lb,
                                  firstStep: Int? = nil) -> (weight: Int, reps: [Int]) {
        let n = max(1, sets)
        let bottom = Array(repeating: low, count: n)
        guard !reps.isEmpty else { return (weight, bottom) }
        let needed = max(1, planned > 0 ? planned : reps.count)
        guard reps.count == needed else { return (weight, Array(repeating: min(high, max(low, reps.min() ?? low)), count: n)) }
        if reps.allSatisfy({ $0 >= high }) {
            if let heavier, heavier > weight,
               Progression.withinCap(from: weight, to: heavier, unit: unit, firstStep: firstStep) { return (heavier, bottom) }
            return (weight, Array(repeating: high, count: n))
        }
        if reps.allSatisfy({ $0 < low }) {
            return (misses >= 3 ? lighter ?? weight : weight, bottom)
        }
        let next: [Int] = (0..<n).map { i in
            let last = i < reps.count ? reps[i] : (reps.last ?? low)
            return min(high, max(low, last + 1))
        }
        return (weight, next)
    }

    /// Linear: up by `inc` after a session that made every rep; the same
    /// weight after a miss; after `limit` misses in a row, 10% lighter.
    /// `firstStep`: the kit's next weight above `m.weight`, which the 10%
    /// cap always allows (nil when the caller has no kit to ask).
    static func linear(_ m: SlotMemory, inc: Int, limit: Int, firstStep: Int? = nil) -> Int {
        guard m.scoreVersion == 1 else { return m.weight }
        if m.hit { return increased(m.weight, by: inc, unit: m.loadUnit, firstStep: firstStep) }
        if m.misses >= limit { return ProgramMath.round(Double(m.weight) * 0.9, step: 5, unit: m.loadUnit ?? .lb) }
        return m.weight
    }

    private static func increased(_ weight: Int, by increment: Int, unit: WeightUnit? = .lb, firstStep: Int? = nil) -> Int {
        guard let unit else { return weight }
        let (next, overflow) = weight.addingReportingOverflow(increment)
        return !overflow && Progression.withinCap(from: weight, to: next, unit: unit, firstStep: firstStep) ? next : weight
    }

    nonisolated struct Stage: Hashable, Sendable {
        let sets: Int
        let reps: Int
    }

    /// The stages a tier moves through as it gets heavy.
    static func stages(_ tier: Int) -> [Stage] {
        tier == 1 ? [Stage(sets: 5, reps: 3), Stage(sets: 6, reps: 2), Stage(sets: 10, reps: 1)]
                  : [Stage(sets: 3, reps: 10), Stage(sets: 3, reps: 8), Stage(sets: 3, reps: 6)]
    }

    /// Tiered: a session that made every rep adds `inc` on the same stage;
    /// repeated misses move to the next stage at the same weight. Failure on the
    /// last stage starts again on the first at 85%.
    static func tier(_ m: SlotMemory, count: Int, inc: Int, firstStep: Int? = nil) -> (stage: Int, weight: Int) {
        let current = min(max(0, m.stage), max(0, count - 1))
        guard m.scoreVersion == 1 else { return (current, m.weight) }
        if m.hit { return (current, increased(m.weight, by: inc, unit: m.loadUnit, firstStep: firstStep)) }
        guard m.misses >= 3 else { return (current, m.weight) }
        if current + 1 < count { return (current + 1, m.weight) }
        return (0, ProgramMath.round(Double(m.weight) * 0.85, step: 5, unit: m.loadUnit ?? .lb))
    }

    /// The all-out set at 95% moves the training max: 0 or 1 rep holds it,
    /// 2 to 3 add 5, 4 to 5 add 5 (10 on a lower-body lift), 6 or more add
    /// 10 (15 lower).
    static func trainingMaxBump(reps: Int, lower: Bool) -> Int {
        switch reps {
        case ...1: 0
        case 2...3: 5
        case 4...5: lower ? 10 : 5
        default: lower ? 15 : 10
        }
    }

    /// Readiness protects, never pushes, as on the waves: amber keeps the
    /// weights and drops a third of the sets, red takes about 10% off, and
    /// neither runs an all-out set. Bodyweight on red is two reps fewer.
    static func ease(_ sets: [TodayWorkout.PlannedSet], readiness: ProgramMath.Readiness, bodyweight: Bool,
                     lighter: (Int) -> Int) -> [TodayWorkout.PlannedSet] {
        switch readiness {
        case .green:
            return sets
        case .amber:
            let keep = max(1, Int((Double(sets.count) * 2 / 3).rounded(.up)))
            return sets.prefix(keep).map { TodayWorkout.PlannedSet(weight: $0.weight, reps: $0.reps) }
        case .red:
            return sets.map { s in
                bodyweight ? TodayWorkout.PlannedSet(weight: s.weight, reps: max(1, s.reps - 2))
                           : TodayWorkout.PlannedSet(weight: lighter(s.weight), reps: s.reps)
            }
        }
    }

    /// Only complete, comparable work can change a prescription. Extra
    /// sets never replace a missing set. Edited loads remain in the raw log.
    ///
    /// Build 22: a planned set ticked with no reps was tried and failed, so
    /// a visit with every planned set ticked at the asked weight scores even
    /// when some (or all) sets have 0 reps: it is a miss for the miss and
    /// stall rules. A lift skipped, or with a planned set left unticked, is
    /// not scored, as before.
    static func remember(_ p: Prescribed, done: [DoneSet], before: SlotMemory?, scoredAt: Date? = .now) -> SlotMemory? {
        guard let unit = p.loadUnit, p.stationKit == nil || p.stationID != nil,
              !p.eased, p.amber != true, !p.reps.isEmpty, p.reps.allSatisfy({ $0 > 0 }),
              p.kind != .none else { return nil }
        let ordered = done.filter { p.reps.indices.contains($0.position) }.sorted { $0.position < $1.position }
        let weights = p.weights ?? Array(repeating: p.weight, count: p.reps.count)
        guard weights.count == p.reps.count, weights.max() == p.weight, ordered.count == p.reps.count,
              ordered.enumerated().allSatisfy({ index, set in
                  set.position == index && set.weight == weights[index] && set.weight >= 0 && set.reps >= 0
              }) else { return nil }
        let reps = ordered.map(\.reps)
        var sideRows: [Progression.Numbers]?
        if let style = p.repStyle {
            guard p.kind == .range, style.accepts(p.reps),
                  weights.allSatisfy({ $0 == p.weight }) else { return nil }
            if style.kind == .total || style.kind == .paced, ordered.contains(where: { $0.left != nil || $0.right != nil }) {
                guard ordered.allSatisfy({ row in
                    guard let left = row.left, let right = row.right else { return false }
                    return (0...9999).contains(left) && (0...9999).contains(right) && min(left, right) == row.reps
                }) else { return nil }
                sideRows = ordered.map { .init(weight: $0.weight, reps: $0.left ?? 0, repsRight: $0.right) }
            }
        }
        let hit = zip(reps, p.reps).allSatisfy { $0 >= $1 }
        if p.kind == .trainingMax {
            // An old ladder has no per-set loads. It cannot establish a new max.
            guard hit, p.weights != nil, let tm = p.trainingMax, let i = p.testSet,
                  ordered.indices.contains(i), weights[i] == p.weight else { return nil }
            guard p.ladderUnit == nil || (p.ladderUnit == Units.current && p.ladderBar == Loading.barPounds &&
                  p.ladderPlates == Loading.plates) else { return nil }
            // Re-establish the tested max before asking for extra reps.
            let testable = p.recheck != true && p.provisional != true && scoredAt != nil &&
                weights[i] > (p.ladderBar ?? Loading.barPounds)
            let increment = testable ? trainingMaxBump(reps: reps[i], lower: p.lower) : 0
            // The step the reps earned, then the smaller ones. Before build
            // 20 a step over the limit held the max, so 8 reps could earn
            // nothing where 3 reps earned 5 lb.
            var next = tm
            if (1...100_000).contains(tm) {
                for bump in [increment, 10, 5] where next == tm && bump > 0 && bump <= increment {
                    let candidate = Units.current == .kg ? Units.adding(Double(bump) / 2, to: tm, .kg) : tm + bump
                    if ProgramMath.allowsMaxStep(from: tm, to: candidate,
                                                 percentages: ProgramCatalog.ladderPercentages,
                                                 unit: Units.current, bar: Loading.barPounds, plates: Loading.plates) {
                        next = candidate
                    }
                }
            }
            return SlotMemory(weight: next, reps: reps, hit: true, planned: reps.count, loadUnit: unit,
                              stationID: p.stationID, scoredAt: scoredAt, targets: p.reps, baseSets: p.baseSets,
                              testedMax: tm, bar: p.ladderBar, plates: p.ladderPlates,
                              visits: StartingWeights.nextVisits(after: before))
        }
        let limit = p.kind == .record ? 2 : 3
        let same = p.recheck != true && before?.scoreVersion == 1 && before?.weight == p.weight &&
            before?.stage == p.stage && (before?.retry == nil || before?.retry == p.reps) &&
            before?.loadUnit == unit && before?.stationID == p.stationID &&
            (before?.planned == 0 || before?.planned == reps.count)
        let prior = same ? before?.misses ?? 0 : 0
        let misses = hit ? 0 : (prior >= limit ? 1 : prior + 1)
        let belowRange = p.rangeLow.map { low in
            let consecutive = same ? before?.belowRange ?? 0 : 0
            return reps.allSatisfy { $0 < low } ? min(3, max(0, min(3, consecutive)) + 1) : 0
        }
        return SlotMemory(weight: p.weight, reps: reps, hit: hit, planned: reps.count, misses: misses,
                          retry: hit ? nil : p.reps, stage: p.stage, loadUnit: unit, stationID: p.stationID,
                          scoredAt: scoredAt, targets: p.reps, baseSets: p.baseSets, bar: p.ladderBar, plates: p.ladderPlates,
                          belowRange: belowRange, repStyle: p.repStyle, sideRows: sideRows,
                          visits: StartingWeights.nextVisits(after: before))
    }
}

// MARK: - Kit

/// The kit a program can use: a barbell station, the stations you have, and
/// a commercial gym's cables, machines and bells. Bands-only users can
/// still start an editable workout with bodyweight exercises.
struct ProgramKit: Hashable {
    var barbell: Bool
    var stations: Set<Station>
    var machines: Bool
    var dumbbells = true
    var pullUpBar = false
    /// Build 22: resistance bands (the bands-and-body-weight place; a gym has them too).
    var bands = false

    /// A commercial gym: everything.
    static let gym = ProgramKit(barbell: true, stations: Set(Station.allCases), machines: true)
    /// Dumbbells and the floor.
    static let dumbbellsOnly = ProgramKit(barbell: false, stations: [], machines: false)
    /// Dumbbells and a flat bench.
    static let dumbbellsAndBench = ProgramKit(barbell: false, stations: [.bench], machines: false)

    /// Whether a lift can be done with this kit.
    func allows(_ e: Exercise) -> Bool {
        guard e.stations.allSatisfy({ stations.contains($0) }) else { return false }
        switch e.equipment {
        case .barbell: return barbell
        case .dumbbell: return dumbbells
        case .bodyweight:
            // Only use hanging movements with a confirmed station.
            if ["bw-pullup", "bw-chinup", "bw-legraise", "bw-negative-pullup"].contains(e.id) { return pullUpBar || machines }
            return machines || !["bw-dip", "bw-inverted"].contains(e.id)
        case .kettlebell, .cable, .machine, .weighted, .assisted: return machines
        case .band: return bands || machines
        }
    }

    /// Check the entire template, including accessories and alternatives.
    func fits(_ p: TrainingProgram) -> Bool {
        if p.needs == .barbell && !(barbell && stations.isSuperset(of: [.rack, .bench])) { return false }
        if p.needs == .dumbbells && !dumbbells { return false }
        guard let plan = ProgramCatalog.plan(p.id) else { return p.kind == .waves }
        return plan.days.allSatisfy { day in
            day.slots.allSatisfy { ProgramEngine.exercise(for: $0, kit: self) != nil }
        }
    }

    /// Fitting programs first, each group in its own order.
    func ordered(_ list: [TrainingProgram]) -> [TrainingProgram] {
        list.filter { fits($0) } + list.filter { !fits($0) }
    }
}

// MARK: - Building a day

/// Today's day of a program, built: the lifts with their sets, supersets,
/// where the run is, and what was asked of each slot.
struct ProgramDayPlan {
    let name: String
    let items: [TodayWorkout.Item]
    let pairs: [String: String]
    let pairRest: [String: Int]
    let cursor: ProgramCursor
    let deload: Bool
    let note: String?
    let readiness: ProgramMath.Readiness
    let open: OpenDay
    var comeback = 0
}

enum ProgramEngine {
    /// What the engine reads from the app, handed in so tests use their own.
    struct Inputs {
        var kit: ProgramKit
        var readiness: ProgramMath.Readiness
        /// An estimated max for a lift, from your log or your setup; nil when there's none.
        var estimate: (String) -> Int?
        var rack: DumbbellRack
        /// One step on a cable or machine stack.
        var stack: (Equipment) -> Int
        /// The unit the kit loads in. In kilograms the bar moves on the
        /// 2.5 kg grid (5 kg for the legs where pounds jump 10), stacks by
        /// their kilogram pin, bells are kilogram bells. Weights stay whole
        /// pounds either way; only the steps between them change.
        var unit: WeightUnit = .lb
        /// One kilogram pin on a cable or machine stack.
        var kiloStack: (Equipment) -> Double = { $0 == .machine ? KiloKit.machineStep : KiloKit.cableStep }

        /// A temporary return can suppress a pending step without changing the saved progression.
        var comeback = 0
        var returnCeiling: (String) -> Int? = { _ in nil }

        var configuredBar: Int? = nil
        var barPlates: [Double]? = nil
        var barCanLoad: (Int) -> Bool = { _ in true }
        /// Optional injection for pure model tests. Live callers use StationBook.
        var stationID: ((String, String?) -> UUID?)? = nil
        // Read the live clock at evaluation. Reusing an input after a
        // completed visit must not turn its new score into a future one.
        var evaluationDate: Date? = nil
        var now: Date {
            get { evaluationDate ?? .now }
            set { evaluationDate = newValue }
        }
        var liveKit = false
        /// Build 21: the lifter's last workout of any kind at an instant, for
        /// `BreakRule`. Nil when unknown: then each lift's own gap decides.
        var lastWorkout: (Date) -> Date? = { _ in nil }
        /// Build 22: the goal from setup (0 strength, 1 muscle, 2 fat loss,
        /// 3 showing up), for a main lift's rep range. Nil: as written.
        var goal: Int? = nil

        // The legacy argument cannot change a live prescription.
        static func live(readiness _: ProgramMath.Readiness, comeback: Int) -> Inputs {
            Inputs(kit: KitFit.kit, readiness: .green, estimate: { ProgramEngine.estimate($0) },
                   rack: Loading.dumbbellRack, stack: { Loading.step($0) },
                   unit: Loading.unit, kiloStack: { Loading.stepValue($0) }, comeback: comeback,
                   returnCeiling: { ProgramEngine.returnCeiling($0) },
                   configuredBar: Loading.barPounds, barPlates: Loading.plates, barCanLoad: { $0 >= Loading.barPounds && Loading.perSide($0).left == 0 },
                   liveKit: true, lastWorkout: { TrainingLog.lastVisit(now: $0) },
                   goal: UserDefaults.standard.object(forKey: "goal") as? Int)
        }

        /// No log, a full gym, the standard rack, as written.
        static var fresh: Inputs {
            Inputs(kit: .gym, readiness: .green, estimate: { _ in nil }, rack: .standard,
                   stack: { $0 == .machine ? 10 : 5 })
        }
    }

    // MARK: From the app

    /// A fresh own-plan example. Never infer another lift from a bench
    /// estimate or prescribe a bar when setup only provides the floor.
    static func starterLifts(kit: ProgramKit = KitFit.kit) -> [Lift] {
        let names: [String]
        if kit.barbell && kit.stations.isSuperset(of: [.rack, .bench]) {
            names = ["Bench Press", "Barbell Row", "Standing OHP"]
        } else if kit.dumbbells && Loading.dumbbellRack.lightest > 0 {
            names = ["Goblet Squat", "DB Floor Press", "Bent-Over DB Row"]
        } else {
            names = ["Push-Up"]
        }
        return names.compactMap { name in
            guard let e = ExerciseLibrary.named(name), kit.allows(e) else { return nil }
            let weight = e.equipment == .dumbbell ? Loading.dumbbellRack.lightest : Loading.start(e)
            return Lift.planned(e, scheme: "2 × 5", weight: weight)
        }
    }

    /// Today's day of the program you're on, from your run and log.
    static func today(_ program: TrainingProgram, readiness: ProgramMath.Readiness, comeback: Int = 0) -> ProgramDayPlan? {
        guard let plan = ProgramCatalog.plan(program.id) else { return nil }
        let inputs = Inputs.live(readiness: readiness, comeback: comeback)
        var run = ProgramRun.run(for: program)
        // The screenshot walk opens a given day (-programDone 1: one day
        // done, so the second), whatever this Simulator's run holds. UI
        // tests only.
        if Motion.uiTesting, let done = Int(UserDefaults.standard.string(forKey: "programDone") ?? "") {
            run.done = max(0, done)
        }
        return day(plan, run: run, inputs: inputs)
    }

    /// The day `k` workouts after today's, from your run as it stands:
    /// the same memory and kit, as written.
    /// Home's cards for the days to come.
    static func ahead(_ program: TrainingProgram, by k: Int) -> ProgramDayPlan? {
        guard let plan = ProgramCatalog.plan(program.id) else { return nil }
        let inputs = Inputs.live(readiness: .green, comeback: 0)
        var run = ProgramRun.run(for: program)
        // The screenshot walk's day, as `today` reads it. UI tests only.
        if Motion.uiTesting, let done = Int(UserDefaults.standard.string(forKey: "programDone") ?? "") {
            run.done = max(0, done)
        }
        guard run.done >= 0, run.done <= Int.max - max(0, k) else { return nil }
        run.done += max(0, k)
        return day(plan, run: run, inputs: inputs)
    }

    /// Day 1 of a program with nothing logged, for the rule's tests and as
    /// `TodayWorkout.resolve`'s default.
    static func preview(_ program: TrainingProgram) -> ProgramDayPlan? {
        guard let plan = ProgramCatalog.plan(program.id) else { return nil }
        let run = ProgramProgress(program: program.id, perWeek: program.days.lowerBound, started: .distantPast)
        return day(plan, run: run, inputs: .fresh)
    }

    private static func compatible(_ row: LoggedSet, with exercise: Exercise) -> Bool {
        if exercise.isCustom && row.exerciseID != exercise.id { return false }
        return row.matches(id: exercise.id, kit: exercise.equipment.rawValue,
                           implements: exercise.hands, oneSide: exercise.unilateral)
    }

    /// One representative value per eligible workout. A single extraordinary
    /// set cannot replace a typical recent session when other history exists.
    static func recentEstimate(_ name: String, now: Date = .now) -> Int? {
        representativeSet(name, now: now)?.value
    }

    /// Use the actual winning row as well as the numeric estimate. Keep
    /// date, unit, eligibility and rounding identical on Profile and Start.
    static func representativeSet(_ name: String, now: Date = .now) -> (value: Int, row: LoggedSet)? {
        // An assistance label or added weight alone is not a total load.
        guard let exercise = ExerciseLibrary.named(name), exercise.equipment != .assisted,
              exercise.equipment != .weighted, exercise.equipment != .bodyweight, exercise.equipment != .band else { return nil }
        // A legacy flag alone cannot establish a comparable set. Require
        // the corresponding Finish and the original exercise and unit.
        let named = LiftHistory.sets(for: name)
        let workouts = Dictionary(grouping: named, by: \.date)
        guard !workouts.isEmpty else { return nil }
        let logs = TrainingLog.logs
        let saved = LiftHistory.all
        var values: [(value: Int, row: LoggedSet)] = []
        for date in workouts.keys.sorted(by: >) {
            guard date <= now, !needsRecheck(since: date, now: now), let rows = workouts[date] else { continue }
            // verifiedReview also checks that the date and session ID
            // belong to exactly one receipt. A legacy marker missing either
            // the ID or a credible Finish time cannot supply a max.
            guard let marker = logs.first(where: { $0.date == date }), marker.sessionID != nil,
                  let end = marker.finished, date <= end, end <= now, let attempts = marker.attempts else { continue }
            // Validate the entire receipt before selecting a representative
            // row. A single intact set cannot rescue altered or missing work.
            var verified: Set<UUID> = []
            for attempt in attempts where attempt.name == name {
                let request = attempt.request
                guard request.displayUnit == Units.current.rawValue, request.role == "working",
                      !request.occurrence.isEmpty, !request.targets.isEmpty, attempt.removed.isEmpty else { continue }
                let lift = Lift.planned(exercise, scheme: "\(request.targets.count) × \(request.routineReps ?? exercise.defaultReps)",
                                        weight: request.routineWeight, occurrenceID: request.occurrence)
                guard LiftHistory.verifiedReview(request, on: date, for: lift, allowProgram: true, now: now)?.qualified == true
                else { continue }
                // The verifier establishes one matching row per completed
                // ID within this lift. Check the entire store for duplicates
                // filed under a different lift and for competing claims.
                let completed = Set(attempt.done)
                guard request.targets.allSatisfy({ completed.contains($0.id) }),
                      !saved.contains(where: { $0.lift != name && $0.rowID.map(completed.contains) == true }),
                      !logs.contains(where: { other in
                          other.attempts?.contains(where: { claim in
                              if other.date == date && claim.request.occurrence == request.occurrence { return false }
                              return claim.request.targets.contains { completed.contains($0.id) } ||
                                  !completed.isDisjoint(with: claim.done) || !completed.isDisjoint(with: claim.extra) ||
                                  !completed.isDisjoint(with: claim.removed) || !completed.isDisjoint(with: claim.edited)
                          }) == true
                      }) else { continue }
                verified.formUnion(request.targets.map(\.id))
            }
            guard !verified.isEmpty else { continue }
            let best = rows.compactMap { row -> (value: Int, row: LoggedSet)? in
                guard row.eligibleForEstimate, let id = row.rowID, verified.contains(id),
                      compatible(row, with: exercise) else { return nil }
                guard row.weight <= 100_000, let value = SmartSets.estimatedMax(
                    weight: row.weight, reps: min(row.reps, row.repsRight ?? row.reps)) else { return nil }
                return (value, row)
            }.max { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value < rhs.value }
                if lhs.row.weight != rhs.row.weight { return lhs.row.weight < rhs.row.weight }
                return lhs.row.position > rhs.row.position
            }
            if let best { values.append(best) }
            if values.count == 3 { break }
        }
        // A correction can preserve row IDs while changing reps. Never
        // attach a fresh qualification to values from an older read.
        guard !values.isEmpty, named == LiftHistory.sets(for: name), saved == LiftHistory.all else { return nil }
        let latest = TrainingLog.logs
        guard latest.count == logs.count, zip(logs, latest).allSatisfy({ prior, current in
            prior.date == current.date && prior.sessionID == current.sessionID &&
            prior.finished == current.finished && prior.attempts == current.attempts
        }) else { return nil }
        values.sort { $0.value < $1.value }
        return values[(values.count - 1) / 2]
    }

    /// Raw history can only lower a return ceiling. It cannot authorize a step.
    static func returnCeiling(_ name: String, now: Date = .now) -> Int? {
        guard let exercise = ExerciseLibrary.named(name) else { return nil }
        let scoped = StationBook.requires(exercise.equipment.rawValue)
        // Filter before finding the latest visit. A future timestamp or a
        // different exercise reusing the name cannot hide a lower ceiling.
        let rows = LiftHistory.sets(for: name)
        guard !rows.isEmpty else { return nil }
        let invalid = Set(TrainingLog.logs.compactMap { marker -> Date? in
            guard let end = marker.finished, end < marker.date || end > now else { return nil }
            return marker.date
        })
        let eligible = rows.filter {
            $0.date <= now && !invalid.contains($0.date) && compatible($0, with: exercise) &&
                (!scoped || LiftHistory.committedForEstimate($0))
        }
        // The first completed row carries the request for the whole slot.
        // A temporary return must not be cut again after another break.
        // Keep a raw upper bound when there is no ordinary history at all.
        var temporary: [Date: Set<String>] = [:]
        for row in eligible where row.prescription?.temporary == true {
            if let occurrence = row.occurrence {
                temporary[row.date, default: []].insert(occurrence)
            }
        }
        let ordinary = eligible.filter { row in
            guard let occurrence = row.occurrence else { return row.prescription?.temporary != true }
            return temporary[row.date]?.contains(occurrence) != true
        }
        let history = ordinary.isEmpty ? eligible : ordinary
        guard let newest = history.map(\.date).max() else { return nil }
        let last = history.filter { $0.date == newest }
        let tracked = last.filter { $0.matchedTarget == true }
        return (tracked.isEmpty ? last : tracked).map(\.weight).filter { $0 > 0 }.max()
    }

    static func estimate(_ name: String) -> Int? {
        if let main = MainLift.allCases.first(where: { $0.exercise == name }) { return main.estimated }
        return recentEstimate(name)
    }

    /// Legacy scored loads have no independent copy in program storage.
    /// A unique matching receipt can expose a contradictory saved baseline.
    /// A manually set baseline has no score and is never matched this way.
    private static func contradictsLegacyScore(_ score: SlotMemory, exercise: Exercise, program: String) -> Bool {
        guard score.source == nil, let scored = score.scoredAt, score.hit || score.misses > 0 else { return false }
        let visits = TrainingLog.logs.filter { log in
            log.programID == program && log.date >= scored && TrainingLog.calendar.isDate(log.date, inSameDayAs: scored)
        }
        guard visits.count == 1, let attempts = visits.first?.attempts else { return false }
        let requests = attempts.map(\.request).filter {
            $0.program && $0.exerciseID == exercise.id && $0.stationID == score.stationID &&
                $0.displayUnit == score.loadUnit?.rawValue
        }
        guard requests.count == 1, let request = requests.first else { return false }
        if let targets = score.targets, request.targets.map({ $0.numbers.reps }) != targets { return true }
        return score.testedMax == nil && request.targets.contains { $0.numbers.weight != score.weight }
    }

    /// A score lives in the program store, separately from its workout.
    /// An edit, partial restore or competing claim can invalidate the step.
    /// Older scores lack the token. Require one matching program visit on
    /// the scored day, with the full request and actual reps still intact.
    static func scoreIsSupported(_ score: SlotMemory, exercise: Exercise, program: String, now: Date) -> Bool {
        guard let scored = score.scoredAt, let targets = score.targets,
              targets.count == score.reps.count, !targets.isEmpty else { return false }
        if let source = score.source, source.weight != score.weight || source.testedMax != score.testedMax {
            return false
        }
        let logs = TrainingLog.logs
        let candidates = logs.filter { log in
            if let source = score.source {
                return log.sessionID == source.session || log.programStartID == source.start
            }
            return log.programID == program && log.date >= scored &&
                TrainingLog.calendar.isDate(log.date, inSameDayAs: scored)
        }
        guard candidates.count == 1, let log = candidates.first,
              log.programID == program, let session = log.sessionID, let start = log.programStartID,
              let end = log.finished, scored <= log.date, log.date <= end, end <= now,
              let attempts = log.attempts else { return false }
        let matches = attempts.filter { attempt in
            guard attempt.request.program, attempt.request.exerciseID == exercise.id else { return false }
            if let source = score.source {
                return session == source.session && start == source.start &&
                    attempt.request.occurrence == source.occurrence
            }
            return true
        }
        guard matches.count == 1, let request = matches.first?.request,
              request.displayUnit == score.loadUnit?.rawValue, request.stationID == score.stationID,
              request.repStyle == score.repStyle,
              request.targets.map({ $0.numbers.reps }) == targets,
              request.targets.allSatisfy({ ($0.numbers.repsRight ?? $0.numbers.reps) == $0.numbers.reps }),
              score.testedMax != nil || request.targets.allSatisfy({ $0.numbers.weight == score.weight })
        else { return false }
        let lift = Lift.planned(exercise, scheme: "\(targets.count) × \(targets[0])",
                                weight: request.routineWeight, occurrenceID: request.occurrence)
        let rows = LiftHistory.sets(for: exercise.name)
        guard let review = LiftHistory.verifiedReview(request, on: log.date, for: lift, allowProgram: true, now: now),
              review.complete, review.qualified == score.hit else { return false }
        let performed = rows.filter { $0.date == log.date && $0.occurrence == request.occurrence }
        let reps = request.targets.compactMap { target -> Int? in
            guard let row = performed.first(where: { $0.rowID == target.id }) else { return nil }
            return min(row.reps, row.repsRight ?? row.reps)
        }
        if (score.repStyle?.kind == .total || score.repStyle?.kind == .paced) && (request.unilateral == true || score.sideRows != nil) {
            let sides = request.targets.compactMap { target -> Progression.Numbers? in
                guard let row = performed.first(where: { $0.rowID == target.id }) else { return nil }
                return .init(weight: row.weight, reps: row.reps, repsRight: row.repsRight)
            }
            guard sides == score.sideRows else { return false }
        }
        return reps == score.reps && rows == LiftHistory.sets(for: exercise.name) && logs == TrainingLog.logs
    }

    // MARK: The day

    /// The library lift a slot runs on with this kit: its own, else its
    /// stand-in, else none (the slot is left out).
    static func exercise(for slot: ProgramSlot, kit: ProgramKit) -> Exercise? {
        // Build 22: a slot that names its lift by kit.
        if let kits = slot.kits, slot.customID == nil {
            let columns: [[String]] = kit.machines ? [kits.gym, kits.dumbbells, kits.bands]
                : kit.dumbbells ? [kits.dumbbells, kits.bands] : [kits.bands]
            for name in columns.joined() {
                if let e = ExerciseLibrary.builtIn(name), kit.allows(e) { return e }
            }
            return nil
        }
        if let e = ExerciseLibrary.named(slot.lift), kit.allows(e),
           slot.customID == nil || slot.customID == e.id { return e }
        if let alt = slot.alt, let e = ExerciseLibrary.named(alt), kit.allows(e) { return e }
        return nil
    }

    /// The day's slots as your run has them: your edit of the day, else the program's.
    static func slots(_ plan: ProgramPlan, run: ProgramProgress) -> (day: ProgramDay, cursor: ProgramCursor)? {
        let rotation = plan.rotation(for: run)
        guard !rotation.isEmpty, (0..<Int.max).contains(run.done) else { return nil }
        let cursor = ProgramCursor(done: run.done, perWeek: run.perWeek, dayCount: rotation.count, weeks: plan.weeks)
        if let edited = run.edits["\(cursor.day)"] { return (edited, cursor) }
        var day = rotation[cursor.day]
        if run.program == "novice", run.foundations != true {
            for i in day.slots.indices { day.slots[i].sets = day.slots[i].lift == "Deadlift" ? 1 : 5 }
        }
        return (day, cursor)
    }

    /// The lift id a slot's lift gets: unique in the day, and it says which slot it was.
    static func liftID(_ e: Exercise, slot: Int) -> String { "\(e.id)-p\(slot)" }

    /// The slot a program lift came from, or nil for any other lift.
    static func slotIndex(_ id: String) -> Int? {
        guard let r = id.range(of: "-p", options: .backwards) else { return nil }
        return Int(id[r.upperBound...])
    }

    static func day(_ plan: ProgramPlan, run: ProgramProgress, inputs: Inputs) -> ProgramDayPlan? {
        guard inputs.liveKit else { return buildDay(plan, run: run, inputs: inputs) }
        // All slots must refer to the same workout rows and receipts.
        return LiftHistory.withSnapshot {
            buildDay(plan, run: run, inputs: inputs).map { [$0] } ?? []
        }.first
    }

    /// An unfinished workout leaves the previous program score intact.
    /// Show the interruption before reusing it. A lower actual weight or a
    /// changed request prevents an automatic return to the higher offer.
    private static func interveningVisit(_ p: Prescribed, lift: Lift, run: ProgramProgress) -> (note: String, hold: Bool)? {
        guard !p.eased, p.recheck != true, p.progressReason != nil,
              let score = run.memory[p.key], score.hit, let earned = score.scoredAt,
              let source = score.source, source.key == p.key else { return nil }
        let later = TrainingLog.logs.filter { log in
            log.programID == run.program && log.sessionID != source.session && log.date > earned &&
                log.attempts?.contains(where: { $0.request.rangeKey == p.historyKey && $0.request.exerciseID == lift.exerciseID }) == true
        }
        guard let log = later.max(by: { $0.date < $1.date }),
              let attempt = log.attempts?.first(where: { $0.request.rangeKey == p.historyKey && $0.request.exerciseID == lift.exerciseID })
        else { return nil }
        let request = attempt.request
        let old = earned.formatted(date: .abbreviated, time: .omitted)
        let recent = log.date.formatted(date: .abbreviated, time: .omitted)
        let planned = request.targets.map(\.id)
        let rows = LiftHistory.sets(for: lift.name).filter {
            $0.date == log.date && $0.occurrence == request.occurrence && $0.dropOf == nil &&
                $0.rowID.map(planned.contains) == true
        }
        let changed = rows.contains { row in
            request.targets.first(where: { $0.id == row.rowID })?.numbers.weight != row.weight
        }
        let count = "\(rows.count) of \(planned.count) sets logged on \(recent)." +
            (changed ? " The weight differed from the plan." : "")
        guard !request.temporary, request.stopped != true, !rows.isEmpty, rows.count < planned.count,
              !lift.unilateral, request.targets.map({ $0.numbers.reps }) == p.reps,
              request.targets.allSatisfy({ $0.numbers.weight == p.weight }),
              rows.allSatisfy({ $0.weight == p.weight }) else {
            return ("\(count) Review the step earned on \(old) before increasing.", true)
        }
        return ("\(count) Review the target from \(old) before retrying. \(retryNote)", false)
    }

    private static func buildDay(_ plan: ProgramPlan, run: ProgramProgress, inputs: Inputs) -> ProgramDayPlan? {
        guard let found = slots(plan, run: run) else { return nil }
        var inputs = inputs
        inputs.evaluationDate = inputs.now
        let day = found.day, cursor = found.cursor
        let deload = plan.block && (cursor.week == (plan.weeks ?? 0) - 1)
        var items: [TodayWorkout.Item] = []
        var asked: [Prescribed] = []
        var ids: [Int: String] = [:]
        var omitted: [String] = []
        let counts = plan.block ? blockDaySets(day.slots, week: cursor.week, deload: deload) : []
        let gentle = run.gentle == true && cursor.totalWeek < FullBodyRules.gentleWeeks
        for (k, written) in day.slots.enumerated() {
            guard written.usableCounts, let first = exercise(for: written, kit: inputs.kit) else {
                omitted.append(written.lift)
                continue
            }
            // Build 22: a body-weight slot's rung, then its sets and reps for this lifter.
            let step = rung(written, start: first, run: run, kit: inputs.kit, goal: inputs.goal, gentle: gentle)
            let e = step.exercise
            let slot = resolved(written, exercise: e, goal: inputs.goal, gentle: gentle)
            let count = counts.indices.contains(k) ? counts[k] : nil
            var made = prescribe(slot, index: k, e, run: run, cursor: cursor, block: plan.block, deload: deload, inputs: inputs,
                                 count: count)
            if inputs.liveKit, let first = made.sets.first, !made.asked.eased {
                var context = Lift.planned(e, scheme: "\(made.sets.count) × \(first.reps)", weight: first.weight,
                                           occurrenceID: liftID(e, slot: k))
                context.repStyle = slot.repStyle
                let proposed = made.sets.map { Progression.Numbers(weight: $0.weight, reps: $0.reps,
                                                                 repsRight: e.unilateral ? $0.reps : nil) }
                if let held = LiftHistory.stationHold(for: context, proposed: proposed,
                                                      kit: Progression.kit(for: e.equipment, liftID: e.id), now: inputs.now) {
                    // Keep the original score intact while the user reviews
                    // this station. A reduced prefill is temporary work.
                    made.asked.weights = held.sets.map(\.weight)
                    made.asked.weight = held.sets.map(\.weight).max() ?? 0
                    made.asked.eased = true
                    made.asked.contextReview = held.reason
                    made.asked.progressReason = nil
                    made = Made(sets: held.sets.map { .init(weight: $0.weight, reps: $0.reps) }, asked: made.asked)
                } else if let review = LiftHistory.reviewContext(for: context, baseline: nil, proposed: proposed,
                                                          now: inputs.now, programID: run.program, programKey: made.asked.historyKey) {
                    // Rebuild with increases suspended. Preserve the saved score
                    // and show the recent actual separately from the request.
                    made = prescribe(slot, index: k, e, run: run, cursor: cursor, block: plan.block, deload: deload,
                                     inputs: inputs, contextReview: review, count: count)
                } else if let visit = interveningVisit(made.asked, lift: context, run: run) {
                    if visit.hold {
                        made = prescribe(slot, index: k, e, run: run, cursor: cursor, block: plan.block, deload: deload,
                                         inputs: inputs, contextReview: visit.note, count: count)
                    } else {
                        made.asked.progressReason = visit.note
                    }
                }
            }
            made.asked.ladder = step.note
            guard !made.sets.isEmpty else { omitted.append(e.name); continue }
            let id = liftID(e, slot: k)
            guard !ids.values.contains(id) else { continue }
            let top = made.sets.map(\.weight).max() ?? 0
            let test = made.asked.testSet.flatMap { made.sets.indices.contains($0) ? $0 : nil }
            let reps = test.map { made.sets[$0].reps } ?? made.sets.last(where: { $0.weight == top })?.reps ?? e.defaultReps
            var lift = Lift.planned(e, scheme: "\(made.sets.count) × \(reps)", weight: top)
                .programmed(id: id, name: e.name, sets: made.sets.count, reps: reps, today: top, rest: slot.rest)
            lift.repStyle = slot.repStyle
            lift.restOrigin = slot.restOrigin
            items.append(TodayWorkout.Item(lift: lift, sets: made.sets, topSetIndex: test))
            asked.append(made.asked)
            ids[k] = id
        }
        let groups = supersets(day.slots, ids: ids)
        var notes = [note(plan, cursor: cursor, deload: deload)].compactMap { $0 }
        if !omitted.isEmpty {
            notes.append("Unavailable today · \(omitted.joined(separator: ", ")). Check equipment or edit the day.")
        }
        if asked.contains(where: { $0.recheck == true }) {
            notes.append("Repeat before increasing after a break, a setup change or a workout we can’t verify.")
        }
        if asked.contains(where: { $0.reviewLoad == true }) {
            notes.append("Equipment or units changed. Check the load before lifting.")
        }
        if asked.contains(where: { $0.provisional == true }) {
            notes.append("Starting weights are suggestions. Try an easy set, use less or skip.")
        }
        for (slot, item) in zip(asked, items) {
            if let old = slot.replaces { notes.append("\(item.lift.name) replaces \(old).") }
            if slot.previousMiss != nil || slot.contextReview != nil, let message = coachingLine(slot) {
                notes.append("\(item.lift.name) · \(message)")
            }
        }
        if asked.contains(where: { $0.stationKit != nil && $0.stationID == nil }) {
            notes.append("Choose a machine to track progress. Unassigned sets stay in your log.")
        }
        return ProgramDayPlan(name: day.name, items: items, pairs: groups.pairs, pairRest: groups.rest, cursor: cursor,
                              deload: deload, note: notes.isEmpty ? nil : notes.joined(separator: " "), readiness: inputs.readiness,
                              open: OpenDay(session: run.done, slots: asked, preview: ProgramStartPreview(
                                run: ProgramPreview(run, live: inputs.liveKit), slots: asked, evaluatedAt: inputs.now)),
                              comeback: inputs.comeback)
    }

    /// Neighbouring slots that share a pair number, both in today's day,
    /// two at a time. Rest after both is the second slot's.
    private static func supersets(_ slots: [ProgramSlot], ids: [Int: String]) -> (pairs: [String: String], rest: [String: Int]) {
        var pairs: [String: String] = [:]
        var rest: [String: Int] = [:]
        var k = 0
        while k + 1 < slots.count {
            if let p = slots[k].pair, slots[k + 1].pair == p, let a = ids[k], let b = ids[k + 1] {
                pairs[a] = b
                rest[a] = max(15, slots[k + 1].rest)
                k += 2
            } else {
                k += 1
            }
        }
        return (pairs, rest)
    }

    /// Effort is optional. Neither reps nor a modelled load predicts how
    /// many more repetitions an individual could have completed.
    private static func note(_ plan: ProgramPlan, cursor: ProgramCursor, deload: Bool) -> String? {
        guard plan.block else { return nil }
        return deload ? "Lighter week. Keep sets easy." : "Choose a manageable effort. Stop before forcing a rep."
    }

    static func coachingLine(_ p: Prescribed) -> String? {
        // Build 22: a rung change, the band to use and how to log a hold come first.
        let lead = [p.ladder, p.band.map { BandLevel.instruction($0) }, p.timed == true ? FullBodyRules.holdNote : nil]
            .compactMap { $0 }
        let line = baseLine(p)
        guard !lead.isEmpty else { return line }
        return (lead + [line].compactMap { $0 }).joined(separator: " ")
    }

    /// How a caution ends that leaves the target with the lifter.
    private static let retryNote = "Adjust or skip as needed."
    private static let easySetNote = "Try an easy set. Go lighter or skip if needed."

    /// The part of `coachingLine` that asks for care before the lift: a
    /// setup to check, targets that are only temporary, a
    /// weight to repeat, the last miss, a first weight to feel out. Nil when
    /// the engine only gives its reason. Home's coach puts this before its
    /// own words (`HomeCoachWords`). `lighterWeek`: a block's lighter week
    /// eases every lift, which its own sentence says. A machine not assigned
    /// yet isn't one: it would hold on any day with a cable, so it stays in
    /// Why, and what else the lift has to say still counts.
    static func warning(_ asked: Prescribed, lighterWeek: Bool = false) -> String? {
        var p = asked
        p.stationKit = nil
        if p.contextReview != nil || p.reviewLoad == true { return baseLine(p) }
        if p.eased { return lighterWeek ? nil : baseLine(p) }
        if p.recheck == true { return baseLine(p) }
        // Without the step down beside it, which names the weights.
        if let miss = p.previousMiss { return miss }
        // A workout left part way since the step was earned.
        if let reason = p.progressReason, reason.hasSuffix(retryNote) { return reason }
        if p.repStyle == nil, p.provisional == true { return easySetNote }
        return nil
    }

    private static func baseLine(_ p: Prescribed) -> String? {
        if p.stationKit != nil && p.stationID == nil { return "Unassigned machine. Log only." }
        if let review = p.contextReview { return review }
        if p.reviewLoad == true { return "Setup changed. Check the load or skip." }
        if p.eased { return "Temporary targets. No progression today." }
        if p.recheck == true { return p.rotationReview ?? "Repeat before increasing. \(retryNote)" }
        if let miss = p.previousMiss { return p.progressReason.map { $0 + " " + miss } ?? miss }
        if let style = p.repStyle { return p.progressReason ?? style.summary }
        if p.provisional == true { return easySetNote }
        if let reason = p.progressReason { return reason }
        if let replaced = p.replaces { return "In place of \(replaced). Check this lift’s own target." }
        if p.testSet != nil { return "Extra reps are optional. Stop before forcing a rep." }
        return nil
    }

    /// Build 22: a slot's sets and rep range for this lifter, for a slot that
    /// names its lift by kit or follows the goal (Full Body). A body-weight
    /// lift runs `FullBodyRules.bodyweightLower` (legs and hips) or
    /// `bodyweightUpper`, a timed hold `holdSeconds`, a main lift the goal's
    /// range; the gentle start runs `gentleSets` sets of `gentleRange`. A
    /// rule the lifter edited keeps its own.
    static func resolved(_ slot: ProgramSlot, exercise e: Exercise, goal: Int?, gentle: Bool) -> ProgramSlot {
        guard slot.kits != nil || slot.profile != nil, slot.repStyle == nil, slot.restoredRule == nil,
              case .range(let low, let high) = slot.scheme else { return slot }
        var range = (low: low, high: high)
        var s = slot
        let timed = FullBodyRules.timedLifts.contains(e.name)
        if timed {
            range = FullBodyRules.holdSeconds
        } else if e.equipment == .bodyweight {
            range = isLower(e) ? FullBodyRules.bodyweightLower : FullBodyRules.bodyweightUpper
        } else if slot.profile == .main, let goal {
            range = FullBodyRules.mainRange(goal: goal)
        }
        if gentle && !timed {
            range = FullBodyRules.gentleRange
            s.sets = min(s.sets, FullBodyRules.gentleSets)
        }
        s.scheme = .range(low: range.low, high: range.high)
        return s
    }

    /// Build 22: the rung a kit-column slot is on. A body-weight lift on a
    /// ladder (`ProgramLadders`) moves to the next rung once every set of a
    /// scored visit reached the top of its range, unless the next rung has
    /// since had `ProgramLadders.backAfter` visits in a row with every set
    /// under its range: then the slot stays on (goes back to) this rung.
    /// `note` says why, on the first visit after a change.
    static func rung(_ slot: ProgramSlot, start e: Exercise, run: ProgramProgress, kit: ProgramKit,
                     goal: Int?, gentle: Bool) -> (exercise: Exercise, note: String?) {
        guard slot.kits != nil, slot.repStyle == nil, slot.restoredRule == nil else { return (e, nil) }
        var current = e
        var note: String?
        for _ in 0..<8 {
            guard let name = ProgramLadders.next(after: current.name), let next = ExerciseLibrary.builtIn(name),
                  kit.allows(next), let earned = graduated(slot, exercise: current, run: run, goal: goal) else { break }
            let ahead = resolved(slot, exercise: next, goal: goal, gentle: gentle)
            let there = run.memory[ahead.key(next.name)]?.comparable
            if let there, (there.belowRange ?? 0) >= ProgramLadders.backAfter, let failed = there.scoredAt, failed >= earned {
                note = "Back to \(current.name): \(ProgramLadders.backAfter) visits under the range on \(next.name)."
                break
            }
            note = there == nil ? "Every set reached the top on \(current.name). Now \(next.name)." : nil
            current = next
        }
        return (current, note)
    }

    /// When a rung was finished: a scored visit with every set at the top of
    /// its range, at the usual or the gentle-start range. Nil when not yet.
    private static func graduated(_ slot: ProgramSlot, exercise e: Exercise, run: ProgramProgress, goal: Int?) -> Date? {
        for gentle in [false, true] {
            let s = resolved(slot, exercise: e, goal: goal, gentle: gentle)
            guard case .range(_, let high) = s.scheme, let m = run.memory[s.key(e.name)]?.comparable,
                  m.hit, !m.reps.isEmpty, m.reps.allSatisfy({ $0 >= high }), let date = m.scoredAt else { continue }
            return date
        }
        return nil
    }

    private static func lastMiss(_ m: SlotMemory?) -> String? {
        guard let m, m.misses > 0, let requested = m.retry, requested.count == m.reps.count else { return nil }
        let deficits = zip(m.reps, requested).enumerated().compactMap { index, pair in
            pair.0 < pair.1 ? "set \(index + 1) was \(pair.0) of \(pair.1)" : nil
        }
        guard !deficits.isEmpty else { return nil }
        let prefix = m.misses > 1 ? "Last of \(m.misses) misses" : "Last miss"
        return "\(prefix) · \(deficits.joined(separator: ", ")). Adjust or retry."
    }

    private static func progressReason(_ old: SlotMemory?, request p: Prescribed, block: Bool) -> String? {
        guard p.recheck != true, !p.eased, let old else { return nil }
        // Build 21: a weight taken from the lifter's own sets says so.
        if let from = old.adoptedFrom, old.reps.isEmpty, let unit = p.loadUnit {
            let start = "Starting from the \(Units.text(from, unit)) you lifted last time"
            if let tm = p.trainingMax { return "\(start): training max \(Units.text(tm, unit))." }
            return start + "."
        }
        if block && old.planned > 0 && p.reps.count > old.planned {
            return "The block adds sets · \(old.planned) → \(p.reps.count). Keep the same weight."
        }
        guard let unit = p.loadUnit else { return nil }
        // Build 22: a band reads as its level, never as pounds.
        func shown(_ w: Int) -> String { p.band != nil ? BandLevel.text(w) : Units.text(w, unit) }
        if old.misses > 0 {
            let change = "\(shown(old.weight)) → \(shown(p.weight))"
            if p.kind == .tier, old.stage != p.stage {
                let load = old.weight == p.weight ? "Keep the same weight." : change + "."
                return "After \(old.misses) misses, try stage \(p.stage + 1). \(load)"
            }
            if p.kind != .none, p.weight < old.weight {
                let n = p.kind == .range ? old.belowRange ?? old.misses : old.misses
                return "After \(n) misses, try \(change)."
            }
        }
        guard old.hit else { return nil }
        if let tested = old.testedMax, let tm = p.trainingMax, tm > tested {
            return "Completed the test. Training max \(Units.text(tested, unit)) → \(Units.text(tm, unit))."
        }
        guard p.kind != .none, p.kind != .trainingMax else { return nil }
        if p.weight > old.weight {
            return "All targets met · \(shown(old.weight)) → \(shown(p.weight))."
        }
        if let targets = old.targets, zip(p.reps, targets).contains(where: { $0 > $1 }) {
            return "All targets met. Build reps at the same weight."
        }
        return "All targets met. Repeat within the available steps and rep range."
    }

    // Only review a fully supported achievement. This never clears recheck,
    // changes a prescription or infers that a fortnightly schedule exists.
    static func rotationGap(since date: Date, occurrence: String, now: Date) -> Int? {
        let cal = TrainingLog.calendar
        let first = cal.startOfDay(for: date), today = cal.startOfDay(for: now)
        guard let gap = cal.dateComponents([.day], from: first, to: today).day,
              (14...28).contains(gap) else { return nil }
        let visits = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
            .filter { $0.date > date && $0.finished != nil }.sorted { $0.date < $1.date }
        var previous = first
        for visit in visits {
            guard let attempts = visit.attempts, !attempts.contains(where: {
                $0.request.occurrence == occurrence
            }) else { return nil }
            guard attempts.contains(where: { !$0.skipped && !$0.done.isEmpty }) else { continue }
            let next = cal.startOfDay(for: visit.date)
            guard (cal.dateComponents([.day], from: previous, to: next).day ?? 14) < TrainingLog.returnDays
                else { return nil }
            previous = next
        }
        guard previous > first, (cal.dateComponents([.day], from: previous, to: today).day ?? 14)
                < TrainingLog.returnDays else { return nil }
        return gap
    }

    static func needsRecheck(since date: Date?, now: Date) -> Bool {
        guard let date else { return false }
        guard date <= now else { return true }
        let cal = TrainingLog.calendar
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: now)).day
        return !(0..<TrainingLog.returnDays).contains(days ?? TrainingLog.returnDays)
    }

    /// Build 21: a scored lift repeats before increasing after a break counted
    /// from the last workout of any kind (`BreakRule`). With no last workout
    /// this is the lift's own gap, as `needsRecheck(since:now:)`.
    static func needsRecheck(since date: Date?, now: Date, lastWorkout: Date?) -> Bool {
        guard let date else { return false }
        guard date <= now else { return true }
        let cal = TrainingLog.calendar
        func days(_ from: Date) -> Int? {
            cal.dateComponents([.day], from: cal.startOfDay(for: from), to: cal.startOfDay(for: now)).day
        }
        guard let lift = days(date) else { return true }
        let latest = lastWorkout.flatMap { $0 <= now ? max($0, date) : nil }
        return BreakRule.holds(liftGap: lift, sinceAnyWorkout: latest.flatMap(days))
    }

    /// A block's sets for a week: about 1.3, 1.6 then 2 times the first
    /// week's, and the first week's again on the lighter week.
    static func blockSets(_ base: Int, week: Int, deload: Bool) -> Int {
        guard !deload else { return base }
        let scale: [Double] = [1, 1.3, 1.6, 2]
        return max(1, Int((Double(base) * scale[min(3, max(0, week))]).rounded()))
    }

    /// Build 22: the most sets a block day asks for (Hypertrophy Block's
    /// fourth week was 24 sets on its upper and full-body days).
    static let blockDayCap = 20
    /// Build 22: the block always counts a lighter week of seven days.
    static let lighterWeekDays = 7

    /// Build 22: each slot's sets on a block day, `blockSets` capped at
    /// `blockDayCap` for the day. Over the cap, one set comes off at a time
    /// from the last slot backwards, never under a slot's first-week sets;
    /// a set count the lifter chose (`fixedVolume`) is never changed.
    static func blockDaySets(_ slots: [ProgramSlot], week: Int, deload: Bool) -> [Int] {
        var counts = slots.map { $0.fixedVolume == true ? $0.sets : blockSets($0.sets, week: week, deload: deload) }
        guard !deload, !counts.isEmpty else { return counts }
        let floors = slots.map { $0.fixedVolume == true ? $0.sets : max(1, $0.sets) }
        var i = counts.count - 1
        var unchanged = 0
        while counts.reduce(0, +) > blockDayCap, unchanged < counts.count {
            if counts[i] > floors[i] {
                counts[i] -= 1
                unchanged = 0
            } else {
                unchanged += 1
            }
            i = i == 0 ? counts.count - 1 : i - 1
        }
        return counts
    }

    private struct Made {
        let sets: [TodayWorkout.PlannedSet]
        var asked: Prescribed
    }

    /// Check the final selectable mark. A legal heavy-day increase can round
    /// to more than ten percent on a volume or light day. Earlier same-role
    /// requests can only constrain the result, never authorize an increase.
    static func weeklyLoad(previous: Int, candidate: Int, unit: WeightUnit, firstStep: Int? = nil) -> Int {
        if candidate <= previous { return candidate }
        return Progression.withinCap(from: previous, to: candidate, unit: unit, firstStep: firstStep) ? candidate : previous
    }

    private static func weeklyLimit(_ role: ProgramScheme.WeekDay, key: String, exercise e: Exercise,
                                    slot: Int, program: String, inputs: Inputs, candidate: Int,
                                    hold: Bool) -> Int? {
        guard inputs.liveKit else { return candidate }
        let historyKey = key + "|day:" + role.rawValue
        let occurrence = liftID(e, slot: slot)
        let visits = TrainingLog.logs.compactMap { log -> (Date, LiftPrescription)? in
            guard log.programID == program, let request = log.attempts?.first(where: {
                $0.request.rangeKey == historyKey && $0.request.occurrence == occurrence &&
                $0.request.exerciseID == e.id && !$0.request.temporary
            })?.request else { return nil }
            return (log.date, request)
        }
        guard let latest = visits.max(by: { $0.0 < $1.0 }) else { return candidate }
        let request = latest.1
        guard latest.0 <= inputs.now, visits.filter({ $0.0 == latest.0 }).count == 1,
              request.displayUnit == inputs.unit.rawValue, request.hasCurrentStation,
              let prior = request.targets.first?.numbers.weight, (1...100_000).contains(prior),
              request.targets.allSatisfy({ $0.numbers.weight == prior }) else { return nil }
        let limit = weeklyLoad(previous: prior, candidate: candidate, unit: inputs.unit,
                               firstStep: firstStep(prior, e, inputs))
        guard candidate > prior else { return candidate }
        let lift = Lift.planned(e, scheme: "\(request.targets.count) × 5", weight: prior, occurrenceID: occurrence)
        if !hold, limit == candidate, request.stopped != true,
           LiftHistory.verifiedReview(request, on: latest.0, for: lift, allowProgram: true,
                                      now: inputs.now)?.qualified == true {
            return candidate
        }
        return available(atMost: prior, exercise: e, inputs)
    }

    // swiftlint:disable:next function_body_length
    /// `count`: a block day's set count for this slot (`blockDaySets`).
    private static func prescribe(_ slot: ProgramSlot, index k: Int, _ e: Exercise, run: ProgramProgress, cursor: ProgramCursor,
                                  block: Bool, deload: Bool, inputs: Inputs, contextReview: String? = nil,
                                  count: Int? = nil) -> Made {
        // A custom name can be reused after deletion. Old unscoped memory
        // remains on disk, but cannot authorize a step for a new definition.
        // Assistance is not added load. Unsupported edited schemes cannot
        // use positive-load steps, percentage cuts or tests on a help pin.
        if e.equipment == .assisted {
            guard case .range = slot.scheme else {
                return Made(sets: [], asked: Prescribed(slot: k, key: "", kind: .none, weight: 0, reps: []))
            }
        }
        let kit = e.equipment.rawValue
        let scoped = StationBook.requires(kit)
        let station: UUID?
        if !scoped { station = nil }
        else if let lookup = inputs.stationID { station = lookup(kit, e.id) }
        else { station = StationBook.currentID(kit: kit, exerciseID: e.id) }
        let baseKey = slot.key(e.name) + (e.isCustom ? "|custom:" + e.id : "")
        let key = baseKey + (station.map { "|station:" + $0.uuidString } ?? "")
        // A damaged scored load is unsafe even as a baseline. In particular
        // a forged testedMax must not exempt a straight-set score from its
        // load check. Preserve the run on disk and withhold just this slot.
        if let raw = run.memory[key] {
            let ladder: Bool
            if case .ladder = slot.scheme { ladder = true } else { ladder = false }
            let damaged = raw.source.map {
                $0.key != key || $0.weight != raw.weight || $0.testedMax != raw.testedMax ||
                    ($0.targets != nil && $0.targets != raw.targets)
            } ?? false
            let retryInvalid = raw.retry.map { retry in
                raw.hit || (raw.targets != nil && raw.targets != retry)
            } ?? false
            let loads = 0...100_000
            guard !damaged, !retryInvalid,
                  !inputs.liveKit || !contradictsLegacyScore(raw, exercise: e, program: run.program),
                  loads.contains(raw.weight), raw.testedMax.map(loads.contains) ?? true,
                  ladder || raw.testedMax == nil,
                  // Build 22: a failed set is scored with 0 reps.
                  raw.reps.allSatisfy({ (0...9999).contains($0) }),
                  [raw.retry ?? [], raw.targets ?? []].allSatisfy({ list in
                      list.allSatisfy { (1...9999).contains($0) }
                  }) else {
                return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
            }
            if case .range(let low, let high) = slot.scheme,
               (raw.retry ?? []).contains(where: { !((slot.repStyle?.low ?? low)...(slot.repStyle?.high ?? high)).contains($0) }) {
                return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
            }
        }
        var memory = run.memory[key]?.comparable
        if (scoped && station == nil) || memory?.stationID != station { memory = nil }
        // Legacy slots and changed units may retain a baseline, never a
        // progression step or miss count. A fresh matched visit rebinds it.
        let priorSetupChanged = memory.map {
            ($0.bar != nil && $0.bar != inputs.configuredBar) || ($0.plates != nil && $0.plates != inputs.barPlates)
        } ?? false
        let reviewLoad = priorSetupChanged || memory.map { $0.weight > 0 && $0.loadUnit != inputs.unit } == true
        // Before dated scores, a saved baseline could outlive a break.
        // Undated hits and misses hold until a new comparable visit.
        let undated = memory.map { $0.scoredAt == nil && ($0.hit || $0.misses > 0) } ?? false
        // Build 22: a block's lighter week is not a break. On the first week of
        // a later block its seven days come off the gap before the break rule.
        let since: Date? = memory?.scoredAt.map { (date: Date) -> Date in
            guard block, cursor.week == 0, cursor.cycle > 1,
                  let shifted = TrainingLog.calendar.date(byAdding: .day, value: Self.lighterWeekDays, to: date) else { return date }
            return min(shifted, max(date, inputs.now))
        }
        let expired = needsRecheck(since: since, now: inputs.now, lastWorkout: inputs.lastWorkout(inputs.now))
        let unsupported = inputs.liveKit && !reviewLoad && !undated && memory.map {
            ($0.hit || $0.misses > 0) && !scoreIsSupported($0, exercise: e, program: run.program, now: inputs.now)
        } == true
        let recheck = reviewLoad || undated || expired || unsupported || contextReview != nil
        if reviewLoad, let old = memory {
            memory = SlotMemory(weight: old.testedMax ?? old.weight, reps: [], hit: false, stage: old.stage,
                                loadUnit: inputs.unit, stationID: station)
        }
        if let old = memory {
            let countMatters: Bool
            switch slot.scheme {
            case .range, .fixed, .week(.record): countMatters = true
            default: countMatters = false
            }
            // An edited set count cannot inherit a hit or a pending cut.
            // Build 22: a kit-column slot (Full Body) shares a lift's memory
            // with another slot of a different set count (a rung on one day
            // is the main lift on another); it keeps it.
            if countMatters && old.planned > 0 && (old.baseSets ?? old.planned) != slot.sets && slot.kits == nil {
                memory = SlotMemory(weight: old.weight, reps: [], hit: false, loadUnit: inputs.unit, stationID: station)
            }
            if e.equipment == .cable || e.equipment == .machine {
                let step = inputs.unit == .kg ? inputs.kiloStack(e.equipment) : Double(inputs.stack(e.equipment))
                guard let pin = Progression.pinAtOrBelow(old.weight, step: step, unit: inputs.unit) else {
                    return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
                }
                if pin != old.weight {
                    // Re-establish a baseline on the current grid. Never carry
                    // the former machine's earned step or miss count across.
                    memory = SlotMemory(weight: pin, reps: [], hit: false, loadUnit: inputs.unit, stationID: station)
                }
            }
        }
        let lower = isLower(e)
        let returning = (1...100).contains(inputs.comeback)
        let missingPair = e.equipment == .dumbbell && memory.map { !inputs.rack.owns($0.weight) } == true
        let changedBar = e.equipment == .barbell && !key.hasPrefix("tm|") && memory.map {
            !inputs.barCanLoad($0.weight) || snap($0.weight, e, inputs) != $0.weight
        } == true
        let eased = deload || inputs.readiness != .green || returning || missingPair || changedBar
        let hold = eased || recheck
        let previousMiss = unsupported || slot.repStyle != nil ? nil : lastMiss(memory)
        // A temporary workout never consumes a pending reset. After a gap,
        // first repeat the ordinary targets and score that visit afresh.
        if hold { memory?.misses = 0 }
        if let saved = memory?.weight, missingPair || changedBar {
            guard let adjusted = available(atMost: saved, exercise: e, inputs) else {
                return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
            }
            memory?.weight = adjusted
        }
        let incrementSize = increment(slot.inc > 0 ? slot.inc : (lower ? 10 : 5), inputs)
        let inc = memory.map { m in
            guard !hold, m.hit else { return 0 }
            for delta in [incrementSize, increment(5, inputs)] {
                let next = snap(m.weight + delta, e, inputs)
                if e.equipment == .barbell && !inputs.barCanLoad(next) { continue }
                if permitted(from: m.weight, to: next, e, inputs) { return next - m.weight }
            }
            return 0
        } ?? 0
        var sets: [TodayWorkout.PlannedSet]
        var kind: Prescribed.Kind = .none
        var stage = 0
        var tm: Int?
        var test: Int?
        var weeklyBase: Int?
        var weeklyReview: String?
        var rangeLow: Int?
        var styleReason: String?
        switch slot.scheme {
        case .range(let low, let high):
            kind = .range
            let low = slot.repStyle?.low ?? low
            rangeLow = low
            let n = block && slot.fixedVolume != true
                ? (count ?? blockSets(slot.sets, week: cursor.week, deload: deload)) : slot.sets
            var weight: Int
            var reps: [Int]
            if let m = memory, let style = slot.repStyle {
                guard let decision = styledDecision(style, memory: m, exercise: e, count: n, inputs: inputs,
                                                    hold: hold || (m.planned > 0 && m.planned != n)),
                      let first = decision.sets.first else {
                    return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
                }
                weight = first.weight
                reps = decision.sets.map(\.reps)
                styleReason = decision.reason
                if let date = m.scoredAt, let why = styleReason {
                    styleReason = "\(date.formatted(date: .abbreviated, time: .omitted)) · \(why)"
                }
            } else if let m = memory {
                // Adding sets in a block is itself a progression. Do not
                // simultaneously add weight or reps on the previous sets.
                let moreSets = block && m.planned > 0 && n > m.planned
                let repeatTarget = hold || moreSets
                let r = ProgramRules.doubleProgression(weight: m.weight, reps: m.reps, planned: m.planned, sets: n,
                                                       low: low, high: high, heavier: repeatTarget || !m.hit ? nil : heavier(m.weight, e, inc: 0, inputs),
                                                       lighter: repeatTarget || e.equipment == .assisted ? nil : lighterStep(m.weight, e, inputs),
                                                       misses: m.belowRange ?? m.misses, unit: inputs.unit,
                                                       firstStep: firstStep(m.weight, e, inputs))
                weight = r.weight
                // Build 22: a set the block adds starts at the current rep
                // target (the last set's), not at the bottom of the range.
                func added(_ list: [Int]) -> Int { moreSets ? min(high, max(low, list.last ?? low)) : low }
                if let retry = m.retry, (m.belowRange ?? m.misses) < 3 || weight == m.weight {
                    reps = (0..<n).map { retry.indices.contains($0) ? retry[$0] : added(retry) }
                } else if repeatTarget || !m.hit {
                    let last = m.targets ?? (m.hit ? m.reps : [])
                    reps = (0..<n).map { last.indices.contains($0) ? min(high, max(low, last[$0])) : added(last) }
                } else {
                    reps = r.reps
                }
            } else {
                weight = start(e, reps: low + 2, inputs)
                reps = slot.repStyle?.startReps(count: n) ?? Array(repeating: low, count: n)
            }
            if deload {
                if !returning && e.equipment != .assisted { weight = lighterStep(weight, e, inputs) ?? weight }
                reps = Array(repeating: low, count: n)
            }
            sets = reps.map { TodayWorkout.PlannedSet(weight: weight, reps: $0) }
        case .fixed(let reps):
            kind = .linear
            let weight = memory.map {
                snap(ProgramRules.linear($0, inc: inc, limit: 3, firstStep: $0.loadUnit == inputs.unit ? firstStep($0.weight, e, inputs) : nil), e, inputs)
            } ?? start(e, reps: reps + 4, inputs)
            sets = Array(repeating: TodayWorkout.PlannedSet(weight: weight, reps: reps), count: max(1, slot.sets))
        case .tier(let t):
            kind = .tier
            let stages = ProgramRules.stages(t)
            let next = memory.map { ProgramRules.tier($0, count: stages.count, inc: inc, firstStep: $0.loadUnit == inputs.unit ? firstStep($0.weight, e, inputs) : nil) }
                ?? (stage: 0, weight: start(e, reps: t == 1 ? 7 : 14, inputs))
            guard next.weight > 0 else {
                return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
            }
            stage = next.stage
            let weight = snap(next.weight, e, inputs)
            let s = stages[stage]
            let extras = !hold && memory != nil && t == 1
            sets = (0..<s.sets).map { i in
                TodayWorkout.PlannedSet(weight: weight, reps: s.reps, allOut: extras && i == s.sets - 1)
            }
        case .week(let d):
            let best = memory?.weight ?? start(e, reps: 6, inputs)
            guard best > 0 else {
                return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
            }
            weeklyBase = best
            let weight: Int
            switch d {
            case .record:
                kind = .record
                weight = memory.map {
                    snap(ProgramRules.linear($0, inc: inc, limit: 2, firstStep: $0.loadUnit == inputs.unit ? firstStep($0.weight, e, inputs) : nil), e, inputs)
                } ?? best
            case .volume:
                weight = snap(ProgramMath.round(Double(best) * 0.9, step: 5, unit: inputs.unit), e, inputs)
            case .light:
                weight = snap(ProgramMath.round(Double(best) * 0.72, step: 5, unit: inputs.unit), e, inputs)
            }
            guard let checked = weeklyLimit(d, key: key, exercise: e, slot: k, program: run.program,
                                            inputs: inputs, candidate: weight, hold: hold) else {
                return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
            }
            if checked != weight {
                weeklyReview = "Keep \(Units.text(checked, inputs.unit)) for the \(d.rawValue) day. Check the last matching work and the 10% limit."
            }
            sets = Array(repeating: TodayWorkout.PlannedSet(weight: checked, reps: 5), count: max(1, slot.sets))
        case .ladder(let of, let list):
            // Close-grip bench and front squat use their own evidence.
            // Only a primary ladder can test and advance its own max.
            let tested = hold ? memory?.testedMax : nil
            let trainingMax = tested ?? memory?.weight ?? startingMax(e.name, e, inputs)
            guard trainingMax >= (inputs.configuredBar ?? 1) else {
                return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
            }
            let extras = !hold && memory?.reps.isEmpty == false
            sets = list.map { s in
                let planned = ProgramMath.round(Double(trainingMax) * Double(s.percent) / 100, step: 5, unit: inputs.unit)
                let weight = snap(planned, e, inputs)
                let aboveBar = weight > (inputs.configuredBar ?? snap(0, e, inputs))
                return TodayWorkout.PlannedSet(weight: weight, reps: s.reps, allOut: extras && aboveBar && s.allOut)
            }
            tm = trainingMax
            if of == e.name, let i = list.firstIndex(where: { $0.allOut && ($0.percent >= 95) }) {
                kind = .trainingMax
                test = i
            }
        }
        if e.equipment != .bodyweight && e.equipment != .weighted && e.equipment != .assisted &&
            sets.contains(where: { $0.weight <= 0 }) {
            return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
        }
        // Compare reductions against the same original set so a return,
        // a scheduled lighter week and readiness never multiply cuts.
        let base = sets
        sets = ProgramRules.ease(base, readiness: deload ? .green : inputs.readiness, bodyweight: e.equipment == .bodyweight || e.equipment == .assisted) { w in
            lighterTenth(w, e, inputs)
        }
        if returning {
            let ceiling = inputs.returnCeiling(e.name)
            // Never increase a return ceiling to fit the smallest implement.
            if let ceiling, e.equipment != .assisted && e.equipment != .bodyweight,
               available(atMost: ceiling, exercise: e, inputs) == nil {
                return Made(sets: [], asked: Prescribed(slot: k, key: key, kind: .none, weight: 0, reps: []))
            }
            sets = sets.enumerated().map { i, set in
                let w = base[i].weight
                let scale = Double(deload ? min(90, inputs.comeback) : inputs.comeback) / 100
                let reference = min(w, ceiling ?? w)
                var target = snap(Int((Double(reference) * scale).rounded()), e, inputs)
                if target > reference, let down = lighterStep(target, e, inputs) { target = down }
                let weight = e.equipment == .assisted ? set.weight : min(set.weight, target)
                return TodayWorkout.PlannedSet(weight: weight, reps: set.reps)
            }
        }
        let barbell = e.equipment == .barbell
        var asked = Prescribed(slot: k, key: key, kind: kind, weight: sets.map(\.weight).max() ?? 0, reps: sets.map(\.reps),
                               stage: stage, eased: eased, lower: lower, trainingMax: tm, testSet: test,
                               weights: sets.map(\.weight), amber: !deload && inputs.readiness == .amber,
                               ladderUnit: barbell && inputs.barPlates != nil ? inputs.unit : nil,
                               ladderBar: barbell ? inputs.configuredBar : nil,
                               ladderPlates: barbell ? inputs.barPlates : nil,
                               loadUnit: inputs.unit, stationKit: scoped ? kit : nil,
                               stationExerciseID: scoped ? e.id : nil, stationID: station,
                               reviewLoad: (reviewLoad || missingPair || changedBar) ? true : nil,
                               baseSets: slot.sets,
                               provisional: memory == nil || (memory?.reps.isEmpty == true && memory?.adoptedFrom == nil) ? true : nil,
                               recheck: recheck ? true : nil, previousMiss: previousMiss,
                               replaces: e.name == slot.lift || (slot.kits != nil && slot.names(e.name)) ? nil : slot.lift,
                               weeklyBase: weeklyBase,
                               livePair: inputs.liveKit && e.equipment == .dumbbell ? sets.first?.weight : nil,
                               rangeLow: rangeLow)
        if inputs.liveKit {
            asked.liveLift = e.name
            asked.liveExerciseID = e.id
            if e.equipment == .cable || e.equipment == .machine {
                asked.livePin = inputs.unit == .kg ? inputs.kiloStack(e.equipment) : Double(inputs.stack(e.equipment))
            }
        }
        if case .range(_, let high) = slot.scheme { asked.rangeHigh = high }
        if e.equipment == .band { asked.band = asked.weight }
        if slot.kits != nil, FullBodyRules.timedLifts.contains(e.name) { asked.timed = true }
        asked.repStyle = slot.repStyle
        if case .week(let role) = slot.scheme { asked.weeklyRole = role }
        asked.contextReview = contextReview ?? weeklyReview
        asked.progressReason = slot.repStyle == nil ? progressReason(memory, request: asked, block: block) : styleReason
        if expired, inputs.liveKit, case .fixed(let reps) = slot.scheme,
           e.equipment == .barbell, slot.repStyle == nil, !eased, !reviewLoad, !unsupported,
           contextReview == nil, let m = memory, m.hit, let date = m.scoredAt,
           let source = m.source, source.key == key, source.occurrence == "\(e.id)-p\(k)",
           m.targets == Array(repeating: reps, count: slot.sets), m.weight == asked.weight,
           let gap = rotationGap(since: date, occurrence: source.occurrence, now: inputs.now) {
            for delta in [incrementSize, increment(5, inputs)] {
                let next = snap(m.weight + delta, e, inputs)
                guard inputs.barCanLoad(next), permitted(from: m.weight, to: next, e, inputs) else { continue }
                asked.rotationReview = "You earned \(Units.text(next, inputs.unit)) last time. \(gap) days since this lift. Review before increasing."
                break
            }
        }
        return Made(sets: sets, asked: asked)
    }

    /// Conditional Done preview. Re-run the actual prescription for the
    /// just-completed slot, with its exact receipt and current equipment.
    /// A rotating block, test or wave must wait for the future calendar.
    static func nextStyled(_ lift: Lift, request: LiftPrescription, done: [SetEntry]) -> Progression.Plan? {
        guard request.program, !request.temporary, request.hasCurrentStation, request.nextPlanEdited != true,
              request.displayUnit == Units.current.rawValue, request.occurrence == lift.id,
              request.repStyle == lift.repStyle, request.repStyle?.maintaining != true, request.repStyle?.paused != true,
              request.qualifies(done), let exercise = ExerciseLibrary.named(lift.name), exercise.id == request.exerciseID,
              let run = ProgramRun.saved, run.open == nil, run.done > 0, ProgramRun.selected(run.program) != nil,
              let plan = ProgramCatalog.plan(run.program), !plan.block,
              let log = TrainingLog.logs.last, log.stopped != true, log.programID == run.program,
              log.attempts?.contains(where: { $0.request == request }) == true,
              let key = request.rangeKey, let score = run.memory[key], score.hit, let source = score.source,
              source.key == key, source.session == log.sessionID, source.start == log.programStartID,
              source.occurrence == lift.id, score.repStyle == request.repStyle else { return nil }
        let now: Date = .now
        var previous = run
        previous.done -= 1
        var inputs = Inputs.live(readiness: .green, comeback: ProgramToday.comeback)
        inputs.evaluationDate = now
        guard inputs.comeback == 0, let day = slots(plan, run: previous), let k = slotIndex(lift.id),
              day.day.slots.indices.contains(k) else { return nil }
        let slot = day.day.slots[k]
        guard slot.usableCounts, slot.repStyle == request.repStyle, slot.sets == request.targets.count,
              self.exercise(for: slot, kit: inputs.kit)?.id == exercise.id else { return nil }
        switch slot.scheme {
        case .range, .fixed: break
        default: return nil
        }
        let made = prescribe(slot, index: k, exercise, run: run, cursor: day.cursor,
                             block: false, deload: false, inputs: inputs)
        let p = made.asked
        guard p.key == key, p.matchesCurrentEquipment, !p.eased, p.recheck != true, p.reviewLoad != true,
              p.provisional != true, made.sets.count == request.targets.count, let reason = p.progressReason
        else { return nil }
        let proposed = made.sets.map { Progression.Numbers(weight: $0.weight, reps: $0.reps,
                                                           repsRight: exercise.unilateral ? $0.reps : nil) }
        guard LiftHistory.reviewContext(for: lift, baseline: nil, proposed: proposed, now: now,
                                        programID: run.program, programKey: request.rangeKey) == nil,
              ProgramRun.saved == run else { return nil }
        return Progression.Plan(sets: proposed, reason: reason, choice: nil)
    }
    /// Use the very same per-row and per-side policy as routines. The
    /// program still controls lighter weeks, block size and interruption.
    private static func styledDecision(_ style: RepStyle, memory m: SlotMemory, exercise e: Exercise,
                                       count: Int, inputs: Inputs, hold: Bool) -> Progression.Plan? {
        let stack = e.equipment == .cable || e.equipment == .machine
        let kit = Progression.Kit(equipment: e.equipment, step: stack ? inputs.stack(e.equipment) : 5,
                                  rack: inputs.rack, bells: inputs.unit == .kg ? kiloBells : Loading.kettlebellsLb,
                                  unit: inputs.unit, kiloStep: stack ? inputs.kiloStack(e.equipment) : KiloKit.barStep,
                                  barPounds: inputs.configuredBar ?? 45, plates: inputs.barPlates)
        guard let vector = style.programReps(prior: m.targets, count: count) else { return nil }
        let oneSide = e.unilateral && (style.kind == .total || style.kind == .paced)
        let base = vector.map { Progression.Numbers(weight: m.weight, reps: $0, repsRight: oneSide ? $0 : nil) }
        let actual = oneSide ? (m.sideRows ?? []) : m.reps.map { Progression.Numbers(weight: m.weight, reps: $0) }
        guard let result = Progression.styled(style, kit: kit, requested: base, actual: actual,
                                              eligible: m.hit && m.repStyle?.scoring == style.scoring,
                                              hold: hold) else { return nil }
        if let step = result.sets.first, step.weight > m.weight,
           heavier(m.weight, e, inc: 0, inputs) != step.weight {
            return Progression.Plan(sets: base, reason: "Keep this weight. Check the next available step.", choice: .repeatLast)
        }
        if !m.hit || hold {
            let why = m.planned > 0 && m.planned != count
                ? "The block changed the set count. Keep the same weight." : nil
            return Progression.Plan(sets: base, reason: why, choice: .repeatLast)
        }
        return result
    }

    /// A program's jump in whole pounds, for the unit you load: the jump
    /// itself in pounds; in kilograms 2.5 kg where pounds go up 5 (5 kg
    /// for 10), as the nearest whole pounds, which `snap` then puts on the
    /// kilogram grid. 2.5 kg is 6 lb: 102.5 kg + 6 lb is 105.2, snapped to
    /// 105.
    static func increment(_ pounds: Int, _ inputs: Inputs) -> Int {
        guard inputs.unit == .kg else { return pounds }
        let kilos = max(KiloKit.barStep, (Double(pounds) / 2 / KiloKit.barStep).rounded() * KiloKit.barStep)
        return Units.pounds(kilos, .kg)
    }

    /// A stored weight moved by kilograms and put on a grid of `step`:
    /// the kilogram side of `snap`, `heavier` and `lighterStep`.
    private static func kilos(_ w: Int, plus amount: Double = 0, grid step: Double) -> Int {
        let v = Units.value(w, .kg) + amount
        return Units.pounds((v / step).rounded() * step, .kg)
    }

    /// Squats, hinges, lunges and the rest of the legs move in bigger jumps.
    static func isLower(_ e: Exercise) -> Bool {
        [.squat, .hinge, .lunge, .glutes, .legIso, .calves].contains(e.pattern)
    }

    // MARK: Weights the kit can make

    /// A provisional practice load. An inverted rep model is a reference,
    /// never proof of spare reps. Prefer the next available mark below the
    /// projection and the recent same-lift load, without a new percentage.
    static func start(_ e: Exercise, reps: Int, _ inputs: Inputs) -> Int {
        guard e.equipment != .bodyweight else { return 0 }
        // Build 22: a band starts on the lightest band; reps come first.
        if e.equipment == .band { return BandLevel.lightest }
        if e.equipment == .assisted, let previous = inputs.returnCeiling(e.name), previous > 0 { return previous }
        if e.equipment != .assisted, e.equipment != .weighted,
           let est = inputs.estimate(e.name), est > 0 {
            let projection = Double(est) / (1 + Double(max(1, reps)) / 30)
            let ceiling = inputs.returnCeiling(e.name)
            let limit = min(Int(ceil(projection)), ceiling ?? Int.max)
            if limit > 1, let trial = available(atMost: limit - 1, exercise: e, inputs) { return trial }
            // At a known minimum, repeating the exact mark is possible.
            // Zero means no supported practice load, never an upward snap.
            return available(atMost: min(limit, Int(projection)), exercise: e, inputs) ?? 0
        }
        let fallback: Int
        if e.equipment == .dumbbell {
            fallback = inputs.rack.lightest
        } else if e.equipment == .cable || e.equipment == .machine {
            let pin = inputs.unit == .kg ? inputs.kiloStack(e.equipment) : Double(inputs.stack(e.equipment))
            fallback = Units.stackStart(catalogPounds: e.startWeight, pin: pin, unit: inputs.unit)
        } else {
            fallback = snap(e.equipment == .barbell ? inputs.configuredBar ?? e.startWeight : e.startWeight, e, inputs)
        }
        // A high-rep or otherwise unscored visit can constrain a trial
        // weight even when it cannot supply a one-rep max estimate.
        if e.equipment != .assisted && e.equipment != .weighted,
           let ceiling = inputs.returnCeiling(e.name), ceiling < fallback {
            return available(atMost: ceiling, exercise: e, inputs) ?? 0
        }
        return fallback
    }

    private static func available(atMost limit: Int, exercise e: Exercise, _ inputs: Inputs) -> Int? {
        guard limit > 0 else { return nil }
        if e.equipment == .dumbbell { return inputs.rack.atOrBelow(limit) }
        let nearest = snap(limit, e, inputs)
        if nearest <= limit { return nearest }
        guard let lower = lighterStep(nearest, e, inputs), lower <= limit else { return nil }
        return lower
    }

    /// Keep the same lift's estimate. With no estimate, check the empty bar.
    private static func startingMax(_ of: String, _ e: Exercise, _ inputs: Inputs) -> Int {
        let bar = inputs.configuredBar ?? snap(e.startWeight, e, inputs)
        guard (inputs.returnCeiling(of) ?? bar) >= bar else { return 0 }
        guard let est = inputs.estimate(of), est > 0 else { return bar }
        guard est >= bar else { return 0 }
        return max(bar, ProgramMath.round(Double(est) * 0.9, step: 5, unit: inputs.unit))
    }

    /// The nearest weight the kit can make: a pair you own, a real bell, a
    /// pin on the stack, a bar loaded to 5 lb (never under the bar).
    static func snap(_ w: Int, _ e: Exercise, _ inputs: Inputs) -> Int {
        if e.equipment == .band { return BandLevel.clamp(w) }
        if e.equipment == .barbell, let bar = inputs.configuredBar {
            // Align to the selected bar, then walk down to an available
            // plate combination. The bar itself always terminates the loop.
            let unit = inputs.unit
            let step = unit == .kg ? KiloKit.barStep : 5
            let offset = Units.value(w, unit) - Units.value(bar, unit)
            var n = max(0, Int((offset / step).rounded()))
            while n > 0 {
                let candidate = Units.adding(Double(n) * step, to: bar, unit)
                if inputs.barCanLoad(candidate) { return candidate }
                n -= 1
            }
            return bar
        }
        if inputs.unit == .kg, let kilo = kiloSnap(w, e, inputs) { return kilo }
        switch e.equipment {
        case .dumbbell: return inputs.rack.heaviest > 0 ? inputs.rack.nearest(w) : w
        case .kettlebell: return Loading.kettlebells.min { abs($0 - w) < abs($1 - w) } ?? w
        case .barbell: return max(45, ProgramMath.round(Double(w), step: 5, unit: inputs.unit))
        case .cable, .machine:
            let s = max(1, inputs.stack(e.equipment))
            return max(s, Int((Double(w) / Double(s)).rounded()) * s)
        case .weighted, .assisted: return max(0, ProgramMath.round(Double(w)))
        case .bodyweight: return 0
        case .band: return BandLevel.clamp(w)
        }
    }

    private static func permitted(from: Int, to: Int, _ e: Exercise, _ inputs: Inputs) -> Bool {
        to > from && Progression.withinCap(from: from, to: to, unit: inputs.unit, firstStep: firstStep(from, e, inputs))
    }

    /// The kit's next weight above `w`, which the 10% cap always allows:
    /// one bar or belt step, one pin, the next bell, or the next pair when
    /// it is the rack's usual gap (a missing size is not one step).
    static func firstStep(_ w: Int, _ e: Exercise, _ inputs: Inputs) -> Int? {
        guard e.equipment != .assisted, e.equipment != .bodyweight, (1...100_000).contains(w),
              let next = kitStep(w, e, inc: 0, inputs), next > w else { return nil }
        if e.equipment == .dumbbell, !Progression.usualPairStep(from: w, to: next, rack: inputs.rack) { return nil }
        return next
    }

    /// The next weight up: the next pair you own, the next bell, a heavier
    /// bar (`inc`, or 5), the next pin, less assist. Nil where there's none.
    static func heavier(_ w: Int, _ e: Exercise, inc: Int, _ inputs: Inputs) -> Int? {
        guard e.equipment != .assisted, let next = kitStep(w, e, inc: inc, inputs) else { return nil }
        if e.equipment == .barbell && !inputs.barCanLoad(next) { return nil }
        return permitted(from: w, to: next, e, inputs) ? next : nil
    }

    /// Explicit manual choices only. Automatic progression uses the capped
    /// path above, even if the user previously chose a large equipment step.
    struct WeightChoice: Equatable, Identifiable {
        let program: String
        let session: Int
        let preview: ProgramPreview
        let prescription: Prescribed
        let lift: String
        let unit: WeightUnit
        let options: [Int]
        var id: Int { prescription.slot }
        var current: Int { prescription.trainingMax ?? prescription.weight }
    }

    static func weightChoices(_ program: TrainingProgram, run: ProgramProgress, inputs: Inputs) -> [WeightChoice] {
        guard run.program == program.id, run.open == nil, inputs.readiness == .green, inputs.comeback == 0,
              let plan = ProgramCatalog.plan(program.id), let today = day(plan, run: run, inputs: inputs),
              !today.deload else { return [] }
        return zip(today.open.slots, today.items).compactMap { request, item in
            guard request.kind != .none || request.trainingMax != nil,
                  request.stationKit == nil || request.stationID != nil,
                  let e = ExerciseLibrary.named(item.lift.name),
                  e.equipment != .bodyweight, e.equipment != .assisted else { return nil }
            let weight = request.trainingMax ?? request.weight
            // An old mark between weights stays temporary on every visit.
            // Let the lifter explicitly adopt just the lower, available mark
            // in the new unit. No visit earns credit through this choice.
            if request.eased {
                guard inputs.liveKit, request.reviewLoad == true, request.replaces == nil,
                      request.kind == .linear || request.kind == .range,
                      e.equipment == .barbell || e.equipment == .dumbbell,
                      request.liveExerciseID == e.id, request.liveLift == e.name,
                      request.matchesCurrentEquipment, request.stationKit == nil,
                      today.open.slots.filter({ $0.key == request.key }).count == 1,
                      let old = run.memory[request.key], let unit = old.loadUnit, unit != inputs.unit,
                      old.stationID == nil, old.testedMax == nil,
                      weight > 0, weight < old.weight, snap(weight, e, inputs) == weight,
                      e.equipment != .barbell || inputs.barCanLoad(weight),
                      e.equipment != .dumbbell || inputs.rack.owns(weight) else { return nil }
                return WeightChoice(program: program.id, session: run.done, preview: ProgramPreview(run, live: true),
                                    prescription: request, lift: e.name, unit: inputs.unit, options: [weight])
            }
            let options = [false, true].compactMap { up -> Int? in
                var previous = weight
                // The largest selectable plate pair spans 20 of the smallest steps.
                for _ in 0..<20 {
                    let next = up ? kitStep(previous, e, inc: 0, inputs) : lighterStep(previous, e, inputs)
                    guard let next, next != previous, next >= 0 else { return nil }
                    if e.equipment == .barbell && !inputs.barCanLoad(next) { previous = next; continue }
                    return snap(next, e, inputs) == next ? next : nil
                }
                return nil
            }
            guard !options.isEmpty else { return nil }
            return WeightChoice(program: program.id, session: run.done, preview: ProgramPreview(run, live: inputs.liveKit),
                                prescription: request,
                                lift: e.name, unit: inputs.unit, options: options)
        }
    }

    /// Build 21: Working weights takes a typed number. A working weight snaps
    /// to the nearest weight the kit makes; a training max to the program's
    /// 5 lb (2.5 kg) grid, never under the bar. Nil above
    /// `StartingWeights.ceiling`, for a temporary choice, or when nothing fits.
    static func typedWeight(_ pounds: Int, for choice: WeightChoice, inputs: Inputs) -> Int? {
        guard (1...StartingWeights.ceiling).contains(pounds), !choice.prescription.eased,
              let e = ExerciseLibrary.named(choice.lift),
              e.equipment != .bodyweight, e.equipment != .assisted else { return nil }
        if choice.prescription.trainingMax != nil {
            let tm = ProgramMath.round(Double(pounds), step: 5, unit: inputs.unit)
            return tm >= max(1, inputs.configuredBar ?? 45) && tm <= StartingWeights.ceiling ? tm : nil
        }
        let snapped = snap(pounds, e, inputs)
        guard (1...StartingWeights.ceiling).contains(snapped), loads(snapped, e, inputs) else { return nil }
        return snapped
    }

    /// Build 21: the kit makes exactly this weight (a bar loaded to it, a
    /// pair you own, a bell, a pin).
    static func loads(_ w: Int, _ e: Exercise, _ inputs: Inputs) -> Bool {
        guard w > 0, snap(w, e, inputs) == w else { return false }
        if e.equipment == .barbell && !inputs.barCanLoad(w) { return false }
        if e.equipment == .dumbbell && !inputs.rack.owns(w) { return false }
        return true
    }

    private static func kitStep(_ w: Int, _ e: Exercise, inc: Int, _ inputs: Inputs) -> Int? {
        // Build 22: the next band, in either unit.
        if e.equipment == .band { return w < BandLevel.heaviest ? max(BandLevel.lightest, w + 1) : nil }
        if inputs.unit == .kg {
            switch e.equipment {
            case .barbell, .weighted:
                let step = inc > 0 ? Units.value(inc, .kg) : KiloKit.barStep
                return kilos(w, plus: max(KiloKit.barStep, (step / KiloKit.barStep).rounded() * KiloKit.barStep), grid: KiloKit.barStep)
            case .cable, .machine:
                let s = max(0.5, inputs.kiloStack(e.equipment))
                return kilos(w, plus: s, grid: s)
            case .assisted:
                return w > 0 ? max(0, kilos(w, plus: -KiloKit.barStep, grid: KiloKit.barStep)) : nil
            case .kettlebell:
                return kiloBells.first { $0 > w }
            case .dumbbell, .bodyweight, .band:
                break
            }
        }
        switch e.equipment {
        case .dumbbell: return inputs.rack.next(after: w)
        case .kettlebell: return Loading.kettlebells.first { $0 > w }
        case .barbell, .weighted: return w + (inc > 0 ? inc : 5)
        case .cable, .machine: return w + max(1, inputs.stack(e.equipment))
        case .assisted: return w > 0 ? max(0, w - 5) : nil
        case .bodyweight, .band: return nil
        }
    }

    /// One weight down, or nil where there's none.
    static func lighterStep(_ w: Int, _ e: Exercise, _ inputs: Inputs) -> Int? {
        if e.equipment == .band { return w > BandLevel.lightest ? min(BandLevel.heaviest, w - 1) : nil }
        if e.equipment == .barbell, let bar = inputs.configuredBar {
            let down = Units.adding(inputs.unit == .kg ? -KiloKit.barStep : -5, to: w, inputs.unit)
            return down >= bar ? snap(down, e, inputs) : nil
        }
        if inputs.unit == .kg {
            let v = Units.value(w, .kg)
            switch e.equipment {
            case .barbell:
                return v - KiloKit.barStep >= KiloKit.bar ? kilos(w, plus: -KiloKit.barStep, grid: KiloKit.barStep) : nil
            case .weighted:
                return v >= KiloKit.barStep ? kilos(w, plus: -KiloKit.barStep, grid: KiloKit.barStep) : nil
            case .cable, .machine:
                let s = max(0.5, inputs.kiloStack(e.equipment))
                return v - s >= s ? kilos(w, plus: -s, grid: s) : nil
            case .assisted:
                return kilos(w, plus: KiloKit.barStep, grid: KiloKit.barStep)
            case .kettlebell:
                return kiloBells.last { $0 < w }
            case .dumbbell, .bodyweight, .band:
                break
            }
        }
        switch e.equipment {
        case .dumbbell: return inputs.rack.previous(before: w)
        case .kettlebell: return Loading.kettlebells.last { $0 < w }
        case .barbell: return w - 5 >= 45 ? w - 5 : nil
        case .weighted: return w >= 5 ? w - 5 : nil
        case .cable, .machine:
            let s = max(1, inputs.stack(e.equipment))
            return w - s >= s ? w - s : nil
        case .assisted: return w + 5
        case .bodyweight, .band: return nil
        }
    }

    /// About 10% lighter, on kit you own, for a red day.
    static func lighterTenth(_ w: Int, _ e: Exercise, _ inputs: Inputs) -> Int {
        let aim = Int((Double(w) * 0.9).rounded())
        switch e.equipment {
        case .dumbbell: return inputs.rack.atOrBelow(aim) ?? inputs.rack.lightest
        case .assisted: return inputs.unit == .kg ? kilos(w, plus: KiloKit.barStep, grid: KiloKit.barStep) : w + 5
        case .bodyweight, .band: return w
        default: return min(w, snap(aim, e, inputs))
        }
    }

    /// Kilogram bells as stored weights.
    private static var kiloBells: [Int] { KiloKit.bells.map { Units.pounds($0, .kg) } }

    /// `snap` in kilograms: a bar on the 2.5 kg grid (never under the 20 kg
    /// bar), a pin on the kilogram stack, a kilogram bell, a belt or an
    /// assist on 2.5 kg. Nil for the kit whose sizes the rack already has.
    private static func kiloSnap(_ w: Int, _ e: Exercise, _ inputs: Inputs) -> Int? {
        switch e.equipment {
        case .barbell:
            return max(Units.pounds(KiloKit.bar, .kg), kilos(w, grid: KiloKit.barStep))
        case .cable, .machine:
            let s = max(0.5, inputs.kiloStack(e.equipment))
            return max(Units.pounds(s, .kg), kilos(w, grid: s))
        case .weighted, .assisted:
            return max(0, kilos(w, grid: KiloKit.barStep))
        case .kettlebell:
            return kiloBells.min { abs($0 - w) < abs($1 - w) } ?? w
        case .dumbbell, .bodyweight, .band:
            return nil
        }
    }
}

// MARK: - The run on this phone

/// Your run of the program you're on, kept in UserDefaults as JSON. One run
/// is current; a run you switch away from goes on a shelf, so choosing that
/// program again resumes where you left off. Restart sends one back to day
/// 1. Nothing here reads or writes the log.
enum ProgramRun {
    static let key = "programRun"
    static let selectionKey = "program"
    /// The runs of programs you switched away from, by program id.
    static let shelfKey = "programRunShelf"
    /// When a program you'd been on before was last picked up again. The
    /// run keeps its own start (its evidence is dated from it).
    static let resumedKey = "programResumedAt"
    /// Tests point this at a suite of their own.
    static var defaults: UserDefaults = .standard

    private static var cache: (data: Data, run: ProgramProgress)?

    /// The saved run, or nil when there's none or it can't be read.
    static var saved: ProgramProgress? {
        guard let data = defaults.data(forKey: key) else { return nil }
        if let cache, cache.data == data { return cache.run }
        guard let run = try? JSONDecoder().decode(ProgramProgress.self, from: data) else { return nil }
        cache = (data, run)
        return run
    }

    /// Makes `run` the current run. The one it replaces, when it's another
    /// program's, goes on the shelf, so switching never loses a run; the
    /// new one comes off it.
    static func save(_ run: ProgramProgress) {
        // A missing run may start from day one. A present, unreadable
        // run or shelf must survive a failed start or confirmation intact.
        guard defaults.object(forKey: key) == nil || saved != nil,
              var shelf = readableShelf, let data = try? JSONEncoder().encode(run) else { return }
        if let outgoing = saved, outgoing.program != run.program { shelf[outgoing.program] = outgoing }
        shelf[run.program] = nil
        keep(shelf)
        defaults.set(data, forKey: key)
    }

    /// The runs of programs you're not on, by program id.
    static var shelf: [String: ProgramProgress] { readableShelf ?? [:] }

    private static var readableShelf: [String: ProgramProgress]? {
        guard defaults.object(forKey: shelfKey) != nil else { return [:] }
        guard let data = defaults.data(forKey: shelfKey) else { return nil }
        return try? JSONDecoder().decode([String: ProgramProgress].self, from: data)
    }

    private static func keep(_ shelf: [String: ProgramProgress]) {
        if shelf.isEmpty {
            defaults.removeObject(forKey: shelfKey)
        } else if let data = try? JSONEncoder().encode(shelf) {
            defaults.set(data, forKey: shelfKey)
        }
    }

    /// Your run of this program if you've been on it: the current one or
    /// the shelved one. Nil for a program you've never started here.
    static func progress(for program: TrainingProgram) -> ProgramProgress? {
        if let run = saved, run.program == program.id { return run }
        return shelf[program.id]
    }

    /// True once a run of this program has moved: a workout finished or
    /// started, a lift remembered or a day edited. The waves keep their own
    /// place (`ProgramState`).
    static func hasProgress(_ program: TrainingProgram) -> Bool {
        guard let run = progress(for: program) else { return false }
        return run.done > 0 || run.open != nil || !run.memory.isEmpty || !run.edits.isEmpty
    }

    /// Days a week for a program: the ones you said in setup, inside what
    /// the program allows.
    static func perWeek(_ program: TrainingProgram) -> Int {
        let said = UserDefaults.standard.object(forKey: "daysPerWeek") as? Int ?? program.week.filter { $0 != "-" }.count
        return min(program.days.upperBound, max(program.days.lowerBound, said))
    }

    /// Preserve existing runs, including ones shelved before changing
    /// availability. All calendar surfaces use the same saved frequency.
    static func week(for program: TrainingProgram) -> [Character] {
        let run = run(for: program)
        if program.kind == .novice, run.perWeek == 3, run.foundationVolume == nil {
            return Array("A-B-A--")
        }
        return program.calendar(perWeek: run.perWeek)
    }

    /// The saved run remains intact when equipment changes. Hide its
    /// scheduled days while the person is training on their own plan.
    static func activeWeek(_ name: String) -> [Character]? {
        guard let program = TrainingProgram.named(name), KitFit.fits(program) else { return nil }
        return week(for: program)
    }

    /// Build 29: the days a week the program you're on really trains (six
    /// on a six-day program run six days), the denominator of "3 of 6
    /// done". Nil with no program, or one your kit doesn't fit.
    static func trainingDays(_ name: String) -> Int? {
        activeWeek(name).map { Self.trainingDays(in: $0) }
    }

    /// The training days in a week's letters ("-" is rest).
    nonisolated static func trainingDays(in week: [Character]) -> Int {
        week.filter { $0 != "-" }.count
    }

    /// Your run of this program: the current or shelved one, or day 1 for a
    /// program picked before runs were kept.
    static func run(for program: TrainingProgram) -> ProgramProgress {
        progress(for: program) ?? ProgramProgress(program: program.id, perWeek: perWeek(program), started: .now)
    }

    /// Choosing a program: one you've been on before picks up where you
    /// left off (its memory, edits and place); a new one starts at day 1.
    /// The run you were on is shelved, not lost. The log stays as it is.
    static func choose(_ program: TrainingProgram, perWeek days: Int? = nil, now: Date = .now) {
        if let run = progress(for: program) {
            if saved?.program != program.id || defaults.string(forKey: selectionKey) != program.name {
                defaults.set(now, forKey: resumedKey)
            }
            save(run)
        } else {
            start(program, perWeek: days, now: now)
        }
    }

    /// Build 30: the moment the program you're on began to ask for its
    /// days, for the week row: the run's start, or when it was picked up
    /// again if that's later. Nil with no run, and for the waves, which
    /// keep their own place.
    static func activeSince(_ name: String) -> Date? {
        guard let program = TrainingProgram.named(name), program.kind != .waves,
              let run = saved, run.program == program.id else { return nil }
        guard let resumed = defaults.object(forKey: resumedKey) as? Date else { return run.started }
        return max(run.started, resumed)
    }

    /// Start program: day 1 from the next workout, nothing remembered from
    /// another run. The log stays as it is.
    static func start(_ program: TrainingProgram, perWeek days: Int? = nil, now: Date = .now) {
        let n = days.map { min(program.days.upperBound, max(program.days.lowerBound, $0)) } ?? perWeek(program)
        save(ProgramProgress(program: program.id, perWeek: n, started: now))
    }

    /// Restart from day 1: this program's run goes back to the start, with
    /// nothing remembered and no edits. The current run stays current
    /// (fresh); a shelved one is dropped, so choosing it again starts at day
    /// 1. Other programs' runs and the log are untouched.
    static func restart(_ program: TrainingProgram, now: Date = .now) {
        if let run = saved, run.program == program.id {
            save(ProgramProgress(program: program.id, perWeek: run.perWeek, started: now))
        } else {
            guard var shelf = readableShelf else { return }
            shelf[program.id] = nil
            keep(shelf)
        }
    }

    /// An unselected run can still be saved when the lifter chooses My
    /// Plan. Checking the saved cursor alone cannot authorize a change.
    fileprivate static func selected(_ id: String) -> TrainingProgram? {
        guard let name = defaults.string(forKey: selectionKey),
              let program = TrainingProgram.named(name), program.id == id, KitFit.fits(program) else { return nil }
        return program
    }

    /// The live offer and its confirmation also require the original
    /// workout receipts, including for scores saved before source tokens.
    static func canOfferFoundationSet(_ run: ProgramProgress, now: Date = .now) -> Bool {
        LiftHistory.withSnapshot {
            [canAddFoundationSet(run, now: now, requireReceipts: true)]
        }.first == true
    }

    /// Optional template change. Use only recent scored work at the
    /// current prescription. A partial visit neither proves nor erases a hit.
    static func canAddFoundationSet(_ run: ProgramProgress, now: Date = .now, requireReceipts: Bool = false) -> Bool {
        guard run.program == "novice", run.foundations == true, (2...3).contains(run.perWeek),
              let volume = run.foundationVolume, volume.lift(adding: true) != nil,
              selected(run.program) != nil, run.edits.isEmpty, run.open == nil, volume.doneAtChange >= 0,
              volume.changedAt.map({ $0 >= run.started }) ?? (volume.extraSets == 0 && volume.doneAtChange == 0),
              run.done >= volume.doneAtChange, run.done - volume.doneAtChange >= run.perWeek else { return false }
        // A week is a product pacing limit on this option only. Finishing
        // multiple sessions today must not unlock another increase.
        let since = max(run.started, volume.changedAt ?? run.started)
        guard let earliest = TrainingLog.calendar.date(byAdding: .day, value: 7, to: since),
              now >= earliest else { return false }
        // Both squat visits use the same score. Check each distinct lift once.
        let days = ProgramCatalog.novice.rotation(for: run)
        let lifts = Set(days.flatMap(\.slots))
        return lifts.allSatisfy { slot in
            guard let hit = run.memory[slot.key(slot.lift)]?.comparable,
                  hit.hit, hit.planned == slot.sets, hit.baseSets == slot.sets, hit.loadUnit == Units.current,
                  (Loading.barPounds...100_000).contains(hit.weight), Loading.perSide(hit.weight).left == 0,
                  hit.targets == Array(repeating: 5, count: slot.sets),
                  hit.bar == Loading.barPounds,
                  hit.plates == Loading.plates,
                  let date = hit.scoredAt, date >= run.started,
                  !ProgramEngine.needsRecheck(since: date, now: now) else { return false }
            if requireReceipts || hit.source != nil {
                guard hit.source.map({ $0.key == slot.key(slot.lift) }) ?? true,
                      let exercise = ExerciseLibrary.named(slot.lift),
                      ProgramEngine.scoreIsSupported(hit, exercise: exercise, program: run.program, now: now)
                else { return false }
            }
            return volume.changedAt.map { date > $0 } ?? true
        }
    }

    /// Confirm exactly the change that was shown. Save no automatic
    /// increases and never rewrite an edited, shelved or open workout.
    static func changeFoundationSets(_ run: ProgramProgress, adding: Bool, now: Date = .now) -> Bool {
        guard saved == run, run.program == "novice", run.foundations == true,
              (2...3).contains(run.perWeek), run.open == nil, run.edits.isEmpty,
              var volume = run.foundationVolume, volume.lift(adding: adding) != nil,
              let program = selected(run.program) else { return false }
        if adding {
            guard canAddFoundationSet(run, now: now) else { return false }
            var inputs = ProgramEngine.Inputs.live(readiness: .green, comeback: ProgramToday.comeback)
            inputs.now = now
            guard ProgramWeekPlan(program: program, run: run, inputs: inputs).total == 12 + volume.extraSets else { return false }
        }
        volume.extraSets += adding ? 1 : -1
        volume.changedAt = now
        volume.doneAtChange = run.done
        var updated = run
        updated.foundationVolume = volume
        save(updated)
        return saved == updated
    }

    /// Build 22: Full Body's gentle start (2 sets of 10 to 15 for the first
    /// six weeks), switched on or off by the lifter for the program they are
    /// on, between workouts. Nothing else in the run changes.
    @discardableResult
    static func setGentle(_ on: Bool, for program: TrainingProgram) -> Bool {
        guard program.kind == .fullBody, saved == nil || saved?.program == program.id else { return false }
        var current = run(for: program)
        guard current.open == nil else { return false }
        current.gentle = on ? true : nil
        save(current)
        return saved?.gentle == current.gentle && saved?.program == program.id
    }

    /// Revalidate the exact program, session, prescription and available kit
    /// at confirmation. Set a baseline without fabricating a successful set.
    static func setWorkingWeight(_ weight: Int, for choice: ProgramEngine.WeightChoice,
                                 program: TrainingProgram, inputs: ProgramEngine.Inputs) -> Bool {
        guard selected(program.id) != nil, choice.prescription.matchesCurrentEquipment,
              saved == nil || saved?.program == program.id else { return false }
        var current = run(for: program)
        // A program chosen before runs were saved still has a valid day 1.
        if progress(for: program) == nil { current.started = choice.preview.started }
        let kit = inputs.liveKit ? ProgramEngine.Inputs.live(readiness: .green, comeback: ProgramToday.comeback) : inputs
        // One step either way, or (build 21) a typed weight the kit makes.
        guard choice.options.contains(weight) ||
                (!choice.prescription.eased && ProgramEngine.typedWeight(weight, for: choice, inputs: kit) == weight)
        else { return false }
        guard inputs.comeback == 0, inputs.readiness == .green,
              ProgramEngine.weightChoices(program, run: current, inputs: kit).contains(choice) else { return false }
        let p = choice.prescription
        current.memory[p.key] = SlotMemory(weight: weight, reps: [], hit: false, planned: p.reps.count, stage: p.stage,
                                           loadUnit: choice.unit, stationID: p.stationID)
        save(current)
        return saved == current
    }

    /// A program workout started: what it asked, for when it's finished.
    @discardableResult
    static func open(_ program: TrainingProgram, day: OpenDay, now: Date = .now) -> OpenDay? {
        var current = run(for: program)
        guard day.session == current.done, current.done >= 0, current.done < Int.max,
              selected(program.id) != nil, day.matchesCurrentEquipment,
              day.startID == nil, day.startedAt == nil,
              saved == nil || saved?.program == program.id,
              let preview = day.preview, !day.slots.isEmpty, day.slots == preview.slots else { return nil }
        if progress(for: program) == nil { current.started = preview.run.started }
        guard preview.run == ProgramPreview(current, live: preview.run.live) else { return nil }
        for slot in day.slots {
            let date = current.memory[slot.key]?.scoredAt
            if slot.rotationReview != nil {
                guard TrainingLog.calendar.isDate(preview.evaluatedAt, inSameDayAs: now),
                      let score = current.memory[slot.key], let source = score.source, source.key == slot.key,
                      let name = slot.liveLift, let exercise = ExerciseLibrary.named(name),
                      let date, ProgramEngine.rotationGap(since: date, occurrence: source.occurrence, now: now) != nil,
                      ProgramEngine.scoreIsSupported(score, exercise: exercise, program: current.program, now: now)
                else { return nil }
            }
            guard ProgramEngine.needsRecheck(since: date, now: preview.evaluatedAt,
                                             lastWorkout: TrainingLog.lastVisit(now: preview.evaluatedAt)) ==
                    ProgramEngine.needsRecheck(since: date, now: now, lastWorkout: TrainingLog.lastVisit(now: now))
            else { return nil }
        }
        // A new Start replaces an orphaned open from a previous interruption.
        // WorkoutSession compares the returned token before Finish or discard.
        var started = day
        started.preview = nil
        started.startID = UUID()
        started.startedAt = now
        current.open = started
        save(current)
        return saved == current ? started : nil
    }

    /// Discarding a workout releases the prescription without advancing a day.
    static func cancelOpen(_ program: TrainingProgram?) {
        guard let program, var current = saved, current.program == program.id, current.open != nil else { return }
        current.open = nil
        save(current)
    }

    /// A program workout finished: what you did goes into each slot's
    /// memory and the run moves to the next day. False when the program
    /// isn't one this runs (the waves move on their own).
    @discardableResult
    static func finish(_ program: TrainingProgram?, done: [Int: [DoneSet]], sessionID: UUID? = nil,
                       matching expected: OpenDay? = nil) -> Bool {
        guard let program, program.kind != .waves, ProgramCatalog.plan(program.id) != nil else { return false }
        // A caller carrying a Start token needs confirmation. Do not
        // consume a replacement day, even if the session number matches.
        guard let prior = defaults.data(forKey: key),
              var current = try? JSONDecoder().decode(ProgramProgress.self, from: prior),
              current.program == program.id, current.done >= 0, current.done < Int.max,
              let open = current.open, open.session == current.done,
              expected == nil || open == expected else { return expected == nil }
        // Two edited occurrences sharing a progression key are ambiguous.
        // Keep the log, never turn one visit into two hits or misses.
        let byKey = Dictionary(grouping: open.slots, by: \.key)
        let bySlot = Dictionary(grouping: open.slots, by: \.slot)
        for p in open.slots {
            guard byKey[p.key]?.count == 1, bySlot[p.slot]?.count == 1, p.slot >= 0,
                  p.matchesCurrentEquipment, p.stationKit == nil || p.stationID != nil,
                  !p.eased, p.amber != true else { continue }
            // Commit the original baseline on Finish, never on preview or discard.
            // Later estimates must not move an incomplete test or secondary day.
            let rows = done[p.slot] ?? []
            if current.memory[p.key] == nil {
                // A first attempt cut short must not drift to a new estimate.
                // Preserve its request only, without inventing a hit or miss.
                let baseline = p.trainingMax ?? p.weeklyBase ?? p.weight
                if p.trainingMax != nil || p.weeklyBase != nil || !rows.isEmpty {
                    current.memory[p.key] = SlotMemory(weight: baseline, reps: [], hit: false, stage: p.stage,
                                                       loadUnit: p.loadUnit, stationID: p.stationID,
                                                       baseSets: p.baseSets, bar: p.ladderBar, plates: p.ladderPlates)
                }
            }
            var scored = ProgramRules.remember(p, done: rows, before: current.memory[p.key], scoredAt: open.startedAt)
            // Build 21: a lift's first visits can adopt the lifter's own weight.
            if scored == nil, let name = p.liveLift, let e = ExerciseLibrary.named(name), e.id == p.liveExerciseID {
                let inputs = ProgramEngine.Inputs.live(readiness: .green, comeback: 0)
                scored = ProgramRules.adoption(p, done: rows, before: current.memory[p.key], scoredAt: open.startedAt,
                                               equipment: e.equipment, bar: p.ladderBar ?? Loading.barPounds,
                                               loads: { ProgramEngine.loads($0, e, inputs) })
            }
            guard var m = scored else { continue }
            if let sessionID {
                guard let token = open.startID, let exercise = p.liveExerciseID else { continue }
                m.source = .init(session: sessionID, start: token, occurrence: "\(exercise)-p\(p.slot)",
                                 key: p.key, weight: m.weight, testedMax: m.testedMax, targets: m.targets)
            }
            current.memory[p.key] = m
        }
        current.open = nil
        current.done += 1
        // Finish only updates the active run. It never switches programs,
        // so a damaged shelf must neither block the day nor be overwritten.
        guard let data = try? JSONEncoder().encode(current),
              defaults.data(forKey: key) == prior else { return false }
        defaults.set(data, forKey: key)
        return saved == current
    }

    /// Edit on a program day: the lifts as you left them become that day
    /// for every time it comes round. A lift kept or swapped keeps its slot's
    /// scheme and rest; a new one gets a rep range from the library.
    @discardableResult
    static func edit(_ program: TrainingProgram, lifts: [Lift], name: String, kit: ProgramKit = KitFit.kit,
                     expected: OpenDay? = nil, ranges: [String: ProgramRangeEdit] = [:]) -> Bool {
        guard let plan = ProgramCatalog.plan(program.id) else { return false }
        var current = run(for: program)
        guard current.open == nil, Set(lifts.map(\.id)).count == lifts.count,
              Set(ranges.keys).isSubset(of: Set(lifts.map(\.id))),
              let found = ProgramEngine.slots(plan, run: current) else { return false }
        if let expected {
            guard let preview = expected.preview, selected(program.id) != nil,
                  expected.session == current.done, expected.matchesCurrentEquipment else { return false }
            if progress(for: program) == nil { current.started = preview.run.started }
            guard preview.run == ProgramPreview(current, live: preview.run.live) else { return false }
        }
        let day = found.day
        var slots: [ProgramSlot] = []
        for lift in lifts {
            if let k = ProgramEngine.slotIndex(lift.id), day.slots.indices.contains(k) {
                var s = day.slots[k]
                // Swapped: not the lift this slot shows on your kit (build 22:
                // nor another lift a kit-column slot names, such as its next rung).
                if lift.name != ProgramEngine.exercise(for: s, kit: kit)?.name, !(s.kits != nil && s.names(lift.name)) {
                    s.lift = lift.name
                    s.alt = nil
                    s.kits = nil
                    if case .range = s.scheme {} else { s.scheme = Self.range(for: lift) }
                }
                if case .range = s.scheme {
                    let deload = plan.block && found.cursor.week == (plan.weeks ?? 0) - 1
                    let capped = ProgramEngine.blockDaySets(day.slots, week: found.cursor.week, deload: deload)
                    let displayed = plan.block && s.fixedVolume != true
                        ? (capped.indices.contains(k) ? capped[k] : ProgramEngine.blockSets(s.sets, week: found.cursor.week, deload: deload))
                        : s.sets
                    if lift.sets != displayed {
                        s.sets = max(1, lift.sets)
                        if plan.block { s.fixedVolume = true }
                    }
                }
                if (0...3600).contains(lift.restSeconds) { s.rest = lift.restSeconds; s.restOrigin = lift.restOrigin }
                if case .fixed = s.scheme { s.sets = max(1, lift.sets) }
                if case .week = s.scheme { s.sets = max(1, lift.sets) }
                if let exercise = ExerciseLibrary.named(s.lift) {
                    s.customID = exercise.isCustom ? exercise.id : nil
                }
                guard configure(&s, lift: lift, run: &current, block: plan.block, range: ranges[lift.id]) else { return false }
                slots.append(s)
            } else {
                let exercise = ExerciseLibrary.named(lift.name)
                var s = ProgramSlot(lift: lift.name, sets: max(1, lift.sets), scheme: Self.range(for: lift),
                                         rest: lift.restSeconds, customID: exercise?.isCustom == true ? exercise?.id : nil,
                                         fixedVolume: plan.block ? true : nil)
                s.restOrigin = lift.restOrigin
                guard configure(&s, lift: lift, run: &current, block: plan.block, range: ranges[lift.id]) else { return false }
                slots.append(s)
            }
        }
        guard !slots.isEmpty else { return false }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        current.edits["\(found.cursor.day)"] = ProgramDay(name: clean.isEmpty ? day.name : clean, slots: slots)
        save(current)
        return saved == current
    }

    /// Explicit opt-in only. Keep fixed, tier, wave and weekly instructions
    /// under program control. A new style or load gets an unscored baseline.
    private static func configure(_ slot: inout ProgramSlot, lift: Lift, run: inout ProgramProgress,
                                  block: Bool, range: ProgramRangeEdit?) -> Bool {
        let old = slot.repStyle
        if lift.repStyle == nil && range == nil {
            if old != nil {
                slot.repStyle = nil
                slot.restoredRule = UUID()
            }
            return true
        }
        guard case .range = slot.scheme,
              let exercise = ExerciseLibrary.named(lift.name), exercise.id == lift.exerciseID,
              exercise.equipment == lift.equipment else { return false }
        if let range {
            guard lift.repStyle == nil, range.unit == Units.current,
                  lift.choosingStyle(RepStyle(kind: .flexible, low: range.low, high: range.high),
                                     weight: lift.today, unit: range.unit) != nil else { return false }
            slot.repStyle = nil
            slot.scheme = .range(low: range.low, high: range.high)
            slot.restoredRule = range.revision
        } else {
            guard let style = lift.repStyle, style.isValid(count: lift.sets), style.revision != nil else { return false }
            slot.repStyle = style
            if (style.kind == .total || style.kind == .paced) && block {
                // A fixed total or an authored vector depends on the explicitly confirmed number of sets.
                slot.fixedVolume = true
                slot.sets = lift.sets
            }
            guard slot.usableCounts else { return false }
            if old?.scoring == style.scoring { return true }
            guard lift.choosingStyle(style, weight: lift.today, unit: Units.current) != nil else { return false }
        }
        // Bind this explicit edit to the visible exercise, not a substitution.
        slot.lift = exercise.name
        slot.alt = nil
        slot.customID = exercise.isCustom ? exercise.id : nil
        let station = StationBook.currentID(kit: lift.kit, exerciseID: exercise.id)
        guard !StationBook.requires(lift.kit) || station != nil else { return false }
        let prefix = slot.key(exercise.name) + (exercise.isCustom ? "|custom:" + exercise.id : "")
        let key = prefix + (station.map { "|station:" + $0.uuidString } ?? "")
        guard run.memory[key] == nil else { return false }
        run.memory[key] = SlotMemory(weight: lift.today, reps: [], hit: false, loadUnit: Units.current,
                                     stationID: station, baseSets: slot.sets,
                                     bar: exercise.equipment == .barbell ? Loading.barPounds : nil,
                                     plates: exercise.equipment == .barbell ? Loading.plates : nil, repStyle: slot.repStyle)
        return true
    }

    /// A rep range for a lift added to a program day: the library's reps to four more.
    private static func range(for lift: Lift) -> ProgramScheme {
        let low = ExerciseLibrary.named(lift.name)?.defaultReps ?? max(1, lift.reps)
        return .range(low: low, high: low + 4)
    }

    /// Where you are, in words, for the program you're on: "Week 2 of 5 ·
    /// next: Upper · B", "Week 3, no fixed length · next: Pull · heavy",
    /// "Wave 2 · week 3 of 4". Nil for a program with no days here.
    static func status(_ program: TrainingProgram) -> String? {
        if program.kind == .waves { return "Wave \(ProgramState.wave) · week \(ProgramState.week + 1) of 4" }
        guard let plan = ProgramCatalog.plan(program.id), let found = ProgramEngine.slots(plan, run: run(for: program))
        else { return nil }
        let day = found.day, cursor = found.cursor
        let week: String
        if let weeks = cursor.weeks {
            week = (cursor.cycle > 1 ? "Block \(cursor.cycle) · " : "") + "week \(cursor.week + 1) of \(weeks)"
        } else {
            week = "week \(cursor.week + 1), no fixed length"
        }
        let line = "\(week) · next: \(day.name)"
        return line.prefix(1).uppercased() + String(line.dropFirst())
    }
}
