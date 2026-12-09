import Foundation

// What the muscle map shows, worked out from the sets you logged: hard sets
// per muscle over the last 7 days (or 4 weeks), and an estimate of where
// each muscle is on recovery. Nothing here is measured by Apple Health or
// anything else; recovery is a rule of thumb applied to your own log.

/// A muscle group on the map. Finer splits that would be unreadable at
/// phone size are merged: glute medius and the hip abductors count as
/// glutes, rhomboids, mid and lower traps and the rotator cuff as mid back,
/// serratus as obliques, brachialis and brachioradialis with the arm groups
/// they sit beside.
nonisolated enum Muscle: String, CaseIterable, Identifiable, Sendable {
    case chest, frontdelts, sidedelts, reardelts, biceps, triceps, forearms
    case abs, obliques, traps, lats, upperback, lowerback, glutes
    case adductors, quads, hamstrings, calves

    var id: String { rawValue }

    var name: String {
        switch self {
        case .chest: "Chest"
        case .frontdelts: "Front delts"
        case .sidedelts: "Side delts"
        case .reardelts: "Rear delts"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .abs: "Abs"
        case .obliques: "Obliques"
        case .traps: "Traps"
        case .lats: "Lats"
        case .upperback: "Mid back"
        case .lowerback: "Lower back"
        case .glutes: "Glutes"
        case .adductors: "Adductors"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .calves: "Calves"
        }
    }

    /// The big groups a week of training should reach. Home's tile names
    /// the ones furthest behind.
    static let major: [Muscle] = [.chest, .lats, .upperback, .sidedelts, .quads, .hamstrings, .glutes]
}

/// The muscles a lift works: each set counts 1 for a primary muscle and
/// 0.5 for a secondary one.
nonisolated struct MuscleTargets: Equatable, Sendable {
    var primary: [Muscle]
    var secondary: [Muscle] = []

    /// How much one set of this lift counts for a muscle: 1, 0.5 or 0.
    func weight(for m: Muscle) -> Double {
        if primary.contains(m) { return 1 }
        if secondary.contains(m) { return 0.5 }
        return 0
    }

    var all: [Muscle] { primary + secondary.filter { !primary.contains($0) } }
}

@MainActor
extension MuscleTargets {
    /// The muscles a logged lift works, looked up in the exercise library.
    /// A program's extra volume sets (", volume") are the same lift. A lift
    /// the library doesn't know works nothing on the map: it's never guessed.
    static func of(lift name: String) -> MuscleTargets? {
        var key = name
        if key.hasSuffix(", volume") { key = String(key.dropLast(", volume".count)) }
        guard let e = ExerciseLibrary.named(key) else { return nil }
        return of(e)
    }

    static func of(_ e: Exercise) -> MuscleTargets {
        // A lift you made counts the muscles you picked for it.
        if e.isCustom, let mine = CustomExercises.with(id: e.id) { return mine.targets }
        return byID[e.id] ?? byPattern(e)
    }

    private typealias T = MuscleTargets

    /// The usual split for a movement pattern.
    private static func byPattern(_ e: Exercise) -> MuscleTargets {
        switch e.pattern {
        case .horizontalPush: T(primary: [.chest], secondary: [.frontdelts, .triceps])
        case .verticalPush: T(primary: [.frontdelts], secondary: [.sidedelts, .triceps])
        case .horizontalPull: T(primary: [.upperback, .lats], secondary: [.reardelts, .biceps])
        case .verticalPull: T(primary: [.lats], secondary: [.biceps, .upperback])
        case .squat: T(primary: [.quads], secondary: [.glutes, .adductors])
        case .hinge: T(primary: [.hamstrings, .glutes], secondary: [.lowerback])
        case .lunge: T(primary: [.quads, .glutes], secondary: [.adductors])
        case .chestIso: T(primary: [.chest], secondary: [.frontdelts])
        case .shoulderIso: T(primary: [.sidedelts])
        case .rearDelt: T(primary: [.reardelts], secondary: [.upperback])
        case .biceps: e.muscle == "Forearms" ? T(primary: [.forearms]) : T(primary: [.biceps], secondary: [.forearms])
        case .triceps: T(primary: [.triceps])
        case .legIso: e.muscle == "Hamstrings" ? T(primary: [.hamstrings]) : T(primary: [.quads])
        case .calves: T(primary: [.calves])
        case .glutes: T(primary: [.glutes], secondary: [.hamstrings])
        case .traps: T(primary: [.traps], secondary: [.forearms])
        case .core: T(primary: [.abs], secondary: [.obliques])
        case .carry: T(primary: [.forearms, .traps], secondary: [.abs, .obliques])
        case .power: T(primary: [.glutes, .hamstrings], secondary: [.quads, .traps])
        }
    }

