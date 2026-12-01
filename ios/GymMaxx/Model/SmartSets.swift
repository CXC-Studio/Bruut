import Foundation

/// Warm-ups, effort ratings, estimated maxes and strength levels.
nonisolated enum SmartSets {

    // MARK: Warm-ups

    enum LiftKind: Sendable { case floorPull, rackBarbell, dumbbellOrMachine, isolation }

    nonisolated struct Warmup: Hashable, Sendable, Identifiable {
        let weight: Int
        let reps: Int
        /// Plates per side, like "45 · 25", or "Bar".
        let plates: String
        var id: String { "\(weight)x\(reps)" }
    }

    /// Fewest plates per side for a load, or nil if the plates can't make it.
    static func fewestPlates(perSide: Double, plates: [Double]) -> [Double]? {
        let unit = 2.5
        let target = Int((perSide / unit).rounded())
        guard target >= 0, abs(Double(target) * unit - perSide) < 0.01 else { return nil }
        if target == 0 { return [] }
        let coins = plates.map { max(1, Int(($0 / unit).rounded())) }
        var best = [Int](repeating: Int.max, count: target + 1)
        var pick = [Int](repeating: -1, count: target + 1)
        best[0] = 0
        for a in 1...target {
            for (i, c) in coins.enumerated() where c <= a && best[a - c] != Int.max && best[a - c] + 1 < best[a] {
                best[a] = best[a - c] + 1
                pick[a] = i
            }
        }
        guard best[target] != Int.max else { return nil }
        var out: [Double] = []
        var a = target
        while a > 0, pick[a] >= 0 { out.append(plates[pick[a]]); a -= coins[pick[a]] }
        return out.sorted(by: >)
    }

    static func plateText(_ list: [Double]) -> String {
        guard !list.isEmpty else { return "Bar" }
        var parts: [String] = []
        var i = 0
        while i < list.count {
            var n = 1
            while i + n < list.count && list[i + n] == list[i] { n += 1 }
            let p = Plates.text(list[i])
            parts.append(n >= 3 ? "\(n) × \(p)" : Array(repeating: p, count: n).joined(separator: " · "))
            i += n
        }
        return parts.joined(separator: " · ")
    }

    /// Warm-ups from the working weight, rounded to the plates you own, the
    /// load with the fewest plates in each band. Squat 225 × 5 gives
    /// 45 × 10, 95 × 5, 135 × 3, 185 × 2. Never counted in volume or records.
    static func warmups(working: Int, reps: Int, kind: LiftKind, bar: Double = 45, plates: [Double] = Plates.standard, step: Int = 5) -> [Warmup] {
        let w = Double(working)
        switch kind {
        case .isolation: return []
        case .dumbbellOrMachine:
            let a = ProgramMath.round(w * 0.5, step: step), b = ProgramMath.round(w * 0.75, step: step)
            return [Warmup(weight: a, reps: 8, plates: ""), Warmup(weight: b, reps: 4, plates: "")].filter { $0.weight > 0 && $0.weight < working }
        case .floorPull, .rackBarbell: break
        }
        let barInt = Int(bar)
        if w - bar <= 20 { return working > barInt ? [Warmup(weight: barInt, reps: 10, plates: "Bar")] : [] }

        var bands: [(lo: Double, hi: Double, reps: Int)] = [(0.35, 0.45, 5), (0.55, 0.62, 3), (0.75, 0.83, 2)]
        if working >= 300 || reps <= 3 { bands.append((0.88, 0.92, 1)) }
        if reps >= 8 {
            bands = Array(bands.prefix(3))
            for i in bands.indices { bands[i].reps = [8, 5, 3][i] }
        }

        var out: [Warmup] = []
        var startsAt135 = false
        if kind == .rackBarbell {
            out.append(Warmup(weight: barInt, reps: 10, plates: "Bar"))
        } else if 135 <= 0.45 * w, let p = fewestPlates(perSide: (135 - bar) / 2, plates: plates) {
            out.append(Warmup(weight: 135, reps: reps >= 8 ? 8 : 5, plates: plateText(p)))
            startsAt135 = true
        } else {
            out.append(Warmup(weight: barInt, reps: 10, plates: "Bar"))
        }

        for (i, band) in bands.enumerated() {
            if i == 0 && startsAt135 { continue }
            let mid = w * (band.lo + band.hi) / 2
            var choice: (load: Double, plates: [Double])?
            var load = (w * band.lo / 2.5).rounded(.up) * 2.5
            while load <= w * band.hi + 0.001 {
                if let p = fewestPlates(perSide: (load - bar) / 2, plates: plates), load > bar {
                    if let c = choice {
                        if p.count < c.plates.count || (p.count == c.plates.count && abs(load - mid) < abs(c.load - mid)) { choice = (load, p) }
                    } else { choice = (load, p) }
                }
                load += 2.5
            }
            guard let c = choice, Int(c.load) > (out.last?.weight ?? 0), Int(c.load) < working else { continue }
            out.append(Warmup(weight: Int(c.load), reps: band.reps, plates: plateText(c.plates)))
        }

        // No jump bigger than 90 lb or a quarter of the working weight.
        let limit = min(90, max(45, w * 0.25))
        var filled: [Warmup] = []
        let chain = out + [Warmup(weight: working, reps: 0, plates: "")]
        for (i, s) in chain.enumerated() {
            if i > 0 {
                let prev = Double(chain[i - 1].weight)
                if Double(s.weight) - prev > limit + 0.01 {
                    let midLoad = Double(ProgramMath.round((prev + Double(s.weight)) / 2, step: 5))
                    if let p = fewestPlates(perSide: (midLoad - bar) / 2, plates: plates), Int(midLoad) > Int(prev) {
                        filled.append(Warmup(weight: Int(midLoad), reps: max(1, chain[i - 1].reps - 1), plates: plateText(p)))
                    }
                }
            }
            if s.reps > 0 { filled.append(s) }
        }
        return filled
    }

    // MARK: Effort

    static let rpeValues: [Double] = [6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10]

    static func rpeText(_ v: Double) -> String { v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(v) }

    /// "2 left", from the reps-in-reserve scale.
    static func repsLeft(_ rpe: Double) -> String {
        switch rpe {
        case 10: "Nothing left"
        case 9.5: "Maybe 1"
        case 9: "1 left"
        case 8.5: "1 to 2 left"
        case 8: "2 left"
        case 7.5: "2 to 3 left"
        case 7: "3 left"
        case 6.5: "3 to 4 left"
        default: "4 left"
        }
    }

    /// Reps in reserve for a rating, taking the low end of a half step.
    static func reserve(_ rpe: Double) -> Double { max(0, 10 - rpe) }

    /// The next set from a rating: about 2.5% per point off the target,
    /// capped at 5% either way, rounded to the kit's step.
    static func nextWeight(after weight: Int, rpe: Double, target: Double = 8, step: Int = 5) -> Int {
        let change = max(-0.05, min(0.05, (target - rpe) * 0.025))
        let next = ProgramMath.round(Double(weight) * (1 + change), step: step)
        if rpe < target, next == weight { return weight + step }
        if rpe > target, next == weight { return max(step, weight - step) }
        return next
    }

    // MARK: Estimated max

    /// Epley on effective reps (reps plus reps left), only from sets of 1 to
    /// 10, because every formula drifts after that.
    static func estimatedMax(weight: Int, reps: Int, rpe: Double? = nil) -> Int? {
        guard weight > 0, (1...10).contains(reps) else { return nil }
        let effective = Double(reps) + (rpe.map(reserve) ?? 0)
        if effective <= 1 { return weight }
        return Int((Double(weight) * (1 + effective / 30)).rounded())
    }

    // MARK: Strength levels

    static let levels = ["Foundation", "Developing", "Solid", "Strong", "Exceptional"]

    /// Level thresholds as a multiple of body weight, for men. These are
    /// placeholders in the right range until the percentile table built from
    /// OpenPowerlifting (public domain) and DOTS ships with the app.
    static let thresholds: [String: [Double]] = [
        "Bench": [0.5, 0.75, 1.0, 1.5, 2.0],
        "Squat": [0.75, 1.0, 1.5, 2.0, 2.5],
        "Deadlift": [1.0, 1.25, 1.75, 2.5, 3.0],
        "Press": [0.35, 0.5, 0.7, 0.9, 1.15],
    ]

    nonisolated struct Level: Hashable, Sendable {
        let index: Int
        /// 0 to 1 of the way to the next level.
        let progress: Double
        var name: String { SmartSets.levels[index] }
        var next: String { index + 1 < SmartSets.levels.count ? SmartSets.levels[index + 1] : "the top" }
    }

    static func level(lift: String, estimated: Int, bodyweight: Double) -> Level? {
        guard let t = thresholds[lift], bodyweight > 0 else { return nil }
        let ratio = Double(estimated) / bodyweight
        var i = 0
        while i + 1 < t.count && ratio >= t[i + 1] { i += 1 }
        if i + 1 >= t.count { return Level(index: t.count - 1, progress: 1) }
        let span = t[i + 1] - t[i]
        return Level(index: i, progress: max(0, min(1, (ratio - t[i]) / span)))
    }

    /// DOTS score for men from a total in kg and body weight in kg.
    static func dots(totalKg: Double, bodyweightKg: Double) -> Int {
        let b = min(max(bodyweightKg, 40), 210)
        let denom = -0.0000010930 * pow(b, 4) + 0.0007391293 * pow(b, 3) - 0.1918759221 * b * b + 24.0900756 * b - 307.75076
        return Int((totalKg * 500 / denom).rounded())
    }
}
