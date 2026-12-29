import Foundation

/// What the Done screen says about each lift, beyond the totals in
/// `WorkoutSummary`: the record shown on the gold award, the other records,
/// each lift against its last real session, and what progression will start
/// it on next time. Worked out once from the finished workout's lifts and
/// sets. Everything it compares with (`lift.history`, `lift.best`) was read
/// when the workout began, so today is never compared with itself.
struct CompletionReport {
    /// A lift's top set against the top set of its last session.
    struct Trend: Equatable {
        enum Kind: Equatable { case up, same, down, first }
        let kind: Kind
        /// "+5 lb", "+2 reps", "5 lb less help", "Same", "−5 lb", "Baseline".
        let short: String
        /// For VoiceOver: "up 5 lb on last time".
        let spoken: String
        /// Build 29: last time's top set as the receipt shows it, "60 × 8"
        /// or "25 reps"; nil when not known.
        var was: String? = nil
    }

    /// One lift of the workout, in a compact row.
    struct LiftRow: Identifiable {
        let id: String
        let lift: String
        /// Sets ticked, and sets the lift had.
        let sets: Int
        let planned: Int
        /// "75 lb each × 10", or nil when the lift was skipped.
        let best: String?
        let record: Bool
        /// Nil when the lift was skipped.
        let trend: Trend?
        /// The lift's icon on its row.
        let glyph: EquipmentGlyph.Kind
        /// "4 × 6": sets ticked by the top set's reps. Empty when skipped.
        let scheme: String
        /// The top set's number as a lift row shows it: "230", "BW", "+25".
        /// Empty when skipped.
        let top: String
        /// "each" for a dumbbell pair, "assist" for an assisted lift.
        let unit: String?
        /// Ticked original IDs. Additional work stays in the session total.
        var plannedDone: Int? = nil
        var coach: CoachFacts? = nil
        var coachSpoken: String? { coach.map { "\(lift). \($0.compact)" } }
        var skipped: Bool { sets == 0 }
        /// "3 of 4 sets"
        var setsText: String {
            let count = plannedDone ?? sets
            let extra = sets - count
            let base = "\(count) of \(planned) \(planned == 1 ? "set" : "sets")"
            return extra > 0 ? "\(base), \(extra) extra" : base
        }
    }

    /// A set that beat the lift's best from before this workout.
    struct RecordRow: Identifiable {
        /// Which rule the record passed, in the order the award prefers them.
        enum Kind: Int, Comparable {
            case heavier = 0, lessHelp, moreReps, estimatedMax, other
            static func < (a: Kind, b: Kind) -> Bool { a.rawValue < b.rawValue }
        }

        var id: String { lift }
        let lift: String
        /// "75 lb each × 10"
        let set: String
        /// "was 70 × 10", "est. max 276 lb, was 270", "was 12 reps".
        let was: String
        /// The whole sentence from `RecordWording`, for VoiceOver.
        let line: String
        let kind: Kind
        /// How far past the old number, as a fraction of it (0.07 is 7%).
        let gain: Double
        /// The lift's place in the workout.
        let order: Int
    }

    /// One suggestion for the lift's next session.
    struct NextLine: Identifiable {
        let id: String
        let lift: String
        /// "Go up: 80 lb each × 10", "Repeat 75 lb each until every set hits 10".
        let text: String
        /// "Go up", "Less help", "One more rep", "Repeat".
        let verdict: String
        let glyph: EquipmentGlyph.Kind
        /// "3 × 10", or "3 sets" when the reps differ.
        let scheme: String
        /// The first set's number: "80", "BW", "+25".
        let top: String
        /// "each" for a dumbbell pair, "assist" for an assisted lift.
        let unit: String?
        /// The compact row cannot explain every requested set or a miss.
        var showDetail = false
        var targetReview = false
        var spoken: String { "\(lift). \(targetReview ? "Target review" : "Suggested next time"). \(text)" }
    }

