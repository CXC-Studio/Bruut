import Foundation

/// Today's starting numbers for a lift, worked out from last time. The
/// logger fills its sets with these before the first one; nothing on screen
/// asks you to pick. Pure: everything it needs comes in as arguments, so it
/// reads no settings and can be tested on its own.
///
/// The rules, in order:
/// - A program's own sets (waves, ramps) are used exactly as planned.
/// - A lift never logged gets nothing here: it starts from the plan.
/// - Otherwise double progression. Every set hit its reps last time: one
///   step up for the kit (the next pair you own on dumbbells, or one more
///   rep when that pair is a big jump or you're at your heaviest; one more
///   rep on bodyweight; one rep at unchanged assistance). Any set short: last time again.
/// - Each set moves from its own last value, so ramps survive.
enum Progression {
    /// Choices in Targets. Practice requires a separate, verified history.
    enum Choice: String, CaseIterable, Identifiable, Hashable {
        case repeatLast = "Repeat"
        case progress = "Progress"
        case lighter = "Lighter"
        case practice = "Practice"
        case trial = "Trial"

        var id: String { rawValue }

        var title: String {
            switch self {
            case .repeatLast: "Repeat targets"
            case .progress: "Progress"
            case .lighter: "Lighter"
            case .practice: "Practice"
            case .trial: "Try once"
            }
        }

        /// One line under the choice in Targets.
        var detail: String {
            switch self {
            case .repeatLast: "Use the previous targets"
            case .progress: "One step up for your kit"
            case .lighter: "One step down for today"
            case .trial: "For today only. Your saved range and pace stay the same."
            case .practice: "One fewer rep on each repeated short set, just for today"
            }
        }

        /// The ids the Match, Beat and Adapt buttons had, so UI tests still find them.
        var identifier: String {
            switch self {
            case .repeatLast: "suggest-Match"
            case .progress: "suggest-Beat"
            case .lighter: "suggest-Adapt"
            case .practice: "suggest-Practice"
            case .trial: "suggest-Trial"
            }
        }
    }

    /// One set's weight and reps. `repsRight` only for one-side lifts.
    nonisolated struct Numbers: Hashable, Codable, Sendable {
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
        var barPounds: Int = 45
        var plates: [Double]? = nil
        // Settings falls back to all offered plates even without a saved list.
        // A directly supplied list describes only that modeled setup.
        var explicitPlates = true

        var hasPlateList: Bool {
            guard explicitPlates, let plates, !plates.isEmpty else { return false }
            return plates.allSatisfy {
                $0.isFinite && (0.25...1000).contains($0) && ($0 * 4).rounded() == $0 * 4
            }
        }
    }

    /// One row in Targets: a choice and the sets it gives.
    struct Option: Identifiable, Hashable {
        var choice: Choice
        var plan: Plan
        var id: String { choice.rawValue }
    }

