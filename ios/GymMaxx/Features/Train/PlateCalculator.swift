import Foundation

// The touchable plate calculator's maths, kept apart from the view so it can
// be tested: what's on one side of the bar, adding and taking off plates, the
// total, and the limits (plates you own, how many a sleeve takes).

/// One side of a loaded bar, mirrored on the other. Plates sit heaviest
/// first, inside out, the order `Plates.perSide` returns and the bar render
/// draws; a plate added later slots in by weight, as you'd rack it.
nonisolated struct PlateStack: Hashable, Sendable {
    /// The most plates one sleeve takes here. Ten 45s a side is 945 lb on a
    /// 45 lb bar, past what fits on most sleeves; the render squeezes past
    /// about six, so this keeps the bar readable without blocking real loads.
    static let maxPerSide = 10

    /// The empty bar's weight.
    let bar: Double
    /// Plate sizes you own, heaviest first, each once.
    let owned: [Double]
    /// Pairs of each size you own, when known. Settings keeps only which
    /// sizes you have, not how many, so this is empty today: then the sleeve
    /// is the only limit.
    let pairs: [Double: Int]
    /// One side's plates, heaviest first.
    private(set) var perSide: [Double]

    /// A bar with these plates on each side. Plates you don't own, or past a
    /// limit, are left off.
    init(bar: Double, owned: [Double], pairs: [Double: Int] = [:], perSide: [Double] = []) {
        self.bar = max(0, bar)
        self.owned = Array(Set(owned.filter { $0 > 0 })).sorted(by: >)
        self.pairs = pairs
        self.perSide = []
        for plate in perSide.sorted(by: >) {
            add(plate)
        }
    }

    /// Closest achievable total no higher than requested, then fewest
    /// plates. Known pair counts and sleeve capacity constrain the search.
    /// A request below the bar opens on the empty bar.
    static func fewest(for weight: Double, bar: Double, owned: [Double], pairs: [Double: Int] = [:]) -> PlateStack {
        let kinds = Set(owned.filter { $0.isFinite && (0.25...1000).contains($0) && ($0 * 4).rounded() == $0 * 4 })
        var stack = PlateStack(bar: bar, owned: Array(kinds), pairs: pairs)
        guard weight.isFinite, weight > stack.bar else { return stack }
        let limit = min((weight - stack.bar) / 2, (stack.owned.first ?? 0) * Double(maxPerSide))
        // Quarter-unit integers keep 1.25 kg plates exact. Each iteration
        // consumes one physical pair at most once.
        let target = Int((limit * 4).rounded(.down))
        var best: [Int: [Double]] = [0: []]
        for plate in stack.owned {
            let coin = Int(plate * 4)
            let count = min(maxPerSide, max(0, stack.pairLimit(plate) ?? maxPerSide))
            for _ in 0..<count {
                var improved = false
                for (subtotal, list) in best where list.count < maxPerSide && subtotal + coin <= target {
                    let next = subtotal + coin
                    let existing = best[next]
                    let size = list.count + 1
                    guard size <= (existing?.count ?? Int.max) else { continue }
                    // Equal plate counts favour the heaviest inside plate,
                    // then the next heaviest, independent of discovery order.
                    let candidate = list + [plate]
                    if let existing, size == existing.count,
                       !existing.lexicographicallyPrecedes(candidate) { continue }
                    best[next] = candidate
                    improved = true
                }
                if !improved { break }
            }
        }
        stack.perSide = best[best.keys.max() ?? 0] ?? []
        return stack
    }

    // MARK: Totals

    /// What's on one side.
    var sideTotal: Double { perSide.reduce(0, +) }
    /// Bar and both sides.
    var total: Double { bar + 2 * sideTotal }
    /// The total as the logger takes it, in whole units.
    var weight: Int { Int(total.rounded()) }
    /// True when the sleeve takes no more plates.
    var isFull: Bool { perSide.count >= Self.maxPerSide }

    /// How many of this size are on one side.
    func count(of plate: Double) -> Int {
        perSide.filter { abs($0 - plate) < 0.001 }.count
    }

    /// The pairs of this size you own, when that's known.
    func pairLimit(_ plate: Double) -> Int? {
        pairs.first { abs($0.key - plate) < 0.001 }?.value
    }

    /// The owned size that matches, so a 2.5 typed as 2.50001 is the 2.5.
    private func ownedSize(_ plate: Double) -> Double? {
        owned.first { abs($0 - plate) < 0.001 }
    }

    // MARK: Changes

    /// True when one more of this size can go on each side: you own it, you
    /// have a pair left, and the sleeve has room.
    func canAdd(_ plate: Double) -> Bool {
        guard !isFull, ownedSize(plate) != nil else { return false }
        if let limit = pairLimit(plate), (count(of: plate) >= limit) { return false }
        return true
    }

    /// One plate on each side, slotted in by weight. False when it can't go on.
    @discardableResult
    mutating func add(_ plate: Double) -> Bool {
        guard canAdd(plate), let size = ownedSize(plate) else { return false }
        let at: Int = perSide.firstIndex { $0 < size - 0.001 } ?? perSide.count
        perSide.insert(size, at: at)
        return true
    }

    /// Takes the plate at this place off each side. Nil when there isn't one.
    @discardableResult
    mutating func remove(at index: Int) -> Double? {
        guard perSide.indices.contains(index) else { return nil }
        return perSide.remove(at: index)
    }

    /// Takes the outermost plate of this size off each side.
    @discardableResult
    mutating func remove(_ plate: Double) -> Bool {
        guard let i = perSide.lastIndex(where: { abs($0 - plate) < 0.001 }) else { return false }
        perSide.remove(at: i)
        return true
    }

    /// Takes the outside plate off each side, as you would on the floor.
    @discardableResult
    mutating func removeOutside() -> Double? {
        perSide.popLast()
    }

    /// The same total with the fewest plates.
    func simplified() -> PlateStack {
        Self.fewest(for: total, bar: bar, owned: owned, pairs: pairs)
    }

    /// True when "Fewest plates" would change the plates but keep the total.
    var canSimplify: Bool {
        let fewest = simplified()
        guard abs(fewest.total - total) < 0.001 else { return false }
        return (fewest.perSide != perSide) && (fewest.perSide.count <= perSide.count)
    }

    // MARK: Words

    /// VoiceOver's way to load the bar: "Add 25 per side".
    static func addLabel(_ plate: Double) -> String { "Add \(Plates.text(plate)) per side" }
    /// And to unload it: "Remove 25 per side".
    static func removeLabel(_ plate: Double) -> String { "Remove \(Plates.text(plate)) per side" }

    /// "225 pounds, bar 45 + 90 a side".
    func spoken(unit: DumbbellRack.Unit) -> String {
        let side: String = perSide.isEmpty ? "just the bar" : "bar \(Plates.text(bar)) + \(Plates.text(sideTotal)) a side"
        return "\(Plates.text(total)) \(LoadUnit.spoken(unit)), " + side
    }
}

