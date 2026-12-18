import Foundation
import Observation

// What the calculators work from. A page opens on what the app already
// knows (your latest weigh-in, your tape measurements, Apple Health's
// height) and keeps every change to itself: nothing typed here is saved
// unless you tap "Remember my details".

// MARK: - Fields

/// A number a calculator takes.
nonisolated enum CalcField: String, Hashable, Sendable {
    case age, height, weight, bodyFat, neck, waist, hips, load, reps

    /// The tape field's place on the body.
    var site: BodySite? {
        switch self {
        case .bodyFat: .bodyFat
        case .neck: .neck
        case .waist: .waist
        case .hips: .hips
        case .age, .height, .weight, .load, .reps: nil
        }
    }

    var title: String {
        switch self {
        case .age: "Age in years"
        case .height: "Height"
        case .weight, .load: "Weight"
        case .bodyFat: "Body fat"
        case .neck: "Neck"
        case .waist: "Waist"
        case .hips: "Hips"
        case .reps: "Reps"
        }
    }

    /// The value key's id.
    var identifier: String { self == .age ? "tdeeAge" : "calc-\(rawValue)" }
}

/// Sex as the formulas use it: either constant, or the middle ("Skip").
nonisolated enum CalcSex: String, Codable, CaseIterable, Hashable, Sendable {
    case male, female, skip

    var title: String { rawValue.capitalized }

    var sex: TDEE.Sex? {
        switch self {
        case .male: .male
        case .female: .female
        case .skip: nil
        }
    }
}

// MARK: - The inputs

/// One page's inputs. Numbers are kept in the unit on screen, exactly as
/// typed, so a result always matches what is shown.
nonisolated struct CalcInput: Equatable {
    let units: BodyUnits
    /// The unit lifts are in, for the one-rep max.
    let liftUnit: WeightUnit
    var values: [CalcField: Double] = [:]
    var sex: CalcSex = .skip
    /// Sex was picked on this page, so a late reading doesn't change it.
    var sexPicked = false
    var activity: TDEE.Activity = .moderate

    static let startAge = 30

    init(units: BodyUnits, liftUnit: WeightUnit = .lb) {
        self.units = units
        self.liftUnit = liftUnit
        values[.age] = Double(Self.startAge)
    }

    // MARK: In the formulas' units

    var age: Int? { values[.age].map { Int($0) } }
    var reps: Int? { values[.reps].map { Int($0) } }
    var bodyFat: Double? { values[.bodyFat] }
    var heightCm: Double? { values[.height].map(units.centimetres) }
    var weightKg: Double? { values[.weight].map(units.kilograms) }

    func centimetres(_ field: CalcField) -> Double? { values[field].map(units.centimetres) }

    // MARK: Each field's rules

    func unit(_ field: CalcField) -> String {
        switch field {
        case .age, .reps: ""
        case .height: units == .imperial ? "" : units.lengthSymbol
        case .weight: units.massSymbol
        case .load: liftUnit.symbol
        case .bodyFat: "%"
        case .neck, .waist, .hips: units.lengthSymbol
        }
    }

    /// What can be typed, in the unit on screen.
    func range(_ field: CalcField) -> ClosedRange<Double> {
        func inside(_ r: ClosedRange<Double>, _ shown: (Double) -> Double, _ grid: Double) -> ClosedRange<Double> {
            // Rounded inwards, so both ends are numbers you can type.
            let lo = (shown(r.lowerBound) / grid).rounded(.up) * grid
            let hi = (shown(r.upperBound) / grid).rounded(.down) * grid
            return lo...hi
        }
        switch field {
        case .age: return Double(TDEE.ages.lowerBound)...Double(TDEE.ages.upperBound)
        case .reps: return Double(OneRepMax.reps.lowerBound)...Double(OneRepMax.reps.upperBound)
        case .load: return 1...2_000
        case .height: return inside(TDEE.heights, units.length, 1)
        case .weight: return inside(TDEE.weights, units.mass, 1)
        case .bodyFat, .neck, .waist, .hips:
            guard let site = field.site else { return 0...1 }
            return inside(site.validRange, { units.shown($0, site: site) }, 0.5)
        }
    }

    /// One tap of − or +.
    func step(_ field: CalcField) -> Double {
        switch field {
        case .age, .reps, .height: 1
        case .weight: units == .imperial ? 1 : 0.5
        case .load: liftUnit == .kg ? KiloKit.barStep : 5
        case .bodyFat, .neck, .waist, .hips: 0.5
        }
    }

    func canStep(_ field: CalcField, up: Bool) -> Bool {
        guard let v = values[field] else { return false }
        let r = range(field)
        return up ? v < r.upperBound : v > r.lowerBound
    }

    /// The next step on the field's own grid: 184.6 goes to 185, then 186.
    mutating func move(_ field: CalcField, up: Bool) {
        guard let v = values[field] else { return }
        let by = step(field), r = range(field)
        let next = up ? ((v / by + 1e-9).rounded(.down) + 1) * by : ((v / by - 1e-9).rounded(.up) - 1) * by
        values[field] = min(r.upperBound, max(r.lowerBound, next))
    }

    /// A number as its field shows it: "184.6", "5′11″".
    func text(_ value: Double, _ field: CalcField) -> String {
        guard field == .height, units == .imperial else { return Units.trim(value) }
        let inches = Int(value.rounded())
        return "\(inches / 12)′\(inches % 12)″"
    }

    func text(_ field: CalcField) -> String? { values[field].map { text($0, field) } }

    /// For VoiceOver: "184.6 pounds", "5 feet 11 inches".
    func spoken(_ field: CalcField) -> String {
        guard let v = values[field] else { return "Not set" }
        switch field {
        case .age, .reps: return Units.trim(v)
        case .height:
            guard units == .imperial else { return "\(Units.trim(v)) \(units.lengthSpoken)" }
            let inches = Int(v.rounded())
            return "\(inches / 12) feet \(inches % 12) inches"
        case .weight: return "\(Units.trim(v)) \(units.massSpoken)"
        case .load: return "\(Units.trim(v)) \(liftUnit.spoken)"
        case .bodyFat: return "\(Units.trim(v)) percent"
        case .neck, .waist, .hips: return "\(Units.trim(v)) \(units.lengthSpoken)"
        }
    }

    // MARK: Results

    var energy: TDEE? {
        TDEE(age: age, sex: sex.sex, activity: activity, heightCm: heightCm, weightKg: weightKg, bodyFat: bodyFat)
    }

    func protein(_ goal: ProteinEstimate.Goal) -> ProteinEstimate? {
        ProteinEstimate(weightKg: weightKg, heightCm: heightCm, sex: sex.sex, goal: goal, bodyFatPercent: bodyFat)
    }

    func macros(_ goal: TDEE.Goal) -> MacroSplit? {
        guard let energy, let protein = protein(ProteinEstimate.Goal(goal)) else { return nil }
        return MacroSplit(kcal: energy.kcal(goal), protein: protein)
    }

    var bmi: Double? {
        guard let weightKg, let heightCm else { return nil }
        return BodyMath.bmi(kg: weightKg, m: heightCm / 100)
    }

    var lean: LeanIndex? { LeanIndex(weightKg: weightKg, heightCm: heightCm, bodyFat: bodyFat) }

    var tapeBodyFat: Double? {
        NavyBodyFat.percent(sex: sex.sex, heightCm: heightCm, neckCm: centimetres(.neck), waistCm: centimetres(.waist),
                            hipsCm: centimetres(.hips))
    }

    var oneRepMax: OneRepMax? { OneRepMax(weight: values[.load], reps: reps) }

    /// The first thing a result still needs, as a few words; nil when it
    /// has everything.
    func missing(_ fields: [CalcField]) -> String? {
        fields.first { values[$0] == nil }.map { "Add your \($0.title.lowercased())" }
    }
}

