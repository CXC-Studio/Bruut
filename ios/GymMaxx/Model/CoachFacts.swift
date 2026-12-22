import Foundation

/// Read-only projections of a receipt. A difference never authorizes a
/// progression. Keep UUID joins inside visits, then compare target positions.
struct CoachFacts {
    struct Visit {
        let date: Date
        let session: UUID?
        let request: LiftPrescription
        let review: LiftPrescription.Review
        let rows: [LoggedSet]
        let extras: [LoggedSet]
        let missing: [Int]

        var reps: [Int] { rows.map(\.reps) }
        var right: [Int] { rows.compactMap(\.repsRight) }
        var total: Int { reps.reduce(0, +) + right.reduce(0, +) }
        var loads: [Int] { rows.map(\.weight) }
        /// The planned set that best shows the visit: the heaviest, or the
        /// one with the least help on an assisted lift, then the most reps.
        /// A one-side set counts its weaker side.
        var top: (load: Int, reps: Int)? {
            guard let load = assisted ? loads.min() : loads.max() else { return nil }
            let best = rows.filter { $0.weight == load }.map { min($0.reps, $0.repsRight ?? $0.reps) }.max()
            return (load: load, reps: best ?? 0)
        }
        var assisted: Bool { Equipment(kit: request.equipment) == .assisted }
        func volume(_ work: [LoggedSet]) -> Int? {
            guard request.displayUnit == WeightUnit.lb.rawValue,
                  ["Dumbbells", "Barbell", "Kettlebell", "Weighted"].contains(request.equipment),
                  let hands = request.hands, (1...2).contains(hands),
                  work.allSatisfy({ $0.enteredLoad?.matchesTarget(pounds: $0.weight, displayUnit: request.displayUnit) != false })
            else { return nil }
            let multiplier = ["Dumbbells", "Kettlebell"].contains(request.equipment) && request.unilateral == false ? hands : 1
            return work.reduce(0) { $0 + $1.weight * ($1.reps + ($1.repsRight ?? 0)) * multiplier }
        }
        var volumeLb: Int? { volume(rows) }
        var extraVolumeLb: Int? { volume(extras) }
    }

    struct Gap {
        let performed: Int
        let credited: Int
        let deficits: [Int]
        let additions: Int
        let open: [Int]
        let ceilingGap: Int?
        let goal: Int?
        let cap: Int?

        init(_ actual: [Int], targets: [Int], style: RepStyle?, high: Int?) {
            performed = actual.reduce(0, +)
            let total = style?.kind == .total ? style : nil
            goal = total?.goal
            cap = total?.high
            credited = actual.reduce(0) { $0 + min(total?.high ?? $1, $1) }
            deficits = zip(actual, targets).map { max(0, (total?.low ?? $1) - $0) }
            additions = max(deficits.reduce(0, +), (total?.goal ?? 0) - credited)
            open = actual.indices.filter { actual[$0] < (total?.high ?? 0) }
            ceilingGap = total == nil ? high.map { top in actual.reduce(0) { $0 + max(0, top - $1) } } : nil
        }

        func explanation(side: String = "", targets: [Int]) -> String {
            let places = deficits.indices.filter { deficits[$0] > 0 }
            let count = additions == 1 ? "1 rep short" : "\(additions) reps short"
            var lines: [String] = []
            if let goal, let cap {
                lines.append("\(performed) logged, \(credited) counted toward \(goal).")
                if credited < performed { lines.append("Up to \(cap) count per set.") }
            }
            if additions > 0 {
                lines.append("\(count).")
                if let first = places.first {
                    let minimum = goal != nil ? " for the minimum of \(targets[first])" : ""
                    lines.append("Set \(first + 1) needs \(deficits[first]) more\(minimum).")
                    for i in places.dropFirst() {
                        lines.append("Set \(i + 1) needs \(deficits[i]) more.")
                    }
                }
                let flexible = additions - deficits.reduce(0, +)
                if flexible > 0 {
                    let positions = open.map { String($0 + 1) }.joined(separator: ", ")
                    let noun = open.count == 1 ? "set" : "sets"
                    lines.append("\(flexible) more can count on \(noun) \(positions), up to \(cap ?? 0) each.")
                }
            } else {
                lines.append(goal == nil ? "You met each target." : "You met the total and every minimum.")
            }
            return side + lines.joined(separator: " ")
        }
    }

