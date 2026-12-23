import Foundation

/// The card styles in the Stories share sheet, in the order they swipe.
enum StoryStyle: String, CaseIterable, Identifiable, Hashable {
    case summary, record, muscles, minimal, sticker

    var id: String { rawValue }

    var title: String {
        switch self {
        case .summary: "Summary"
        case .record: "Record"
        case .muscles: "Muscles"
        case .minimal: "Minimal"
        case .sticker: "Sticker"
        }
    }

    /// Every card but the sticker has a black background.
    var isOpaque: Bool { self != .sticker }
}

/// One workout as the Stories cards show it. Built only from what was
/// logged: the finished workout's summary and sets, or a saved workout from
/// the log. Nothing is filled in when it's missing, and nothing about the
/// body (weight, Health data) is in it.
struct StoryWorkout: Equatable {
    /// One lift that had a set ticked, in workout order.
    struct LiftLine: Equatable {
        let name: String
        /// "4 × 6 · 230 lb", "230 lb × 6, 6, 5", "3 × 12 reps".
        let detail: String
        let sets: Int
        let record: Bool
    }

    /// A set that beat the lift's best from before the workout.
    struct Record: Equatable {
        let lift: String
        /// "235 lb × 5"; nil when the log names the lift but kept no set.
        let set: String?
        /// "was 230 × 5"; nil when not known (a workout from the log).
        let was: String?
    }

    /// The equipment drawn in 3D, loaded with a real top set.
    enum Gear: Equatable {
        /// Plates on one side, heaviest first, the bar's weight, and which
        /// bar it was (build 28: an EZ curl is drawn on the EZ bar).
        case barbell(perSide: [Double], bar: Int, type: BarType = .standard)
        /// The weight of one dumbbell, and whether it's a pair.
        case dumbbells(weight: Int, pair: Bool)
    }

    /// The lift whose top set is drawn, with that set.
    struct Feature: Equatable {
        let gear: Gear
        let lift: String
        /// "230 lb × 6"
        let set: String
    }

    let name: String
    let date: Date
    /// Time trained; nil when the log didn't keep it.
    let duration: TimeInterval?
    let volume: Int
    let sets: Int
    let lifts: [LiftLine]
    /// Best first.
    let records: [Record]
    /// Weighted hard sets per muscle in this workout: 1 per set for a
    /// primary muscle, 0.5 for a secondary one, as the muscle map counts.
    let muscles: [Muscle: Double]
    let feature: Feature?
    /// Build 29: "Workout 59" on the card; nil for a workout from the log.
    var number: Int? = nil

    /// The record on the gold plate.
    var record: Record? { records.first }

    /// The cards this workout can fill: Record only with a real record,
    /// Muscles only when the library knows at least one lift.
    var styles: [StoryStyle] {
        StoryStyle.allCases.filter { s in
            switch s {
            case .record: return record != nil
            case .muscles: return !trainedMuscles.isEmpty
            default: return true
            }
        }
    }

    /// Muscles worked, most sets first; ties keep the map's order.
    var trainedMuscles: [(muscle: Muscle, sets: Double)] {
        let order = Muscle.allCases
        return order.compactMap { m -> (muscle: Muscle, sets: Double)? in
            let s = muscles[m] ?? 0
            return s >= 0.25 ? (muscle: m, sets: s) : nil
        }
        .enumerated()
        .sorted { a, b in
            if a.element.sets != b.element.sets { return a.element.sets > b.element.sets }
            return a.offset < b.offset
        }
        .map { $0.element }
    }

    /// "52 min", "1 h 5 min"; nil when unknown.
    var durationText: String? { duration.map { WorkoutText.duration($0) } }

    /// The minimal card's number: the volume, or the sets for a workout
    /// with no weight on the bar (all bodyweight).
    var headline: (value: String, unit: String) {
        if volume > 0 { return (Units.whole(volume).grouped, "\(Units.current.symbol) lifted") }
        return ("\(sets)", sets == 1 ? "set" : "sets")
    }

