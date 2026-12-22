import Foundation

/// Pounds or kilograms: the unit weights are shown and typed in.
nonisolated enum WeightUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case lb, kg

    var id: String { rawValue }
    /// "lb", "kg", after a number.
    var symbol: String { rawValue }
    /// "LB", "KG", in a column's caps.
    var caps: String { rawValue.uppercased() }
    /// "pounds", "kilograms".
    var spoken: String { self == .lb ? "pounds" : "kilograms" }
    /// "pound", "kilogram".
    var spokenOne: String { self == .lb ? "pound" : "kilogram" }
    /// "Pounds", "Kilograms".
    var title: String { self == .lb ? "Pounds" : "Kilograms" }

    /// The phone's region decides a new install's unit: pounds where the
    /// measurement system is the US one, kilograms everywhere else (the UK
    /// included: its gyms load kilogram plates).
    static func forRegion(_ locale: Locale = .current) -> WeightUnit {
        locale.measurementSystem == .us ? .lb : .kg
    }
}

/// The one place weights are converted, rounded and written.
///
/// Every weight is stored as it always was: whole pounds (`LoggedSet.weight`,
/// plans, programs, records, training maxes, the log's volume). Nothing saved
/// before kilograms existed changes, and every rule, record and test keeps
/// working in pounds. Kilograms are a way of showing and typing them:
///
/// - **Shown.** A stored weight in kilograms sits on a half-kilo grid: 220 lb
///   is 99.79 kg, shown as 100. Totals (volume, tonnage) are whole kilograms.
/// - **Typed.** Kilograms go in on the same grid (whole or .5) and are stored
///   as the nearest whole pound: 100 kg is 220 lb.
/// - **No drift.** A pound is 0.4536 kg, so the nearest whole pound to any
///   half-kilo weight is at most 0.227 kg from it, closer than the next grid
///   line (0.25 kg away). 100 kg is stored as 220 lb and reads back as 100
///   kg every time, however often it's read, edited and saved again.
nonisolated enum Units {
    /// UserDefaults key: "lb" or "kg". Mirrored into the App Group so the
    /// widgets and the Live Activity write the same unit.
    static let key = "weightUnit"
    static let lbPerKg = 2.204_622_621_848_776
    static let kgPerLb = 0.453_592_37
    /// The half kilo every kilogram weight is shown and typed on.
    static let kgGrid = 0.5

    nonisolated(unsafe) private static let shared = UserDefaults(suiteName: "group.com.skyhuddle.bruut")

    /// The widgets and the Live Activity run in an extension, which reads
    /// the unit the app mirrored into the App Group. The app reads only its
    /// own setting.
    private static let inExtension = Bundle.main.bundlePath.hasSuffix(".appex")

    /// Read exactly one domain. A widget's private defaults can be stale
    /// and must never override the unit mirrored by the phone.
    static func preference(inExtension: Bool, local: @autoclosure () -> String?,
                           mirrored: @autoclosure () -> String?) -> String? {
        inExtension ? mirrored() : local()
    }

    private static var saved: String? {
        preference(inExtension: inExtension, local: UserDefaults.standard.string(forKey: key),
                   mirrored: shared?.string(forKey: key))
    }

    /// A missing or unknown preference shows stored pounds with a pound label.
    static var current: WeightUnit { saved.flatMap(WeightUnit.init(rawValue:)) ?? .lb }

    static var isSet: Bool { saved != nil }

    /// Saves the unit for the app, the widgets and the Live Activity.
    static func set(_ unit: WeightUnit) {
        guard !inExtension else { return }
        UserDefaults.standard.set(unit.rawValue, forKey: key)
        shared?.set(unit.rawValue, forKey: key)
    }

    /// Copies the saved unit into the App Group (a unit picked before the
    /// widgets read it, or set from the launch arguments).
    static func mirror() {
        guard !inExtension else { return }
        shared?.set(current.rawValue, forKey: key)
    }

    // MARK: Converting

    /// Kilograms on the half-kilo grid.
    static func onGrid(_ kg: Double) -> Double { (kg / kgGrid).rounded() * kgGrid }

    /// A stored weight (whole pounds) as the number shown: the pounds
    /// themselves, or kilograms on the half-kilo grid.
    static func value(_ pounds: Int, _ unit: WeightUnit = Units.current) -> Double {
        switch unit {
        case .lb: Double(pounds)
        case .kg: onGrid(Double(pounds) * kgPerLb)
        }
    }

    /// The same for a weight kept as a Double in pounds (a bar, a plate).
    static func value(pounds: Double, _ unit: WeightUnit = Units.current) -> Double {
        switch unit {
        case .lb: pounds
        case .kg: onGrid(pounds * kgPerLb)
        }
    }

    /// A weight typed or picked in the unit, stored as whole pounds.
    static func pounds(_ value: Double, _ unit: WeightUnit = Units.current) -> Int {
        switch unit {
        case .lb: Int(value.rounded())
        case .kg: Int((value * lbPerKg).rounded())
        }
    }

    /// A stored weight with an amount in the unit added (negative to take
    /// off), stored again: 102.5 kg + 2.5 is 105 kg, whatever pounds 102.5
    /// was stored as.
    static func adding(_ amount: Double, to pounds: Int, _ unit: WeightUnit = Units.current) -> Int {
        Self.pounds(value(pounds, unit) + amount, unit)
    }

    /// A whole-unit total (volume, tonnage): pounds, or whole kilograms.
    static func whole(_ pounds: Int, _ unit: WeightUnit = Units.current) -> Int {
        switch unit {
        case .lb: pounds
        case .kg: Int((Double(pounds) * kgPerLb).rounded())
        }
    }

    // MARK: Words

    /// "225", "102.5", "100": no unit, no grouping, as a set's box shows it.
    static func number(_ pounds: Int, _ unit: WeightUnit = Units.current) -> String {
        trim(value(pounds, unit))
    }

    /// "225 lb", "102.5 kg".
    static func text(_ pounds: Int, _ unit: WeightUnit = Units.current) -> String {
        "\(number(pounds, unit)) \(unit.symbol)"
    }

    /// "225 pounds", "102.5 kilograms", for VoiceOver.
    static func spoken(_ pounds: Int, _ unit: WeightUnit = Units.current) -> String {
        "\(number(pounds, unit)) \(unit.spoken)"
    }

    /// A total, whole and grouped: "12,345". Volume and tonnage.
    static func total(_ pounds: Int, _ unit: WeightUnit = Units.current) -> String {
        whole(pounds, unit).formatted()
    }

    /// The gap between two stored weights as shown, never negative: 102.5
    /// against 100 is "2.5", 230 against 225 is "5".
    static func gap(_ a: Int, _ b: Int, _ unit: WeightUnit = Units.current) -> String {
        trim(abs(value(a, unit) - value(b, unit)))
    }

    /// A shown number: whole, or with its one decimal ("2.5", "1.25" stays
    /// to two for a plate).
    static func trim(_ v: Double) -> String {
        let hundredths = Int((abs(v) * 100).rounded())
        let sign = v < 0 && hundredths > 0 ? "-" : ""
        if hundredths % 100 == 0 { return sign + "\(hundredths / 100)" }
        if hundredths % 10 == 0 { return sign + "\(hundredths / 100).\(hundredths % 100 / 10)" }
        let cents = hundredths % 100
        return sign + "\(hundredths / 100)." + (cents < 10 ? "0\(cents)" : "\(cents)")
    }

    /// A number typed on the pad in the unit, or nil when it doesn't read.
    /// Kilograms take one decimal, .0 or .5; pounds are whole.
    static func typed(_ text: String, _ unit: WeightUnit = Units.current) -> Double? {
        guard let entry = EnteredLoad(text, unit: unit) else { return nil }
        switch unit {
        case .lb: guard entry.milliUnits % 1000 == 0 else { return nil }
        case .kg: guard entry.milliUnits % 500 == 0 else { return nil }
        }
        return Double(entry.milliUnits) / 1000
    }

    /// Whether one more key fits what's typed so far: up to four digits,
    /// and in kilograms one point and then 0 or 5.
    static func accepts(_ key: String, after text: String, _ unit: WeightUnit = Units.current) -> Bool {
        guard key == "." || (key.utf8.count == 1 && key.utf8.allSatisfy({ (48...57).contains($0) })) else { return false }
        if key == "." {
            return unit == .kg && !text.contains(".") && text.count < 4
        }
        if let point = text.firstIndex(of: ".") {
            let decimals = text[text.index(after: point)...]
            return decimals.isEmpty && (key == "0" || key == "5")
        }
        return text.count < 4
    }
}

