import Foundation

/// Build 22 (finding W6): a program's catalogue minutes, computed with
/// warm-ups instead of written by hand. The mean of every session of one
/// rotation (a block program: every session of one block) at the program's
/// most days a week, on a gym with nothing logged, as written, rounded to
/// the nearest 5 minutes. A session counts:
/// - a 4 minute general warm-up;
/// - ramp sets before each lift: 4 minutes for the first barbell lift, 2 for
///   each later one, 1 for any other loaded lift, none for body weight;
/// - each working set: 45 seconds up to 6 reps, 60 up to 12, 75 above;
/// - the slot's rest between its sets (not after the last);
/// - a minute to change station for each lift.
/// The catalogue's `minutes` for the programs build 22 touched (Full Body,
/// Hypertrophy Block) are this number; the tests check they agree.
enum ProgramMinutes {
    static func estimate(_ program: TrainingProgram) -> Int? {
        guard let plan = ProgramCatalog.plan(program.id) else { return nil }
        let perWeek = program.days.upperBound
        let days = plan.rotation(perWeek: perWeek).count
        guard days > 0 else { return nil }
        let count = days * (plan.block ? max(1, plan.weeks ?? 1) : 1)
        var run = ProgramProgress(program: program.id, perWeek: perWeek, started: .distantPast)
        var seconds: [Int] = []
        for d in 0..<count {
            run.done = plan.block ? (d / days) * perWeek + d % days : d
            guard let day = ProgramEngine.day(plan, run: run, inputs: .fresh), !day.items.isEmpty else { continue }
            seconds.append(session(day.items))
        }
        guard !seconds.isEmpty else { return nil }
        let mean = Double(seconds.reduce(0, +)) / Double(seconds.count) / 60
        return Int((mean / 5).rounded()) * 5
    }

    /// One session's seconds, by the rules above.
    static func session(_ items: [TodayWorkout.Item]) -> Int {
        var total = 4 * 60
        var firstBar = true
        for item in items {
            switch item.lift.equipment {
            case .barbell:
                total += firstBar ? 240 : 120
                firstBar = false
            case .bodyweight:
                break
            default:
                total += 60
            }
            for (i, set) in item.sets.enumerated() {
                total += set.reps <= 6 ? 45 : set.reps <= 12 ? 60 : 75
                if i < item.sets.count - 1 { total += max(0, item.lift.restSeconds) }
            }
            total += 60
        }
        return total
    }
}
