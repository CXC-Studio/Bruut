import Foundation

/// A routine or range program can offer a reversible timer change. Four matching visits
/// and two follow-ups are product heuristics, not a diagnosis or a claim
/// that resting longer improves performance.
nonisolated enum Plateau {
    nonisolated struct Context: Codable, Hashable, Sendable {
        var intent: Int?
        var earlier: [Int]?
        var earlierExercises: [String]?
        var totalSets: Int?
        var paired: Bool?
        var availableMinutes: Int?
        var timerSource: RestPolicy.Source?
    }

    nonisolated enum Outcome: String, Codable, Hashable, Sendable {
        case expired, ignored, declined, interrupted, undone, completed
    }

    nonisolated enum Trend: String, Sendable {
        case insufficient, maintenance, mixed, improving, declining, stable, repeatedShortfall
    }

    nonisolated enum Choice: String, Codable, Hashable, Sendable {
        case accepted, dismissed
    }

    nonisolated struct Trial: Codable, Hashable, Sendable {
        let dates: [Date]
        let order: Int
        let reps: [Int]
        let originalRest: Int
        let seconds: Int
        let followUp: Bool
        var shown: Date?
        var choice: Choice?
        var outcome: Outcome?
        var milestone: [Int]?
        var earlier: [Int]?
        var earlierExercises: [String]?
        var confirmedSeconds: Int?
        // Optional for old drafts. The reference is the last ordinary visit,
        // not the first trial, even when reps moved between sets.
        var baselineRows: [[Int]]?
        var originalSource: RestPolicy.Source?
        var guidance: String?

        func firstGain(rows: [SetEntry], request: LiftPrescription) -> String? {
            let targets = request.targets
            guard !followUp, request.technique != .changedTechnique, rows.map(\.id) == targets.map(\.id), rows.count == reps.count else { return nil }
            for i in rows.indices where rows[i].done && rows[i].weight == targets[i].numbers.weight &&
                rows[i].replacementFor == nil &&
                rows[i].enteredLoad?.matchesTarget(pounds: targets[i].numbers.weight, displayUnit: request.displayUnit) != false &&
                rows[i].reps > reps[i] && (1...9999).contains(rows[i].reps) && (1...9999).contains(reps[i]) {
                return "Set \(i + 1) up \(rows[i].reps - reps[i]) versus the pre-trial set at this load."
            }
            return nil
        }

        mutating func close(rows: [SetEntry], valid: Bool) {
            guard outcome != .undone else { return }
            switch choice {
            case nil: outcome = shown == nil ? .expired : .ignored
            case .dismissed: outcome = .declined
            case .accepted:
                guard valid, rows.count > 1, rows.count == reps.count, rows.allSatisfy(\.done) else {
                    outcome = .interrupted
                    return
                }
                let timed = zip(rows, rows.dropFirst()).allSatisfy { row, next in
                    guard let timing = row.timing, !timing.interrupted, timing.prescribed == seconds,
                          let start = timing.timerStarted, let end = timing.deadline,
                          start >= timing.loggedAt, start.timeIntervalSince(timing.loggedAt) < 1, end.timeIntervalSince(start) == Double(seconds),
                          let logged = next.timing?.loggedAt else { return false }
                    return logged >= end && logged.timeIntervalSince(end) < 3600
                }
                outcome = milestone != nil || timed ? .completed : .interrupted
            }
        }

        var timer: Int? {
            guard choice == .accepted, milestone == nil, outcome != .undone, (30...270).contains(originalRest),
                  seconds == originalRest + 30 else { return nil }
            return seconds
        }

        var prompt: String {
            if let milestone {
                return (guidance.map { $0 + " " } ?? "") + "Optional milestone today · " + milestone.map(String.init).joined(separator: "/")
            }
            if followUp { return "Try the \(seconds)-second timer once more with this plan?" }
            if let guidance { return "\(guidance) Try a \(seconds)-second timer today?" }
            let total = reps.filter { (1...9999).contains($0) }.prefix(100).reduce(0, +)
            return "You matched \(total) reps four times. Try \(RestPolicy.duration(seconds)) of rest today?"
        }
    }

    /// Keep surplus separate from the work still required. A Total goal
    /// can have both a floor and a counted shortfall. One rep can close both.
    struct Gap {
        let needed: Int
        let row: Int
        let text: String
        let floorGap: Int
        let countedGap: Int
    }

    static func gap(targets: [Int], actual: [Int], style: RepStyle?) -> Gap? {
        guard (2...100).contains(targets.count), actual.count == targets.count,
              (targets + actual).allSatisfy({ (1...9999).contains($0) }),
              style?.accepts(targets) != false, style?.paused != true,
              style?.maintaining != true else { return nil }
        let deficits = zip(targets, actual).map { max(0, $0 - $1) }
        let missing = deficits.reduce(0, +)
        if let style, style.kind == .total, let goal = style.goal {
            let counted = actual.reduce(0) { $0 + min(style.high, $1) }
            let needed = max(missing, goal - counted)
            guard needed > 0, let row = deficits.firstIndex(where: { $0 > 0 }) ??
                    actual.lastIndex(where: { $0 < style.high }) else { return nil }
            let why = missing > 0 ? "Set \(row + 1) needs \(deficits[row]) to reach \(style.low)." :
                "One more on set \(row + 1) would make \(counted + 1)."
            return Gap(needed: needed, row: row, text: "\(counted) counted toward \(goal). \(why)",
                       floorGap: missing, countedGap: max(0, goal - counted))
        }
        guard let row = deficits.firstIndex(where: { $0 > 0 }) else { return nil }
        let gaps = deficits.map(String.init).joined(separator: "/")
        return Gap(needed: missing, row: row, text: "Short by set · \(gaps). Try one more on set \(row + 1).",
                   floorGap: missing, countedGap: 0)
    }

    static func review(targets: [Int], visits: [[Int]], style: RepStyle?) -> Gap? {
        guard visits.count == 4 else { return nil }
        let gaps = visits.compactMap { gap(targets: targets, actual: $0, style: style) }
        guard gaps.count == visits.count, let last = gaps.last,
              gaps.allSatisfy({ $0.floorGap == last.floorGap && $0.countedGap == last.countedGap }) else { return nil }
        return last
    }

    /// Descriptive trend for a single uniform target. Use review for offers.
    static func trend(_ visits: [[Int]], target: Int, maintenance: Bool = false) -> Trend {
        guard visits.count >= 2, let first = visits.first, !first.isEmpty, first.count <= 100,
              visits.allSatisfy({ $0.count == first.count && $0.allSatisfy { (1...9999).contains($0) } }) else {
            return .insufficient
        }
        if maintenance { return .maintenance }
        let totals = visits.map { $0.reduce(0, +) }
        if visits.allSatisfy({ $0 == first }) {
            return first.contains(where: { $0 < target }) ? .repeatedShortfall : .stable
        }
        let pairs = zip(totals, totals.dropFirst())
        if pairs.allSatisfy({ $0 < $1 }) { return .improving }
        if visits.count >= 3 && pairs.allSatisfy({ $0 > $1 }) { return .declining }
        return .mixed
    }

    private struct Visit {
        let date: Date
        let request: LiftPrescription
        let rows: [LoggedSet]
        let finished: Date?

        var reps: [Int] { rows.map(\.reps) }

        /// Timer evidence, never a claim about the person's actual rest.
        var observedTimer: Bool {
            guard let timer = request.plateau?.timer, timer == request.prescribedRest,
                  rows.count > 1, let finished, finished >= date,
                  rows.allSatisfy({ row in
                      guard let stamp = row.timing?.loggedAt else { return false }
                      return (date...finished).contains(stamp)
                  }) else { return false }
            return zip(rows, rows.dropFirst()).allSatisfy { current, next in
                guard let timing = current.timing, !timing.interrupted, let start = timing.timerStarted,
                      let end = timing.deadline, end.timeIntervalSince(start) == Double(timer),
                      timing.prescribed == timer, start >= timing.loggedAt, start.timeIntervalSince(timing.loggedAt) < 1,
                      let logged = next.timing?.loggedAt else { return false }
                return logged >= end && logged.timeIntervalSince(end) < 3600
            }
        }
    }

    private static func matches(_ request: LiftPrescription, _ past: LiftPrescription) -> Bool {
        guard request.technique != .changedTechnique, past.technique != .changedTechnique,
              request.restContext?.intent == past.restContext?.intent,
              request.restContext?.availableMinutes == past.restContext?.availableMinutes,
              past.restContext?.paired != true, request.shortenedBy == nil, past.shortenedBy == nil,
              past.accepted == nil, request.accepted == nil else { return false }
        guard request.program else { return request.sameRoutineTargets(as: past) }
        guard past.program, !past.temporary, !request.temporary, past.stopped != true,
              request.rangeKey != nil, request.rangeKey == past.rangeKey,
              request.rangeProgram != nil, request.rangeProgram == past.rangeProgram,
              request.repStyle?.scoring == past.repStyle?.scoring,
              request.displayUnit == past.displayUnit, request.stationID == past.stationID,
              request.gymKind == past.gymKind, request.exerciseID == past.exerciseID,
              request.barMark == past.barMark, request.pinStep == past.pinStep,
              request.rackVerified == past.rackVerified,
              request.occurrence == past.occurrence, request.equipment == past.equipment,
              request.hands == past.hands, request.unilateral == past.unilateral,
              request.role == past.role, request.targets.count == past.targets.count else { return false }
        return zip(request.targets, past.targets).allSatisfy { $0.numbers.weight == $1.numbers.weight }
    }

    @MainActor static func program(_ request: LiftPrescription, slot: Prescribed, program: String, lift: Lift,
                                  order: Int, now: Date) -> (request: LiftPrescription, note: String?) {
        guard request.program, slot.kind == .range, !slot.key.isEmpty else { return (request, nil) }
        var reviewed = request
        reviewed.rangeKey = slot.key
        reviewed.rangeProgram = program
        guard RestPolicy.hints, TrainingMode.adultConfirmed, !request.temporary, slot.recheck != true, slot.reviewLoad != true, slot.contextReview == nil,
              request.hasCurrentStation, !slot.eased, !lift.unilateral, (2...100).contains(request.targets.count),
              lift.repStyle?.maintaining != true, lift.repStyle?.paused != true else { return (reviewed, nil) }
        let rest = WorkoutSession.baseRest(for: lift).seconds
        reviewed.plateau = offer(for: lift, request: reviewed, order: order, rest: rest, now: now)
        // Never emit a second, raw-total interpretation of the same goal.
        return (reviewed, reviewed.plateau?.guidance)
    }

    /// Check receipts only when there are enough candidate dates. Never
    /// traverse history while typing. Unexpected rows or a skipped day
    /// interrupt the series rather than being discarded as inconvenient.
    @MainActor private static func history(for lift: Lift, matching request: LiftPrescription, order: Int,
                                           count: Int, now: Date) -> [Visit] {
        let logs = TrainingLog.logs
        let recent = logs.compactMap { log -> (Date, LiftPrescription)? in
            guard let found = log.attempts?.first(where: { $0.request.occurrence == lift.id }) else { return nil }
            return (log.date, found.request)
        }.sorted { $0.0 > $1.0 }.prefix(count)
        guard recent.count == count else { return [] }
        let source = LiftHistory.sets(for: lift.name)
        // An orphaned set in the interval is not permission to bridge a
        // missing visit. Rows outside this occurrence do not define its goal.
        let dates = Set(recent.map { $0.0 })
        guard let oldest = recent.last?.0,
              !source.contains(where: { $0.occurrence == lift.id && $0.date >= oldest && !dates.contains($0.date) })
        else { return [] }
        var result: [Visit] = []
        var after = now
        for (date, past) in recent {
            let delta = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: date),
                                                        to: Calendar.current.startOfDay(for: after)).day ?? -1
            guard delta >= (result.isEmpty ? 0 : 1), delta < TrainingLog.returnDays,
                  matches(request, past), past.order == order,
                  let receipt = logs.first(where: { $0.date == date }), receipt.stopped != true,
                  !past.program || receipt.programID == past.rangeProgram,
                  past.repStyle?.paused != true, past.editedTodayPlan != true,
                  past.targets.map(\.numbers) == request.targets.map(\.numbers),
                  LiftHistory.verifiedReview(past, on: date, for: lift, exactSetCount: true,
                                             allowProgram: request.program, now: now)?.complete == true
            else { return [] }
            let rows = source.filter { $0.date == date && $0.occurrence == lift.id }.sorted { $0.position < $1.position }
            guard rows.count == past.targets.count, rows.allSatisfy({ (1...9999).contains($0.reps) }),
                  rows.compactMap(\.rowID) == past.targets.map(\.id), rows.allSatisfy({ $0.replacementFor == nil }) else { return [] }
            result.append(Visit(date: date, request: past, rows: rows, finished: receipt.finished))
            after = date
        }
        guard let last = result.first else { return [] }
        let context = last.request.restContext
        guard result.allSatisfy({ $0.request.restContext?.earlier == context?.earlier &&
            $0.request.restContext?.earlierExercises == context?.earlierExercises &&
            $0.request.restContext?.totalSets == context?.totalSets }) else { return [] }
        return result.reversed()
    }

    private static func verifiedBaseline(_ visits: [Visit], trial: Trial) -> Bool {
        let base = visits.prefix(4)
        return base.count == 4 && base.map(\.date) == trial.dates && base.last?.reps == trial.reps &&
            base.map(\.reps) == (trial.baselineRows ?? Array(repeating: trial.reps, count: 4)) &&
            base.allSatisfy { $0.request.plateau == nil && $0.request.prescribedRest == trial.originalRest &&
                $0.request.restContext?.timerSource == trial.originalSource }
    }

    @MainActor static func offer(for lift: Lift, request: LiftPrescription, order: Int, rest: Int,
                                 now: Date, manual: Bool = false) -> Trial? {
        let base = WorkoutSession.baseRest(for: lift)
        guard RestPolicy.hints, TrainingMode.adultConfirmed, !request.temporary, request.stopped != true,
              request.hasCurrentStation, request.rackVerified != false, !lift.unilateral, lift.keepsRecords,
              (30...3600).contains(rest), base.seconds == rest,
              (2...100).contains(request.targets.count), let first = request.targets.first?.numbers,
              request.targets.allSatisfy({ $0.numbers.weight == first.weight && $0.numbers.repsRight == nil }),
              request.repStyle == lift.repStyle, request.repStyle?.maintaining != true, request.repStyle?.paused != true,
              let goal = UserDefaults.standard.object(forKey: "goal") as? Int,
              request.restContext?.intent == goal, [0, 1].contains(goal) else { return nil }
        let visits = history(for: lift, matching: request, order: order, count: 4, now: now)
        guard let latest = visits.last,
              !Calendar.current.isDate(latest.date, inSameDayAs: now) else { return nil }
        let targets = request.targets.map { $0.numbers.reps }
        if let previous = latest.request.plateau, previous.choice == .accepted {
            guard !manual, !previous.followUp, latest.observedTimer, previous.outcome == .completed,
                  previous.originalRest == rest, previous.originalSource == base.source,
                  previous.order == order, latest.request.restContext?.timerSource == .trial,
                  gap(targets: targets, actual: latest.reps, style: request.repStyle) != nil,
                  verifiedBaseline(history(for: lift, matching: request, order: order, count: 5, now: now), trial: previous)
            else { return nil }
            return Trial(dates: previous.dates, order: order, reps: previous.reps, originalRest: rest,
                         seconds: previous.seconds, followUp: true, earlier: latest.request.restContext?.earlier,
                         earlierExercises: latest.request.restContext?.earlierExercises,
                         baselineRows: previous.baselineRows, originalSource: base.source)
        }
        guard visits.allSatisfy({ $0.request.plateau == nil && $0.request.prescribedRest == rest &&
                  $0.request.restContext?.timerSource == base.source }),
              let gap = review(targets: targets, visits: visits.map(\.reps), style: request.repStyle) else { return nil }
        // A response is a choice, not evidence of efficacy. Do not recycle
        // a declined, inconclusive or completed test as its dates age out.
        // Silence alone is not a choice. Redistribution is not a new goal.
        let responded = TrainingLog.logs.contains { log in
            log.date < now && log.attempts?.contains { attempt in
                let past = attempt.request
                guard let previous = past.plateau, previous.choice != nil else { return false }
                return past.order == order && previous.order == order && previous.originalRest == rest &&
                    (previous.originalSource == nil || previous.originalSource == base.source) &&
                    past.targets.map(\.numbers) == request.targets.map(\.numbers) &&
                    past.restContext?.earlierExercises == latest.request.restContext?.earlierExercises &&
                    past.restContext?.earlier == latest.request.restContext?.earlier && matches(request, past)
            } == true
        }
        guard manual || !responded else { return nil }
        var trial = Trial(dates: visits.map(\.date), order: order, reps: latest.reps,
                          originalRest: rest, seconds: rest + 30, followUp: false,
                          earlier: latest.request.restContext?.earlier,
                          earlierExercises: latest.request.restContext?.earlierExercises,
                          baselineRows: visits.map(\.reps), originalSource: base.source,
                          guidance: "Last time · \(gap.text)")
        if rest >= 180 {
            var milestone = latest.reps
            milestone[gap.row] += 1
            trial.milestone = milestone
        }
        return trial
    }

    @MainActor static func result(for lift: Lift, request: LiftPrescription, now: Date, contextOnly: Bool = false) -> String? {
        guard RestPolicy.hints, TrainingMode.adultConfirmed, let trial = request.plateau,
              trial.choice == .accepted, trial.outcome != .undone, request.stopped != true,
              !request.temporary else { return nil }
        guard request.order == trial.order else { return nil }
        let count = trial.followUp ? 6 : 5
        let visits = history(for: lift, matching: request, order: trial.order, count: count, now: now)
        guard visits.count == count, verifiedBaseline(visits, trial: trial),
              let latest = visits.last, latest.request == request, trial.outcome == .completed else { return nil }
        let baseline = trial.reps.reduce(0, +)
        let total = latest.reps.reduce(0, +)
        if trial.milestone != nil {
            return "\(total) reps today, \(baseline) last time. The milestone was optional."
        }
        let trials = visits.suffix(count - 4)
        guard trials.enumerated().allSatisfy({ index, visit in
            guard let linked = visit.request.plateau else { return false }
            return linked.followUp == (index == 1) && linked.order == trial.order &&
                linked.dates == trial.dates && linked.baselineRows == trial.baselineRows && linked.reps == trial.reps &&
                linked.originalSource == trial.originalSource && linked.timer == trial.seconds &&
                visit.request.restContext?.timerSource == .trial && visit.observedTimer && linked.outcome == .completed
        }) else { return nil }
        let timing = "The \(trial.seconds)s timer can’t measure actual rest or explain the result."
        let usual = "Back to your usual \(trial.originalRest) seconds."
        let last = trial.followUp ? trials.first?.reps ?? trial.reps : trial.reps
        let prior = last.reduce(0, +)
        let context: String
        if !trial.followUp {
            context = "\(total) reps today, \(baseline) last time before the trial."
        } else if prior == total && total == baseline {
            context = "\(total) reps today, last time and before the trial."
        } else {
            context = "\(total) reps today, \(prior) last time. Before the trials, \(baseline)."
        }
        // Finish has its own verified headline. Supply only trial context there.
        let reason = "\(context) \(usual) \(timing)"
        guard !contextOnly, let style = request.repStyle, !lift.unilateral,
              let line = CoachFacts.headline(latest.reps, previous: last,
                                             targets: request.targets.map(\.numbers.reps), style: style)
        else { return reason }
        return line + " " + reason
    }
}

