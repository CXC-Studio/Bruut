import SwiftUI

/// The workout calendar, a month at a time (design/bruut-ahead/DESIGN.md,
/// "Calendar"), on black:
/// - the month wide with ‹ › as round buttons, then its stats in one row
///   ("17 workouts · 331k lb · 4 records", records gold);
/// - the month's squares: green on a day trained, gold on a record day,
///   rest white 4.5%, a planned day black with a white dot, today ringed
///   inside, the picked day ringed outside;
/// - the picked day's state as a word ("New record" gold), then its
///   workout on a tile: the name wide, the time, a row per lift, "+ N more
///   lifts", the battle strip and the totals. Tap it for every set;
/// - the month's trained days as rows, newest first; a row picks its day.
/// Chevrons or a sideways swipe move between months. Pushed from the
/// Progress tab's Calendar door, Profile's heatmap and the heatmap widget.
struct WorkoutCalendarView: View {
    /// A day to open on, from the heatmap's picked day.
    var focus: Date? = nil

    /// Oldest first, the current month last. Built when the screen appears,
    /// not when the door draws the link.
    @State private var months: [CalendarMonth] = []
    @State private var index = 0
    @State private var selected: Date?
    /// Each named workout's last earlier session, for the battle strip.
    @State private var lastTimes: [Date: CalendarWorkout] = [:]
    /// Each workout's drop sets, by the workout's time.
    @State private var drops: [Date: [LoggedSet]] = [:]
    /// The program's training days, Monday 0, for the planned squares.
    @State private var plan: Set<Int> = []
    /// Which way the last month change went, for the slide.
    @State private var forward = true
    /// A day square's side, from the grid's width.
    @State private var side: CGFloat = 36
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A workout's detail grows out of its tile.
    @Namespace private var zoom

    /// The month's scroll id, where a day row takes you back to.
    private static let top = "calendarTop"

    private var month: CalendarMonth? { months.indices.contains(index) ? months[index] : nil }

