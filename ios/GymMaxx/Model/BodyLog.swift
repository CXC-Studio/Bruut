import Foundation

// The pure side of Progress › Body: what a weigh-in and a measurement are,
// units, the trend, ranges, changes, goals, limits, merging with Apple
// Health and the keypad. Nothing here touches the store, the screen or
// HealthKit, so all of it is unit tested (BodyLogTests).

// MARK: - Units

/// The units body numbers show in. Weights are kept in kilograms and
/// lengths in centimetres; these only change what you see and type.
nonisolated enum BodyUnits: String, Codable, CaseIterable, Sendable {
    case imperial, metric

    static let kgPerLb = 0.453_592_37
    static let cmPerInch = 2.54

    /// The app's one unit setting (`LoadUnit.barbell`): pounds for now.
    /// When plates get a kilogram option, Body follows it with no change here.
    static var app: BodyUnits { LoadUnit.barbell == .kg ? .metric : .imperial }

    var massSymbol: String { self == .metric ? "kg" : "lb" }
    var lengthSymbol: String { self == .metric ? "cm" : "in" }
    var massSpoken: String { self == .metric ? "kilograms" : "pounds" }
    var lengthSpoken: String { self == .metric ? "centimeters" : "inches" }

    /// Kilograms to what you see.
    func mass(_ kg: Double) -> Double { self == .metric ? kg : kg / Self.kgPerLb }
    /// What you typed to kilograms.
    func kilograms(_ shown: Double) -> Double { self == .metric ? shown : shown * Self.kgPerLb }
    /// Centimetres to what you see.
    func length(_ cm: Double) -> Double { self == .metric ? cm : cm / Self.cmPerInch }
    /// What you typed to centimetres.
    func centimetres(_ shown: Double) -> Double { self == .metric ? shown : shown * Self.cmPerInch }

    /// A site's stored value (cm, or % for body fat) as you see it.
    func shown(_ stored: Double, site: BodySite) -> Double { site.isPercent ? stored : length(stored) }
    /// What you typed for a site, as stored.
    func stored(_ shown: Double, site: BodySite) -> Double { site.isPercent ? shown : centimetres(shown) }
    func symbol(for site: BodySite) -> String { site.isPercent ? "%" : lengthSymbol }
}

/// Number words for body values: one decimal, true minus signs.
nonisolated enum BodyFormat {
    /// "185.2". Rounds half away from zero, so 185.25 shows 185.3.
    static func one(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        return String(format: "%.1f", r == 0 ? 0 : r)
    }

    /// "178" for a whole number, else "177.5": a goal inside a sentence.
    static func trimmed(_ v: Double) -> String {
        let s = one(v)
        return s.hasSuffix(".0") ? String(s.dropLast(2)) : s
    }

    /// "+1.2", "−0.4", or "0.0" when it rounds to nothing.
    static func signed(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        if r == 0 { return "0.0" }
        return (r > 0 ? "+" : "\u{2212}") + String(format: "%.1f", abs(r))
    }

    /// "up 1.2 pounds", "down 0.4 pounds", "no change".
    static func spoken(_ v: Double, unit: String) -> String {
        let r = (v * 10).rounded() / 10
        if r == 0 { return "no change" }
        return "\(r > 0 ? "up" : "down") \(String(format: "%.1f", abs(r))) \(unit)"
    }
}

// MARK: - Sites

