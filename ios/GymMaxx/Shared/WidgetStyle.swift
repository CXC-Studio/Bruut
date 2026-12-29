import SwiftUI

// The widgets' and Live Activity's design tokens and pure rules, from
// Sprint.swift's values and the round-2 widget spec (widget-research.md,
// lib2.cjs). Compiled into the app and the widget extension: the extension
// can't see Sprint, and the app's tests check the pure rules here. Every
// isolation is written out, so nothing leans on the app's main-actor default.

nonisolated enum WidgetStyle {
    // MARK: Colour is state

    /// The card: flat near black, the Steps and Water widgets' surface.
    static let card = TileInk.widget
    /// The brand: the BRUUT wordmark and the icon mark. #FF2A14 (= Sprint.red)
    static let red = Color(red: 1.0, green: 0.165, blue: 0.078)
    /// The one button (START, GO, LOG SET, + glass): white #F4F4F5 with
    /// #0A0A0B ink (= Sprint.primary, Sprint.onPrimary). Never red.
    static let primary = Color(red: 0.957, green: 0.957, blue: 0.961)
    static let onPrimary = Color(red: 0.039, green: 0.039, blue: 0.043)
    /// Records, nothing else. #E8B34A (= BruutColor.gold)
    static let gold = Color(red: 0.910, green: 0.702, blue: 0.290)
    static let goldInk = Color(red: 0.165, green: 0.110, blue: 0.0)
    /// Done, closed, gaining. Emerald #2FD67B (= Sprint.green)
    static let green = Color(red: 0.184, green: 0.839, blue: 0.482)
    static let greenInk = Color(red: 0.016, green: 0.133, blue: 0.059)
    /// Caution: Hold, and Back off hatched. #FFB340
    static let amber = Color(red: 1.0, green: 0.702, blue: 0.251)
    static let amberInk = Color(red: 0.169, green: 0.090, blue: 0.0)
    /// Water only. #4AA3FF (= Sprint.water)
    static let info = Color(red: 0.290, green: 0.639, blue: 1.0)
    static let infoInk = Color(red: 0.0, green: 0.102, blue: 0.2)
    /// Resting, rest day, deload. #2E3238
    static let steel = Color(red: 0.180, green: 0.196, blue: 0.220)
    static let steelHi = Color(red: 0.227, green: 0.247, blue: 0.278)
    /// Labels and secondary text on black. #8D8D94
    static let muted = TileInk.quiet
    /// Opaque greys for the Lock Screen's vibrant mode. #8C8C8C, #4A4A4A
    static let vibrantGrey = Color(red: 0.549, green: 0.549, blue: 0.549)
    static let vibrantDim = Color(red: 0.290, green: 0.290, blue: 0.290)
    /// 0.5 pt divider on black: white 14%.
    static let hairline = Color.white.opacity(0.14)
    /// An empty dot, segment or square.
    static let track = Color.white.opacity(0.17)
    /// −15, +15, Skip and the other quiet buttons; a band on a tinted screen.
    static let ghost = Color.white.opacity(0.16)

    // MARK: Round 3: the state language (Ink + the closing ring)

    /// Rest, deload, saved: the state word and glyph. #B9C2CD (= Sprint.steelInk)
    static let steelInk = Color(red: 0.725, green: 0.761, blue: 0.804)
    /// The line under a state word. #B9B9BF
    static let stateLine = TileInk.second
    /// A ring's track: white 10%. A set track's to-come segment: white 12%.
    static let ringTrack = Color.white.opacity(0.10)
    static let segTodo = Color.white.opacity(0.12)
    /// Quiet keys (−, −15, +15, Skip, Keep going, Open Bruut): white 10%.
    static let key = Color.white.opacity(0.10)
    /// The state disc: its tint at 14%.
    static func disc(_ tint: Color) -> Color { tint.opacity(0.14) }

    /// Unbounded, as in the app: every number in every widget. Fixed size:
    /// widgets don't scale.
    static func numeral(_ size: CGFloat) -> Font { TileType.number(size) }

    /// Mark slot diameters per surface.
    static let slotSmall: CGFloat = 44
    static let slotHero: CGFloat = 60
    /// Beside the title on a medium card, where 60 wouldn't fit.
    static let slotMedium: CGFloat = 48
    /// The smallest ring that still says its unit ("of 4").
    static let slotUnit: CGFloat = 56
    static let slotRow: CGFloat = 32
    static let slotInline: CGFloat = 18
    static let slotAccessory: CGFloat = 76
    static let slotAccessoryRow: CGFloat = 30
    static let slotCompact: CGFloat = 20
    static let slotMinimal: CGFloat = 24
    static let slotButton: CGFloat = 24

    /// The inset white button: 12 in from the card's sides and bottom.
    static let buttonInset: CGFloat = 12
    static let buttonSmall: CGFloat = 36
    static let buttonMedium: CGFloat = 36
    static let buttonLarge: CGFloat = 48
    static let buttonLive: CGFloat = 50
    static let buttonLiveRadius: CGFloat = 14
    static let buttonIslandRadius: CGFloat = 25

    // MARK: Type

    /// Titles by card: large, medium, small, then a name in a row.
    static let titleLarge: CGFloat = 28
    static let titleMedium: CGFloat = 24
    static let titleSmall: CGFloat = 22
    static let name: CGFloat = 17
    /// Numbers in Unbounded, about twice as wide as the system's: a wide
    /// card's hero, a small card's, one that shares its line, one in a row
    /// of stats, and one in an accessory.
    static let numberHero: CGFloat = 40
    static let numberSmall: CGFloat = 30
    static let numberLine: CGFloat = 22
    static let numberStat: CGFloat = 17
    static let numberAccessory: CGFloat = 15
    static let t15: CGFloat = 15
    static let t13: CGFloat = 13
    /// Labels: never below 11 (HIG).
    static let l11: CGFloat = 11

    /// Titles: the system face, semibold.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight)
    }

    /// Text: 15 subtitle or row name, 13 secondary.
    static func text(_ size: CGFloat = 13, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight)
    }

    /// Labels: 11 semibold.
    static func label(_ size: CGFloat = 11) -> Font {
        .system(size: max(11, size), weight: .semibold)
    }

    // MARK: Grid, in points

    /// Margin of every Home Screen widget size.
    static let margin: CGFloat = 16
    /// Margin of the Live Activity banner.
    static let marginLive: CGFloat = 14
    /// Margin of chips and grouped shapes.
    static let marginChip: CGFloat = 11
    /// Header heights: Home widgets, Live Activity banner. A medium card is
    /// 148 tall on the small iPhone, so the header leaves it 112.
    static let header: CGFloat = 36
    static let headerLive: CGFloat = 36
    /// The BRUUT wordmark's cap height: Home widgets (as `FaceWordmark`),
    /// Live Activity.
    static let mark: CGFloat = 11
    /// Pushes the header's words down to the card's own side margin.
    static let headerTop: CGFloat = 8
    static let markLive: CGFloat = 12
    /// The icon mark's height, where the name can't fit.
    static let iconMark: CGFloat = 13
    /// List rows: Today large, Record board.
    static let rowToday: CGFloat = 34
    static let rowBoard: CGFloat = 52
    /// The Island's inset container.
    static let islandInset: CGFloat = 12
    static let islandRadius: CGFloat = 30
    static let islandBand: CGFloat = 88
    /// The Lock Screen banner's tallest.
    static let liveHeight: CGFloat = 160
}

