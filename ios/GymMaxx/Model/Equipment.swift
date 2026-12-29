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
    /// Build 22: a resistance band, logged by level (`BandLevel`), never
    /// in pounds. Its sets log reps; the level is the plan's.
    case band = "Band"

    var id: String { rawValue }

    /// Lift data stores the kit as text ("Barbell", "Dumbbells").
    init(kit: String) {
        let k = kit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if k.hasPrefix("dumbbell") { self = .dumbbell }
        else if k.hasPrefix("kettlebell") { self = .kettlebell }
        else if k.hasPrefix("cable") { self = .cable }
        else if k.hasPrefix("machine") || k.hasPrefix("smith") { self = .machine }
        else if k.hasPrefix("weighted") { self = .weighted }
        else if k.hasPrefix("assisted") { self = .assisted }
        else if k.hasPrefix("band") { self = .band }
        else if k.hasPrefix("bodyweight") { self = .bodyweight }
        else { self = .barbell }
    }

    /// Filter chips in the library. Weighted, assisted and band lifts sit under Bodyweight.
    static let filters: [Equipment] = [.barbell, .dumbbell, .kettlebell, .cable, .machine, .bodyweight]

    var filterGroup: Equipment {
        switch self {
        case .weighted, .assisted, .band: .bodyweight
        default: self
        }
    }

    var label: String {
        switch self {
        // The words only: the saved kit stays "Bodyweight".
        case .bodyweight: "Body weight"
        case .weighted: "Weighted body weight"
        case .assisted: "Assisted body weight"
        case .band: "Resistance band"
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
        case .bodyweight, .weighted, .assisted, .band: "figure.core.training"
        }
    }

    /// Plain bodyweight has no weight to enter, only reps. A band's level
    /// comes from the plan; its sets log reps (build 22).
    var hasWeight: Bool { self != .bodyweight && self != .band }
    /// Only barbells get the plate loader.
    var usesPlates: Bool { self == .barbell }
}

