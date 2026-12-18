import Foundation

/// The bars a gym has, with what each weighs empty in both units.
nonisolated enum BarType: String, CaseIterable, Identifiable, Sendable {
    case standard, short, ez, trap

    var id: String { rawValue }

    /// "Standard", "EZ".
    var name: String {
        switch self {
        case .standard: "Standard"
        case .short: "Short"
        case .ez: "EZ"
        case .trap: "Trap"
        }
    }

    func weight(_ unit: WeightUnit) -> Double {
        switch (self, unit) {
        case (.standard, .lb): 45
        case (.standard, .kg): 20
        case (.short, .lb): 35
        case (.short, .kg): 15
        case (.ez, .lb): 25
        case (.ez, .kg): 7.5
        case (.trap, .lb): 55
        case (.trap, .kg): 25
        }
    }
}

/// The bar one lift is loaded on.
nonisolated struct LiftBar: Equatable, Identifiable, Sendable {
    /// Nil for a bar of your own weight from Settings (33 lb, 10 kg).
    let type: BarType?
    /// Empty, in the unit you lift in.
    let weight: Double

    var id: String { type?.rawValue ?? LiftBar.own }
    var name: String { type?.name ?? "My bar" }

    /// How a bar of your own is remembered.
    static let own = "own"

    /// The bar Settings is set to. Only the straight bars are told by
    /// weight: 25 lb there is a light bar, not an EZ.
    static func home(_ weight: Double, _ unit: WeightUnit) -> LiftBar {
        let type = [BarType.standard, .short].first { abs($0.weight(unit) - weight) < 0.001 }
        return LiftBar(type: type, weight: weight)
    }

    static func of(_ type: BarType, _ unit: WeightUnit) -> LiftBar {
        LiftBar(type: type, weight: type.weight(unit))
    }

    /// The bars to pick from: yours first when it's none of the usual ones.
    static func choices(home: LiftBar, _ unit: WeightUnit) -> [LiftBar] {
        (home.type == nil ? [home] : []) + BarType.allCases.map { of($0, unit) }
    }

    /// What a remembered choice means now. Anything unknown is no choice.
    static func saved(_ text: String?, home: LiftBar, _ unit: WeightUnit) -> LiftBar? {
        guard let text else { return nil }
        if text == own { return home }
        return BarType(rawValue: text).map { of($0, unit) }
    }
}

/// Which bar each lift uses: the one you picked for it, else the EZ bar for
/// the EZ lifts, else the bar in Settings > Equipment.
enum LiftBars {
    /// UserDefaults: lift id to bar.
    static let key = "liftBars"

    static func bar(for lift: Lift) -> LiftBar {
        bar(id: liftID(lift))
    }

    static func bar(id: String, _ unit: WeightUnit = Loading.unit) -> LiftBar {
        LiftBar.saved(saved[id], home: LiftBar.home(Loading.bar(unit), unit), unit) ?? usual(id: id, unit)
    }

    /// The bar before you pick one.
    static func usual(id: String, _ unit: WeightUnit = Loading.unit) -> LiftBar {
        if Station.byLift[id]?.contains(.ezBar) == true { return LiftBar.of(.ez, unit) }
        return LiftBar.home(Loading.bar(unit), unit)
    }

    static func choices(_ unit: WeightUnit = Loading.unit) -> [LiftBar] {
        LiftBar.choices(home: LiftBar.home(Loading.bar(unit), unit), unit)
    }

    static func choose(_ bar: LiftBar, for lift: Lift) {
        choose(bar, id: liftID(lift))
    }

    /// Remembers the bar for this lift. Going back to its usual bar forgets
    /// the choice, so it follows Settings again.
    static func choose(_ bar: LiftBar, id: String, _ unit: WeightUnit = Loading.unit) {
        var all = saved
        all[id] = bar == usual(id: id, unit) ? nil : bar.id
        UserDefaults.standard.set(all, forKey: key)
    }

    /// The lift is on the bar in Settings.
    static func usesHomeBar(_ name: String) -> Bool {
        let unit = Loading.unit
        return bar(id: ExerciseLibrary.named(name)?.id ?? name.lowercased(), unit) == LiftBar.home(Loading.bar(unit), unit)
    }

    /// The lift's bar in stored pounds, for working out its weights.
    static func barPounds(for lift: Lift) -> Int { barPounds(id: liftID(lift)) }

    static func barPounds(id: String) -> Int {
        let unit = Loading.unit
        return Units.pounds(bar(id: id, unit).weight, unit)
    }

    /// The library's id, the same whichever routine the lift is in.
    static func liftID(_ lift: Lift) -> String {
        lift.exerciseID ?? ExerciseLibrary.named(lift.name)?.id ?? lift.name.lowercased()
    }

    private static var saved: [String: String] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
    }
}

/// What the plate panel shows for a weight: the plates on one side, what
/// they make, and a few words when that isn't what was asked.
nonisolated struct PlateLoad: Equatable, Sendable {
    let target: Double
    let bar: Double
    let perSide: [Double]
    let made: Double

    init(target: Double, bar: Double, plates: [Double]) {
        let stack = PlateStack.fewest(for: target, bar: bar, owned: plates)
        self.target = target
        self.bar = bar
        self.perSide = stack.perSide
        self.made = stack.total
    }

    var exact: Bool { abs(made - target) < 0.001 }

    /// "45 + 45 + 2.5 a side", "Just the bar".
    var line: String { perSide.isEmpty ? "Just the bar" : "\(Plates.line(perSide)) a side" }

    /// "Closest is 225", or "The bar is 45" for less than the bar.
    var note: String? {
        if exact { return nil }
        return target < bar ? "The bar is \(Plates.text(bar))" : "Closest is \(Plates.text(made))"
    }
}