    /// Lifts that differ from their pattern's usual split.
    private static let byID: [String: MuscleTargets] = [
        "bb-close": T(primary: [.triceps], secondary: [.chest, .frontdelts]),
        "bb-squat": T(primary: [.quads, .glutes], secondary: [.adductors, .lowerback]),
        "bb-front": T(primary: [.quads], secondary: [.glutes, .abs]),
        "bb-dead": T(primary: [.glutes, .hamstrings, .lowerback], secondary: [.quads, .traps, .forearms]),
        "bb-trap": T(primary: [.quads, .glutes], secondary: [.hamstrings, .lowerback, .traps]),
        "bb-row": T(primary: [.upperback, .lats], secondary: [.reardelts, .biceps, .lowerback]),
        "bb-landmine": T(primary: [.frontdelts], secondary: [.chest, .triceps]),
        "db-pullover": T(primary: [.chest, .lats], secondary: [.triceps]),
        "db-arnold": T(primary: [.frontdelts, .sidedelts], secondary: [.triceps]),
        "db-front": T(primary: [.frontdelts]),
        "db-y": T(primary: [.sidedelts], secondary: [.traps]),
        "db-upright": T(primary: [.sidedelts, .traps], secondary: [.biceps]),
        "db-renegade": T(primary: [.lats, .upperback], secondary: [.abs, .triceps]),
        "db-hammer": T(primary: [.biceps, .forearms]),
        "db-zottman": T(primary: [.biceps, .forearms]),
        "db-reverse-lunge": T(primary: [.glutes, .quads], secondary: [.adductors]),
        "db-sumo": T(primary: [.glutes, .adductors], secondary: [.quads]),
        "db-suitcase": T(primary: [.obliques], secondary: [.forearms, .traps, .abs]),
        "db-thruster": T(primary: [.quads, .frontdelts], secondary: [.glutes, .triceps]),
        "db-snatch": T(primary: [.glutes, .hamstrings], secondary: [.traps, .sidedelts, .quads]),
        "db-clean": T(primary: [.glutes, .frontdelts], secondary: [.quads, .hamstrings, .traps, .triceps]),
        "kb-swing": T(primary: [.glutes, .hamstrings], secondary: [.lowerback]),
        "kb-tgu": T(primary: [.abs, .obliques], secondary: [.frontdelts]),
        "kb-carry": T(primary: [.abs], secondary: [.obliques, .forearms]),
        "c-face": T(primary: [.reardelts], secondary: [.upperback, .traps]),
        "c-crunch": T(primary: [.abs], secondary: [.obliques]),
        "m-legpress": T(primary: [.quads], secondary: [.glutes]),
        "m-hack": T(primary: [.quads], secondary: [.glutes]),
        "m-smith": T(primary: [.quads], secondary: [.glutes]),
        "bw-chinup": T(primary: [.lats, .biceps], secondary: [.upperback]),
        "bw-dip": T(primary: [.triceps, .chest], secondary: [.frontdelts]),
        "w-dip": T(primary: [.triceps, .chest], secondary: [.frontdelts]),
        "a-dip": T(primary: [.triceps, .chest], secondary: [.frontdelts]),
        "bw-pistol": T(primary: [.quads, .glutes]),
        "bw-legraise": T(primary: [.abs], secondary: [.obliques]),
    ]
}

