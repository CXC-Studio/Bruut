import Foundation

/// What a lift is done with. It decides how weight is entered, what the
/// strip above the pad shows, and how volume and records are counted.
enum Equipment: String, CaseIterable, Identifiable, Sendable {
    case barbell = "Barbell"
    case dumbbell = "Dumbbells"
    case kettlebell = "Kettlebell"
    case cable = "Cable"
    case machine = "Machine"
    case bodyweight = "Bodyweight"
    case weighted = "Weighted"
    case assisted = "Assisted"

    var id: String { rawValue }

    /// Lift data stores the kit as text ("Barbell", "Dumbbells").
    init(kit: String) {
        let k = kit.lowercased()
        if k.hasPrefix("dumbbell") { self = .dumbbell }
        else if k.hasPrefix("kettlebell") { self = .kettlebell }
        else if k.hasPrefix("cable") { self = .cable }
        else if k.hasPrefix("machine") || k.hasPrefix("smith") { self = .machine }
        else if k.hasPrefix("weighted") { self = .weighted }
        else if k.hasPrefix("assisted") { self = .assisted }
        else if k.hasPrefix("bodyweight") { self = .bodyweight }
        else { self = .barbell }
    }

    /// Filter chips in the library. Weighted and assisted sit under Bodyweight.
    static let filters: [Equipment] = [.barbell, .dumbbell, .kettlebell, .cable, .machine, .bodyweight]

    var filterGroup: Equipment {
        switch self {
        case .weighted, .assisted: .bodyweight
        default: self
        }
    }

    var label: String {
        switch self {
        case .weighted: "Weighted bodyweight"
        case .assisted: "Assisted bodyweight"
        default: rawValue
        }
    }

    var icon: String {
        switch self {
        case .barbell: "figure.strengthtraining.traditional"
        case .dumbbell: "dumbbell.fill"
        case .kettlebell: "figure.strengthtraining.functional"
        case .cable: "cable.connector"
        case .machine: "gearshape.2.fill"
        case .bodyweight, .weighted, .assisted: "figure.core.training"
        }
    }

    /// Plain bodyweight has no weight to enter, only reps.
    var hasWeight: Bool { self != .bodyweight }
    /// Only barbells get the plate loader.
    var usesPlates: Bool { self == .barbell }
}

/// The user's kit: bar, plates, dumbbell rack, stacks and body weight.
/// Set in Settings > Equipment and during onboarding.
enum Loading {
    static let barKey = "barWeight"
    static let platesKey = "plates"
    static let dumbbellStepKey = "dumbbellStep"
    static let dumbbellMaxKey = "dumbbellMax"
    static let cableStepKey = "cableStep"
    static let machineStepKey = "machineStep"
    static let bodyweightKey = "bodyweight"

    static let allPlates: [Double] = [45, 35, 25, 10, 5, 2.5]
    /// Common bell sizes in lb (4 kg jumps from 4 to 48 kg).
    static let kettlebells: [Int] = [9, 13, 18, 26, 35, 44, 53, 62, 70, 80, 88, 97, 106]

    private static var defaults: UserDefaults { .standard }

    static var bar: Double {
        let v = defaults.double(forKey: barKey)
        return v > 0 ? v : 45
    }

    /// Plates you have, heaviest first. Stored as "45,25,10,5,2.5".
    static var plates: [Double] {
        guard let s = defaults.string(forKey: platesKey), !s.isEmpty else { return allPlates }
        let list = s.split(separator: ",").compactMap { Double($0) }.sorted(by: >)
        return list.isEmpty ? allPlates : list
    }

    static func storePlates(_ list: [Double]) {
        defaults.set(list.sorted(by: >).map(Plates.text).joined(separator: ","), forKey: platesKey)
    }

    /// Gap between dumbbell pairs on the rack. 5 lb by default.
    static var dumbbellStep: Int {
        let v = defaults.integer(forKey: dumbbellStepKey)
        return v > 0 ? v : 5
    }

    static var dumbbellMax: Int {
        let v = defaults.integer(forKey: dumbbellMaxKey)
        return v > 0 ? v : 120
    }

    static var cableStep: Int {
        let v = defaults.integer(forKey: cableStepKey)
        return v > 0 ? v : 5
    }

    static var machineStep: Int {
        let v = defaults.integer(forKey: machineStepKey)
        return v > 0 ? v : 10
    }

    static var bodyweight: Int {
        let v = defaults.integer(forKey: bodyweightKey)
        return v > 0 ? v : 184
    }