/// The places you can measure. Left and right are your own left and right.
nonisolated enum BodySite: String, Codable, CaseIterable, Identifiable, Sendable {
    case bodyFat, neck, shoulders, chest
    case leftArm, rightArm, leftForearm, rightForearm
    case waist, abdomen, hips
    case leftThigh, rightThigh, leftCalf, rightCalf

    var id: String { rawValue }
    var isPercent: Bool { self == .bodyFat }

    var part: BodyPart {
        switch self {
        case .bodyFat: .bodyFat
        case .neck: .neck
        case .shoulders: .shoulders
        case .chest: .chest
        case .leftArm, .rightArm: .arm
        case .leftForearm, .rightForearm: .forearm
        case .waist: .waist
        case .abdomen: .abdomen
        case .hips: .hips
        case .leftThigh, .rightThigh: .thigh
        case .leftCalf, .rightCalf: .calf
        }
    }

    nonisolated enum Side: Sendable { case left, right }

    var side: Side? {
        switch self {
        case .leftArm, .leftForearm, .leftThigh, .leftCalf: .left
        case .rightArm, .rightForearm, .rightThigh, .rightCalf: .right
        default: nil
        }
    }

    /// "Left upper arm", "Waist".
    var title: String {
        switch side {
        case .left: "Left " + part.title.lowercased()
        case .right: "Right " + part.title.lowercased()
        case nil: part.title
        }
    }

    /// Values a tape (or a scale, for body fat) can give: cm, or %.
    /// Anything outside is a typo.
    var validRange: ClosedRange<Double> {
        switch part {
        case .bodyFat: 2...70
        case .neck: 20...80
        case .shoulders: 60...200
        case .chest: 50...200
        case .arm: 15...80
        case .forearm: 12...60
        case .waist, .abdomen: 40...200
        case .hips: 50...200
        case .thigh: 25...120
        case .calf: 18...70
        }
    }

    /// The Apple Health type this site matches, where there is one.
    var healthKind: BodyHealthKind? {
        switch self {
        case .bodyFat: .bodyFat
        case .waist: .waist
        default: nil
        }
    }
}

/// A site with its left and right together, for rows and the diagram.
nonisolated enum BodyPart: String, CaseIterable, Identifiable, Sendable {
    case bodyFat, neck, shoulders, chest, arm, forearm, waist, abdomen, hips, thigh, calf

    var id: String { rawValue }

    var sites: [BodySite] {
        switch self {
        case .bodyFat: [.bodyFat]
        case .neck: [.neck]
        case .shoulders: [.shoulders]
        case .chest: [.chest]
        case .arm: [.leftArm, .rightArm]
        case .forearm: [.leftForearm, .rightForearm]
        case .waist: [.waist]
        case .abdomen: [.abdomen]
        case .hips: [.hips]
        case .thigh: [.leftThigh, .rightThigh]
        case .calf: [.leftCalf, .rightCalf]
        }
    }

    var isPair: Bool { sites.count == 2 }

    var title: String {
        switch self {
        case .bodyFat: "Body fat"
        case .neck: "Neck"
        case .shoulders: "Shoulders"
        case .chest: "Chest"
        case .arm: "Upper arm"
        case .forearm: "Forearm"
        case .waist: "Waist"
        case .abdomen: "Abdomen"
        case .hips: "Hips"
        case .thigh: "Thigh"
        case .calf: "Calf"
        }
    }

    /// Where the tape goes, in one line.
    var tip: String {
        switch self {
        case .bodyFat: "From a smart scale or calipers. Same device, same time of day."
        case .neck: "Just below the Adam's apple, tape level all the way round."
        case .shoulders: "Around the widest point of both shoulders, arms relaxed."
        case .chest: "Across the nipples, under the arms, after a normal breath out."
        case .arm: "Midway between shoulder and elbow, arm relaxed at your side."
        case .forearm: "The widest part below the elbow, hand open and relaxed."
        case .waist: "At your navel, relaxed, after a normal breath out. Don't suck in."
        case .abdomen: "The fullest part of your belly, relaxed, tape level."
        case .hips: "Around the widest part of your glutes, feet together."
        case .thigh: "The widest part, just below the glutes, standing."
        case .calf: "The widest part, standing with weight on both feet."
        }
    }
}

// MARK: - Entries

/// One weigh-in you logged in Bruut.
nonisolated struct WeightEntry: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var date: Date
    var kilograms: Double
    /// The Apple Health sample Bruut saved for it, when it saved one.
    var healthSampleID: UUID?

    init(id: UUID = UUID(), date: Date, kilograms: Double, healthSampleID: UUID? = nil) {
        self.id = id
        self.date = date
        self.kilograms = kilograms
        self.healthSampleID = healthSampleID
    }
}

/// One measurement you logged: a site, a value, a time.
nonisolated struct MeasurementEntry: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var date: Date
    var site: BodySite
    /// Centimetres, or percent (0 to 100) for body fat.
    var value: Double
    var healthSampleID: UUID?

    init(id: UUID = UUID(), date: Date, site: BodySite, value: Double, healthSampleID: UUID? = nil) {
        self.id = id
        self.date = date
        self.site = site
        self.value = value
        self.healthSampleID = healthSampleID
    }
}

