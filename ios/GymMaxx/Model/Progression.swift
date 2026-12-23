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
            case .progress: "One step up for your equipment"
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
    /// Build 22: a band lift has no routine progression yet (its level comes
    /// from a program); in a routine it repeats its targets.
    static func supportsRoutine(_ lift: Lift) -> Bool {
        guard lift.equipment != .band else { return false }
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

    /// Build 28: the kit for one lift. On a barbell it's the bar the lift
    /// is loaded on (`LiftBars`, build 26): an EZ curl or a trap bar
    /// deadlift starts from, steps on and rounds to its own bar.
    static func kit(for lift: Lift) -> Kit {
        kit(for: lift.equipment, liftID: LiftBars.liftID(lift))
    }

    /// The kit for a library lift's id.
    static func kit(for equipment: Equipment, liftID: String) -> Kit {
        var k = kit(for: equipment)
        if equipment == .barbell { k.barPounds = LiftBars.barPounds(id: liftID) }
        return k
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

    /// The 10% cap with one exception (approved 14 Dec 2026): the first
    /// equipment step is always allowed. `firstStep` is the next weight
    /// the kit makes above `from` (see `firstStep(from:kit:)`), nil when
    /// there is no single step to allow. Anything past it keeps the cap.
    /// So 45 to 50 on the empty bar, 25 to 30 dumbbells and 20 to 22.5 kg
    /// pass; a 10 lb jump from the empty bar or a skipped pair does not.
    nonisolated static func withinCap(from: Int, to: Int, unit: WeightUnit, firstStep: Int?) -> Bool {
        if withinCap(from: from, to: to, unit: unit) { return true }
        guard let firstStep, (1...100_000).contains(from), (1...100_000).contains(firstStep),
              firstStep > from, to > from else { return false }
        return to <= firstStep
    }

    /// True when the next pair is the rack's usual gap (5 lb, 2.5 kg, the
    /// rack's own spacing). A missing size makes a larger gap: that is not
    /// one equipment step, and the cap still holds it.
    nonisolated static func usualPairStep(from: Int, to: Int, rack: DumbbellRack) -> Bool {
        guard to > from else { return false }
        return rack.tenths(forPounds: to) - rack.tenths(forPounds: from) <= rack.commonStepTenths
    }

    /// The smallest increase the kit makes from `weight`: one bar, belt or
    /// stack step, the next bell, or the next pair when it is the usual
    /// gap. Nil for assistance, body weight, the top of the rack or a gap.
    static func firstStep(from weight: Int, kit: Kit) -> Int? {
        guard kit.equipment != .assisted, kit.equipment != .bodyweight, kit.equipment != .band,
              (1...100_000).contains(weight) else { return nil }
        let next = candidate(Numbers(weight: weight, reps: 1), kit: kit).weight
        guard next > weight else { return nil }
        if kit.equipment == .dumbbell, !usualPairStep(from: weight, to: next, rack: kit.rack) { return nil }
        return next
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
        guard kit.equipment != .assisted, kit.equipment != .bodyweight, kit.equipment != .band else { return next }
        guard next.weight > n.weight else { return next }
        // A gym without change plates may still have a buildable next load.
        // Check each grid point against the original request, never the last trial.
        // The first equipment step passes the cap; a wider trial must not.
        let first = firstStep(from: n.weight, kit: kit)
        while withinCap(from: n.weight, to: next.weight, unit: kit.unit, firstStep: first) {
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
        if !withinCap(from: first.weight, to: target, unit: kit.unit, firstStep: firstStep(from: first.weight, kit: kit)) {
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
        case .bodyweight, .band:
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
        case .bodyweight, .band:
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
    // Build 19's one setup (`ProgressionSetup`). Absent in every style saved
    // before it, which therefore decodes and scores exactly as it did.
    /// Reps added to every set after a session that met every target.
    var addReps: Int? = nil
    /// Weight added at the top of the range, in `addWeightUnit`. Nil: the
    /// next step the equipment makes.
    var addWeight: Double? = nil
    var addWeightUnit: WeightUnit? = nil

    var maintaining: Bool { kind == .maintain || (kind == .paced && pace == .maintain) }

    /// Written by the build 19 setup sheet: a range (or one target), reps
    /// to add and weight to add.
    var isSetup: Bool { addReps != nil }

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
        let added = addReps ?? (pace == .standard ? 1 : 2)
        return reps.map { min(high, $0 + added) }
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
        if let addReps {
            // The setup is a standard pace with its own increment, or one target.
            guard (1...20).contains(addReps), kind == .fixed || (kind == .paced && pace == .standard && initialReps == nil)
            else { return false }
        }
        if addWeight != nil || addWeightUnit != nil {
            guard addReps != nil, let addWeight, addWeightUnit != nil, addWeight.isFinite,
                  addWeight > 0, addWeight <= 1000 else { return false }
        }
        switch kind {
        case .paced:
            // A setup range may run past 20 (calf raises); older paces stay within 20.
            guard low < high, high <= (addReps == nil ? 20 : 100), step == 1, goal == nil, pace != nil else { return false }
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
        if isSetup { return ProgressionSetup(self).summary }
        return switch kind {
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
        if isSetup {
            return ProgressionSetup(self).explain(perSide: perSide, permitsLoad: permitsLoad)
        }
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

/// Build 19's one progression setup for a personal routine, replacing the
/// six styles in Reps and rest. After each finished workout:
/// - every set met its target: next time each target goes up by `addReps`,
///   never past `high`;
/// - every set reached `high`: weight goes up by `addWeight` (the next
///   equipment step when nil) and every target returns to `low`;
/// - any set short: the same targets again.
/// `low == high` is one fixed target that only ever adds weight.
///
/// It is stored on the lift as a `RepStyle` (`.paced` at the standard pace,
/// or `.fixed`) with `addReps` set, so the scoring, safeguards and history
/// the older styles use apply unchanged.
nonisolated struct ProgressionSetup: Codable, Hashable, Sendable {
    var low: Int
    var high: Int
    var addReps: Int = 1
    /// In `unit`. Nil: the next step the equipment makes.
    var addWeight: Double? = nil
    var unit: WeightUnit? = nil

    /// Where a new setup starts in the sheet.
    static let starter = ProgressionSetup(low: 8, high: 12)
    /// The routine default for new routines (Settings key).
    static let appDefaultKey = "routineProgressionDefault"

    init(low: Int, high: Int, addReps: Int = 1, addWeight: Double? = nil, unit: WeightUnit? = nil) {
        self.low = low
        self.high = high
        self.addReps = addReps
        self.addWeight = addWeight
        self.unit = addWeight == nil ? nil : unit
    }

    /// The setup a stored style holds. Only meaningful when `isSetup`; use
    /// `migrated` for the six older styles.
    init(_ style: RepStyle) {
        self.init(low: style.low, high: style.kind == .fixed ? style.low : style.high,
                  addReps: style.addReps ?? 1, addWeight: style.addWeight, unit: style.addWeightUnit)
    }

    var isFixed: Bool { low == high }

    var isValid: Bool {
        (1...100).contains(low) && (low...100).contains(high) && (1...20).contains(addReps) &&
            (addWeight.map { $0.isFinite && $0 > 0 && $0 <= 1000 && unit != nil } ?? true)
    }

    var style: RepStyle {
        if isFixed {
            return RepStyle(kind: .fixed, low: low, high: low, addReps: addReps, addWeight: addWeight,
                            addWeightUnit: addWeight == nil ? nil : unit)
        }
        return RepStyle(kind: .paced, low: low, high: high, pace: .standard, addReps: addReps,
                        addWeight: addWeight, addWeightUnit: addWeight == nil ? nil : unit)
    }

    /// "10–12 reps · +1 rep · +5 lb", "5 reps · +2.5 kg", "8–12 reps · +2 reps · next step".
    var summary: String {
        let reps = isFixed ? "\(low) reps" : "\(low)–\(high) reps · +\(addReps) \(addReps == 1 ? "rep" : "reps")"
        return "\(reps) · \(weightWords)"
    }

    /// "+5 lb" or "next step".
    var weightWords: String {
        guard let addWeight, let unit else { return "next step" }
        return "+\(Units.trim(addWeight)) \(unit.symbol)"
    }

    func explain(perSide: Bool, permitsLoad: Bool) -> String {
        let side = perSide ? " on each side" : ""
        let load = !permitsLoad ? "At the top, repeat. No automatic load change."
            : addWeight == nil ? "Then add one equipment step and go back to \(low)."
            : "Then add \(weightWords.dropFirst()) (snapped to what your equipment loads) and go back to \(low)."
        if isFixed {
            return "Hit \(low) on every set\(side). \(load) Miss a set: same targets next time."
        }
        let lowered = load.prefix(1).lowercased() + String(load.dropFirst())
        let added = "\(addReps) \(addReps == 1 ? "rep" : "reps")"
        return "Hit every target\(side): next time add \(added) a set, up to \(high). " +
            "Reach \(high) on every set: \(lowered) Miss a set: same targets next time."
    }

    /// How an older style maps onto the setup. `exact` means the next
    /// session's targets are the same under either rule. The stored style is
    /// never rewritten: it keeps running until the lifter saves a setup.
    static func migrated(_ style: RepStyle) -> (setup: ProgressionSetup, exact: Bool, paused: Bool) {
        if style.isSetup { return (ProgressionSetup(style), true, style.paused == true) }
        let paused = style.paused == true
        switch style.kind {
        case .paced:
            switch style.pace {
            case .standard?, .accelerated?:
                let add = style.pace == .standard ? 1 : 2
                return (ProgressionSetup(low: style.low, high: style.high, addReps: add), style.initialReps == nil, paused)
            case .maintain?:
                return (ProgressionSetup(low: style.low, high: style.high), false, true)
            case .gradual?, nil:
                return (ProgressionSetup(low: style.low, high: style.high), false, paused)
            }
        case .together:
            return (ProgressionSetup(low: style.low, high: style.high, addReps: min(20, max(1, style.step))),
                    style.step <= 20, paused)
        case .fixed:
            return (ProgressionSetup(low: style.low, high: style.low), true, paused)
        case .maintain:
            return (ProgressionSetup(low: style.low, high: style.low), false, true)
        case .flexible, .total:
            return (ProgressionSetup(low: style.low, high: style.high), false, paused)
        }
    }

    /// The default for new routines, if the lifter chose one.
    static var appDefault: ProgressionSetup? {
        get {
            guard let data = UserDefaults.standard.data(forKey: appDefaultKey),
                  let value = try? JSONDecoder().decode(ProgressionSetup.self, from: data), value.isValid else { return nil }
            return value
        }
        set {
            guard let newValue, newValue.isValid, let data = try? JSONEncoder().encode(newValue) else {
                UserDefaults.standard.removeObject(forKey: appDefaultKey)
                return
            }
            UserDefaults.standard.set(data, forKey: appDefaultKey)
        }
    }

    /// Choices for "Add weight" in the lifter's unit. Whole pounds only:
    /// stored weights are whole pounds. Kilograms on the half-kilo grid.
    static func weightChoices(_ unit: WeightUnit) -> [Double] {
        unit == .kg ? [1, 2, 2.5, 5, 10] : [5, 10, 15, 20]
    }
}

/// Build 20: a suggested setup for one exercise in a personal routine,
/// from the kind of lift, the reps the routine already has and how big the
/// equipment's next weight step is. It is only ever offered: the lifter
/// accepts it, changes it or leaves it. Nothing here writes a rule.
///
/// - Written at 6 reps or fewer (5 × 5, 3 × 5): one target, weight added
///   each time every set hits.
/// - A compound lift at 8 to 12: build 8 to 12, then add weight.
/// - An accessory: 12 to 15 (or the band its own reps sit in).
/// - Body weight and assisted lifts: reps first, to a top of range.
/// - A next step more than 12.5% heavier (light dumbbells, kettlebells, a
///   coarse stack): never one fixed target, and the range is widened so
///   the top of it predicts the fewest reps at the next weight.
enum SetupSuggestion {
    enum Kind: String, CaseIterable {
        case heavyBarbell, compound, accessory, bodyweight, assisted
    }

    struct Result: Hashable {
        let setup: ProgressionSetup
        let reason: String
        let kind: Kind
    }

    /// The kind of lift, from the library's movement pattern and the
    /// equipment. A lift the library does not know goes by its equipment.
    static func kind(pattern: Exercise.Pattern?, equipment: Equipment) -> Kind {
        if equipment == .bodyweight { return .bodyweight }
        if equipment == .assisted { return .assisted }
        guard let pattern else { return equipment == .barbell ? .heavyBarbell : .compound }
        switch pattern {
        case .horizontalPush, .verticalPush, .horizontalPull, .verticalPull, .squat, .hinge:
            return equipment == .barbell ? .heavyBarbell : .compound
        case .lunge, .power:
            return .compound
        case .chestIso, .shoulderIso, .rearDelt, .biceps, .triceps, .legIso, .calves, .glutes, .traps, .core, .carry:
            return .accessory
        }
    }

    /// A next step heavier than this, in percent, is a coarse one. One bar
    /// step from the empty bar (45 to 50, 20 to 22.5 kg) is not.
    static let coarseJump = 12.5

    /// The reps at the lighter weight that predict `low` reps at a weight
    /// `jump` percent heavier, by the Epley estimate the app already uses.
    static func repsToBridge(low: Int, jump: Double) -> Int {
        let needed = (30 + Double(low)) * (1 + jump / 100) - 30
        guard needed.isFinite else { return low }
        return Int(min(1000, max(1, needed.rounded(.up))))
    }

    /// The pure rule. `jump` is how much heavier the equipment's next
    /// weight is, in percent; nil for no weight or nothing heavier.
    static func suggest(kind: Kind, sets: Int, reps: Int, jump: Double?) -> Result {
        let r = min(100, max(1, reps))
        var low = r
        var high = r
        switch kind {
        case .bodyweight, .assisted:
            if r <= 5 { high = 8 } else if r <= 9 { high = 12 } else if r <= 14 { high = 15 } else { high = r + 5 }
        case .heavyBarbell, .compound:
            if r <= 6 { high = r }
            else if r == 7 { low = 6; high = 10 }
            else if r <= 12 { low = 8; high = 12 }
            else if r <= 15 { low = 12; high = 15 }
            else if r <= 20 { low = 15; high = 20 }
            else { high = r + 5 }
        case .accessory:
            if r <= 7 { high = r + 4 }
            else if r <= 9 { low = 8; high = 12 }
            else if r <= 11 { low = 10; high = 15 }
            else if r <= 14 { low = 12; high = 15 }
            else if r <= 20 { low = 15; high = 20 }
            else { high = r + 5 }
        }
        high = min(100, max(low, high))
        let loaded = kind != .bodyweight && kind != .assisted
        var widened: String? = nil
        if loaded, let jump, jump.isFinite, jump > coarseJump {
            if low == high { high = min(100, low + 3) }
            let ceiling = max(high, min(20, low + 8))
            let wider = min(ceiling, repsToBridge(low: low, jump: jump))
            if wider > high { high = wider }
            let percent = Units.trim(min(999, jump).rounded())
            widened = " The next weight up is \(percent)% heavier, so the range runs to \(high)."
        }
        let setup = ProgressionSetup(low: low, high: high)
        let reason: String
        switch kind {
        case .bodyweight:
            reason = "No weight to add: build \(low) to \(high) reps, then make it harder (a harder variation or added weight)."
        case .assisted:
            reason = "Assistance stays where you set it: build \(low) to \(high) reps, then lower the assistance yourself."
        case .heavyBarbell, .compound, .accessory:
            if setup.isFixed {
                reason = "Written as \(min(100, max(1, sets))) × \(r): keep \(r) reps and add weight each time every set hits."
            } else if widened != nil && low == r && kind != .accessory && r <= 6 {
                reason = "Written at \(r) reps: build \(low) to \(high), then add weight."
            } else if kind == .accessory {
                reason = "An accessory lift: build \(low) to \(high) reps, then add weight."
            } else {
                reason = "A compound lift: build \(low) to \(high) reps, then add weight."
            }
        }
        return Result(setup: setup, reason: reason + (widened ?? ""), kind: kind)
    }

    /// The suggestion for a routine lift on the kit as Settings has it.
    /// `weight` is the starting weight being typed, else the lift's own.
    static func make(for lift: Lift, weight: Int? = nil) -> Result {
        let equipment = lift.equipment
        let liftKind = Self.kind(pattern: ExerciseLibrary.named(lift.name)?.pattern, equipment: equipment)
        var jump: Double? = nil
        let from = weight ?? lift.today
        // A belt's step is a share of the added weight only, not of the lift.
        if equipment.hasWeight, equipment != .assisted, equipment != .weighted, (1...100_000).contains(from) {
            let kit = Progression.kit(for: lift)
            let next = Progression.up(Progression.Numbers(weight: from, reps: 1), kit: kit).weight
            let before = Units.value(from, kit.unit)
            if next > from, before > 0 {
                jump = 100 * (Units.value(next, kit.unit) / before - 1)
            }
        }
        return suggest(kind: liftKind, sets: lift.sets, reps: lift.reps, jump: jump)
    }
}

extension Progression {
    /// Only matched, completed working rows, in target order. The caller
    /// verifies identity, role, exact entered marks and workout provenance.
    /// A wrong count, changed load or missing side cannot pass this layer.
    static func styled(_ style: RepStyle, kit: Kit, requested: [Numbers], actual: [Numbers],
                       eligible: Bool = true, hold: Bool = false, name: String? = nil) -> Plan? {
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
        /// The setup's one line: "Bench Press 105 lb × 10: you hit 12 on all three sets".
        func line(weight: Int, reps: [Int], _ why: String, again: Bool = false, plates: Bool = false) -> String {
            let lead = name.map { "\($0) " } ?? ""
            let fits = plates ? " if your plates fit" : ""
            return "\(lead)\(setupNumbers(weight: weight, reps: reps, kit: kit))\(again ? " again" : "")\(fits): \(why)"
        }
        guard eligible else { return repeatPlan("Review this visit before moving up.") }
        guard !hold, style.paused != true, !style.maintaining else { return repeatPlan(nil) }
        guard actual.count == requested.count, zip(actual, requested).allSatisfy({ row, target in
            row.weight == first.weight && (row.repsRight == nil) == (first.repsRight == nil) &&
                (1...9999).contains(row.reps) && (1...9999).contains(row.repsRight ?? 1) && hit(row, target.reps)
        }) else {
            guard style.isSetup else { return repeatPlan(nil) }
            return repeatPlan(line(weight: first.weight, reps: requested.map(\.reps),
                                   missText(requested: requested, actual: actual, weight: first.weight, kit: kit), again: true))
        }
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
            if style.isSetup {
                let target = requested.map(\.reps).min() ?? style.low
                let each = first.repsRight == nil ? "" : " a side"
                return Plan(sets: rows, reason: line(weight: first.weight, reps: next,
                                                     "you hit \(target)\(each) \(setsPhrase(requested.count))"),
                            choice: .progress)
            }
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
        let next = style.isSetup ? setupUp(first, style: style, kit: kit) : up(first, kit: kit)
        guard next.weight > first.weight,
              withinCap(from: first.weight, to: next.weight, unit: kit.unit, firstStep: firstStep(from: first.weight, kit: kit)),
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
        if style.isSetup {
            let top = style.kind == .fixed ? first.reps : style.high
            let each = first.repsRight == nil ? "" : " a side"
            let reps = Array(repeating: style.low, count: requested.count)
            return advance(weight: next.weight, reps: style.low,
                           reason: line(weight: next.weight, reps: reps, "you hit \(top)\(each) \(setsPhrase(requested.count))",
                                        plates: kit.equipment == .barbell && !kit.hasPlateList))
        }
        if kit.equipment == .barbell && !kit.hasPlateList {
            return advance(weight: next.weight, reps: style.low,
                           reason: "\(earned) If your plates fit, try \(Units.text(next.weight, kit.unit)) for \(style.low) each.")
        }
        return advance(weight: next.weight, reps: style.low,
                       reason: "\(earned) Try \(Units.text(next.weight, kit.unit)) for \(style.low) each.")
    }

    /// The setup's weight step: one equipment step, or the setup's own
    /// amount snapped down to the heaviest weight the kit makes under it.
    /// The cap still holds a larger amount (one equipment step always
    /// passes), and an amount smaller than one step becomes one step.
    static func setupUp(_ first: Numbers, style: RepStyle, kit: Kit) -> Numbers {
        let one = up(first, kit: kit)
        guard let amount = style.addWeight, let unit = style.addWeightUnit, amount.isFinite, amount > 0,
              kit.equipment != .assisted, kit.equipment != .bodyweight, (1...100_000).contains(first.weight) else { return one }
        let inKit = unit == kit.unit ? amount : (unit == .lb ? amount * Units.kgPerLb : amount / Units.kgPerLb)
        let target = Units.adding(inKit, to: first.weight, kit.unit)
        let limit = firstStep(from: first.weight, kit: kit)
        var walked = first
        var best: Numbers?
        for _ in 0..<400 {
            let next = candidate(walked, kit: kit)
            guard next.weight > walked.weight, next.weight <= target,
                  withinCap(from: first.weight, to: next.weight, unit: kit.unit, firstStep: limit) else { break }
            walked = next
            if kit.equipment == .barbell, let plates = kit.plates, !loadable(next.weight, kit: kit, plates: plates) { continue }
            best = next
        }
        guard let best else { return one }
        return Numbers(weight: best.weight, reps: first.reps, repsRight: first.repsRight)
    }

    /// "105 lb × 10", "105 lb × 10/10/9", "12 reps" without weight.
    static func setupNumbers(weight: Int, reps: [Int], kit: Kit) -> String {
        let shown = Set(reps).count <= 1 ? "\(reps.first ?? 0)" : reps.map(String.init).joined(separator: "/")
        guard kit.equipment != .bodyweight else { return "\(shown) reps" }
        return "\(Units.text(weight, kit.unit)) × \(shown)"
    }

    /// "on all three sets", "on both sets", "on your one set".
    nonisolated static func setsPhrase(_ count: Int) -> String {
        let words = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                     "eleven", "twelve"]
        switch count {
        case 1: return "on your one set"
        case 2: return "on both sets"
        default: return "on all \(words.indices.contains(count) ? words[count] : String(count)) sets"
        }
    }

    /// Which set fell short, for the setup's repeat line.
    static func missText(requested: [Numbers], actual: [Numbers], weight: Int, kit: Kit) -> String {
        guard actual.count >= requested.count else {
            return "you logged \(actual.count) of \(requested.count) sets"
        }
        for (i, pair) in zip(actual, requested).enumerated() {
            let (row, target) = pair
            if row.weight != weight { return "set \(i + 1) was at \(Units.text(row.weight, kit.unit))" }
            let got = min(row.reps, row.repsRight ?? row.reps)
            if got < target.reps { return "set \(i + 1) got \(got) of \(target.reps)" }
        }
        return "not every set met its target"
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
    /// `stall` (build 21): no break, unit change or other hold applies, so the
    /// routine's recent visits may answer a stall (`RoutineStall`).
    static func routineStyle(_ style: RepStyle, lift: Lift, kit: Kit, baseline: LoggedSet?,
                             original: [Numbers], eligible: Bool, reason: String, stall: Bool = false) -> Plan {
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
        // Build 21: a way back after a big step, the stall answer, and the
        // higher top a retry builds to. Only from the same plan's visits.
        var effective = style
        if stall, style.isSetup, let prior, !prior.program, !prior.temporary, prior.repStyle?.scoring == style.scoring {
            let visits = LiftHistory.routineVisits(for: lift)
            if visits.first?.requested == base {
                if let answer = RoutineStall.stepBack(style: style, kit: kit, routineWeight: lift.today, visits: visits)
                    ?? RoutineStall.drop(kit: kit, visits: visits) {
                    return answer
                }
                let top = RoutineStall.top(style: style, kit: kit, visits: visits)
                if top > style.high { effective.high = top }
            }
        }
        guard eligible, let baseline, let prior, prior.repStyle?.scoring == style.scoring,
              prior.occurrence == lift.id, prior.exerciseID == lift.exerciseID, !prior.program, !prior.temporary else {
            var why = prior == nil ? "\(reason) \(style.summary)" : reason
            // Same targets again, and why, on one line.
            if style.isSetup, prior != nil, !reason.isEmpty, let first = base.first {
                why = "\(lift.name) \(setupNumbers(weight: first.weight, reps: base.map(\.reps), kit: kit)) again. \(reason)"
            }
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
        guard var result = styled(effective, kit: kit, requested: base, actual: actual,
                                  name: style.isSetup ? lift.name : nil) else {
            return Plan(sets: original, reason: "Check the rep style in Edit before increasing.", choice: nil)
        }
        // Meeting the floor does not imply meeting a capped total.
        if style.kind == .total, style.paused != true, !lift.unilateral, RestPolicy.hints {
            let targets = base.map(\.reps)
            let gap = CoachFacts.Gap(actual.map(\.reps), targets: targets, style: style, high: style.high)
            if gap.additions > 0 { result.reason = gap.explanation(targets: targets) }
        }
        // The setup's line already names the lift and the numbers.
        if let why = result.reason, !style.isSetup {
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
                                            kit: Progression.kit(for: self)) == nil else { return nil }
        let changed = proposed.shared != repStyle?.shared || weight != today
        proposed.revision = changed ? revision : repStyle?.revision ?? revision
        proposed.previousReps = repStyle?.previousReps ?? reps
        result.repStyle = proposed
        result.reps = proposed.low
        result.today = weight
        return Lift(saved: result)
    }
}
