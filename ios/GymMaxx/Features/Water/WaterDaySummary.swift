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
