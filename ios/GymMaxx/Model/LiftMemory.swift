import Foundation

extension LiftHistory {
    /// The target is a stored whole-pound projection. Compare the actual
    /// displayed mark to the exact previous mark before authorizing a step.
    /// Products fit Int64 at the supported four input digits plus decimals.
    nonisolated static func reviewLoad(_ proposed: Int, unit: WeightUnit, last: EnteredLoad?,
                                       assisted: Bool = false) -> Bool {
        guard (0...100_000).contains(proposed) else { return true }
        guard let last, last.milliUnits > 0 else { return proposed > 0 || assisted }
        let scale: Int64 = unit == .kg ? 100_000_000 : 45_359_237
        let next = Int64((Units.value(proposed, unit) * 1000).rounded()) * scale
        return assisted ? next < last.scaledKilograms : next * 10 > last.scaledKilograms * 11
    }

    /// The ten percent review above, less the first equipment step: 45 to
    /// 50 on the empty bar or the next usual pair needs no review. The
    /// marks must already be in the kit's unit (the callers check).
    static func firstStepAllowed(from logged: Int, to proposed: Int, kit: Progression.Kit) -> Bool {
        guard kit.equipment != .assisted, proposed > logged,
              let step = Progression.firstStep(from: logged, kit: kit) else { return false }
        return proposed <= step
    }

    /// Separate from the larger manual transcription warning. A restored
    /// amount is not a safe reference for checking that very same amount.
    nonisolated static func restoredLoadNeedsConfirmation(_ row: SetEntry, target: Int, unit: WeightUnit,
                                                         assisted: Bool) -> Bool {
        guard row.prevWeight > 0, row.prevWeight <= 100_000, row.weight == target else { return false }
        return reviewLoad(row.weight, unit: unit, last: EnteredLoad(Units.number(row.prevWeight, unit), unit: unit),
                          assisted: assisted)
    }

    private enum Check {
        case hold(String)
        case earlier(String)
    }