/// Where a muscle is on recovery, as estimated from your log. Never a
/// measurement: see `MuscleActivity.recoveryHours(load:)`.
nonisolated enum RecoveryState: Int, Comparable, Sendable {
    case fresh, recovering, recent

    var title: String {
        switch self {
        case .fresh: "Fresh"
        case .recovering: "Recovering"
        case .recent: "Recently worked"
        }
    }

    static func < (a: RecoveryState, b: RecoveryState) -> Bool { a.rawValue < b.rawValue }
}

/// The two windows the map can count over.
nonisolated enum MuscleWindow: Int, CaseIterable, Identifiable, Sendable {
    case week = 7, month = 28

    var id: Int { rawValue }
    var days: Int { rawValue }
    var title: String { self == .week ? "7 days" : "4 weeks" }
}

/// One snapshot of the log as the map reads it.
struct MuscleSummary {
    var window: MuscleWindow
    var now: Date
    /// Weighted hard sets per week: the window's total, divided by 4 for
    /// the 4-week window so the same ramp reads both.
    var setsPerWeek: [Muscle: Double]
    /// The newest set that worked each muscle, at any time.
    var lastTrained: [Muscle: Date]
    var recovery: [Muscle: RecoveryState]
    /// When each muscle that isn't fresh is estimated to be fresh again.
    var freshAt: [Muscle: Date]
    /// False until a set of a lift the library knows has been logged.
    var hasHistory: Bool
    /// Hard sets in the window: every logged set of a lift the library
    /// knows, counted once (not weighted, and not divided for 4 weeks).
    var hardSets: Int = 0
    /// The newest logged set's workout, at any time.
    var lastWorkout: Date? = nil

    func sets(_ m: Muscle) -> Double { setsPerWeek[m] ?? 0 }
    func state(_ m: Muscle) -> RecoveryState { recovery[m] ?? .fresh }

    var week: MuscleWeek { MuscleWeek(sets: setsPerWeek, recovery: recovery) }
}

enum MuscleActivity {
    static let hour: TimeInterval = 3600
    static let day: TimeInterval = 86_400

    /// A set the library can't place, or with no reps, counts for nothing.
    private static func counts(_ s: LoggedSet) -> Bool { s.reps > 0 || (s.repsRight ?? 0) > 0 }

    /// Weighted hard sets per muscle from sets dated in the `days` before
    /// `now`: newer than exactly `days` × 24 hours ago, and not after `now`.
    /// Every logged set is a working set (warm-ups are never logged), so
    /// each counts as a hard set: 1 for a primary muscle, 0.5 for a
    /// secondary one.
    static func setsPerMuscle(_ logged: [LoggedSet], now: Date, days: Int) -> [Muscle: Double] {
        let since = now.addingTimeInterval(-Double(days) * day)
        var out: [Muscle: Double] = [:]
        var cache: [String: MuscleTargets?] = [:]
        for s in logged where s.date > since && s.date <= now && counts(s) {
            let t: MuscleTargets?
            if let hit = cache[s.lift] { t = hit } else { t = MuscleTargets.of(lift: s.lift); cache[s.lift] = t }
            guard let t else { continue }
            for m in t.primary { out[m, default: 0] += 1 }
            for m in t.secondary where !t.primary.contains(m) { out[m, default: 0] += 0.5 }
        }
        return out
    }

    // MARK: Every muscle (the Halftone icon)

    /// The muscles the map paints as trained from per-muscle sets: anything
    /// off the untrained plate, so one secondary half set counts.
    static func trained(_ perMuscle: [Muscle: Double]) -> Set<Muscle> {
        Set(perMuscle.filter { MuscleShade.tone(sets: $0.value) != .untrained }.keys)
    }

    /// The muscles the map's 7-day view shows as trained at `now`.
    static func trained(_ logged: [LoggedSet], now: Date) -> Set<Muscle> {
        trained(setsPerMuscle(logged, now: now, days: MuscleWindow.week.days))
    }

