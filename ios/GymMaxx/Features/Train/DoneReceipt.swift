import Foundation

/// Build 29's finish receipt, worked out once from the finished workout:
/// its number ("Workout 59"), the lifts that went up on last time (and only
/// those), how many were skipped, the total's rise, and whether the day's
/// gold shows. Pure: the view reads it, the tests check it.
struct DoneReceipt: Equatable {
    /// A lift that went up on last time, as its row says it.
    struct Up: Equatable, Identifiable {
        let id: String
        let lift: String
        let glyph: EquipmentGlyph.Kind
        /// "65 × 8 · was 60 × 8", "27 reps · was 25".
        let line: String
        /// "5 lb", "2 reps", "5 lb less help": drawn after ▲.
        let gain: String
        let spoken: String
    }

    /// "Workout 59": this workout's place in the log, counting itself.
    let number: Int
    /// Lifts that went up, in workout order. Level, down, first-time and
    /// skipped lifts aren't here, and nor is the record lift (the record
    /// card already says it).
    let ups: [Up]
    /// Lifts with no set ticked: one line, never a row each.
    let skipped: Int
    /// How much more was lifted than on the last workout of the same name,
    /// in pounds; nil unless it went up.
    let totalUp: Int?
    /// The first workout in the log: no comparisons, the starting numbers.
    let firstEver: Bool
    /// A record that stands at save time: the only gold on the receipt.
    let gold: Bool

    static func make(report: CompletionReport, volume: Int, lastVolume: Int?, number: Int) -> DoneReceipt {
        let first = number <= 1
        let recordLift = report.plate?.lift
        let ups: [Up] = first ? [] : report.rows.compactMap { row in
            guard !row.skipped, row.lift != recordLift else { return nil }
            guard let t = row.trend else { return up(row) }
            return t.kind == .up ? up(row, trend: t) : nil
        }
        let rise = lastVolume.map { volume - $0 } ?? 0
        return DoneReceipt(number: max(1, number), ups: ups,
                           skipped: report.rows.filter(\.skipped).count,
                           totalUp: !first && rise > 0 ? rise : nil,
                           firstEver: first,
                           gold: !first && report.plate != nil)
    }

    /// "Workout N": every workout in the log that began before this one,
    /// plus this one. Counted from the start, so it's right whether or not
    /// the log already holds this workout.
    static func number(logs: [WorkoutLog], began: Date) -> Int {
        logs.filter { $0.date < began.addingTimeInterval(-1) }.count + 1
    }

    /// "▲ 5 lb" on the right; "65 × 8 · was 60 × 8" under the name.
    private static func up(_ row: CompletionReport.LiftRow, trend t: CompletionReport.Trend) -> Up {
        let gain = t.short.hasPrefix("+") ? String(t.short.dropFirst()) : t.short
        let today: String
        if FullBodyRules.timedLifts.contains(row.lift) {
            today = row.scheme
        } else if row.top.isEmpty || row.top == "BW" {
            // Body weight: the reps are the number, "10 reps".
            let reps = DoneView.repsTail(row.scheme).replacingOccurrences(of: " × ", with: "")
            today = reps.isEmpty ? row.scheme : "\(reps) reps"
        } else {
            let reps = DoneView.repsTail(row.scheme)
            today = row.top + (reps.isEmpty ? "" : reps)
        }
        let line = [today, t.was.map { "was \($0)" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return Up(id: row.id, lift: row.lift, glyph: row.glyph, line: line, gain: gain,
                  spoken: "\(HomeLiftName.shown(row.lift)), \(t.spoken)")
    }

    /// A finished workout's row carries no trend: the saved visit has to
    /// earn the comparison. The coach's facts are that check, against the
    /// last verified visit of the same plan. A new weight shows both top
    /// sets, "65 × 8 · was 60 × 8"; the same weights show the reps, "28
    /// reps · was 27".
    private static func up(_ row: CompletionReport.LiftRow) -> Up? {
        guard let change = DoneView.change(row), change.kind == .up, let facts = row.coach, let before = facts.last,
              let now = facts.today.top, let was = before.top else { return nil }
        let gain = change.text.hasPrefix("+") ? String(change.text.dropFirst()) : change.text
        let plus = row.top.hasPrefix("+") ? "+" : ""
        let line = before.loads == facts.today.loads
            ? "\(facts.today.total) \(FullBodyRules.timedLifts.contains(row.lift) ? "sec" : "reps") · was \(before.total)"
            : "\(plus)\(Units.number(now.load)) × \(now.reps) · was \(plus)\(Units.number(was.load)) × \(was.reps)"
        return Up(id: row.id, lift: row.lift, glyph: row.glyph, line: line, gain: gain,
                  spoken: "\(HomeLiftName.shown(row.lift)), \(change.spoken)")
    }

    /// "▲ 240 lb on last Pull Day".
    static func totalLine(_ pounds: Int, name: String) -> String {
        "\(Units.total(pounds)) \(Units.current.symbol) on last \(name.isEmpty ? "workout" : name)"
    }

    /// Show a count under Review sets only when work was skipped.
    var reviewDetail: String? { skipped > 0 ? Self.skippedLine(skipped) : nil }

    /// "5 lifts skipped", "1 lift skipped".
    static func skippedLine(_ n: Int) -> String {
        "\(n) \(n == 1 ? "lift" : "lifts") skipped"
    }

    /// "16 weeks in a row"; "Week one" the first time; "This week" after a
    /// break, when a run of one week would read as a boast.
    static func streakLine(streak: Int, firstEver: Bool) -> String {
        if firstEver { return "Week one" }
        return streak >= 2 ? "\(streak) weeks in a row" : "This week"
    }
}