// MARK: - What the app knows

extension CalcInput {
    /// Your latest weigh-in and tape measurements, Apple Health's height and
    /// sex, and any details you asked to be remembered. Weights and sizes
    /// open on the tenth every other screen shows.
    @MainActor static func known() -> CalcInput {
        let store = BodyStore.shared
        let numbers = BodyNumbers.shared
        return known(store: store, stats: numbers.stats, sample: numbers.isSample, details: CalcDetails.shared.saved,
                     liftUnit: Units.current)
    }

    @MainActor static func known(store: BodyStore, stats: BodyStats, sample: Bool, details: CalcDetails.Saved?,
                      liftUnit: WeightUnit) -> CalcInput {
        let units = store.units
        var input = CalcInput(units: units, liftUnit: liftUnit)
        func tenth(_ v: Double) -> Double { (v * 10).rounded() / 10 }
        // The store is the truth for weight and body fat; Health's own
        // profile fills in only when nothing is logged (never the demo's).
        if let kg = store.latest?.value {
            input.values[.weight] = tenth(units.mass(kg))
        } else if !sample, let lb = stats.weightLb {
            input.values[.weight] = tenth(units.mass(lb * BodyUnits.kgPerLb))
        }
        if let fat = store.latest(.bodyFat)?.value ?? (sample ? nil : stats.bodyFat), TDEE.bodyFats.contains(fat) {
            input.values[.bodyFat] = tenth(fat)
        }
        if let cm = details?.heightCm ?? stats.heightCm, TDEE.heights.contains(cm) {
            // Whole inches, as a height is said; whole or tenth centimetres.
            input.values[.height] = units == .imperial ? units.length(cm).rounded() : tenth(cm)
        }
        for field in [CalcField.neck, .waist, .hips] {
            if let site = field.site, let cm = store.latest(site)?.value {
                input.values[field] = tenth(units.shown(cm, site: site))
            }
        }
        if let details {
            input.values[.age] = Double(details.age)
            input.sex = details.sex
            input.activity = TDEE.Activity(rawValue: details.activity) ?? .moderate
        } else if let male = stats.male {
            input.sex = male ? .male : .female
        }
        return input
    }

