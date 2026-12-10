import Foundation
import CoreGraphics

// The rules behind the open Home (mockups/nav-iter/nav-30-spec.md): which
// size a phone gets, how the day's name fits, what the hero's lines say,
// where the walker and the jar sit on their tracks and which goal label
// fits, and the glance's numbers (Volume, This week, the last five weeks).
// Plain values in, plain values out, so each is tested without a screen.

// MARK: - The phone's tier

/// The spec's three sets of sizes: the 402 x 874 iPhone 17 Pro and taller
/// (`regular`), anything shorter than 874 pt but the SE (`short`), and the
/// 375 x 667 iPhone SE (`se`).
nonisolated enum HomeTier: Equatable, Sendable {
    case regular, short, se

    static func pick(width: CGFloat, height: CGFloat) -> HomeTier {
        if width <= 375, height <= 667 { return .se }
        return height < 874 ? .short : .regular
    }

    /// The day's name: Unbounded Bold 64, 58 or 51.
    var nameSize: CGFloat {
        switch self {
        case .regular: 64
        case .short: 58
        case .se: 51
        }
    }

    /// The name's room beside the figure.
    var nameWidth: CGFloat {
        switch self {
        case .regular: 206
        case .short: 187
        case .se: 181.9
        }
    }

    /// Under this the name takes the full width and the figure goes.
    var longBelow: CGFloat { self == .se ? 42.2 : 48 }
    /// From the week strip to the eyebrow, and from Start to the rows.
    var stripGap: CGFloat { self == .short ? 12 : 16 }
    var rowsGap: CGFloat { self == .short ? 12 : 16 }
    /// From the rows to the Volume and This week tiles.
    var tilesGap: CGFloat {
        switch self {
        case .regular: 12
        case .short: 8
        case .se: 36
        }
    }
    var tileHeight: CGFloat { self == .short ? 132 : 136 }
    /// The figure's width, its right edge on the right margin.
    var figureWidth: CGFloat { self == .se ? 139 : 158 }
    /// The Volume line's span, and its baseline and This week's bars' foot
    /// in the tile.
    var chartSpan: CGFloat { self == .short ? 40 : 44 }
    var chartBaseline: CGFloat { self == .short ? 116 : 120 }
    var barsFoot: CGFloat { self == .short ? 102 : 106 }
}

// MARK: - The day's name