    /// Keep the previous actual work distinct from a score or suggested
    /// target. An exercise with the same name in a different plan is not
    /// automatically a compatible occurrence. Older unkeyed program rows
    /// remain visible in history even if they cannot fill Previous.
    static func previousRows(for lift: Lift, program: String?, key: String?) -> [LoggedSet] {
        let station = StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID)
        var latest: Date?
        for receipt in TrainingLog.logs where receipt.programID == program {
            guard let attempt = receipt.attempts?.first(where: {
                let prior = $0.request
                return prior.program == (program != nil) && prior.occurrence == lift.id &&
                    prior.exerciseID == lift.exerciseID && prior.equipment == lift.kit &&
                    prior.hands == lift.hands && prior.unilateral == lift.unilateral &&
                    prior.stationID == station && (program == nil || prior.rangeKey == key)
            }), !attempt.done.isEmpty else { continue }
            if receipt.date > (latest ?? .distantPast) { latest = receipt.date }
        }
        guard let latest else { return [] }
        return compatible(sets(for: lift.name).filter { $0.date == latest && $0.occurrence == lift.id }, with: lift)
    }

    static func previousRoutineRows(for lift: Lift) -> [LoggedSet] {
        previousRows(for: lift, program: nil, key: nil)
    }

    static func previousProgramRows(_ rows: [SetEntry], for lift: Lift, program: String, key: String) -> [SetEntry] {
        let history = previousRows(for: lift, program: program, key: key)
        var result = rows
        for i in rows.indices {
            let matches = history.filter { $0.targetPosition == i }
            let prior = matches.count == 1 ? matches.first : nil
            result[i].prevWeight = prior?.weight ?? 0
            result[i].prevReps = prior?.reps ?? 0
            result[i].prevRight = prior?.repsRight
            result[i].previousDate = prior?.date
        }
        return result
    }

    /// Programs can use a different day and slot for the same exercise.
    /// Only review a matching occurrence. A different station cannot earn
    /// or cancel the step. Unknown setup never authorizes a machine change.
    static func reviewContext(for lift: Lift, baseline: LoggedSet?, proposed: [Progression.Numbers],
                              now: Date, programID: String? = nil, programKey: String? = nil) -> String? {
        if case .hold(let reason) = check(lift, baseline, proposed, now, programID, programKey) { return reason }
        return nil
    }

    /// A saved template can predate a station switch. Even when there is
    /// no matching score for this occurrence, the last actual pin here
    /// constrains automatic prefills. It never awards a step across plans.
    static func stationHold(for lift: Lift, proposed: [Progression.Numbers], kit: Progression.Kit,
                            now: Date) -> Progression.Plan? {
        guard StationBook.requires(lift.kit), !proposed.isEmpty,
              let station = StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID) else { return nil }
        let work = sets(for: lift.name).filter {
            $0.date <= now && $0.targetPosition != nil && $0.dropOf == nil && $0.replacementFor == nil &&
            (1...100_000).contains($0.weight) && $0.matches(id: lift.exerciseID, kit: lift.kit,
                implements: lift.hands, oneSide: lift.unilateral, selected: station)
        }
        guard let date = work.map(\.date).max() else { return nil }
        let last = work.filter { $0.date == date }
        let assistance = kit.equipment == .assisted
        guard let pin = assistance ? last.map(\.weight).max() : last.map(\.weight).min(),
              let row = last.first(where: { $0.weight == pin }),
              let unit = last.compactMap(\.prescription).first?.displayUnit.flatMap(WeightUnit.init(rawValue:))
                ?? row.enteredLoad?.unit else { return nil }
        let mark = row.enteredLoad ?? EnteredLoad(Units.number(pin, unit), unit: unit)
        guard proposed.contains(where: {
            reviewLoad($0.weight, unit: kit.unit, last: mark, assisted: assistance) &&
                !(unit == kit.unit && firstStepAllowed(from: pin, to: $0.weight, kit: kit))
        }) else { return nil }
        let held = proposed.map { goal -> Progression.Numbers in
            var next = goal
            next.weight = assistance ? max(goal.weight, pin) : min(goal.weight, pin)
            return Progression.usable(next, kit: kit)
        }
        return .init(sets: held, reason: "Last setting here · \(Units.text(pin, unit)). Check this station before changing the load.",
                     choice: .repeatLast)
    }

    /// Runs after equipment snapping and step selection. A review keeps the
    /// original intent visible. It never makes today's reduced work permanent.
    static func reviewed(_ plan: Progression.Plan, for lift: Lift, baseline: LoggedSet?,
                         original: [Progression.Numbers], kit: Progression.Kit, now: Date) -> Progression.Plan {
        if let held = stationHold(for: lift, proposed: plan.sets, kit: kit, now: now) { return held }
        var result = plan
        if let baseline, plan.choice == .progress {
            result.reason = plan.reason?.replacingOccurrences(of: "all sets hit last time",
                                                              with: "all planned sets met on \(dateLabel(baseline.date))")
        }
        guard let check = check(lift, baseline, plan.sets, now, nil) else { return result }
        switch check {
        case .earlier(let reason):
            if result.choice == .progress { result.reason = reason }
        case .hold(let reason):
            if result.choice == .progress {
                if let style = lift.repStyle {
                    result = Progression.routineStyle(style, lift: lift, kit: kit, baseline: baseline,
                                                       original: original, eligible: false, reason: reason)
                } else {
                    let base = baseline?.prescription?.targets.map(\.numbers) ?? original
                    result = Progression.startIfUnavailable(base, kit: kit)
                        ?? .init(sets: base, reason: reason, choice: .repeatLast)
                }
            }
            result.reason = reason
        }
        return result
    }

    private static func check(_ lift: Lift, _ baseline: LoggedSet?, _ proposed: [Progression.Numbers],
                              _ now: Date, _ programID: String?, _ programKey: String? = nil) -> Check? {
        if lift.equipment == .dumbbell && !Loading.hasValidRack(Units.current) {
            return .hold("Check your rack in Equipment. Saved sizes couldn’t be verified.")
        }
        let scoped = StationBook.requires(lift.kit)
        let station = StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID)
        if scoped && station == nil {
            return .hold("No station selected. Check the load. Automatic increases are off.")
        }
        guard let exercise = lift.exerciseID, !proposed.isEmpty else { return nil }
        let visits = TrainingLog.logs.compactMap { log -> (WorkoutLog, LiftAttempt)? in
            guard log.programID == programID, let attempt = log.attempts?.first(where: {
                let request = $0.request
                return request.occurrence == lift.id && request.exerciseID == exercise &&
                    request.equipment == lift.kit && request.stationID == station &&
                    request.program == (programID != nil) &&
                    (programKey == nil || request.rangeKey == nil || request.rangeKey == programKey)
            }) else { return nil }
            return (log, attempt)
        }
        guard let (log, attempt) = visits.max(by: { $0.0.date < $1.0.date }) else {
            return scoped ? .hold("No matching sets here. Check this station and load before logging.") : nil
        }
        let request = attempt.request
        if request.stopped == true {
            return .hold("Stopped on \(dateLabel(log.date)). No automatic increase.")
        }
        guard TrainingLog.occurred(log, by: now), visits.filter({ $0.0.date == log.date }).count == 1,
              request.hands == lift.hands, request.unilateral == lift.unilateral,
              request.role == (lift.keepsRecords ? "working" : "volume"), request.hasCurrentStation,
              let unit = request.displayUnit.flatMap(WeightUnit.init(rawValue:)) else {
            return .hold("Check the workout date and setup. No automatic increase.")
        }
        if unit != Units.current, lift.equipment.hasWeight {
            return .hold("Check the weight unit before increasing.")
        }
        let date = dateLabel(log.date)
        if request.rackVerified == false || request.barMark.map({ $0 != LiftBars.bar(for: lift).weight }) == true ||
            request.pinStep.map({ $0 != Loading.stepValue(lift.equipment) }) == true {
            return .hold("Your equipment changed since \(date). Check the load before increasing.")
        }
        guard !attempt.skipped, attempt.replacedBy == nil, !attempt.done.isEmpty else {
            return .hold("No matching work on \(date). Review the original plan.")
        }
        let actual = compatible(sets(for: lift.name).filter {
            $0.occurrence == lift.id && $0.date == log.date && $0.dropOf == nil
        }, with: lift, now: now)
        let ids = Set(actual.compactMap(\.rowID))
        guard actual.count == attempt.done.count, ids.count == actual.count, ids == Set(attempt.done),
              actual.compactMap(\.prescription) == [request] else {
            return .hold("Check the saved work from \(date). No automatic increase.")
        }
        let targets = request.targets
        let accepted = request.accepted ?? targets
        let intended = targets.filter { $0.id != request.shortenedBy }
        guard !intended.isEmpty, intended.map(\.id) == accepted.map(\.id),
              request.shortenedBy == nil || (request.temporary && intended.count == targets.count - 1 &&
                  request.shortenedBy == targets.last?.id && request.shortenedBy.map(ids.contains) == false),
              Set(targets.map(\.id)).count == targets.count else {
            return .hold("Check the plan from \(date). No automatic increase.")
        }
        let prior = baseline?.date ?? visits.filter { !$0.1.request.temporary }.map { $0.0.date }.max()
        let earlier = prior.map { $0 < log.date ? " Earlier plan from \(dateLabel($0))." : "" } ?? ""
        var matched = 0
        var difficult = false
        for row in actual {
            guard let index = targets.firstIndex(where: { $0.id == row.rowID }) else { continue }
            guard row.targetPosition == index, row.weight >= 0, row.weight <= 100_000,
                  (row.repsRight != nil) == lift.unilateral,
                  row.enteredLoad?.matchesTarget(pounds: row.weight, displayUnit: request.displayUnit) != false else {
                return .hold("Check the load and units from \(date). No automatic increase.")
            }
            matched += 1
            guard accepted.indices.contains(index) else { return .hold("Check the saved targets from \(date).") }
            let goal = accepted[index].numbers
            if row.weight != goal.weight || row.reps < goal.reps || (row.repsRight ?? 0) < (goal.repsRight ?? 0)
                || (row.rpe ?? 0) >= 9.5 { difficult = true }
            guard proposed.indices.contains(index), lift.equipment.hasWeight else { continue }
            let value = proposed[index].weight
            let mark = row.enteredLoad ?? EnteredLoad(Units.number(row.weight, unit), unit: unit)
            if reviewLoad(value, unit: Units.current, last: mark, assisted: lift.equipment == .assisted),
               !firstStepAllowed(from: row.weight, to: value, kit: Progression.kit(for: lift)) {
                let place = scoped ? " here" : ""
                return .hold("You logged \(lift.weightText(row.weight, unit: unit))\(place) on \(date). Check \(lift.weightText(value)) before using it.\(earlier)")
            }
        }
        // A carried request can exceed every load actually used. Keep the
        // accepted targets intact and show the evidence before a retry.
        if programID == nil, !request.temporary, request.stopped != true,
           baseline?.date == log.date, !lift.unilateral, !scoped, lift.equipment.hasWeight,
           lift.equipment != .assisted, targets.count <= 8, targets.count == matched,
           let goal = targets.first?.numbers, let performed = actual.first?.weight,
           performed > 0, goal.weight > performed, goal.reps > 0,
           targets.allSatisfy({ $0.numbers.weight == goal.weight && $0.numbers.reps == goal.reps }),
           actual.count == matched, actual.allSatisfy({ $0.weight == performed }),
           actual.contains(where: { $0.reps < goal.reps }),
           proposed.allSatisfy({ $0.weight == goal.weight && $0.reps == goal.reps }) {
            let reps = actual.sorted { ($0.targetPosition ?? 0) < ($1.targetPosition ?? 0) }
                .map { String($0.reps) }.joined(separator: "/")
            return .hold("On \(date) you logged \(lift.weightText(performed, unit: unit)) for \(reps). Review \(lift.weightText(goal.weight)) × \(goal.reps) before retrying.")
        }
        if request.temporary {
            if request.shortenedBy != nil {
                return .hold("You chose fewer sets on \(date). Review the full plan before increasing.\(earlier)")
            }
            if matched != targets.count || difficult || prior == nil || accepted.count != proposed.count {
                if let baseline, baseline.qualified == true, let first = proposed.first,
                   let old = baseline.prescription?.targets.first?.numbers, first.weight > old.weight {
                    let fact: String
                    if matched != targets.count { fact = "\(matched) of \(targets.count) planned sets logged" }
                    else if actual.contains(where: { ($0.rpe ?? 0) >= 9.5 }) { fact = "High effort logged" }
                    else { fact = "Temporary targets changed or missed" }
                    return .hold("\(fact) on \(date). Review the \(lift.weightText(first.weight)) step from \(dateLabel(baseline.date)) before increasing.")
                }
                return .hold("Review the plan. Your temporary session on \(date) differed.\(earlier)")
            }
            if let prior, prior < log.date {
                return .earlier("Based on your \(dateLabel(prior)) work. \(date) was temporary.")
            }
        }
        if programID == nil && baseline == nil {
            return .hold("The plan changed since \(date). Check these starting targets.")
        }
        return nil
    }

    private static func dateLabel(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }
}
