import Foundation

// What the Steps and Water widgets show (DESIGN.md "Widgets", "Lock
// Screen"; steps-widget.html, water-widget.html, widgets.html), worked out
// from the App Group snapshots as plain values: the numbers, the words, the
// week's columns, the insights, the lit segments. Compiled into the app and
// the widget extension, so the widgets and the app's screenshot gallery
// draw the same thing, and the unit tests check it with a fixed calendar
// and "now". Every isolation is written out.

// MARK: - Steps

/// One day in the large Steps widget's week, Monday (the calendar's first
/// day) first.
nonisolated struct StepsWeekColumn: Equatable, Sendable {
    nonisolated enum State: Equatable, Sendable {
        /// The goal was met: emerald.
        case met
        /// An earlier day short of it: white.
        case short
        case unknown, excused
        /// Today, still under way: an outline.
        case today
        /// Still to come: a stub.
        case future
    }

    /// "M", "T", "W".
    let letter: String
    /// "Mon", "Tue", for "best day · Tue".
    let name: String
    let steps: Int
    let state: State
}

/// Steps as every widget face draws it.
nonisolated struct StepsFace: Equatable, Sendable {
    /// False until the app has written a snapshot: the faces show "–".
    let loaded: Bool
    let steps: Int
    let goal: Int
    let miles: Double?
    /// Today, hour by hour, midnight first (24).
    let hours: [Int]
    /// Your usual day hour by hour, or nil.
    let usual: [Int]?
    let hourNow: Int
    /// Approximation from hourly totals. Never display this as a measured time.
    let metAt: Date?
    /// This calendar week, its first day first.
    let week: [StepsWeekColumn]

    var saved: Bool {
        loaded && goal > 0 && week.last(where: { $0.state != .future })?.state == .excused
    }

    var met: Bool { loaded && !saved && goal > 0 && steps >= goal }

    func displayWords(_ normal: TileWords, empty: String = "Open Bruut for steps") -> TileWords {
        guard loaded else { return TileWords([.plain(empty)]) }
        if saved { return TileWords([.plain("Day saved")]) }
        if goal <= 0 { return TileWords([.plain("Goal paused")]) }
        return normal
    }

    var mediumWords: TileWords {
        displayWords(StepsWidgetWords.medium(steps: steps, goal: goal, metAt: nil), empty: "Open Bruut")
    }

    var mediumDetail: String? {
        guard loaded else { return nil }
        if saved || goal <= 0 { return miles.map { StepsTileWords.miles($0) } }
        return StepsWidgetWords.mediumLine(miles: StepsTileWords.miles(miles), steps: steps, goal: goal)
    }

    var largeWords: TileWords {
        displayWords(StepsWidgetWords.large(steps: steps, goal: goal), empty: "Open Bruut to read Apple Health.")
    }

    /// Share of the goal, uncapped.
    var progress: Double { goal > 0 ? Double(steps) / Double(goal) : 0 }

    /// From the snapshot the app wrote (nil before it has), at `now`. A
    /// snapshot from an earlier day cannot establish today’s count.
    static func make(_ snap: StepsSnapshot?, now: Date, calendar cal: Calendar) -> StepsFace {
        let hourNow = cal.component(.hour, from: now)
        guard let snap, snap.day == cal.startOfDay(for: now) else {
            return StepsFace(loaded: false, steps: 0, goal: 10_000, miles: nil, hours: Array(repeating: 0, count: 24),
                             usual: nil, hourNow: hourNow, metAt: nil,
                             week: weekColumns(snap: nil, steps: 0, goal: 10_000, now: now, calendar: cal))
        }
        let today = cal.isDate(snap.day, inSameDayAs: now)
        let steps = today ? max(0, snap.steps) : 0
        let hours: [Int] = today && snap.hours.count == 24 ? snap.hours : Array(repeating: 0, count: 24)
        let usual = snap.usual.flatMap { $0.count == 24 ? $0 : nil }
        let metAt = HourlyBars.metAt(hours: hours, goal: snap.goal, calendar: cal, day: now)
        return StepsFace(loaded: true, steps: steps, goal: snap.goal, miles: today ? snap.miles : nil,
                         hours: hours, usual: usual, hourNow: hourNow,
                         metAt: steps >= snap.goal && snap.goal > 0 ? metAt : nil,
                         week: weekColumns(snap: snap, steps: steps, goal: snap.goal, now: now, calendar: cal))
    }

    /// The calendar week holding `now`: earlier days from the snapshot's
    /// last seven (missing observations excluded), today from today's count,
    /// later days still to come.
    static func weekColumns(snap: StepsSnapshot?, steps: Int, goal: Int, now: Date, calendar cal: Calendar) -> [StepsWeekColumn] {
        let today = cal.startOfDay(for: now)
        guard let start = cal.dateInterval(of: .weekOfYear, for: today)?.start else { return [] }
        let letters = cal.veryShortStandaloneWeekdaySymbols
        let names = cal.shortStandaloneWeekdaySymbols
        return (0..<7).compactMap { i -> StepsWeekColumn? in
            guard let day = cal.date(byAdding: .day, value: i, to: start) else { return nil }
            let wd = cal.component(.weekday, from: day) - 1
            let letter = letters.indices.contains(wd) ? letters[wd] : ""
            let name = names.indices.contains(wd) ? names[wd] : ""
            if day > today {
                return StepsWeekColumn(letter: letter, name: name, steps: 0, state: .future)
            }
            if cal.isDate(day, inSameDayAs: today) {
                guard let snap else { return StepsWeekColumn(letter: letter, name: name, steps: 0, state: .unknown) }
                if goal == 0 || snap.week.last(where: { $0.day == today })?.excused == true {
                    return StepsWeekColumn(letter: letter, name: name, steps: steps, state: .excused)
                }
                let met = goal > 0 && steps >= goal
                return StepsWeekColumn(letter: letter, name: name, steps: steps, state: met ? .met : .today)
            }
            let entry = snap?.week.first { cal.isDate($0.day, inSameDayAs: day) }
            guard let entry else { return StepsWeekColumn(letter: letter, name: name, steps: 0, state: .unknown) }
            let state: StepsWeekColumn.State = entry.excused == true ? .excused
                : entry.goal <= 0 ? .unknown : entry.met ? .met : .short
            return StepsWeekColumn(letter: letter, name: name, steps: max(0, entry.steps), state: state)
        }
    }

    /// The busiest hour today: its steps and "12 PM". Nil before a step.
    var bestHour: (steps: Int, label: String)? {
        guard let peak = hours.max(), peak > 0, let h = hours.firstIndex(of: peak) else { return nil }
        return (peak, Self.hourLabel(h))
    }

    /// The best day this week so far, with its short name.
    var bestDay: StepsWeekColumn? {
        week.filter { $0.state != .future && $0.steps > 0 }.max { $0.steps < $1.steps }
    }

    /// Days this week so far at the goal, and how many days so far: "3 of 5".
    var daysAtGoal: (met: Int, of: Int) {
        let so = week.filter { [.today, .short, .met].contains($0.state) }
        return (so.filter { $0.state == .met }.count, so.count)
    }

    /// "12 PM", "7 AM", "12 AM".
    static func hourLabel(_ h: Int) -> String {
        let hour = ((h % 24) + 24) % 24
        let twelve = hour % 12 == 0 ? 12 : hour % 12
        return "\(twelve) \(hour < 12 ? "AM" : "PM")"
    }

    /// "7:44 PM" in the phone's style.
    static func time(_ date: Date?) -> String? {
        date?.formatted(date: .omitted, time: .shortened)
    }
}