/// The day's name in the open hero: one word on one line; two or more on
/// two balanced lines, split where the longer line is shortest, as large as
/// fit beside the figure, never over the tier's size. If that would set it
/// under `longBelow`, the long-name rule: the name takes the full width
/// (the figure goes), with its tracking eased and its word space opened.
nonisolated enum HomeNameFit {
    nonisolated struct Fit: Equatable, Sendable {
        let lines: [String]
        let size: CGFloat
        /// The long-name rule is on: full width, no figure.
        let long: Bool
    }

    /// `measure(text, size, long)` is a line's width at a size.
    static func fit(_ name: String, width: CGFloat, fullWidth: CGFloat, maximum: CGFloat, longBelow: CGFloat,
                    measure: (String, CGFloat, Bool) -> CGFloat) -> Fit {
        let text = name.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, width > 0, maximum > 0 else { return Fit(lines: [text], size: maximum, long: false) }
        let normal = best(text, width: width, maximum: maximum, long: false, measure: measure)
        if normal.size >= longBelow { return Fit(lines: normal.lines, size: normal.size, long: false) }
        let wide = best(text, width: max(width, fullWidth), maximum: maximum, long: true, measure: measure)
        return Fit(lines: wide.lines, size: wide.size, long: true)
    }

    private static func best(_ text: String, width: CGFloat, maximum: CGFloat, long: Bool,
                             measure: (String, CGFloat, Bool) -> CGFloat) -> (lines: [String], size: CGFloat) {
        let words = text.split(separator: " ").map(String.init)
        guard words.count > 1 else { return ([text], size([text], width, maximum, long, measure)) }
        var lines: [String] = []
        var top: CGFloat = -1
        for cut in 1..<words.count {
            let pair = [words[..<cut].joined(separator: " "), words[cut...].joined(separator: " ")]
            let s = size(pair, width, maximum, long, measure)
            if s > top {
                top = s
                lines = pair
            }
        }
        return (lines, top)
    }

    /// The largest size up to `maximum` at which every line fits `width`.
    private static func size(_ lines: [String], _ width: CGFloat, _ maximum: CGFloat, _ long: Bool,
                             _ measure: (String, CGFloat, Bool) -> CGFloat) -> CGFloat {
        let widest = lines.map { measure($0, maximum, long) }.max() ?? 0
        return widest > 0 ? min(maximum, maximum * width / widest) : maximum
    }

    /// Letters that hang under the baseline.
    static let descenders: Set<Character> = ["g", "j", "p", "q", "y"]

    static func hasDescender(_ line: String) -> Bool { line.contains { descenders.contains($0) } }

    /// The name's line height, in ems: 0.86, opened to 0.96 when the first
    /// line hangs into the second (1.02 for a long name, so p and y clear it).
    static func lineHeight(_ fit: Fit) -> CGFloat {
        guard fit.lines.count > 1, let first = fit.lines.first, hasDescender(first) else { return 0.86 }
        return fit.long ? 1.02 : 0.96
    }

    /// From the name to the muscles line: 12, or 16 after a descender.
    static func gapUnder(_ fit: Fit) -> CGFloat {
        hasDescender(fit.lines.last ?? "") ? 16 : 12
    }
}

// MARK: - The hero's words

/// What the hero's lines say, in sentence case (the eyebrow is set in caps).
nonisolated enum HomeHeroWords {
    /// The muscles a workout trains, as plain group names in the order its
    /// lifts first reach them ("Chest · Shoulders · Triceps"), three at most.
    /// `perLift` is each lift's primary muscles, in workout order.
    static func muscles(_ perLift: [[Muscle]], limit: Int = 3) -> [String] {
        var out: [String] = []
        for lift in perLift {
            for m in lift {
                let g = group(m)
                if !out.contains(g) { out.append(g) }
            }
        }
        return Array(out.prefix(max(0, limit)))
    }

    /// A muscle's plain group name.
    static func group(_ m: Muscle) -> String {
        switch m {
        case .chest: "Chest"
        case .frontdelts, .sidedelts, .reardelts: "Shoulders"
        case .lats, .upperback, .lowerback: "Back"
        case .traps: "Traps"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .abs, .obliques: "Core"
        case .glutes: "Glutes"
        case .adductors: "Adductors"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .calves: "Calves"
        }
    }

    static func line(_ parts: [String]) -> String { parts.joined(separator: " · ") }

    private static func exercises(_ n: Int) -> String { "\(n) \(n == 1 ? "exercise" : "exercises")" }

    /// "6 exercises · Bench Press first".
    static func plan(exercises n: Int, first: String?) -> String {
        guard let first, !first.isEmpty else { return exercises(n) }
        return "\(exercises(n)) · \(first) first"
    }

    /// Day one's eyebrow on Home. Onboarding's card keeps "Day one".
    static let dayOneEyebrow = "Day one · Your first workout"

    /// Day one: "6 exercises · start light".
    static func dayOne(exercises n: Int) -> String { "\(exercises(n)) · start light" }

    /// Under way: "3 of 6 exercises done".
    static func underWay(done: Int, total: Int) -> String {
        "\(max(0, min(done, total))) of \(total) \(total == 1 ? "exercise" : "exercises") done"
    }

    /// Done today: "6 exercises · 18 sets · 17,790 lb", only the parts there are.
    static func done(exercises n: Int, sets: Int, volume: String?) -> String {
        var parts: [String] = []
        if n > 0 { parts.append(exercises(n)) }
        if sets > 0 { parts.append("\(sets) \(sets == 1 ? "set" : "sets")") }
        if let volume { parts.append(volume) }
        return parts.isEmpty ? "Saved" : line(parts)
    }

    /// A rest day: "4 of 4 done this week".
    static func rest(done: Int, target: Int) -> String {
        target > 0 ? "\(done) of \(target) done this week" : "\(done) done this week"
    }

    /// A rest day's muscles line: the next workout's name, then when
    /// ("tomorrow", "on Wed", or "next" without a plan).
    static func next(_ name: String, day: String?) -> (name: String, when: String) {
        guard let day else { return (name, " next") }
        return (name, day == "tomorrow" ? " tomorrow" : " on \(day)")
    }
}