    /// A saved lift can outlive the gym it was written for. A confirmed
    /// home machine is usable even when commercial equipment is off.
    static func supportsRoutine(_ lift: Lift) -> Bool {
        guard lift.equipment != .dumbbell || Loading.hasValidRack(Units.current) else { return false }
        let gym = UserDefaults.standard.integer(forKey: "gymKind")
        if gym == 0 { return true }
        guard gym == 1 || (gym == 2 && lift.equipment == .bodyweight) else { return false }
        if StationBook.requires(lift.kit) {
            return StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID) != nil
        }
        guard let exercise = ExerciseLibrary.named(lift.name), exercise.id == lift.exerciseID,
              exercise.equipment == lift.equipment else { return false }
        return KitFit.kit.allows(exercise)
    }

    /// The kit as Settings has it now.
    static func kit(for equipment: Equipment) -> Kit {
        let key = Loading.unit == .kg ? Loading.platesKgKey : Loading.platesKey
        let saved = UserDefaults.standard.string(forKey: key)?.components(separatedBy: ",") ?? []
        let explicit = !saved.isEmpty && saved.allSatisfy { token in
            guard let size = Double(token) else { return false }
            return Loading.platesOffered(Loading.unit).contains(size)
        }
        return Kit(equipment: equipment, step: Loading.step(equipment), rack: Loading.dumbbellRack, bells: Loading.kettlebells,
            unit: Loading.unit, kiloStep: Loading.stepValue(equipment),
            barPounds: Loading.barPounds, plates: Loading.plates, explicitPlates: explicit)
    }

    /// The sets to start from, why, and which choice they came from.
    struct Plan: Hashable {
        var sets: [Numbers]
        /// One short line, like "Up 5 lb: all sets hit last time". Nil for a program's sets.
        var reason: String?
        /// Nil for a program's sets.
        var choice: Choice?
    }

    /// A saved routine may meet different kit even before its first log.
    /// Keep a feasible first prescription unchanged and free of progress cues.
    static func startIfUnavailable(_ origin: [Numbers], kit: Kit) -> Plan? {
        let base = origin.map { usable($0, kit: kit) }
        if let hold = unavailable(base, kit: kit) { return hold }
        guard origin != base else { return nil }
        return Plan(sets: base, reason: "Adjusted for the weights available today", choice: .repeatLast)
    }

    private static func unavailable(_ base: [Numbers], kit: Kit) -> Plan? {
        // A heavier minimum is not a reason to increase. Leave the historical
        // value visible as a reference and direct the lifter to edit or skip.
        let unavailable = base.contains { row in
            switch kit.equipment {
            case .barbell: return kit.plates != nil && row.weight < kit.barPounds
            case .dumbbell: return !kit.rack.owns(row.weight)
            case .kettlebell: return !kit.bells.contains(row.weight)
            case .machine, .cable: return pin(row.weight, kit: kit) == nil
            default: return false
            }
        }
        if unavailable {
            return Plan(sets: base, reason: "Check your equipment. These targets may not fit. Edit the weight or skip this lift.",
                        choice: .repeatLast)
        }
        return nil
    }

    /// Today's sets for a lift.
    /// - Parameters:
    ///   - kit: the lift's equipment, with your rack and steps.
    ///   - targetReps: the reps every set aims for.
    ///   - count: how many sets today.
    ///   - last: last session's sets, in order. Empty for a lift never logged.
    ///   - readiness: kept for source compatibility. Health readings never decide training.
    ///   - planned: a program's own sets for the lift, used as they are.
    ///   - choice: a choice made in Targets, in place of the automatic one.
    /// - Returns: nil when there's nothing to work from (a lift never logged).
    static func plan(kit: Kit, targetReps: Int, count: Int, last: [Numbers],
                     readiness _: ReadinessBand?, planned: [Numbers]? = nil, choice: Choice? = nil,
                     qualified: Bool? = nil, holdReason: String? = nil) -> Plan? {
        if let planned, !planned.isEmpty {
            return Plan(sets: planned, reason: nil, choice: nil)
        }
        guard !last.isEmpty, count > 0 else { return nil }
        var base: [Numbers] = (0..<count).map { n in
            usable(last[min(n, last.count - 1)], kit: kit)
        }
        if let hold = unavailable(base, kit: kit) { return hold }
        // With a frozen prescription, last contains the requested targets.
        // Without one, a missing set cannot count as a successful set.
        let changedRack = base.enumerated().contains { i, n in
            n.weight != last[min(i, last.count - 1)].weight
        }
        let complete = last.count >= count && last.prefix(count).allSatisfy { hit($0, targetReps) }
        let allHit = !changedRack && (qualified ?? complete)
        // The user can still choose a lighter day or repeat a target.
        let pick: Choice = choice ?? (allHit ? .progress : .repeatLast)
        if qualified == nil, choice == nil, !complete {
            // Legacy callers know only the routine rep target. A missed rep
            // must not become the next target merely because it was logged.
            for i in base.indices {
                base[i].reps = max(base[i].reps, targetReps)
                if let right = base[i].repsRight { base[i].repsRight = max(right, targetReps) }
            }
        }
        let sets: [Numbers]
        switch pick {
        case .repeatLast: sets = base
        case .progress: sets = base.map { up($0, kit: kit) }
        case .lighter: sets = base.map { down($0, kit: kit) }
        case .practice, .trial: return nil // Only verified history can offer these.
        }
        let firstChange = sets.indices.first(where: { sets[$0] != base[$0] }) ?? 0
        let change = changeText(from: base[firstChange], to: sets[firstChange], kit: kit)
        let reason: String
        if changedRack {
            reason = "Adjusted for the weights available today"
        } else if pick == .progress && sets == base && kit.equipment == .assisted && base[0].weight > 0 {
            reason = "Keep the same assistance. Check the machine before changing it."
        } else if choice != nil {
            reason = "\(change): picked in Targets"
        } else if pick == .progress && sets == base {
            reason = "Keep these targets. The next step is too large or unavailable."
        } else if pick == .progress {
            reason = "\(change): \(progressWhy(from: base[firstChange], to: sets[firstChange], kit: kit))"
        } else {
            reason = holdReason ?? "Same as last time until every set hits \(targetReps)"
        }
        return Plan(sets: sets, reason: reason, choice: pick == .progress && sets == base ? .repeatLast : pick)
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

    static func hit(_ n: Numbers, _ target: Int) -> Bool {
        min(n.reps, n.repsRight ?? n.reps) >= target
    }

    static func usable(_ n: Numbers, kit: Kit) -> Numbers {
        var out = n
        switch kit.equipment {
        case .dumbbell:
            if kit.rack.heaviest > 0 { out.weight = kit.rack.atOrBelow(n.weight) ?? n.weight }
        case .kettlebell:
            if let bell = kit.bells.last(where: { $0 <= n.weight }) { out.weight = bell }
        case .barbell: out.weight = supportedBar(n.weight, kit: kit)
        case .machine, .cable: out.weight = pin(n.weight, kit: kit) ?? n.weight
        default: break
        }
        return out
    }

    /// Stacks currently model pin 1 as one full increment. No pin at zero.
    /// A new grid can invalidate a previously successful working weight.
    static func pinAtOrBelow(_ weight: Int, step: Double, unit: WeightUnit) -> Int? {
        guard step.isFinite, (0.5...1000).contains(step), (1...100_000).contains(weight) else { return nil }
        let count = (Units.value(weight, unit) / step).rounded(.down)
        guard count >= 1 else { return nil }
        let supported = Units.pounds(count * step, unit)
        return supported <= weight ? supported : nil
    }

    private static func pin(_ weight: Int, kit: Kit) -> Int? {
        pinAtOrBelow(weight, step: kit.unit == .kg ? kit.kiloStep : Double(kit.step), unit: kit.unit)
    }

    /// Compare after rounding. Requiring a positive baseline also avoids
    /// inventing a percentage increase from zero added weight.
    nonisolated static func withinCap(from: Int, to: Int) -> Bool {
        from > 0 && to >= 0 && to - from <= from / 10
    }

    /// Compare the actual requested marks in their loading unit. Integer
    /// pounds are a storage projection. For example 25 and 27.5 kg are
    /// stored as 55 and 61 lb, whose integer ratio exceeds ten percent.
    nonisolated static func withinCap(from: Int, to: Int, unit: WeightUnit) -> Bool {
        guard (1...100_000).contains(from), (0...100_000).contains(to) else { return false }
        if unit == .lb { return withinCap(from: from, to: to) }
        let before = Int(Units.value(from, .kg) * 2)
        let after = Int(Units.value(to, .kg) * 2)
        return withinCap(from: before, to: after)
    }

    /// A changed bar may shift the whole grid. Never round up to fit it.
    private static func supportedBar(_ weight: Int, kit: Kit) -> Int {
        guard let plates = kit.plates, weight >= kit.barPounds else { return weight }
        if loadable(weight, kit: kit, plates: plates) { return weight }
        let step = kit.unit == .kg ? max(0.5, kit.kiloStep) : Double(max(1, kit.step))
        let gap = Units.value(weight, kit.unit) - Units.value(kit.barPounds, kit.unit)
        var n = (gap / step).rounded(.down)
        while n > 0 {
            let candidate = Units.adding(n * step, to: kit.barPounds, kit.unit)
            if candidate <= weight && loadable(candidate, kit: kit, plates: plates) { return candidate }
            n -= 1
        }
        return kit.barPounds
    }

    /// One step harder: more weight, less help, or one more rep where the
    /// kit can't go up a sensible step.
    static func up(_ n: Numbers, kit: Kit) -> Numbers {
        // Uncalibrated assistance labels cannot bound the change in demand.
        // Hold the pin setting. The existing rep ceiling still applies.
        if kit.equipment == .assisted { return oneMoreRep(n) }
        #if BRUUT_TEST_SPARSE
        var next = candidate(n, kit: kit)
        #else
        let next = candidate(n, kit: kit)
        #endif
        guard kit.equipment != .assisted, kit.equipment != .bodyweight else { return next }
        guard next.weight > n.weight else { return next }
        // A gym without change plates may still have a buildable next load.
        // Check each grid point against the original request, never the last trial.
        while withinCap(from: n.weight, to: next.weight, unit: kit.unit) {
            guard kit.equipment == .barbell, let plates = kit.plates else { return next }
            guard n.weight >= kit.barPounds else { break }
            if loadable(next.weight, kit: kit, plates: plates) { return next }
            // A wider automatic step increased prolonged misses in paired
            // simulations. Keep that experiment out of ordinary builds.
            #if BRUUT_TEST_SPARSE
            let trial = candidate(next, kit: kit)
            guard trial.weight > next.weight else { break }
            next = trial
            #else
            break
            #endif
        }
        return oneMoreRep(n)
    }

    // Explain only the authorized grid point. A fallback rep from up()
    // says nothing about whether a larger jump would fit the cap.
    private static func stepHold(_ first: Numbers, kit: Kit) -> String {
        let target = candidate(first, kit: kit).weight
        let current = Units.text(first.weight, kit.unit)
        guard first.weight > 0 else { return "Keep the same added weight. Choose a starting weight before increasing." }
        guard target > first.weight else { return "No heavier weight is listed. Stay at \(current)." }
        guard target <= 100_000 else { return "Check the next weight. Stay at \(current)." }
        let mark = Units.text(target, kit.unit)
        if !withinCap(from: first.weight, to: target, unit: kit.unit) {
            return "The step to \(mark) exceeds 10%. Stay at \(current)."
        }
        if kit.equipment == .barbell {
            guard kit.hasPlateList, let plates = kit.plates else {
                return "Check your plates before increasing. Stay at \(current)."
            }
            if !loadable(target, kit: kit, plates: plates) {
                return "You earned \(mark). This plate list can’t make it. Stay at \(current)."
            }
        }
        return "Check the next weight. Stay at \(current)."
    }

    private static func loadable(_ weight: Int, kit: Kit, plates: [Double]) -> Bool {
        guard weight >= kit.barPounds else { return false }
        return Plates.perSide(Units.value(weight, kit.unit),
                              bar: Units.value(kit.barPounds, kit.unit),
                              plates: plates).left == 0
    }

    private static func candidate(_ n: Numbers, kit: Kit) -> Numbers {
        if kit.unit == .kg, let moved = kiloUp(n, kit: kit) { return moved }
        let s = max(1, kit.step)
        let snapped = (n.weight / s) * s
        switch kit.equipment {
        case .bodyweight:
            return oneMoreRep(n)
        case .dumbbell:
            // up() checks the displayed marks against the cap once. Using
            // the storage ratio here too would reject 25 to 27.5 kg.
            guard kit.rack.unit.rawValue == kit.unit.rawValue,
                  let next = kit.rack.next(after: n.weight) else { return oneMoreRep(n) }
            return Numbers(weight: next, reps: n.reps, repsRight: n.repsRight)
        case .kettlebell:
            guard let next = kit.bells.first(where: { $0 > n.weight }) else { return oneMoreRep(n) }
            return Numbers(weight: next, reps: n.reps, repsRight: n.repsRight)
        case .assisted:
            // Less help is harder. With none left, a rep.
            guard n.weight > 0 else { return oneMoreRep(n) }
            return Numbers(weight: max(0, snapped == n.weight ? n.weight - s : snapped), reps: n.reps, repsRight: n.repsRight)
        case .barbell, .cable, .machine, .weighted:
            let offset = kit.equipment == .barbell && kit.plates != nil ? kit.barPounds : 0
            let base = offset + ((n.weight - offset) / s) * s
            return Numbers(weight: base + s, reps: n.reps, repsRight: n.repsRight)
        }
    }

    /// One step easier when the user chooses it. About
    /// 5% off a barbell, one pair, bell or pin down, more help on assisted,
    /// two fewer reps on bodyweight.
    static func down(_ n: Numbers, kit: Kit) -> Numbers {
        var reduced = easier(n, kit: kit)
        if kit.equipment == .machine || kit.equipment == .cable {
            reduced.weight = pin(reduced.weight, kit: kit) ?? n.weight
        }
        if kit.equipment == .barbell {
            reduced.weight = max(reduced.weight, min(n.weight, kit.barPounds))
            // A "lighter" selection must be achievable on the same bar too.
            if let plates = kit.plates, reduced.weight >= kit.barPounds {
                let step = kit.unit == .kg ? max(0.5, kit.kiloStep) : Double(max(1, kit.step))
                while reduced.weight > kit.barPounds && !loadable(reduced.weight, kit: kit, plates: plates) {
                    let lower = Units.pounds(Units.value(reduced.weight, kit.unit) - step, kit.unit)
                    reduced.weight = max(kit.barPounds, lower)
                }
            }
        }
        return reduced
    }

    private static func easier(_ n: Numbers, kit: Kit) -> Numbers {
        if kit.unit == .kg, let moved = kiloDown(n, kit: kit) { return moved }
        let s = max(1, kit.step)
        let snapped = (n.weight / s) * s
        var out = n
        switch kit.equipment {
        case .bodyweight:
            out.reps = max(1, n.reps - 2)
            if let r = n.repsRight { out.repsRight = max(1, r - 2) }
        case .barbell:
            let offset = kit.plates == nil ? 0 : kit.barPounds
            let eased = offset + Int(((Double(n.weight) * 0.95 - Double(offset)) / Double(s)).rounded()) * s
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
        guard max(n.reps, n.repsRight ?? 0) < 20 else { return n }
        return Numbers(weight: n.weight, reps: n.reps + 1, repsRight: n.repsRight.map { $0 + 1 })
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
            return "the next bell is too heavy or unavailable"
        case .assisted:
            return "keep assistance unchanged until you check the machine"
        default:
            return "the next weight step is too large or unavailable"
        }
    }
}

