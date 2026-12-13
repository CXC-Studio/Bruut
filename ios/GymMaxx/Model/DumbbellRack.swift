import Foundation

/// The dumbbells you can actually pick up: every size on your rack's line,
/// and the ones your gym is missing. Weights are per hand.
///
/// Sizes are stored in tenths of the rack's unit (525 is 52.5), so half
/// sizes and kilogram racks fit without a new format. Weights are stored
/// as whole pounds, so the app reads the rack through the Int pound
/// accessors below (`pounds`, `nearest`, `next(after:)` and so on): a pound
/// rack's whole sizes, or a kilogram rack's sizes (whole or .5) each as the
/// nearest whole pound, which reads back as the same kilograms (`Units`).
///
/// Saved as JSON in UserDefaults under `Loading.dumbbellRackKey`:
/// `{"missing":[350],"preset":"fixed-50","slots":[50,100,…,500],"unit":"lb","version":1}`.
nonisolated struct DumbbellRack: Codable, Hashable, Sendable {
    nonisolated enum Unit: String, Codable, Sendable { case lb, kg }

    /// Half sizes like 7.5 and 52.5 only once weights are no longer whole
    /// pounds. Until then presets drop them and Add refuses them.
    static let fractionalSizes = false
    static let version = 1

    /// The unit the sizes are in: lb, or kg for the kilogram rack.
    private(set) var unit: Unit
    /// Every size on the line, owned or missing, ascending, in tenths.
    private(set) var slots: [Int]
    /// Sizes on the line your gym doesn't have, ascending, in tenths.
    private(set) var missing: [Int]
    /// The preset the rack came from. Nil once you add a size of your own.
    private(set) var presetID: String?

    init(slots: [Int], missing: [Int] = [], presetID: String? = nil, unit: Unit = .lb) {
        var line = Self.clean(slots)
        if line.isEmpty { line = Self.line(5, 120, every: 5) }
        var gone = Self.clean(missing).filter { line.contains($0) }
        // You always have at least one size.
        if gone.count >= line.count { gone = [] }
        self.unit = unit
        self.slots = line
        self.missing = gone
        self.presetID = presetID
    }

    init(preset: Preset) {
        self.init(slots: preset.slots.filter { Self.allowed($0, preset.unit) }, presetID: preset.id, unit: preset.unit)
    }

    // MARK: Saving

    nonisolated private enum CodingKeys: String, CodingKey { case version, unit, slots, missing, preset }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard try c.decodeIfPresent(Int.self, forKey: .version) ?? 1 == Self.version else {
            throw DecodingError.dataCorruptedError(forKey: .version, in: c, debugDescription: "Unknown rack version")
        }
        let unit = try c.decodeIfPresent(Unit.self, forKey: .unit) ?? .lb
        let slots = try c.decodeIfPresent([Int].self, forKey: .slots) ?? []
        let missing = try c.decodeIfPresent([Int].self, forKey: .missing) ?? []
        let preset = try c.decodeIfPresent(String.self, forKey: .preset)
        let sizes = Set(slots), unavailable = Set(missing)
        guard !sizes.isEmpty, sizes.count == slots.count, unavailable.count == missing.count,
              unavailable.isStrictSubset(of: sizes),
              slots.allSatisfy({ (1...Self.largest).contains($0) && Self.allowed($0, unit) }) else {
            throw DecodingError.dataCorruptedError(forKey: .slots, in: c, debugDescription: "Invalid rack sizes")
        }
        self.init(slots: slots, missing: missing, presetID: preset, unit: unit)
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Self.version, forKey: .version)
        try c.encode(unit, forKey: .unit)
        try c.encode(slots, forKey: .slots)
        try c.encode(missing, forKey: .missing)
        try c.encodeIfPresent(presetID, forKey: .preset)
    }

    /// The JSON text stored in UserDefaults.
    var storageText: String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    init?(storageText: String) {
        guard !storageText.isEmpty,
              let rack = try? JSONDecoder().decode(DumbbellRack.self, from: Data(storageText.utf8)) else { return nil }
        self = rack
    }

    // MARK: What you have

    /// Sizes you have, ascending, in tenths.
    var owned: [Int] { slots.filter { !missing.contains($0) } }

    /// Sizes you have as stored weights, whole pounds, ascending. What the
    /// app reads. A kilogram size is the nearest whole pound to it.
    var pounds: [Int] {
        switch unit {
        case .lb: return owned.filter { $0 % 10 == 0 }.map { $0 / 10 }
        case .kg: return owned.filter { $0 % 5 == 0 }.map(Self.pounds(kiloTenths:))
        }
    }

    /// A kilogram size in tenths as whole pounds: 25 (2.5 kg) is 6.
    static func pounds(kiloTenths t: Int) -> Int { Units.pounds(Double(t) / 10, .kg) }

    /// The size in tenths of the rack's unit for a stored weight, as its
    /// keys are labelled: 6 lb on a kilogram rack is 25 (2.5 kg).
    func tenths(forPounds w: Int) -> Int {
        unit == .kg ? Int((Units.value(w, .kg) * 10).rounded()) : w * 10
    }

    /// The lightest pair you have, in pounds. 0 only if you have no whole sizes.
    var lightest: Int { pounds.first ?? 0 }
    /// The heaviest pair you have, in pounds. Suggestions stop here.
    var heaviest: Int { pounds.last ?? 0 }

    /// True when you have this size.
    func owns(_ w: Int) -> Bool { pounds.contains(w) }

    /// The heaviest size you have at or under w.
    func atOrBelow(_ w: Int) -> Int? { pounds.last { $0 <= w } }
    /// The lightest size you have at or over w.
    func atOrAbove(_ w: Int) -> Int? { pounds.first { $0 >= w } }

    /// The next size up from w that you have. Nil at the top of the rack.
    func next(after w: Int) -> Int? { pounds.first { $0 > w } }
    /// The next size down from w that you have. Nil at the bottom.
    func previous(before w: Int) -> Int? { pounds.last { $0 < w } }

    /// The size you have closest to w. A tie goes to the lighter pair; over
    /// the top of the rack it's the heaviest pair.
    func nearest(_ w: Int) -> Int {
        switch (atOrBelow(w), atOrAbove(w)) {
        case let (below?, above?): return (w - below) <= (above - w) ? below : above
        case let (below?, nil): return below
        case let (nil, above?): return above
        case (nil, nil): return w
        }
    }

    /// The pair to grab for w: the heaviest you have at or under it, or the
    /// lightest you have when w is under the rack.
    func pair(for w: Int) -> Int { atOrBelow(w) ?? pounds.first ?? w }

    /// One tap of + or −: the next size you have. Holds at the ends of the
    /// rack, and never moves the wrong way from a weight off the rack.
    func step(from w: Int, up: Bool) -> Int {
        guard let low = pounds.first, let high = pounds.last else { return w }
        if up { return next(after: w) ?? max(w, high) }
        return previous(before: w) ?? min(w, low)
    }

    /// How much heavier the next size up is than w, as a fraction: 0.25 for
    /// 20 to 25. Nil at the top of the rack, or when w is 0. Pass a size you
    /// have; for a weight off the rack it measures from w as given.
    func jump(from w: Int) -> Double? {
        guard w > 0, let up = next(after: w) else { return nil }
        return Double(up - w) / Double(w)
    }

    /// True when progression should add a rep, not weight: the next size is
    /// more than `limit` heavier (10% by default), or there's nothing heavier.
    func prefersReps(from w: Int, over limit: Double = 0.10) -> Bool {
        guard let j = jump(from: w) else { return true }
        return j > limit
    }

    /// The usual gap between sizes on the line, like 5. Stands in for the
    /// rack where one number is needed (warm-up rounding, Adapt) until those
    /// read the list. In whole pounds; a kilogram rack's gap is in
    /// `commonStepTenths`.
    var commonStep: Int {
        guard unit == .kg else { return Self.mostCommonGap(slots.filter { $0 % 10 == 0 }.map { $0 / 10 }, fallback: 5) }
        return max(1, Units.pounds(Double(commonStepTenths) / 10, .kg))
    }

    /// The usual gap in tenths of the rack's unit: 50 for every 5 lb, 25
    /// for every 2.5 kg.
    var commonStepTenths: Int {
        guard unit == .kg else { return commonStep * 10 }
        return Self.mostCommonGap(slots.filter { $0 % 5 == 0 }, fallback: 25)
    }

    private static func mostCommonGap(_ line: [Int], fallback: Int) -> Int {
        guard line.count > 1 else { return fallback }
        var counts: [Int: Int] = [:]
        for (a, b) in zip(line, line.dropFirst()) { counts[b - a, default: 0] += 1 }
        let best = counts.max { x, y in x.value == y.value ? x.key > y.key : x.value < y.value }
        return best?.key ?? fallback
    }

    /// One line for Settings: "5 to 50 lb, every 5", "5 to 50 lb, every 5,
    /// no 35s", "5 to 52 lb, 11 sizes", or "2.5 to 50 kg, every 2.5".
    var summary: String {
        // In tenths of the rack's unit: whole sizes for pounds, whole or .5
        // for kilograms.
        let p = unit == .kg ? owned.filter { $0 % 5 == 0 } : pounds.map { $0 * 10 }
        let t: (Int) -> String = { Self.text($0) }
        let u = unit.rawValue
        guard let low = p.first, let high = p.last else { return "No dumbbells yet" }
        if p.count == 1 { return "Just the \(t(low))s" }
        let step = max(unit == .kg ? 5 : 10, commonStepTenths)
        let grid = Array(stride(from: low, through: high, by: step))
        if p == grid { return "\(t(low)) to \(t(high)) \(u), every \(t(step))" }
        if p.allSatisfy({ ($0 - low) % step == 0 }) {
            let gaps = grid.filter { !p.contains($0) }
            let gapText = gaps.count <= 2
                ? "no " + gaps.map { "\(t($0))s" }.joined(separator: " or ")
                : "\(gaps.count) missing"
            return "\(t(low)) to \(t(high)) \(u), every \(t(step)), \(gapText)"
        }
        return "\(t(low)) to \(t(high)) \(u), \(p.count) sizes"
    }

    // MARK: Editing

    /// Tap a size: have it, or mark it missing. The last size you have stays.
    mutating func toggle(_ tenths: Int) {
        guard slots.contains(tenths) else { return }
        if let i = missing.firstIndex(of: tenths) {
            missing.remove(at: i)
            return
        }
        guard owned.count > 1 else { return }
        missing.append(tenths)
        missing.sort()
    }

    mutating func toggle(pounds w: Int) { toggle(w * 10) }

    /// Adds a size your gym has. A size on the line marked missing becomes
    /// yours again; a new size makes the rack Custom. False when the size
    /// can't be added (already yours, out of range, or a half size for now).
    @discardableResult
    mutating func add(_ tenths: Int) -> Bool {
        guard tenths > 0, tenths <= Self.largest, Self.allowed(tenths, unit) else { return false }
        if slots.contains(tenths) {
            guard let i = missing.firstIndex(of: tenths) else { return false }
            missing.remove(at: i)
            return true
        }
        slots.append(tenths)
        slots.sort()
        presetID = nil
        return true
    }

    @discardableResult
    mutating func add(pounds w: Int) -> Bool {
        guard (1...Self.largest / 10).contains(w) else { return false }
        return add(w * 10)
    }

    /// A keyboard or paste can contain arbitrary decimals or non-finite text.
    /// Never round an unsupported size onto a different pair.
    static func enteredSize(_ token: String, unit: WeightUnit) -> Int? {
        guard let load = EnteredLoad(token.trimmingCharacters(in: .whitespaces), unit: unit),
              load.milliUnits > 0, load.milliUnits <= Int64(largest * 100),
              load.milliUnits % (unit == .kg ? 500 : 1000) == 0 else { return nil }
        return Int(load.milliUnits / 100)
    }

    /// Takes a size off the list altogether, rather than marking it missing.
    /// The rack becomes Custom. The last size you have stays.
    mutating func remove(_ tenths: Int) {
        guard let i = slots.firstIndex(of: tenths) else { return }
        if !missing.contains(tenths), owned.count <= 1 { return }
        slots.remove(at: i)
        missing.removeAll { $0 == tenths }
        presetID = nil
    }

    /// Keeps the sizes but stops calling the rack by a preset's name.
    mutating func makeCustom() { presetID = nil }

    // MARK: Presets

    nonisolated struct Preset: Identifiable, Hashable, Sendable {
        let id: String
        let name: String
        let detail: String
        /// Every size, in tenths, including half sizes the app can't log yet.
        let slots: [Int]
        /// The unit its sizes are in.
        var unit: Unit = .lb
    }

    /// The preset the rack came from, if it still has that preset's line.
    var preset: Preset? { Self.presets(for: unit).first { $0.id == presetID } }

    /// The presets for a unit's rack.
    static func presets(for unit: Unit) -> [Preset] { unit == .kg ? kgPresets : presets }

    /// "Fixed 5–50", or "Custom".
    var name: String { preset?.name ?? "Custom" }

    /// True when the preset has half sizes (7.5, 52.5) the rack leaves out
    /// until weights stop being whole pounds.
    var leavesOutHalfSizes: Bool {
        preset?.slots.contains { !Self.allowed($0, unit) } ?? false
    }

    /// Kept short. The first is what a new install starts with, and what the
    /// old default (jumps of 5, heaviest 120) becomes.
    static let presets: [Preset] = [
        Preset(id: "gym-120", name: "Gym rack 5–120", detail: "Fixed pairs, every 5", slots: line(5, 120, every: 5)),
        Preset(id: "fixed-50", name: "Fixed 5–50", detail: "Fixed pairs, every 5", slots: line(5, 50, every: 5)),
        Preset(id: "fixed-100", name: "Fixed 5–100", detail: "Fixed pairs, every 5", slots: line(5, 100, every: 5)),
        Preset(id: "fixed-100-by-10", name: "Fixed 10–100", detail: "Fixed pairs, every 10", slots: line(10, 100, every: 10)),
        Preset(id: "dial-52", name: "Adjustable 5–52.5", detail: "Dial set. Half sizes arrive with 2.5 lb logging",
               slots: [50, 75, 100, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500, 525]),
        Preset(id: "selector-90", name: "Adjustable 10–90", detail: "Selector set, every 10", slots: line(10, 90, every: 10)),
    ]

    /// Kilogram racks: fixed pairs every 2.5 kg, every 2 kg, every kilo.
    static let kgPresets: [Preset] = [
        Preset(id: "kg-gym-50", name: "Gym rack 2.5–50 kg", detail: "Fixed pairs, every 2.5", slots: Array(stride(from: 25, through: 500, by: 25)), unit: .kg),
        Preset(id: "kg-fixed-40", name: "Fixed 2–40 kg", detail: "Fixed pairs, every 2", slots: Array(stride(from: 20, through: 400, by: 20)), unit: .kg),
        Preset(id: "kg-fixed-20", name: "Fixed 1–20 kg", detail: "Fixed pairs, every 1", slots: Array(stride(from: 10, through: 200, by: 10)), unit: .kg),
    ]

    /// What a new install has, and the old default setting.
    static let standard = DumbbellRack(preset: presets[0])

    /// What a kilogram install has.
    static let standardKg = DumbbellRack(preset: kgPresets[0])

    /// The old setting was a jump between pairs and a heaviest pair: the rack
    /// started at one jump and went up by it, and the heaviest pair could sit
    /// off that grid. Becomes the same sizes, under a preset's name when one
    /// matches.
    static func legacy(step: Int, heaviest: Int) -> DumbbellRack {
        let s = min(largest / 10, max(1, step))
        let top = min(largest / 10, max(s, heaviest))
        var sizes = Array(stride(from: s, through: top, by: s))
        if sizes.last != top { sizes.append(top) }
        let tenths = sizes.map { $0 * 10 }
        let match = presets.first { preset in preset.slots.filter { allowed($0) } == tenths }
        return DumbbellRack(slots: tenths, presetID: match?.id)
    }

    // MARK: Helpers

    /// 3000 tenths: a 300 lb dumbbell is the most anyone adds.
    static let largest = 3000

    /// Whole pounds from lo to hi, every step, in tenths.
    static func line(_ lo: Int, _ hi: Int, every step: Int) -> [Int] {
        Array(stride(from: lo, through: hi, by: max(1, step))).map { $0 * 10 }
    }

    /// "50" or "52.5".
    static func text(_ tenths: Int) -> String {
        tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10).\(tenths % 10)"
    }

    /// Whole pounds (half sizes come with half-pound logging), or whole and
    /// half kilograms: a kilogram size stays the same kilograms once stored.
    static func allowed(_ tenths: Int, _ unit: Unit = .lb) -> Bool {
        unit == .kg ? tenths % 5 == 0 : (fractionalSizes || tenths % 10 == 0)
    }

    private static func clean(_ list: [Int]) -> [Int] {
        Array(Set(list.filter { $0 > 0 && $0 <= largest })).sorted()
    }
}
