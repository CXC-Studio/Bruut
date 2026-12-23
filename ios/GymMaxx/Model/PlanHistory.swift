import Foundation

/// Read-only. A comparison describes saved working sets, never a new prescription.
/// A row position, lift name, or nearby timestamp alone is insufficient evidence.
nonisolated enum PlanHistory {
    nonisolated struct Scope: Sendable {
        let exercise: String
        let equipment: String
        let hands: Int
        let unilateral: Bool
        let gym: Int?
        let station: UUID?

        var role: String? = nil

        func includes(_ request: LiftPrescription) -> Bool {
            guard !exercise.isEmpty, exercise == request.exerciseID,
                  (1...2).contains(hands), let intended = request.role,
                  (intended == "working" || intended == "volume"), role == nil || role == intended,
                  equipment == request.equipment, hands == request.hands,
                  unilateral == request.unilateral, gym == request.gymKind,
                  station == request.stationID else { return false }
            if StationBook.requires(equipment) { return gym != nil && station != nil }
            return gym == nil && station == nil
        }
    }

    nonisolated struct Line: Identifiable, Hashable, Sendable {
        let id: UUID
        let number: Int
        let target: String
        let actual: String
        let outcome: String
        let met: Bool
    }

    nonisolated struct Comparison: Identifiable, Hashable, Sendable {
        let id: UUID
        let date: Date
        let slot: Int
        let source: String
        let lines: [Line]
        let completed: Int
        let extras: Int
        let temporary: Bool
        let skipped: Bool
        var shortened = false
        var stopped = false

        var summary: String {
            if stopped { return "Stopped · \(completed) planned sets logged" }
            if shortened { return "Shorter day · \(completed) of \(lines.count - 1) sets logged" }
            if skipped, completed == 0 { return "Skipped" }
            if lines.count == 1 { return completed == 1 ? "Planned set logged" : "Planned set missing" }
            if completed < lines.count { return "\(completed) of \(lines.count) planned sets logged" }
            return "All \(completed) planned sets logged"
        }
    }

    /// Select by exercise definition and original equipment, across programs
    /// and routines. Never average two occurrences in the same workout.
    static func recent(scope: Scope, logs: [WorkoutLog], rows: [LoggedSet],
                       now: Date, limit: Int = 12) -> [Comparison] {
        guard limit > 0 else { return [] }
        let source = Index(logs: logs, rows: rows, now: now)
        var result: [Comparison] = []
        for date in source.byTime.keys.sorted(by: >) {
            guard let logs = source.byTime[date], logs.count == 1,
                  let attempts = logs.first?.attempts else { continue }
            let matching = attempts.filter { scope.includes($0.request) && $0.replacedBy == nil }
            for (index, attempt) in matching.enumerated() {
                guard let item = source.item(attempt, date: date, scope: scope, slot: index + 1) else { continue }
                result.append(item)
                if result.count == limit { return result }
            }
        }
        return result
    }

    /// The latest ordinary attempt for this setup controls eligibility. Resolve
    /// the stored request before choosing any lighter targets. A skipped,
    /// ambiguous or incomplete visit cannot be bypassed by mining older hits.
    static func returnSources(logs: [WorkoutLog], rows: [LoggedSet], now: Date, unit: WeightUnit,
                              isCurrent: (Scope) -> Bool) -> [LiftAttempt] {
        let source = Index(logs: logs, rows: rows, now: now)
        var seen = Set<String>()
        var result: [LiftAttempt] = []
        for date in source.byTime.keys.sorted(by: >) {
            let all = (source.byTime[date] ?? []).flatMap { $0.attempts ?? [] }
            // A stop is often also marked temporary. It must not expose
            // an older hit as a comeback suggestion for the same exercise.
            for attempt in all where attempt.request.stopped == true {
                if let id = attempt.request.exerciseID { seen.insert(id) }
            }
            let ordinary = all.filter { !$0.request.temporary }
            for attempt in ordinary {
                let r = attempt.request
                guard let id = r.exerciseID, !id.isEmpty, !seen.contains(id),
                      let hands = r.hands, let side = r.unilateral else { continue }
                let scope = Scope(exercise: id, equipment: r.equipment, hands: hands, unilateral: side,
                                  gym: r.gymKind, station: r.stationID, role: "working")
                guard isCurrent(scope) else { continue }
                seen.insert(id)
                guard !attempt.skipped, attempt.replacedBy == nil, r.stopped != true,
                      r.rackVerified != false, r.shortenedBy == nil, r.nextPlanEdited != true,
                      ordinary.filter({ $0.request.exerciseID == id }).count == 1,
                      r.displayUnit == unit.rawValue, scope.includes(r),
                      let first = r.targets.first?.numbers,
                      r.targets.allSatisfy({ $0.numbers == first }),
                      (first.repsRight ?? first.reps) == first.reps,
                      let item = source.item(attempt, date: date, scope: scope, slot: 1),
                      item.lines.allSatisfy(\.met) else { continue }
                let work = (source.saved[date] ?? []).filter { $0.occurrence == r.occurrence }
                guard work.allSatisfy({ $0.qualified == true }) else { continue }
                result.append(attempt)
            }
        }
        return result
    }

    private nonisolated struct Index {
        let byTime: [Date: [WorkoutLog]]
        let sessions: [UUID: [UUID]]
        let saved: [Date: [LoggedSet]]
        var counts: [UUID: Int] = [:], claims: [UUID: Int] = [:]

        init(logs: [WorkoutLog], rows: [LoggedSet], now: Date) {
            // Disallow the same set identity in two receipts. Only material available
            // by the chosen cutoff can affect the comparison.
            let available = logs.filter { $0.date <= now && ($0.finished ?? $0.date) <= now }
            byTime = Dictionary(grouping: available, by: \.date)
            sessions = Dictionary(grouping: available.compactMap(\.sessionID), by: { $0 })
            let working = rows.filter { $0.dropOf == nil && $0.date <= now }
            saved = Dictionary(grouping: working, by: \.date)
            for row in working {
                if let id = row.rowID { counts[id, default: 0] += 1 }
            }
            for log in available {
                for item in log.attempts ?? [] {
                    for target in item.request.targets { claims[target.id, default: 0] += 1 }
                    for id in item.extra { claims[id, default: 0] += 1 }
                }
            }

        }

        func item(_ attempt: LiftAttempt, date: Date, scope: Scope, slot: Int) -> Comparison? {
            let occurrence = attempt.request.occurrence
            guard let group = byTime[date], group.count == 1, let log = group.first,
                  let session = log.sessionID, sessions[session]?.count == 1,
                  let end = log.finished, date <= end,
                  let attempts = log.attempts,
                  !occurrence.isEmpty, attempts.filter({ $0.request.occurrence == occurrence }).count == 1,
                  attempts.contains(where: { !$0.done.isEmpty }),
                  attempt.request.targets.allSatisfy({ claims[$0.id] == 1 }),
                  attempt.extra.allSatisfy({ claims[$0] == 1 }),
                  attempt.done.allSatisfy({ counts[$0] == 1 }),
                  attempts.flatMap(\.done).count == Set(attempts.flatMap(\.done)).count else { return nil }
            return PlanHistory.compare(attempt, date: date, slot: slot, scope: scope,
                                       saved: (saved[date] ?? []).filter { $0.occurrence == occurrence })
        }
    }

    private static func compare(_ attempt: LiftAttempt, date: Date, slot: Int,
                                scope: Scope, saved: [LoggedSet]) -> Comparison? {
        let request = attempt.request
        let targets = request.targets
        let done = Set(attempt.done)
        let planned = Set(targets.map(\.id))
        let removed = Set(attempt.removed)
        let extra = Set(attempt.extra)
        let written = saved.compactMap(\.rowID)
        guard let id = targets.first?.id, let raw = request.displayUnit,
              let unit = WeightUnit(rawValue: raw),
              planned.count == targets.count, removed.isSubset(of: planned),
              removed.isDisjoint(with: done), planned.isDisjoint(with: extra),
              removed.count == attempt.removed.count, extra.count == attempt.extra.count,
              done.isSubset(of: planned.union(extra)), !done.isEmpty || attempt.skipped,
              saved.count == written.count, saved.count == done.count, Set(written) == done,
              saved.compactMap(\.prescription) == (done.isEmpty ? [] : [request]) else { return nil }
        let accepted = request.accepted ?? targets
        guard accepted.map(\.id) == targets.filter({ $0.id != request.shortenedBy }).map(\.id),
              request.shortenedBy.map({ request.temporary && removed.contains($0) && $0 == targets.last?.id }) ?? true,
              request.temporary || accepted == targets else { return nil }
        let positions = Dictionary(uniqueKeysWithValues: targets.enumerated().map { ($0.element.id, $0.offset) })
        var rows: [UUID: LoggedSet] = [:]
        for row in saved {
            guard let key = row.rowID,
                  row.exerciseID == scope.exercise, row.equipment == scope.equipment,
                  row.hands == scope.hands, row.unilateral == scope.unilateral,
                  row.gymKind == scope.gym, row.stationID == scope.station,
                  row.targetPosition == positions[key],
                  row.replacementFor == nil || (row.replacementFor == key && planned.contains(key)),
                  (0...100_000).contains(row.weight), row.reps > 0,
                  scope.unilateral == (row.repsRight != nil),
                  (row.repsRight ?? 1) > 0 else { return nil }
            if let entry = row.enteredLoad {
                let projection = Units.pounds(Double(entry.milliUnits) / 1000, entry.unit)
                guard projection == row.weight || entry.matchesTarget(pounds: row.weight, displayUnit: raw) else { return nil }
            }
            rows[key] = row
        }
        var lines: [Line] = []
        for (index, target) in targets.enumerated() {
            let original = target.numbers
            let goal = accepted.first(where: { $0.id == target.id })?.numbers ?? original
            guard (0...100_000).contains(original.weight), original.reps > 0,
                  scope.unilateral == (original.repsRight != nil), (original.repsRight ?? 1) > 0,
                  (0...100_000).contains(goal.weight), goal.reps > 0,
                  scope.equipment != "Bodyweight" || goal.weight == 0,
                  goal.weight > 0 || ["Bodyweight", "Weighted", "Assisted"].contains(scope.equipment),
                  scope.unilateral == (goal.repsRight != nil),
                  (goal.repsRight ?? 1) > 0 else { return nil }
            var aim = text(weight: original.weight, reps: original.reps, right: original.repsRight,
                           entered: nil, unit: unit, scope: scope)
            if original != goal {
                aim += ". Today · " + text(weight: goal.weight, reps: goal.reps, right: goal.repsRight,
                                           entered: nil, unit: unit, scope: scope)
            }
            guard let row = rows[target.id] else {
                let status = target.id == request.shortenedBy ? "Left out by choice" :
                    (removed.contains(target.id) ? "Removed" : "Not logged")
                lines.append(Line(id: target.id, number: index + 1, target: aim,
                                  actual: status, outcome: "", met: false))
                continue
            }
            let logged = text(weight: row.weight, reps: row.reps, right: row.repsRight,
                              entered: row.enteredLoad, unit: unit, scope: scope)
            let same = row.weight == goal.weight &&
                (row.enteredLoad?.matchesTarget(pounds: goal.weight, displayUnit: raw) ?? true)
            let outcome: String
            if !same {
                outcome = "Different load"
            } else if let r = row.repsRight, let g = goal.repsRight {
                let left = row.reps < goal.reps
                let right = r < g
                switch (left, right) {
                case (true, true): outcome = "Below target on both sides"
                case (true, false): outcome = "Below target on the left"
                case (false, true): outcome = "Below target on the right"
                case (false, false): outcome = "Target met"
                }
            } else if row.reps < goal.reps {
                let gap = goal.reps - row.reps
                outcome = gap == 1 ? "1 rep short" : "\(gap) reps short"
            } else {
                outcome = "Target met"
            }
            lines.append(Line(id: target.id, number: index + 1, target: aim,
                              actual: logged, outcome: row.replacementFor == nil ? outcome : "Replacement · " + outcome,
                              met: same && row.reps >= goal.reps && (row.repsRight ?? 0) >= (goal.repsRight ?? 0)))
        }
        return Comparison(id: id, date: date, slot: slot, source: request.program ? "Program" : "Routine",
                          lines: lines, completed: done.intersection(planned).count,
                          extras: done.intersection(extra).count, temporary: request.temporary,
                          skipped: attempt.skipped, shortened: request.shortenedBy != nil, stopped: request.stopped == true)
    }

    private static func text(weight: Int, reps: Int, right: Int?, entered: EnteredLoad?,
                             unit: WeightUnit, scope: Scope) -> String {
        let count = right.map { "\(reps) left · \($0) right" } ?? (reps == 1 ? "1 rep" : "\(reps) reps")
        if weight == 0 && (entered?.milliUnits ?? 0) == 0 && scope.equipment == "Bodyweight" { return count }
        let weightText = entered.map { "\($0.token) \($0.unit.symbol)" } ?? Units.text(weight, unit)
        let basis: String
        switch scope.equipment {
        case "Dumbbells", "Kettlebell": basis = scope.hands == 2 ? " each hand" : ""
        case "Assisted": basis = " assistance"
        case "Weighted": basis = " added"
        default: basis = ""
        }
        return "\(weightText)\(basis) · \(count)"
    }
}
