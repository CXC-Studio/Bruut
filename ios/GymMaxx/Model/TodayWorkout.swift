import Foundation

/// Today's workout, worked out in one place, so Home, Train, the Start tab
/// and the widget all show the workout Start opens: the same lifts in the
/// same order with the same sets, reps and weights.
///
/// The rule: a program's day is today's workout only when you chose that
/// program (the `program` key is set, from the program picker) and it's one
/// Bruut runs day by day (Training Max Waves) and your kit fits it (a bar,
/// a rack and a bench). Otherwise it's today's plan: the lifts you saved,
/// on the weights progression opens them on. Never having picked a program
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

        /// The heaviest set's weight, 0 for none.
        var top: Int { sets.map(\.weight).max() ?? 0 }

        /// "3 × 5", or "5, 5, 5+" when the sets differ.
        var scheme: String {
            guard let first = sets.first else { return lift.target }
            if sets.allSatisfy({ $0.reps == first.reps && !$0.allOut }) { return "\(sets.count) × \(first.reps)" }
            return sets.map { $0.allOut ? "\($0.reps)+" : "\($0.reps)" }.joined(separator: ", ")
        }

        /// The lift as the boards draw it: these sets, the last set's reps
        /// and the top weight.
        var shown: Lift {
            lift.programmed(id: lift.id, name: lift.name, sets: sets.count, reps: sets.last?.reps ?? lift.reps,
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

    var isProgramDay: Bool { source == .programDay }
    /// The plan can be edited (Train's Edit); a program day is the
    /// program's, so it only has its day page.
    var editable: Bool { source == .plan }
    var lifts: [Lift] { items.map(\.lift) }
    var setCount: Int { items.reduce(0) { $0 + $1.sets.count } }

    /// The plan's stand-in name shows as "Today's workout".
    var title: String { name == TodayPlan.defaultName ? "Today's workout" : name }

    /// The program day's top set, the one the day is about.
    var topSet: PlannedSet? { isProgramDay ? items.first?.sets.last : nil }

    // MARK: The rule

    /// Today's workout from what's chosen and what's planned. `program` is
    /// the program you chose (nil for My plan), `kitFits` whether you have
    /// a bar, rack and bench, `base` the day's lift as the app knows it
    /// (nil when the library has no such lift).
    static func resolve(program: TrainingProgram?, kitFits: Bool, wave: Wave, base: (MainLift) -> Lift?,
                        planName: String, plan: [Item]) -> TodayWorkout {
        let lift = MainLift.allCases[min(3, max(0, wave.day))]
        guard let program, program.kind == .waves, kitFits, let b = base(lift) else {
            return TodayWorkout(source: .plan, name: planName, program: nil, week: nil, day: nil, deload: false,
                                items: plan, readiness: .green, comeback: 0)
        }
        let week = min(3, max(0, wave.week))
        let scale = (1...99).contains(wave.comeback) ? Double(wave.comeback) / 100 : 1
        let main = ProgramMath.day(ProgramMath.waveWeek(week), tm: wave.trainingMax, readiness: wave.readiness).map {
            PlannedSet(weight: ProgramMath.round(Double($0.weight) * scale), reps: $0.reps, allOut: $0.allOut)
        }
        let extra = ProgramMath.bigVolume(tm: wave.trainingMax, readiness: wave.readiness)
        let mainLift = b.programmed(id: b.id, name: b.name, sets: main.count, reps: main.last?.reps ?? 5,
                                    today: main.last?.weight ?? 0, rest: 180)
        let volumeLift = b.programmed(id: "\(b.id)-volume", name: "\(b.name), volume", sets: extra.sets,
                                      reps: extra.reps, today: extra.weight, rest: 90, keepsRecords: false)
        let volume = Array(repeating: PlannedSet(weight: extra.weight, reps: extra.reps), count: extra.sets)
        return TodayWorkout(source: .programDay, name: "\(lift.rawValue) day", program: program.name,
                            week: week, day: wave.day, deload: week == 3,
                            items: [Item(lift: mainLift, sets: main), Item(lift: volumeLift, sets: volume)],
                            readiness: wave.readiness, comeback: wave.comeback)
    }

    // MARK: From the app

    /// The program you chose in the picker. Missing means My plan.
    static let programKey = "program"
    /// Set by Welcome back: the first day after a break runs at 80 to 100%.
    static let comebackKey = "comebackPercent"

    static var chosenProgram: TrainingProgram? {
        guard let name = UserDefaults.standard.string(forKey: programKey), !name.isEmpty else { return nil }
        return TrainingProgram.named(name)
    }

    /// A program Bruut runs day by day is chosen (whether or not the kit fits).
    static var programChosen: Bool { chosenProgram?.kind == .waves }

    /// The day's lift for a program day: the demo's lift (it keeps the
    /// shape the logger knows), else the library's.
    static func baseLift(_ lift: MainLift) -> Lift? {
        if let known = Mock.lifts.first(where: { $0.name == lift.exercise }) { return known }
        guard let e = ExerciseLibrary.named(lift.exercise) else { return nil }
        return Lift.planned(e, scheme: "3 × 5", weight: nil)
    }

    /// Today's workout from the app's settings and today's plan.
    /// `readiness` and `comeback` override the day's (the day page's "As
    /// written").
    static func current(plan: [Item], planName: String,
                        readiness: ProgramMath.Readiness? = nil, comeback: Int? = nil) -> TodayWorkout {
        let wave = Wave(week: ProgramState.week, day: ProgramState.day, trainingMax: ProgramState.lift.trainingMax,
                        readiness: readiness ?? ProgramToday.readiness, comeback: comeback ?? ProgramToday.comeback)
        return resolve(program: chosenProgram, kitFits: KitFit.barbellStation, wave: wave, base: { baseLift($0) },
                       planName: planName, plan: plan)
    }
}