// MARK: - Steps and water tracks

/// The pill on the Steps and Water rows (spec section 4): the badge's
/// centre sits at the true progress along the track, clamped only so it
/// never hangs over either end; the fill runs from the start to the badge's
/// centre, hidden under it; the goal label shows in its first form that fits
/// between the badge and the track's end.
nonisolated enum HomeTrack {
    /// The badge's diameter.
    static let badge: CGFloat = 30
    /// The gap before the goal label and its padding at the track's end.
    static let labelGap: CGFloat = 3
    static let labelEnd: CGFloat = 8

    private static func clamp(_ p: Double) -> CGFloat {
        p.isFinite ? CGFloat(min(1, max(0, p))) : 0
    }

    static func badgeCentre(progress: Double, length: CGFloat) -> CGFloat {
        let half = badge / 2
        guard length > badge else { return length / 2 }
        return min(length - half, max(half, clamp(progress) * length))
    }

    /// No fill at 0; otherwise to the badge's centre.
    static func fillWidth(progress: Double, length: CGFloat) -> CGFloat {
        clamp(progress) > 0 ? badgeCentre(progress: progress, length: length) : 0
    }

    /// The first of `forms` that fits, or nil to hide the label.
    static func goalLabel(_ forms: [String], progress: Double, length: CGFloat, width: (String) -> CGFloat) -> String? {
        let room = length - (badgeCentre(progress: progress, length: length) + badge / 2)
        return forms.first { labelGap + width($0) + labelEnd <= room }
    }

    /// The step goal as the track says it: "10k", "7.5k", "800".
    static func stepsGoal(_ goal: Int) -> String {
        guard goal >= 1_000 else { return "\(max(0, goal))" }
        let k = (Double(goal) / 100).rounded() / 10
        return k == k.rounded() ? "\(Int(k))k" : "\(k)k"
    }
}

// MARK: - The glance

/// One day of the week strip.
nonisolated struct HomeStripDay: Equatable, Sendable, Identifiable {
    nonisolated enum Kind: Equatable, Sendable {
        /// A workout was saved that day.
        case trained
        /// No workout (gone by, or still to come).
        case none
        /// Before the account's first workout: no square, the date at 50%.
        case before
    }
    let index: Int
    let letter: String
    let day: Int
    let kind: Kind
    let isToday: Bool
    var id: Int { index }
}

/// One square of the last five weeks.
nonisolated struct HomeMonthCell: Equatable, Sendable, Identifiable {
    nonisolated enum Kind: Equatable, Sendable {
        case trained
        /// Gone by with no workout.
        case none
        /// The program planned it and it went by without a workout.
        case missed
        /// Still to come, or before the first workout.
        case empty
    }
    let date: Date
    let day: Int
    let kind: Kind
    let record: Bool
    let isToday: Bool
    /// "DEC" over a month's first date.
    let month: String?
    var id: Date { date }
}

nonisolated struct HomeMonth: Equatable, Sendable {
    let weeks: [[HomeMonthCell]]
    /// Days trained in the five weeks, up to today.
    let count: Int
    /// Days trained in the five weeks before them.
    let before: Int
    /// The first workout falls inside the window (or there is none).
    let young: Bool
}