    /// What progression suggests, worked out once: the sentence, and the
    /// parts a lift row shows.
    struct NextPlan {
        let text: String
        let verdict: String
        let scheme: String
        /// The first set's weight.
        let weight: Int
        var showDetail = false
        var repeatsRequest = false
    }

    /// Lifts trained in workout order, then the skipped ones.
    let rows: [LiftRow]
    /// Best first: see `rank(_:)`.
    let records: [RecordRow]
    let next: [NextLine]

    static let empty = CompletionReport(rows: [], records: [], next: [])

    /// The record on the large gold award.
    var plate: RecordRow? { records.first }
    /// The records listed under the award.
    var otherRecords: [RecordRow] { Array(records.dropFirst()) }
    /// Lifts with at least one set ticked, of the lifts in the workout; the
    /// same definitions `WorkoutSummary` uses.
    var liftsDone: Int { rows.filter { !$0.skipped }.count }
    var liftsPlanned: Int { rows.count }
    var sets: Int { rows.reduce(0) { $0 + $1.sets } }

    // MARK: Building

    /// - Parameters:
    ///   - programLifts: only verified, compatible program work can
    ///     show a conditional next step. The calendar still owns the day.
    ///   - finishedStart: the saved visit marker on Done. Omit for a pure draft preview.
    ///   - kit: the kit for an equipment kind; Settings' kit when nil.
    static func make(lifts: [Lift], sets: [String: [SetEntry]], programLifts: Set<String> = [],
                     prescriptions: [String: LiftPrescription]? = nil,
                     fromProgram: Bool = false, finishedStart: Date? = nil,
                     kit: (@MainActor (Equipment) -> Progression.Kit)? = nil) -> CompletionReport {
        let hints = RestPolicy.hints
        var trained: [LiftRow] = []
        var skipped: [LiftRow] = []
        var records: [RecordRow] = []
        var next: [NextLine] = []
        for (order, lift) in lifts.enumerated() {
            let list = sets[lift.id] ?? []
            let done = list.filter(\.done)
            let request = prescriptions?[lift.id]
            let planned = (request?.shortenedBy != nil ? request?.accepted?.count : nil)
                ?? request?.targets.count ?? list.count
            guard let top = topSet(done, lift: lift) else {
                skipped.append(LiftRow(id: lift.id, lift: lift.name, sets: 0, planned: planned,
                                       best: nil, record: false, trend: nil,
                                       glyph: lift.glyph, scheme: "", top: "", unit: nil))
                continue
            }
            var isRecord = false
            if request?.stopped != true, let best = topSet(done.filter(\.isRecord), lift: lift) {
                isRecord = true
                records.append(record(best, lift: lift, order: order))
            }
            let reps = done.map { repsText($0, lift: lift) }
            let scheme: String
            if done.contains(where: { ($0.repsRight != nil) != lift.unilateral }) {
                scheme = "\(done.count) \(done.count == 1 ? "set" : "sets")"
            } else if Set(done.map(\.recordLoad)).count > 1 {
                scheme = "\(done.count) sets · top"
            } else if Set(reps).count == 1 {
                scheme = "\(done.count) × \(reps[0])"
            } else {
                scheme = reps.count <= 4 ? reps.joined(separator: ", ") : "\(done.count) sets"
            }
            let facts = finishedStart.flatMap { date in
                request.flatMap { CoachFacts.committed(lift: lift, request: $0, done: done, date: date) }
            }
            // A legacy top-set comparison is only a preview. It cannot establish
            // a change on a saved visit with missing or conflicting evidence.
            let comparison = finishedStart == nil ? trend(top, lift: lift) : nil
            trained.append(LiftRow(id: lift.id, lift: lift.name, sets: done.count, planned: planned,
                                   best: setText(top, lift: lift), record: isRecord, trend: comparison,
                                   glyph: lift.glyph, scheme: lift.isTimedHold && !scheme.hasSuffix("sets") ? scheme + " sec" : scheme, top: number(top.weight, lift: lift),
                                   unit: unit(lift), plannedDone: request?.review(done).completed, coach: hints && request?.stopped != true ? facts : nil))
            guard hints, request?.stopped != true, request?.nextPlanEdited != true,
                  request?.repStyle?.maintaining != true, request?.repStyle?.paused != true,
                  finishedStart == nil || facts != nil else { continue }
            let trial = facts.flatMap { Plateau.result(for: lift, request: $0.today.request, now: .now, contextOnly: true) }
            if let trial { trained[trained.count - 1].coach?.detail += " " + trial }
            if fromProgram, let request, request.program,
               let date = finishedStart, !request.temporary, request.hasCurrentStation,
               !ProgramEngine.needsRecheck(since: date, now: .now),
               let receipt = TrainingLog.logs.first(where: { $0.date == date }),
               let id = receipt.programID, receipt.stopped != true,
               facts?.missed != true, let offer = ProgramEngine.nextStyled(lift, request: request, done: done),
               let row = offer.sets.first,
               LiftHistory.reviewContext(for: lift, baseline: nil, proposed: offer.sets, now: .now, programID: id, programKey: request.rangeKey) == nil {
                let detail = offer.reason.map { " " + $0 } ?? ""
                let agreement = request.repStyle?.accepts(offer.sets.map(\.reps)) == true
                    ? CoachFacts.totalAgreement(request) : nil
                let numbers = numbersText(offer.sets, lift: lift) + (agreement.map { ". " + $0 } ?? "")
                let text = "On a matching day, \(numbers).\(detail) The calendar and equipment can change this."
                let target = Set(offer.sets.map(\.reps)).count == 1
                    ? "\(offer.sets.count) × \(row.reps)" : "\(offer.sets.count) sets"
                next.append(NextLine(id: lift.id, lift: lift.name, text: text, verdict: "If unchanged",
                                     glyph: lift.glyph, scheme: agreement == nil ? target : "Total goal",
                                     top: number(row.weight, lift: lift), unit: unit(lift), showDetail: true))
            } else if fromProgram, let request, request.program, let facts,
                      let first = request.targets.first, let date = finishedStart,
                      !ProgramEngine.needsRecheck(since: date, now: .now),
                      facts.missed || trial != nil || (request.repStyle?.kind == .total && facts.gap?.additions == 0) {
                // Explain the frozen request, never turn a miss into a forecast.
                let original = request.targets.map(\.numbers)
                let target = original.map { String($0.reps) }.joined(separator: "/")
                var text = facts.requirement
                var scheme = "This visit"
                if facts.missed && facts.today.review.complete, request.repStyle?.kind != .total,
                   request.repStyle != nil || request.rangeHigh != nil,
                   let run = ProgramRun.saved, run.program == request.rangeProgram, run.open == nil,
                   let key = request.rangeKey, let score = run.memory[key], !score.hit,
                   score.source?.session == facts.today.session, score.retry == original.map(\.reps),
                   Set(original.map(\.weight)).count == 1, !lift.unilateral,
                   Progression.startIfUnavailable(original, kit: kit?(lift.equipment) ?? Progression.kit(for: lift)) == nil {
                    scheme = target
                    text += " For the same target, retry \(target) at \(lift.weightText(first.numbers.weight))."
                }
                next.append(NextLine(id: lift.id, lift: lift.name, text: text, verdict: "Target",
                                     glyph: lift.glyph, scheme: scheme, top: number(first.numbers.weight, lift: lift),
                                     unit: unit(lift), showDetail: true, targetReview: true))
            }
            // Resumed legacy snapshots have no frozen request. Withhold
            // a verdict when it cannot be checked or the day was temporary.
            if !fromProgram, !programLifts.contains(lift.id), request?.program != true, request?.temporary != true,
               !StationBook.requires(lift.kit) || request?.hasCurrentStation == true,
               request == nil || request?.displayUnit == Units.current.rawValue,
               prescriptions == nil || request != nil {
                var checked: LoggedSet?
                if let date = finishedStart {
                    // In-memory rows alone cannot certify the committed workout.
                    // Keep the summary and history even when advice must be withheld.
                    guard let request, date <= Date.now,
                          !ProgramEngine.needsRecheck(since: date, now: .now),
                          let baseline = LiftHistory.routineBaseline(for: lift),
                          baseline.date == date, baseline.prescription == request else { continue }
                    checked = baseline
                    let current = request.review(done)
                    if current.qualified {
                        // The baseline already checked the full saved receipt for this hit.
                        guard baseline.qualified == true else { continue }
                    } else {
                        guard let saved = LiftHistory.verifiedReview(request, on: date, for: lift),
                              saved.qualified == current.qualified, saved.complete == current.complete,
                              saved.completed == current.completed, saved.differentLoad == current.differentLoad,
                              saved.shortfalls == current.shortfalls else { continue }
                    }
                }
                let k = kit?(lift.equipment) ?? Progression.kit(for: lift)
                if let n = nextPlan(done: done, planned: planned, lift: lift, kit: k, request: request, baseline: checked, scoredMiss: facts?.missed == true) {
                    var text = n.text
                    if let facts, facts.missed, n.repeatsRequest, !facts.today.review.complete || request?.repStyle == nil {
                        text = facts.requirement
                        if request?.repStyle?.kind != .total, let request, facts.today.review.complete {
                            text += " Repeat \(numbersText(request.targets.map(\.numbers), lift: lift))."
                        }
                    }
                    next.append(NextLine(id: lift.id, lift: lift.name, text: text, verdict: n.verdict, glyph: lift.glyph,
                                         scheme: n.scheme, top: number(n.weight, lift: lift), unit: unit(lift),
                                         showDetail: n.showDetail || trial != nil || facts?.missed == true))
                }
            }
        }
        return CompletionReport(rows: trained + skipped, records: rank(records), next: next)
    }

