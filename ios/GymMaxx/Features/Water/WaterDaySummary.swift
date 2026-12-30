import Foundation

/// A day's drinks, condensed for the tracker: runs of the same amount in a
/// row, water by hour, and a one-line summary. Pure, for the tests.
nonisolated enum WaterDaySummary {
    /// Drinks of the same amount one after another, as one row: "12 oz × 6
    /// · 2:10–2:40 PM". `entries` oldest first.
    nonisolated struct Run: Identifiable, Equatable, Sendable {
        let entries: [WaterEntry]
        var id: UUID { latest.id }
        var latest: WaterEntry { entries[entries.count - 1] }
        var first: WaterEntry { entries[0] }
        var count: Int { entries.count }
        /// Each drink's amount.
        var milliliters: Double { latest.milliliters }
        var total: Double { entries.reduce(0) { $0 + $1.milliliters } }
    }

    /// Amounts within half a millilitre are the same drink size.
    static let sameAmount = 0.5

    /// `entries` (any order) as runs, newest run first.
    static func runs(_ entries: [WaterEntry]) -> [Run] {
        let sorted = entries.sorted { $0.date < $1.date }
        var runs: [[WaterEntry]] = []
        for entry in sorted {
            if let last = runs.last?.last, abs(last.milliliters - entry.milliliters) < sameAmount {
                runs[runs.count - 1].append(entry)
            } else {
                runs.append([entry])
            }
        }
        return runs.reversed().map { Run(entries: $0) }
    }

    /// Millilitres in each hour of the day, 0 to 23, in `calendar`.
    static func hourly(_ entries: [WaterEntry], calendar: Calendar) -> [Double] {
        var hours = [Double](repeating: 0, count: 24)
        for entry in entries {
            let h = calendar.component(.hour, from: entry.date)
            if (0..<24).contains(h) { hours[h] += entry.milliliters }
        }
        return hours
    }

    /// Drinks, their average and the first one's time.
    nonisolated struct Totals: Equatable, Sendable {
        let count: Int
        let average: Double
        let first: Date?
    }

    static func totals(_ entries: [WaterEntry]) -> Totals {
        guard !entries.isEmpty else { return Totals(count: 0, average: 0, first: nil) }
        let total = entries.reduce(0) { $0 + $1.milliliters }
        return Totals(count: entries.count, average: total / Double(entries.count),
                      first: entries.map { $0.date }.min())
    }
}

/// How a day of water reads in the day list (`DateStack`) and the week
/// chart: the state word, its tone, the detail line, and both again for
/// VoiceOver with the unit said in full. Pure, for the tests.
nonisolated enum WaterDayWords {
    nonisolated struct Row: Equatable, Sendable {
        let state: String
        let tone: DateStackTone
        let detail: String
        let spokenState: String
        let spokenDetail: String
    }

    /// The week for VoiceOver, as the card has it: "Average 84 ounces a day.
    /// 3 of 5 days at the goal of 100 ounces". `milliliters` is each finished
    /// day with a drink; with no goal the average stands alone.
    static func week(met: Int, milliliters: [Double], goal: Double, unit: WaterUnit) -> String {
        guard !milliliters.isEmpty else { return "Your average shows tomorrow" }
        let average = "Average \(unit.spoken(milliliters.reduce(0, +) / Double(milliliters.count))) a day"
        guard goal > 0 else { return average }
        return "\(average). \(met) of \(milliliters.count) \(milliliters.count == 1 ? "day" : "days") at the goal of \(unit.spoken(goal))"
    }

    /// - "Goal met", green: "104 oz · 8 drinks"
    /// - today short of it: "36 oz to go", white: "64 oz so far · 6 drinks"
    /// - an earlier day short of it: "36 oz short", white: "64 oz · 6 drinks"
    /// - an earlier day with nothing: "Nothing logged", steel: "Goal 100 oz"
    static func row(milliliters: Double, drinks: Int, goal: Double, unit: WaterUnit, isToday: Bool) -> Row {
        let drinksText = drinks == 1 ? "1 drink" : "\(drinks) drinks"
        let amount = unit.format(milliliters)
        let spokenAmount = unit.spoken(milliliters)
        if goal <= 0 {
            let label = drinks == 0 ? "Nothing logged" : amount
            return Row(state: label, tone: .rest, detail: drinksText,
                       spokenState: drinks == 0 ? label : spokenAmount, spokenDetail: drinksText)
        }
        if drinks == 0 && !isToday {
            return Row(state: "Nothing logged", tone: .rest, detail: "Goal \(unit.format(goal))",
                       spokenState: "Nothing logged", spokenDetail: "Goal \(unit.spoken(goal))")
        }
        let detail = isToday ? "\(amount) so far · \(drinksText)" : "\(amount) · \(drinksText)"
        let spokenDetail = isToday ? "\(spokenAmount) so far, \(drinksText)" : "\(spokenAmount), \(drinksText)"
        if unit.reached(milliliters, goal: goal) {
            return Row(state: "Goal met", tone: .met, detail: detail, spokenState: "Goal met", spokenDetail: spokenDetail)
        }
        let left = max(0, goal - milliliters)
        let word = isToday ? "to go" : "short"
        return Row(state: "\(unit.format(left)) \(word)", tone: .open, detail: detail,
                   spokenState: "\(unit.spoken(left)) \(word)", spokenDetail: spokenDetail)
    }
}
