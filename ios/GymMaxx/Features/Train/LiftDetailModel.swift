import Foundation

// The lift sheet's Records board, worked out from one `LiftSeries`. Pure:
// it reads the saved sets the series holds and the app's own record rule,
// never anything of its own.
//
// - What counts as a record is `LoggedSet.record`, saved by the logger from
//   `LiftHistory.beats` (heavier than ever, more reps than ever at this
//   weight or heavier, or a higher estimated max). The timeline is exactly
//   the Plate Wall's plates for this lift (`PlateWall.plates`), so the two
//   always agree.
// - The bests on the board (heaviest set, estimated max, set and session
//   volume) are all-time bests, each with the day it was first reached and
//   the best it beat. The first workout sets a baseline and beat nothing.
// - The rep records are the per-weight frontier `LiftHistory.raise` stores
//   (`LiftBest.frontier`): the most reps done at each weight, where no other
//   set has both more weight and more reps. The record rule reads the same
//   list, so the table and the gold banner can't disagree.
// - Warm-ups never become `LoggedSet`s, so none of this ever sees one.

/// One best on the board: the number, the day and set it came from, and the
/// best it beat. `beat` is nil for a best set in the first workout logged.
nonisolated struct BoardBest: Hashable, Sendable {
    let value: Int
    let date: Date
    /// The set it came from; nil for a session total.
    let set: LiftSeries.SetLine?
    let beat: Int?
    let beatSet: LiftSeries.SetLine?
    let beatDate: Date?
}

/// The most reps done at one weight, and the day it was first done.
nonisolated struct RepRecord: Hashable, Sendable, Identifiable {
    let weight: Int
    let reps: Int
    /// The first workout with a set at this weight for at least these reps.
    let date: Date?
    /// Epley from this set, when it's 1 to 10 reps of a loaded lift.
    let estimate: Int?
    var id: Int { weight }
}

/// The longest run of calendar weeks in a row with at least one session.
nonisolated struct WeekRun: Hashable, Sendable {
    let weeks: Int
    /// The start of the first week and of the last.
    let start: Date
    let end: Date
}

struct LiftRecordBoard {
    /// The best top set: heaviest (then most reps), least help, or most reps.
    let topSet: BoardBest?
    /// The best estimated max, from sets of 1 to 10 reps; nil for lifts
    /// without an estimate.
    let estimate: BoardBest?
    /// The most weight × reps in one set.
    let setVolume: BoardBest?
    /// The most weight × reps in one workout.
    let sessionVolume: BoardBest?
    /// Heaviest first (least help first for assisted lifts); empty for
    /// bodyweight lifts, which only count reps.
    let reps: [RepRecord]
    let run: WeekRun?
    /// Every record of this lift, newest first: the Plate Wall's plates.
    let plates: [RecordPlate]
    let sessions: Int

    var isEmpty: Bool { sessions == 0 }

    /// The plate hung for the best top set, when it was a record (a best
    /// set in the first workout logged was a baseline, not a record).
    var bestPlate: RecordPlate? {
        guard let t = topSet else { return nil }
        return plates.first { $0.date == t.date }
    }

    /// A best that was saved as a record when it was done, and beat one
    /// before it: the only one the lift's page prints in gold.
    func isRecord(_ best: BoardBest) -> Bool {
        best.beat != nil && plates.contains { $0.date == best.date }
    }