    /// The same workout, as "Workout `n`" on the card.
    func numbered(_ n: Int) -> StoryWorkout {
        var copy = self
        copy.number = n
        return copy
    }

    /// The name on the cards: "Workout" when none was given.
    var title: String { name.isEmpty ? "Workout" : name }
}

// MARK: - Building

extension StoryWorkout {
    /// A lift's candidate for the 3D art: its top set and how it's held.
    struct GearPick: Equatable {
        let lift: String
        let equipment: Equipment
        let pair: Bool
        let weight: Int
        let set: String
    }

    /// The workout just finished, from the same summary and report the
    /// Done screen shows and the sets ticked.
    static func finished(summary s: WorkoutSummary, report: CompletionReport, lifts: [Lift],
                         sets: [String: [SetEntry]], bar: Double = Loading.bar,
                         plates: [Double] = Loading.plates) -> StoryWorkout {
        let recordLifts = Set(report.records.map(\.lift))
        var lines: [LiftLine] = []
        var counts: [(lift: String, sets: Int)] = []
        var picks: [GearPick] = []
        var volume = 0
        for lift in lifts {
            let done = (sets[lift.id] ?? []).filter(\.done)
            guard !done.isEmpty else { continue }
            counts.append((lift: lift.name, sets: done.count))
            for e in done {
                volume += externalLoad(lift.equipment, pair: lift.isPair, weight: e.weight) * e.totalReps
            }
            let style = setStyle(lift.equipment, hands: lift.hands, unilateral: lift.unilateral)
            let logged = done.enumerated().map { (pair: (offset: Int, element: SetEntry)) -> LoggedSet in
                let e = pair.element
                return LoggedSet(lift: lift.name, date: s.finished, position: pair.offset, weight: e.weight, reps: e.reps,
                                 repsRight: lift.unilateral ? e.repsRight : nil, rpe: nil, record: e.isRecord)
            }
            let summary = LiftSummary(LiftSets(name: lift.name, sets: logged), style: style,
                                      record: recordLifts.contains(lift.name))
            lines.append(LiftLine(name: lift.name, detail: summary.compact, sets: done.count, record: summary.record))
            if let top = CompletionReport.topSet(done, lift: lift) {
                picks.append(GearPick(lift: lift.name, equipment: lift.equipment,
                                      pair: lift.isPair, weight: top.weight,
                                      set: CompletionReport.setText(top, lift: lift)))
            }
        }
        let records = report.records.map { Record(lift: $0.lift, set: $0.set, was: $0.was) }
        return StoryWorkout(name: s.name, date: s.finished, duration: s.duration, volume: volume, sets: s.sets,
                            lifts: lines, records: records, muscles: muscleSets(counts),
                            feature: feature(picks, prefer: records.first?.lift, bar: bar, plates: plates))
    }

    /// A workout from the log (Profile's calendar). The log keeps no "was"
    /// for its records, so the record card leaves it out.
    static func past(_ w: CalendarWorkout, bar: Double = Loading.bar,
                     plates: [Double] = Loading.plates) -> StoryWorkout {
        var lines: [LiftLine] = []
        var counts: [(lift: String, sets: Int)] = []
        var picks: [GearPick] = []
        var records: [Record] = []
        var volume = 0
        for group in w.liftSets {
            let style = SetStyle.of(group.name)
            let exercise = ExerciseLibrary.named(group.name)
            let pair = exercise.map { ($0.hands == 2) && !$0.unilateral } ?? false
            for one in group.sets {
                volume += externalLoad(exercise?.equipment, pair: pair, weight: one.weight) * (one.reps + (one.repsRight ?? 0))
            }
            let summary = LiftSummary(group, style: style, record: w.isRecord(group.name))
            let counted = group.sets.filter { $0.reps > 0 || ($0.repsRight ?? 0) > 0 }.count
            counts.append((lift: group.name, sets: counted))
            lines.append(LiftLine(name: group.name, detail: summary.compact, sets: group.sets.count, record: summary.record))
            if summary.record {
                let marked = group.sets.filter(\.record)
                let best = LiftSummary(LiftSets(name: group.name, sets: marked.isEmpty ? group.sets : marked), style: style).top
                records.append(Record(lift: group.name, set: best.map { summary.setText($0) }, was: nil))
            }
            if let e = exercise, let top = summary.top {
                picks.append(GearPick(lift: group.name, equipment: e.equipment, pair: pair,
                                      weight: top.weight, set: summary.setText(top)))
            }
        }
        // Older logs name record lifts with no sets saved.
        for name in w.records where !records.contains(where: { $0.lift.lowercased() == name.lowercased() }) {
            records.append(Record(lift: name, set: nil, was: nil))
        }
        return StoryWorkout(name: w.title, date: w.start, duration: w.duration, volume: volume, sets: w.sets,
                            lifts: lines, records: records, muscles: muscleSets(counts),
                            feature: feature(picks, prefer: records.first?.lift, bar: bar, plates: plates))
    }