/// A choice for one occurrence of one exercise. Absence means the existing
/// routine or program still owns the rule. A new edit gets a new revision,
/// so changing back cannot reactivate credit from before the edit.
nonisolated struct RepStyle: Codable, Hashable, Sendable {
    nonisolated enum Kind: String, CaseIterable, Codable, Hashable, Sendable {
        case together, fixed, flexible, total, maintain, paced

        var title: String {
            switch self {
            case .together: "Build reps together"
            case .fixed: "Keep reps and add weight"
            case .flexible: "Add reps as you can"
            case .total: "Reach a total"
            case .maintain: "Maintain"
            case .paced: "Choose my pace"
            }
        }
    }

    var kind: Kind
    var low: Int
    var high: Int
    var step: Int = 1
    var goal: Int? = nil
    var revision: UUID? = nil
    var paused: Bool? = nil
    var previousReps: Int? = nil
    // Only an explicit paced edit can introduce an unequal starting vector.
    var pace: RepPace? = nil
    var initialReps: [Int]? = nil

    var maintaining: Bool { kind == .maintain || (kind == .paced && pace == .maintain) }

    func accepts(_ reps: [Int]) -> Bool {
        guard isValid(count: reps.count), let first = reps.first else { return false }
        if kind == .paced { return reps.allSatisfy { (low...high).contains($0) } }
        return reps.allSatisfy { $0 == first } && (kind == .together ? rungs.contains(first) : first == low)
    }

    func startReps(count: Int) -> [Int] {
        guard isValid(count: count) else { return [] }
        return initialReps ?? Array(repeating: low, count: count)
    }

    /// Legacy block schemes can change set count. A paced vector has a fixed
    /// number of positions and must never grow by duplicating its first set.
    func programReps(prior: [Int]?, count: Int) -> [Int]? {
        guard isValid(count: count) else { return nil }
        guard let prior else { return startReps(count: count) }
        if kind == .paced { return prior.count == count && accepts(prior) ? prior : nil }
        let first = prior.first ?? low
        guard prior.allSatisfy({ $0 == first }) else { return nil }
        return Array(repeating: first, count: count)
    }

    /// Advance from the agreement, independent of any surplus. For unilateral
    /// work each position is one target shared by both sides.
    func afterHit(_ reps: [Int]) -> [Int]? {
        guard kind == .paced, let pace, accepts(reps) else { return nil }
        guard paused != true, pace != .maintain else { return reps }
        guard let smallest = reps.min(), smallest < high, let index = reps.firstIndex(of: smallest) else { return nil }
        if pace == .gradual {
            var next = reps
            next[index] += 1
            return next
        }
        return reps.map { min(high, $0 + (pace == .standard ? 1 : 2)) }
    }

    /// A pause changes what to offer, without erasing the last target.
    var scoring: Self {
        var value = self
        value.paused = nil
        return value
    }

    /// No private identifier or personal pause in a shared template.
    var shared: Self {
        var value = scoring
        value.revision = nil
        value.previousReps = nil
        return value
    }

    var selfDirected: Bool { paused == true || maintaining || kind == .flexible || kind == .total }

    func isValid(count: Int) -> Bool {
        let bounds = 1...100
        guard bounds.contains(count), bounds.contains(low), bounds.contains(high), bounds.contains(step) else { return false }
        if kind != .paced && (pace != nil || initialReps != nil) { return false }
        switch kind {
        case .paced:
            guard low < high, high <= 20, step == 1, goal == nil, pace != nil else { return false }
            guard let initialReps else { return true }
            return initialReps.count == count && initialReps.allSatisfy { (low...high).contains($0) }
        case .together: return low < high && goal == nil
        case .fixed, .maintain: return low == high && goal == nil && step == 1
        case .flexible: return low < high && goal == nil && step == 1
        case .total:
            guard low < high, step == 1, let goal else { return false }
            return (low * count...high * count).contains(goal)
        }
    }

    var rungs: [Int] {
        guard kind == .together, isValid(count: 1) else { return [] }
        return Array(stride(from: low, to: high, by: step)) + [high]
    }

    var summary: String {
        switch kind {
        case .paced: "\(pace?.title ?? kind.title) · \(low)–\(high)"
        case .together: "\(kind.title) · \(rungs.map(String.init).joined(separator: " → "))"
        case .flexible: "\(low)–\(high) each · flexible"
        case .total: "\(goal ?? 0) total · \(low)–\(high) each"
        case .fixed, .maintain: "\(kind.title) · \(low) each"
        }
    }

    /// Names the authorized action. A preview never records completion.
    func explain(count: Int, perSide: Bool, permitsLoad: Bool = true) -> String {
        let side = perSide ? " on each side" : ""
        let effect = permitsLoad ? "Then use one available weight step within 10% and return to \(low)."
            : "At the top, repeat. No automatic load change."
        switch kind {
        case .paced:
            if maintaining { return "Keep your current targets\(side). No automatic increases." }
            return "Meet each target\(side) before advancing. Reach \(high) on every set\(side). \(effect)"
        case .together:
            return "Meet the same reps on every set\(side). Move one rung at a time until every set reaches \(high). \(effect)"
        case .fixed:
            return "Meet \(low) reps on all \(count) sets\(side). \(effect)"
        case .maintain:
            return "Repeat \(low) reps on each set\(side). No automatic increases."
        case .flexible:
            return "Choose \(low)–\(high) reps per set\(side). \(low) is your minimum. Reach \(high) on every set for the top of the range. \(effect)"
        case .total:
            return "Reach \(goal ?? 0) total reps\(side). Get at least \(low) on every set. Up to \(high) count per set. \(effect)"
        }
    }
}

