import Foundation

/// Today's workout, worked out in one place, so Home, its workout page
/// and the widget all show the workout Start opens: the same lifts in the
/// same order with the same sets, reps and weights.
///
/// The rule: a program's day is today's workout only when you chose that
/// program (the `program` key is set, from the program picker) and your kit
/// fits it (a bar, a rack and a bench for the barbell programs; dumbbell
/// programs need dumbbells, with floor alternatives). Training Max Waves runs on its own maths
/// (`ProgramState`); every other program runs from its days
/// (`ProgramEngine`). Otherwise it's today's plan: the lifts you saved, on
/// the weights progression opens them on. Never having picked a program
/// means My plan, not a program by default, so the workout an existing
/// user has been starting from the Start tab doesn't change under them.
///
/// `resolve` is pure; `current` reads the app's settings and hands them in.
struct TodayWorkout {
    enum Source: Equatable { case plan, programDay }

    /// One planned set.
    struct PlannedSet: Equatable {
        let weight: Int
        let reps: Int
        /// As many good reps as you can (the waves' last set).
        var allOut = false
    }

    /// One lift and the sets Start opens it on.
    struct Item {
        let lift: Lift
        let sets: [PlannedSet]

        /// A ladder can have several sets tied at the heaviest load.
        /// Keep the designated test set even when the bar is empty.
        var topSetIndex: Int? = nil

        /// The heaviest set's weight, 0 for none.
        var top: Int { sets.map(\.weight).max() ?? 0 }

        /// "3 × 5", or "5, 5, 5+" when the sets differ.
        var scheme: String {
            guard let first = sets.first else { return lift.target }
            if sets.allSatisfy({ $0.reps == first.reps && !$0.allOut }) { return "\(sets.count) × \(first.reps)" }
            return sets.map { $0.allOut ? "\($0.reps)+" : "\($0.reps)" }.joined(separator: ", ")
        }

        /// Keep reps with their load. Without a designated top set, last wins ties.
        var topRow: PlannedSet? {
            let peak = top
            if let topSetIndex, sets.indices.contains(topSetIndex), sets[topSetIndex].weight == peak {
                return sets[topSetIndex]
            }
            return sets.last { $0.weight == peak }
        }
        var shown: Lift {
            lift.programmed(id: lift.id, name: lift.name, sets: sets.count, reps: topRow?.reps ?? lift.reps,
                            today: top, rest: lift.restSeconds, keepsRecords: lift.keepsRecords)
        }
    }

    /// The waves' place and numbers, for a program day.
    struct Wave {
        /// Week of the wave, 0 to 3 (3 is the lighter week).
        var week: Int
        /// Day of the week's four, 0 to 3: squat, bench, deadlift, press.
        var day: Int
        /// The training max of the day's lift.
        var trainingMax: Int
        var readiness: ProgramMath.Readiness
        /// Welcome back's percent for the first day after a break, 0 for none.
        var comeback: Int
        /// The empty bar, in pounds: no set goes under it. 0 for none.
        var bar: Int = 0
    }

    let source: Source
    /// "Bench day", or the plan's name.
    let name: String
    /// The program's name on a program day, else nil.
    let program: String?
    /// On a program day: the week (0 to 3) and the day (0 to 3).
    let week: Int?
    let day: Int?
    /// A lighter (deload) week of the program.
    let deload: Bool
    let items: [Item]
    /// The waves' readiness and comeback, on a program day.
    let readiness: ProgramMath.Readiness
    let comeback: Int
    /// The program's block length in weeks: 4 for the waves, 5 for a
    /// hypertrophy block, nil for a program that runs on (or no program).
    var weeks: Int? = nil
    /// The block, from 1, for a program with a length. Nil otherwise.
    var cycle: Int? = nil
    /// Days in the program's rotation, on a program day.
    var dayCount: Int? = nil
    /// One line about the day, like "Leave 2 reps in the tank".
    var note: String? = nil
    /// The day's supersets (first lift id to second) and the rest after both.
    var pairs: [String: String] = [:]
    var pairRest: [String: Int] = [:]
    /// On a day `ProgramEngine` built: what it asked of each lift, kept
    /// when Start opens it so finishing can move the program on.
    var open: OpenDay? = nil