    /// The award goes to the strongest kind of record: a heavier weight, then
    /// less help, then more reps (at the same weight, or bodyweight), then a
    /// higher estimated max. Within a kind, the biggest step past the old
    /// number as a fraction of it; then the earlier lift in the workout.
    static func rank(_ list: [RecordRow]) -> [RecordRow] {
        list.sorted { a, b in
            if a.kind != b.kind { return a.kind < b.kind }
            if a.gain != b.gain { return a.gain > b.gain }
            return a.order < b.order
        }
    }

    // MARK: Sets

    /// A set with its unit: "230 lb × 6", "75 lb each × 10", "+25 lb × 6",
    /// "40 lb assist × 8", "12 reps", "10/9 reps" for a one-side lift.
    static func setText(_ s: SetEntry, lift: Lift) -> String {
        let reps = repsText(s, lift: lift)
        if lift.isTimedHold { return "\(reps) sec" }
        if lift.equipment == .bodyweight { return "\(reps) reps" }
        return "\(RecordWording.markedWeight(s, lift: lift)) × \(reps)"
    }

    /// "6", or "10/9" for a one-side lift.
    static func repsText(_ s: SetEntry, lift: Lift) -> String {
        if let right = s.repsRight { return "\(s.reps)/\(right)" }
        return lift.unilateral ? "\(s.reps)/–" : "\(s.reps)"
    }

