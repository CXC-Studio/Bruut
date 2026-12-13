import Foundation
import os

/// A lift you made yourself: its name, the kit it's done with, the muscles
/// it works (one or more primary, any secondary) and whether it's one arm
/// or leg at a time. It works everywhere a library lift does (the logger,
/// plans, records, the lift page and charts, the muscle map, export) by
/// becoming an `Exercise` (`exercise`). Kept on the phone, as many as you
/// like.
///
/// "Weighted" and "bodyweight" are kits here, as in the library: plain
/// bodyweight logs reps only; weighted bodyweight logs the weight added;
/// assisted logs the help. Timed lifts (planks, carries for time) aren't
/// something the logger records, so they can't be made.
nonisolated struct CustomExercise: Codable, Hashable, Sendable, Identifiable {
    /// "custom-" and a UUID: never a library id.
    var id: String
    var name: String
    /// `Equipment.rawValue`: "Barbell", "Dumbbells", "Bodyweight", "Weighted"…
    var kit: String
    /// `Muscle.rawValue`s it works most; at least one.
    var primary: [String]
    /// `Muscle.rawValue`s it works some.
    var secondary: [String] = []
    /// One arm or leg at a time: logs left and right.
    var unilateral: Bool = false
    /// Dumbbells or bells held at once: two for a pair, one for a goblet.
    var hands: Int = 2
    var created: Date = .now

    static func newID() -> String { "custom-" + UUID().uuidString.lowercased() }

    @MainActor var equipment: Equipment { Equipment(kit: kit) }
    var primaryMuscles: [Muscle] { primary.compactMap(Muscle.init(rawValue:)) }
    var secondaryMuscles: [Muscle] { secondary.compactMap(Muscle.init(rawValue:)).filter { !primaryMuscles.contains($0) } }

    /// The library's word for its first muscle: "Chest", "Back", "Shoulders".
    var group: String { CustomExercise.group(primaryMuscles.first ?? .chest) }

    /// The movement pattern its first muscle stands for, which sets its
    /// default reps, rest, and how a program moves it.
    @MainActor var pattern: Exercise.Pattern { CustomExercise.pattern(primaryMuscles.first ?? .chest) }

    /// The lift as the library knows lifts.
    @MainActor var exercise: Exercise {
        var e = Exercise(id: id, name: name, equipment: equipment, muscle: group, pattern: pattern,
                         hands: equipment == .dumbbell || equipment == .kettlebell ? max(1, min(2, hands)) : 2,
                         unilateral: unilateral)
        e.isCustom = true
        return e
    }

    /// What the muscle map counts for it: its own muscles, never a guess.
    var targets: MuscleTargets {
        MuscleTargets(primary: primaryMuscles.isEmpty ? [.chest] : primaryMuscles, secondary: secondaryMuscles)
    }

    static func group(_ m: Muscle) -> String {
        switch m {
        case .chest: "Chest"
        case .frontdelts, .sidedelts, .reardelts: "Shoulders"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .abs, .obliques: "Core"
        case .traps: "Traps"
        case .lats, .upperback, .lowerback: "Back"
        case .glutes, .adductors: "Glutes"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .calves: "Calves"
        }
    }

    @MainActor static func pattern(_ m: Muscle) -> Exercise.Pattern {
        switch m {
        case .chest: .horizontalPush
        case .frontdelts: .verticalPush
        case .sidedelts: .shoulderIso
        case .reardelts: .rearDelt
        case .biceps, .forearms: .biceps
        case .triceps: .triceps
        case .abs, .obliques: .core
        case .traps: .traps
        case .lats: .verticalPull
        case .upperback: .horizontalPull
        case .lowerback, .hamstrings: .hinge
        case .glutes: .glutes
        case .adductors: .legIso
        case .quads: .squat
        case .calves: .calves
        }
    }
}

/// Your own lifts, saved in UserDefaults through `HistoryStore` (versioned,
/// with a backup, never written over when unreadable). No limit on how many.
///
/// Deleting one takes it off the library and the add-a-lift lists only:
/// every set you logged with it stays in your history under its name, and
/// its lift page, records and export keep showing them. Renaming one moves
/// its history, routines and today's plan to the new name, so nothing is
/// split. UI tests see one demo lift (`-customDemo YES`) and save nothing.
@MainActor
enum CustomExercises {
    static let key = "customExercises"
    static let version = 1
    private static let log = Logger(subsystem: "com.skyhuddle.bruut", category: "history")