/// The Apple Health types Body reads, and writes when you turn that on.
nonisolated enum BodyHealthKind: String, Codable, CaseIterable, Sendable {
    case mass, bodyFat, waist
}

/// One sample read from Apple Health, in Bruut's units.
nonisolated struct HealthBodySample: Identifiable, Hashable, Sendable {
    let id: UUID
    let kind: BodyHealthKind
    let date: Date
    /// Kilograms, percent (0 to 100) or centimetres.
    let value: Double
    /// The app or device that saved it ("Withings", "Health").
    let source: String
    /// The Bruut entry this sample was saved for, read from its sync
    /// identifier. Nil for every other app's samples.
    var entryID: UUID? = nil
}

/// A weigh-in or measurement on the chart and in the lists: one you
/// logged, or one from Apple Health.
nonisolated struct BodyReading: Identifiable, Hashable, Sendable {
    nonisolated enum Origin: Hashable, Sendable {
        case logged(UUID)
        case health(UUID, source: String)
    }

    let origin: Origin
    let date: Date
    /// Kilograms, centimetres or percent.
    let value: Double

    var id: String {
        switch origin {
        case .logged(let u): "l-" + u.uuidString
        case .health(let u, _): "h-" + u.uuidString
        }
    }

    /// The entry behind it, for edit and delete. Nil for Health's own.
    var entryID: UUID? {
        if case .logged(let u) = origin { return u }
        return nil
    }

    var isLogged: Bool { entryID != nil }

    /// "Logged in Bruut" or the app that saved it.
    var sourceName: String {
        switch origin {
        case .logged: "Logged in Bruut"
        case .health(_, let source): source
        }
    }
}

// MARK: - Merging with Apple Health

