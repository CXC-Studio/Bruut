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
    /// The dumbbells you have, as `DumbbellRack` JSON.
    static let dumbbellRackKey = "dumbbellRack"
    /// The old rack setting: a jump between pairs and a heaviest pair. Read
    /// only to build the rack for anyone who hasn't saved one yet.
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

    /// The dumbbells you have. Until a rack is saved, it's built from the old
    /// jump-and-heaviest setting, so nothing changes for anyone who never
    /// opens Settings > Equipment.
    static var dumbbellRack: DumbbellRack {
        if let text = defaults.string(forKey: dumbbellRackKey),
           let rack = DumbbellRack(storageText: text) { return rack }
        return legacyDumbbellRack
    }

    private static var legacyDumbbellRack: DumbbellRack {
        let step = defaults.integer(forKey: dumbbellStepKey)
        let top = defaults.integer(forKey: dumbbellMaxKey)
        return DumbbellRack.legacy(step: step > 0 ? step : 5, heaviest: top > 0 ? top : 120)
    }

    static func storeDumbbellRack(_ rack: DumbbellRack) {
        guard let text = rack.storageText else { return }
        defaults.set(text, forKey: dumbbellRackKey)
    }

    /// Saves the rack built from the old setting, once, so the old keys can
    /// go in a later version. Safe to call any number of times.
    static func migrateDumbbellRackIfNeeded() {
        if let text = defaults.string(forKey: dumbbellRackKey), DumbbellRack(storageText: text) != nil { return }
        storeDumbbellRack(legacyDumbbellRack)
    }

    /// The usual gap between pairs on your rack, like 5. Only where one
    /// number has to stand for the rack; prefer `dumbbellRack`.
    static var dumbbellStep: Int { dumbbellRack.commonStep }

    /// Your heaviest pair. Suggestions stop here.
    static var dumbbellMax: Int { dumbbellRack.heaviest }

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
        case .dumbbell:
            // The next pair you own; holds at the lightest and heaviest.
            return dumbbellRack.step(from: w, up: up)
        case .bodyweight:
            return w
        default:
            let s = max(1, step(e))
            let snapped = (w / s) * s
            if up { return snapped + s }
            return max(0, snapped == w ? w - s : snapped)
        }
    }

    /// The pair to grab: the heaviest you own at or under what you asked
    /// for, or your lightest pair when it's under the rack.
    static func dumbbellPair(for w: Int) -> Int {
        dumbbellRack.pair(for: w)
    }

    /// A weight this kit can really make, closest to w: a pair you own, a
    /// real bell, a stack pin. Barbell and bodyweight weights pass through
    /// (plates have their own maths). Suggestions, Adapt, warm-ups and the
    /// comeback should all go through this.
    static func snap(_ w: Int, _ e: Equipment) -> Int {
        switch e {
        case .dumbbell: dumbbellRack.nearest(w)
        case .kettlebell: kettlebell(for: w)
        case .cable, .machine: pin(for: w, e)
        default: w
        }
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

/// A station or special bar a lift needs beyond its kit: the rack, a bench,
/// the leg press. It drives the library's station chips, the home gym check
/// in onboarding, and gives those lifts their own icon (section 33).
enum Station: String, CaseIterable, Identifiable, Sendable {
    case rack, bench, incline, smith, legPress, latPulldown, pecDeck, landmine, trapBar, ezBar

    var id: String { rawValue }

    var glyph: EquipmentGlyph.Kind {
        switch self {
        case .rack: .rack
        case .bench: .bench
        case .incline: .incline
        case .smith: .smith
        case .legPress: .legpress
        case .latPulldown: .latpull
        case .pecDeck: .pecdeck
        case .landmine: .landmine
        case .trapBar: .trapbar
        case .ezBar: .ezbar
        }
    }

    var title: String { glyph.title }

    /// Library chips, after the kit chips.
    static let chips: [Station] = [.rack, .bench, .incline, .smith, .legPress]

    /// Lifts that only make sense on that station get its icon in place of
    /// the generic kit icon. A bench or rack is shared by too many lifts.
    var ownsIcon: Bool { ![.rack, .bench, .incline].contains(self) }

    static let byLift: [String: [Station]] = [
        "bb-bench": [.rack, .bench], "bb-incline": [.rack, .incline], "bb-close": [.rack, .bench],
        "bb-ohp": [.rack], "bb-seated-ohp": [.rack, .bench], "bb-squat": [.rack], "bb-front": [.rack],
        "bb-thrust": [.bench], "bb-landmine": [.landmine], "bb-trap": [.trapBar],
        "bb-ez-curl": [.ezBar], "bb-ez-skull": [.ezBar, .bench],
        "db-bench": [.bench], "db-fly": [.bench], "db-pullover": [.bench], "db-squeeze": [.bench],
        "db-incline": [.incline], "db-incline-fly": [.incline], "db-incline-curl": [.incline], "db-spider": [.incline],
        "db-chest-row": [.incline], "db-seal": [.bench], "db-row": [.bench], "db-ohp": [.bench],
        "db-skull": [.bench], "db-tate": [.bench], "db-concentration": [.bench],
        "db-split": [.bench], "db-stepup": [.bench], "db-thrust": [.bench],
        "c-pulldown": [.latPulldown], "m-pec": [.pecDeck], "m-legpress": [.legPress], "m-smith": [.smith],
    ]
}

/// What a home gym has, picked in onboarding. A commercial gym has it all.
enum HomeKit {
    static let gymKey = "gymKind"
    static let key = "homeKit"
    /// What a typical garage gym starts with.
    static let starter: Set<EquipmentGlyph.Kind> = [.rack, .bench, .incline]
    /// The grid in onboarding: stations, bars and the belt.
    static let choices: [EquipmentGlyph.Kind] = [.rack, .bench, .incline, .trapbar, .ezbar, .landmine, .latpull, .legpress, .belt]

    static var isHome: Bool { UserDefaults.standard.integer(forKey: gymKey) == 1 }

    static func have(_ text: String) -> Set<EquipmentGlyph.Kind> {
        guard !text.isEmpty else { return starter }
        return Set(text.split(separator: ",").compactMap { EquipmentGlyph.Kind(rawValue: String($0)) })
    }

    static var have: Set<EquipmentGlyph.Kind> { have(UserDefaults.standard.string(forKey: key) ?? "") }

    static func text(_ set: Set<EquipmentGlyph.Kind>) -> String {
        choices.filter(set.contains).map(\.rawValue).joined(separator: ",")
    }

    /// The first station this lift needs that the home gym doesn't have.
    /// Nil at a commercial gym, or when nothing's missing.
    static func missing(_ e: Exercise) -> Station? {
        guard isHome else { return nil }
        let owned = have
        return e.stations.first { !owned.contains($0.glyph) && choices.contains($0.glyph) }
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

    var stations: [Station] { Station.byLift[id] ?? [] }

    /// Its own icon when the lift lives on one station or bar, like the leg
    /// press or trap bar; otherwise the kit's.
    var glyph: EquipmentGlyph.Kind {
        stations.first(where: \.ownsIcon)?.glyph ?? equipment.glyph
    }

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
        case .barbell: pattern == .hinge || pattern == .squat ? 135 : [.biceps, .triceps].contains(pattern) ? 55 : 95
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
        E(id: "bb-trap", name: "Trap Bar Deadlift", equipment: .barbell, muscle: "Back", pattern: .hinge),
        E(id: "bb-ez-curl", name: "EZ-Bar Curl", equipment: .barbell, muscle: "Biceps", pattern: .biceps),
        E(id: "bb-ez-skull", name: "EZ-Bar Skull Crusher", equipment: .barbell, muscle: "Triceps", pattern: .triceps),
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

    /// Looked up on every logger and list row, so it's a dictionary, not a scan.
    static func named(_ name: String) -> Exercise? { byName[name.lowercased()] }

    private static let byName: [String: Exercise] =
        Dictionary(all.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })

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

    /// The library lift's own icon, or the kit's for lifts not in it.
    var glyph: EquipmentGlyph.Kind { ExerciseLibrary.named(name)?.glyph ?? equipment.glyph }

    /// "Trap bar" or "Leg press" for lifts on their own station, else the kit.
    var kitLabel: String {
        ExerciseLibrary.named(name)?.stations.first(where: \.ownsIcon)?.title ?? equipment.label
    }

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

    /// Header over the weight column in the logger, in its caps: "LB",
    /// "LB EACH" when the number is per hand, "LB ASSIST", "+LB". Plain
    /// bodyweight has no weight column, so its header is empty.
    var weightHeader: String {
        switch equipment {
        case .bodyweight: ""
        case .weighted: "+LB"
        case .assisted: "LB ASSIST"
        case .dumbbell, .kettlebell: hands == 2 ? "LB EACH" : "LB"
        default: "LB"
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
             sets: e.defaultSets, reps: e.defaultReps,
             // A new dumbbell lift starts on a pair you own.
             today: e.equipment == .dumbbell ? Loading.dumbbellRack.nearest(e.startWeight) : e.startWeight,
             best: 0, bestReps: 0, bestWhen: "", e1rm: 0, gain: 0,
             trend: [], history: [], repBests: [], volume: "0", primary: e.muscle, secondary: e.pattern.rawValue.lowercased(),
             steps: [], cue: "", mistake: "", restSeconds: e.pattern == .power || e.defaultReps <= 8 ? 150 : 90,
             hands: e.hands, unilateral: e.unilateral)
    }
}

extension SetEntry {
    /// Left and right together for one-side lifts.
    var totalReps: Int { reps + (repsRight ?? 0) }
}