nonisolated enum HomeGlance {
    static let letters = ["M", "T", "W", "T", "F", "S", "S"]
    static let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]

    static func weekStart(_ date: Date, calendar cal: Calendar) -> Date {
        cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
    }

    // MARK: The week strip

    /// This week, Monday first: trained days from `trained` (any time in
    /// the day), the days before `joined` (the first workout's day; nil
    /// with none yet, when every day before today is "before").
    static func strip(trained: [Date], joined: Date?, now: Date, calendar cal: Calendar) -> [HomeStripDay] {
        let start = weekStart(now, calendar: cal)
        let today = cal.startOfDay(for: now)
        let days = Set(trained.filter { $0 <= now }.map { cal.startOfDay(for: $0) })
        let first = joined.map { cal.startOfDay(for: $0) }
        return (0..<7).compactMap { i -> HomeStripDay? in
            guard let date = cal.date(byAdding: .day, value: i, to: start) else { return nil }
            let kind: HomeStripDay.Kind
            if days.contains(date) {
                kind = .trained
            } else if let first, date < first {
                kind = .before
            } else if first == nil, date < today {
                kind = .before
            } else {
                kind = .none
            }
            return HomeStripDay(index: i, letter: letters[i], day: cal.component(.day, from: date), kind: kind,
                                isToday: date == today)
        }
    }

    // MARK: Volume, 8 weeks

    /// Each of the last `weeks` weeks' volume, oldest first, this week up
    /// to `now`.
    static func volumeWeeks(_ logs: [(date: Date, volume: Int)], now: Date, calendar cal: Calendar, weeks: Int = 8) -> [Int] {
        let thisWeek = weekStart(now, calendar: cal)
        return (0..<max(1, weeks)).map { i -> Int in
            let back = max(1, weeks) - 1 - i
            guard let start = cal.date(byAdding: .day, value: -7 * back, to: thisWeek),
                  let end = cal.date(byAdding: .day, value: 7, to: start) else { return 0 }
            return logs.filter { $0.date >= start && $0.date < end && $0.date <= now }.reduce(0) { $0 + max(0, $1.volume) }
        }
    }

    /// "364.9k", "940", "1.2M": a volume short enough for the tile.
    static func shortVolume(_ n: Int) -> String {
        if n < 1_000 { return "\(max(0, n))" }
        if n < 1_000_000 { return String(format: "%.1fk", Double(n) / 1_000) }
        let m = (Double(n) / 100_000).rounded() / 10
        return m == m.rounded() ? "\(Int(m))M" : "\(m)M"
    }

    /// The line's points' heights in the tile, scaled to its own range: the
    /// lowest week 8 above the baseline, the highest `span` over that. A
    /// flat line sits in the middle of the span.
    static func chart(_ values: [Int], baseline: CGFloat, span: CGFloat) -> [CGFloat] {
        guard let lo = values.min(), let hi = values.max() else { return [] }
        let floor = baseline - 8
        guard hi > lo else { return values.map { _ in floor - span / 2 } }
        return values.map { floor - CGFloat($0 - lo) / CGFloat(hi - lo) * span }
    }

    // MARK: This week

    /// Sets a day this week, Monday first, from each set's workout start.
    static func setsByDay(_ starts: [Date], now: Date, calendar cal: Calendar) -> [Int] {
        let start = weekStart(now, calendar: cal)
        var out = Array(repeating: 0, count: 7)
        for d in starts where d >= start && d <= now {
            let i = cal.dateComponents([.day], from: start, to: cal.startOfDay(for: d)).day ?? -1
            if (0..<7).contains(i) { out[i] += 1 }
        }
        return out
    }

    /// Sets in the whole of last week.
    static func setsLastWeek(_ starts: [Date], now: Date, calendar cal: Calendar) -> Int {
        let thisWeek = weekStart(now, calendar: cal)
        guard let last = cal.date(byAdding: .day, value: -7, to: thisWeek) else { return 0 }
        return starts.filter { $0 >= last && $0 < thisWeek }.count
    }

    /// Under the sets: "6 more than last week", "3 fewer than last week",
    /// "Same as last week", or "Your first week" with no week behind it.
    /// The amount is said in white, the rest in grey.
    static func setsLine(this: Int, last: Int, firstWeek: Bool) -> (amount: String, rest: String) {
        if firstWeek { return ("", "Your first week") }
        if this > last { return ("\(this - last)", " more than last week") }
        if this < last { return ("\(last - this)", " fewer than last week") }
        return ("", "Same as last week")
    }

    /// A bar's height in the tile: 34 pt for 24 sets, never under its width
    /// (a square), never over 34.
    static func barHeight(sets: Int, width: CGFloat) -> CGFloat {
        min(34, max(width, CGFloat(max(0, sets)) / 24 * 34))
    }

    // MARK: The last five weeks

    /// The five weeks ending with this one, Monday first, and the days
    /// trained in them and in the five before.
    static func month(trained: [Date], records: [Date], planned: Set<Int>, joined: Date?, now: Date,
                      calendar cal: Calendar, weeks: Int = 5) -> HomeMonth {
        let n = max(1, weeks)
        let today = cal.startOfDay(for: now)
        let days = Set(trained.filter { $0 <= now }.map { cal.startOfDay(for: $0) })
        let recordDays = Set(records.filter { $0 <= now }.map { cal.startOfDay(for: $0) })
        let first = joined.map { cal.startOfDay(for: $0) }
        guard let start = cal.date(byAdding: .day, value: -7 * (n - 1), to: weekStart(now, calendar: cal)),
              let earlier = cal.date(byAdding: .day, value: -7 * n, to: start) else {
            return HomeMonth(weeks: [], count: 0, before: 0, young: true)
        }
        var rows: [[HomeMonthCell]] = []
        for w in 0..<n {
            var row: [HomeMonthCell] = []
            for d in 0..<7 {
                guard let date = cal.date(byAdding: .day, value: w * 7 + d, to: start) else { continue }
                let day = cal.component(.day, from: date)
                let kind: HomeMonthCell.Kind
                if days.contains(date) {
                    kind = .trained
                } else if date > today {
                    kind = .empty
                } else if let first, date >= first {
                    // Gone by (or today) since the first workout.
                    kind = date < today && planned.contains(d) ? .missed : .none
                } else {
                    // Before the first workout, or none yet.
                    kind = .empty
                }
                let month = day == 1 ? months[max(0, min(11, cal.component(.month, from: date) - 1))] : nil
                row.append(HomeMonthCell(date: date, day: day, kind: kind, record: kind == .trained && recordDays.contains(date),
                                         isToday: date == today, month: month))
            }
            rows.append(row)
        }
        let count = days.filter { $0 >= start && $0 <= today }.count
        let before = days.filter { $0 >= earlier && $0 < start }.count
        let young = first.map { $0 >= start } ?? true
        return HomeMonth(weeks: rows, count: count, before: before, young: young)
    }

    /// Under the count: "3 more than the 5 weeks before", "2 fewer than the
    /// 5 weeks before", "Same as the 5 weeks before", or "Since your first
    /// workout" for a log younger than the window.
    static func monthLine(_ m: HomeMonth, weeks: Int = 5) -> (amount: String, rest: String) {
        if m.young { return ("", "Since your first workout") }
        if m.count > m.before { return ("\(m.count - m.before)", " more than the \(weeks) weeks before") }
        if m.count < m.before { return ("\(m.before - m.count)", " fewer than the \(weeks) weeks before") }
        return ("", "Same as the \(weeks) weeks before")
    }
}
