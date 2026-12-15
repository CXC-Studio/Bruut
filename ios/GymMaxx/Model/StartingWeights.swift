import Foundation

/// Build 21 (approved by the owner): a program starts at the lifter's own
/// weights instead of holding everyone on the lightest weight the kit makes.
///
/// - During a lift's first `window` visits in a program (visits that wrote
///   its memory), a fully completed set at a different weight than asked
///   becomes the lift's working weight for the next visit: the heaviest such
///   set, when the kit makes exactly that weight. The lifter typed it and did
///   it. On a training-max lift that set's estimated max sets the training
///   max instead (90% of it, the same share a new estimate starts from), and
///   only ever upward.
/// - A weight above `ceiling` is a typo: it is never adopted or typed.
/// - After the window the step-per-visit and cap rules apply unchanged.
/// - A memory saved before build 21 has no visit count and counts as past
///   the window, so a run already under way behaves as it did.
nonisolated enum StartingWeights {
    /// Visits on a lift that can still adopt the lifter's own weight.
    static let window = 2
    /// Pounds. Nothing over this is adopted from a set or taken as typed.
    static let ceiling = 1_000
    /// A training max from an adopted set: this share of its estimated max.
    static let trainingMaxPercent = 90

    /// Visits that wrote this memory, for the window.
    static func visits(_ m: SlotMemory?) -> Int {
        guard let m else { return 0 }
        if let visits = m.visits { return max(0, visits) }
        return m.reps.isEmpty && m.scoredAt == nil ? 0 : window
    }

    static func nextVisits(after m: SlotMemory?) -> Int { min(window, visits(m) + 1) }
}

/// Build 21: a break is counted from the lifter's last workout of any kind,
/// not from each lift's last scored visit. A lift done once a week keeps an
/// earned step after one unfinished session, and a slow rotation still moves.
/// A lift that has not been done for more than `liftDays` while the lifter
/// kept training is still repeated once before it increases.
nonisolated enum BreakRule {
    /// No workout of any kind for this many days: repeat before increasing.
    static let anyWorkoutDays = 14
    /// This lift not done for more than this many days: repeat before increasing.
    static let liftDays = 28

    /// `liftGap`: whole days since this lift's last scored visit (negative
    /// for a date in the future). `sinceAnyWorkout`: whole days since the
    /// last workout of any kind, nil when unknown (then the lift's own gap).
    static func holds(liftGap: Int, sinceAnyWorkout: Int?) -> Bool {
        guard liftGap >= 0 else { return true }
        guard liftGap >= anyWorkoutDays else { return false }
        guard liftGap <= liftDays else { return true }
        return max(0, min(liftGap, sinceAnyWorkout ?? liftGap)) >= anyWorkoutDays
    }
}

extension ProgramRules {
    /// The lifter's own weight during a lift's first visits, when the visit
    /// could not score as asked because the sets were at another weight.
    /// `loads` says whether the kit makes a weight exactly; `bar` is the
    /// floor for a training max. Nil: nothing to adopt, memory unchanged.
    static func adoption(_ p: Prescribed, done: [DoneSet], before: SlotMemory?, scoredAt: Date?,
                         equipment: Equipment, bar: Int, loads: (Int) -> Bool) -> SlotMemory? {
        guard let unit = p.loadUnit, !p.eased, p.amber != true, p.recheck != true, p.repStyle == nil,
              !p.reps.isEmpty, p.reps.allSatisfy({ $0 > 0 }), p.kind != .none || p.trainingMax != nil,
              equipment != .bodyweight, equipment != .assisted, equipment != .weighted, equipment != .band,
              StartingWeights.visits(before) < StartingWeights.window else { return nil }
        let weights = p.weights ?? Array(repeating: p.weight, count: p.reps.count)
        guard weights.count == p.reps.count else { return nil }
        let completed = done.filter { set in
            p.reps.indices.contains(set.position) && set.reps >= p.reps[set.position] &&
                (1...StartingWeights.ceiling).contains(set.weight)
        }
        guard !completed.isEmpty else { return nil }
        let visits = StartingWeights.nextVisits(after: before)
        if let tm = p.trainingMax {
            func estimate(_ set: DoneSet) -> Int {
                SmartSets.estimatedMax(weight: set.weight, reps: min(set.reps, 10)) ?? 0
            }
            guard let best = completed.max(by: { (estimate($0), $0.weight) < (estimate($1), $1.weight) }),
                  best.weight != weights[best.position], estimate(best) > 0 else { return nil }
            let share = Double(estimate(best)) * Double(StartingWeights.trainingMaxPercent) / 100
            let derived = max(bar, ProgramMath.round(share, step: 5, unit: unit))
            guard derived > tm, derived <= StartingWeights.ceiling else { return nil }
            return SlotMemory(weight: derived, reps: [], hit: false, planned: p.reps.count, stage: p.stage,
                              loadUnit: unit, stationID: p.stationID, scoredAt: scoredAt, baseSets: p.baseSets,
                              bar: p.ladderBar, plates: p.ladderPlates, visits: visits, adoptedFrom: best.weight)
        }
        guard let best = completed.map(\.weight).max(), best != p.weight, loads(best) else { return nil }
        return SlotMemory(weight: best, reps: [], hit: false, planned: p.reps.count, stage: p.stage,
                          loadUnit: unit, stationID: p.stationID, scoredAt: scoredAt, baseSets: p.baseSets,
                          bar: p.ladderBar, plates: p.ladderPlates, visits: visits, adoptedFrom: best)
    }
}

extension ProgramMath {
    /// Training Max Waves, build 21: while a lift's training max is still the
    /// empty bar, a main set logged heavier than asked and fully completed
    /// sets the max: `percent` of the best such set's estimated max. Returns
    /// the weight lifted and the new max, or nil.
    static func startingMax(tm: Int, bar: Int, asked: [(weight: Int, reps: Int)], logged: [(weight: Int, reps: Int)],
                            percent: Int, unit: WeightUnit) -> (from: Int, max: Int)? {
        guard tm <= bar else { return nil }
        let completed = zip(logged, asked).compactMap { row, target -> (weight: Int, reps: Int)? in
            row.reps >= target.reps && row.weight > target.weight && row.weight <= StartingWeights.ceiling ? row : nil
        }
        func estimate(_ set: (weight: Int, reps: Int)) -> Int {
            SmartSets.estimatedMax(weight: set.weight, reps: min(set.reps, 10)) ?? 0
        }
        guard let best = completed.max(by: { (estimate($0), $0.weight) < (estimate($1), $1.weight) }),
              estimate(best) > 0 else { return nil }
        let derived = max(bar, round(Double(estimate(best)) * Double(percent) / 100, step: 5, unit: unit))
        guard derived > tm, derived <= StartingWeights.ceiling else { return nil }
        return (best.weight, derived)
    }
}
