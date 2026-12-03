import SwiftUI

/// The workout calendar, a month at a time, in the widget language (the
/// owner's option A, "strip + month"):
/// - the month as a board: its name as the header tag with the month
///   arrows, a centred strip of the month's counts (workouts, sets, pounds
///   lifted, records), then the month's squares at full width, about 45 pt
///   each (green by volume, gold on a record day, today ringed, the picked
///   day ringed in white);
/// - the picked day in the Ink look (`DayBand`): its state as a word in
///   its colour with an inline mark, never a fill;
/// - each of that day's workouts as a board, which opens its detail;
/// - the month's trained days as rows (`DateStack`), newest first, each of
///   which picks its day and brings the band back into view.
/// Chevrons or a sideways swipe move between months. Pushed from Profile's
/// heatmap and the heatmap widget.
struct WorkoutCalendarView: View {
    /// A day to open on, from the heatmap's picked day.
    var focus: Date? = nil

    /// Oldest first, the current month last. Built when the screen appears,
    /// not when Profile draws the link.
    @State private var months: [CalendarMonth] = []
    @State private var index = 0
    @State private var selected: Date?
    /// The busiest day's volume across every month, which the greens are
    /// graded against, so a month reads the same wherever you page from.
    @State private var peak = 0
    /// Each named workout's last earlier session, for the battle strip.
    @State private var lastTimes: [Date: CalendarWorkout] = [:]
    /// Which way the last month change went, for the slide.
    @State private var forward = true
    /// A day square's side, from the grid's width.
    @State private var side: CGFloat = 42
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A workout's detail grows out of its board.
    @Namespace private var zoom

    private static let gap: CGFloat = 4
    /// The month board's scroll id, where a day row takes you back to.
    private static let top = "calendarTop"

    private var month: CalendarMonth? { months.indices.contains(index) ? months[index] : nil }