    /// How a lift's weight reads, from its equipment: the same rules as
    /// `SetStyle.of`, for a lift the workout already knows.
    static func setStyle(_ e: Equipment, hands: Int, unilateral: Bool) -> SetStyle {
        switch e {
        case .bodyweight, .band: return .bodyweight
        case .weighted: return .weighted
        case .assisted: return .assisted
        case .dumbbell, .kettlebell: return (hands == 2) && !unilateral ? .pair : .load
        case .barbell, .cable, .machine: return .load
        }
    }

    /// Weight on one rep, counting only what was on the bar, the bells or
    /// the stack. Body weight never counts, so the volume on a card can't
    /// give yours away (the Done screen's volume counts it for pull-ups and
    /// dips; a card's leaves it out). Weighted lifts count the added weight.
    static func externalLoad(_ e: Equipment?, pair: Bool, weight: Int) -> Int {
        switch e {
        case .bodyweight?, .assisted?, .band?: return 0
        case .dumbbell?, .kettlebell?: return pair ? weight * 2 : weight
        default: return max(0, weight)
        }
    }

    /// Weighted hard sets per muscle, by the library's targets. A lift the
    /// library doesn't know adds nothing: it's never guessed.
    static func muscleSets(_ counts: [(lift: String, sets: Int)]) -> [Muscle: Double] {
        var out: [Muscle: Double] = [:]
        for c in counts where c.sets > 0 {
            guard let t = MuscleTargets.of(lift: c.lift) else { continue }
            let n = Double(c.sets)
            for m in t.primary { out[m, default: 0] += n }
            for m in t.secondary where !t.primary.contains(m) { out[m, default: 0] += n * 0.5 }
        }
        return out
    }

    /// The lift drawn in 3D: the best record's lift when it's on a barbell
    /// or dumbbells, else the heaviest barbell lift, else the heaviest
    /// dumbbells. A barbell is drawn only when the plates you have make its
    /// weight exactly, so the picture never shows a load you didn't lift. A
    /// lift on a bar of its own (an EZ curl, a trap bar deadlift) is drawn
    /// on that bar, loaded from its weight (build 28).
    static func feature(_ picks: [GearPick], prefer: String?, bar: Double, plates: [Double]) -> Feature? {
        let usable = picks.filter { p in
            p.weight > 0 && (p.equipment == .dumbbell || p.equipment == .barbell)
        }
        let preferred = usable.filter { $0.lift == prefer }
        let barbells = usable.filter { $0.equipment == .barbell }.sorted { $0.weight > $1.weight }
        let dumbbells = usable.filter { $0.equipment == .dumbbell }.sorted { $0.weight > $1.weight }
        for p in preferred + barbells + dumbbells {
            let used = Self.bar(for: p.lift, home: bar)
            if let g = gear(p, bar: used.weight, plates: plates, type: used.type) {
                return Feature(gear: g, lift: p.lift, set: p.set)
            }
        }
        return nil
    }