    /// A weight the way a lift row shows it: "230", "BW", "+25".
    static func number(_ weight: Int, lift: Lift) -> String {
        switch lift.equipment {
        case .bodyweight: return "BW"
        case .weighted: return "+\(Units.number(weight))"
        default: return Units.number(weight)
        }
    }

    /// The small word under a lift row's number: "each" for a dumbbell
    /// pair, "assist" for an assisted lift.
    static func unit(_ lift: Lift) -> String? {
        if lift.isPair { return "each" }
        if lift.equipment == .assisted { return "assist" }
        return nil
    }

    /// The set that best shows the lift, by the same rule as the summary:
    /// most reps for bodyweight, least help for assisted, else the heaviest
    /// (then the most reps).
    static func topSet(_ list: [SetEntry], lift: Lift) -> SetEntry? {
        let comparable = list.filter { ($0.repsRight != nil) == lift.unilateral }
        return (comparable.isEmpty ? list : comparable).max { a, b in
            if lift.equipment != .bodyweight && a.recordLoad != b.recordLoad {
                return lift.equipment == .assisted ? a.recordLoad > b.recordLoad : a.recordLoad < b.recordLoad
            }
            return effectiveReps(a, lift) < effectiveReps(b, lift)
        }
    }

    /// A one-side set counts its weaker side.
    private static func effectiveReps(_ s: SetEntry, _ lift: Lift) -> Int {
        lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps
    }