    /// One tap of the +/− key.
    static func step(_ e: Equipment) -> Int {
        switch e {
        case .barbell, .weighted, .assisted: 5
        case .dumbbell: dumbbellStep
        case .kettlebell: 9
        case .cable: cableStep
        case .machine: machineStep
        case .bodyweight: 0
        }
    }

    /// The next weight up or down that actually exists for this kit.
    static func nudge(_ w: Int, up: Bool, _ e: Equipment) -> Int {
        switch e {
        case .kettlebell:
            if up { return kettlebells.first { $0 > w } ?? (kettlebells.last ?? w) }
            return kettlebells.last { $0 < w } ?? 0
        case .bodyweight:
            return w
        default:
            let s = max(1, step(e))
            let snapped = (w / s) * s
            if up { return snapped + s }
            return max(0, snapped == w ? w - s : snapped)
        }
    }

    /// The nearest dumbbell pair on the rack, at or under what you asked for.
    static func dumbbellPair(for w: Int) -> Int {
        let s = dumbbellStep
        return min(dumbbellMax, max(s, (w / s) * s))
    }

    static func kettlebell(for w: Int) -> Int {
        kettlebells.min { abs($0 - w) < abs($1 - w) } ?? w
    }

    /// Rounded to a stack pin.
    static func pin(for w: Int, _ e: Equipment) -> Int {
        let s = max(1, step(e))
        return Int((Double(w) / Double(s)).rounded()) * s
    }
}

/// One entry in the exercise library.
struct Exercise: Identifiable, Hashable, Sendable {
    enum Pattern: String, Sendable {
        case horizontalPush = "Horizontal push", verticalPush = "Vertical push"
        case horizontalPull = "Horizontal pull", verticalPull = "Vertical pull"
        case squat = "Squat", hinge = "Hinge", lunge = "Lunge"
        case chestIso = "Chest", shoulderIso = "Shoulders", rearDelt = "Rear delts"
        case biceps = "Biceps", triceps = "Triceps", legIso = "Legs", calves = "Calves"
        case glutes = "Glutes", traps = "Traps", core = "Core", carry = "Carry", power = "Power"
    }

    let id: String
    let name: String
    let equipment: Equipment
    let muscle: String
    let pattern: Pattern
    /// Dumbbells or bells held at once. Two for a pair, one for a goblet squat.
    var hands: Int = 2
    /// One arm or leg at a time: logs left and right.
    var unilateral = false

    var detail: String {
        var bits = [equipment.label]
        if unilateral { bits.append("each side") }
        else if equipment == .dumbbell || equipment == .kettlebell { bits.append(hands == 2 ? "a pair" : "one") }
        return bits.joined(separator: " · ")
    }

    /// A sensible first target when the lift is new to you.
    var defaultSets: Int { 3 }
    var defaultReps: Int {
        switch pattern {
        case .horizontalPush, .verticalPush, .horizontalPull, .verticalPull, .squat, .hinge: 8
        case .power: 5
        case .carry, .core: 12
        default: 12
        }
    }

    var startWeight: Int {
        switch equipment {
        case .barbell: pattern == .hinge || pattern == .squat ? 135 : 95
        case .dumbbell: [.biceps, .triceps, .shoulderIso, .rearDelt].contains(pattern) ? 20 : 40
        case .kettlebell: 35
        case .cable: 30
        case .machine: 70
        case .bodyweight: 0
        case .weighted: 10
        case .assisted: 50
        }
    }
}

/// Every lift Bruut knows, with plenty of dumbbell work.
enum ExerciseLibrary {
    private typealias E = Exercise

    static let all: [Exercise] = barbell + dumbbell + kettlebell + cable + machine + bodyweight

