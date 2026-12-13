import Foundation

// What the training heatmap and water widgets draw. The app writes these
// to the App Group (HomeWidgets in App/AppIntentsWidgetSync.swift) and the
// widget extension reads them. Pure value types and maths only: both
// targets compile this file, and the unit tests run it with a fixed
// calendar and "now".

/// Reads and writes Codable values in the App Group's UserDefaults.
nonisolated enum AppGroupStore {
    /// Unit tests point this at a suite of their own; nil everywhere else.
    nonisolated(unsafe) static var override: UserDefaults?

    static var defaults: UserDefaults? { override ?? UserDefaults(suiteName: WidgetSnapshot.group) }

    static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard override != nil || TrainingMode.adultConfirmed else { return nil }
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, key: String) {
        guard override != nil || TrainingMode.adultConfirmed, let data = try? JSONEncoder().encode(value) else { return }
        defaults?.set(data, forKey: key)
    }
}

// MARK: - Training heatmap

/// The workout log as the heatmap widget needs it: one count, one volume
/// and a record flag a day, for the last `dayCount` days. About 3 KB.
/// Days after `start + dayCount` (the widget lives on past midnight
/// without the app) read as rest: a workout can only be logged in the
/// app, and the app writes a new snapshot when one is.
nonisolated struct HeatmapSnapshot: Codable, Hashable, Sendable {
    static let key = "heatmapSnapshot"
    /// The widget's kind, for reloads.
    static let widgetKind = "heatmap"
    /// Enough for a 53-week grid and the twelve months view, today last.
    static let dayCount = 400

    /// Local start of the first day held.
    var start: Date
    /// The week's first day in the app's calendar (2 is Monday).
    var firstWeekday: Int
    /// Workouts started each day, oldest first, from `start`.
    var workouts: [Int]
    /// The weight each day moved: its workouts' volume added up.
    var volumes: [Int]
    /// Days, as offsets from `start`, with a record. Ascending.
    var records: [Int]

    /// One finished workout: when it started, its volume and whether it
    /// set a record. Mapped from the app's `WorkoutLog`.
    nonisolated struct Workout: Hashable, Sendable {
        var date: Date
        var volume: Int
        var hasRecord: Bool
    }

    /// What one day held.
    nonisolated struct Day: Hashable, Sendable {
        var workouts: Int
        var volume: Int
        var record: Bool
        static let empty = Day(workouts: 0, volume: 0, record: false)
    }

    /// The last `days` days ending today, each workout on the day it started.
    static func make(_ list: [Workout], calendar: Calendar, now: Date, days: Int = dayCount) -> HeatmapSnapshot {
        let count = max(1, days)
        let today = calendar.startOfDay(for: now)
        let first = calendar.date(byAdding: .day, value: -(count - 1), to: today).map { calendar.startOfDay(for: $0) } ?? today
        var workouts = Array(repeating: 0, count: count)
        var volumes = Array(repeating: 0, count: count)
        var records = Set<Int>()
        for workout in list {
            guard let i = offset(of: workout.date, from: first, calendar: calendar), (0..<count).contains(i) else { continue }
            workouts[i] += 1
            volumes[i] += max(0, workout.volume)
            if workout.hasRecord { records.insert(i) }
        }
        return HeatmapSnapshot(start: first, firstWeekday: calendar.firstWeekday, workouts: workouts,
                               volumes: volumes, records: records.sorted())
    }

    /// Whole calendar days from `start` to `date`; negative before it.
    static func offset(of date: Date, from start: Date, calendar: Calendar) -> Int? {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: date)).day
    }

    /// The day holding `date`; nothing for a day outside the snapshot.
    func day(_ date: Date, calendar: Calendar) -> Day {
        guard let i = Self.offset(of: date, from: start, calendar: calendar), workouts.indices.contains(i) else { return .empty }
        return Day(workouts: workouts[i], volume: volumes.indices.contains(i) ? volumes[i] : 0, record: records.contains(i))
    }

    /// Gregorian, the given week start, the phone's time zone as it changes:
    /// the app's TrainingLog calendar.
    static func calendar(firstWeekday: Int) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = firstWeekday
        c.timeZone = .autoupdatingCurrent
        return c
    }

    var calendar: Calendar { Self.calendar(firstWeekday: firstWeekday) }

    static func load() -> HeatmapSnapshot? { AppGroupStore.load(HeatmapSnapshot.self, key: key) }
    func save() { AppGroupStore.save(self, key: Self.key) }

    /// For the widget gallery only (its preview and placeholder), never a
    /// person's widget: a made-up Monday, Wednesday, Friday routine, so
    /// regular it reads as a sample.
    static func sample(now: Date) -> HeatmapSnapshot {
        let cal = calendar(firstWeekday: 2)
        let today = cal.startOfDay(for: now)
        var list: [Workout] = []
        for back in 0..<dayCount {
            guard let day = cal.date(byAdding: .day, value: -back, to: today) else { continue }
            guard [2, 4, 6].contains(cal.component(.weekday, from: day)) else { continue }
            list.append(Workout(date: day.addingTimeInterval(18 * 3600), volume: 8_000 + (back % 5) * 2_000,
                                hasRecord: back % 23 == 0))
        }
        return make(list, calendar: cal, now: now)
    }
}