    let today: Visit
    /// The last comparable visit at today's weights.
    let previous: Visit?
    /// The last comparable visit at any weight: "last time". It's
    /// `previous` too when the weights haven't changed since.
    let last: Visit?
    let gap: Gap?
    let rightGap: Gap?
    let compact: String
    var detail: String
    let requirement: String
    let blocks: [Block]
    struct Block {
        let days: Int
        let totals: [Int]
        let firstDate: Date
        var change: Int { (totals.last ?? 0) - (totals.first ?? 0) }
    }
    var deltas: [Int] { previous.map { zip(today.reps, $0.reps).map(-) } ?? [] }
    var rightDeltas: [Int] { previous.map { zip(today.right, $0.right).map(-) } ?? [] }
    var missed: Bool { (gap?.additions ?? 0) > 0 || (rightGap?.additions ?? 0) > 0 || !today.review.complete }

    static func totalAgreement(_ request: LiftPrescription) -> String? {
        guard request.stopped != true, request.shortenedBy == nil, !request.temporary,
              let style = request.repStyle, style.kind == .total, let goal = style.goal,
              style.accepts(request.targets.map(\.numbers.reps)),
              request.targets.allSatisfy({ ($0.numbers.repsRight != nil) == (request.unilateral == true) &&
                  ($0.numbers.repsRight ?? style.low) == style.low }) else { return nil }
        return "\(goal) total\(request.unilateral == true ? " per side" : "") · minimum \(style.low) per set · up to \(style.high) count"
    }

    /// Copy only. The saved contract owns the thresholds and Gap owns the arithmetic.
    /// Called only after receipt verification or a completed, comparable trial.
    static func headline(_ reps: [Int], previous: [Int]?, targets: [Int], style: RepStyle) -> String? {
        guard reps.count == targets.count, style.accepts(targets),
              reps.allSatisfy({ (1...9999).contains($0) }) else { return nil }
        let gap = Gap(reps, targets: targets, style: style, high: nil)
        let prior = previous.flatMap { $0.count == reps.count && $0.allSatisfy({ (1...9999).contains($0) }) ? $0 : nil }
        let old = prior.map { Gap($0, targets: targets, style: style, high: nil) }
        let short = gap.deficits.indices.filter { gap.deficits[$0] > 0 }
        let gains = prior.map { before in reps.indices.filter { reps[$0] > before[$0] } } ?? []
        let gain: String
        if let prior, gains.count == 1, let i = gains.first, reps[i] == prior[i] + 1 {
            gain = "One more on set \(i + 1). "
        } else if let old, gap.performed > old.performed {
            let n = gap.performed - old.performed
            gain = "\(n) more \(n == 1 ? "rep" : "reps") logged. "
        } else { gain = "" }
        if let goal = gap.goal {
            if let i = short.first {
                let extra = short.count > 1 || gap.additions > gap.deficits[i] ? " \(gap.additions) more needed overall." : ""
                return "\(gap.credited) counted. Set \(i + 1) needs \(gap.deficits[i]) more to reach \(style.low).\(extra)"
            }
            if gap.additions > 0 {
                let whereNext = gap.open.map { String($0 + 1) }.joined(separator: " or ")
                if gap.additions == 1, gap.open.count <= 3 {
                    return "\(gap.credited) counted. One more on set \(whereNext) would reach \(goal)."
                }
                return "\(gap.credited) counted. You need \(gap.additions) more to reach \(goal)."
            }
            if let old, old.additions > 0 {
                let cleared = old.deficits.indices.filter { old.deficits[$0] > 0 }
                if cleared.count == 1, let i = cleared.first, old.credited >= goal {
                    return "Set \(i + 1) reached \(reps[i]). You met your goal with \(gap.credited) counted."
                }
                if cleared.isEmpty, old.credited < goal, gap.credited == gap.performed,
                   gap.performed == old.performed, let prior, gains.count == 1, let i = gains.first {
                    return "All \(gap.credited) counted this time. Set \(i + 1) went from \(prior[i]) to \(reps[i]). You met your goal."
                }
            }
            let again = old?.additions == 0 ? " again" : ""
            return "\(gap.credited) counted. You met your goal and every minimum\(again)."
        }
        if let i = short.first {
            if short.count == 2, gap.additions == 2 {
                return "\(gain)\(gap.performed) logged. One short on sets \(i + 1) and \(short[1] + 1)."
            }
            let extra = short.count > 1 ? " \(gap.additions) more needed overall." : ""
            return "\(gain)\(gap.performed) logged. Set \(i + 1) needs \(gap.deficits[i]) more to reach \(targets[i]).\(extra)"
        }
        if style.maintaining { return "\(gain)You met your maintenance target." }
        if old?.performed == gap.performed, (old?.additions ?? 0) > 0 {
            return "Same total. You met every set target this time."
        }
        return "\(gain)You met every set target\(old?.additions == 0 ? " again" : "")."
    }

