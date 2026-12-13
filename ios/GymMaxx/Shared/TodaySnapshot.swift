import Foundation

// What the Today's Workout and State widgets draw beyond WidgetSnapshot:
// today's lift list, and whether today was already trained, set a record,
// is a recommended rest day or falls in a deload week. The app writes it
// (HomeWidgets in App/AppIntentsWidgetSync.swift); the widget extension
// reads it. Pure value types and rules only: both targets compile this
// file, and the unit tests run it with a fixed calendar and "now".

nonisolated struct TodaySnapshot: Codable, Hashable, Sendable {
    static let key = "todaySnapshot"
    /// The widgets' kinds, for reloads.
    static let todayKind = "today"
    static let stateKind = "state"
    /// The most plan rows a large widget has room for.
    static let maxLifts = 6

    /// One lift of today's plan.
    nonisolated struct PlanLift: Codable, Hashable, Sendable {
        var name: String
        var sets: Int
        var reps: Int
        /// The top weight as the row shows it: "230", "BW", or "" with none yet.
        var top: String
        /// The SF Symbol drawn beside it (LiftGlyph).
        var glyph: String
        /// A varying prescription must never be expanded to N copies of the top set.
        var varies: Bool? = nil
        var reviewInApp: Bool? = nil
        var scheme: String {
            if varies == true || reviewInApp == true { return sets == 1 ? "1 set" : "\(sets) sets" }
            return "\(sets) × \(reps)"
        }
    }

    /// A workout saved today.
    nonisolated struct Trained: Codable, Hashable, Sendable {
        var name: String
        /// Time trained, nil for a log without a finish time.
        var seconds: Int?
        var sets: Int
        var volume: Int
        var records: Int
    }

    /// Missing on older snapshots containing readiness-adjusted prescriptions.
    var planVersion: Int = 4
    var activeStart: Date? = nil
    /// Local start of the day the snapshot describes.
    var day: Date
    /// Today's plan: "Push Day".
    var name: String
    /// The program's week, from 1; 0 for a program that doesn't count weeks.
    var programWeek: Int
    /// The program's lighter week.
    var deload: Bool
    var lifts: [PlanLift]
    /// Nil until a workout is saved that day.
    var trained: Trained?
    /// The day's first record: "Bench Press · 235 × 5".
    var record: String?
    /// Legacy compatibility only. Current snapshots always write false.
    var restDay: Bool

    /// What a workout this size adds up to: "6 lifts · 18 sets".
    var sizeLine: String {
        let sets = lifts.reduce(0) { $0 + $1.sets }
        return "\(lifts.count) \(lifts.count == 1 ? "lift" : "lifts") · \(sets) \(sets == 1 ? "set" : "sets")"
    }

    /// "Bench 230 × 6 · 6 lifts · 18 sets": the first lift's top set and the size.
    var detailLine: String {
        guard let first = lifts.first else { return "" }
        let short = first.name.split(separator: " ").first.map { String($0) } ?? first.name
        if activeStart != nil { return sizeLine }
        if first.reviewInApp == true { return "\(short) · Check in Bruut · \(sizeLine)" }
        if first.varies == true { return "\(short) · varied sets · \(sizeLine)" }
        let lead = ["", "BW", "–"].contains(first.top) ? "\(short) × \(first.reps)" : "\(short) \(first.top) × \(first.reps)"
        return "\(lead) · \(sizeLine)"
    }

    func isToday(_ now: Date, calendar: Calendar) -> Bool {
        planVersion == 4 && day == calendar.startOfDay(for: now)
    }

    /// Today's workout, only on the day it was written.
    func todaysTrained(on now: Date, calendar: Calendar) -> Trained? { isToday(now, calendar: calendar) ? trained : nil }
    func todaysRecord(on now: Date, calendar: Calendar) -> String? { isToday(now, calendar: calendar) ? record : nil }
    func isRestDay(on now: Date, calendar: Calendar) -> Bool { isToday(now, calendar: calendar) && restDay }

    /// "Push · 62 min · 18 sets · 41,250 lb"
    static func trainedLine(_ t: Trained) -> String {
        var parts = [WidgetText.tag(t.name).capitalized]
        if let s = t.seconds { parts.append(WidgetText.minutes(s)) }
        parts.append("\(t.sets) \(t.sets == 1 ? "set" : "sets")")
        if t.volume > 0 { parts.append("\(WidgetText.number(Units.whole(t.volume))) \(Units.current.symbol)") }
        return parts.joined(separator: " · ")
    }

    static func load(now: Date = .now) -> TodaySnapshot? {
        guard let snap = AppGroupStore.load(TodaySnapshot.self, key: key), snap.isToday(now, calendar: .autoupdatingCurrent) else { return nil }
        return snap
    }
    func save() { AppGroupStore.save(self, key: Self.key) }

    /// For the widget gallery only (its preview and placeholder), never a
    /// person's widget.
    static func sample(now: Date) -> TodaySnapshot {
        TodaySnapshot(day: Calendar.autoupdatingCurrent.startOfDay(for: now), name: "Push Day", programWeek: 4, deload: false,
                      lifts: [PlanLift(name: "Bench Press", sets: 4, reps: 6, top: "230", glyph: LiftGlyph.barbell),
                              PlanLift(name: "Incline DB Press", sets: 3, reps: 8, top: "70", glyph: LiftGlyph.dumbbell),
                              PlanLift(name: "Overhead Press", sets: 3, reps: 6, top: "135", glyph: LiftGlyph.barbell),
                              PlanLift(name: "Dip", sets: 3, reps: 10, top: "BW", glyph: LiftGlyph.barbell),
                              PlanLift(name: "Lateral Raise", sets: 3, reps: 12, top: "25", glyph: LiftGlyph.dumbbell),
                              PlanLift(name: "Tricep Pushdown", sets: 3, reps: 10, top: "60", glyph: LiftGlyph.dumbbell)],
                      trained: nil, record: nil, restDay: false)
    }
}

// MARK: - The State widget

/// The one state the State widget shows: the most important thing true
/// today, in this order (the owner's default, easy to change). Nothing true reads as `upNext`: a plain black
/// card with today's plan, no band.
nonisolated enum DayState: Hashable, Sendable {
    /// Gold: "Bench Press · 235 × 5".
    case record(String)
    /// Green: today's workout.
    case trained(TodaySnapshot.Trained)
    /// Green chevrons: weeks on target in a row, this week's target met.
    case streak(weeks: Int)
    /// Steel: the program's lighter week.
    case deload(week: Int)
    /// No band: what's next.
    case upNext(name: String, detail: String)

    /// Legacy rest recommendations and scores never override a plan.
    static func pick(today: TodaySnapshot?, widget: WidgetSnapshot, now: Date, calendar: Calendar) -> DayState {
        let today = today.flatMap { $0.isToday(now, calendar: calendar) ? $0 : nil }
        let widget = widget.current(on: now, calendar: calendar)
        if let r = today?.todaysRecord(on: now, calendar: calendar) { return .record(r) }
        if let t = today?.todaysTrained(on: now, calendar: calendar) { return .trained(t) }
        let done = widget.week.filter { $0 }.count
        if let t = today, t.deload { return .deload(week: t.programWeek) }
        if widget.streak > 0, !widget.week.isEmpty, done >= widget.week.count { return .streak(weeks: widget.streak) }
        let name = today?.name ?? widget.workoutName
        let detail = today?.detailLine ?? widget.workoutDetail
        return .upNext(name: name, detail: detail)
    }
}