    static let barbell: [Exercise] = [
        E(id: "bb-bench", name: "Bench Press", equipment: .barbell, muscle: "Chest", pattern: .horizontalPush),
        E(id: "bb-incline", name: "Incline Bench Press", equipment: .barbell, muscle: "Chest", pattern: .horizontalPush),
        E(id: "bb-close", name: "Close-Grip Bench", equipment: .barbell, muscle: "Triceps", pattern: .horizontalPush),
        E(id: "bb-ohp", name: "Standing OHP", equipment: .barbell, muscle: "Shoulders", pattern: .verticalPush),
        E(id: "bb-seated-ohp", name: "Seated OHP", equipment: .barbell, muscle: "Shoulders", pattern: .verticalPush),
        E(id: "bb-row", name: "Barbell Row", equipment: .barbell, muscle: "Back", pattern: .horizontalPull),
        E(id: "bb-squat", name: "Back Squat", equipment: .barbell, muscle: "Quads", pattern: .squat),
        E(id: "bb-front", name: "Front Squat", equipment: .barbell, muscle: "Quads", pattern: .squat),
        E(id: "bb-dead", name: "Deadlift", equipment: .barbell, muscle: "Back", pattern: .hinge),
        E(id: "bb-rdl", name: "Romanian Deadlift", equipment: .barbell, muscle: "Hamstrings", pattern: .hinge),
        E(id: "bb-thrust", name: "Hip Thrust", equipment: .barbell, muscle: "Glutes", pattern: .glutes),
        E(id: "bb-curl", name: "Barbell Curl", equipment: .barbell, muscle: "Biceps", pattern: .biceps),
        E(id: "bb-landmine", name: "Landmine Press", equipment: .barbell, muscle: "Shoulders", pattern: .verticalPush, unilateral: true),
    ]

