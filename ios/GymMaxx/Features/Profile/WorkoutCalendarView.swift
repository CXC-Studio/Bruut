import SwiftUI

/// The program's training days, for the planned squares: the week of the
/// program you picked (`TrainingProgram.week`, Monday first). Nothing is
/// planned without a program.
enum PlanWeek {
    /// The program's training days, 0 for Monday.
    static func days() -> Set<Int> {
        let name = UserDefaults.standard.string(forKey: TodayWorkout.programKey) ?? ""
        guard let week = TrainingProgram.named(name)?.week else { return [] }
        return Set(week.enumerated().filter { $0.element != "-" }.map(\.offset))
    }

    /// A day still to come (or today, not yet trained) that the program
    /// trains on.
    static func isPlanned(_ day: HeatmapDay, in plan: Set<Int>, calendar: Calendar) -> Bool {
        guard !plan.isEmpty, !day.trained, day.isFuture || day.isToday else { return false }
        let i = (calendar.component(.weekday, from: day.date) - calendar.firstWeekday + 7) % 7
        return plan.contains(i)
    }
}

/// How a trained day reads in the calendar's day list. Pure, for the tests.
nonisolated enum CalendarDayWords {
    nonisolated struct Row: Equatable, Sendable {
        let state: String
        let tone: DateStackTone
        let detail: String
    }

    /// The days the list shows: the trained ones, newest first.
    static func listed(_ days: [HeatmapDay]) -> [HeatmapDay] {
        days.filter(\.trained).sorted { $0.date > $1.date }
    }

    /// - a record, gold: "New record" (or "2 records"),
    ///   "Push Day · 18 sets · 21,300 lb"
    /// - trained, green: "Trained", the same detail
    /// - anything else, steel: "Rest day", "Nothing logged yet", "Still to come"
    static func row(_ day: HeatmapDay, locale: Locale = .autoupdatingCurrent) -> Row {
        var parts = [day.title]
        if day.sets > 0 { parts.append(countLabel(day.sets, "set")) }
        if day.volume > 0 { parts.append(WorkoutText.compact(day.volume, locale: locale) + " lb") }
        let detail = parts.joined(separator: " · ")
        if day.hasRecord {
            return Row(state: day.records == 1 ? "New record" : "\(day.records) records", tone: .record, detail: detail)
        }
        if day.trained {
            return Row(state: "Trained", tone: .met, detail: detail)
        }
        return Row(state: day.title, tone: .rest, detail: "")
    }
}

/// One day of the month (design/bruut-ahead/DESIGN.md, "Calendar"): the
/// number inside a square, r about a third of its side. Trained: green
/// with a dark number; a record day gold; rest white 4.5% with a grey
/// number; planned black with a white dot; today a 2 pt white ring inside;
/// picked a white ring outside, after a 2 pt black gap.
struct CalendarSquare: View {
    let day: HeatmapDay
    let picked: Bool
    let side: CGFloat
    let number: Int
    var planned = false

    var body: some View {
        let r = side * 0.34
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        ZStack {
            if day.hasRecord {
                shape.fill(Sprint.gold.opacity(0.98))
            } else if day.trained {
                shape.fill(Sprint.green.opacity(0.98))
            } else if planned {
                shape.fill(Sprint.s2)
            } else {
                shape.fill(Color.white.opacity(day.isFuture ? 0.02 : 0.045))
            }
            Text("\(number)")
                .font(.footnote.weight(day.trained ? .bold : .semibold))
                .foregroundStyle(numberColor)
                .monospacedDigit()
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            if planned {
                Circle()
                    .fill(Color.white)
                    .frame(width: 4, height: 4)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, side * 0.14)
                    .accessibilityHidden(true)
            }
            if day.isToday {
                shape.strokeBorder(Color.white, lineWidth: 2)
            }
        }
        .frame(width: side, height: side)
        .overlay {
            if picked {
                RoundedRectangle(cornerRadius: r + 4, style: .continuous)
                    .strokeBorder(Color.white, lineWidth: 2)
                    .padding(-4)
            }
        }
    }

    private var numberColor: Color {
        if day.hasRecord { return Color(red: 0.227, green: 0.149, blue: 0) }
        if day.trained { return BoardPalette.greenInk }
        if planned { return Color.white }
        return day.isFuture ? Ahead.columnInk.opacity(0.7) : Ahead.columnInk
    }
}

/// The picked day's state as a word: the gold plate and "New record"
/// gold, "Trained" green, "Planned" white or "Rest day" grey, then
/// "· Fri, Nov 13".
struct DayStateLine: View {
    let day: HeatmapDay
    var planned = false

