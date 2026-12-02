import SwiftUI

/// The workout calendar, a month at a time: the month's grid (trained days
/// green, deeper for bigger days, a gold dot for a record, today ringed)
/// with the month's totals under it, then the picked day's workouts, one
/// card each, showing what was actually done. Chevrons or a sideways swipe
/// move between months. Pushed from Profile's heatmap.
struct WorkoutCalendarView: View {
    /// A day to open on, from the heatmap's picked day.
    var focus: Date? = nil

    /// Oldest first, the current month last. Built when the screen appears,
    /// not when Profile draws the link.
    @State private var months: [CalendarMonth] = []
    @State private var index = 0
    @State private var selected: Date?
    /// The busiest day's volume across every month, which the greens are
    /// graded against, so a month reads the same wherever you scroll from.
    @State private var peak = 0
    /// Which way the last month change went, for the slide.
    @State private var forward = true
    /// A day square's side, from the grid's width.
    @State private var side: CGFloat = 38
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// A workout's detail grows out of its card.
    @Namespace private var zoom

    private var month: CalendarMonth? { months.indices.contains(index) ? months[index] : nil }

    private var selectedDay: HeatmapDay? {
        guard let selected, let month else { return nil }
        return month.days.first { $0.date == selected }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                if let month {
                    monthCard(month)
                    daySection(month)
                }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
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
        months = list
        peak = list.flatMap { $0.days }.map(\.volume).max() ?? 0
        index = list.firstIndex { m in m.days.contains { $0.date == day } } ?? max(0, list.count - 1)
        selected = day
    }

    // MARK: The month

    private func monthCard(_ month: CalendarMonth) -> some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            monthHeader(month)
            grid(month)
            Hairline()
            monthStats(month)
        }
        .card()
    }

    private func monthHeader(_ month: CalendarMonth) -> some View {
        let name = month.start.formatted(.dateTime.month(.wide).year())
        return HStack(spacing: Space.g1) {
            ZStack(alignment: .leading) {
                Text(name)
                    .font(.displayS)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .id(month.start)
                    .transition(slide)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("calendarMonth")
            monthArrow(-1)
            monthArrow(1)
        }
    }

    private func monthArrow(_ step: Int) -> some View {
        let enabled = months.indices.contains(index + step)
        return Button { move(step) } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 36, height: 36)
                .background(Sprint.s2, in: .circle)
                .hitArea44()
        }
        .buttonStyle(.plain)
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

    private func grid(_ month: CalendarMonth) -> some View {
        let initials = weekdayInitials(TrainingLog.calendar)
        return VStack(spacing: Space.g1) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { c in
                    Text(c < initials.count ? initials[c] : "")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Sprint.faint)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ZStack(alignment: .top) {
                VStack(spacing: 2) {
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
            .clipped()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            side = max(28, min(40, (width / 7).rounded(.down) - 6))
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
        .accessibilityLabel("\(month.start.formatted(.dateTime.month(.wide).year())), \(spokenStats(month))")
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

    /// Workouts, sets, pounds lifted and records: a value over a label in
    /// even columns, two rows of two at the largest text sizes.
    private func monthStats(_ month: CalendarMonth) -> some View {
        let stats = month.stats()
        let columns = Array(repeating: GridItem(.flexible(), spacing: Space.g2, alignment: .leading),
                            count: typeSize.isAccessibilitySize ? 2 : stats.count)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: Space.g3) {
            ForEach(stats) { stat in
                VStack(alignment: .leading, spacing: 1) {
                    Text(stat.value)
                        .font(.numeralS)
                        .foregroundStyle(stat.isRecord ? Sprint.gold : Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                    Caps(text: stat.label)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(stat.spoken)
            }
        }
    }

    private func spokenStats(_ month: CalendarMonth) -> String {
        month.stats().map(\.spoken).joined(separator: ", ")
    }

    // MARK: The picked day

    @ViewBuilder
    private func daySection(_ month: CalendarMonth) -> some View {
        if let day = selectedDay {
            VStack(alignment: .leading, spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.longDate)
                        .font(.title3.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    if let totals = day.totalsLine {
                        Text(totals).tSub()
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Space.g1)

                if day.trained {
                    ForEach(day.workouts) { workout in
                        NavigationLink {
                            WorkoutDetailView(workout: workout)
                                .zoomDestination(workout.id, in: zoom)
                        } label: {
                            WorkoutCard(workout: workout)
                                .zoomSource(workout.id, in: zoom)
                        }
                        .pressFeel()
                        .accessibilityLabel(workout.spoken)
                        .accessibilityHint("Opens every set of this workout.")
                        .accessibilityIdentifier("workoutCard")
                    }
                } else {
                    emptyDay(day)
                }
            }
            .id(day.date)
        } else {
            EmptyState(systemImage: "calendar",
                       title: "No workouts this month",
                       message: "Swipe or use the arrows to see another month.")
                .card()
        }
    }

    private func emptyDay(_ day: HeatmapDay) -> some View {
        Group {
            if day.isFuture {
                EmptyState(systemImage: "calendar.badge.clock",
                           title: "Still to come",
                           message: "Workouts you finish on \(Day.header(day.date)) will show here.")
            } else if day.isToday {
                EmptyState(systemImage: "figure.strengthtraining.traditional",
                           title: "Nothing logged yet",
                           message: "Finish a workout today and it shows here.")
            } else {
                EmptyState(systemImage: "moon.zzz",
                           title: "Rest day",
                           message: "No workout logged on \(Day.header(day.date)).")
            }
        }
        .card()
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