    var isProgramDay: Bool { source == .programDay }
    /// A program day built from the program's own days (every program but the waves).
    var ownDays: Bool { isProgramDay && open != nil }
    /// A Training Max Waves day, with its day page.
    var isWaves: Bool { isProgramDay && open == nil }
    /// The plan can be edited (Edit on the workout's page), and so can a program's day
    /// built from its days (the change keeps for that day). A waves day is
    /// the waves', so it only has its day page.
    var editable: Bool { source == .plan || ownDays }

    /// "Week 2 of 4", or "Week 3" for a program with no fixed length. Nil off a program.
    var weekText: String? {
        guard isProgramDay, let week else { return nil }
        return weeks.map { "Week \(week + 1) of \($0)" } ?? "Week \(week + 1)"
    }
    var lifts: [Lift] { items.map(\.lift) }
    var setCount: Int { items.reduce(0) { $0 + $1.sets.count } }

    /// The plan's stand-in name shows as "Today's workout".
    var title: String { name == TodayPlan.defaultName ? "Today's workout" : name }

    /// The waves day's top set, the one the day is about.
    var topSet: PlannedSet? { isWaves ? items.first?.sets.last : nil }

    // MARK: The rule

    /// Today's workout from what's chosen and what's planned. `program` is
    /// the program you chose (nil for My plan), `kitFits` whether you have
    /// a bar, rack and bench, `base` the day's lift as the app knows it
    /// (nil when the library has no such lift). `days` builds the day of a
    /// program that runs from its days; by default its day 1 with nothing
    /// logged.
    static func resolve(program: TrainingProgram?, kitFits: Bool, wave: Wave, base: (MainLift) -> Lift?,
                        planName: String, plan: [Item],
                        days: (TrainingProgram) -> ProgramDayPlan? = { ProgramEngine.preview($0) }) -> TodayWorkout {
        let mine = TodayWorkout(source: .plan, name: planName, program: nil, week: nil, day: nil, deload: false,
                                items: plan, readiness: .green, comeback: 0)
        guard let program, kitFits else { return mine }
        guard program.kind == .waves else {
            guard let d = days(program), !d.items.isEmpty else { return mine }
            return TodayWorkout(source: .programDay, name: d.name, program: program.name, week: d.cursor.week,
                                day: d.cursor.day, deload: d.deload, items: d.items, readiness: d.readiness, comeback: d.comeback,
                                weeks: d.cursor.weeks, cycle: d.cursor.weeks == nil ? nil : d.cursor.cycle,
                                dayCount: d.cursor.dayCount, note: d.note, pairs: d.pairs, pairRest: d.pairRest, open: d.open)
        }
        // A lighter prior bar can put the return ceiling below today's
        // empty bar. Never raise that ceiling to construct a Waves day.
        if (1...100).contains(wave.comeback), wave.trainingMax < wave.bar { return mine }
        let lift = MainLift.allCases[min(3, max(0, wave.day))]
        guard let b = base(lift) else { return mine }
        let week = min(3, max(0, wave.week))
        let main = ProgramMath.day(ProgramMath.waveWeek(week), tm: wave.trainingMax, readiness: wave.readiness,
                                   bar: wave.bar, comeback: wave.comeback, plates: Loading.plates).map {
            PlannedSet(weight: $0.weight, reps: $0.reps, allOut: $0.allOut)
        }
        let extra = ProgramMath.bigVolume(tm: wave.trainingMax, readiness: wave.readiness, bar: wave.bar, comeback: wave.comeback, plates: Loading.plates)
        let mainLift = b.programmed(id: b.id, name: b.name, sets: main.count, reps: main.last?.reps ?? 5,
                                    today: main.last?.weight ?? 0, rest: 180)
        let volumeLift = b.programmed(id: "\(b.id)-volume", name: "\(b.name), volume", sets: extra.sets,
                                      reps: extra.reps, today: extra.weight, rest: 90, keepsRecords: false)
        let volume = Array(repeating: PlannedSet(weight: extra.weight, reps: extra.reps), count: extra.sets)
        return TodayWorkout(source: .programDay, name: "\(lift.rawValue) day", program: program.name,
                            week: week, day: wave.day, deload: week == 3,
                            items: [Item(lift: mainLift, sets: main), Item(lift: volumeLift, sets: volume)],
                            readiness: wave.readiness, comeback: wave.comeback, weeks: 4, dayCount: 4)
    }