/// One square on the widget heatmap.
nonisolated struct HeatCell: Hashable, Sendable, Identifiable {
    /// The same looks as the Profile heatmap's `HeatmapDay.Level`.
    nonisolated enum Level: Hashable, Sendable { case future, rest, trained, record }

    /// Local start of the day.
    let date: Date
    let level: Level
    /// How deep a trained day's green is, 1 to 3; 0 for any other day.
    let tier: Int
    let isToday: Bool
    /// Workouts started that day.
    let workouts: Int

    var id: Date { date }
}

/// A month of squares for the twelve months view: rows of seven in the
/// calendar's week order, nil outside the month.
nonisolated struct HeatMonth: Hashable, Sendable, Identifiable {
    let start: Date
    let rows: [[HeatCell?]]
    var id: Date { start }
    var cells: [HeatCell] { rows.flatMap { $0 }.compactMap { $0 } }
}

/// A month's name over the week column it begins in.
nonisolated struct MonthMark: Hashable, Sendable, Identifiable {
    let column: Int
    let date: Date
    var id: Int { column }
}

/// The widget grids. The greens follow the Profile heatmap exactly
/// (`HeatmapDay.tier(peak:)`): graded against the busiest day on show.
nonisolated enum HeatmapGrid {
    /// 1 to 3 by the day's volume against `peak`: up to a third is 1, up to
    /// two thirds 2, above that 3. With nothing to compare, the middle.
    static func tier(volume: Int, peak: Int) -> Int {
        guard (peak > 0), (volume > 0) else { return 2 }
        let share = Double(volume) / Double(peak)
        if share > 2.0 / 3.0 { return 3 }
        if share > 1.0 / 3.0 { return 2 }
        return 1
    }

    /// `count` weeks as columns of seven days, oldest week first, ending
    /// with the week holding `now`. A missing snapshot reads as no workouts.
    static func weeks(_ count: Int, snapshot: HeatmapSnapshot?, calendar: Calendar, now: Date) -> [[HeatCell]] {
        let today = calendar.startOfDay(for: now)
        guard count > 0,
              let thisWeek = calendar.dateInterval(of: .weekOfYear, for: today)?.start,
              let first = calendar.date(byAdding: .weekOfYear, value: -(count - 1), to: thisWeek)
        else { return [] }
        let dates: [[Date]] = (0..<count).map { week in
            (0..<7).compactMap { day in
                calendar.date(byAdding: .day, value: week * 7 + day, to: first).map { calendar.startOfDay(for: $0) }
            }
        }
        let peak = peakVolume(dates.flatMap { $0 }, snapshot: snapshot, calendar: calendar, today: today)
        return dates.map { column in
            column.map { cell($0, snapshot: snapshot, calendar: calendar, today: today, peak: peak) }
        }
    }

    /// Columns turned into rows: row n holds every column's nth day.
    static func rows(_ columns: [[HeatCell]]) -> [[HeatCell?]] {
        let height = columns.map(\.count).max() ?? 0
        return (0..<height).map { r in
            columns.map { column -> HeatCell? in column.indices.contains(r) ? column[r] : nil }
        }
    }

    /// The last `count` months, oldest first and this month last, graded
    /// against the busiest day across all of them.
    static func months(_ count: Int, snapshot: HeatmapSnapshot?, calendar: Calendar, now: Date) -> [HeatMonth] {
        let today = calendar.startOfDay(for: now)
        guard count > 0, let thisMonth = calendar.dateInterval(of: .month, for: today)?.start else { return [] }
        let starts: [Date] = (0..<count).reversed().compactMap { back in
            calendar.date(byAdding: .month, value: -back, to: thisMonth).map { calendar.startOfDay(for: $0) }
        }
        let days: [[Date]] = starts.map { daysInMonth($0, calendar: calendar) }
        let peak = peakVolume(days.flatMap { $0 }, snapshot: snapshot, calendar: calendar, today: today)
        var out: [HeatMonth] = []
        for (i, start) in starts.enumerated() {
            let lead = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
            var cells: [HeatCell?] = Array(repeating: nil, count: lead)
            cells.append(contentsOf: days[i].map { date -> HeatCell? in
                cell(date, snapshot: snapshot, calendar: calendar, today: today, peak: peak)
            })
            while cells.count % 7 != 0 { cells.append(nil) }
            let rows: [[HeatCell?]] = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<($0 + 7)]) }
            out.append(HeatMonth(start: start, rows: rows))
        }
        return out
    }

    /// Workouts started this month, up to today.
    static func workouts(inMonthOf now: Date, snapshot: HeatmapSnapshot?, calendar: Calendar) -> Int {
        guard let snapshot, let month = calendar.dateInterval(of: .month, for: now)?.start else { return 0 }
        let today = calendar.startOfDay(for: now)
        return daysInMonth(month, calendar: calendar)
            .filter { $0 <= today }
            .reduce(0) { $0 + snapshot.day($1, calendar: calendar).workouts }
    }

    /// The week columns holding the 1st of a month, for month names over a
    /// weeks grid.
    static func monthStarts(_ columns: [[HeatCell]], calendar: Calendar) -> [MonthMark] {
        var out: [MonthMark] = []
        for (i, column) in columns.enumerated() {
            if let first = column.first(where: { calendar.component(.day, from: $0.date) == 1 }) {
                out.append(MonthMark(column: i, date: first.date))
            }
        }
        return out
    }

    /// Workouts across the squares shown.
    static func workouts(in cells: [HeatCell]) -> Int {
        cells.reduce(0) { $0 + $1.workouts }
    }

    /// "1 workout this month", "No workouts yet this month".
    static func monthLine(_ count: Int) -> String {
        switch count {
        case ...0: "No workouts yet this month"
        case 1: "1 workout this month"
        default: "\(count) workouts this month"
        }
    }

    // MARK: Private

    private static func daysInMonth(_ start: Date, calendar: Calendar) -> [Date] {
        let length = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        return (0..<length).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: start).map { calendar.startOfDay(for: $0) }
        }
    }

    private static func peakVolume(_ dates: [Date], snapshot: HeatmapSnapshot?, calendar: Calendar, today: Date) -> Int {
        guard let snapshot else { return 0 }
        return dates.filter { $0 <= today }.map { snapshot.day($0, calendar: calendar).volume }.max() ?? 0
    }

    private static func cell(_ date: Date, snapshot: HeatmapSnapshot?, calendar: Calendar, today: Date, peak: Int) -> HeatCell {
        if date > today {
            return HeatCell(date: date, level: .future, tier: 0, isToday: false, workouts: 0)
        }
        let day = snapshot?.day(date, calendar: calendar) ?? HeatmapSnapshot.Day.empty
        let trained = day.workouts > 0
        let level: HeatCell.Level = trained ? (day.record ? .record : .trained) : .rest
        return HeatCell(date: date, level: level, tier: trained ? tier(volume: day.volume, peak: peak) : 0,
                        isToday: date == today, workouts: day.workouts)
    }
}