    /// The most muscles the map's 7-day view has ever shown as trained at
    /// once: the window ending at each workout, credited exactly as the map
    /// credits it (`setsPerMuscle`).
    static func mostTrainedInAWeek(_ logged: [LoggedSet]) -> Int {
        let days = MuscleWindow.week.days
        let span = Double(days) * day
        let sorted = logged.sorted { $0.date < $1.date }
        let all = Muscle.allCases.count
        var best = 0
        var lower = 0
        var i = 0
        while i < sorted.count {
            let end = sorted[i].date
            var last = i
            while (last + 1 < sorted.count), (sorted[last + 1].date == end) { last += 1 }
            // Only the sets inside the window ending at this workout.
            while (sorted[lower].date <= end.addingTimeInterval(-span)) { lower += 1 }
            let n = trained(Array(sorted[lower...last]), now: end).count
            best = max(best, n)
            if best >= all { break }
            i = last + 1
        }
        return best
    }

    // MARK: Recovery estimate

    /// How long a muscle takes to come back from its last session, by the
    /// weighted hard sets it took then. A rule of thumb from common
    /// training guidance (fatigue from hard sets mostly clears in one to
    /// three days, longer after more of them), not a measurement:
    /// under 3 sets, 24 hours; 3 to 5.5, 48 hours; 6 or more, 72 hours.
    static func recoveryHours(load: Double) -> Double {
        if load >= 6 { return 72 }
        if load >= 3 { return 48 }
        return 24
    }

    /// Recently worked for the first half of that time, recovering for the
    /// second half, fresh after it. A muscle never trained is fresh.
    static func recoveryState(hoursSince h: Double, load: Double) -> RecoveryState {
        guard load > 0 else { return .fresh }
        let full = recoveryHours(load: load)
        if h < full / 2 { return .recent }
        if h < full { return .recovering }
        return .fresh
    }

    // MARK: Snapshot

    /// Everything the map shows, from a list of logged sets.
    static func summary(of logged: [LoggedSet], now: Date = .now, window: MuscleWindow = .week) -> MuscleSummary {
        var perWeek = setsPerMuscle(logged, now: now, days: window.days)
        if window == .month { perWeek = perWeek.mapValues { $0 / 4 } }

        // Newest set per muscle, then the load of the 24 hours up to it
        // (so two workouts on one day add up).
        var targets: [String: MuscleTargets] = [:]
        var last: [Muscle: Date] = [:]
        var known = false
        for s in logged where s.date <= now && counts(s) {
            if (targets[s.lift] == nil), let t = MuscleTargets.of(lift: s.lift) { targets[s.lift] = t }
            guard let t = targets[s.lift] else { continue }
            known = true
            for m in t.all where (last[m] ?? .distantPast) < s.date { last[m] = s.date }
        }
        var recovery: [Muscle: RecoveryState] = [:]
        var freshAt: [Muscle: Date] = [:]
        for (m, newest) in last {
            let from = newest.addingTimeInterval(-day)
            var load = 0.0
            for s in logged where s.date >= from && s.date <= newest && counts(s) {
                load += targets[s.lift]?.weight(for: m) ?? 0
            }
            let state = recoveryState(hoursSince: now.timeIntervalSince(newest) / hour, load: load)
            if state != .fresh {
                recovery[m] = state
                freshAt[m] = newest.addingTimeInterval(recoveryHours(load: load) * hour)
            }
        }
        let since = now.addingTimeInterval(-Double(window.days) * day)
        var hard = 0
        var newestWorkout: Date?
        for s in logged where (s.date <= now) && counts(s) {
            if (newestWorkout ?? .distantPast) < s.date { newestWorkout = s.date }
            if (s.date > since), (targets[s.lift] != nil) { hard += 1 }
        }
        return MuscleSummary(window: window, now: now, setsPerWeek: perWeek, lastTrained: last, recovery: recovery,
                             freshAt: freshAt, hasHistory: known, hardSets: hard, lastWorkout: newestWorkout)
    }