nonisolated enum RepPace: String, CaseIterable, Codable, Hashable, Sendable {
    case gradual, standard, accelerated, maintain
    var title: String { rawValue.capitalized }
    static let preferenceKey = "preferredRepPace"
}

extension Progression {
    /// Only matched, completed working rows, in target order. The caller
    /// verifies identity, role, exact entered marks and workout provenance.
    /// A wrong count, changed load or missing side cannot pass this layer.
    static func styled(_ style: RepStyle, kit: Kit, requested: [Numbers], actual: [Numbers],
                       eligible: Bool = true, hold: Bool = false) -> Plan? {
        guard style.isValid(count: requested.count), let first = requested.first,
              style.accepts(requested.map(\.reps)), (0...100_000).contains(first.weight),
              requested.allSatisfy({
                  $0.weight == first.weight && $0.repsRight == (first.repsRight == nil ? nil : $0.reps)
              }),
              kit.equipment == .bodyweight || ((1...1000).contains(kit.step) && (0.5...1000).contains(kit.kiloStep)) else { return nil }

        func repeatPlan(_ reason: String?) -> Plan {
            Plan(sets: requested, reason: reason, choice: .repeatLast)
        }
        func advance(weight: Int, reps: Int, reason: String) -> Plan {
            let row = Numbers(weight: weight, reps: reps, repsRight: first.repsRight == nil ? nil : reps)
            return Plan(sets: Array(repeating: row, count: requested.count), reason: reason, choice: .progress)
        }
        guard eligible else { return repeatPlan("Review this visit before moving up.") }
        guard !hold, style.paused != true, !style.maintaining else { return repeatPlan(nil) }
        guard actual.count == requested.count, zip(actual, requested).allSatisfy({ row, target in
            row.weight == first.weight && (row.repsRight == nil) == (first.repsRight == nil) &&
                (1...9999).contains(row.reps) && (1...9999).contains(row.repsRight ?? 1) && hit(row, target.reps)
        }) else { return repeatPlan(nil) }
        guard startIfUnavailable([first], kit: kit) == nil,
              kit.equipment != .dumbbell || kit.rack.unit.rawValue == kit.unit.rawValue,
              kit.equipment == .bodyweight ? first.weight == 0 :
                (first.weight > 0 || kit.equipment == .weighted || kit.equipment == .assisted) else {
            return repeatPlan("Check your equipment and weight before progressing.")
        }
        let atTop = actual.allSatisfy { hit($0, style.high) }
        let earned: String
        switch style.kind {
        case .maintain: return repeatPlan(nil)
        case .paced where !atTop:
            guard let next = style.afterHit(requested.map(\.reps)) else { return nil }
            let rows = next.map { Numbers(weight: first.weight, reps: $0, repsRight: first.repsRight == nil ? nil : $0) }
            let side = first.repsRight == nil ? "" : " on both sides"
            return Plan(sets: rows, reason: "Keep this weight. Aim for \(next.map(String.init).joined(separator: "/"))\(side).",
                        choice: .progress)
        case .paced:
            earned = "Every set reached \(style.high)."
        case .together where !atTop:
            guard let next = style.rungs.first(where: { $0 > first.reps }) else { return repeatPlan(nil) }
            let reachedEarly = actual.allSatisfy { hit($0, next) }
            let reason = reachedEarly
                ? "You already reached \(next). Confirm it on every set before going higher, or repeat \(first.reps)."
                : "Every set reached \(first.reps). Try \(next) on each at the same weight."
            return advance(weight: first.weight, reps: next, reason: reason)
        case .together, .flexible:
            guard atTop else { return repeatPlan("Choose \(style.low)–\(style.high) reps per set at this weight.") }
            earned = first.reps < style.high && style.kind == .together
                ? "Every set reached the top of \(style.high) early. One weight step only."
                : "Every set reached \(style.high)."
        case .fixed: earned = "Every set reached \(first.reps)."
        case .total:
            guard let goal = style.goal else { return nil }
            let left = actual.reduce(0) { $0 + min(style.high, $1.reps) }
            let right = actual.reduce(0) { $0 + min(style.high, $1.repsRight ?? $1.reps) }
            guard min(left, right) >= goal else { return repeatPlan(style.summary) }
            earned = "Reached the \(goal)-rep goal with at least \(style.low) on every set."
        }

        if kit.equipment == .assisted { return repeatPlan("Keep the same assistance. Check the machine before changing it.") }
        if kit.equipment == .bodyweight { return repeatPlan("Keep this rep limit or edit your plan.") }
        let next = up(first, kit: kit)
        guard next.weight > first.weight, withinCap(from: first.weight, to: next.weight, unit: kit.unit),
              startIfUnavailable([next], kit: kit) == nil else {
            if style.kind == .paced, kit.equipment == .dumbbell, let pair = kit.rack.next(after: first.weight) {
                let percent = 100 * (Units.value(pair, kit.unit) / Units.value(first.weight, kit.unit) - 1)
                if percent > 10 {
                    let jump = Units.trim((percent * 10).rounded() / 10)
                    let option = style.high == 15 ? " Review a higher rep limit in Reps and rest." : ""
                    return repeatPlan("\(earned) The next pair is \(jump)% heavier. Keep this weight.\(option)")
                }
            }
            return repeatPlan(stepHold(first, kit: kit))
        }
        if kit.equipment == .barbell && !kit.hasPlateList {
            return advance(weight: next.weight, reps: style.low,
                           reason: "\(earned) If your plates fit, try \(Units.text(next.weight, kit.unit)) for \(style.low) each.")
        }
        return advance(weight: next.weight, reps: style.low,
                       reason: "\(earned) Try \(Units.text(next.weight, kit.unit)) for \(style.low) each.")
    }