    private var selectedDay: HeatmapDay? {
        guard let selected, let month else { return nil }
        return month.days.first { $0.date == selected }
    }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    BackHeader(title: "Calendar")
                        .padding(.bottom, Space.g4)
                    if let month {
                        monthHead(month)
                            .id(Self.top)
                            .padding(.bottom, Space.g3)
                        StatsRow(stats: monthStats(month))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(spokenStats(month))
                            .padding(.bottom, Space.g4)
                        grid(month)
                            .padding(.bottom, Space.g5)
                        daySection
                            .padding(.bottom, Space.g6)
                        dayList(month, scroller: scroller)
                    }
                }
                .sprintScreen()
                .padding(.top, Space.g1)
                .padding(.bottom, Space.g8 * 2)
            }
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .accessibilityIdentifier("calendarView")
        .onAppear(perform: load)
    }

    private func load() {
        guard months.isEmpty else { return }
        let cal = TrainingLog.calendar
        let now = Date.now
        let list = CalendarMonth.browsable(logs: TrainingLog.logs, sets: PlateWall.currentSets(now: now), calendar: cal, now: now)
        let day = CalendarMonth.initialDay(focus: focus, in: list, today: cal.startOfDay(for: now), calendar: cal)
        let days = list.flatMap { $0.days }
        months = list
        lastTimes = CalendarWorkout.lastTimes(days.flatMap { $0.workouts })
        drops = Dictionary(grouping: PlateWall.currentDrops(now: now), by: { $0.date })
        plan = PlanWeek.days()
        index = list.firstIndex { m in m.days.contains { $0.date == day } } ?? max(0, list.count - 1)
        selected = day
        // The screenshot walk opens on the month before, a record day picked.
        if Motion.uiTesting, index > 0 {
            let before = list[index - 1]
            index -= 1
            selected = before.days.last(where: \.hasRecord)?.date ?? before.defaultDay(today: cal.startOfDay(for: now))
        }
    }

    // MARK: The month

    /// "November" wide, with ‹ › as round buttons on the right.
    private func monthHead(_ month: CalendarMonth) -> some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                Text(month.start.formatted(.dateTime.month(.wide)))
                    .wide(.sheet)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .id(month.start)
                    .transition(slide)
            }
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(month.start.formatted(.dateTime.month(.wide).year()))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("calendarMonth")
            Spacer(minLength: Space.g2)
            RoundArrow(forward: false, enabled: months.indices.contains(index - 1), label: "Previous month") { move(-1) }
                .accessibilityIdentifier("calendarPrev")
            RoundArrow(forward: true, enabled: months.indices.contains(index + 1), label: "Next month") { move(1) }
                .accessibilityIdentifier("calendarNext")
        }
    }

    /// The month sliding in from the side you're heading to. Reduce Motion fades.
    private var slide: AnyTransition {
        if reduceMotion { return AnyTransition.opacity }
        return AnyTransition.push(from: forward ? .trailing : .leading)
    }

    /// "17 workouts · 331k lb · 4 records", records gold.
    private func monthStats(_ month: CalendarMonth) -> [AheadStat] {
        let n = month.workoutCount
        var out = [AheadStat(value: "\(n)", word: n == 1 ? "workout" : "workouts")]
        if month.volume > 0 {
            out.append(AheadStat(value: "\(Int((Double(month.volume) / 1000).rounded()))k", word: "lb"))
        }
        out.append(AheadStat(value: "\(month.records)", word: month.records == 1 ? "record" : "records", gold: month.records > 0))
        return out
    }

    /// Weekday letters, then the month's squares: a square about 73% of
    /// its column (32 of 44 in the mockup), rows 5 apart.
    private func grid(_ month: CalendarMonth) -> some View {
        let initials = weekdayInitials(TrainingLog.calendar)
        return VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { c in
                    Text(c < initials.count ? initials[c] : "")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Ahead.columnInk)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    ForEach(month.rows.indices, id: \.self) { r in
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { c in
                                dayCell(month.rows[r][c])
                            }
                        }
                    }
                }
                .id(month.start)
                .transition(slide)
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            side = max(28, min(42, (width / 7 * 0.73).rounded()))
        }
        // Sideways swipes change the month; the page still scrolls up and down.
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard (abs(dx) > 50), (abs(dx) > abs(dy) * 1.5) else { return }
                    move(dx < 0 ? 1 : -1)
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(month.start.formatted(.dateTime.month(.wide).year())) days")
        .accessibilityAction(named: "Previous month") { move(-1) }
        .accessibilityAction(named: "Next month") { move(1) }
    }

    @ViewBuilder
    private func dayCell(_ day: HeatmapDay?) -> some View {
        // Rows sit 5 apart as drawn, and a cell is still 44 to tap.
        let height = max(Space.minHit, side + 6)
        if let day {
            let isSelected = selected == day.date
            Button { select(day.date) } label: {
                CalendarSquare(day: day, picked: isSelected, side: side,
                               number: TrainingLog.calendar.component(.day, from: day.date),
                               planned: PlanWeek.isPlanned(day, in: plan, calendar: TrainingLog.calendar))
                    .frame(maxWidth: .infinity, minHeight: height)
                    .contentShape(.rect)
            }
            .pressFeel()
            .accessibilityLabel(day.spoken)
            .accessibilityHint(day.trained ? "Shows this day's workouts." : "")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: height)
                .accessibilityHidden(true)
        }
    }

    private func spokenStats(_ month: CalendarMonth) -> String {
        let name = month.start.formatted(.dateTime.month(.wide).year())
        var parts = month.stats().map(\.spoken)
        if month.recordDays > 0 { parts.append(countLabel(month.recordDays, "record day")) }
        return "\(name): " + parts.joined(separator: ", ")
    }

    // MARK: The picked day

    @ViewBuilder
    private var daySection: some View {
        if let day = selectedDay {
            VStack(alignment: .leading, spacing: Space.g3) {
                DayStateLine(day: day, planned: PlanWeek.isPlanned(day, in: plan, calendar: TrainingLog.calendar))
                    .id(day.date)
                ForEach(day.workouts) { workout in
                    NavigationLink {
                        WorkoutDetailView(workout: workout)
                            .zoomDestination(workout.id, in: zoom)
                    } label: {
                        CalendarWorkoutTile(workout: workout, lastTime: lastTimes[workout.start],
                                            drops: dropText(for: workout))
                            .zoomSource(workout.id, in: zoom, cornerRadius: Ahead.tileRadius)
                    }
                    .pressFeel()
                    .accessibilityLabel(workout.spoken)
                    .accessibilityHint("Opens every set of this workout.")
                    .accessibilityIdentifier("workoutCard")
                }
            }
        } else {
            Text("No workouts this month. Swipe or use the arrows to see another.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The first drop set after each lift in a workout: "↳ D1 135 × 10".
    private func dropText(for workout: CalendarWorkout) -> [String: String] {
        let mine = drops.first { abs($0.key.timeIntervalSince(workout.start)) < 1 }?.value ?? []
        var out: [String: String] = [:]
        for d in mine.sorted(by: { ($0.dropOf ?? 0, $0.position) < ($1.dropOf ?? 0, $1.position) }) {
            let key = d.lift.lowercased()
            if out[key] == nil { out[key] = "↳ D1 \(d.weight) × \(d.reps)" }
        }
        return out
    }

    // MARK: The month's days

    /// The month's trained days, newest first, as rows: the date stacked,
    /// the day's state in its colour (Trained green, a record gold) over
    /// what it held. A row picks that day and scrolls back to the month.
    @ViewBuilder
    private func dayList(_ month: CalendarMonth, scroller: ScrollViewProxy) -> some View {
        let days = CalendarDayWords.listed(month.days)
        if !days.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ProgressCaps(text: "Days trained",
                             trailing: "\(days.count) in \(month.start.formatted(.dateTime.month(.wide)))")
                    .padding(.bottom, Space.g2)
                    .accessibilityAddTraits(.isHeader)
                TileRule()
                ForEach(days) { day in
                    dayRow(day, scroller: scroller)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("calendarDays")
        }
    }

    private func dayRow(_ day: HeatmapDay, scroller: ScrollViewProxy) -> some View {
        let words = CalendarDayWords.row(day)
        let cal = TrainingLog.calendar
        return Button {
            select(day.date)
            withAnimation(reduceMotion ? nil : Motion.glide) { scroller.scrollTo(Self.top, anchor: .top) }
        } label: {
            HStack(alignment: .center, spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(day.date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Sprint.muted)
                    Text("\(cal.component(.day, from: day.date))")
                        .wide(.stat)
                        .foregroundStyle(Color.white)
                }
                .frame(width: 34, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(words.state)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Self.color(words.tone))
                    Text(words.detail)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: Space.g2)
                if day.hasRecord { PlateMark(size: 18) }
            }
            .frame(minHeight: 50)
            .padding(.vertical, 2)
            .background(selected == day.date ? Color.white.opacity(0.04) : Color.clear)
            .overlay(alignment: .bottom) { TileRule() }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows this day's workouts.")
        .accessibilityAddTraits(selected == day.date ? .isSelected : [])
    }

    private static func color(_ tone: DateStackTone) -> Color {
        switch tone {
        case .record: Sprint.gold
        case .met: Sprint.green
        case .open: Color.white
        case .caution: Sprint.amber
        case .rest: Sprint.muted
        }
    }

    // MARK: Actions

    private func select(_ date: Date) {
        guard selected != date else { return }
        Feel.selection()
        selected = date
    }

    private func move(_ step: Int) {
        let target = index + step
        guard months.indices.contains(target) else { return }
        forward = step > 0
        Feel.selection()
        let today = TrainingLog.calendar.startOfDay(for: .now)
        withAnimation(reduceMotion ? nil : Motion.glide) {
            index = target
            selected = months[target].defaultDay(today: today)
        }
    }
}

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
