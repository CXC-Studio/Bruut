import Foundation

// The screenshot walk's lifter (-uiTesting only): one log that every
// Progress page reads, so the calendar, the recap, the maxes, a lift's
// page, the Plate Wall and the badges all tell the same story. Four
// workouts a week (Leg, Pull, Push and Upper Day), each with its lifts and
// sets, the main lifts climbing unevenly over four months, records flagged
// by the app's own rule (`PlateWall.flagged`), and a drop set after the
// last bench set. The newest workout is always Push Day, with a record on
// the seated overhead press. Never saved, never shown outside UI test runs:
// real accounts only ever read what they logged.

/// One demo lift: its name and its top set each session, oldest first. The
/// newest session uses the last entry; older sessions than the table holds
/// repeat the first. Every set of a session is the top set. A table opens
/// on the same set several times: how many sessions a lift gets depends on
/// the day the walk runs, and a lighter first session would turn the next
/// heavier one into a record.
nonisolated struct DemoLift: Sendable {
    let name: String
    let sets: Int
    let table: [(weight: Int, reps: Int)]
    /// A drop set after the last working set, every session.
    var drop: (weight: Int, reps: Int)? = nil

    func top(sessionsBack k: Int) -> (weight: Int, reps: Int) {
        table[max(0, table.count - 1 - k)]
    }
}

/// One demo workout: its name, its lifts, when it starts and how long it runs.
nonisolated struct DemoDay: Sendable {
    let name: String
    let lifts: [DemoLift]
    let hour: Int
    let minute: Int
    let minutes: Int
}

@MainActor
enum DemoLog {
    /// Flat for every session: the accessory lifts hold their weight, so
    /// they never set a record.
    private static func flat(_ name: String, sets: Int, _ weight: Int, _ reps: Int) -> DemoLift {
        DemoLift(name: name, sets: sets, table: [(weight, reps)])
    }

    /// The week, in training order. The newest workout is Push Day.
    static let days: [DemoDay] = [
        DemoDay(name: "Leg Day", lifts: [
            DemoLift(name: "Back Squat", sets: 4, table: [
                (265, 5), (265, 5), (265, 5), (265, 5), (265, 5), (265, 5), (270, 5), (265, 5),
                (270, 5), (265, 5), (270, 5), (275, 5), (270, 5), (275, 5), (270, 5)]),
            flat("Romanian Deadlift", sets: 3, 225, 8),
            flat("Leg Press", sets: 3, 360, 10),
            flat("Leg Extension", sets: 3, 110, 12),
        ], hour: 18, minute: 40, minutes: 56),
        DemoDay(name: "Pull Day", lifts: [
            DemoLift(name: "Deadlift", sets: 3, table: [
                (365, 3), (365, 3), (365, 3), (365, 3), (365, 3), (365, 3), (375, 3), (365, 3),
                (370, 3), (375, 3), (380, 3), (375, 3), (385, 3), (375, 3), (380, 3)]),
            flat("Barbell Row", sets: 4, 155, 8),
            flat("Lat Pulldown", sets: 3, 140, 10),
            flat("Barbell Curl", sets: 3, 75, 10),
        ], hour: 18, minute: 12, minutes: 48),
        DemoDay(name: "Push Day", lifts: [
            DemoLift(name: "Bench Press", sets: 4, table: [
                (185, 7), (185, 7), (185, 7), (185, 7), (185, 7), (185, 7), (185, 7), (190, 5),
                (185, 7), (180, 7), (185, 8), (185, 9), (180, 8), (180, 8), (185, 8)],
                     drop: (135, 10)),
            DemoLift(name: "Incline DB Press", sets: 3, table: [
                (60, 10), (60, 10), (60, 10), (60, 10), (60, 10), (60, 10), (60, 10), (60, 10),
                (60, 10), (65, 8), (65, 8), (65, 8), (65, 8), (65, 8), (65, 8)]),
            DemoLift(name: "Seated OHP", sets: 3, table: [
                (130, 8), (130, 8), (130, 8), (130, 8), (130, 8), (130, 8), (130, 8), (130, 8),
                (130, 8), (130, 8), (135, 8), (135, 8), (130, 8), (135, 8), (140, 8)]),
            flat("Tricep Pushdown", sets: 3, 60, 12),
        ], hour: 18, minute: 31, minutes: 51),
        DemoDay(name: "Upper Day", lifts: [
            DemoLift(name: "Standing OHP", sets: 4, table: [
                (135, 6), (135, 6), (135, 6), (135, 6), (135, 6), (135, 6), (140, 6), (135, 6),
                (140, 6), (135, 6), (140, 6), (145, 6), (140, 6), (140, 6), (145, 6)]),
            flat("Seated Cable Row", sets: 3, 150, 10),
            flat("Lateral Raise", sets: 3, 25, 15),
            flat("DB Curl", sets: 3, 35, 10),
        ], hour: 18, minute: 5, minutes: 46),
    ]