    // MARK: Records

    /// A record set against the best from before this workout, with which
    /// rule it passed. The rules and their order match `LiftHistory.beats`
    /// and `RecordWording.describe`.
    static func record(_ s: SetEntry, lift: Lift, order: Int) -> RecordRow {
        let best = LiftHistory.seed(lift)
        let reps = effectiveReps(s, lift)
        let wording = RecordWording.describe(set: s, lift: lift, over: best)
        let line = wording.line
        let kind: RecordRow.Kind
        let gain: Double
        let was: String
        switch wording.kind {
        case .mostReps:
            kind = .moreReps
            gain = fraction(reps - best.reps, of: best.reps)
            was = wording.was
        case .lessAssist, .heaviest:
            let assist = wording.kind == .lessAssist
            kind = assist ? .lessHelp : .heavier
            gain = best.load > 0 ? Double(abs(s.recordLoad - best.load)) / Double(best.load) : 0
            if assist && best.mark == nil && Units.current == .lb {
                was = "was \(Units.text(best.weight)) assist"
            } else {
                was = wording.was
            }
        case .moreReps:
            let prior = LiftHistory.mostReps(best, at: s.weight, rule: LiftHistory.rule(lift), mark: s.recordMark)
            kind = .moreReps
            gain = prior == Int.max ? 0 : fraction(reps - prior, of: prior)
            was = wording.was
        case .estimatedMax:
            let e1 = SmartSets.estimatedMax(weight: s.weight, reps: reps) ?? 0
            kind = .estimatedMax
            gain = fraction(e1 - best.e1rm, of: best.e1rm)
            was = "est. max \(Units.text(e1)), was \(Units.number(best.e1rm))"
        case .best:
            kind = .other
            gain = 0
            was = "best set yet"
        }
        return RecordRow(lift: lift.name, set: setText(s, lift: lift), was: was, line: line,
                         kind: kind, gain: gain, order: order)
    }

    private static func fraction(_ step: Int, of base: Int) -> Double {
        guard base > 0 else { return 0 }
        return Double(step) / Double(base)
    }

    // MARK: Against last time

    private static let firstTime = Trend(kind: .first, short: "Baseline", spoken: "first time, your baseline")