/// The user's kit: bar, plates, dumbbell rack, stacks and body weight.
/// Set in Settings > Equipment and during onboarding. Kilograms have a kit
/// of their own (a 20 kg bar, kilo plates, a kilo rack and stacks), kept
/// under keys of their own, so switching units never loses either.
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
    /// The same settings in kilograms.
    static let barKgKey = "barWeightKg"
    static let platesKgKey = "platesKg"
    static let dumbbellRackKgKey = "dumbbellRackKg"
    static let cableStepKgKey = "cableStepKg"
    static let machineStepKgKey = "machineStepKg"

    static let allPlates: [Double] = [45, 35, 25, 10, 5, 2.5]
    /// Common bell sizes in lb (4 kg jumps from 4 to 48 kg).
    static let kettlebellsLb: [Int] = [9, 13, 18, 26, 35, 44, 53, 62, 70, 80, 88, 97, 106]

    private static var defaults: UserDefaults { .standard }

    /// The unit the kit is in: the app's.
    static var unit: WeightUnit { Units.current }

    /// Every plate size Settings offers in a unit.
    static func platesOffered(_ unit: WeightUnit) -> [Double] { unit == .kg ? KiloKit.plates : Loading.allPlates }

    /// The bar, in the unit you lift in: 45 lb, or 20 kg.
    static var bar: Double { bar(unit) }

    static func bar(_ unit: WeightUnit) -> Double {
        switch unit {
        case .lb:
            let v = defaults.double(forKey: barKey)
            return v.isFinite && v > 0 && v <= 1000 ? v : 45
        case .kg:
            let v = defaults.double(forKey: barKgKey)
            return v.isFinite && v > 0 && v <= 1000 ? v : KiloKit.bar
        }
    }

    /// The bar as a stored weight, in whole pounds: the empty bar as a set.
    static var barPounds: Int { Units.pounds(bar) }

    /// Plates you have, heaviest first, in the unit you lift in. Stored as
    /// "45,25,10,5,2.5" (or "25,20,15,10,5,2.5,1.25").
    static var plates: [Double] { plates(unit) }

    static func plates(_ unit: WeightUnit) -> [Double] {
        let all = platesOffered(unit)
        guard let s = defaults.string(forKey: unit == .kg ? platesKgKey : platesKey), !s.isEmpty else { return all }
        let list = s.split(separator: ",").compactMap { Double($0) }.filter { all.contains($0) }.sorted(by: >)
        return list
    }

    static func storePlates(_ list: [Double], unit: WeightUnit = Loading.unit) {
        defaults.set(list.sorted(by: >).map(Plates.text).joined(separator: ","), forKey: unit == .kg ? platesKgKey : platesKey)
    }

    /// One side of the bar for a stored weight, worked out in the unit you
    /// load: 225 lb is 45 + 45 a side on a 45 lb bar, 102.5 kg is 25 + 15 +
    /// 1.25 a side on a 20 kg bar. `bar` is the bar the lift uses
    /// (`LiftBars`); the one in Settings when not given.
    static func perSide(_ pounds: Int, bar: Double? = nil) -> (list: [Double], left: Double) {
        Plates.perSide(Units.value(pounds), bar: bar ?? self.bar, plates: plates)
    }

    /// The dumbbells you have. Until a rack is saved, it's built from the old
    /// jump-and-heaviest setting, so nothing changes for anyone who never
    /// opens Settings > Equipment. In kilograms, the kilo rack.
    static var dumbbellRack: DumbbellRack {
        if unit == .kg {
            if let text = defaults.string(forKey: dumbbellRackKgKey),
               let rack = DumbbellRack(storageText: text), rack.unit == .kg { return rack }
            return .standardKg
        }
        if let text = defaults.string(forKey: dumbbellRackKey),
           let rack = DumbbellRack(storageText: text), rack.unit == .lb { return rack }
        return legacyDumbbellRack
    }

    /// Missing settings can use the original defaults. Corrupt, foreign or
    /// newer settings must not silently authorize those defaults as owned kit.
    static func hasValidRack(_ unit: WeightUnit) -> Bool {
        let key = unit == .kg ? dumbbellRackKgKey : dumbbellRackKey
        if let object = defaults.object(forKey: key) {
            guard let text = object as? String else { return false }
            if !text.isEmpty {
                return DumbbellRack(storageText: text)?.unit.rawValue == unit.rawValue
            }
        }
        if unit == .kg { return true }
        for key in [dumbbellStepKey, dumbbellMaxKey] where defaults.object(forKey: key) != nil {
            guard let count = defaults.object(forKey: key) as? Int, (0...300).contains(count) else { return false }
        }
        return true
    }

    private static var legacyDumbbellRack: DumbbellRack {
        let step = defaults.integer(forKey: dumbbellStepKey)
        let top = defaults.integer(forKey: dumbbellMaxKey)
        return DumbbellRack.legacy(step: step > 0 ? step : 5, heaviest: top > 0 ? top : 120)
    }

    static func storeDumbbellRack(_ rack: DumbbellRack) {
        guard let text = rack.storageText else { return }
        defaults.set(text, forKey: rack.unit == .kg ? dumbbellRackKgKey : dumbbellRackKey)
    }

    /// Saves the rack built from the old setting, once, so the old keys can
    /// go in a later version. Safe to call any number of times.
    static func migrateDumbbellRackIfNeeded() {
        guard defaults.object(forKey: dumbbellRackKey) == nil, hasValidRack(.lb) else { return }
        storeDumbbellRack(legacyDumbbellRack)
    }

    /// The usual gap between pairs on your rack, like 5. Only where one
    /// number has to stand for the rack; prefer `dumbbellRack`.
    static var dumbbellStep: Int { dumbbellRack.commonStep }

    /// Your heaviest pair. Suggestions stop here.
    static var dumbbellMax: Int { dumbbellRack.heaviest }

    static var cableStep: Int {
        let v = defaults.double(forKey: cableStepKey)
        return [5.0, 10, 15, 20].contains(v) ? Int(v) : 5
    }

    static var machineStep: Int {
        let v = defaults.double(forKey: machineStepKey)
        return [5.0, 10, 20].contains(v) ? Int(v) : 10
    }

    /// A stack's pin step in kilograms.
    static var cableStepKg: Double {
        let v = defaults.double(forKey: cableStepKgKey)
        return KiloKit.cableSteps.contains(v) ? v : KiloKit.cableStep
    }

    static var machineStepKg: Double {
        let v = defaults.double(forKey: machineStepKgKey)
        return KiloKit.machineSteps.contains(v) ? v : KiloKit.machineStep
    }

    /// Your body weight in whole pounds, as it's stored, shown in your
    /// unit: the one you set in Equipment, else your trend from Body's
    /// weigh-ins and Apple Health. Nil when you've never given one: body
    /// weight is optional, and nothing that needs it makes one up.
    static var bodyweight: Int? {
        let v = defaults.integer(forKey: bodyweightKey)
        if v > 0 { return v }
        guard let kg = BodyStore.shared.trend, kg > 0 else { return nil }
        return Int((kg / Units.kgPerLb).rounded())
    }

    /// Bell sizes that exist, as stored weights: the same 4 to 48 kg bells
    /// either way, in whole pounds the nearest to each.
    static var kettlebells: [Int] {
        unit == .kg ? KiloKit.bells.map { Units.pounds($0, .kg) } : kettlebellsLb
    }

    /// One tap of the +/− key, in pounds: what the pound keys say. In
    /// kilograms, the nearest whole pounds to `stepValue` (only for maths
    /// that needs a whole number; words use `stepText`).
    static func step(_ e: Equipment) -> Int {
        if e == .band { return 1 }
        if unit == .kg { return max(1, Units.pounds(stepValue(e), .kg)) }
        switch e {
        case .barbell, .weighted, .assisted: return 5
        case .dumbbell: return dumbbellStep
        case .kettlebell: return 9
        case .cable: return cableStep
        case .machine: return machineStep
        case .bodyweight: return 0
        case .band: return 1
        }
    }

    /// One tap of the +/− key in the unit you lift in: 5 lb on a bar, or
    /// 2.5 kg; one pin on a stack.
    static func stepValue(_ e: Equipment) -> Double {
        guard unit == .kg else { return Double(step(e)) }
        switch e {
        case .barbell, .weighted, .assisted: return KiloKit.barStep
        case .dumbbell: return Double(dumbbellRack.commonStepTenths) / 10
        case .kettlebell: return 4
        case .cable: return cableStepKg
        case .machine: return machineStepKg
        case .bodyweight: return 0
        case .band: return 1
        }
    }

    /// "5", "2.5": one tap of the +/− key, as the key says it.
    static func stepText(_ e: Equipment) -> String { Units.trim(stepValue(e)) }

    /// The next weight up or down that actually exists for this kit. `bar`
    /// is the bar the lift uses; the one in Settings when not given.
    static func nudge(_ w: Int, up: Bool, _ e: Equipment, bar: Double? = nil) -> Int {
        switch e {
        case .kettlebell:
            let bells = kettlebells
            if up { return bells.first { $0 > w } ?? w }
            return bells.last { $0 < w } ?? 0
        case .dumbbell:
            // The next pair you own; holds at the lightest and heaviest.
            return dumbbellRack.step(from: w, up: up)
        case .bodyweight:
            return w
        case .band:
            return BandLevel.clamp(w + (up ? 1 : -1))
        case .barbell:
            let empty = bar ?? self.bar
            let offset = Units.value(w) - empty
            let step = stepValue(e)
            let index = up ? (offset / step).rounded(.down) + 1 : (offset / step).rounded(.up) - 1
            // One click is an explicit manual action. Never skip to a heavier
            // load when stepping down, including on a newly selected bar.
            guard up || index >= 0 else { return w }
            let direction = up ? 1.0 : -1.0
            for delta in 0...20 {
                let next = max(0, index) + direction * Double(delta)
                if next < 0 { break }
                let target = Units.pounds(empty + next * step)
                if perSide(target, bar: empty).left == 0 { return target }
            }
            return w
        case .machine, .cable:
            let pin = stepValue(e)
            let index = Units.value(w) / pin
            let next = up ? index.rounded(.down) + 1 : index.rounded(.up) - 1
            return next >= 1 ? Units.pounds(next * pin) : w
        default:
            if unit == .kg {
                let s = max(0.5, stepValue(e))
                let v = Units.value(w, .kg)
                let snapped = (v / s + 0.000_1).rounded(.down) * s
                if up { return Units.pounds(snapped + s, .kg) }
                let lower = abs(snapped - v) < 0.001 ? v - s : snapped
                return Units.pounds(max(0, lower), .kg)
            }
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
        // Zero is valid for added weight, unlike pin one on a stack.
        let first = e == .machine || e == .cable ? 1 : 0
        if unit == .kg {
            let s = max(0.5, stepValue(e))
            return Units.pounds(max(Double(first), (Units.value(w, .kg) / s).rounded()) * s, .kg)
        }
        let s = max(1, step(e))
        return max(first, Int((Double(w) / Double(s)).rounded())) * s
    }

    /// A first weight for a lift new to you: the lightest your kit makes,
    /// never a guess at what you can lift. The empty bar you set (45 lb, or
    /// 20 kg), the pair on your rack nearest 5 lb, the lightest bell, up to two
    /// pins on your stack. Your first sets move it up.
    static func start(_ e: Exercise) -> Int {
        switch e.equipment {
        case .barbell: return barPounds
        case .dumbbell: return dumbbellRack.nearest(e.startWeight)
        case .kettlebell: return kettlebells.first ?? e.startWeight
        case .cable, .machine:
            return Units.stackStart(catalogPounds: e.startWeight, pin: stepValue(e.equipment),
                                    unit: unit)
        case .weighted, .assisted:
            guard unit == .kg else { return e.startWeight }
            let s = KiloKit.barStep
            return Units.pounds((Units.value(e.startWeight, .kg) / s).rounded() * s, .kg)
        case .bodyweight: return 0
        case .band: return BandLevel.lightest
        }
    }
}

