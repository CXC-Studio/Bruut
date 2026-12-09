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
    /// Sets at percentages of a training max (`of` names the lift whose max it is).
    case ladder(of: String, sets: [LadderSet])

    nonisolated enum WeekDay: String, Codable, Hashable, Sendable { case volume, light, record }
}

/// One set of a ladder: a percentage of the training max and its reps.
nonisolated struct LadderSet: Codable, Hashable, Sendable {
    var percent: Int
    var reps: Int
    var allOut = false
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

    /// "4 × 6–10", "5 × 5", "5 × 3+", "9 sets".
    var target: String {
        switch scheme {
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
        switch scheme {
        case .range(let low, let high): "range \(low)-\(high)|\(name)"
        case .fixed(let reps): "fixed \(reps)|\(name)"
        case .tier(let t): "tier \(t)|\(name)"
        case .week: "week|\(name)"
        case .ladder(let of, _): "tm|\(of)"
        }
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

    /// The days in the order they come round, for this many days a week.
    func rotation(perWeek: Int) -> [ProgramDay] {
        trims ? Array(days.prefix(max(1, min(days.count, perWeek)))) : days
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
    /// The tier stage it ran on.
    var stage: Int = 0
}

/// One set as it was logged, for the program's memory.
nonisolated struct DoneSet: Hashable, Sendable {
    /// The set's place in the lift, from 0.
    var position: Int
    var weight: Int
    var reps: Int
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
    /// Eased only by a Hold (amber) day: same weights, fewer sets. Every
    /// rep made still moves the lift on; a miss doesn't count. Nil in days
    /// saved before this existed (they read as before: never counted).
    var amber: Bool? = nil
}

/// A program workout started and not yet finished.
nonisolated struct OpenDay: Codable, Hashable, Sendable {
    /// Which finished-workout count it was started on.
    var session: Int
    var slots: [Prescribed]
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
}

// MARK: - The rules

/// The progression rules, pure, so the maths is tested on its own.
enum ProgramRules {
    /// Double progression. Every planned set at the top of the range: the
    /// next weight up (when there is one), every set back at the bottom.
    /// Every set under the bottom: one weight lighter (when there is one).
    /// Otherwise the same weight and one more rep a set, inside the range.
    static func doubleProgression(weight: Int, reps: [Int], planned: Int, sets: Int, low: Int, high: Int,
                                  heavier: Int?, lighter: Int?) -> (weight: Int, reps: [Int]) {
        let n = max(1, sets)
        let bottom = Array(repeating: low, count: n)
        guard !reps.isEmpty else { return (weight, bottom) }
        let needed = max(1, planned > 0 ? planned : reps.count)
        if reps.count >= needed, reps.allSatisfy({ $0 >= high }) {
            if let heavier { return (heavier, bottom) }
            return (weight, Array(repeating: high, count: n))
        }
        if reps.allSatisfy({ $0 < low }), let lighter { return (lighter, bottom) }
        let next: [Int] = (0..<n).map { i in
            let last = i < reps.count ? reps[i] : (reps.last ?? low)
            return min(high, max(low, last + 1))
        }
        return (weight, next)
    }

    /// Linear: up by `inc` after a session that made every rep; the same
    /// weight after a miss; after `limit` misses in a row, 10% lighter.
    static func linear(_ m: SlotMemory, inc: Int, limit: Int) -> Int {
        if m.hit { return m.weight + inc }
        if m.misses >= limit { return ProgramMath.round(Double(m.weight) * 0.9) }
        return m.weight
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
    /// a miss moves to the next stage at the same weight; a miss on the
    /// last stage starts again on the first at 85%.
    static func tier(_ m: SlotMemory, count: Int, inc: Int) -> (stage: Int, weight: Int) {
        if m.hit { return (min(m.stage, count - 1), m.weight + inc) }
        if m.stage + 1 < count { return (m.stage + 1, m.weight) }
        return (0, ProgramMath.round(Double(m.weight) * 0.85))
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

    /// What a finished slot leaves in memory, or nil to leave it as it was:
    /// nothing logged, a lightened day, or a slot that keeps no memory. A
    /// Hold day (amber: same weights, fewer sets) counts when every rep was
    /// made, so a lifter often on Hold still moves on; its misses never
    /// count. A lighter week or a Back off day never counts either way.
    static func remember(_ p: Prescribed, done: [DoneSet], before: SlotMemory?) -> SlotMemory? {
        guard !done.isEmpty else { return nil }
        let ordered = done.sorted { $0.position < $1.position }
        let top = ordered.map(\.weight).max() ?? 0
        let reps = ordered.map(\.reps)
        let made = ordered.count >= p.reps.count && zip(ordered, p.reps).allSatisfy { pair in pair.0.reps >= pair.1 }
        let hit = made && (top >= p.weight)
        if p.eased {
            // A training max moves only on its all-out set, which Hold drops.
            guard p.amber == true, hit, p.kind != .trainingMax else { return nil }
        }
        // Every rep made at more than was asked: that's where the lift is.
        // A first day on the empty bar catches up in one session; a miss at
        // a heavier weight proves nothing, so the asked weight stays.
        let proven = hit ? max(p.weight, top) : p.weight
        switch p.kind {
        case .none:
            return nil
        case .range:
            return SlotMemory(weight: top, reps: reps, hit: hit, planned: p.reps.count)
        case .linear, .record:
            let limit = p.kind == .linear ? 3 : 2
            let missed = before?.misses ?? 0
            let carried = missed >= limit ? 0 : missed
            return SlotMemory(weight: proven, reps: reps, hit: hit, planned: p.reps.count, misses: hit ? 0 : carried + 1)
        case .tier:
            return SlotMemory(weight: proven, reps: reps, hit: hit, planned: p.reps.count, stage: p.stage)
        case .trainingMax:
            guard let tm = p.trainingMax, let test = p.testSet,
                  let set = ordered.first(where: { $0.position == test }) else { return nil }
            var next = tm + trainingMaxBump(reps: set.reps, lower: p.lower)
            // The all-out set done heavier than asked: the max starts from
            // that set (90% of its estimated max) when that's higher.
            if set.weight > p.weight, let e = SmartSets.estimatedMax(weight: set.weight, reps: set.reps) {
                next = max(next, ProgramMath.round(Double(e) * 0.9))
            }
            return SlotMemory(weight: next, reps: reps, hit: true, planned: p.reps.count)
        }
    }
}

// MARK: - Kit

/// The kit a program can use: a barbell station, the stations you have, and
/// a commercial gym's cables, machines and bells. Dumbbells and the floor
/// are always there.
struct ProgramKit: Hashable {
    var barbell: Bool
    var stations: Set<Station>
    var machines: Bool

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
        case .dumbbell, .bodyweight: return true
        case .kettlebell, .cable, .machine, .weighted, .assisted: return machines
        }
    }

    /// Barbell programs need the barbell station; dumbbell ones fit any kit.
    func fits(_ p: TrainingProgram) -> Bool { p.needs == .barbell ? barbell : true }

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

        /// No log, a full gym, the standard rack, as written.
        static let fresh = Inputs(kit: .gym, readiness: .green, estimate: { _ in nil }, rack: .standard,
                                  stack: { $0 == .machine ? 10 : 5 })
    }

    // MARK: From the app

    /// Today's day of the program you're on, from your run and log.
    static func today(_ program: TrainingProgram, readiness: ProgramMath.Readiness) -> ProgramDayPlan? {
        guard let plan = ProgramCatalog.plan(program.id) else { return nil }
        let inputs = Inputs(kit: KitFit.kit, readiness: readiness, estimate: { estimate($0) },
                            rack: Loading.dumbbellRack, stack: { Loading.step($0) },
                            unit: Loading.unit, kiloStack: { Loading.stepValue($0) })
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
    /// the same memory and kit, readiness as written (it isn't known yet).
    /// Train's cards for the days to come.
    static func ahead(_ program: TrainingProgram, by k: Int) -> ProgramDayPlan? {
        guard let plan = ProgramCatalog.plan(program.id) else { return nil }
        let inputs = Inputs(kit: KitFit.kit, readiness: .green, estimate: { estimate($0) },
                            rack: Loading.dumbbellRack, stack: { Loading.step($0) },
                            unit: Loading.unit, kiloStack: { Loading.stepValue($0) })
        var run = ProgramRun.run(for: program)
        // The screenshot walk's day, as `today` reads it. UI tests only.
        if Motion.uiTesting, let done = Int(UserDefaults.standard.string(forKey: "programDone") ?? "") {
            run.done = max(0, done)
        }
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

    /// Your estimated max for a lift: the best set logged on this phone,
    /// else, for the four main lifts, one you gave at setup. Nil with
    /// neither: the lift starts at the lightest the kit makes.
    static func estimate(_ name: String) -> Int? {
        let logged = LiftHistory.sets(for: name)
            .compactMap { SmartSets.estimatedMax(weight: $0.weight, reps: $0.reps) }
            .max()
        if let logged, logged > 0 { return logged }
        return MainLift.allCases.first { $0.exercise == name }?.estimated
    }

    // MARK: The day

    /// The library lift a slot runs on with this kit: its own, else its
    /// stand-in, else none (the slot is left out).
    static func exercise(for slot: ProgramSlot, kit: ProgramKit) -> Exercise? {
        if let e = ExerciseLibrary.named(slot.lift), kit.allows(e) { return e }
        if let alt = slot.alt, let e = ExerciseLibrary.named(alt), kit.allows(e) { return e }
        return nil
    }

    /// The day's slots as your run has them: your edit of the day, else the program's.
    static func slots(_ plan: ProgramPlan, run: ProgramProgress) -> (day: ProgramDay, cursor: ProgramCursor)? {
        let rotation = plan.rotation(perWeek: run.perWeek)
        guard !rotation.isEmpty else { return nil }
        let cursor = ProgramCursor(done: run.done, perWeek: run.perWeek, dayCount: rotation.count, weeks: plan.weeks)
        return (run.edits["\(cursor.day)"] ?? rotation[cursor.day], cursor)
    }

    /// The lift id a slot's lift gets: unique in the day, and it says which slot it was.
    static func liftID(_ e: Exercise, slot: Int) -> String { "\(e.id)-p\(slot)" }

    /// The slot a program lift came from, or nil for any other lift.
    static func slotIndex(_ id: String) -> Int? {
        guard let r = id.range(of: "-p", options: .backwards) else { return nil }
        return Int(id[r.upperBound...])
    }

    static func day(_ plan: ProgramPlan, run: ProgramProgress, inputs: Inputs) -> ProgramDayPlan? {
        guard let found = slots(plan, run: run) else { return nil }
        let day = found.day, cursor = found.cursor
        let deload = plan.block && (cursor.week == (plan.weeks ?? 0) - 1)
        var items: [TodayWorkout.Item] = []
        var asked: [Prescribed] = []
        var ids: [Int: String] = [:]
        for (k, slot) in day.slots.enumerated() {
            guard let e = exercise(for: slot, kit: inputs.kit) else { continue }
            let made = prescribe(slot, index: k, e, run: run, cursor: cursor, block: plan.block, deload: deload, inputs: inputs)
            guard !made.sets.isEmpty else { continue }
            let id = liftID(e, slot: k)
            guard !ids.values.contains(id) else { continue }
            let reps = made.sets.last?.reps ?? e.defaultReps
            let top = made.sets.map(\.weight).max() ?? 0
            let lift = Lift.planned(e, scheme: "\(made.sets.count) × \(reps)", weight: top)
                .programmed(id: id, name: e.name, sets: made.sets.count, reps: reps, today: top, rest: slot.rest)
            items.append(TodayWorkout.Item(lift: lift, sets: made.sets))
            asked.append(made.asked)
            ids[k] = id
        }
        let groups = supersets(day.slots, ids: ids)
        return ProgramDayPlan(name: day.name, items: items, pairs: groups.pairs, pairRest: groups.rest, cursor: cursor,
                              deload: deload, note: note(plan, cursor: cursor, deload: deload), readiness: inputs.readiness,
                              open: OpenDay(session: run.done, slots: asked))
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

    /// The day's one line: reps in the tank through a block, or its lighter week.
    private static func note(_ plan: ProgramPlan, cursor: ProgramCursor, deload: Bool) -> String? {
        guard plan.block else { return nil }
        if deload { return "Lighter week, easy sets" }
        let left = max(1, 4 - cursor.week)
        return left == 1 ? "Leave 1 rep in the tank" : "Leave \(left) reps in the tank"
    }

    /// A block's sets for a week: about 1.3, 1.6 then 2 times the first
    /// week's, and the first week's again on the lighter week.
    static func blockSets(_ base: Int, week: Int, deload: Bool) -> Int {
        guard !deload else { return base }
        let scale: [Double] = [1, 1.3, 1.6, 2]
        return max(1, Int((Double(base) * scale[min(3, max(0, week))]).rounded()))
    }

    private struct Made {
        let sets: [TodayWorkout.PlannedSet]
        let asked: Prescribed
    }

    // swiftlint:disable:next function_body_length
    private static func prescribe(_ slot: ProgramSlot, index k: Int, _ e: Exercise, run: ProgramProgress, cursor: ProgramCursor,
                                  block: Bool, deload: Bool, inputs: Inputs) -> Made {
        let key = slot.key(e.name)
        let memory = run.memory[key]
        let lower = isLower(e)
        let inc = increment(slot.inc > 0 ? slot.inc : (lower ? 10 : 5), inputs)
        var sets: [TodayWorkout.PlannedSet]
        var kind: Prescribed.Kind = .none
        var stage = 0
        var tm: Int?
        var test: Int?
        switch slot.scheme {
        case .range(let low, let high):
            kind = .range
            let n = block ? blockSets(slot.sets, week: cursor.week, deload: deload) : slot.sets
            var weight: Int
            var reps: [Int]
            if let m = memory {
                let r = ProgramRules.doubleProgression(weight: m.weight, reps: m.reps, planned: m.planned, sets: n,
                                                       low: low, high: high, heavier: heavier(m.weight, e, inc: 0, inputs),
                                                       lighter: lighterStep(m.weight, e, inputs))
                weight = r.weight
                reps = r.reps
            } else {
                weight = start(e, reps: low + 2, inputs)
                reps = Array(repeating: low, count: n)
            }
            if deload {
                weight = lighterStep(weight, e, inputs) ?? weight
                reps = Array(repeating: low, count: n)
            }
            sets = reps.map { TodayWorkout.PlannedSet(weight: weight, reps: $0) }
        case .fixed(let reps):
            kind = .linear
            let weight = memory.map { snap(ProgramRules.linear($0, inc: inc, limit: 3), e, inputs) } ?? start(e, reps: reps + 4, inputs)
            sets = Array(repeating: TodayWorkout.PlannedSet(weight: weight, reps: reps), count: max(1, slot.sets))
        case .tier(let t):
            kind = .tier
            let stages = ProgramRules.stages(t)
            let first = start(e, reps: t == 1 ? 7 : 14, inputs)
            let next = memory.map { ProgramRules.tier($0, count: stages.count, inc: inc) } ?? (stage: 0, weight: first)
            stage = next.stage
            let weight = snap(next.weight, e, inputs)
            let s = stages[stage]
            sets = (0..<s.sets).map { i in
                TodayWorkout.PlannedSet(weight: weight, reps: s.reps, allOut: t == 1 && i == s.sets - 1)
            }
        case .week(let d):
            let first = start(e, reps: 6, inputs)
            let best = memory.map { $0.hit ? $0.weight : max(0, $0.weight - inc) } ?? first
            let weight: Int
            switch d {
            case .record:
                kind = .record
                weight = memory.map { snap(ProgramRules.linear($0, inc: inc, limit: 2), e, inputs) } ?? first
            case .volume:
                weight = snap(ProgramMath.round(Double(best) * 0.9), e, inputs)
            case .light:
                weight = snap(ProgramMath.round(Double(best) * 0.72), e, inputs)
            }
            sets = Array(repeating: TodayWorkout.PlannedSet(weight: weight, reps: 5), count: max(1, slot.sets))
        case .ladder(let of, let list):
            let trainingMax = run.memory["tm|\(of)"]?.weight ?? startingMax(of, e, inputs)
            sets = list.map { s in
                TodayWorkout.PlannedSet(weight: snap(ProgramMath.round(Double(trainingMax) * Double(s.percent) / 100), e, inputs),
                                        reps: s.reps, allOut: s.allOut)
            }
            if of == e.name, let i = list.firstIndex(where: { $0.allOut && ($0.percent >= 95) }) {
                kind = .trainingMax
                tm = trainingMax
                test = i
            }
        }
        let eased = deload || inputs.readiness != .green
        sets = ProgramRules.ease(sets, readiness: inputs.readiness, bodyweight: e.equipment == .bodyweight) { w in
            lighterTenth(w, e, inputs)
        }
        let asked = Prescribed(slot: k, key: key, kind: kind, weight: sets.map(\.weight).max() ?? 0, reps: sets.map(\.reps),
                               stage: stage, eased: eased, lower: lower, trainingMax: tm, testSet: test,
                               amber: !deload && inputs.readiness == .amber)
        return Made(sets: sets, asked: asked)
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

    /// A first weight for a lift with no memory: from your estimated max
    /// (your own log), set to leave a couple of reps in the tank at `reps`.
    /// With none, the lightest the kit makes: the empty bar, the lightest
    /// pair, two pins. Never a made-up number; a first session done
    /// heavier is remembered (`ProgramRules.remember`).
    static func start(_ e: Exercise, reps: Int, _ inputs: Inputs) -> Int {
        guard e.equipment != .bodyweight else { return 0 }
        if let est = inputs.estimate(e.name), est > 0 {
            return snap(Int((Double(est) / (1 + Double(reps) / 30)).rounded()), e, inputs)
        }
        return snap(e.startWeight, e, inputs)
    }

    /// A training max to start a ladder from: 90% of your estimated max,
    /// else one that puts every set on the empty bar (the all-out set then
    /// moves it up session by session).
    private static func startingMax(_ of: String, _ e: Exercise, _ inputs: Inputs) -> Int {
        if let est = inputs.estimate(of), est > 0 { return ProgramMath.round(Double(est) * 0.9) }
        let base = ExerciseLibrary.named(of) ?? e
        return ProgramMath.round(Double(base.startWeight))
    }

    /// The nearest weight the kit can make: a pair you own, a real bell, a
    /// pin on the stack, a bar loaded to 5 lb (never under the bar).
    static func snap(_ w: Int, _ e: Exercise, _ inputs: Inputs) -> Int {
        if inputs.unit == .kg, let kilo = kiloSnap(w, e, inputs) { return kilo }
        switch e.equipment {
        case .dumbbell: return inputs.rack.heaviest > 0 ? inputs.rack.nearest(w) : w
        case .kettlebell: return Loading.kettlebells.min { abs($0 - w) < abs($1 - w) } ?? w
        case .barbell: return max(45, ProgramMath.round(Double(w)))
        case .cable, .machine:
            let s = max(1, inputs.stack(e.equipment))
            return max(s, Int((Double(w) / Double(s)).rounded()) * s)
        case .weighted, .assisted: return max(0, ProgramMath.round(Double(w)))
        case .bodyweight: return 0
        }
    }

    /// The next weight up: the next pair you own, the next bell, a heavier
    /// bar (`inc`, or 5), the next pin, less assist. Nil where there's none.
    static func heavier(_ w: Int, _ e: Exercise, inc: Int, _ inputs: Inputs) -> Int? {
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
            case .dumbbell, .bodyweight:
                break
            }
        }
        switch e.equipment {
        case .dumbbell: return inputs.rack.next(after: w)
        case .kettlebell: return Loading.kettlebells.first { $0 > w }
        case .barbell, .weighted: return w + (inc > 0 ? inc : 5)
        case .cable, .machine: return w + max(1, inputs.stack(e.equipment))
        case .assisted: return w > 0 ? max(0, w - 5) : nil
        case .bodyweight: return nil
        }
    }

    /// One weight down, or nil where there's none.
    static func lighterStep(_ w: Int, _ e: Exercise, _ inputs: Inputs) -> Int? {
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
            case .dumbbell, .bodyweight:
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
        case .bodyweight: return nil
        }
    }

    /// About 10% lighter, on kit you own, for a red day.
    static func lighterTenth(_ w: Int, _ e: Exercise, _ inputs: Inputs) -> Int {
        let aim = Int((Double(w) * 0.9).rounded())
        switch e.equipment {
        case .dumbbell: return inputs.rack.atOrBelow(aim) ?? inputs.rack.lightest
        case .assisted: return inputs.unit == .kg ? kilos(w, plus: KiloKit.barStep, grid: KiloKit.barStep) : w + 5
        case .bodyweight: return w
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
        case .dumbbell, .bodyweight:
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
    /// The runs of programs you switched away from, by program id.
    static let shelfKey = "programRunShelf"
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
        guard let data = try? JSONEncoder().encode(run) else { return }
        var shelf = self.shelf
        if let outgoing = saved, outgoing.program != run.program { shelf[outgoing.program] = outgoing }
        shelf[run.program] = nil
        keep(shelf)
        defaults.set(data, forKey: key)
    }

    /// The runs of programs you're not on, by program id.
    static var shelf: [String: ProgramProgress] {
        guard let data = defaults.data(forKey: shelfKey),
              let shelf = try? JSONDecoder().decode([String: ProgramProgress].self, from: data) else { return [:] }
        return shelf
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
        let said = UserDefaults.standard.object(forKey: "daysPerWeek") as? Int ?? program.days.lowerBound
        return min(program.days.upperBound, max(program.days.lowerBound, said))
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
            save(run)
        } else {
            start(program, perWeek: days, now: now)
        }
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
            var shelf = self.shelf
            shelf[program.id] = nil
            keep(shelf)
        }
    }

    /// A program workout started: what it asked, for when it's finished.
    static func open(_ program: TrainingProgram, day: OpenDay) {
        var current = run(for: program)
        current.open = day
        save(current)
    }

    /// A program workout finished: what you did goes into each slot's
    /// memory and the run moves to the next day. False when the program
    /// isn't one this runs (the waves move on their own).
    @discardableResult
    static func finish(_ program: TrainingProgram?, done: [Int: [DoneSet]]) -> Bool {
        guard let program, program.kind != .waves, ProgramCatalog.plan(program.id) != nil else { return false }
        var current = run(for: program)
        if let open = current.open, open.session == current.done {
            for p in open.slots {
                guard let m = ProgramRules.remember(p, done: done[p.slot] ?? [], before: current.memory[p.key]) else { continue }
                current.memory[p.key] = m
            }
        }
        current.open = nil
        current.done += 1
        save(current)
        return true
    }

    /// Edit on a program day: the lifts as you left them become that day
    /// for every time it comes round. A lift kept or swapped keeps its slot's
    /// scheme and rest; a new one gets a rep range from the library.
    static func edit(_ program: TrainingProgram, lifts: [Lift], name: String, kit: ProgramKit = KitFit.kit) {
        guard let plan = ProgramCatalog.plan(program.id) else { return }
        var current = run(for: program)
        guard let found = ProgramEngine.slots(plan, run: current) else { return }
        let day = found.day
        var slots: [ProgramSlot] = []
        for lift in lifts {
            if let k = ProgramEngine.slotIndex(lift.id), day.slots.indices.contains(k) {
                var s = day.slots[k]
                // Swapped: not the lift this slot shows on your kit.
                if lift.name != ProgramEngine.exercise(for: s, kit: kit)?.name {
                    s.lift = lift.name
                    s.alt = nil
                    if case .range = s.scheme {} else { s.scheme = Self.range(for: lift) }
                }
                if case .range = s.scheme { s.sets = max(1, lift.sets) }
                if case .fixed = s.scheme { s.sets = max(1, lift.sets) }
                if case .week = s.scheme { s.sets = max(1, lift.sets) }
                slots.append(s)
            } else {
                slots.append(ProgramSlot(lift: lift.name, sets: max(1, lift.sets), scheme: Self.range(for: lift), rest: lift.restSeconds))
            }
        }
        guard !slots.isEmpty else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        current.edits["\(found.cursor.day)"] = ProgramDay(name: clean.isEmpty ? day.name : clean, slots: slots)
        save(current)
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