    /// An optional experiment must be a distinct, feasible alternative to
    /// today's verified routine target. Never amend the agreed rule here.
    static func paceTrial(style: RepStyle, kit: Kit, prior: [Numbers], actual: [Numbers],
                          requested: [Numbers]) -> Plan? {
        guard style.kind == .paced, !style.selfDirected, let first = prior.first,
              first.repsRight == nil, prior.allSatisfy({ $0 == first }),
              let regular = styled(style, kit: kit, requested: prior, actual: actual),
              regular.sets == requested, requested.first?.weight == first.weight,
              actual.count == prior.count, actual.allSatisfy({
                  $0.weight == first.weight && $0.repsRight == nil && (first.reps...9999).contains($0.reps)
              }) else { return nil }
        let trial: [Int]
        if style.high == 15, first.reps == 15, kit.equipment == .dumbbell,
           kit.rack.unit.rawValue == kit.unit.rawValue, kit.rack.owns(first.weight),
           kit.rack.next(after: first.weight).map({ !withinCap(from: first.weight, to: $0, unit: kit.unit) }) ?? true {
            var longer = style
            longer.high = 18
            guard let next = longer.afterHit(prior.map(\.reps)) else { return nil }
            trial = next
        } else {
            // Spread the same work evenly. Limit the trial to two additional
            // reps per set and never quietly skip to a new weight.
            guard regular.choice == .progress, first.reps + 2 <= style.high,
                  actual.reduce(0, { $0 + min(style.high, $1.reps) }) >= prior.count * (first.reps + 2),
                  actual.contains(where: { $0.reps < first.reps + 2 }) else { return nil }
            trial = Array(repeating: first.reps + 2, count: prior.count)
        }
        let sets = trial.map { Numbers(weight: first.weight, reps: $0) }
        guard sets != requested else { return nil }
        return Plan(sets: sets, reason: "Try \(trial.map(String.init).joined(separator: "/")) today only.", choice: .trial)
    }

