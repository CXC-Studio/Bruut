import SwiftUI

/// The workout calendar, a month at a time, in the widget language:
/// - the month as a board: its name as the header tag with the month
///   arrows, the count of workouts as the hero number with sets, pounds and
///   record days beside it, then the month's squares (green by volume,
///   gold on a record day, today ringed, the picked day ringed in white);
/// - the picked day as a full-bleed state band: green TRAINED, gold NEW
///   RECORD, steel REST DAY, neutral NOTHING YET;
/// - each of that day's workouts as a board, which opens its detail.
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
    @Environment(\.dynamicTypeSize) private var typeSize
    /// A workout's detail grows out of its board.
    @Namespace private var zoom

    private static let gap: CGFloat = 6

    private var month: CalendarMonth? { months.indices.contains(index) ? months[index] : nil }

    private var selectedDay: HeatmapDay? {
        guard let selected, let month else { return nil }
        return month.days.first { $0.date == selected }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let month {
                    monthCard(month)
                    daySection
                }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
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
            hero(month)
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, Space.g4)
            grid(month)
                .padding(.horizontal, 14)
                .padding(.bottom, Space.g4)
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

    /// The count of workouts as the number, the month's other totals beside
    /// it as icon stats. Stacked at the largest text sizes.
    private func hero(_ month: CalendarMonth) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.g3))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: Space.g3))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(month.workoutCount)")
                    .bigNumber(84, .black, slanted: true)
                    .lineLimit(1)
                Text(month.heroCaption)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 9) {
                if month.sets > 0 {
                    BoardStat(mark: .symbol("list.bullet"), value: "\(month.sets)", label: month.sets == 1 ? "set" : "sets")
                }
                BoardStat(mark: .symbol("chart.bar.fill"), value: WorkoutText.compact(month.volume), label: "lb lifted")
                BoardStat(mark: .plate, value: "\(month.recordDays)",
                          label: month.recordDays == 1 ? "record day" : "record days", gold: month.recordDays > 0)
            }
            .padding(.bottom, 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenStats(month))
    }

    private func grid(_ month: CalendarMonth) -> some View {
        let initials = weekdayInitials(TrainingLog.calendar)
        return VStack(spacing: Self.gap) {
            HStack(spacing: Self.gap) {
                ForEach(0..<7, id: \.self) { c in
                    Text(c < initials.count ? initials[c] : "")
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(Sprint.faint)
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