extension WorkoutSession {
    /// Call only on explicit request, never from a body or a typing callback.
    func manualPlateau(for exercise: Lift) -> Plateau.Trial? {
        guard let request = prescriptions[exercise.id], request.plateau == nil, !request.program,
              isActive, canLog(exercise.id), let order = lifts.firstIndex(where: { $0.id == exercise.id }),
              let offer = Plateau.offer(for: exercise, request: request, order: order,
                                        rest: Self.baseRest(for: exercise).seconds, now: .now, manual: true)
        else { return nil }
        return checkedPlateau(for: exercise, offer: offer)
    }

    func plateauSuggestion(for exercise: Lift) -> Plateau.Trial? {
        guard let offer = prescriptions[exercise.id]?.plateau else { return nil }
        return checkedPlateau(for: exercise, offer: offer)
    }

    private func checkedPlateau(for exercise: Lift, offer: Plateau.Trial) -> Plateau.Trial? {
        guard RestPolicy.hints, TrainingMode.adultConfirmed, isActive, canLog(exercise.id),
              liveState.todayRest?[exercise.id] == nil, let request = prescriptions[exercise.id],
              offer.originalSource == Self.baseRest(for: exercise).source, lifts.indices.contains(offer.order), offer.choice == nil, !request.temporary, request.technique != .changedTechnique,
              offer.originalRest == Self.baseRest(for: exercise).seconds,
              request.restContext?.intent == (UserDefaults.standard.object(forKey: "goal") as? Int),
              offer.earlierExercises == nil || offer.earlierExercises == lifts.prefix(offer.order).map({ $0.exerciseID ?? $0.id }),
              offer.earlier == nil || offer.earlier == lifts.prefix(offer.order).map({ sets[$0.id]?.filter(\.done).count ?? 0 }),
              request.hasCurrentStation, pairs[exercise.id] == nil, !pairs.values.contains(exercise.id),
              let list = sets[exercise.id], list.map(\.id) == request.targets.map(\.id),
              !list.contains(where: { $0.done || $0.edited == true }),
              lifts.firstIndex(where: { $0.id == exercise.id }) == offer.order else { return nil }
        return offer
    }
}