    static func build(_ series: LiftSeries, calendar: Calendar = .current) -> LiftRecordBoard {
        let sessions = series.sessions
        let rule = series.rule

        let top = climb(sessions, { s -> LiftSeries.SetLine? in s.top }) { LiftSeries.isBetter($0, than: $1, rule: rule) }
        let topBest = top.map { t in
            BoardBest(value: rule == .reps ? t.now.value.reps : t.now.value.weight, date: t.now.session.date,
                      set: t.now.value, beat: t.before.map { rule == .reps ? $0.value.reps : $0.value.weight },
                      beatSet: t.before?.value, beatDate: t.before?.session.date)
        }

        var estimate: BoardBest?
        if series.hasEstimate {
            let e = climb(sessions, { s -> Int? in s.estimate }) { $0 > $1 }
            estimate = e.map { t in
                BoardBest(value: t.now.value, date: t.now.session.date, set: t.now.session.estimateFrom,
                          beat: t.before?.value, beatSet: t.before?.session.estimateFrom, beatDate: t.before?.session.date)
            }
        }

        // The best single set by volume in each session, then the climb.
        let perSet = climb(sessions, { s -> (volume: Int, line: LiftSeries.SetLine)? in
            var best: (volume: Int, line: LiftSeries.SetLine)?
            for set in s.sets where set.reps > 0 {
                let v = series.volume(of: set)
                if v > (best?.volume ?? 0) { best = (volume: v, line: series.line(set)) }
            }
            return best
        }) { $0.volume > $1.volume }
        let setVolume = perSet.map { t in
            BoardBest(value: t.now.value.volume, date: t.now.session.date, set: t.now.value.line,
                      beat: t.before?.value.volume, beatSet: t.before?.value.line, beatDate: t.before?.session.date)
        }

        let total = climb(sessions, { s -> Int? in s.volume > 0 ? s.volume : nil }) { $0 > $1 }
        let sessionVolume = total.map { t in
            BoardBest(value: t.now.value, date: t.now.session.date, set: nil,
                      beat: t.before?.value, beatSet: nil, beatDate: t.before?.session.date)
        }

        let all = series.allSets
        let plates = series.lift.keepsRecords
            ? PlateWall.plates(from: all, lift: { _ in series.lift })
            : []

        return LiftRecordBoard(topSet: topBest, estimate: estimate, setVolume: setVolume, sessionVolume: sessionVolume,
                               reps: repRecords(series), run: weekRun(sessions.map(\.date), calendar: calendar),
                               plates: plates, sessions: sessions.count)
    }

    // MARK: Pieces

    /// Walks the sessions oldest first and keeps each new best: the last
    /// one reached and the one before it. A session with no value is
    /// skipped; an equal value never replaces the first time it was done.
    static func climb<T>(_ sessions: [LiftSeries.Session], _ pick: (LiftSeries.Session) -> T?,
                         better: (T, T) -> Bool) -> (now: (session: LiftSeries.Session, value: T),
                                                       before: (session: LiftSeries.Session, value: T)?)? {
        var best: (session: LiftSeries.Session, value: T)?
        var previous: (session: LiftSeries.Session, value: T)?
        for s in sessions {
            guard let v = pick(s) else { continue }
            if let b = best, !better(v, b.value) { continue }
            previous = best
            best = (session: s, value: v)
        }
        guard let best else { return nil }
        return (now: best, before: previous)
    }

    /// The stored frontier (`LiftHistory.raise` folded over every set, as
    /// `PlateWall.best` does it), each point with the first day it was done.
    static func repRecords(_ series: LiftSeries) -> [RepRecord] {
        guard series.rule != .reps, !series.isEmpty else { return [] }
        let best = PlateWall.best(of: series.allSets, lift: series.lift)
        guard let points = best.frontier else { return [] }
        return points.map { p in
            let first = series.sessions.first { s in
                s.sets.contains { set in
                    let l = series.line(set)
                    return l.weight == p.weight && l.reps >= p.reps
                }
            }
            let e = series.hasEstimate ? SmartSets.estimatedMax(weight: p.weight, reps: p.reps) : nil
            return RepRecord(weight: p.weight, reps: p.reps, date: first?.date, estimate: e)
        }
    }

    /// The longest run of weeks in a row with a session; ties go to the
    /// newest run. Nil with no sessions.
    static func weekRun(_ dates: [Date], calendar: Calendar) -> WeekRun? {
        let weeks = Set(dates.compactMap { calendar.dateInterval(of: .weekOfYear, for: $0)?.start }).sorted()
        guard let first = weeks.first else { return nil }
        var best = WeekRun(weeks: 1, start: first, end: first)
        var runStart = first
        var count = 1
        for (prev, week) in zip(weeks, weeks.dropFirst()) {
            let next = calendar.date(byAdding: .weekOfYear, value: 1, to: prev)
            let adjacent = next.map { calendar.isDate($0, equalTo: week, toGranularity: .weekOfYear) } ?? false
            if adjacent {
                count += 1
            } else {
                runStart = week
                count = 1
            }
            if count >= best.weeks { best = WeekRun(weeks: count, start: runStart, end: week) }
        }
        return best
    }
}
