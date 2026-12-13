import Foundation

/// Water B's grid (DESIGN.md, "Water: B, the drink-size grid"): the six
/// sizes of your unit, tap to add one once, hold to make it your drink.
/// Every action writes through `WaterStore`, the one store Home's tile,
/// the widgets, the Lock Screen and the App Intents read: an add is an
/// entry like any other, and your drink is the one saved setting
/// (`setQuickAdd`), never a copy.
enum WaterGrid {
    /// One size in the grid.
    struct Cell: Identifiable, Equatable {
        /// Its place in `WaterUnit.presets`, for its picture.
        let index: Int
        /// In the display unit, as the preset says it (12 oz, 350 ml).
        let amount: Double
        let milliliters: Double
        let name: String
        /// It is your drink: a white ring and tick.
        let usual: Bool
        var id: Int { index }
    }

    static func cells(unit: WaterUnit, drinkMilliliters: Double) -> [Cell] {
        unit.presets.enumerated().map { i, amount in
            let ml = unit.inMilliliters(amount)
            return Cell(index: i, amount: amount, milliliters: ml, name: unit.presetNames[i],
                        usual: abs(ml - drinkMilliliters) < 0.5)
        }
    }

    /// Tap: adds the size once, as its own entry. Your drink is untouched.
    @discardableResult
    static func add(_ milliliters: Double, store: WaterStore) -> WaterEntry? {
        store.add(milliliters, unit: .milliliters)
    }

    /// Hold: the size becomes your drink, everywhere. Adds nothing.
    @discardableResult
    static func hold(_ cell: Cell, store: WaterStore) -> Bool {
        store.setQuickAdd(cell.amount, unit: store.unit)
    }

    /// "Take off 12 oz": your drink off today's newest drinks.
    @discardableResult
    static func takeOff(_ store: WaterStore) -> Double {
        store.removeQuick()
    }

    /// "Take off 12 oz".
    static func takeOffLabel(_ store: WaterStore) -> String {
        "Take off \(store.drinkText)"
    }

    /// "3½" and "cans to go": how many of your drink are left, by its name
    /// ("drinks" for a custom size); nil at the goal.
    static func toGo(remaining: Double, drink: Double, name: String?) -> (count: String, words: String)? {
        guard remaining > 0.5, drink > 0 else { return nil }
        let halves = Int((remaining / drink * 2).rounded(.up))
        let whole = halves / 2
        let count = halves % 2 == 1 ? (whole == 0 ? "½" : "\(whole)½") : "\(whole)"
        let one = halves <= 2
        return (count, "\(plural(name, one: one)) to go")
    }

    /// "can" → "cans", "glass" → "glasses", "big bottle" → "big bottles".
    static func plural(_ name: String?, one: Bool) -> String {
        guard let name else { return one ? "drink" : "drinks" }
        let lower = name.lowercased()
        if one { return lower }
        if lower.hasSuffix("s") { return lower + "es" }
        return lower + "s"
    }
}
