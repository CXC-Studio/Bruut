import Foundation

extension HomeGlance {
    static func isMainLift(_ name: String) -> Bool {
        switch name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "squat", "back squat", "barbell squat", "bench press", "barbell bench press",
             "barbell row", "bent over row", "bent-over row", "standing ohp", "overhead press":
            true
        default: false
        }
    }

    /// An unfinished current week neither earns a tick nor breaks the previous run.
    static func streak(_ dates: [Date], now: Date, calendar: Calendar) -> Int {
        let weeks = Set(dates.filter { $0 <= now }.map { weekStart($0, calendar: calendar) })
        var week = weekStart(now, calendar: calendar)
        var count = weeks.contains(week) ? 1 : 0
        while let prior = calendar.date(byAdding: .day, value: -7, to: week), weeks.contains(prior) {
            count += 1
            week = prior
        }
        return count
    }

    static func facts(lifts: Int, sets: Int) -> String {
        "\(lifts) \(lifts == 1 ? "lift" : "lifts") · \(sets) \(sets == 1 ? "set" : "sets")"
    }

    static func weekLine(workouts: Int, active: Bool) -> String {
        if workouts == 0 { return active ? "1 under way" : "None yet this week" }
        let count = "\(workouts) \(workouts == 1 ? "workout" : "workouts")"
        return count + (active ? ", 1 under way" : " so far")
    }

    static func stripName(_ name: String) -> String {
        var value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasSuffix(" day") { value.removeLast(4) }
        return value
    }

    /// Move the lower cards once, using their actual text bounds and the
    /// available area above the floating bar. Never scroll the page on open.
    static func adjustment(lines: [CGRect], top: CGFloat, indicator: CGFloat?,
                           bottom: CGFloat, gap: CGFloat) -> CGFloat {
        guard !lines.isEmpty, top > 0 else { return 0 }
        func clearance(_ delta: CGFloat) -> CGFloat {
            var closest = CGFloat.infinity
            for box in lines {
                let lo = box.minY + delta
                let hi = box.maxY + delta
                closest = min(closest, max(top - hi - 4.5, lo - top - 2.5))
                if let indicator {
                    closest = min(closest, max(indicator - hi - 4.5, lo - bottom - 2.5))
                }
            }
            return closest
        }
        var best: CGFloat = 0
        var spare = clearance(0)
        if spare >= 0 { return 0 }
        for step in 1...48 {
            let distance = CGFloat(step) / 2
            for delta in [distance, -distance] where (8...32).contains(gap + delta) {
                let score = clearance(delta)
                if score >= 0 { return delta }
                if score > spare { best = delta; spare = score }
            }
        }
        return best
    }
}
