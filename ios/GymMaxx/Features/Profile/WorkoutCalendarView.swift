import SwiftUI

/// The program's training days, for the planned squares: the week of the
/// program you picked (`TrainingProgram.week`, Monday first). Nothing is
/// planned without a program.
enum PlanWeek {
    /// The program's training days, 0 for Monday.
    static func days() -> Set<Int> {
        let name = UserDefaults.standard.string(forKey: TodayWorkout.programKey) ?? ""
        guard let week = TrainingProgram.named(name)?.week else { return [] }
        return Set(week.enumerated().filter { $0.element != "-" }.map(\.offset))
    }

    /// A day still to come (or today, not yet trained) that the program
    /// trains on.
    static func isPlanned(_ day: HeatmapDay, in plan: Set<Int>, calendar: Calendar) -> Bool {
        guard !plan.isEmpty, !day.trained, day.isFuture || day.isToday else { return false }
        let i = (calendar.component(.weekday, from: day.date) - calendar.firstWeekday + 7) % 7
        return plan.contains(i)
    }
}

/// How a trained day reads in the calendar's day list. Pure, for the tests.
nonisolated enum CalendarDayWords {
    nonisolated struct Row: Equatable, Sendable {
        let state: String
        let tone: DateStackTone
        let detail: String
    }

    /// The days the list shows: the trained ones, newest first.
    static func listed(_ days: [HeatmapDay]) -> [HeatmapDay] {
        days.filter(\.trained).sorted { $0.date > $1.date }
    }

    /// - a record, gold: "New record" (or "2 records"),
    ///   "Push Day · 18 sets · 21,300 lb"
    /// - trained, green: "Trained", the same detail
    /// - anything else, steel: "Rest day", "Nothing logged yet", "Still to come"
    static func row(_ day: HeatmapDay, locale: Locale = .autoupdatingCurrent) -> Row {
        var parts = [day.title]
        if day.sets > 0 { parts.append(countLabel(day.sets, "set")) }
        if day.volume > 0 { parts.append(WorkoutText.compact(Units.whole(day.volume), locale: locale) + " " + Units.current.symbol) }
        let detail = parts.joined(separator: " · ")
        if day.hasRecord {
            return Row(state: day.records == 1 ? "New record" : "\(day.records) records", tone: .record, detail: detail)
        }
        if day.trained {
            return Row(state: "Trained", tone: .met, detail: detail)
        }
        return Row(state: day.title, tone: .rest, detail: "")
    }
}