    /// The bar a lift was loaded on: its own when it has one, else `home`
    /// (the bar in Settings), in the unit you lift in.
    static func bar(for lift: String, home: Double) -> (weight: Double, type: BarType) {
        let unit = Loading.unit
        if LiftBars.usesHomeBar(lift) { return (home, LiftBar.home(home, unit).type ?? .standard) }
        let own = LiftBars.bar(id: ExerciseLibrary.named(lift)?.id ?? lift.lowercased(), unit)
        return (own.weight, own.type ?? .standard)
    }

    static func gear(_ p: GearPick, bar: Double, plates: [Double], type: BarType = .standard) -> Gear? {
        switch p.equipment {
        case .barbell:
            let total = Units.value(p.weight)
            guard (bar > 0), (total > bar) else { return nil }
            let load = Plates.perSide(total, bar: bar, plates: plates)
            guard load.left == 0, (1...PlateStack.maxPerSide).contains(load.list.count) else { return nil }
            return .barbell(perSide: load.list, bar: Int(bar), type: type)
        case .dumbbell:
            return .dumbbells(weight: p.weight, pair: p.pair)
        default:
            return nil
        }
    }
}

// MARK: - Text

extension StoryWorkout {
    /// The workout as plain text for a message: the name and day, the
    /// totals, each lift and the records. Nothing about the body.
    func text(showsWeights: Bool) -> String {
        var out = ["\(title) · \(Day.header(date))"]
        var totals: [String] = []
        if let durationText { totals.append(durationText) }
        if volume > 0 { totals.append("\(Units.whole(volume).grouped) \(Units.current.symbol) lifted") }
        totals.append(countLabel(sets, "set"))
        out.append(totals.joined(separator: " · "))
        if !lifts.isEmpty {
            out.append("")
            for l in lifts {
                let detail = showsWeights ? l.detail : countLabel(l.sets, "set")
                out.append("\(HomeLiftName.shown(l.name)): \(detail)\(l.record ? " · record" : "")")
            }
        }
        if !records.isEmpty {
            out.append("")
            out.append(records.count == 1 ? "New record" : "\(records.count) new records")
            for r in records {
                if showsWeights, let set = r.set {
                    out.append("\(HomeLiftName.shown(r.lift)) \(set)")
                } else {
                    out.append(r.lift)
                }
            }
        }
        return out.joined(separator: "\n")
    }
}

// MARK: - VoiceOver

extension StoryWorkout {
    /// What VoiceOver says for a card in the picker.
    func spoken(_ style: StoryStyle, showsWeights: Bool) -> String {
        let day = Day.header(date)
        switch style {
        case .summary, .sticker:
            var parts: [String] = []
            if let durationText { parts.append(durationText) }
            if volume > 0 { parts.append("\(Units.whole(volume).grouped) \(Units.current.spoken)") }
            parts.append(countLabel(sets, "set"))
            let liftsText = lifts.prefix(4).map { l in
                showsWeights ? "\(HomeLiftName.shown(l.name)), \(l.detail)" : "\(HomeLiftName.shown(l.name)), \(countLabel(l.sets, "set"))"
            }.joined(separator: ". ")
            let lead = style == .sticker ? "Sticker, transparent background" : "Summary card"
            return "\(lead): \(title), \(day). \(parts.joined(separator: ", ")). \(liftsText)"
        case .record:
            guard let r = record else { return "Record card" }
            var out = "Record card, gold plate: \(HomeLiftName.shown(r.lift))"
            if showsWeights, let set = r.set { out += ", \(set)" }
            if showsWeights, let was = r.was { out += ", \(was)" }
            return out + ". \(title), \(day)."
        case .muscles:
            let top = trainedMuscles.prefix(3).map { "\($0.muscle.name) \(MuscleShade.setsText($0.sets)) sets" }
            return "Muscles card: \(title), \(day). " + top.joined(separator: ", ") + "."
        case .minimal:
            let h = headline
            let unit = volume > 0 ? "\(Units.current.spoken) lifted" : h.unit
            return "Minimal card: \(h.value) \(unit). \(title), \(day)."
        }
    }
}