    /// A reading that arrived after the page opened fills what is still
    /// empty. It never replaces anything on screen.
    nonisolated mutating func fill(from other: CalcInput) {
        guard other.units == units else { return }
        for (field, value) in other.values where values[field] == nil { values[field] = value }
        if !sexPicked { sex = other.sex }
    }

    nonisolated var details: CalcDetails.Saved {
        CalcDetails.Saved(age: age ?? Self.startAge, heightCm: heightCm, sex: sex, activity: activity.rawValue)
    }
}

// MARK: - Remembered details

/// Age, height, sex and training, kept on this phone only when you tap
/// "Remember my details" on a calculator. Erase all data clears it with
/// the rest of the app's settings. UI tests keep it in memory.
@Observable
final class CalcDetails {
    static let shared = CalcDetails()
    static let key = "calcDetails.v1"

    nonisolated struct Saved: Codable, Equatable, Sendable {
        var age: Int
        var heightCm: Double?
        var sex: CalcSex
        var activity: Int
    }

    private(set) var saved: Saved?
    @ObservationIgnored private let defaults: UserDefaults?

    /// `defaults` nil keeps everything in memory.
    init(defaults: UserDefaults? = Motion.uiTesting || GymMaxxApp.hostsUnitTests ? nil : UserDefaults.standard) {
        self.defaults = defaults
        reload()
    }

    /// Reads the saved details again, so an erase elsewhere shows at once.
    func reload() {
        guard let defaults else { return }
        let next = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
        if next != saved { saved = next }
    }

    func save(_ details: Saved) {
        saved = details
        guard let defaults, let data = try? JSONEncoder().encode(details) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

// MARK: - Typing

/// What the number pad is typing into a field. The first digit replaces
/// the value it opened on. A height in feet and inches is typed as its
/// digits: 5 1 1 is 5′11″.
nonisolated struct CalcDraft: Equatable {
    private(set) var text: String
    /// Still the value it opened with.
    private(set) var fresh = true
    let decimals: Int
    let whole: Int
    let feet: Bool

    init(_ value: Double?, field: CalcField, units: BodyUnits) {
        let feet = field == .height && units == .imperial
        self.feet = feet
        switch field {
        case .reps, .bodyFat: whole = 2
        case .load: whole = 4
        case .age, .height, .weight, .neck, .waist, .hips: whole = 3
        }
        switch field {
        case .age, .reps: decimals = 0
        case .weight: decimals = 2
        case .height: decimals = feet ? 0 : 1
        case .load, .bodyFat, .neck, .waist, .hips: decimals = 1
        }
        guard let value else { text = ""; return }
        if feet {
            let inches = Int(value.rounded())
            text = "\(inches / 12)\(inches % 12)"
        } else {
            text = Units.trim(value)
        }
    }

    /// In the unit on screen (inches for feet); nil while it doesn't read.
    var value: Double? {
        guard !text.isEmpty else { return nil }
        guard feet else { return Double(text.hasSuffix(".") ? String(text.dropLast()) : text) }
        guard let first = text.first, let ft = Int(String(first)) else { return nil }
        let rest = text.dropFirst()
        guard let inches = rest.isEmpty ? 0 : Int(String(rest)), inches < 12 else { return nil }
        return Double(ft * 12 + inches)
    }

    /// The number as typed so far; "–" when empty.
    var display: String {
        guard !text.isEmpty else { return "–" }
        guard feet, let first = text.first else { return text }
        let rest = text.dropFirst()
        return rest.isEmpty ? "\(first)′" : "\(first)′\(rest)″"
    }

    /// A step key (build 29's set pad): the number moves by `by`, never
    /// below zero, kept to the field's decimals.
    mutating func step(_ by: Double) {
        let v = max(0, (value ?? 0) + by)
        if feet {
            let inches = Int(v.rounded())
            text = "\(inches / 12)\(inches % 12)"
        } else {
            let scale = pow(10, Double(decimals))
            text = Units.trim((v * scale).rounded() / scale)
        }
        fresh = false
    }

    /// A key: "0"..."9", "." or "⌫". False when it did nothing.
    @discardableResult
    mutating func press(_ key: String) -> Bool {
        if key == "⌫" {
            guard !text.isEmpty else { return false }
            if fresh { text = "" } else { text.removeLast() }
            fresh = false
            return true
        }
        let start = fresh ? "" : text
        if key == "." {
            guard decimals > 0, !start.contains(".") else { return false }
            text = start.isEmpty ? "0." : start + "."
            fresh = false
            return true
        }
        guard key.count == 1, let c = key.first, c.isASCII, c.isNumber else { return false }
        if let dot = start.firstIndex(of: ".") {
            guard start[start.index(after: dot)...].count < decimals else { return false }
            text = start + key
        } else if start == "0" || start.isEmpty {
            text = key
        } else {
            guard start.count < whole else { return false }
            text = start + key
        }
        fresh = false
        return true
    }
}