    /// A change in setup can leave the current result valid but break comparison.
    private static func comparable(_ a: LiftPrescription, _ b: LiftPrescription) -> Bool {
        a.order == b.order && a.restContext?.intent == b.restContext?.intent && a.restContext?.earlier == b.restContext?.earlier &&
        a.restContext?.earlierExercises == b.restContext?.earlierExercises &&
        a.restContext?.paired == b.restContext?.paired && a.gymKind == b.gymKind &&
        a.exerciseID == b.exerciseID && a.equipment == b.equipment && a.hands == b.hands &&
        a.rackVerified == b.rackVerified && a.unilateral == b.unilateral && a.repStyle?.scoring == b.repStyle?.scoring &&
        a.rangeHigh == b.rangeHigh && a.targets.map(\.numbers.reps) == b.targets.map(\.numbers.reps) &&
        a.targets.map(\.numbers.repsRight) == b.targets.map(\.numbers.repsRight) &&
        !a.temporary && !b.temporary && a.editedTodayPlan != true && b.editedTodayPlan != true
    }

    static func committed(lift: Lift, request: LiftPrescription, done: [SetEntry], date: Date,
                          now: Date = .now) -> CoachFacts? {
        let logs = TrainingLog.logs
        let history = LiftHistory.sets(for: lift.name).filter { $0.occurrence == lift.id && $0.date <= date }
        let grouped = Dictionary(grouping: history, by: \.date)
        func read(_ p: LiftPrescription, at start: Date) -> Visit? {
            guard p.shortenedBy == nil, p.rackVerified != false, p.displayUnit == Units.current.rawValue,
                  p.repStyle?.accepts(p.targets.map { $0.numbers.reps }) != false,
                  p.repStyle == nil || p.targets.allSatisfy({ $0.numbers.repsRight == nil || $0.numbers.repsRight == $0.numbers.reps }),
                  let log = logs.first(where: { $0.date == start }),
                  // Older routines have a unique date and attempt but no session
                  // token. Preserve verified routine feedback without joining visits.
                  (log.sessionID != nil && log.finished != nil) ||
                    (!p.program && log.sessionID == nil && log.finished == nil),
                  log.stopped != true, !p.program || (p.rangeKey != nil && p.rangeProgram != nil &&
                    p.rangeProgram == log.programID && log.programStartID != nil),
                  let rows = grouped[start], !rows.isEmpty, rows.count <= 1000,
                  rows.allSatisfy({ row in
                      row.replacementFor == nil && (0...100000).contains(row.weight) &&
                      (1...9999).contains(row.reps) && (1...9999).contains(row.repsRight ?? 1) &&
                      (row.repsRight != nil) == lift.unilateral &&
                      (row.enteredLoad == nil || row.enteredLoad?.unit.rawValue == p.displayUnit)
                  }),
                  let review = LiftHistory.verifiedReview(p, on: start, for: lift, allowProgram: true, now: now),
                  review.complete || review.differentLoad || review.completed < p.targets.count
            else { return nil }
            let ordered = p.targets.compactMap { target in rows.first { $0.rowID == target.id } }
            let missing = p.targets.indices.filter { i in !rows.contains { $0.rowID == p.targets[i].id } }
            return Visit(date: start, session: log.sessionID, request: p, review: review, rows: ordered,
                         extras: rows.filter { $0.targetPosition == nil }, missing: missing)
        }
        guard let today = read(request, at: date), let saved = grouped[date], done.count == saved.count,
              Set(done.map(\.id)).count == done.count,
              done.allSatisfy({ row in
                  row.done && saved.contains { $0.rowID == row.id && $0.weight == row.weight &&
                      $0.reps == row.reps && $0.repsRight == row.repsRight && $0.enteredLoad == row.enteredLoad &&
                      $0.replacementFor == row.replacementFor }
              }) else { return nil }

        var matches: [Visit] = []
        var priorLoad: Visit?
        if today.review.complete, today.session != nil, request.technique != .changedTechnique {
            for stamp in grouped.keys.sorted(by: >) where stamp < date {
                if date.timeIntervalSince(stamp) > 90 * 86400 && !matches.isEmpty { break }
                guard let p = grouped[stamp]?.compactMap(\.prescription).first,
                      p.program == request.program, p.rangeKey == request.rangeKey, p.rangeProgram == request.rangeProgram,
                      p.targets.count == request.targets.count, p.stationID == request.stationID,
                      p.barMark == request.barMark, p.pinStep == request.pinStep, p.role == request.role,
                      let prior = read(p, at: stamp), prior.session != nil, prior.review.complete else { continue }
                if p.technique == .changedTechnique || !comparable(p, request) { break }
                if priorLoad == nil { priorLoad = prior }
                if prior.loads == today.loads { matches.append(prior) }
            }
        }
        return describe(lift: lift, today: today, matches: matches, priorLoad: priorLoad)
    }