/// The unit words the load sheet shows. `barbell` is the app's unit
/// (Settings › Units, `Units.current`): plates, bars and every weight.
nonisolated enum LoadUnit {
    static var barbell: DumbbellRack.Unit { Units.current == .kg ? .kg : .lb }

    /// "lb" or "kg", after a number.
    static func symbol(_ unit: DumbbellRack.Unit) -> String { unit.rawValue }

    /// "pounds" or "kilograms", or the single word for one.
    static func spoken(_ unit: DumbbellRack.Unit, plural: Bool = true) -> String {
        switch unit {
        case .lb: plural ? "pounds" : "pound"
        case .kg: plural ? "kilograms" : "kilogram"
        }
    }
}

// MARK: - Rack feel

/// Lets a haptic through at most so often, so a fast flick across the rack
/// never buzzes: about 20 a second.
nonisolated struct DetentGate: Sendable {
    let minInterval: TimeInterval
    private var last: TimeInterval?

    init(perSecond: Double = RackFeel.maxPerSecond) {
        self.minInterval = 1 / max(1, perSecond)
        self.last = nil
    }

    /// True, and remembered, when enough time has passed since the last one.
    mutating func allow(at now: TimeInterval) -> Bool {
        if let last, (now - last) < (minInterval - 0.000_1) { return false }
        last = now
        return true
    }
}

/// How the dumbbell rack feels: a crisp detent per size, a heavier thunk
/// when it settles, a soft bump past either end.
nonisolated enum RackFeel {
    /// Detents a second, at most.
    static let maxPerSecond: Double = 20
    /// How far past an end, in points, before the rack pushes back.
    static let edgeThreshold: Double = 10

    /// The detent's weight for `EquipmentMotion.clunk`: light for the 10s,
    /// firmer for the 90s.
    static func detent(for bell: Int) -> Double {
        if bell <= 20 { return 2.5 }
        if bell <= 40 { return 10 }
        if bell <= 70 { return 25 }
        return 45
    }

    /// The settle's weight for `Feel.plateOn`: a plate's clank, picked so a
    /// light pair lands soft and a heavy pair deep.
    static func thunk(for bell: Int) -> Double {
        if bell <= 15 { return 5 }
        if bell <= 35 { return 10 }
        if bell <= 60 { return 25 }
        return 45
    }

    /// How far a scroll is pulled past either end, in points; 0 inside.
    static func overscroll(offset: Double, content: Double, container: Double,
                           leading: Double, trailing: Double) -> Double {
        let low: Double = -leading
        let high: Double = max(low, content - container + trailing)
        if offset < low { return low - offset }
        if offset > high { return offset - high }
        return 0
    }
}