    /// Whole calendar days from `date` to `now`: 0 the same day, 1 the next.
    static func daysSince(_ date: Date, now: Date) -> Int {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: now)).day ?? 0
        return max(0, days)
    }

    // MARK: Detail

    /// One lift's part in a muscle's window: its sets, newest workout first.
    struct LiftLine: Identifiable {
        let lift: String
        /// True when the muscle is one the lift mainly works.
        let primary: Bool
        let sets: [LoggedSet]
        var id: String { lift }
    }

    /// The lifts that worked `muscle` in the window, the most sets first.
    static func lifts(for muscle: Muscle, in logged: [LoggedSet], now: Date, days: Int) -> [LiftLine] {
        let since = now.addingTimeInterval(-Double(days) * day)
        var byLift: [String: [LoggedSet]] = [:]
        var role: [String: Bool] = [:]
        for s in logged where s.date > since && s.date <= now && counts(s) {
            guard let t = MuscleTargets.of(lift: s.lift) else { continue }
            let w = t.weight(for: muscle)
            guard w > 0 else { continue }
            byLift[s.lift, default: []].append(s)
            role[s.lift] = w == 1
        }
        return byLift.map { name, sets in
            LiftLine(lift: name, primary: role[name] ?? false,
                     sets: sets.sorted { $0.date == $1.date ? $0.position < $1.position : $0.date > $1.date })
        }
        .sorted { $0.sets.count == $1.sets.count ? $0.lift < $1.lift : $0.sets.count > $1.sets.count }
    }

    // MARK: Source

    /// The sets the map reads: everything saved on this phone plus the sets
    /// ticked in the workout under way, so the map moves as you train. UI
    /// tests read a fixed demo week instead (LiftHistory is empty there).
    static func loggedSets(session: WorkoutSession?, now: Date = .now) -> [LoggedSet] {
        // The walk's day one (nothing logged) has no week of sets either.
        if Motion.uiTesting { return TrainingLog.logs.isEmpty ? [] : demo(now: now) }
        var all = LiftHistory.all
        if let session, session.isActive, (session.finishedAt == nil) {
            let began = session.startedAt ?? now
            for lift in session.lifts {
                for (i, s) in (session.sets[lift.id] ?? []).enumerated() where s.done {
                    all.append(LoggedSet(lift: lift.name, date: began, position: i, weight: s.weight, reps: s.reps,
                                         repsRight: s.repsRight, rpe: s.rpe, record: s.isRecord))
                }
            }
        }
        return all
    }

    /// UI tests only: a push, legs, pull and upper week with a heavy leg
    /// day two days ago, so every state of the map shows up.
    static func demo(now: Date) -> [LoggedSet] {
        let plan: [(daysAgo: Double, lifts: [(String, Int, Int, Int)])] = [
            (1, [("Bench Press", 4, 225, 6), ("Incline DB Press", 3, 80, 10), ("Cable Fly", 3, 35, 12),
                 ("Seated OHP", 3, 140, 8), ("Lateral Raise", 3, 20, 15), ("Tricep Pushdown", 3, 65, 12)]),
            (2, [("Back Squat", 5, 275, 5), ("Leg Press", 4, 360, 10), ("Hack Squat", 4, 180, 10), ("Leg Extension", 5, 110, 12),
                 ("Bulgarian Split Squat", 3, 40, 8), ("Romanian Deadlift", 3, 205, 8), ("Machine Calf Raise", 4, 160, 12)]),
            (4, [("Pull-Up", 4, 0, 8), ("Barbell Row", 4, 185, 8), ("Seated Cable Row", 3, 140, 10), ("Face Pull", 3, 50, 15),
                 ("DB Curl", 3, 30, 10), ("Hammer Curl", 2, 30, 12)]),
            (6, [("DB Bench Press", 3, 75, 10), ("Chest-Supported DB Row", 3, 60, 10), ("Arnold Press", 3, 40, 10)]),
        ]
        var out: [LoggedSet] = []
        for day in plan {
            let date = now.addingTimeInterval(-day.daysAgo * Self.day)
            var position = 0
            for (lift, sets, weight, reps) in day.lifts {
                for _ in 0..<sets {
                    out.append(LoggedSet(lift: lift, date: date, position: position, weight: weight, reps: reps,
                                         repsRight: lift == "Bulgarian Split Squat" ? reps : nil, rpe: nil, record: false))
                    position += 1
                }
            }
        }
        return out
    }
}