    /// The waves' place `k` workouts on from (week, day): four days a week,
    /// the week wrapping after the lighter one.
    static func wavesAhead(week: Int, day: Int, by k: Int) -> (week: Int, day: Int) {
        let total = max(0, day) + max(0, k)
        return ((max(0, week) + total / 4) % 4, total % 4)
    }

    /// A program day built from the program's days, as `resolve` makes it.
    static func programDay(_ d: ProgramDayPlan, program: TrainingProgram) -> TodayWorkout {
        TodayWorkout(source: .programDay, name: d.name, program: program.name, week: d.cursor.week,
                     day: d.cursor.day, deload: d.deload, items: d.items, readiness: d.readiness, comeback: d.comeback,
                     weeks: d.cursor.weeks, cycle: d.cursor.weeks == nil ? nil : d.cursor.cycle,
                     dayCount: d.cursor.dayCount, note: d.note, pairs: d.pairs, pairRest: d.pairRest, open: d.open)
    }

    /// The program's workout `k` after the one Start opens next (`k` from
    /// 1): the waves' day `k` on, at today's training maxes, or the day a
    /// program built from its days reaches `k` workouts on. Nil with no
    /// program, a kit that doesn't fit it, or a day it can't build.
    static func ahead(_ k: Int) -> TodayWorkout? {
        guard k > 0, let program = chosenProgram, KitFit.fits(program) else { return nil }
        guard program.kind == .waves else {
            guard let d = ProgramEngine.ahead(program, by: k), !d.items.isEmpty else { return nil }
            return programDay(d, program: program)
        }
        let place = wavesAhead(week: ProgramState.week, day: ProgramState.day, by: k)
        let lift = MainLift.allCases[min(3, max(0, place.day))]
        let wave = Wave(week: place.week, day: place.day, trainingMax: lift.trainingMax, readiness: .green, comeback: 0,
                        bar: Loading.barPounds)
        return resolve(program: program, kitFits: true, wave: wave, base: { baseLift($0) }, planName: "", plan: [])
    }

    // MARK: From the app

    /// The program you chose in the picker. Missing means My plan.
    static let programKey = ProgramRun.selectionKey
    /// Set by Welcome back: the first day after a break runs at 80 to 100%.
    static let comebackKey = "comebackPercent"

    static var chosenProgram: TrainingProgram? {
        guard let name = UserDefaults.standard.string(forKey: programKey), !name.isEmpty else { return nil }
        return TrainingProgram.named(name)
    }

    /// A program is chosen (whether or not the kit fits). Every program
    /// now runs day by day.
    static var programChosen: Bool { chosenProgram != nil }

    /// The day's lift for a waves day: the library's, with only what this
    /// phone logged (last time, best, est. max). The screenshot walk
    /// (-uiTesting) uses the demo lifter's; a real account never sees its
    /// bests.
    static func baseLift(_ lift: MainLift) -> Lift? {
        if Motion.uiTesting, let known = Mock.lifts.first(where: { $0.name == lift.exercise }) { return known }
        guard let e = ExerciseLibrary.named(lift.exercise) else { return nil }
        return LiftHistory.apply(Lift.planned(e, scheme: "3 × 5", weight: nil, occurrenceID: "\(e.id)-waves"))
    }

    /// Today's workout from the app's settings and today's plan.
    /// The legacy readiness parameter is ignored. A deliberately selected
    /// comeback can still change this session.
    static func current(plan: [Item], planName: String,
                        readiness _: ProgramMath.Readiness? = nil, comeback: Int? = nil) -> TodayWorkout {
        let band = ProgramToday.readiness
        let adjustment = comeback ?? ProgramToday.comeback
        let wave = Wave(week: ProgramState.week, day: ProgramState.day, trainingMax: ProgramToday.trainingMax(comeback: adjustment),
                        readiness: band, comeback: adjustment, bar: Loading.barPounds)
        let program = chosenProgram
        return resolve(program: program, kitFits: program.map { KitFit.fits($0) } ?? KitFit.barbellStation, wave: wave,
                       base: { baseLift($0) }, planName: planName, plan: plan,
                       days: { ProgramEngine.today($0, readiness: band, comeback: wave.comeback) })
    }
}
