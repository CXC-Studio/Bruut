import Foundation

/// Build 21: two answers for a personal routine that is stuck, both read from
/// the routine's own recent visits. Nothing here writes a saved setting: the
/// rule only chooses the next targets, as it does every visit, and says why.
///
/// - A way back after a big equipment step (the progression setup with a
///   range): when the weight has stepped up from the routine's own weight and
///   `stepBackVisits` visits in a row have every set under the fewest reps,
///   go back one equipment step and build to `widenBy` more reps than the
///   range's top (at most `widenTop`, never lower than the lifter's own top)
///   before taking that step again. The saved range is not changed; the reason
///   line says what the retry builds to.
/// - A stall answer (`dropAfterMisses`): after `misses` scored visits in a row
///   that miss the same target, about 10% lighter (snapped to a weight the
///   kit makes, at least one step) with the same reps. Repeat in Targets keeps
///   the weight for that day. The progression setup and the plain rule only;
///   the older saved styles behave as before.
/// - Build 22, a floor under the stall answer: after `cutLimit` cuts on the
///   same lift with no visit in between that met every target, the weight
///   holds and the reason line suggests a lower rep target or another
///   exercise instead of a third cut. Repeated cuts never slide to the bar.
///
/// Build 22: a scored visit includes a set that was tried and got no reps.
/// A visit is scored when every planned set is ticked at the asked weight,
/// whatever its reps (0 included). A lift that is skipped, has a planned set
/// left unticked, or sits in a stopped or temporary workout is not scored,
/// and ends the run of visits these rules read.
enum RoutineStall {
    /// The owner can switch the stall answer off here (approved tentatively).
    static let dropAfterMisses = true
    /// Scored visits in a row that miss the same target before the drop.
    static let misses = 3
    /// Build 22: cuts since the last visit that met every target, after which
    /// the weight holds and a change is suggested instead.
    static let cutLimit = 2
    /// Build 22: the suggested lower rep target is this many under the one missed.
    static let fewerReps = 2
    /// Visits in a row with every set under the fewest reps before going back.
    static let stepBackVisits = 2
    /// Reps added to the top of the range before the step is retried.
    static let widenBy = 2
    /// The highest top a retry builds to.
    static let widenTop = 20
    /// Visits read from the routine's history, newest first.
    static let historyLimit = 24

    /// One complete, ordinary visit: what was asked and the rows logged at
    /// the asked weight, in target order.
    struct Visit: Equatable {
        var requested: [Progression.Numbers]
        var actual: [Progression.Numbers]

        var complete: Bool {
            !requested.isEmpty && actual.count == requested.count &&
                zip(actual, requested).allSatisfy { $0.weight == $1.weight }
        }

        /// Every set under `low` (the weaker side on a one-side lift).
        func underLow(_ low: Int) -> Bool {
            complete && actual.allSatisfy { min($0.reps, $0.repsRight ?? $0.reps) < low }
        }

        /// At least one set short of its target.
        var missed: Bool {
            complete && zip(actual, requested).contains { row, target in
                !Progression.hit(row, target.reps) || (target.repsRight.map { (row.repsRight ?? 0) < $0 } ?? false)
            }
        }
    }

    private static func uniform(_ sets: [Progression.Numbers]) -> Bool {
        guard let first = sets.first else { return false }
        return sets.allSatisfy { $0.weight == first.weight }
    }

    private static func loaded(_ kit: Progression.Kit) -> Bool {
        kit.equipment != .bodyweight && kit.equipment != .assisted && kit.equipment != .weighted && kit.equipment != .band
    }

    /// The setup with a range is the only style that steps back.
    static func stepsBack(_ style: RepStyle) -> Bool {
        style.isSetup && style.kind == .paced && style.low < style.high && style.paused != true && !style.maintaining
    }

    /// The top a retry builds to: two more reps, at most 20, never lower
    /// than the lifter's own top.
    static func widened(_ style: RepStyle) -> Int {
        style.high >= widenTop ? style.high : min(widenTop, style.high + widenBy)
    }