    /// Post-eligibility adapter for both the routine preview and Start.
    /// Never score the editable prefill or guess the other side.
    static func routineStyle(_ style: RepStyle, lift: Lift, kit: Kit, baseline: LoggedSet?,
                             original: [Numbers], eligible: Bool, reason: String) -> Plan {
        guard style.isValid(count: lift.sets) else {
            return Plan(sets: original, reason: "Check the rep style in Edit before increasing.", choice: nil)
        }
        let prior = baseline?.prescription
        let start = style.startReps(count: lift.sets)
        let authored = style.kind == .paced && start.count == original.count
            ? zip(original, start).map { row, reps in
                Numbers(weight: row.weight, reps: reps, repsRight: lift.unilateral ? reps : nil)
            } : original
        let base = prior?.targets.map(\.numbers) ?? authored
        if let adjustment = startIfUnavailable(base, kit: kit) { return adjustment }
        guard eligible, let baseline, let prior, prior.repStyle?.scoring == style.scoring,
              prior.occurrence == lift.id, prior.exerciseID == lift.exerciseID, !prior.program, !prior.temporary else {
            let why = prior == nil ? "\(reason) \(style.summary)" : reason
            return Plan(sets: base, reason: why.isEmpty ? nil : why, choice: .repeatLast)
        }
        let rows = LiftHistory.sets(for: lift.name).filter {
            $0.date == baseline.date && $0.occurrence == lift.id && $0.dropOf == nil
        }
        let actual = prior.targets.compactMap { target -> Numbers? in
            let matches = rows.filter { $0.rowID == target.id && $0.matchedTarget == true }
            guard matches.count == 1, let row = matches.first else { return nil }
            return Numbers(weight: row.weight, reps: row.reps, repsRight: row.repsRight)
        }
        guard var result = styled(style, kit: kit, requested: base, actual: actual) else {
            return Plan(sets: original, reason: "Check the rep style in Edit before increasing.", choice: nil)
        }
        // Meeting the floor does not imply meeting a capped total.
        if style.kind == .total, style.paused != true, !lift.unilateral, RestPolicy.hints {
            let targets = base.map(\.reps)
            let gap = CoachFacts.Gap(actual.map(\.reps), targets: targets, style: style, high: style.high)
            if gap.additions > 0 { result.reason = gap.explanation(targets: targets) }
        }
        if let why = result.reason {
            result.reason = "\(baseline.date.formatted(date: .abbreviated, time: .omitted)) · \(why)"
        }
        return result
    }