    /// The top set against the top set of the lift's last session, by the
    /// same rules as the summary. Outside UI tests that history is only what
    /// this phone logged.
    static func trend(_ s: SetEntry, lift: Lift) -> Trend {
        guard let last = lift.history.first, !last.sets.isEmpty else { return firstTime }
        let parsed: [RepPoint] = last.sets.enumerated().map { index, text in
            let parts = text.split(separator: "×")
            let w = Int(parts.first ?? "") ?? 0
            let r = last.comparisonReps?[safe: index] ?? Int(parts.last ?? "") ?? 0
            let mark = last.marks?.count == last.sets.count ? last.marks?[index] : nil
            return RepPoint(weight: w, reps: r, mark: mark)
        }
        let reps = effectiveReps(s, lift)
        func markedTrend(_ previous: RepPoint) -> Trend? {
            let unit = Units.current
            let priorUnit = previous.mark?.unit ?? .lb
            let different = priorUnit != unit ||
                previous.mark?.matchesTarget(pounds: previous.weight, displayUnit: unit.rawValue) == false ||
                s.recordMark?.matchesTarget(pounds: s.weight, displayUnit: unit.rawValue) == false
            guard different || (previous.weight != s.weight && previous.load == s.recordLoad) else { return nil }
            if s.recordLoad == previous.load { return repsTrend(reps - previous.reps) }
            let assist = lift.equipment == .assisted
            let up = assist ? s.recordLoad < previous.load : s.recordLoad > previous.load
            let text = assist ? (up ? "Less help" : "More help") : (up ? "Heavier" : "Lighter")
            let old = previous.mark.map { "\($0.token) \($0.unit.symbol)" } ?? "stored \(previous.weight) lb"
            return Trend(kind: up ? .up : .down, short: text, spoken: "\(text) than last time at \(old)")
        }
        switch lift.equipment {
        case .bodyweight:
            let was = parsed.map(\.reps).max() ?? 0
            var t = repsTrend(reps - was, timed: lift.isTimedHold)
            t.was = "\(was) \(lift.isTimedHold ? "sec" : "reps")"
            return t
        case .assisted:
            guard let was = parsed.min(by: { a, b in a.load != b.load ? a.load < b.load : a.reps > b.reps }) else { return firstTime }
            if let trend = markedTrend(was) { return trend }
            let less = was.weight - s.weight
            let u = Units.current
            let gap = Units.gap(was.weight, s.weight)
            if less > 0 { return Trend(kind: .up, short: "\(gap) \(u.symbol) less help", spoken: "\(gap) \(u.spoken) less help than last time") }
            if less < 0 { return Trend(kind: .down, short: "\(gap) \(u.symbol) more help", spoken: "\(gap) \(u.spoken) more help than last time") }
            return repsTrend(reps - was.reps)
        default:
            guard let was = parsed.max(by: { a, b in a.load != b.load ? a.load < b.load : a.reps < b.reps }) else { return firstTime }
            if let trend = markedTrend(was) { return trend }
            let d = s.weight - was.weight
            let u = Units.current
            let gap = Units.gap(s.weight, was.weight)
            let before = "\(Units.number(was.weight)) × \(was.reps)"
            if d > 0 { return Trend(kind: .up, short: "+\(gap) \(u.symbol)", spoken: "up \(gap) \(u.spoken) on last time", was: before) }
            if d < 0 { return Trend(kind: .down, short: "−\(gap) \(u.symbol)", spoken: "\(gap) \(u.spoken) under last time", was: before) }
            var t = repsTrend(reps - was.reps)
            t.was = before
            return t
        }
    }

    private static func repsTrend(_ d: Int, timed: Bool = false) -> Trend {
        if d > 0 {
            let unit = timed ? "sec" : d == 1 ? "rep" : "reps"
            return Trend(kind: .up, short: "+\(d) \(unit)", spoken: "up \(d) \(unit) on last time")
        }
        if d < 0 {
            let unit = timed ? "sec" : d == -1 ? "rep" : "reps"
            return Trend(kind: .down, short: "−\(-d) \(unit)", spoken: "\(-d) \(unit) under last time")
        }
        return Trend(kind: .same, short: "Same", spoken: "same as last time")
    }

    // MARK: Next time

    /// What progression will start the lift on next time, with today's sets
    /// as last time and no readiness (tomorrow's isn't known). Nil when
    /// `Progression` has nothing to say.
    static func nextText(done: [SetEntry], planned: Int, lift: Lift, kit: Progression.Kit) -> String? {
        nextPlan(done: done, planned: planned, lift: lift, kit: kit)?.text
    }