    static let dumbbell: [Exercise] = [
        // Chest
        E(id: "db-bench", name: "DB Bench Press", equipment: .dumbbell, muscle: "Chest", pattern: .horizontalPush),
        E(id: "db-incline", name: "Incline DB Press", equipment: .dumbbell, muscle: "Chest", pattern: .horizontalPush),
        E(id: "db-floor", name: "DB Floor Press", equipment: .dumbbell, muscle: "Chest", pattern: .horizontalPush),
        E(id: "db-fly", name: "DB Fly", equipment: .dumbbell, muscle: "Chest", pattern: .chestIso),
        E(id: "db-incline-fly", name: "Incline DB Fly", equipment: .dumbbell, muscle: "Chest", pattern: .chestIso),
        E(id: "db-pullover", name: "DB Pullover", equipment: .dumbbell, muscle: "Chest", pattern: .chestIso, hands: 1),
        E(id: "db-squeeze", name: "DB Squeeze Press", equipment: .dumbbell, muscle: "Chest", pattern: .horizontalPush),
        // Shoulders
        E(id: "db-ohp", name: "Seated DB Press", equipment: .dumbbell, muscle: "Shoulders", pattern: .verticalPush),
        E(id: "db-standing-ohp", name: "Standing DB Press", equipment: .dumbbell, muscle: "Shoulders", pattern: .verticalPush),
        E(id: "db-arnold", name: "Arnold Press", equipment: .dumbbell, muscle: "Shoulders", pattern: .verticalPush),
        E(id: "db-1arm-press", name: "Single-Arm DB Press", equipment: .dumbbell, muscle: "Shoulders", pattern: .verticalPush, hands: 1, unilateral: true),
        E(id: "db-lateral", name: "Lateral Raise", equipment: .dumbbell, muscle: "Shoulders", pattern: .shoulderIso),
        E(id: "db-lean-lateral", name: "Leaning Lateral Raise", equipment: .dumbbell, muscle: "Shoulders", pattern: .shoulderIso, hands: 1, unilateral: true),
        E(id: "db-front", name: "Front Raise", equipment: .dumbbell, muscle: "Shoulders", pattern: .shoulderIso),
        E(id: "db-y", name: "DB Y Raise", equipment: .dumbbell, muscle: "Shoulders", pattern: .shoulderIso),
        E(id: "db-rear", name: "Rear Delt Fly", equipment: .dumbbell, muscle: "Shoulders", pattern: .rearDelt),
        E(id: "db-upright", name: "DB Upright Row", equipment: .dumbbell, muscle: "Shoulders", pattern: .shoulderIso),
        // Back
        E(id: "db-row", name: "Single-Arm DB Row", equipment: .dumbbell, muscle: "Back", pattern: .horizontalPull, hands: 1, unilateral: true),
        E(id: "db-chest-row", name: "Chest-Supported DB Row", equipment: .dumbbell, muscle: "Back", pattern: .horizontalPull),
        E(id: "db-bent-row", name: "Bent-Over DB Row", equipment: .dumbbell, muscle: "Back", pattern: .horizontalPull),
        E(id: "db-kroc", name: "Kroc Row", equipment: .dumbbell, muscle: "Back", pattern: .horizontalPull, hands: 1, unilateral: true),
        E(id: "db-renegade", name: "Renegade Row", equipment: .dumbbell, muscle: "Back", pattern: .horizontalPull),
        E(id: "db-seal", name: "DB Seal Row", equipment: .dumbbell, muscle: "Back", pattern: .horizontalPull),
        E(id: "db-shrug", name: "DB Shrug", equipment: .dumbbell, muscle: "Traps", pattern: .traps),
        // Arms
        E(id: "db-curl", name: "DB Curl", equipment: .dumbbell, muscle: "Biceps", pattern: .biceps),
        E(id: "db-hammer", name: "Hammer Curl", equipment: .dumbbell, muscle: "Biceps", pattern: .biceps),
        E(id: "db-incline-curl", name: "Incline DB Curl", equipment: .dumbbell, muscle: "Biceps", pattern: .biceps),
        E(id: "db-concentration", name: "Concentration Curl", equipment: .dumbbell, muscle: "Biceps", pattern: .biceps, hands: 1, unilateral: true),
        E(id: "db-spider", name: "Spider Curl", equipment: .dumbbell, muscle: "Biceps", pattern: .biceps),
        E(id: "db-zottman", name: "Zottman Curl", equipment: .dumbbell, muscle: "Biceps", pattern: .biceps),
        E(id: "db-skull", name: "DB Skull Crusher", equipment: .dumbbell, muscle: "Triceps", pattern: .triceps),
        E(id: "db-overhead-ext", name: "Overhead DB Extension", equipment: .dumbbell, muscle: "Triceps", pattern: .triceps, hands: 1),
        E(id: "db-kickback", name: "DB Kickback", equipment: .dumbbell, muscle: "Triceps", pattern: .triceps, hands: 1, unilateral: true),
        E(id: "db-tate", name: "Tate Press", equipment: .dumbbell, muscle: "Triceps", pattern: .triceps),
        E(id: "db-wrist", name: "DB Wrist Curl", equipment: .dumbbell, muscle: "Forearms", pattern: .biceps),
        // Legs
        E(id: "db-goblet", name: "Goblet Squat", equipment: .dumbbell, muscle: "Quads", pattern: .squat, hands: 1),
        E(id: "db-split", name: "Bulgarian Split Squat", equipment: .dumbbell, muscle: "Quads", pattern: .lunge, unilateral: true),
        E(id: "db-lunge", name: "DB Walking Lunge", equipment: .dumbbell, muscle: "Quads", pattern: .lunge, unilateral: true),
        E(id: "db-reverse-lunge", name: "DB Reverse Lunge", equipment: .dumbbell, muscle: "Glutes", pattern: .lunge, unilateral: true),
        E(id: "db-stepup", name: "DB Step-Up", equipment: .dumbbell, muscle: "Quads", pattern: .lunge, unilateral: true),
        E(id: "db-rdl", name: "DB Romanian Deadlift", equipment: .dumbbell, muscle: "Hamstrings", pattern: .hinge),
        E(id: "db-1leg-rdl", name: "Single-Leg DB RDL", equipment: .dumbbell, muscle: "Hamstrings", pattern: .hinge, hands: 1, unilateral: true),
        E(id: "db-sumo", name: "DB Sumo Squat", equipment: .dumbbell, muscle: "Glutes", pattern: .squat, hands: 1),
        E(id: "db-thrust", name: "DB Hip Thrust", equipment: .dumbbell, muscle: "Glutes", pattern: .glutes, hands: 1),
        E(id: "db-calf", name: "DB Calf Raise", equipment: .dumbbell, muscle: "Calves", pattern: .calves),
        E(id: "db-1leg-calf", name: "Single-Leg DB Calf Raise", equipment: .dumbbell, muscle: "Calves", pattern: .calves, hands: 1, unilateral: true),
        // Full body
        E(id: "db-carry", name: "Farmer's Carry", equipment: .dumbbell, muscle: "Grip", pattern: .carry),
        E(id: "db-suitcase", name: "Suitcase Carry", equipment: .dumbbell, muscle: "Core", pattern: .carry, hands: 1, unilateral: true),
        E(id: "db-thruster", name: "DB Thruster", equipment: .dumbbell, muscle: "Full body", pattern: .power),
        E(id: "db-snatch", name: "DB Snatch", equipment: .dumbbell, muscle: "Full body", pattern: .power, hands: 1, unilateral: true),
        E(id: "db-clean", name: "DB Clean and Press", equipment: .dumbbell, muscle: "Full body", pattern: .power),
    ]