/// Your entries and Apple Health's samples as one list, each weigh-in once.
nonisolated enum BodyMerge {
    /// Two readings this close in time and value are the same weigh-in.
    static let sameTime: TimeInterval = 120
    static let sameKilograms = 0.05
    static let sameCentimetres = 0.15
    static let samePercent = 0.05

    static func tolerance(for kind: BodyHealthKind) -> Double {
        switch kind {
        case .mass: sameKilograms
        case .bodyFat: samePercent
        case .waist: sameCentimetres
        }
    }

    /// Oldest first. Rules, in order:
    /// - every entry you logged is kept;
    /// - a Health sample Bruut saved for one of those entries is dropped
    ///   (the entry stands for it). One whose entry is gone, say after a
    ///   reinstall, is kept as Health's;
    /// - a Health sample within `sameTime` and `tolerance` of an entry is
    ///   dropped: you typed in what the scale also saved;
    /// - of Health samples that match each other the same way (one scale
    ///   saved through two apps), the first is kept.
    static func merge(logged: [(id: UUID, date: Date, value: Double)],
                      health: [HealthBodySample],
                      tolerance: Double) -> [BodyReading] {
        let ids = Set(logged.map(\.id))
        let mine = logged.sorted { $0.date < $1.date }
        let mineDates = mine.map(\.date)
        var kept: [HealthBodySample] = []
        for s in health.sorted(by: { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }) {
            if let e = s.entryID, ids.contains(e) { continue }
            // Entries within the time window, found by binary search.
            var i = lowerBound(mineDates, s.date.addingTimeInterval(-sameTime))
            var matched = false
            while i < mine.count, mine[i].date <= s.date.addingTimeInterval(sameTime) {
                if abs(mine[i].value - s.value) <= tolerance { matched = true; break }
                i += 1
            }
            if matched { continue }
            // Health duplicates: kept is in date order, so look back only
            // as far as the window reaches.
            var j = kept.count - 1
            var duplicate = false
            while j >= 0, s.date.timeIntervalSince(kept[j].date) <= sameTime {
                if abs(kept[j].value - s.value) <= tolerance { duplicate = true; break }
                j -= 1
            }
            if !duplicate { kept.append(s) }
        }
        var out = mine.map { BodyReading(origin: .logged($0.id), date: $0.date, value: $0.value) }
        out += kept.map { BodyReading(origin: .health($0.id, source: $0.source), date: $0.date, value: $0.value) }
        return out.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
    }

    /// The first index whose date is at or after `date`.
    static func lowerBound(_ dates: [Date], _ date: Date) -> Int {
        var lo = 0, hi = dates.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if dates[mid] < date { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    /// The sync identifier Bruut writes on its samples, and the entry in it.
    static let syncPrefix = "bruut.body."
    static func syncIdentifier(_ entryID: UUID) -> String { syncPrefix + entryID.uuidString }
    static func entryID(fromSyncIdentifier s: String?) -> UUID? {
        guard let s, s.hasPrefix(syncPrefix) else { return nil }
        return UUID(uuidString: String(s.dropFirst(syncPrefix.count)))
    }
}

// MARK: - Trend

/// One day with at least one weigh-in: the day's mean and the trend after it.
nonisolated struct TrendDay: Identifiable, Hashable, Sendable {
    /// The start of the day.
    let day: Date
    let mean: Double
    let trend: Double
    let count: Int
    var id: Date { day }
}

/// Trend weight: an exponentially weighted moving average of daily weigh-ins,
/// the approach of The Hacker's Diet, Happy Scale and MacroFactor.
///
/// - Several weigh-ins on one day count as their mean.
/// - Each day moves the trend `alpha` (10%) of the way to that day's
///   weight. A gap of n days counts as n days: the step is 1 − 0.9ⁿ, so a
///   weigh-in after a week away pulls harder than one the day after.
/// - The first days average everything so far (the step is at least
///   1 ⁄ days seen), so the trend doesn't hang on your first weigh-in.
/// - 10% a day lags a real change by about two weeks, about like a 20-day
///   simple average, and a salty day moves it by a tenth.
nonisolated enum BodyTrend {
    static let alpha = 0.1

    static func days(_ readings: [BodyReading], calendar: Calendar) -> [TrendDay] {
        var sums: [Date: (Double, Int)] = [:]
        for r in readings where r.value.isFinite {
            let d = calendar.startOfDay(for: r.date)
            let s = sums[d] ?? (0, 0)
            sums[d] = (s.0 + r.value, s.1 + 1)
        }
        var out: [TrendDay] = []
        var trend = 0.0
        var previous: Date?
        for (i, day) in sums.keys.sorted().enumerated() {
            guard let s = sums[day] else { continue }
            let mean = s.0 / Double(s.1)
            if let previous {
                let gap = max(1, calendar.dateComponents([.day], from: previous, to: day).day ?? 1)
                let step = max(1 - pow(1 - alpha, Double(gap)), 1 / Double(i + 1))
                trend += step * (mean - trend)
            } else {
                trend = mean
            }
            previous = day
            out.append(TrendDay(day: day, mean: mean, trend: trend, count: s.1))
        }
        return out
    }

    /// The trend as it stood on `date`: the last day at or before it. Nil
    /// before the first weigh-in.
    static func trend(on date: Date, in days: [TrendDay], calendar: Calendar) -> Double? {
        let d = calendar.startOfDay(for: date)
        let i = BodyMerge.lowerBound(days.map(\.day), d)
        if i < days.count, days[i].day == d { return days[i].trend }
        return i > 0 ? days[i - 1].trend : nil
    }

    /// How far the trend moved over the last `span` days, up to the newest
    /// weigh-in. Nil when the history doesn't reach back that far.
    static func change(over span: Int, in days: [TrendDay], calendar: Calendar) -> Double? {
        guard let last = days.last, let first = days.first,
              let from = calendar.date(byAdding: .day, value: -span, to: last.day),
              first.day <= from,
              let then = trend(on: from, in: days, calendar: calendar) else { return nil }
        return last.trend - then
    }

    /// Trend change a week, over the last four weeks, or over what there is
    /// when that's at least two weeks. Nil with less.
    static func weeklyRate(_ days: [TrendDay], calendar: Calendar) -> Double? {
        guard let last = days.last, let first = days.first else { return nil }
        let span = calendar.dateComponents([.day], from: first.day, to: last.day).day ?? 0
        guard span >= 14 else { return nil }
        let back = min(28, span)
        guard let change = change(over: back, in: days, calendar: calendar) else { return nil }
        return change / Double(back) * 7
    }
}

// MARK: - Ranges

/// The chart's time ranges.
nonisolated enum BodyRange: String, CaseIterable, Identifiable, Sendable {
    case month, quarter, half, year, all
    var id: String { rawValue }

    var short: String {
        switch self {
        case .month: "1M"
        case .quarter: "3M"
        case .half: "6M"
        case .year: "1Y"
        case .all: "All"
        }
    }

    var spoken: String {
        switch self {
        case .month: "Last month"
        case .quarter: "Last 3 months"
        case .half: "Last 6 months"
        case .year: "Last year"
        case .all: "All time"
        }
    }

    var months: Int? {
        switch self {
        case .month: 1
        case .quarter: 3
        case .half: 6
        case .year: 12
        case .all: nil
        }
    }

    /// Where the range starts, counted back from `end`. Nil for All.
    func start(endingAt end: Date, calendar: Calendar) -> Date? {
        guard let months else { return nil }
        return calendar.date(byAdding: .month, value: -months, to: calendar.startOfDay(for: end))
    }

    /// The days to plot, counted back from today, so a break shows as one:
    /// a point a day, or a week's mean a point once
    /// All spans more than about 14 months, so the chart stays readable.
    /// Each point keeps the trend as it stood at its last day.
    func points(_ days: [TrendDay], now: Date, calendar: Calendar) -> [TrendDay] {
        let inRange: [TrendDay]
        if let start = start(endingAt: now, calendar: calendar) {
            inRange = days.filter { $0.day >= start }
        } else {
            inRange = days
        }
        guard self == .all, let a = inRange.first?.day, let b = inRange.last?.day,
              b.timeIntervalSince(a) > 430 * 86_400 else { return inRange }
        return Self.weekly(inRange, calendar: calendar)
    }

    /// Weeks with weigh-ins: the mean of the days, the trend at the week's
    /// last day, dated on that day.
    static func weekly(_ days: [TrendDay], calendar: Calendar) -> [TrendDay] {
        var out: [TrendDay] = []
        var bucket: [TrendDay] = []
        var week: Date?
        func flush() {
            guard let last = bucket.last else { return }
            let mean = bucket.map(\.mean).reduce(0, +) / Double(bucket.count)
            out.append(TrendDay(day: last.day, mean: mean, trend: last.trend, count: bucket.reduce(0) { $0 + $1.count }))
            bucket = []
        }
        for d in days {
            let w = calendar.dateInterval(of: .weekOfYear, for: d.day)?.start ?? d.day
            if w != week { flush(); week = w }
            bucket.append(d)
        }
        flush()
        return out
    }
}

// MARK: - Goal

/// Which way your goal weight is from your trend.
nonisolated enum BodyGoalDirection: Sendable {
    case lose, gain
    /// Within `atGoal` of it.
    case hold

    /// Closer than this (kg) counts as at your goal.
    static let atGoal = 0.25

    static func from(goal: Double, current: Double) -> BodyGoalDirection {
        if goal < current - atGoal { return .lose }
        if goal > current + atGoal { return .gain }
        return .hold
    }
}

/// How a change reads against your goal. Never red: moving away from a
/// goal is shown plainly, not as a failure.
nonisolated enum BodyChangeTone: Sendable {
    /// Toward your goal: green.
    case toward
    /// Away from it: plain.
    case away
    /// No goal, at goal, or too small to call: plain.
    case neutral

    /// Under this (in kg or cm) the change counts as none.
    static let deadband = 0.05

    static func of(_ change: Double, direction: BodyGoalDirection?) -> BodyChangeTone {
        guard let direction, direction != .hold, abs(change) > deadband else { return .neutral }
        let down = change < 0
        return (direction == .lose) == down ? .toward : .away
    }
}

nonisolated enum BodyGoalMath {
    /// How much of the way from `start` to `goal` you've come, 0 to 1.
    static func progress(start: Double, current: Double, goal: Double) -> Double {
        let whole = start - goal
        guard abs(whole) > 0.000_1 else { return 1 }
        let done = (start - current) / whole
        return done.isFinite ? min(1, max(0, done)) : 0
    }

    /// Kilograms still to go, never negative.
    static func remaining(current: Double, goal: Double, start: Double) -> Double {
        start >= goal ? max(0, current - goal) : max(0, goal - current)
    }

    static func reached(current: Double, goal: Double, start: Double) -> Bool {
        start >= goal ? current <= goal + BodyGoalDirection.atGoal : current >= goal - BodyGoalDirection.atGoal
    }
}

// MARK: - Limits

nonisolated enum BodyLimits {
    /// A weigh-in: 20 to 400 kg (about 45 to 881 lb). Anything else is a typo.
    static let kilograms: ClosedRange<Double> = 20...400
    /// A goal weight: the same range as a weigh-in.
    static let goalKilograms: ClosedRange<Double> = 20...400
    /// An entry may be dated this far after now, for clock skew.
    static let futureTolerance: TimeInterval = 5 * 60
    /// Nothing before 2000.
    static let earliest = Date(timeIntervalSince1970: 946_684_800)

    static func isValidWeight(_ kg: Double) -> Bool { kg.isFinite && kilograms.contains(kg) }

    static func isValid(_ value: Double, site: BodySite) -> Bool {
        value.isFinite && site.validRange.contains(value)
    }

    static func isValidDate(_ date: Date, now: Date) -> Bool {
        date >= earliest && date.timeIntervalSince(now) <= futureTolerance
    }

    /// The weigh-in range in a unit, for messages: "45–881 lb".
    static func weightRangeText(_ units: BodyUnits) -> String {
        "\(Int(units.mass(kilograms.lowerBound).rounded(.up)))–\(Int(units.mass(kilograms.upperBound).rounded(.down))) \(units.massSymbol)"
    }
}

// MARK: - Typing

/// Numbers typed into a field: "38.5", or "38,5" where the decimal pad
/// shows a comma.
nonisolated enum BodyParse {
    static func number(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty, t != ".", t.filter({ $0 == "." }).count <= 1,
              t.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }) else { return nil }
        return Double(t.hasSuffix(".") ? String(t.dropLast()) : t)
    }
}