/// Distances on foot. Read from Health and kept in miles; written in miles
/// beside pounds and kilometers beside kilograms.
nonisolated enum DistanceWords {
    static let kmPerMile = 1.609_344

    static func value(_ miles: Double, _ unit: WeightUnit = Units.current) -> Double {
        unit == .kg ? miles * kmPerMile : miles
    }

    /// "3.4": one decimal, no unit.
    static func number(_ miles: Double, _ unit: WeightUnit = Units.current) -> String {
        value(miles, unit).formatted(.number.precision(.fractionLength(1)))
    }

    /// "mi", "km", after a number.
    static func symbol(_ unit: WeightUnit = Units.current) -> String { unit == .kg ? "km" : "mi" }

    /// "miles", "kilometers".
    static func word(_ unit: WeightUnit = Units.current) -> String { unit == .kg ? "kilometers" : "miles" }

    /// "3.4 mi", "5.5 km".
    static func text(_ miles: Double, _ unit: WeightUnit = Units.current) -> String {
        "\(number(miles, unit)) \(symbol(unit))"
    }

    /// "3.4 miles", "5.5 kilometers".
    static func spoken(_ miles: Double, _ unit: WeightUnit = Units.current) -> String {
        "\(number(miles, unit)) \(word(unit))"
    }
}