    static let kettlebell: [Exercise] = [
        E(id: "kb-swing", name: "Kettlebell Swing", equipment: .kettlebell, muscle: "Glutes", pattern: .hinge, hands: 1),
        E(id: "kb-goblet", name: "KB Goblet Squat", equipment: .kettlebell, muscle: "Quads", pattern: .squat, hands: 1),
        E(id: "kb-press", name: "KB Overhead Press", equipment: .kettlebell, muscle: "Shoulders", pattern: .verticalPush, hands: 1, unilateral: true),
        E(id: "kb-row", name: "KB Row", equipment: .kettlebell, muscle: "Back", pattern: .horizontalPull, hands: 1, unilateral: true),
        E(id: "kb-clean", name: "KB Clean", equipment: .kettlebell, muscle: "Full body", pattern: .power, hands: 1, unilateral: true),
        E(id: "kb-tgu", name: "Turkish Get-Up", equipment: .kettlebell, muscle: "Core", pattern: .core, hands: 1, unilateral: true),
        E(id: "kb-carry", name: "KB Rack Carry", equipment: .kettlebell, muscle: "Core", pattern: .carry),
    ]

    static let cable: [Exercise] = [
        E(id: "c-fly", name: "Cable Fly", equipment: .cable, muscle: "Chest", pattern: .chestIso),
        E(id: "c-pushdown", name: "Tricep Pushdown", equipment: .cable, muscle: "Triceps", pattern: .triceps),
        E(id: "c-overhead", name: "Overhead Cable Extension", equipment: .cable, muscle: "Triceps", pattern: .triceps),
        E(id: "c-curl", name: "Cable Curl", equipment: .cable, muscle: "Biceps", pattern: .biceps),
        E(id: "c-lateral", name: "Cable Lateral Raise", equipment: .cable, muscle: "Shoulders", pattern: .shoulderIso, hands: 1, unilateral: true),
        E(id: "c-face", name: "Face Pull", equipment: .cable, muscle: "Shoulders", pattern: .rearDelt),
        E(id: "c-pulldown", name: "Lat Pulldown", equipment: .cable, muscle: "Back", pattern: .verticalPull),
        E(id: "c-row", name: "Seated Cable Row", equipment: .cable, muscle: "Back", pattern: .horizontalPull),
        E(id: "c-1arm-row", name: "Single-Arm Cable Row", equipment: .cable, muscle: "Back", pattern: .horizontalPull, hands: 1, unilateral: true),
        E(id: "c-crunch", name: "Cable Crunch", equipment: .cable, muscle: "Core", pattern: .core),
        E(id: "c-kickback", name: "Cable Glute Kickback", equipment: .cable, muscle: "Glutes", pattern: .glutes, hands: 1, unilateral: true),
    ]

    static let machine: [Exercise] = [
        E(id: "m-chest", name: "Machine Chest Press", equipment: .machine, muscle: "Chest", pattern: .horizontalPush),
        E(id: "m-pec", name: "Pec Deck", equipment: .machine, muscle: "Chest", pattern: .chestIso),
        E(id: "m-shoulder", name: "Machine Shoulder Press", equipment: .machine, muscle: "Shoulders", pattern: .verticalPush),
        E(id: "m-row", name: "Machine Row", equipment: .machine, muscle: "Back", pattern: .horizontalPull),
        E(id: "m-legpress", name: "Leg Press", equipment: .machine, muscle: "Quads", pattern: .squat),
        E(id: "m-hack", name: "Hack Squat", equipment: .machine, muscle: "Quads", pattern: .squat),
        E(id: "m-ext", name: "Leg Extension", equipment: .machine, muscle: "Quads", pattern: .legIso),
        E(id: "m-curl", name: "Seated Leg Curl", equipment: .machine, muscle: "Hamstrings", pattern: .legIso),
        E(id: "m-calf", name: "Machine Calf Raise", equipment: .machine, muscle: "Calves", pattern: .calves),
        E(id: "m-smith", name: "Smith Machine Squat", equipment: .machine, muscle: "Quads", pattern: .squat),
    ]