/// The words the Steps widgets add to the tile's (StepsTileWords).
nonisolated enum StepsWidgetWords {
    private static func n(_ v: Int) -> String { v.formatted() }

    /// The medium widget, right of the number: "2,588 to go" or "Goal met
    /// at 7:44 PM" (skyM).
    static func medium(steps: Int, goal: Int, metAt: String?) -> TileWords {
        guard goal > 0 else { return TileWords([.plain("Goal paused")]) }
        if steps >= goal {
            return TileWords([.met("Goal met"), .plain(metAt.map { " at \($0)" } ?? "")])
        }
        return TileWords([.bold(n(goal - steps)), .plain(" to go")])
    }

    /// Under it: "3.4 mi · 74%" (the percent never reads 100 short of the goal).
    static func mediumLine(miles: String, steps: Int, goal: Int) -> String {
        guard goal > 0 else { return miles }
        return "\(miles) · \(percent(steps: steps, goal: goal))%"
    }

    /// The large widget: "2,588 short of 10,000." or "Goal met. 2,410 over." (stepsL).
    static func large(steps: Int, goal: Int) -> TileWords {
        guard goal > 0 else { return TileWords([.plain("Goal paused.")]) }
        if steps >= goal {
            return TileWords([.met("Goal met."), .plain(" "), .bold(n(steps - goal)), .plain(" over.")])
        }
        return TileWords([.bold(n(goal - steps)), .plain(" short of \(n(goal)).")])
    }

    /// Whole percent of the goal, rounded down: 7,412 of 10,000 is 74.
    static func percent(steps: Int, goal: Int) -> Int {
        guard goal > 0 else { return 0 }
        return Int((Double(max(0, steps)) * 100 / Double(goal)).rounded(.down))
    }
}