    private var selectedDay: HeatmapDay? {
        guard let selected, let month else { return nil }
        return month.days.first { $0.date == selected }
    }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let month {
                        monthCard(month)
                            .id(Self.top)
                        daySection
                        dayList(month, scroller: scroller)
                    }
                }
                .sprintScreen()
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g8)
            }
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle("Calendar")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .minimizingTopBar()
        .onAppear(perform: load)
    }

    private func load() {
        guard months.isEmpty else { return }
        let cal = TrainingLog.calendar
        let now = Date.now
        let list = CalendarMonth.browsable(logs: TrainingLog.logs, sets: LiftHistory.all, calendar: cal, now: now)
        let day = CalendarMonth.initialDay(focus: focus, in: list, today: cal.startOfDay(for: now), calendar: cal)
        let days = list.flatMap { $0.days }
        months = list
        peak = days.map(\.volume).max() ?? 0
        lastTimes = CalendarWorkout.lastTimes(days.flatMap { $0.workouts })
        index = list.firstIndex { m in m.days.contains { $0.date == day } } ?? max(0, list.count - 1)
        selected = day
    }

    // MARK: The month board

    private func monthCard(_ month: CalendarMonth) -> some View {
        VStack(spacing: 0) {
            BoardHeader {
                ZStack(alignment: .leading) {
                    HStack(spacing: 5) {
                        Text(month.start.formatted(.dateTime.month(.wide))).boardTag()
                        Text(month.start.formatted(.dateTime.year())).boardTag().foregroundStyle(Sprint.muted)
                    }
                    .id(month.start)
                    .transition(slide)
                }
                .clipped()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(month.start.formatted(.dateTime.month(.wide).year()))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("calendarMonth")
            } trailing: {
                HStack(spacing: Space.g1) {
                    monthArrow(-1)
                    monthArrow(1)
                }
            }
            StatStrip(stats: monthStats(month))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenStats(month))
            BoardRule()
            grid(month)
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 14)
        }
        .boardCard()
    }

    private func monthArrow(_ step: Int) -> some View {
        let enabled = months.indices.contains(index + step)
        return Button { move(step) } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Color.white)
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.09), in: .circle)
                .hitArea44()
        }
        .pressFeel()
        .opacity(enabled ? 1 : 0.3)
        .disabled(!enabled)
        .accessibilityLabel(step < 0 ? "Previous month" : "Next month")
        .accessibilityIdentifier(step < 0 ? "calendarPrev" : "calendarNext")
    }

    /// The month slides in from the side you're heading to. Reduce Motion fades.
    private var slide: AnyTransition {
        if reduceMotion { return AnyTransition.opacity }
        return AnyTransition.push(from: forward ? .trailing : .leading)
    }

    /// The month's counts: workouts, sets (a dash when a month's workouts
    /// kept none), pounds lifted and records, gold when there are any.
    private func monthStats(_ month: CalendarMonth) -> [StripStat] {
        let n = month.workoutCount
        let records = month.records
        return [
            StripStat(id: "workouts", value: "\(n)", label: n == 1 ? "Workout" : "Workouts"),
            StripStat(id: "sets", value: (month.sets > 0 || n == 0) ? "\(month.sets)" : "–",
                      label: month.sets == 1 ? "Set" : "Sets"),
            StripStat(id: "volume", value: WorkoutText.compact(month.volume), label: "Lb lifted"),
            StripStat(id: "records", value: "\(records)", label: records == 1 ? "Record" : "Records",
                      tint: records > 0 ? Sprint.gold : Color.white, mark: records > 0 ? .plate : .nothing)
        ]
    }

    private func grid(_ month: CalendarMonth) -> some View {
        let initials = weekdayInitials(TrainingLog.calendar)
        return VStack(spacing: Self.gap) {
            HStack(spacing: Self.gap) {
                ForEach(0..<7, id: \.self) { c in
                    Text(c < initials.count ? initials[c] : "")
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(Sprint.muted)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ZStack(alignment: .top) {
                VStack(spacing: Self.gap) {
                    ForEach(month.rows.indices, id: \.self) { r in
                        HStack(spacing: Self.gap) {
                            ForEach(0..<7, id: \.self) { c in
                                dayCell(month.rows[r][c])
                            }
                        }
                    }
                }
                .id(month.start)
                .transition(slide)
            }
            .clipped()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            side = max(30, min(46, ((width - Self.gap * 6) / 7).rounded(.down)))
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
        if let day {
            let isSelected = selected == day.date
            Button { select(day.date) } label: {
                HeatmapCell(level: day.level, tier: day.tier(peak: peak), isToday: day.isToday,
                            isSelected: isSelected, size: side,
                            label: "\(TrainingLog.calendar.component(.day, from: day.date))")
                    .frame(maxWidth: .infinity, minHeight: Space.minHit)
                    .contentShape(.rect)
            }
            .pressFeel()
            .accessibilityLabel(day.spoken)
            .accessibilityHint(day.trained ? "Shows this day's workouts." : "")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: Space.minHit)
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
            DayBand(day: day, line: bandLine(day), tag: bandTag(day))
                .id(day.date)
            ForEach(day.workouts) { workout in
                NavigationLink {
                    WorkoutDetailView(workout: workout)
                        .zoomDestination(workout.id, in: zoom)
                } label: {
                    WorkoutCard(workout: workout, lastTime: lastTimes[workout.start])
                        .zoomSource(workout.id, in: zoom)
                }
                .pressFeel()
                .accessibilityLabel(workout.spoken)
                .accessibilityHint("Opens every set of this workout.")
                .accessibilityIdentifier("workoutCard")
            }
        } else {
            EmptyState(systemImage: "calendar",
                       title: "No workouts this month",
                       message: "Swipe or use the arrows to see another month.")
                .padding(.horizontal, Space.g4)
                .boardCard()
        }
    }

    /// The line under the band's title.
    private func bandLine(_ day: HeatmapDay) -> String {
        switch day.band {
        case .trained:
            return day.trainedLine()
        case .record:
            return day.recordLine(styles: day.styles)
        case .rest:
            let cal = TrainingLog.calendar
            let days = CalendarMonth.daysTrained(inWeekOf: day.date, months: months, calendar: cal)
            let thisWeek = cal.isDate(day.date, equalTo: .now, toGranularity: .weekOfYear)
            return HeatmapDay.restLine(weekDays: days, target: TrainingLog.target, thisWeek: thisWeek)
        case .today:
            return "Finish a workout and it lands here"
        case .future:
            return "Workouts you finish that day land here"
        }
    }

    /// The band header's right tag: the day's workouts, else its week.
    private func bandTag(_ day: HeatmapDay) -> String {
        if day.trained { return countLabel(day.workouts.count, "workout") }
        return "Week \(TrainingLog.calendar.component(.weekOfYear, from: day.date))"
    }

    // MARK: The month's days

    /// The month's trained days, newest first: the date stacked, the day's
    /// state in its colour (Trained green, a record gold), what it held,
    /// and a chevron. A row picks that day and scrolls back to its band.
    @ViewBuilder
    private func dayList(_ month: CalendarMonth, scroller: ScrollViewProxy) -> some View {
        let days = CalendarDayWords.listed(month.days)
        if !days.isEmpty {
            VStack(spacing: 0) {
                BoardHeader {
                    Text("Days trained").boardTag().accessibilityAddTraits(.isHeader)
                } trailing: {
                    Text(month.start.formatted(.dateTime.month(.abbreviated)))
                        .boardTag(14)
                        .foregroundStyle(Sprint.muted)
                }
                ForEach(Array(days.enumerated()), id: \.element.id) { i, day in
                    dayRow(day, last: i == days.count - 1, scroller: scroller)
                }
            }
            .boardCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("calendarDays")
        }
    }

    private func dayRow(_ day: HeatmapDay, last: Bool, scroller: ScrollViewProxy) -> some View {
        let words = CalendarDayWords.row(day)
        return Button {
            select(day.date)
            withAnimation(reduceMotion ? nil : Motion.glide) { scroller.scrollTo(Self.top, anchor: .top) }
        } label: {
            DateStack(date: day.date, state: words.state, tone: words.tone, detail: words.detail,
                      chevron: true, divider: !last, isToday: day.isToday, calendar: TrainingLog.calendar)
        }
        .pressFeel()
        .accessibilityHint("Shows this day's workouts.")
        .accessibilityAddTraits(selected == day.date ? .isSelected : [])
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
