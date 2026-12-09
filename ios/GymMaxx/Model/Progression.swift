import Foundation

/// Today's starting numbers for a lift, worked out from last time. The
/// logger fills its sets with these before the first one; nothing on screen
/// asks you to pick. Pure: everything it needs comes in as arguments, so it
/// reads no settings and can be tested on its own.
///
/// The rules, in order:
/// - A program's own sets (waves, ramps) are used exactly as planned.
/// - A lift never logged gets nothing here: it starts from the plan.
/// - Readiness Hold: last time again. Back off: one step lighter.
/// - Otherwise double progression. Every set hit its reps last time: one
///   step up for the kit (the next pair you own on dumbbells, or one more
///   rep when that pair is a big jump or you're at your heaviest; one more
///   rep on bodyweight; less help on assisted). Any set short: last time again.
/// - Each set moves from its own last value, so ramps survive.
enum Progression {
    /// The three ways to set a lift's targets, from the lift's ••• menu.
    enum Choice: String, CaseIterable, Identifiable, Hashable {
        case repeatLast = "Repeat"
        case progress = "Progress"
        case lighter = "Lighter"

        var id: String { rawValue }

        var title: String {
            switch self {
            case .repeatLast: "Repeat last time"
            case .progress: "Progress"
            case .lighter: "Lighter"
            }
        }

        /// One line under the choice in Targets.
        var detail: String {
            switch self {
            case .repeatLast: "Last time's weights and reps"
            case .progress: "One step up for your kit"
            case .lighter: "One step down, for a rough day"
            }
        }

        /// The ids the Match, Beat and Adapt buttons had, so UI tests still find them.
        var identifier: String {
            switch self {
            case .repeatLast: "suggest-Match"
            case .progress: "suggest-Beat"
            case .lighter: "suggest-Adapt"
            }
        }
    }

    /// One set's weight and reps. `repsRight` only for one-side lifts.
    struct Numbers: Hashable {
        var weight: Int
        var reps: Int
        var repsRight: Int? = nil
    }

    /// What the kit can do: its kind, the step of a bar, stack or belt, the
    /// dumbbells you own and the bells that exist.
    struct Kit {
        var equipment: Equipment
        /// One step on a bar, a stack, a belt or an assist: 5, 10.
        var step: Int
        var rack: DumbbellRack
        /// Bell sizes that exist, lightest first.
        var bells: [Int]
        /// The unit the kit is loaded in. In kilograms a bar, stack, belt or
        /// assist moves by `kiloStep` on the kilogram grid, never by a
        /// pound step shown as kilograms.
        var unit: WeightUnit = .lb
        /// One step in kilograms: 2.5 on a bar, a pin on a stack.
        var kiloStep: Double = KiloKit.barStep
    }

    /// One row in Targets: a choice and the sets it gives.
    struct Option: Identifiable, Hashable {
        var choice: Choice
        var plan: Plan
        var id: String { choice.rawValue }
    }

    /// The kit as Settings has it now. The only part of this file that reads settings.
    static func kit(for equipment: Equipment) -> Kit {
        Kit(equipment: equipment, step: Loading.step(equipment), rack: Loading.dumbbellRack, bells: Loading.kettlebells,
            unit: Loading.unit, kiloStep: Loading.stepValue(equipment))
    }

    /// The sets to start from, why, and which choice they came from.
    struct Plan: Hashable {
        var sets: [Numbers]
        /// One short line, like "Up 5 lb: all sets hit last time". Nil for a program's sets.
        var reason: String?
        /// Nil for a program's sets.
        var choice: Choice?
    }