    /// Where Push Day sits in `days`.
    private static let newestIndex = 2

    /// The day each workout is, counted back from the newest (Push Day).
    static func day(sessionsBack k: Int) -> DemoDay {
        days[((newestIndex - k) % days.count + days.count) % days.count]
    }

    /// The time a workout on `date`'s day starts, by the day it is.
    static func start(of date: Date, sessionsBack k: Int, calendar: Calendar) -> Date {
        let d = day(sessionsBack: k)
        return calendar.date(bySettingHour: d.hour, minute: d.minute, second: 0, of: date) ?? date
    }

    struct Built {
        let logs: [WorkoutLog]
        /// Working sets, records flagged by the rule.
        let sets: [LoggedSet]
        /// Drop sets (`dropOf` set), kept apart as the app keeps them.
        let drops: [LoggedSet]
    }

    private static var cache: (dates: [Date], built: Built)?

    /// The demo for workouts that start at `dates` (each already at its
    /// day's start time). The newest is Push Day; each lift's newest
    /// session takes its table's last entry.
    static func build(dates raw: [Date]) -> Built {
        let dates = raw.sorted()
        if let c = cache, c.dates == dates { return c.built }
        var sets: [LoggedSet] = []
        var drops: [LoggedSet] = []
        var info: [(date: Date, day: DemoDay)] = []
        var back: [String: Int] = [:]
        let count = dates.count
        // Newest first, so each lift counts its sessions back from the newest.
        for (i, date) in dates.enumerated().reversed() {
            let k = count - 1 - i
            let d = day(sessionsBack: k)
            info.append((date, d))
            var position = 0
            for lift in d.lifts {
                let n = back[lift.name, default: 0]
                back[lift.name] = n + 1
                let top = lift.top(sessionsBack: n)
                for _ in 0..<lift.sets {
                    sets.append(LoggedSet(lift: lift.name, date: date, position: position, weight: top.weight,
                                          reps: top.reps, repsRight: nil, rpe: nil, record: false))
                    position += 1
                }
                if let drop = lift.drop {
                    drops.append(LoggedSet(lift: lift.name, date: date, position: 0, weight: drop.weight,
                                           reps: drop.reps, repsRight: nil, rpe: nil, record: false,
                                           dropOf: lift.sets - 1))
                }
            }
        }
        let flagged = PlateWall.flagged(sets, lift: PlateWall.resolve)
        let byDate = Dictionary(grouping: flagged, by: { $0.date })
        let sleeps: [Double] = [7.8, 7.1, 6.4, 8.2, 7.4, 6.9]
        let logs: [WorkoutLog] = info.reversed().enumerated().map { index, entry in
            let mine = (byDate[entry.date] ?? []).sorted { $0.position < $1.position }
            let volume = mine.reduce(0) { total, s in
                total + s.weight * s.reps * (SetStyle.of(s.lift) == .pair ? 2 : 1)
            }
            var records: [String] = []
            for s in mine where s.record && !records.contains(s.lift) { records.append(s.lift) }
            let best = mine.filter(\.record).max { $0.weight < $1.weight }
                ?? mine.max { $0.weight * $0.reps < $1.weight * $1.reps }
            return WorkoutLog(date: entry.date, volume: volume, records: records,
                              sleep: sleeps[index % sleeps.count],
                              topSet: best.map { "\($0.lift) \($0.weight) × \($0.reps)" },
                              finished: entry.date.addingTimeInterval(Double(entry.day.minutes) * 60),
                              name: entry.day.name)
        }
        let built = Built(logs: logs, sets: flagged, drops: drops)
        cache = (dates, built)
        return built
    }
}