// MARK: - Text rules

nonisolated enum WidgetText {
    /// The header's short tag for a workout: "Push Day" → "PUSH",
    /// "Upper B" → "UPPER B", "Your workout" → "WORKOUT", a long name →
    /// its first word. Nothing → "WORKOUT".
    static func tag(_ name: String) -> String {
        var t = name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if t.hasSuffix(" DAY"), t.count > 4 { t = String(t.dropLast(4)) }
        if t.hasPrefix("YOUR "), t.count > 5 { t = String(t.dropFirst(5)) }
        if t.count > 10, let first = t.split(separator: " ").first { t = String(first) }
        t = String(t.prefix(12))
        return t.isEmpty ? "WORKOUT" : t
    }

    /// A lift as three letters for tight rows: "Deadlift" → "DL",
    /// "Back Squat" → "SQT", "Bench Press" → "BEN", "Barbell Row" → "ROW",
    /// "Overhead Press" → "OHP"; anything else, its first three letters.
    static func code(_ lift: String) -> String {
        let n = lift.lowercased()
        let known: [(String, String)] = [
            ("romanian", "RDL"), ("rdl", "RDL"), ("deadlift", "DL"), ("front squat", "FSQ"), ("squat", "SQT"),
            ("incline", "INC"), ("bench", "BEN"), ("overhead", "OHP"), ("military", "OHP"), ("row", "ROW"),
            ("pull-up", "PU"), ("pull up", "PU"), ("pullup", "PU"), ("chin", "CHN"), ("dip", "DIP"),
            ("lateral", "LAT"), ("pulldown", "PDN"), ("pushdown", "PSH"), ("curl", "CRL"), ("hip thrust", "HT"),
            ("lunge", "LNG"), ("leg press", "LP"), ("press", "PRS"),
        ]
        for (word, code) in known where n.contains(word) { return code }
        let letters = lift.uppercased().filter(\.isLetter)
        return letters.isEmpty ? "Lift" : String(letters.prefix(3))
    }

    /// "48:05", "62:10": time trained as minutes and seconds.
    static func duration(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// "41,250", "980": a whole number, grouped.
    static func number(_ value: Int) -> String { value.formatted() }

    /// "41.2K", "980": a volume that has to fit a hero.
    static func short(_ value: Int) -> String {
        guard abs(value) >= 10_000 else { return value.formatted() }
        let k = Double(value) / 1000
        let text = String(format: k >= 100 ? "%.0f" : "%.1f", k)
        // "41K", never "41.0K".
        return (text.hasSuffix(".0") ? String(text.dropLast(2)) : text) + "K"
    }

    /// "62 min", "<1 min".
    static func minutes(_ seconds: Int) -> String {
        seconds < 60 ? "<1 min" : "\(Int((Double(seconds) / 60).rounded())) min"
    }

    /// "45", "2.5": a plate.
    static func plate(_ p: Double) -> String {
        p.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(p)) : String(format: "%g", p)
    }

    /// "45 · 45 · 10 · 2.5", or "Just the bar".
    static func plates(_ list: [Double]) -> String {
        list.isEmpty ? "Just the bar" : list.map(plate).joined(separator: " · ")
    }
}