/// The bar and plates in kilograms: what a kilogram gym loads.
nonisolated enum KiloKit {
    /// Plates per side, heaviest first: the standard calibrated set.
    static let plates: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]
    /// The bars on offer, the men's Olympic bar first.
    static let bars: [Double] = [20, 15, 10]
    static let bar: Double = 20
    /// One tap of +/− for a bar, a belt or an assist: 2.5 kg (the smallest
    /// pair of change plates), where it's 5 lb.
    static let barStep: Double = 2.5
    /// Pin steps on offer for cable and machine stacks.
    static let cableSteps: [Double] = [2.5, 5, 10]
    static let machineSteps: [Double] = [2.5, 5, 10]
    static let cableStep: Double = 2.5
    static let machineStep: Double = 5
    /// Kettlebells in kilograms, the sizes bells are made in.
    static let bells: [Double] = [4, 6, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48]
}

/// Exact user entry, kept alongside the legacy whole-pound projection.
/// Preserve the entered token including trailing zeros and the decimal separator.
/// One pound is exactly 0.45359237 kg, so three input decimals need 11 places in kg.
nonisolated struct EnteredLoad: Hashable, Codable, Sendable {
    let token: String
    let unit: WeightUnit
    let milliUnits: Int64
    var scaledKilograms: Int64 { milliUnits * (unit == .kg ? 100_000_000 : 45_359_237) }

    /// Compare typed evidence with the actual mark displayed at Start.
    /// A converted display value does not change historical stored pounds.
    /// A half-kilogram grid uses integer half-up rounding for nonnegative loads.
    func matchesTarget(pounds: Int, displayUnit: String?) -> Bool {
        guard (0...100_000).contains(pounds), let displayUnit,
              let startUnit = WeightUnit(rawValue: displayUnit) else { return false }
        let source = Int64(pounds) * 45_359_237_000
        if startUnit == .lb { return source == scaledKilograms }
        let halfKilo: Int64 = 50_000_000_000
        return ((source + halfKilo / 2) / halfKilo) * halfKilo == scaledKilograms
    }

    init?(_ token: String, unit: WeightUnit) {
        guard !token.isEmpty, token.utf8.count <= 8,
              token.utf8.allSatisfy({ (48...57).contains($0) || $0 == 46 || $0 == 44 }) else { return nil }
        let parts = token.replacingOccurrences(of: ",", with: ".")
            .split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, let whole = parts.first, whole.count <= 4 else { return nil }
        let fraction = parts.count == 2 ? String(parts[1]) : ""
        guard fraction.count <= 3, !whole.isEmpty || !fraction.isEmpty,
              let wholeValue = Int64(whole.isEmpty ? "0" : String(whole)),
              let fractionValue = Int64((fraction + "000").prefix(3)) else { return nil }
        self.token = token
        self.unit = unit
        self.milliUnits = wholeValue * 1000 + fractionValue
    }

    private enum CodingKeys: CodingKey { case token, unit }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let text = try c.decode(String.self, forKey: .token)
        let u = try c.decode(WeightUnit.self, forKey: .unit)
        guard let load = Self(text, unit: u) else {
            throw DecodingError.dataCorruptedError(forKey: .token, in: c, debugDescription: "Invalid load")
        }
        self = load
    }
}

extension Units {
    /// No personal strength inference. Use the lower of the previous two-pin
    /// default and the catalog start snapped to the shared, configured step.
    /// A stack's first selectable load can still differ from its step size.
    static func stackStart(catalogPounds: Int, pin: Double, unit: WeightUnit) -> Int {
        let grid = unit == .kg ? 0.5 : 1.0
        guard pin.isFinite, pin >= grid, pin <= 1000 else { return 0 }
        let count = min(2, max(1, (value(catalogPounds, unit) / pin).rounded()))
        return pounds(count * pin, unit)
    }
}