/// Build 22: resistance bands are logged by level, never in pounds. Level 1
/// is the lifter's lightest band, 5 the heaviest. Brands colour and rate
/// bands differently (a band's tension also rises as it stretches), so the
/// level is the lifter's own order of the bands they have. A band lift
/// builds reps to the top of its range, then moves to the next band.
nonisolated enum BandLevel {
    static let lightest = 1
    static let heaviest = 5
    private static let names = ["extra light", "light", "medium", "heavy", "extra heavy"]

    static func clamp(_ level: Int) -> Int { min(heaviest, max(lightest, level)) }

    /// "light".
    static func name(_ level: Int) -> String { names[clamp(level) - lightest] }

    /// "Band 2 · light".
    static func text(_ level: Int) -> String { "Band \(clamp(level)) · \(name(level))" }

    /// "Use band 2 (light)."
    static func instruction(_ level: Int) -> String { "Use band \(clamp(level)) (\(name(level)))." }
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
    /// A lift you made yourself (`CustomExercise`), not the library's.
    var isCustom = false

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
    var suggestedRestWork: RestPolicy.Work {
        let work: RestPolicy.Work
        switch pattern {
        case .power: work = .strength
        case .squat, .hinge: work = equipment == .barbell ? .strength : .compound
        case .horizontalPush, .verticalPush, .horizontalPull, .verticalPull, .lunge:
            work = equipment == .barbell && defaultReps <= 6 ? .strength : .compound
        default: work = .accessory
        }
        return work
    }

    var defaultSets: Int { 3 }
    var defaultReps: Int {
        switch pattern {
        case .horizontalPush, .verticalPush, .horizontalPull, .verticalPull, .squat, .hinge: 8
        case .power: 5
        case .carry, .core: 12
        default: 12
        }
    }

    /// The lightest sensible load for the kit, in pounds, for a lift with
    /// no history: the empty bar, a 5 lb pair, the lightest bell, up to two pins,
    /// one small plate on the belt. Never a guess at what you can lift;
    /// `Loading.start` puts it on your own kit and your first sets move it
    /// up. Assisted lifts start on a good amount of help.
    var startWeight: Int {
        switch equipment {
        case .barbell: 45
        case .dumbbell: 5
        case .kettlebell: 9
        case .cable: 10
        case .machine: 20
        case .bodyweight: 0
        case .weighted: 5
        case .assisted: 50
        case .band: BandLevel.lightest
        }
    }
}