    /// One equipment step lighter: the previous pair or bell, one pin, one
    /// bar or belt step the plates make. Nil where there is none.
    static func stepDown(_ weight: Int, kit: Progression.Kit) -> Int? {
        guard loaded(kit) || kit.equipment == .weighted, kit.equipment != .assisted,
              (1...100_000).contains(weight) else { return nil }
        switch kit.equipment {
        case .dumbbell:
            guard kit.rack.unit.rawValue == kit.unit.rawValue else { return nil }
            return kit.rack.previous(before: weight)
        case .kettlebell:
            return kit.bells.last { $0 < weight }
        case .cable, .machine:
            let step = kit.unit == .kg ? kit.kiloStep : Double(kit.step)
            guard let pin = Progression.pinAtOrBelow(weight - 1, step: step, unit: kit.unit), pin < weight else { return nil }
            return pin
        case .barbell, .weighted:
            let step = kit.unit == .kg ? max(0.5, kit.kiloStep) : Double(max(1, kit.step))
            let floor = kit.equipment == .barbell ? kit.barPounds : 0
            let start = Units.value(weight, kit.unit)
            for n in 1...400 {
                let candidate = Units.pounds(start - Double(n) * step, kit.unit)
                guard candidate >= floor, candidate >= 0 else { return nil }
                if candidate >= weight { continue }
                if kit.equipment == .barbell, let plates = kit.plates, !Self.loads(candidate, kit: kit, plates: plates) { continue }
                return candidate
            }
            return nil
        case .bodyweight, .assisted, .band:
            return nil
        }
    }

    private static func loads(_ weight: Int, kit: Progression.Kit, plates: [Double]) -> Bool {
        weight >= kit.barPounds && Plates.perSide(Units.value(weight, kit.unit),
                                                  bar: Units.value(kit.barPounds, kit.unit), plates: plates).left == 0
    }

    /// The weight the kit makes nearest 90% of `weight` (a tie goes
    /// lighter), and always at least one step lighter.
    static func tenPercentOff(_ weight: Int, kit: Progression.Kit) -> Int? {
        let aim = Units.value(weight, kit.unit) * 0.9
        var above: Int?
        var current = weight
        for _ in 0..<400 {
            guard let next = stepDown(current, kit: kit) else { break }
            let value = Units.value(next, kit.unit)
            if value <= aim + 1e-9 {
                guard let above else { return next }
                return aim - value <= Units.value(above, kit.unit) - aim + 1e-9 ? next : above
            }
            above = next
            current = next
        }
        return above
    }

    /// The way back after a big step: nil unless it applies.
    static func stepBack(style: RepStyle, kit: Progression.Kit, routineWeight: Int, visits: [Visit]) -> Progression.Plan? {
        guard stepsBack(style), loaded(kit), visits.count >= stepBackVisits else { return nil }
        let run = Array(visits.prefix(stepBackVisits))
        let asked = run[0].requested
        guard uniform(asked), run.allSatisfy({ $0.requested == asked }), asked.allSatisfy({ $0.reps == style.low }),
              let weight = asked.first?.weight, weight > routineWeight,
              run.allSatisfy({ $0.underLow(style.low) }),
              let back = stepDown(weight, kit: kit), back >= routineWeight else { return nil }
        let rows = asked.map { Progression.Numbers(weight: back, reps: style.low, repsRight: $0.repsRight == nil ? nil : style.low) }
        let reason = "\(Units.text(weight, kit.unit)) was too big a jump from \(Units.number(back, kit.unit)): " +
            "back to \(Units.text(back, kit.unit)), building to \(widened(style)) before the next step."
        return Progression.Plan(sets: rows, reason: reason, choice: .lighter)
    }

    /// The top to build to at today's weight: the range's own, or after a
    /// step back from the next weight up, `widened`.
    static func top(style: RepStyle, kit: Progression.Kit, visits: [Visit]) -> Int {
        guard stepsBack(style), let first = visits.first, uniform(first.requested),
              let weight = first.requested.first?.weight else { return style.high }
        var j = 0
        while j < visits.count, uniform(visits[j].requested), visits[j].requested.first?.weight == weight { j += 1 }
        guard j + stepBackVisits <= visits.count else { return style.high }
        let run = Array(visits[j..<(j + stepBackVisits)])
        let asked = run[0].requested
        guard uniform(asked), let above = asked.first?.weight, above > weight, stepDown(above, kit: kit) == weight,
              run.allSatisfy({ $0.requested == asked }), asked.allSatisfy({ $0.reps == style.low }),
              run.allSatisfy({ $0.underLow(style.low) }) else { return style.high }
        return widened(style)
    }