    var body: some View {
        let date = day.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        HStack(spacing: 8) {
            switch day.band {
            case .record:
                PlateMark(size: 20)
                Text(day.bandTitle).foregroundStyle(Sprint.gold)
            case .trained:
                Text(day.bandTitle).foregroundStyle(Sprint.green)
            default:
                Text(planned ? "Planned" : day.bandTitle).foregroundStyle(planned ? Color.white : Sprint.muted)
            }
            Text("· \(date)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.7))
        }
        .font(.subheadline.weight(.bold))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dayBand")
    }
}

/// One finished workout under the picked day, as a tile
/// (design/bruut-ahead/DESIGN.md, "Calendar" 5): the name wide, "6:31 –
/// 7:22 PM · 51 min" right; a row per lift (tile, name, "4 × 8 · 180 lb ·
/// ↳ D1 135 × 10", the weight right, a gold plate and gold weight on a
/// record); "+ N more lifts"; the battle strip against the last workout of
/// the same name; the totals.
struct CalendarWorkoutTile: View {
    let workout: CalendarWorkout
    var lastTime: CalendarWorkout? = nil
    /// "↳ D1 135 × 10" by lowercased lift name.
    var drops: [String: String] = [:]
    /// Lifts listed before "+ 1 more lift".
    var maxLifts = 3

    var body: some View {
        let lifts = workout.summaries
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                Text(workout.title)
                    .wide(.name)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: Space.g2)
                Text(timeText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 6)
            if lifts.isEmpty {
                Text(workout.topSet.map { "Best set: \($0)" } ?? "Sets weren't kept for this workout.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .padding(.horizontal, 14)
                    .padding(.bottom, Space.g3)
            } else {
                ForEach(Array(lifts.prefix(maxLifts).enumerated()), id: \.element.id) { i, lift in
                    row(lift)
                        .overlay(alignment: .top) {
                            if i > 0 { TileRule().padding(.horizontal, 14) }
                        }
                }
                if lifts.count > maxLifts {
                    Text("+ \(countLabel(lifts.count - maxLifts, "more lift"))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Sprint.muted)
                        .padding(.leading, 14 + 28 + 11)
                        .padding(.top, 2)
                        .padding(.bottom, Space.g3)
                }
            }
            if let lastTime {
                battle(lastTime)
            }
            totals
        }
        .aheadTile()
        .contentShape(.rect)
    }

    /// "6:31 – 7:22 PM · 51 min", or the older logs' "Finished 6:30 PM".
    private var timeText: String {
        guard let finished = workout.finished, let elapsed = workout.elapsed, elapsed >= 60 else { return workout.timeTag }
        let span = (workout.start..<finished).formatted(.interval.hour().minute())
        return workout.durationText.map { "\(span) · \($0)" } ?? span
    }

    private func row(_ lift: LiftSummary) -> some View {
        let board = lift.board
        let top = lift.recordSet ?? lift.top
        var parts = [board.sets]
        if let top, lift.style != .bodyweight { parts.append(lift.weightText(top.weight)) }
        if lift.record { parts.append("record") }
        if let drop = drops[lift.id] { parts.append(drop) }
        let unit: String? = lift.record ? nil : (board.unit ?? (lift.style == .load ? "lb" : nil))
        return HStack(spacing: 11) {
            LiftThumb(name: lift.name, glyph: ExerciseLibrary.named(lift.name)?.glyph ?? .barbell, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(lift.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(parts.joined(separator: " · "))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: Space.g2)
            if lift.record { PlateMark(size: 18) }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(lift.record ? (top.map { "\($0.weight)" } ?? board.number) : board.number)
                    .wide(.row)
                    .foregroundStyle(lift.record ? Sprint.gold : Color.white)
                if let unit {
                    Text(unit.uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Sprint.muted)
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lift.spoken)
    }

    /// The volume against the last workout of the same name.
    private func battle(_ then: CalendarWorkout) -> some View {
        let delta = workout.volume - then.volume
        let when = then.start.formatted(.dateTime.month(.abbreviated).day())
        return HStack(spacing: Space.g2) {
            Caps(text: "Volume vs \(when)")
            Spacer(minLength: Space.g2)
            Group {
                if delta > 0 {
                    Text("▲ \(WorkoutText.number(delta)) lb").foregroundStyle(Sprint.green)
                } else if delta < 0 {
                    Text("−\(WorkoutText.number(-delta)) lb").foregroundStyle(Color.white)
                } else {
                    Text("Same").foregroundStyle(Sprint.muted)
                }
            }
            .font(.footnote.weight(.bold))
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 40)
        .overlay(alignment: .top) { TileRule() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(workout.spokenBattle(vs: then))
    }

    /// "13 sets · 15,220 lb · 1 record", records gold.
    private var totals: some View {
        var stats: [AheadStat] = []
        if workout.sets > 0 { stats.append(AheadStat(value: "\(workout.sets)", word: workout.sets == 1 ? "set" : "sets")) }
        if workout.volume > 0 { stats.append(AheadStat(value: workout.volume.grouped, word: "lb")) }
        let records = workout.recordCount
        if records > 0 { stats.append(AheadStat(value: "\(records)", word: records == 1 ? "record" : "records", gold: true)) }
        return StatsRow(stats: stats, step: .small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .overlay(alignment: .top) { TileRule() }
    }
}
