import Foundation

/// Every program's days, by program id. Training Max Waves has none here:
/// it runs on `ProgramState` and `ProgramMath`. Every lift is a library
/// lift by name (`ExerciseLibrary`), which the tests check.
///
/// Barbell programs keep to what a rack and a bench can do, plus dumbbells
/// and bodyweight. Hanging exercises also need a pull-up station. The
/// dumbbell programs use dumbbells, push-ups and, where you have one, a
/// bench; each bench lift names a floor stand-in for when you don't.
nonisolated enum ProgramCatalog {
    static func plan(_ id: String) -> ProgramPlan? { plans[id] }

    static let plans: [String: ProgramPlan] = [
        "powerUL": powerUpperLower,
        "tiered": tiered,
        "novice": novice,
        "ppl": pushPullLegs,
        "meso": hypertrophyBlock,
        "volumeTM": volumeTM,
        "weeklyVI": weeklyVI,
        "dbFull": dumbbellFullBody,
        "dbUL": dumbbellUpperLower,
        "dbPPL": dumbbellPushPullLegs,
    ]

    // MARK: Slot shorthand

    /// A rep range, run by double progression.
    private static func r(_ lift: String, _ sets: Int, _ low: Int, _ high: Int, rest: Int, alt: String? = nil,
                          pair: Int? = nil) -> ProgramSlot {
        ProgramSlot(lift: lift, sets: sets, scheme: .range(low: low, high: high), rest: rest, alt: alt, pair: pair)
    }

    /// Fixed reps, run linearly.
    private static func f(_ lift: String, _ sets: Int, _ reps: Int, rest: Int, inc: Int) -> ProgramSlot {
        ProgramSlot(lift: lift, sets: sets, scheme: .fixed(reps: reps), rest: rest, inc: inc)
    }

    private static func tier(_ t: Int, _ lift: String, rest: Int, inc: Int) -> ProgramSlot {
        ProgramSlot(lift: lift, sets: t == 1 ? 5 : 3, scheme: .tier(t), rest: rest, inc: inc)
    }

    private static func week(_ lift: String, _ day: ProgramScheme.WeekDay, sets: Int, rest: Int, inc: Int = 5) -> ProgramSlot {
        ProgramSlot(lift: lift, sets: sets, scheme: .week(day), rest: rest, inc: inc)
    }

    private static func ladder(_ lift: String, of: String, _ sets: [LadderSet], rest: Int) -> ProgramSlot {
        ProgramSlot(lift: lift, sets: sets.count, scheme: .ladder(of: of, sets: sets), rest: rest)
    }

    private static func steps(_ list: [(Int, Int)], allOut: Set<Int> = []) -> [LadderSet] {
        list.enumerated().map { i, s in LadderSet(percent: s.0, reps: s.1, allOut: allOut.contains(i)) }
    }

    // MARK: Barbell

    static let powerUpperLower = ProgramPlan(days: [
        ProgramDay(name: "Upper · power", slots: [
            r("Bench Press", 4, 3, 5, rest: 180),
            r("Barbell Row", 4, 3, 5, rest: 180),
            r("Standing OHP", 3, 5, 8, rest: 150),
            r("Pull-Up", 3, 6, 10, rest: 120),
            r("Barbell Curl", 3, 8, 12, rest: 75, pair: 1),
            r("DB Skull Crusher", 3, 8, 12, rest: 75, pair: 1),
        ]),
        ProgramDay(name: "Lower · power", slots: [
            r("Back Squat", 4, 3, 5, rest: 180),
            r("Deadlift", 3, 3, 5, rest: 180),
            r("DB Walking Lunge", 3, 8, 12, rest: 90),
            r("DB Calf Raise", 4, 8, 12, rest: 60),
            r("Hanging Leg Raise", 3, 10, 15, rest: 60),
        ]),
        ProgramDay(name: "Upper · muscle", slots: [
            r("DB Bench Press", 4, 8, 12, rest: 90),
            r("Single-Arm DB Row", 4, 8, 12, rest: 90),
            r("DB Fly", 3, 10, 15, rest: 60),
            r("Lateral Raise", 3, 12, 15, rest: 60, pair: 1),
            r("Rear Delt Fly", 3, 12, 15, rest: 60, pair: 1),
            r("Hammer Curl", 3, 10, 15, rest: 60, pair: 2),
            r("Overhead DB Extension", 3, 10, 15, rest: 60, pair: 2),
        ]),
        ProgramDay(name: "Lower · muscle", slots: [
            r("Front Squat", 3, 8, 12, rest: 150),
            r("Romanian Deadlift", 3, 8, 12, rest: 120),
            r("Bulgarian Split Squat", 3, 8, 12, rest: 90),
            r("DB Hip Thrust", 3, 10, 15, rest: 90),
            r("Single-Leg DB Calf Raise", 3, 10, 15, rest: 60),
        ]),
    ])

    static let tiered = ProgramPlan(days: [
        ProgramDay(name: "Squat and bench", slots: [
            tier(1, "Back Squat", rest: 180, inc: 10),
            tier(2, "Bench Press", rest: 120, inc: 5),
            r("Single-Arm DB Row", 3, 15, 20, rest: 60),
        ]),
        ProgramDay(name: "Press and deadlift", slots: [
            tier(1, "Standing OHP", rest: 180, inc: 5),
            tier(2, "Deadlift", rest: 120, inc: 10),
            r("Bent-Over DB Row", 3, 15, 20, rest: 60),
        ]),
        ProgramDay(name: "Bench and squat", slots: [
            tier(1, "Bench Press", rest: 180, inc: 5),
            tier(2, "Back Squat", rest: 120, inc: 10),
            r("Single-Arm DB Row", 3, 15, 20, rest: 60),
        ]),
        ProgramDay(name: "Deadlift and press", slots: [
            tier(1, "Deadlift", rest: 180, inc: 10),
            tier(2, "Standing OHP", rest: 120, inc: 5),
            r("Bent-Over DB Row", 3, 15, 20, rest: 60),
        ]),
    ])

    // The same six slots, including both squat visits, across two or
    // three days. Older runs keep alternating A and B at either frequency.
    static let novice: ProgramPlan = {
        let squat = f("Back Squat", 2, 5, rest: 180, inc: 5)
        let bench = f("Bench Press", 2, 5, rest: 180, inc: 5)
        let row = f("Barbell Row", 2, 5, rest: 180, inc: 5)
        let press = f("Standing OHP", 2, 5, rest: 180, inc: 5)
        let deadlift = f("Deadlift", 2, 5, rest: 180, inc: 10)
        return ProgramPlan(days: [
            ProgramDay(name: "Workout A · bench", slots: [squat, bench, row]),
            ProgramDay(name: "Workout B · press", slots: [squat, press, deadlift]),
        ], threeDaySplit: [
            ProgramDay(name: "Workout A · bench", slots: [squat, bench]),
            ProgramDay(name: "Workout B · row", slots: [deadlift, row]),
            ProgramDay(name: "Workout C · press", slots: [squat, press]),
        ])
    }()

    static let pushPullLegs = ProgramPlan(days: [
        ProgramDay(name: "Push · bench", slots: [
            f("Bench Press", 5, 5, rest: 180, inc: 5),
            r("Standing OHP", 3, 8, 12, rest: 120),
            r("DB Fly", 3, 8, 12, rest: 75),
            r("Overhead DB Extension", 3, 8, 12, rest: 60, pair: 1),
            r("Lateral Raise", 3, 8, 12, rest: 60, pair: 1),
        ]),
        ProgramDay(name: "Pull · deadlift", slots: [
            f("Deadlift", 1, 5, rest: 180, inc: 10),
            r("Pull-Up", 3, 8, 12, rest: 120),
            r("Single-Arm DB Row", 3, 8, 12, rest: 90),
            r("Rear Delt Fly", 3, 8, 12, rest: 60),
            r("Hammer Curl", 4, 8, 12, rest: 60),
        ]),
        ProgramDay(name: "Legs · squat and RDL", slots: [
            f("Back Squat", 3, 5, rest: 180, inc: 5),
            r("Romanian Deadlift", 3, 8, 12, rest: 120),
            r("Bulgarian Split Squat", 3, 8, 12, rest: 90),
            r("DB Calf Raise", 5, 8, 12, rest: 60),
        ]),
        ProgramDay(name: "Push · press", slots: [
            f("Standing OHP", 5, 5, rest: 180, inc: 5),
            r("Bench Press", 3, 8, 12, rest: 120),
            r("DB Skull Crusher", 3, 8, 12, rest: 60, pair: 1),
            r("Lateral Raise", 3, 8, 12, rest: 60, pair: 1),
        ]),
        ProgramDay(name: "Pull · row", slots: [
            f("Barbell Row", 5, 5, rest: 180, inc: 5),
            r("Chin-Up", 3, 8, 12, rest: 120),
            r("Rear Delt Fly", 3, 8, 12, rest: 60),
            r("DB Curl", 4, 8, 12, rest: 60),
            r("DB Shrug", 3, 8, 12, rest: 60),
        ]),
        ProgramDay(name: "Legs · squat and lunge", slots: [
            f("Back Squat", 3, 5, rest: 180, inc: 5),
            r("DB Walking Lunge", 3, 8, 12, rest: 90),
            r("DB Hip Thrust", 3, 8, 12, rest: 90),
            r("Single-Leg DB Calf Raise", 4, 8, 12, rest: 60),
        ]),
    ])

    /// Five-week blocks: every lift starts at two sets and climbs (see
    /// `ProgramEngine.blockSets`), at most 20 sets a day
    /// (`ProgramEngine.blockDaySets`). A 4-day week leaves out the full-body
    /// day. Build 22: Upper · A's second shoulder press is an incline press,
    /// so chest and shoulders get about the same work.
    static let hypertrophyBlock = ProgramPlan(days: [
        ProgramDay(name: "Upper · A", slots: [
            r("Bench Press", 2, 6, 10, rest: 150),
            r("Barbell Row", 2, 6, 10, rest: 150),
            r("Incline DB Press", 2, 8, 12, rest: 120, alt: "DB Bench Press"),
            r("Pull-Up", 2, 6, 10, rest: 120),
            r("Lateral Raise", 2, 12, 20, rest: 60, pair: 1),
            r("DB Curl", 2, 10, 15, rest: 60, pair: 1),
        ]),
        ProgramDay(name: "Lower · A", slots: [
            r("Back Squat", 2, 6, 10, rest: 180),
            r("Romanian Deadlift", 2, 8, 12, rest: 150),
            r("Bulgarian Split Squat", 2, 10, 15, rest: 90),
            r("DB Calf Raise", 2, 10, 15, rest: 60),
        ]),
        ProgramDay(name: "Upper · B", slots: [
            r("DB Bench Press", 2, 8, 12, rest: 120),
            r("Single-Arm DB Row", 2, 8, 12, rest: 90),
            r("Standing OHP", 2, 6, 10, rest: 150),
            r("Chin-Up", 2, 6, 10, rest: 120),
            r("Rear Delt Fly", 2, 12, 20, rest: 60, pair: 1),
            r("Overhead DB Extension", 2, 10, 15, rest: 60, pair: 1),
        ]),
        ProgramDay(name: "Lower · B", slots: [
            r("Deadlift", 2, 5, 8, rest: 180),
            r("Front Squat", 2, 8, 12, rest: 150),
            r("DB Walking Lunge", 2, 10, 15, rest: 90),
            r("Single-Leg DB Calf Raise", 2, 10, 15, rest: 60),
        ]),
        ProgramDay(name: "Full body", slots: [
            r("DB Fly", 2, 10, 15, rest: 60),
            r("Bent-Over DB Row", 2, 10, 15, rest: 90),
            r("Goblet Squat", 2, 10, 15, rest: 90),
            r("DB Hip Thrust", 2, 10, 15, rest: 90),
            r("Lateral Raise", 2, 12, 20, rest: 60, pair: 1),
            r("Hammer Curl", 2, 10, 15, rest: 60, pair: 1),
        ]),
    ], weeks: 5, trims: true, block: true)

    /// Heavy days climb to an all-out set at 95%; that set moves the max.
    private static let heavy = steps([(75, 5), (85, 3), (95, 1), (90, 3), (85, 3), (80, 3), (75, 5), (70, 5), (65, 5)],
                                     allOut: [2, 8])
    private static let benchVolume = steps([(65, 8), (75, 6), (85, 4), (85, 4), (85, 4), (80, 5), (75, 6), (70, 7), (65, 8)],
                                           allOut: [8])
    private static let second70 = steps([(50, 6), (60, 5), (70, 3), (70, 5), (70, 7), (70, 4), (70, 6), (70, 8)])
    private static let second60 = steps([(40, 6), (50, 5), (60, 3), (60, 5), (60, 7), (60, 4), (60, 6), (60, 8)])
    private static let second55 = steps([(35, 5), (45, 5), (55, 3), (55, 5), (55, 7), (55, 4), (55, 6), (55, 8)])

    static let ladderPercentages = Array(Set((heavy + benchVolume + second70 + second60 + second55).map(\.percent)))

    /// Four heavy days and, on a 5-day week, a bench volume day.
    static let volumeTM = ProgramPlan(days: [
        ProgramDay(name: "Bench · heavy", slots: [
            ladder("Bench Press", of: "Bench Press", heavy, rest: 150),
            ladder("Standing OHP", of: "Standing OHP", second70, rest: 90),
            r("Barbell Row", 3, 8, 12, rest: 90),
        ]),
        ProgramDay(name: "Squat · heavy", slots: [
            ladder("Back Squat", of: "Back Squat", heavy, rest: 180),
            ladder("Deadlift", of: "Deadlift", second70, rest: 120),
            r("Hanging Leg Raise", 3, 10, 15, rest: 60),
        ]),
        ProgramDay(name: "Press · heavy", slots: [
            ladder("Standing OHP", of: "Standing OHP", heavy, rest: 150),
            ladder("Close-Grip Bench", of: "Bench Press", second60, rest: 90),
            r("Pull-Up", 3, 6, 10, rest: 90),
        ]),
        ProgramDay(name: "Deadlift · heavy", slots: [
            ladder("Deadlift", of: "Deadlift", heavy, rest: 180),
            ladder("Front Squat", of: "Back Squat", second55, rest: 120),
            r("Barbell Row", 3, 8, 12, rest: 90),
        ]),
        ProgramDay(name: "Bench · volume", slots: [
            ladder("Bench Press", of: "Bench Press", benchVolume, rest: 120),
            ladder("Close-Grip Bench", of: "Bench Press", second60, rest: 90),
            r("Chin-Up", 3, 6, 10, rest: 90),
        ]),
    ], trims: true)

    /// Monday's volume and Wednesday's light day both work from Friday's record.
    static let weeklyVI = ProgramPlan(days: [
        ProgramDay(name: "Volume day", slots: [
            week("Back Squat", .volume, sets: 5, rest: 180),
            week("Bench Press", .volume, sets: 5, rest: 180),
            week("Deadlift", .record, sets: 1, rest: 180, inc: 10),
        ]),
        ProgramDay(name: "Light day", slots: [
            week("Back Squat", .light, sets: 2, rest: 150),
            week("Standing OHP", .volume, sets: 3, rest: 150),
            r("Chin-Up", 3, 6, 10, rest: 120),
        ]),
        ProgramDay(name: "Record day", slots: [
            week("Back Squat", .record, sets: 1, rest: 240),
            week("Bench Press", .record, sets: 1, rest: 240),
            week("Standing OHP", .record, sets: 1, rest: 180),
        ]),
    ])

    // MARK: Dumbbells

    /// Three different full-body days: a squat, a press, a row and a hinge
    /// each day, then two small lifts as a superset. About 9 to 12 hard
    /// sets per muscle a week.
    static let dumbbellFullBody = ProgramPlan(days: [
        ProgramDay(name: "Full body · A", slots: [
            r("Goblet Squat", 3, 8, 12, rest: 120),
            r("DB Bench Press", 3, 8, 12, rest: 120, alt: "DB Floor Press"),
            r("Single-Arm DB Row", 3, 8, 12, rest: 90, alt: "Bent-Over DB Row"),
            r("DB Romanian Deadlift", 3, 8, 12, rest: 120),
            r("Lateral Raise", 3, 12, 15, rest: 60, pair: 1),
            r("DB Curl", 3, 10, 15, rest: 60, pair: 1),
        ]),
        ProgramDay(name: "Full body · B", slots: [
            r("Bulgarian Split Squat", 3, 8, 12, rest: 90, alt: "DB Reverse Lunge"),
            r("Seated DB Press", 3, 8, 12, rest: 120, alt: "Standing DB Press"),
            r("Chest-Supported DB Row", 3, 8, 12, rest: 90, alt: "Bent-Over DB Row"),
            r("Push-Up", 3, 8, 15, rest: 60),
            r("DB Hip Thrust", 3, 10, 15, rest: 90, alt: "Single-Leg DB RDL"),
            r("Overhead DB Extension", 2, 10, 15, rest: 60, pair: 1),
            r("Hammer Curl", 2, 10, 15, rest: 60, pair: 1),
        ]),
        ProgramDay(name: "Full body · C", slots: [
            r("Goblet Squat", 3, 10, 15, rest: 90),
            r("Incline DB Press", 3, 8, 12, rest: 120, alt: "DB Floor Press"),
            r("Bent-Over DB Row", 3, 8, 12, rest: 90),
            r("Single-Leg DB RDL", 3, 8, 12, rest: 90),
            r("Rear Delt Fly", 3, 12, 15, rest: 60, pair: 1),
            r("DB Calf Raise", 3, 12, 15, rest: 60, pair: 1),
        ]),
    ])

    /// A heavier and a lighter day for each half. About 9 to 13 hard sets
    /// per muscle a week.
    static let dumbbellUpperLower = ProgramPlan(days: [
        ProgramDay(name: "Upper · strength", slots: [
            r("DB Bench Press", 4, 6, 10, rest: 150, alt: "DB Floor Press"),
            r("Single-Arm DB Row", 4, 6, 10, rest: 120, alt: "Bent-Over DB Row"),
            r("Seated DB Press", 3, 8, 12, rest: 120, alt: "Standing DB Press"),
            r("DB Pullover", 2, 10, 15, rest: 75, alt: "Renegade Row"),
            r("Hammer Curl", 3, 8, 12, rest: 75, pair: 1),
            r("DB Skull Crusher", 3, 8, 12, rest: 75, alt: "Overhead DB Extension", pair: 1),
        ]),
        ProgramDay(name: "Lower · strength", slots: [
            r("Goblet Squat", 4, 8, 12, rest: 120),
            r("DB Romanian Deadlift", 4, 6, 10, rest: 120),
            r("Bulgarian Split Squat", 3, 8, 12, rest: 90, alt: "DB Reverse Lunge"),
            r("DB Calf Raise", 4, 10, 15, rest: 60),
        ]),
        ProgramDay(name: "Upper · volume", slots: [
            r("Incline DB Press", 3, 10, 15, rest: 90, alt: "Push-Up"),
            r("Chest-Supported DB Row", 4, 10, 15, rest: 90, alt: "Bent-Over DB Row"),
            r("DB Fly", 2, 12, 15, rest: 60, alt: "DB Floor Press"),
            r("Lateral Raise", 3, 12, 20, rest: 60, pair: 1),
            r("Rear Delt Fly", 3, 12, 20, rest: 60, pair: 1),
            r("DB Curl", 3, 10, 15, rest: 60, pair: 2),
            r("Overhead DB Extension", 3, 10, 15, rest: 60, pair: 2),
        ]),
        ProgramDay(name: "Lower · volume", slots: [
            r("DB Reverse Lunge", 3, 10, 12, rest: 90),
            r("Single-Leg DB RDL", 3, 10, 12, rest: 90),
            r("DB Hip Thrust", 3, 10, 15, rest: 90, alt: "DB Sumo Squat"),
            r("Goblet Squat", 3, 12, 15, rest: 90),
            r("Single-Leg DB Calf Raise", 3, 12, 15, rest: 60),
        ]),
    ])

    /// Push, pull and legs twice a week: a heavier and a higher-rep day of
    /// each. About 12 to 14 hard sets per muscle a week.
    static let dumbbellPushPullLegs = ProgramPlan(days: [
        ProgramDay(name: "Push · heavy", slots: [
            r("DB Bench Press", 4, 6, 10, rest: 150, alt: "DB Floor Press"),
            r("Seated DB Press", 3, 8, 12, rest: 120, alt: "Standing DB Press"),
            r("DB Fly", 3, 10, 15, rest: 75, alt: "Push-Up"),
            r("Lateral Raise", 3, 12, 20, rest: 60, pair: 1),
            r("Overhead DB Extension", 3, 10, 15, rest: 60, pair: 1),
        ]),
        ProgramDay(name: "Pull · heavy", slots: [
            r("Single-Arm DB Row", 4, 6, 10, rest: 120, alt: "Kroc Row"),
            r("Bent-Over DB Row", 3, 8, 12, rest: 90),
            r("Rear Delt Fly", 3, 12, 20, rest: 60, pair: 1),
            r("DB Shrug", 3, 10, 15, rest: 60, pair: 1),
            r("Hammer Curl", 3, 8, 12, rest: 60),
        ]),
        ProgramDay(name: "Legs · squat", slots: [
            r("Goblet Squat", 4, 8, 12, rest: 120),
            r("DB Romanian Deadlift", 4, 8, 12, rest: 120),
            r("Bulgarian Split Squat", 3, 8, 12, rest: 90, alt: "DB Reverse Lunge"),
            r("DB Calf Raise", 4, 10, 15, rest: 60),
        ]),
        ProgramDay(name: "Push · volume", slots: [
            r("Incline DB Press", 4, 8, 12, rest: 120, alt: "DB Floor Press"),
            r("Arnold Press", 3, 10, 15, rest: 90),
            r("Push-Up", 3, 10, 20, rest: 60),
            r("Lateral Raise", 3, 12, 20, rest: 60, pair: 1),
            r("DB Skull Crusher", 3, 10, 15, rest: 60, alt: "DB Kickback", pair: 1),
        ]),
        ProgramDay(name: "Pull · volume", slots: [
            r("Chest-Supported DB Row", 4, 10, 15, rest: 90, alt: "Bent-Over DB Row"),
            r("DB Pullover", 3, 10, 15, rest: 75, alt: "Renegade Row"),
            r("Rear Delt Fly", 3, 12, 20, rest: 60),
            r("Incline DB Curl", 3, 10, 15, rest: 60, alt: "DB Curl"),
        ]),
        ProgramDay(name: "Legs · hinge", slots: [
            r("Single-Leg DB RDL", 3, 8, 12, rest: 90),
            r("DB Reverse Lunge", 3, 10, 12, rest: 90),
            r("DB Hip Thrust", 4, 10, 15, rest: 90, alt: "DB Sumo Squat"),
            r("Goblet Squat", 3, 12, 15, rest: 90),
            r("Single-Leg DB Calf Raise", 3, 12, 15, rest: 60),
        ]),
    ])
}
