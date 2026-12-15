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
        "novice": novice,
        "ppl": pushPullLegs,
        "meso": hypertrophyBlock,
        "dbFull": dumbbellFullBody,
        "dbUL": dumbbellUpperLower,
        "dbPPL": dumbbellPushPullLegs,
        "fullBody": fullBody,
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

    /// Build 22: a slot that names its lift by kit (`ProgramKitLifts`): the
    /// gym's, a dumbbell kit's, and bands with body weight. `main`: the goal
    /// sets its rep range (`FullBodyRules`). `lift` is the gym's first.
    private static func k(_ gym: [String], _ dumbbells: [String], _ bands: [String], _ sets: Int, _ low: Int, _ high: Int,
                          rest: Int, main: Bool = false, pair: Int? = nil) -> ProgramSlot {
        var slot = ProgramSlot(lift: gym.first ?? dumbbells.first ?? bands.first ?? "", sets: sets,
                               scheme: .range(low: low, high: high), rest: rest, pair: pair)
        slot.kits = ProgramKitLifts(gym: gym, dumbbells: dumbbells, bands: bands)
        slot.profile = main ? .main : nil
        return slot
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

    /// The percentages of the training-max ladders (High-Volume TM, retired
    /// in build 22). A ladder kept in an edited day still checks its steps.
    static let ladderPercentages = Array(Set((heavy + benchVolume + second70 + second60 + second55).map(\.percent)))

    // MARK: Full Body (build 22)

    /// The beginner program for every kit, two or three days (A and B, or A,
    /// B and C). Each slot names its lift for a gym, a dumbbell kit, and
    /// bands with body weight; a body-weight lift climbs its ladder
    /// (`ProgramLadders`). Main lifts take the goal's reps (`FullBodyRules`).
    static let fullBody = ProgramPlan(days: [
        ProgramDay(name: "Full body · A", slots: [
            k(["Leg Press", "Goblet Squat"], ["Goblet Squat"], ["Bodyweight Squat"], 3, 8, 12, rest: 120, main: true),
            k(["Machine Chest Press", "DB Bench Press"], ["DB Bench Press", "DB Floor Press"], ["Incline Push-Up"],
              3, 8, 12, rest: 120, main: true),
            k(["Seated Cable Row", "Single-Arm DB Row"], ["Single-Arm DB Row", "Bent-Over DB Row"], ["Band Row"],
              3, 8, 12, rest: 90, main: true),
            k(["DB Romanian Deadlift"], ["DB Romanian Deadlift"], ["Glute Bridge"], 2, 10, 12, rest: 90),
            k(["Cable Curl", "DB Curl"], ["DB Curl"], ["Band Curl"], 2, 12, 15, rest: 60, pair: 1),
            k(["Tricep Pushdown", "Overhead DB Extension"], ["Overhead DB Extension"], ["Close-Grip Push-Up"],
              2, 12, 15, rest: 60, pair: 1),
        ]),
        ProgramDay(name: "Full body · B", slots: [
            k(["DB Romanian Deadlift"], ["DB Romanian Deadlift"], ["Single-Leg Glute Bridge"], 3, 8, 12, rest: 120, main: true),
            k(["Machine Shoulder Press", "Seated DB Press"], ["Seated DB Press", "Standing DB Press"],
              ["Band Overhead Press", "Pike Push-Up"], 3, 8, 12, rest: 120, main: true),
            k(["Lat Pulldown"], ["Chest-Supported DB Row", "Bent-Over DB Row"], ["Negative Pull-Up", "Band Pulldown"],
              3, 8, 12, rest: 90, main: true),
            k(["DB Reverse Lunge"], ["DB Reverse Lunge"], ["Reverse Lunge"], 2, 8, 12, rest: 90),
            k(["Lateral Raise"], ["Lateral Raise"], ["Band Lateral Raise"], 2, 12, 20, rest: 60, pair: 1),
            k(["Face Pull", "Rear Delt Fly"], ["Rear Delt Fly"], ["Band Pull-Apart"], 2, 12, 20, rest: 60, pair: 1),
        ]),
        ProgramDay(name: "Full body · C", slots: [
            k(["Goblet Squat"], ["Bulgarian Split Squat", "Goblet Squat"], ["Split Squat"], 3, 10, 15, rest: 90),
            k(["Incline DB Press"], ["Incline DB Press", "Incline Push-Up"], ["Incline Push-Up"], 3, 8, 12, rest: 90),
            k(["Machine Row"], ["Bent-Over DB Row"], ["Band Row"], 3, 10, 15, rest: 90),
            k(["DB Hip Thrust"], ["DB Hip Thrust", "Single-Leg DB RDL"], ["Couch Hip Thrust"], 2, 10, 15, rest: 90),
            k(["Machine Calf Raise"], ["DB Calf Raise"], ["Calf Raise"], 2, 12, 20, rest: 45, pair: 1),
            k(["Cable Crunch", "Plank"], ["Plank"], ["Plank"], 2, 12, 20, rest: 45, pair: 1),
        ]),
    ], trims: true)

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

/// Build 22: Full Body's rules for sets and reps (`ProgramEngine.resolved`).
nonisolated enum FullBodyRules {
    /// Body-weight legs and hips: light loads, so more reps.
    static let bodyweightLower = (low: 10, high: 20)
    /// Body-weight upper body: the ladder's range before the next rung.
    static let bodyweightUpper = (low: 6, high: 12)
    /// A timed hold, in seconds, logged in the reps.
    static let holdSeconds = (low: 20, high: 40)
    static let timedLifts: Set<String> = ["Plank"]
    static let holdNote = "Hold for the seconds shown and log the seconds as reps."
    /// The gentle start, chosen by the lifter (not an age gate): this many
    /// sets of this range for the first `gentleWeeks` weeks.
    static let gentleRange = (low: 10, high: 15)
    static let gentleSets = 2
    static let gentleWeeks = 6

    /// A main lift's reps by goal (0 strength, 1 muscle, 2 fat loss,
    /// 3 showing up). Strength 5 to 8, muscle 6 to 12, otherwise 8 to 12.
    static func mainRange(goal: Int) -> (low: Int, high: Int) {
        switch goal {
        case 0: (low: 5, high: 8)
        case 1: (low: 6, high: 12)
        default: (low: 8, high: 12)
        }
    }
}