    /// Build 22: cuts (a lighter weight than the visit before) among the
    /// newest visits that each missed a target, that is since the newest
    /// visit that met every target.
    static func cuts(in visits: [Visit]) -> Int {
        let run = Array(visits.prefix { $0.missed })
        guard run.count > 1 else { return 0 }
        return zip(run, run.dropFirst()).filter { newer, older in
            guard let now = newer.requested.first?.weight, let before = older.requested.first?.weight else { return false }
            return now < before
        }.count
    }

    /// The stall answer: nil unless it applies.
    static func drop(kit: Progression.Kit, visits: [Visit]) -> Progression.Plan? {
        guard dropAfterMisses, loaded(kit), visits.count >= misses else { return nil }
        let run = Array(visits.prefix(misses))
        let asked = run[0].requested
        guard uniform(asked), run.allSatisfy({ $0.requested == asked && $0.missed }),
              let weight = asked.first?.weight else { return nil }
        // Build 22: two cuts without a full visit between them. Hold the
        // weight and suggest a change; never cut a third time. A whole
        // history window of misses holds too, so the floor cannot lapse once
        // the earlier cuts are out of reach.
        let twice = cuts(in: visits) >= cutLimit
        let longRun = visits.count >= historyLimit && visits.allSatisfy(\.missed)
        if twice || longRun, let fewest = asked.map(\.reps).min() {
            let lower = max(1, fewest - fewerReps)
            let lead = twice ? "Cut twice since your last full visit" : "\(historyLimit) visits short of the targets"
            let reason = "\(lead): staying at \(Units.text(weight, kit.unit)). " +
                "Try \(asked.count) × \(lower), or swap the exercise in Edit."
            return Progression.Plan(sets: asked, reason: reason, choice: .repeatLast)
        }
        guard let lighter = tenPercentOff(weight, kit: kit), lighter < weight else { return nil }
        let percent = Int((100 * (1 - Units.value(lighter, kit.unit) / Units.value(weight, kit.unit))).rounded())
        let rows = asked.map { Progression.Numbers(weight: lighter, reps: $0.reps, repsRight: $0.repsRight) }
        let reason = "Three visits short of \(Progression.setupNumbers(weight: weight, reps: asked.map(\.reps), kit: kit)): " +
            "down \(percent)% to \(Units.text(lighter, kit.unit)). Repeat in Targets keeps \(Units.text(weight, kit.unit))."
        return Progression.Plan(sets: rows, reason: reason, choice: .lighter)
    }
}

extension LiftHistory {
    /// Build 21: a routine slot's newest complete, ordinary visits, newest
    /// first. Stops at the first visit that is temporary, stopped, missing a
    /// planned set, at another weight, or under an edited plan. Build 22: a
    /// ticked set with no reps (tried, none done) is part of a complete visit.
    static func routineVisits(for lift: Lift, now: Date = .now) -> [RoutineStall.Visit] {
        let visits = TrainingLog.logs.compactMap { log -> (Date, LiftPrescription)? in
            guard let attempt = log.attempts?.first(where: { $0.request.occurrence == lift.id }) else { return nil }
            return (log.date, attempt.request)
        }.sorted { $0.0 > $1.0 }
        var out: [RoutineStall.Visit] = []
        let named = sets(for: lift.name)
        for (date, request) in visits.prefix(RoutineStall.historyLimit) {
            guard !request.program, !request.temporary, request.stopped != true,
                  request.displayUnit == Units.current.rawValue, request.targets.count == lift.sets,
                  request.routineWeight == lift.today, request.routineReps == lift.reps,
                  request.repStyle?.scoring == lift.repStyle?.scoring,
                  let review = verifiedReview(request, on: date, for: lift, exactSetCount: true, zeroReps: true, now: now),
                  review.complete else { break }
            let rows = named.filter { $0.date == date && $0.occurrence == lift.id && $0.dropOf == nil }
            let actual = request.targets.compactMap { target -> Progression.Numbers? in
                let matches = rows.filter { $0.rowID == target.id && $0.matchedTarget == true }
                guard matches.count == 1, let row = matches.first else { return nil }
                return .init(weight: row.weight, reps: row.reps, repsRight: row.repsRight)
            }
            let visit = RoutineStall.Visit(requested: request.targets.map(\.numbers), actual: actual)
            guard visit.complete else { break }
            out.append(visit)
        }
        return out
    }
}