// MARK: - Lift pictograms

/// One solid glyph per kind of kit (the round-2 set): barbell, dumbbell,
/// cable stack or bodyweight. Keys, drawn by the widget's `Glyph`.
nonisolated enum LiftGlyph {
    static let barbell = "barbell"
    static let dumbbell = "dumbbell"
    static let stack = "stack"
    static let body = "body"

    /// From the lift's kit as Bruut stores it ("Barbell", "Dumbbells",
    /// "Cable", "Machine", "Bodyweight", "Weighted", "Assisted"), else from
    /// its name.
    static func key(kit: String?, name: String) -> String {
        if let k = kit?.lowercased(), !k.isEmpty {
            if k.hasPrefix("dumbbell") || k.hasPrefix("kettlebell") { return dumbbell }
            if k.hasPrefix("cable") || k.hasPrefix("machine") || k.hasPrefix("smith") { return stack }
            if k.hasPrefix("bodyweight") || k.hasPrefix("weighted") || k.hasPrefix("assisted") { return body }
            if k.hasPrefix("barbell") { return barbell }
        }
        return key(for: name)
    }

    /// From the name alone, for a lift whose kit isn't known.
    static func key(for name: String) -> String {
        let n = name.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { n.contains($0) } }
        if has(["dumbbell", " db", "db ", "kettlebell", "lateral raise", "fly", "flye", "curl"]) { return dumbbell }
        if has(["cable", "pushdown", "pulldown", "machine", "leg press", "leg ext", "leg curl", "face pull"]) { return stack }
        if has(["pull-up", "pull up", "pullup", "chin", "dip", "push-up", "push up", "plank", "crunch", "sit-up"]) { return body }
        return barbell
    }
}

// MARK: - Workout track

/// The whole workout as a track: one mark per working set, grouped by lift.
/// Warm-ups are never in it. Encoded as one short string so the Live
/// Activity state stays small: "d" done, "r" a record, "c" the set about to
/// be logged, "o" to go, "|" between lifts. "ddc|ooo|oo".
nonisolated enum WorkoutTrack {
    nonisolated enum Mark: Character, Hashable, Sendable {
        case done = "d", record = "r", current = "c", open = "o"
    }

    /// Each lift's sets as (done, record) pairs, the shown lift's open set
    /// marked current.
    static func encode(_ lifts: [[(done: Bool, record: Bool)]], current: (lift: Int, set: Int)?) -> String {
        lifts.enumerated().map { l, sets in
            String(sets.enumerated().map { (s, set) -> Character in
                if set.done { return set.record ? "r" : "d" }
                if let c = current, c.lift == l, c.set == s { return "c" }
                return "o"
            })
        }
        .filter { !$0.isEmpty }
        .joined(separator: "|")
    }

    /// The lifts' marks back; unknown letters read as open.
    static func parse(_ track: String) -> [[Mark]] {
        track.split(separator: "|", omittingEmptySubsequences: true).map { group in
            group.map { Mark(rawValue: $0) ?? .open }
        }
    }

    /// The lift holding the current set, from 0, and how many lifts.
    static func position(_ track: String) -> (lift: Int, of: Int)? {
        let groups = parse(track)
        guard let i = groups.firstIndex(where: { $0.contains(.current) }) else { return nil }
        return (i, groups.count)
    }
}

// MARK: - Next record

/// The next round number above a best: the record to chase. Steps of 10 lb
/// (5 under 100 lb, 25 from 400); a best already on a round number aims at
/// the next one. Nil without a best.
nonisolated enum Milestone {
    static func step(for best: Int) -> Int {
        best < 100 ? 5 : best < 400 ? 10 : 25
    }

    static func next(above best: Int) -> Int? {
        guard best > 0 else { return nil }
        let s = step(for: best)
        return (best / s + 1) * s
    }

    /// How far along from the last round number to the next, 0 to 1.
    static func progress(best: Int, target: Int) -> Double {
        let s = step(for: best)
        let from = target - s
        guard s > 0 else { return 0 }
        return min(1, max(0, Double(best - from) / Double(s)))
    }
}