    private static func describe(lift: Lift, today: Visit, matches: [Visit], priorLoad: Visit?) -> CoachFacts {
        let p = today.request
        let targets = p.targets.map { $0.numbers.reps }
        let rights = p.targets.compactMap { $0.numbers.repsRight }
        let top = (p.repStyle?.high ?? p.rangeHigh).flatMap { (1...9999).contains($0) ? $0 : nil }
        let gap = today.review.complete ? Gap(today.reps, targets: targets, style: p.repStyle, high: top) : nil
        let right = today.review.complete && lift.unilateral ? Gap(today.right, targets: rights, style: p.repStyle, high: top) : nil
        var requirements: [String] = []
        if !today.missing.isEmpty {
            if !today.extras.isEmpty { requirements.append("Extra work saved.") }
            requirements += today.missing.map { "Planned set \($0 + 1) is still open." }
        }
        if today.review.differentLoad { requirements.append("The load differed from the plan. Rep targets can’t be scored at that load.") }
        if let gap {
            requirements.append(gap.explanation(side: right == nil ? "" : "Left · ", targets: targets))
            if let right { requirements.append(right.explanation(side: "Right · ", targets: rights)) }
            if p.nextPlanEdited != true, !p.temporary, let high = top, let left = gap.ceilingGap, left + (right?.ceilingGap ?? 0) > 0,
               p.repStyle?.maintaining != true, p.repStyle?.paused != true, lift.equipment.hasWeight,
               lift.equipment != .assisted, high > (targets.min() ?? high) {
                requirements.append("For a weight increase, reach \(high) on all \(targets.count) sets\(right == nil ? "" : " per side").")
            }
        }
        let requirement = requirements.joined(separator: " ")
        let total = "\(today.total) \(lift.unilateral ? "reps across both sides" : "total")"
        var compact = today.review.complete ? total : "\(today.rows.count) of \(targets.count) planned sets"
        var detail = [String]()
        if let selfReport = p.technique { detail.append(selfReport.observation) }
        if let prior = matches.first {
            var changes = [String]()
            func changesFor(_ actual: [Int], _ past: [Int], _ side: String) {
                for i in actual.indices where actual[i] != past[i] {
                    let d = actual[i] - past[i]
                    let word = d > 0 ? "up" : "down"
                    changes.append("\(side)\(side.isEmpty ? "Set" : "set") \(i + 1) \(word) \(abs(d))")
                }
            }
            changesFor(today.reps, prior.reps, lift.unilateral ? "Left " : "")
            changesFor(today.right, prior.right, "Right ")
            let delta = today.total - prior.total
            let net = delta == 0 ? "Same total" : "\(abs(delta)) \(delta > 0 ? "more" : "fewer") \(abs(delta) == 1 ? "rep" : "reps")"
            compact = "\(changes.count == 1 ? changes[0] : changes.isEmpty ? "Matched" : delta == 0 ? "Reps shifted" : net) · \(total)"
            if changes.isEmpty {
                detail.append("You matched the last comparable visit.")
            } else {
                detail.append(delta == 0 ? "Same total as last time at this load." : "\(net) than last time at this load.")
            }
            if lift.unilateral && changes.count == 1,
               let i = today.reps.indices.first(where: { today.reps[$0] != prior.reps[$0] || today.right[$0] != prior.right[$0] }) {
                let left = today.reps[i] == prior.reps[i]
                changes.append("\(left ? "Left" : "Right") stayed at \(left ? today.reps[i] : today.right[i])")
            }
            if !changes.isEmpty { detail.append(changes.joined(separator: ", ") + ".") }
        } else if let old = priorLoad, let load = today.loads.first, let before = old.loads.first,
                  Set(today.loads).count == 1, Set(old.loads).count == 1, load != before {
            let label = lift.equipment == .assisted ? (load < before ? "Less help" : "More help") : (load > before ? "Heavier" : "Lighter")
            compact = "\(label) · \(total)"
            detail.append("\(label) this visit. Previously \(old.total) reps at \(lift.weightText(before)).")
        }
        if let gap, let style = p.repStyle, !p.temporary, p.stopped != true {
            if let right {
                let status = gap.additions == 0 && right.additions == 0 ? "Both sides met the goal." :
                    gap.additions == 0 ? "Right side still short." :
                    right.additions == 0 ? "Left side still short." : "Both sides still short."
                compact += " · " + status
            } else if let summary = headline(today.reps, previous: matches.first?.reps, targets: targets, style: style) {
                compact = summary
                if let cap = gap.cap, let prior = matches.first?.reps,
                   let i = prior.firstIndex(where: { $0 > cap }) {
                    let before = Gap(prior, targets: targets, style: style, high: nil)
                    detail.insert("Last time, \(before.credited) counted. Only \(cap) of the previous \(prior[i]) on set \(i + 1) counted.", at: 0)
                } else if style.kind == .total, let prior = matches.first?.reps,
                          let i = prior.firstIndex(where: { $0 < style.low }), gap.additions == 0 {
                    let before = Gap(prior, targets: targets, style: style, high: nil)
                    detail.insert("Last time, \(before.credited) counted, but set \(i + 1) had \(prior[i]) of the minimum \(style.low).", at: 0)
                }
                if style.kind == .fixed, style.paused != true, p.nextPlanEdited != true,
                   let i = gap.deficits.firstIndex(where: { $0 > 0 }),
                   (0..<i).contains(where: { today.reps[$0] > targets[$0] }), targets.count <= 5 {
                    detail.append("Try pacing the sets toward \(targets.map(String.init).joined(separator: "/")).")
                }
            }
        }
        if p.nextPlanEdited == true { detail.append("Your plan changed. These targets apply to this visit only.") }
        let blocks: [Block] = [30, 60, 90].compactMap { days in
            let visits = matches.prefix { today.date.timeIntervalSince($0.date) <= Double(days * 86400) }
            guard let first = visits.last else { return nil }
            return Block(days: days, totals: visits.reversed().map(\.total) + [today.total], firstDate: first.date)
        }
        if let b = blocks.last, b.totals.count >= 4, p.plateau?.outcome != .completed,
           b.change != matches.first.map({ today.total - $0.total }) {
            if Set(b.totals).count == 1 {
                detail.append("Held \(today.total) reps across \(b.totals.count) visits.")
            } else {
                let net = b.change == 0 ? "Same total" : "\(abs(b.change)) \(b.change > 0 ? "more" : "fewer") \(abs(b.change) == 1 ? "rep" : "reps")"
                detail.append("\(net) over \(b.totals.count) visits in the last \(b.days) days. Totals ranged from \(b.totals.min() ?? 0) to \(b.totals.max() ?? 0).")
            }
        }
        detail.append(requirement)
        if let volume = today.volumeLb, volume > 0 {
            let prior = matches.first?.volumeLb.map { " (previously \($0))" } ?? ""
            detail.append("Planned work · \(volume) lb·reps\(prior).")
        }
        if !today.extras.isEmpty {
            let volume = today.extraVolumeLb.map { " · \($0) lb·reps" } ?? ""
            detail.append("\(today.extras.count) extra \(today.extras.count == 1 ? "set" : "sets") outside this total\(volume).")
        }
        return CoachFacts(today: today, previous: matches.first, last: priorLoad, gap: gap, rightGap: right, compact: compact,
                          detail: detail.joined(separator: " "), requirement: requirement, blocks: blocks)
    }
}