    /// Repeat can defer an already earned offer. Progress can only restore
    /// that offer, never bypass a cap or manufacture a new one.
    static func styleOptions(kit: Kit, prior: [Numbers], requested: [Numbers], lift: Lift? = nil) -> [Option] {
        guard !requested.isEmpty, prior.count == requested.count,
              startIfUnavailable(requested, kit: kit) == nil else { return [] }
        var options = [Option(choice: .repeatLast, plan: Plan(sets: prior, reason: "Repeat these targets.", choice: .repeatLast))]
        if requested != prior {
            options.append(Option(choice: .progress, plan: Plan(sets: requested, reason: "Use the offered targets.", choice: .progress)))
        }
        if let lift, let style = lift.repStyle, style.kind == .paced, !style.selfDirected,
           !lift.unilateral, supportsRoutine(lift), let baseline = LiftHistory.routineBaseline(for: lift),
           baseline.qualified == true, let source = baseline.prescription, source.stopped != true,
           source.displayUnit == kit.unit.rawValue, source.targets.map(\.numbers) == prior,
           source.repStyle?.scoring == style.scoring,
           !TrainingLog.isLapsed, baseline.date <= .now,
           let gap = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: baseline.date),
                                                     to: Calendar.current.startOfDay(for: .now)).day,
           (0..<TrainingLog.returnDays).contains(gap),
           LiftHistory.reviewContext(for: lift, baseline: baseline, proposed: requested, now: .now) == nil {
            let rows = LiftHistory.sets(for: lift.name).filter {
                $0.date == baseline.date && $0.occurrence == lift.id && $0.dropOf == nil
            }
            let actual = source.targets.compactMap { target -> Numbers? in
                let matching = rows.filter { $0.rowID == target.id && $0.matchedTarget == true }
                guard matching.count == 1, let row = matching.first else { return nil }
                return Numbers(weight: row.weight, reps: row.reps, repsRight: row.repsRight)
            }
            if let plan = paceTrial(style: style, kit: kit, prior: prior, actual: actual, requested: requested) {
                options.append(Option(choice: .trial, plan: plan))
            }
        }
        let lighter = prior.map { down($0, kit: kit) }
        if lighter != prior, startIfUnavailable(lighter, kit: kit) == nil {
            options.append(Option(choice: .lighter, plan: Plan(sets: lighter, reason: "Lighter for today only.", choice: .lighter)))
        }
        return options
    }
}