/// Every lift Bruut knows, with plenty of dumbbell work.
enum ExerciseLibrary {
    private typealias E = Exercise

    static let all: [Exercise] = barbell + dumbbell + kettlebell + cable + machine + bodyweight + band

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
        // Build 22: the bodyweight rungs Full Body needs without weights.
        E(id: "bw-squat", name: "Bodyweight Squat", equipment: .bodyweight, muscle: "Quads", pattern: .squat),
        E(id: "bw-split", name: "Split Squat", equipment: .bodyweight, muscle: "Quads", pattern: .lunge, unilateral: true),
        E(id: "bw-reverse-lunge", name: "Reverse Lunge", equipment: .bodyweight, muscle: "Glutes", pattern: .lunge, unilateral: true),
        E(id: "bw-bridge", name: "Glute Bridge", equipment: .bodyweight, muscle: "Glutes", pattern: .glutes),
        E(id: "bw-couch-thrust", name: "Couch Hip Thrust", equipment: .bodyweight, muscle: "Glutes", pattern: .glutes),
        E(id: "bw-1leg-bridge", name: "Single-Leg Glute Bridge", equipment: .bodyweight, muscle: "Glutes", pattern: .glutes, unilateral: true),
        E(id: "bw-incline-pushup", name: "Incline Push-Up", equipment: .bodyweight, muscle: "Chest", pattern: .horizontalPush),
        E(id: "bw-decline-pushup", name: "Decline Push-Up", equipment: .bodyweight, muscle: "Chest", pattern: .horizontalPush),
        E(id: "bw-close-pushup", name: "Close-Grip Push-Up", equipment: .bodyweight, muscle: "Triceps", pattern: .horizontalPush),
        E(id: "bw-pike-pushup", name: "Pike Push-Up", equipment: .bodyweight, muscle: "Shoulders", pattern: .verticalPush),
        E(id: "bw-negative-pullup", name: "Negative Pull-Up", equipment: .bodyweight, muscle: "Back", pattern: .verticalPull),
        E(id: "bw-plank", name: "Plank", equipment: .bodyweight, muscle: "Core", pattern: .core),
        E(id: "bw-calf", name: "Calf Raise", equipment: .bodyweight, muscle: "Calves", pattern: .calves),
    ]

    /// Build 22: band lifts, logged by band level (`BandLevel`).
    static let band: [Exercise] = [
        E(id: "band-row", name: "Band Row", equipment: .band, muscle: "Back", pattern: .horizontalPull),
        E(id: "band-pulldown", name: "Band Pulldown", equipment: .band, muscle: "Back", pattern: .verticalPull),
        E(id: "band-press", name: "Band Overhead Press", equipment: .band, muscle: "Shoulders", pattern: .verticalPush),
        E(id: "band-curl", name: "Band Curl", equipment: .band, muscle: "Biceps", pattern: .biceps),
        E(id: "band-lateral", name: "Band Lateral Raise", equipment: .band, muscle: "Shoulders", pattern: .shoulderIso),
        E(id: "band-pull-apart", name: "Band Pull-Apart", equipment: .band, muscle: "Shoulders", pattern: .rearDelt),
    ]

    /// Looked up on every logger and list row, so it's a dictionary, not a
    /// scan. The library's lifts first, then the ones you made.
    static func named(_ name: String) -> Exercise? {
        byName[name.lowercased()] ?? CustomExercises.named(name)?.exercise
    }

    /// A library lift by name, never one of yours.
    static func builtIn(_ name: String) -> Exercise? { byName[name.lowercased()] }

    /// The library and your own lifts, yours last: what search and the
    /// add-a-lift lists show.
    static var everything: [Exercise] { all + CustomExercises.exercises }

    private static let byName: [String: Exercise] =
        Dictionary(all.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })

    /// Kit in the order alternatives are offered.
    private static let swapOrder: [Equipment] =
        [.dumbbell, .kettlebell, .cable, .machine, .barbell, .weighted, .bodyweight, .assisted, .band]

    /// The same movement on other kit: what to do when the bench or the
    /// machine is taken. The closest lifts come first (the same muscle, then
    /// both sides or one as the lift is), and each kit gives one lift before
    /// any gives a second, dumbbells first. `kit` is what the lifter can
    /// use; `taken` names lifts to leave out.
    static func alternatives(to name: String, limit: Int = 4, kit: ProgramKit = .gym,
                             without taken: [String] = []) -> [Exercise] {
        guard let e = named(name) else { return [] }
        let out = Set(taken.map { $0.lowercased() })
        // A curl for the forearms is no stand-in for one for the biceps.
        let sameMuscleOnly = [Exercise.Pattern.biceps, .triceps, .legIso].contains(e.pattern)
        let same = all.filter {
            $0.pattern == e.pattern && $0.id != e.id && $0.equipment != e.equipment && kit.allows($0)
                && (!sameMuscleOnly || $0.muscle == e.muscle) && !out.contains($0.name.lowercased())
        }
        var list: [Exercise] = []
        for closeness in 0...3 {
            let tier = same.filter {
                ($0.muscle == e.muscle ? 0 : 2) + ($0.unilateral == e.unilateral ? 0 : 1) == closeness
            }
            let byKit = swapOrder.map { k in tier.filter { $0.equipment == k } }
            for turn in 0..<(byKit.map(\.count).max() ?? 0) {
                list += byKit.compactMap { $0[safe: turn] }
            }
        }
        return Array(list.prefix(limit))
    }

    /// What a swap lists: everything but the lifts already there, the one
    /// going out among them. Swapping to one of those would put the same
    /// lift in twice.
    static func offered(_ list: [Exercise], without taken: [String]) -> [Exercise] {
        guard !taken.isEmpty else { return list }
        let out = Set(taken.map { $0.lowercased() })
        return list.filter { !out.contains($0.name.lowercased()) }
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
    /// weight for bodyweight lifts once Bruut knows it. Without a body
    /// weight a bodyweight set adds only what's on the belt.
    func load(of set: SetEntry) -> Int {
        switch equipment {
        case .dumbbell, .kettlebell: set.weight * (hands == 2 && !unilateral ? 2 : 1)
        case .bodyweight: Loading.bodyweight ?? 0
        // A band level is not a load: band sets add no volume.
        case .band: 0
        case .weighted: (Loading.bodyweight ?? 0) + set.weight
        case .assisted: Loading.bodyweight.map { max(0, $0 - set.weight) } ?? 0
        default: set.weight
        }
    }

    var isTimedHold: Bool { equipment == .bodyweight && FullBodyRules.timedLifts.contains(name) }

    func volume(of set: SetEntry) -> Int { isTimedHold ? 0 : load(of: set) * set.totalReps }

    /// True when the weight you enter is per hand: a dumbbell or bell pair.
    var isPair: Bool { (equipment == .dumbbell || equipment == .kettlebell) && hands == 2 && !unilateral }

    /// "80 lb each hand", "+25 lb", "40 lb assist", "Body weight"; in
    /// kilograms "36 kg each hand", "+10 kg". A pair says "each hand" in
    /// every sentence of the app; only a column's head and a badge's face
    /// shorten it to "EACH".
    func weightText(_ w: Int, unit: WeightUnit = Units.current) -> String {
        let n = Units.number(w, unit)
        let u = unit.symbol
        switch equipment {
        case .bodyweight: return "Body weight"
        case .band: return BandLevel.text(w)
        case .weighted: return "+\(n) \(u)"
        case .assisted: return "\(n) \(u) assist"
        default: return isPair ? "\(n) \(u) each hand" : "\(n) \(u)"
        }
    }

    /// Header over the weight column in the logger, in its caps: "LB",
    /// "LB EACH" when the number is per hand, "LB ASSIST", "+LB" (KG in
    /// kilograms). Plain bodyweight has no weight column, so its header is
    /// empty.
    var weightHeader: String { weightHeader(Units.current) }

    func weightHeader(_ unit: WeightUnit) -> String {
        let u = unit.caps
        switch equipment {
        case .bodyweight: return ""
        case .band: return "BAND"
        case .weighted: return "+\(u)"
        case .assisted: return "\(u) ASSIST"
        case .dumbbell, .kettlebell: return hands == 2 ? "\(u) EACH" : u
        default: return u
        }
    }

    /// Best, said the right way for the kit.
    var bestText: String {
        let b = Units.number(best)
        switch equipment {
        case _ where best == 0 && bestReps == 0: return "New lift"
        case .bodyweight, .band: return isTimedHold ? "Best \(bestReps) sec" : "Best \(bestReps) reps"
        case .assisted: return "Best \(b) assist"
        case .weighted: return "Best +\(b)"
        default: return isPair ? "Best \(b)s" : "Best \(b)"
        }
    }

    /// A new lift picked from the library, with no history yet.
    static func fresh(_ e: Exercise) -> Lift {
        return Lift(id: "\(e.id)-\(UUID().uuidString)", name: e.name, kit: e.equipment.rawValue,
             sets: e.defaultSets, reps: e.defaultReps,
             // A new dumbbell lift starts on a pair you own; in kilograms
             // every kit starts on a weight it can make.
             today: Loading.start(e),
             best: 0, bestReps: 0, bestWhen: "", e1rm: 0, gain: 0,
             trend: [], history: [], repBests: [], volume: "0", primary: e.muscle, secondary: e.pattern.rawValue.lowercased(),
             steps: [], cue: "", mistake: "", restSeconds: e.suggestedRestWork.rawValue,
             hands: e.hands, unilateral: e.unilateral, exerciseID: e.id, restOrigin: .suggested)
    }
}

extension SetEntry {
    /// Left and right together for one-side lifts.
    var totalReps: Int { reps + (repsRight ?? 0) }
}