    /// Today's sets for a lift.
    /// - Parameters:
    ///   - kit: the lift's equipment, with your rack and steps.
    ///   - targetReps: the reps every set aims for.
    ///   - count: how many sets today.
    ///   - last: last session's sets, in order. Empty for a lift never logged.
    ///   - readiness: today's band, or nil with no readiness.
    ///   - planned: a program's own sets for the lift, used as they are.
    ///   - choice: a choice made in Targets, in place of the automatic one.
    /// - Returns: nil when there's nothing to work from (a lift never logged).
    static func plan(kit: Kit, targetReps: Int, count: Int, last: [Numbers],
                     readiness: ReadinessBand?, planned: [Numbers]? = nil, choice: Choice? = nil) -> Plan? {
        if let planned, !planned.isEmpty {
            return Plan(sets: planned, reason: nil, choice: nil)
        }
        guard !last.isEmpty, count > 0 else { return nil }
        let base: [Numbers] = (0..<count).map { n in
            usable(last[min(n, last.count - 1)], kit: kit)
        }
        let allHit = last.allSatisfy { hit($0, targetReps) }
        let pick: Choice
        if let choice {
            pick = choice
        } else {
            switch readiness {
            case .hold?: pick = .repeatLast
            case .backOff?: pick = .lighter
            default: pick = allHit ? .progress : .repeatLast
            }
        }
        let sets: [Numbers]
        switch pick {
        case .repeatLast: sets = base
        case .progress: sets = base.map { up($0, kit: kit) }
        case .lighter: sets = base.map { down($0, kit: kit) }
        }
        let change = changeText(from: base[0], to: sets[0], kit: kit)
        let reason: String
        if choice != nil {
            reason = "\(change): picked in Targets"
        } else if readiness == .hold {
            reason = "Same as last time: readiness is Hold"
        } else if readiness == .backOff {
            reason = "\(change): readiness says back off"
        } else if pick == .progress {
            reason = "\(change): \(progressWhy(from: base[0], to: sets[0], kit: kit))"
        } else {
            reason = "Same as last time until every set hits \(targetReps)"
        }
        return Plan(sets: sets, reason: reason, choice: pick)
    }

    /// A short line for a plan's sets: "230 × 6", "230 × 6, 6, 5" or "From 230 × 6".
    static func summary(_ sets: [Numbers], hasWeight: Bool) -> String {
        guard let first = sets.first else { return "" }
        let reps: (Numbers) -> String = { n in
            n.repsRight.map { "\(n.reps)/\($0)" } ?? "\(n.reps)"
        }
        guard hasWeight else {
            let all = sets.map(reps)
            return Set(all).count == 1 ? "\(all[0]) reps" : all.joined(separator: ", ") + " reps"
        }
        let w = Units.number(first.weight)
        if sets.allSatisfy({ $0.weight == first.weight }) {
            let all = sets.map(reps)
            if Set(all).count == 1 { return "\(w) × \(all[0])" }
            return "\(w) × " + all.joined(separator: ", ")
        }
        return "From \(w) × \(reps(first))"
    }

    // MARK: Steps

    /// Whether a set reached the reps it aimed for. A one-side set counts its weaker side.
    static func hit(_ n: Numbers, _ target: Int) -> Bool {
        min(n.reps, n.repsRight ?? n.reps) >= target
    }

    /// Last time's set as the kit can make it today: a pair you own (never
    /// over your heaviest), a bell that exists.
    static func usable(_ n: Numbers, kit: Kit) -> Numbers {
        var out = n
        switch kit.equipment {
        case .dumbbell:
            if kit.rack.heaviest > 0 { out.weight = kit.rack.nearest(n.weight) }
        case .kettlebell:
            if let bell = kit.bells.min(by: { abs($0 - n.weight) < abs($1 - n.weight) }) { out.weight = bell }
        default:
            break
        }
        return out
    }

    /// One step harder: more weight, less help, or one more rep where the
    /// kit can't go up a sensible step.
    static func up(_ n: Numbers, kit: Kit) -> Numbers {
        if kit.unit == .kg, let moved = kiloUp(n, kit: kit) { return moved }
        let s = max(1, kit.step)
        let snapped = (n.weight / s) * s
        switch kit.equipment {
        case .bodyweight:
            return oneMoreRep(n)
        case .dumbbell:
            guard !kit.rack.prefersReps(from: n.weight), let next = kit.rack.next(after: n.weight) else { return oneMoreRep(n) }
            return Numbers(weight: next, reps: n.reps, repsRight: n.repsRight)
        case .kettlebell:
            guard let next = kit.bells.first(where: { $0 > n.weight }) else { return oneMoreRep(n) }
            return Numbers(weight: next, reps: n.reps, repsRight: n.repsRight)
        case .assisted:
            // Less help is harder. With none left, a rep.
            guard n.weight > 0 else { return oneMoreRep(n) }
            return Numbers(weight: max(0, snapped == n.weight ? n.weight - s : snapped), reps: n.reps, repsRight: n.repsRight)
        case .barbell, .cable, .machine, .weighted:
            return Numbers(weight: snapped + s, reps: n.reps, repsRight: n.repsRight)
        }
    }