extension Lift {
    /// The editor and logger share this validation. Drafting is pure apart
    /// from assigning a revision when the user explicitly accepts a change.
    func choosingStyle(_ proposed: RepStyle?, weight: Int, unit: WeightUnit, revision: UUID = UUID()) -> Lift? {
        guard unit == Units.current, (1...100).contains(sets) else { return nil }
        var result = saved
        guard var proposed else {
            if let previous = repStyle?.previousReps, (1...9999).contains(previous) { result.reps = previous }
            result.repStyle = nil
            return Lift(saved: result)
        }
        guard proposed.isValid(count: sets), (0...100_000).contains(weight),
              equipment != .dumbbell || Loading.hasValidRack(unit),
              Units.pounds(Units.value(weight, unit), unit) == weight,
              equipment == .bodyweight ? weight == 0 : weight > 0 || equipment == .weighted || equipment == .assisted,
              Progression.startIfUnavailable([.init(weight: weight, reps: proposed.low)],
                                            kit: Progression.kit(for: equipment)) == nil else { return nil }
        let changed = proposed.shared != repStyle?.shared || weight != today
        proposed.revision = changed ? revision : repStyle?.revision ?? revision
        proposed.previousReps = repStyle?.previousReps ?? reps
        result.repStyle = proposed
        result.reps = proposed.low
        result.today = weight
        return Lift(saved: result)
    }
}