extension CoachFacts {
    /// Private and requested on demand. Body mass uses the BodyStore's canonical
    /// kilograms. Allow one recent manual reading per visit, never a future one.
    var canCompareRatio: Bool {
        guard let previous, let load = today.loads.first, load > 0, Set(today.loads).count == 1,
              today.reps == previous.reps, today.right == previous.right,
              ["Barbell", "Dumbbells", "Kettlebell"].contains(today.request.equipment),
              today.volumeLb != nil else { return false }
        return true
    }

    func ratio(previousKg: Double, previousAt: Date, todayKg: Double, todayAt: Date) -> String? {
        guard canCompareRatio, let previous, let load = today.loads.first,
              (20...400).contains(previousKg), (20...400).contains(todayKg),
              previousAt < todayAt, todayAt > previous.date,
              (0...604800).contains(previous.date.timeIntervalSince(previousAt)),
              (0...604800).contains(today.date.timeIntervalSince(todayAt)) else { return nil }
        let pair = today.request.equipment != "Barbell" && today.request.hands == 2 && today.request.unilateral == false
        let kilograms = Double(load) * (pair ? 2 : 1) * 0.45359237
        let old = String(format: "%.2f", kilograms / previousKg)
        let current = String(format: "%.2f", kilograms / todayKg)
        let label = pair ? "Combined load" : "Load"
        return "\(label) relative to body weight · \(old)× then, \(current)× now. Your external load stayed the same."
    }

    /// Optional evidence only. Set completion timestamps and rest deadlines
    /// cannot construct this measurement. No inference from private notes.
    struct CapacityEvidence {
        let session: UUID
        let seconds: Int
        let continuous: Bool
        let sameRangeOfMotion: Bool
    }

    func capacity(goalIsTime: Bool, prior: CapacityEvidence, current: CapacityEvidence) -> String? {
        guard goalIsTime, let previous, prior.session == previous.session, current.session == today.session,
              prior.continuous, current.continuous, prior.sameRangeOfMotion, current.sameRangeOfMotion,
              previous.reps == today.reps, previous.right == today.right,
              today.extras.isEmpty, previous.extras.isEmpty,
              (1...86400).contains(prior.seconds), (1...86400).contains(current.seconds),
              current.seconds < prior.seconds else { return nil }
        return "Same work in \(prior.seconds - current.seconds) fewer seconds."
    }

}
