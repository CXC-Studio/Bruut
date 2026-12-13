import Foundation

/// Profile's manual calculator. It cannot award records or change a program.
/// Use the same stored-pound rounding as the logged-set estimate. A single
/// is shown at its recorded weight, without assuming a maximal effort.
nonisolated enum StrengthPreview {
    static func estimate(pounds: Int, reps: Int) -> Int {
        guard (1...100_000).contains(pounds), (1...15).contains(reps) else { return 0 }
        if reps == 1 { return pounds }
        return Int((Double(pounds) * (1 + Double(reps) / 30)).rounded())
    }

    static func load(estimate: Int, percent: Int, unit: WeightUnit) -> Int {
        guard (1...150_000).contains(estimate), (1...105).contains(percent) else { return 0 }
        let step = unit == .kg ? KiloKit.barStep : 5.0
        let amount = Units.value(estimate, unit) * Double(percent) / 100
        return Units.pounds((amount / step).rounded() * step, unit)
    }

    static func step(_ pounds: Int, up: Bool, unit: WeightUnit) -> Int {
        guard (0...100_000).contains(pounds) else { return 0 }
        let by = unit == .kg ? KiloKit.barStep : 5.0
        let mark = max(0, Units.value(pounds, unit) + (up ? by : -by))
        let next = Units.pounds(mark, unit)
        return next <= 100_000 ? next : pounds
    }
}
