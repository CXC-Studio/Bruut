import SwiftUI

/// This week on a program, from the log, the program and the session: the
/// program page's week reads all of it, and Home and the logger the words
/// and weights it says a workout in.
struct TrainBoardState {
    let today: TrainToday
    let todayIndex: Int
    let weekStart: Date
    /// This week's trained days, 0 for Monday.
    let trained: Set<Int>
    let plan: [Character]?
    /// Today's workout, the one Start opens (`WorkoutSession.today`), read once.
    let todayWorkout: TodayWorkout

    static func make(now: Date, session: WorkoutSession, program: String, firstDone: Bool,
                     restRecommended: Bool) -> TrainBoardState {
        let cal = TrainingLog.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        let todayIndex = min(6, max(0, cal.dateComponents([.day], from: start, to: cal.startOfDay(for: now)).day ?? 0))
        var trained = Set(TrainingLog.verifiedVisits(TrainingLog.logs, now: now).filter { $0.date >= start && $0.date <= now }
            .compactMap { cal.dateComponents([.day], from: start, to: cal.startOfDay(for: $0.date)).day })
        // The walk's "not trained yet" leaves today's demo workout out.
        if Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-untrainedToday") { trained.remove(todayIndex) }
        let trainedToday = trained.contains(todayIndex)
        var plan: [Character]? = ProgramRun.activeWeek(program)
        if let demo = HomeDemo.week, plan != nil { plan = demo.plan }
        let target = TrainingLog.summary(now: now).current?.target ?? TrainingLog.target
        let week = HomeWeek.make(trained: trained, plan: plan, today: todayIndex, target: target)
        let workout = session.today
        let day = HomeDay.resolve(firstDone: firstDone, active: session.isActive, trainedToday: trainedToday,
                                  recordToday: false, lapsed: false, restRecommended: restRecommended,
                                  deload: workout.deload, restPlanned: week.restsToday)
        return TrainBoardState(today: TrainToday.from(day), todayIndex: todayIndex, weekStart: start, trained: trained,
                               plan: plan, todayWorkout: workout)
    }

    private var cal: Calendar { TrainingLog.calendar }

    /// The day's date.
    func date(_ index: Int) -> Date {
        cal.date(byAdding: .day, value: index, to: weekStart) ?? weekStart
    }

    // MARK: Words

    /// The day's short name: "Pull" for "Pull · deadlift", "Workout" for the
    /// plan's stand-in.
    static func shortName(_ name: String) -> String {
        let n = name == TodayPlan.defaultName || name.isEmpty ? "Workout" : name
        return HomeName.short(n)
    }

    /// Today's workout's short name, as Start says it.
    func todayName(session: WorkoutSession) -> String {
        if session.isActive { return Self.shortName(session.title) }
        return Self.shortName(todayWorkout.name)
    }

    /// The workout a day to come holds: the one Start opens next for `ahead`
    /// 0, else the program's day that many on. Your own plan comes round
    /// again as it is.
    func workout(ahead k: Int, session: WorkoutSession) -> TodayWorkout? {
        let base = todayWorkout
        if k == 0 { return base }
        if let w = TodayWorkout.ahead(k) { return w }
        return base.isProgramDay ? nil : base
    }

    /// "WEEK 3 · 95%" on a waves day, "LIGHTER · 60%" on its lighter week,
    /// the program's week elsewhere.
    static func weekCaps(_ w: TodayWorkout) -> String? {
        guard w.isProgramDay, let week = w.week else { return nil }
        if w.isWaves {
            let tops = [85, 90, 95, 60]
            let i = min(3, max(0, week))
            return i == 3 ? "Lighter · \(tops[i])%" : "Week \(i + 1) · \(tops[i])%"
        }
        if w.deload { return "Lighter week" }
        return w.weekText
    }

    /// A row's weight and its small caps unit: "LB", "EACH", "ASSIST", none.
    static func weight(_ lift: Lift, top: Int) -> (value: String, unit: String?) {
        let w = lift.boardWeight(top)
        if w.value == "BW" || w.value == "–" { return (w.value, nil) }
        switch w.unit {
        case "each": return (w.value, "EACH")
        case "assist": return (w.value, "ASSIST")
        default: return (w.value, Units.current.caps)
        }
    }
}