    /// The same suggestion, with the parts the Done screen's row shows.
    static func nextPlan(done: [SetEntry], planned: Int, lift: Lift, kit: Progression.Kit,
                         request: LiftPrescription? = nil, baseline: LoggedSet? = nil, scoredMiss: Bool = false) -> NextPlan? {
        guard request?.temporary != true, request?.program != true, request?.stopped != true,
              request?.nextPlanEdited != true,
              !done.isEmpty else { return nil }
        let review = request?.review(done)
        let last = request?.targets.map(\.numbers) ?? done.map { s in
            Progression.Numbers(weight: s.weight, reps: s.reps, repsRight: lift.unilateral ? s.repsRight : nil)
        }
        let plan: Progression.Plan
        if let style = lift.repStyle {
            guard let request, request.repStyle?.scoring == style.scoring, request.targets.count == planned else {
                return nil
            }
            if let baseline {
                plan = Progression.routineStyle(style, lift: lift, kit: kit, baseline: baseline,
                                                original: last, eligible: baseline.qualified == true,
                                                reason: "Repeat the planned sets before increasing.", stall: true)
            } else {
                let actual = request.targets.compactMap { target -> Progression.Numbers? in
                    guard let row = done.first(where: { $0.done && $0.id == target.id }) else { return nil }
                    return .init(weight: row.weight, reps: row.reps, repsRight: row.repsRight)
                }
                guard let made = Progression.styled(style, kit: kit, requested: last, actual: actual,
                                                     eligible: review?.qualified == true,
                                                     name: style.isSetup ? lift.name : nil) else { return nil }
                plan = made
            }
        } else {
            guard var made = Progression.plan(kit: kit, targetReps: lift.reps, count: max(planned, last.count),
                                              last: last, readiness: nil, qualified: review?.qualified) else { return nil }
            // Build 21: the same stall answer Start will give next time.
            if baseline != nil, review?.qualified == false, made.choice == .repeatLast {
                let visits = LiftHistory.routineVisits(for: lift)
                if visits.first?.requested == last, let drop = RoutineStall.drop(kit: kit, visits: visits) { made = drop }
            }
            plan = made
        }
        guard let firstLast = last.first, let first = plan.sets.first,
              // An unavailable historical reference may stay in the editor
              // with a warning. It is not a recommendation for next time.
              Progression.startIfUnavailable(plan.sets, kit: kit) == nil else { return nil }
        let base = Progression.usable(firstLast, kit: kit)
        let numbers = numbersText(plan.sets, lift: lift)
        let reps: [String] = plan.sets.map { (n: Progression.Numbers) -> String in
            if let right = n.repsRight { return "\(n.reps)/\(right)" }
            return "\(n.reps)"
        }
        let varied = Set(plan.sets.map(\.weight)).count > 1
        let scheme = varied ? "\(plan.sets.count) sets, from" :
            Set(reps).count == 1 ? "\(plan.sets.count) × \(reps[0])" :
            reps.count <= 4 ? reps.joined(separator: ", ") : "\(plan.sets.count) sets"
        let text: String
        let verdict: String
        if let baseline,
           let check = LiftHistory.reviewContext(for: lift, baseline: baseline, proposed: plan.sets, now: .now) {
            return NextPlan(text: check, verdict: "Review", scheme: "Check load",
                            weight: firstLast.weight, showDetail: true)
        }
        // Build 21: a step back or a stall answer says why on its own line.
        if plan.choice == .lighter, let why = plan.reason {
            return NextPlan(text: why, verdict: "Lighter", scheme: scheme, weight: first.weight, showDetail: true)
        }
        // Describe only the already selected plan. Preserve holds and review
        // warnings verbatim, including an unavailable authorized plate step.
        if let style = request?.repStyle, style.kind == .total, let goal = style.goal,
           !varied, style.accepts(plan.sets.map(\.reps)), review?.complete == true,
           plan.choice == .progress || (plan.choice == .repeatLast && plan.sets == last &&
                scoredMiss) {
            let advance = plan.choice == .progress
            let conditional = advance && kit.equipment == .barbell && !kit.hasPlateList
            let lead = conditional ? "If your plates fit, aim" : "Aim"
            let side = lift.unilateral ? " per side" : ""
            let at = lift.equipment == .bodyweight ? "" : " at \(lift.weightText(first.weight))"
            let action = "\(lead) for \(goal) total\(side)\(at), with \(style.low)–\(style.high) per set."
            return NextPlan(text: action, verdict: advance ? (conditional ? "If plates fit" : "Go up") : "Repeat",
                            scheme: "\(goal) total\(side)", weight: first.weight, showDetail: true,
                            repeatsRequest: !advance)
        }
        if plan.choice == .repeatLast && zip(last, plan.sets).contains(where: { $0.weight != $1.weight }) {
            verdict = "Adjusted"
            text = "Adjusted for today’s equipment. \(numbers)."
        } else if plan.choice == .progress {
            if varied {
                verdict = "By set"
            } else if kit.equipment.hasWeight && first.weight != base.weight {
                verdict = kit.equipment == .assisted ? "Less help" : "Go up"
            } else if lift.repStyle?.isSetup == true {
                let change = first.reps - base.reps
                verdict = change == 1 ? (lift.unilateral ? "One more per side" : "One more rep") : "\(change) more reps"
            } else if lift.repStyle?.kind == .paced {
                let increase = zip(plan.sets, last).reduce(0) { $0 + $1.0.reps - $1.1.reps }
                verdict = increase == 1 ? (lift.unilateral ? "One more per side" : "One more rep") : "By set"
            } else {
                let change = first.reps - base.reps
                verdict = change == 1 ? "One more rep" : "\(change) more reps"
            }
            text = lift.repStyle != nil ? (plan.reason ?? numbers) : "\(verdict): \(numbers)"
        } else {
            verdict = "Repeat"
            let target = lift.reps
            if let review {
                if review.completed < planned {
                    text = "\(review.completed) of \(planned) planned sets logged. Repeat \(numbers)."
                } else if review.differentLoad {
                    text = "The load changed. Check the original targets of \(numbers)."
                } else if let style = lift.repStyle, style.maintaining || style.paused == true {
                    return nil
                } else if review.complete, let short = review.shortfalls.first {
                    text = "\(short.description). Repeat \(numbers)."
                } else if let why = plan.reason, lift.repStyle != nil {
                    text = why
                } else {
                    text = "Repeat \(numbers)."
                }
            } else if !kit.equipment.hasWeight {
                text = "Repeat until every set hits \(target) reps"
            } else if Set(plan.sets.map(\.weight)).count == 1 {
                text = "Repeat \(lift.weightText(first.weight)) until every set hits \(target)"
            } else {
                text = "Repeat today’s weights until every set hits \(target)"
            }
        }
        if scoredMiss, review?.complete == true, plan.choice == .repeatLast, plan.sets == last,
           let style = request?.repStyle, style.kind != .total, !varied, !lift.unilateral,
           [.fixed, .paced, .together].contains(style.kind), reps.count <= 5 {
            let load = lift.equipment == .bodyweight ? "" : " at \(lift.weightText(first.weight))"
            return NextPlan(text: "Aim for \(reps.joined(separator: "/"))\(load) again.", verdict: verdict,
                            scheme: scheme, weight: first.weight, showDetail: true, repeatsRequest: true)
        }
        let visibleScheme = request?.repStyle?.kind == .total ? request?.repStyle?.goal.map { "\($0) total\(lift.unilateral ? " per side" : "")" } ?? scheme : scheme
        return NextPlan(text: text, verdict: verdict, scheme: visibleScheme, weight: first.weight,
                        showDetail: varied || Set(reps).count > 1 || review?.qualified == false || lift.repStyle != nil,
                        repeatsRequest: plan.choice == .repeatLast && plan.sets == last)
    }

    /// "80 lb each × 10", "80 lb each × 10, 10, 9", "from 135 lb × 8", "13 reps".
    static func numbersText(_ sets: [Progression.Numbers], lift: Lift) -> String {
        guard let first = sets.first else { return "" }
        let reps: (Progression.Numbers) -> String = { n in
            n.repsRight.map { "\(n.reps)/\($0)" } ?? "\(n.reps)"
        }
        let all = sets.map(reps)
        let repsText = Set(all).count == 1 ? all[0] : all.joined(separator: ", ")
        if lift.isTimedHold { return "\(repsText) sec" }
        if lift.equipment == .bodyweight { return "\(repsText) reps" }
        if sets.allSatisfy({ $0.weight == first.weight }) {
            return "\(lift.weightText(first.weight)) × \(repsText)"
        }
        return sets.map { "\(lift.weightText($0.weight)) × \(reps($0))" }.joined(separator: ", ")
    }
}