// MARK: - Keypad

/// What the entry keypad has typed: digits, one point, one decimal.
/// Opens showing the last value; the first digit replaces it, a nudge
/// changes it.
nonisolated struct BodyDraft: Equatable, Sendable {
    private(set) var text: String
    /// Showing the value it opened with: the next digit starts over.
    private(set) var fresh: Bool
    /// Digits before the point.
    let maxWhole: Int

    init(_ value: Double?, maxWhole: Int = 3) {
        self.maxWhole = maxWhole
        if let value, value.isFinite, value > 0 {
            text = BodyFormat.one(value)
            if text.hasSuffix(".0") { text = String(text.dropLast(2)) }
        } else {
            text = ""
        }
        fresh = true
    }

    var value: Double? {
        let t = text.hasSuffix(".") ? String(text.dropLast()) : text
        guard !t.isEmpty else { return nil }
        return Double(t)
    }

    /// "185.2", or "0" when empty, for the big number.
    var display: String { text.isEmpty ? "0" : text }

    /// A key: "0"..."9", "." or "⌫". False when it did nothing.
    @discardableResult
    mutating func press(_ key: String) -> Bool {
        if key == "⌫" {
            if fresh { text = ""; fresh = false; return true }
            guard !text.isEmpty else { return false }
            text.removeLast()
            return true
        }
        if fresh { text = ""; fresh = false }
        if key == "." {
            guard !text.contains(".") else { return false }
            text = text.isEmpty ? "0." : text + "."
            return true
        }
        guard key.count == 1, let c = key.first, c.isASCII, c.isNumber else { return false }
        if let dot = text.firstIndex(of: ".") {
            // One decimal place.
            guard text[text.index(after: dot)...].isEmpty else { return false }
        } else {
            if text == "0" { text = key; return true }
            guard text.count < maxWhole else { return false }
        }
        text.append(c)
        return true
    }

    /// Adds `step` (±0.1, ±1), rounded to a tenth, never below `floor`.
    mutating func nudge(_ step: Double, floor: Double = 0.1) {
        let base = value ?? 0
        let next = max(floor, ((base + step) * 10).rounded() / 10)
        var t = BodyFormat.one(next)
        if t.hasSuffix(".0") { t = String(t.dropLast(2)) }
        text = t
        fresh = false
    }
}