    /// Where they're kept. Unit tests point it at a suite of their own.
    static var defaults: UserDefaults = .standard {
        didSet { cached = nil }
    }

    private static var store: HistoryStore<CustomExercise> {
        HistoryStore(key: key, version: version, defaults: defaults, log: log)
    }

    private struct Cached { let data: Data?; let list: [CustomExercise]; let byName: [String: CustomExercise] }
    private static var cached: Cached?

    /// The screenshot walk's own lift, under -customDemo.
    static let demo = CustomExercise(id: "custom-demo", name: "Landmine Row", kit: Equipment.barbell.rawValue,
                                     primary: [Muscle.upperback.rawValue, Muscle.lats.rawValue],
                                     secondary: [Muscle.biceps.rawValue, Muscle.reardelts.rawValue],
                                     created: Date(timeIntervalSince1970: 1_796_000_000))

    /// Decoded once per change: the library looks these up on every row.
    private static var current: Cached {
        if Motion.uiTesting {
            let list = UserDefaults.standard.bool(forKey: "customDemo") ? [demo] : []
            return Cached(data: nil, list: list, byName: Dictionary(list.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a }))
        }
        let data = defaults.data(forKey: key)
        if let c = cached, c.data == data { return c }
        let list = store.load(snapshot: data)
        let c = Cached(data: data, list: list,
                       byName: Dictionary(list.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a }))
        cached = c
        return c
    }

    /// Every lift you made, oldest first.
    static var all: [CustomExercise] { current.list }

    /// Your lifts as library exercises.
    static var exercises: [Exercise] { all.map(\.exercise) }

    static func named(_ name: String) -> CustomExercise? { current.byName[name.lowercased()] }

    static func with(id: String) -> CustomExercise? { all.first { $0.id == id } }

    // MARK: Checks

    nonisolated enum Problem: Equatable, Sendable {
        case noName, taken, noMuscle

        var message: String {
            switch self {
            case .noName: "Give it a name."
            case .taken: "There's already a lift with that name."
            case .noMuscle: "Pick at least one muscle it works."
            }
        }
    }

    /// What's wrong with a lift as typed, or nil when it can be saved. A
    /// name can't be a library lift's or another of yours (case aside).
    static func problem(with e: CustomExercise) -> Problem? {
        let name = clean(e.name)
        if name.isEmpty { return .noName }
        if e.primaryMuscles.isEmpty { return .noMuscle }
        if ExerciseLibrary.builtIn(name) != nil { return .taken }
        if let other = named(name), other.id != e.id { return .taken }
        return nil
    }

    static func clean(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // MARK: Changes

    /// Saves a new lift, or the changes to one of yours. Renaming carries
    /// its history and plans to the new name. Nil (nothing saved) when it
    /// has a problem.
    @discardableResult
    static func save(_ e: CustomExercise) -> CustomExercise? {
        guard problem(with: e) == nil else { return nil }
        var made = e
        made.name = clean(e.name)
        made.primary = made.primaryMuscles.map(\.rawValue)
        made.secondary = made.secondaryMuscles.map(\.rawValue)
        guard !Motion.uiTesting else { return made }
        var list = all
        if let i = list.firstIndex(where: { $0.id == made.id }) {
            let old = list[i].name
            list[i] = made
            guard store.save(list) else { return nil }
            if old != made.name { rename(old, to: made.name, exerciseID: made.id) }
        } else {
            list.append(made)
            guard store.save(list) else { return nil }
        }
        cached = nil
        return made
    }

    /// Takes one of your lifts off the library. The sets you logged with it
    /// stay in your history, under its name.
    static func delete(id: String) {
        guard !Motion.uiTesting else { return }
        store.save(all.filter { $0.id != id })
        cached = nil
    }

    /// A renamed lift's history, routines and today's plan follow it.
    private static func rename(_ old: String, to new: String, exerciseID: String) {
        LiftHistory.rename(old, to: new, exerciseID: exerciseID)
        SavedRoutines.rename(old, to: new, exerciseID: exerciseID)
        TodayPlan.rename(old, to: new, exerciseID: exerciseID)
    }
}