    static let bodyweight: [Exercise] = [
        E(id: "bw-pushup", name: "Push-Up", equipment: .bodyweight, muscle: "Chest", pattern: .horizontalPush),
        E(id: "bw-pullup", name: "Pull-Up", equipment: .bodyweight, muscle: "Back", pattern: .verticalPull),
        E(id: "bw-chinup", name: "Chin-Up", equipment: .bodyweight, muscle: "Back", pattern: .verticalPull),
        E(id: "bw-dip", name: "Dip", equipment: .bodyweight, muscle: "Triceps", pattern: .verticalPush),
        E(id: "bw-inverted", name: "Inverted Row", equipment: .bodyweight, muscle: "Back", pattern: .horizontalPull),
        E(id: "bw-legraise", name: "Hanging Leg Raise", equipment: .bodyweight, muscle: "Core", pattern: .core),
        E(id: "bw-pistol", name: "Pistol Squat", equipment: .bodyweight, muscle: "Quads", pattern: .squat, unilateral: true),
        E(id: "w-pullup", name: "Weighted Pull-Up", equipment: .weighted, muscle: "Back", pattern: .verticalPull),
        E(id: "w-dip", name: "Weighted Dip", equipment: .weighted, muscle: "Triceps", pattern: .verticalPush),
        E(id: "w-pushup", name: "Weighted Push-Up", equipment: .weighted, muscle: "Chest", pattern: .horizontalPush),
        E(id: "a-pullup", name: "Assisted Pull-Up", equipment: .assisted, muscle: "Back", pattern: .verticalPull),
        E(id: "a-dip", name: "Assisted Dip", equipment: .assisted, muscle: "Triceps", pattern: .verticalPush),
    ]

    static func named(_ name: String) -> Exercise? {
        all.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// Lifts that train the same thing with other kit, dumbbells first.
    static func alternatives(to name: String, limit: Int = 4) -> [Exercise] {
        guard let e = named(name) else { return [] }
        let same = all.filter { $0.pattern == e.pattern && $0.id != e.id && $0.equipment != e.equipment }
        let order: [Equipment] = [.dumbbell, .kettlebell, .cable, .machine, .barbell, .weighted, .bodyweight, .assisted]
        return Array(same.sorted { (order.firstIndex(of: $0.equipment) ?? 9) < (order.firstIndex(of: $1.equipment) ?? 9) }.prefix(limit))
    }
}

extension Lift {
    var equipment: Equipment { Equipment(kit: kit) }

    /// Volume for one set, counting both hands for a dumbbell pair and body
    /// weight for bodyweight lifts.
    func load(of set: SetEntry) -> Int {
        switch equipment {
        case .dumbbell, .kettlebell: set.weight * (hands == 2 && !unilateral ? 2 : 1)
        case .bodyweight: Loading.bodyweight
        case .weighted: Loading.bodyweight + set.weight
        case .assisted: max(0, Loading.bodyweight - set.weight)
        default: set.weight
        }
    }

    func volume(of set: SetEntry) -> Int { load(of: set) * set.totalReps }

    /// True when the weight you enter is per hand: a dumbbell or bell pair.
    var isPair: Bool { (equipment == .dumbbell || equipment == .kettlebell) && hands == 2 && !unilateral }

    /// "80 lb each", "+25 lb", "40 lb assist", "Body weight".
    func weightText(_ w: Int) -> String {
        switch equipment {
        case .bodyweight: "Body weight"
        case .weighted: "+\(w) lb"
        case .assisted: "\(w) lb assist"
        default: isPair ? "\(w) lb each" : "\(w) lb"
        }
    }

    /// Header over the weight column in the logger.
    var weightHeader: String {
        switch equipment {
        case .bodyweight: "Load"
        case .weighted: "+lb"
        case .assisted: "Assist"
        default: isPair ? "lb ×2" : "lb"
        }
    }

    /// Best, said the right way for the kit.
    var bestText: String {
        switch equipment {
        case _ where best == 0 && bestReps == 0: "New lift"
        case .bodyweight: "Best \(bestReps) reps"
        case .assisted: "Best \(best) assist"
        case .weighted: "Best +\(best)"
        default: isPair ? "Best \(best)s" : "Best \(best)"
        }
    }

    /// A new lift picked from the library, with no history yet.
    static func fresh(_ e: Exercise) -> Lift {
        Lift(id: "\(e.id)-\(Int(Date.now.timeIntervalSince1970) % 100_000)", name: e.name, kit: e.equipment.rawValue,
             sets: e.defaultSets, reps: e.defaultReps, today: e.startWeight, best: 0, bestReps: 0, bestWhen: "", e1rm: 0, gain: 0,
             trend: [], history: [], repBests: [], volume: "0", primary: e.muscle, secondary: e.pattern.rawValue.lowercased(),
             steps: [], cue: "", mistake: "", restSeconds: e.pattern == .power || e.defaultReps <= 8 ? 150 : 90,
             hands: e.hands, unilateral: e.unilateral)
    }
}

extension SetEntry {
    /// Left and right together for one-side lifts.
    var totalReps: Int { reps + (repsRight ?? 0) }
}