// MARK: - Water

/// Today's water as the widget shows it, written by the app from
/// WaterStore. Amounts are millilitres, as WaterStore keeps them.
nonisolated struct WaterSnapshot: Codable, Hashable, Sendable {
    static let key = "waterSnapshot"
    /// The widget's kind, for reloads.
    static let widgetKind = "water"
    /// Every kind that draws this snapshot: the small Water widget (Style
    /// in Edit Widget) and the medium and Lock Screen ones.
    static let widgetKinds = ["water", "water-more"]
    /// One US fluid ounce, as WaterUnit has it.
    static let millilitersPerOunce = 29.5735

    /// Local start of the day `milliliters` counts.
    var day: Date
    /// Drunk that day, glasses waiting in the inbox included.
    var milliliters: Double
    var goal: Double
    /// The usual glass: WaterStore's quick add.
    var glass: Double
    /// Shown in ounces; millilitres otherwise.
    var ounces: Bool
    /// Today by hour, 0 to 23, in millilitres (WaterDaySummary.hourly).
    /// Optional, so a snapshot from an older build still reads.
    var hours: [Double]? = nil
    /// The last seven days' totals in millilitres, today last.
    var week: [Double]? = nil

    /// Drunk on the day holding `now`: nothing yet on a later day.
    func total(on now: Date, calendar: Calendar) -> Double {
        calendar.isDate(day, inSameDayAs: now) ? milliliters : 0
    }

    /// Against the goal, uncapped.
    func progress(on now: Date, calendar: Calendar) -> Double {
        goal > 0 ? total(on: now, calendar: calendar) / goal : 0
    }

    /// With `ml` more drunk at `date`. A later day starts again from it.
    func adding(_ ml: Double, at date: Date, calendar: Calendar) -> WaterSnapshot {
        var next = self
        let start = calendar.startOfDay(for: date)
        if calendar.isDate(day, inSameDayAs: date) {
            next.milliliters = max(0, next.milliliters + ml)
            if var h = next.hours, h.count == 24 {
                let i = calendar.component(.hour, from: date)
                if ml >= 0 {
                    h[i] += ml
                } else {
                    // A removal comes off the latest hours first, as the store's does.
                    var left = -ml
                    for j in stride(from: i, through: 0, by: -1) where left > 0 {
                        let take = min(h[j], left)
                        h[j] -= take
                        left -= take
                    }
                }
                next.hours = h
            }
            if var w = next.week, !w.isEmpty { w[w.count - 1] = next.milliliters; next.week = w }
        } else if start > day {
            next.day = start
            next.milliliters = max(0, ml)
            next.hours = nil
            next.week = nil
        }
        return next
    }

    /// Past the goal, how much of the card floods: nothing under 110%,
    /// then 30% of the past-goal share, capped at 30% of the card, so the
    /// state word and its ring always sit on black.
    static func flood(progress: Double) -> Double {
        guard progress.isFinite, progress >= 1.1 else { return 0 }
        return min(0.30, (progress - 1) * 0.3)
    }

    var unitLabel: String { ounces ? "oz" : "ml" }

    /// "58" or "1,050", rounded the way WaterUnit shows it: whole ounces or
    /// millilitres, and a preset's millilitres to the nearest 10.
    func number(_ ml: Double, preset: Bool = false) -> String {
        let value = ounces ? ml / Self.millilitersPerOunce : ml
        let rounded = (ounces || !preset) ? value.rounded() : (value / 10).rounded() * 10
        guard rounded.isFinite, abs(rounded) < 1_000_000_000 else { return "0" }
        return Int(rounded).formatted()
    }

    /// "58 oz".
    func format(_ ml: Double, preset: Bool = false) -> String { number(ml, preset: preset) + " " + unitLabel }

    /// An amount in the display unit as the widgets count it: whole ounces
    /// or millilitres, a preset's millilitres to the nearest 10 (`number`).
    func display(_ ml: Double, preset: Bool = false) -> Int {
        let value = ounces ? ml / Self.millilitersPerOunce : ml
        let rounded = (ounces || !preset) ? value.rounded() : (value / 10).rounded() * 10
        guard rounded.isFinite, abs(rounded) < 1_000_000_000 else { return 0 }
        return Int(rounded)
    }

    /// "+12 oz", "+350 ml", and a litre or more in litres: "+1 L", "+1.5 L".
    var glassText: String { "+" + drinkText }

    /// Your drink without the plus: "12 oz", "1 L".
    var drinkText: String {
        if !ounces {
            let ml = (glass / 10).rounded() * 10
            if ml.isFinite, ml >= 1_000 {
                let l = (ml / 10).rounded() / 100
                return l.formatted(.number.precision(.fractionLength(0...2)).grouping(.never)) + " L"
            }
        }
        return format(glass, preset: true)
    }

    /// The controls that add or take off your drink, reloaded when it changes.
    static let addControlKind = "com.skyhuddle.bruut.control.log-water"
    static let removeControlKind = "com.skyhuddle.bruut.control.remove-water"

    static func load() -> WaterSnapshot? { AppGroupStore.load(WaterSnapshot.self, key: key) }
    func save() { AppGroupStore.save(self, key: Self.key) }

    /// For the widget gallery only (its preview and placeholder), never a
    /// person's widget: round sample numbers.
    static func sample(now: Date) -> WaterSnapshot {
        WaterSnapshot(day: Calendar.autoupdatingCurrent.startOfDay(for: now),
                      milliliters: 60 * millilitersPerOunce, goal: 100 * millilitersPerOunce,
                      glass: 12 * millilitersPerOunce, ounces: true,
                      hours: (0..<24).map { [7: 16.0, 9: 12.0, 11: 8.0, 13: 12.0, 15: 12.0][$0].map { $0 * millilitersPerOunce } ?? 0 },
                      week: [82.0, 104, 64, 100, 91, 70, 60].map { $0 * millilitersPerOunce })
    }
}