    /// One step easier, the way readiness Back off has always eased: about
    /// 5% off a barbell, one pair, bell or pin down, more help on assisted,
    /// two fewer reps on bodyweight.
    static func down(_ n: Numbers, kit: Kit) -> Numbers {
        if kit.unit == .kg, let moved = kiloDown(n, kit: kit) { return moved }
        let s = max(1, kit.step)
        let snapped = (n.weight / s) * s
        var out = n
        switch kit.equipment {
        case .bodyweight:
            out.reps = max(1, n.reps - 2)
            if let r = n.repsRight { out.repsRight = max(1, r - 2) }
        case .barbell:
            let eased = Int((Double(n.weight) * 0.95 / 5).rounded()) * 5
            out.weight = eased < n.weight ? eased : max(0, n.weight - s)
        case .dumbbell:
            out.weight = kit.rack.previous(before: n.weight) ?? n.weight
        case .kettlebell:
            out.weight = kit.bells.last(where: { $0 < n.weight }) ?? n.weight
        case .assisted:
            out.weight = snapped + s
        case .cable, .machine, .weighted:
            out.weight = max(0, snapped == n.weight ? n.weight - s : snapped)
        }
        return out
    }

    /// A step up in kilograms for kit that loads in steps (bar, stack,
    /// belt, assist): on the kilogram grid, 2.5 kg where pounds go up 5.
    /// Nil for the kit that walks a list (pairs, bells) or has no weight.
    private static func kiloUp(_ n: Numbers, kit: Kit) -> Numbers? {
        let s = max(0.5, kit.kiloStep)
        let v = Units.value(n.weight, .kg)
        let snapped = (v / s + 0.000_1).rounded(.down) * s
        switch kit.equipment {
        case .assisted:
            guard n.weight > 0 else { return oneMoreRep(n) }
            let less = abs(snapped - v) < 0.001 ? v - s : snapped
            return Numbers(weight: Units.pounds(max(0, less), .kg), reps: n.reps, repsRight: n.repsRight)
        case .barbell, .cable, .machine, .weighted:
            return Numbers(weight: Units.pounds(snapped + s, .kg), reps: n.reps, repsRight: n.repsRight)
        default:
            return nil
        }
    }

    /// A step down in kilograms, as `down` eases in pounds: about 5% off a
    /// bar on the 2.5 kg grid, one step off a stack or belt, more help.
    private static func kiloDown(_ n: Numbers, kit: Kit) -> Numbers? {
        let s = max(0.5, kit.kiloStep)
        let v = Units.value(n.weight, .kg)
        let snapped = (v / s + 0.000_1).rounded(.down) * s
        var out = n
        switch kit.equipment {
        case .barbell:
            let eased = (v * 0.95 / s).rounded() * s
            out.weight = Units.pounds(eased < v - 0.001 ? eased : max(0, v - s), .kg)
        case .assisted:
            out.weight = Units.pounds(snapped + s, .kg)
        case .cable, .machine, .weighted:
            out.weight = Units.pounds(max(0, abs(snapped - v) < 0.001 ? v - s : snapped), .kg)
        default:
            return nil
        }
        return out
    }

    private static func oneMoreRep(_ n: Numbers) -> Numbers {
        Numbers(weight: n.weight, reps: n.reps + 1, repsRight: n.repsRight.map { $0 + 1 })
    }

    // MARK: Words

    /// "Up 5 lb", "5 lb less assist", "One more rep", "Same as last time".
    static func changeText(from a: Numbers, to b: Numbers, kit: Kit) -> String {
        if kit.equipment.hasWeight, a.weight != b.weight {
            let d = "\(Units.gap(b.weight, a.weight, kit.unit)) \(kit.unit.symbol)"
            if kit.equipment == .assisted { return b.weight < a.weight ? "\(d) less assist" : "\(d) more assist" }
            return b.weight > a.weight ? "Up \(d)" : "Down \(d)"
        }
        if a.reps != b.reps {
            let d = abs(b.reps - a.reps)
            if b.reps > a.reps { return d == 1 ? "One more rep" : "\(d) more reps" }
            return d == 1 ? "One fewer rep" : "\(d) fewer reps"
        }
        return "Same as last time"
    }

    /// Why progress added a rep in place of weight, or that every set hit.
    private static func progressWhy(from a: Numbers, to b: Numbers, kit: Kit) -> String {
        guard a.weight == b.weight, kit.equipment.hasWeight else { return "all sets hit last time" }
        switch kit.equipment {
        case .dumbbell:
            return kit.rack.next(after: a.weight) == nil ? "that's your heaviest pair" : "the next pair is a big jump"
        case .kettlebell:
            return "that's the heaviest bell"
        default:
            return "all sets hit last time"
        }
    }
}