/// The 20 segments of the large widget and the Lock Screen (Home's bar):
/// how many are lit. Rounded to the nearest, but all of them only at the
/// goal, so a full bar always means "goal met".
nonisolated enum WidgetSegments {
    static let count = 20

    static func lit(_ progress: Double, of n: Int = count) -> Int {
        let p = progress.isFinite ? max(0, progress) : 0
        if p >= 1 { return n }
        return min(n - 1, Int((p * Double(n)).rounded()))
    }
}

// MARK: - Water

/// Water as every widget face draws it, in the display unit.
nonisolated struct WaterFace: Equatable, Sendable {
    let loaded: Bool
    /// Today and the goal, whole ounces or millilitres.
    let amount: Int
    let goal: Int
    /// Your drink, as its button and the Glasses count it.
    let drink: Double
    /// "oz" or "ml".
    let unit: String
    /// "+12 oz", "+1 L": the add button's label.
    let addText: String
    /// "12 oz", "1 L": the medium widget's "Add 12 oz".
    let drinkText: String
    /// Share of the goal, uncapped.
    let progress: Double

    var met: Bool { loaded && goal > 0 && amount >= goal }

    static func make(_ snap: WaterSnapshot?, now: Date, calendar cal: Calendar) -> WaterFace {
        guard let snap else {
            return WaterFace(loaded: false, amount: 0, goal: 100, drink: 12, unit: "oz", addText: "+12 oz",
                             drinkText: "12 oz", progress: 0)
        }
        let total = snap.total(on: now, calendar: cal)
        return WaterFace(loaded: true, amount: snap.display(total), goal: snap.display(snap.goal),
                         drink: Double(max(1, snap.display(snap.glass, preset: true))), unit: snap.unitLabel,
                         addText: snap.glassText, drinkText: snap.drinkText,
                         progress: snap.progress(on: now, calendar: cal))
    }

    /// The medium widget's line (waterM): "42 oz to go.", "4 oz over.",
    /// "Goal met." on the dot.
    static func mediumWords(amount v: Int, goal g: Int, unit: String) -> TileWords {
        guard g > 0 else { return TileWords([.plain("No goal set.")]) }
        if v < g { return TileWords([.bold("\((g - v).formatted()) \(unit)"), .plain(" to go.")]) }
        if v == g { return TileWords([.met("Goal met.")]) }
        return TileWords([.bold("\((v - g).formatted()) \(unit)"), .plain(" over.")])
    }
}

// MARK: - Lock Screen, rectangular

/// The rectangular Steps and Water faces, top to bottom: the caps row at
/// the top, the bar at the bottom, and the number between them with as
/// much space over its digits as under them, at whatever height the system
/// gives the widget (about 60 pt on a phone, 72 in the gallery).
nonisolated enum LockRows {
    /// The caps row's top, and where its 11 pt caps end: 2 down, plus the
    /// line's ascent (10.5).
    static let capsTop: CGFloat = 2
    static let capsBottom: CGFloat = 12.5
    /// The number's 24 pt line, and its digits inside it (Unbounded's
    /// figures sit from 0.11 to 0.875 of the size in a line that tall).
    static let number: CGFloat = 24
    static let digitsTop: CGFloat = 2.6
    static let digitsBottom: CGFloat = 21
    /// The segment bar: 9 tall, 4 up from the bottom.
    static let bar: CGFloat = 9
    static let barBottom: CGFloat = 4

    static func barTop(height: CGFloat) -> CGFloat { height - barBottom - bar }

    /// The number line's top: the gap from the caps down to the digits is
    /// the gap from the digits down to the bar.
    static func numberTop(height: CGFloat) -> CGFloat {
        (capsBottom + barTop(height: height) - digitsTop - digitsBottom) / 2
    }
}