/// A glass logged from a widget or control while the app couldn't take it
/// (the widget extension can't reach WaterStore). The app takes these in
/// when it next runs, dated when they were tapped.
nonisolated struct PendingWater: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var date: Date
    /// Nil: the usual glass, as the app has it when it takes the entry in.
    var milliliters: Double?
    /// True for a glass taken off (the widget's −). Nil in older entries.
    var remove: Bool? = nil
}

/// The App Group list of glasses waiting for the app.
nonisolated enum WaterInbox {
    static let key = "waterInbox"

    static func load() -> [PendingWater] { AppGroupStore.load([PendingWater].self, key: key) ?? [] }

    /// Every tap waits, however many, until the app takes them in: none is
    /// ever dropped (the list used to keep only the newest 200). The app
    /// empties it each time it runs, so it stays small.
    static func append(_ entry: PendingWater) {
        AppGroupStore.save(load() + [entry], key: key)
    }

    /// Takes out the entries the app has logged. Re-reads first, so a tap
    /// that landed meanwhile stays.
    static func remove(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let rest = load().filter { !ids.contains($0.id) }
        if rest.isEmpty {
            AppGroupStore.defaults?.removeObject(forKey: key)
        } else {
            AppGroupStore.save(rest, key: key)
        }
    }

    /// Millilitres waiting for the day holding `now`, a nil amount counted
    /// as `glass`.
    static func milliliters(on now: Date, calendar: Calendar, glass: Double) -> Double {
        load().filter { calendar.isDate($0.date, inSameDayAs: now) }
            .reduce(0) { $0 + ($1.remove == true ? -1 : 1) * ($1.milliliters ?? glass) }
    }
}
