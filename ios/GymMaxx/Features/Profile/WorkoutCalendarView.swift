import SwiftUI

/// Every month you've trained, newest first: the month's grid in the same
/// squares as the Profile heatmap, a line of totals, and its workouts.
/// Tapping a trained day highlights its workouts and scrolls to them.
/// Pushed from Profile's heatmap.
struct WorkoutCalendarView: View {
    /// A day to open on, highlighted, from the heatmap's picked day.
    var focus: Date? = nil

    /// Built when the screen appears, not when Profile draws the link.
    @State private var months: [CalendarMonth]?
    @State private var highlighted: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let cell: CGFloat = 34

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g6) {
                    if let months {
                        if months.isEmpty {
                            EmptyState(systemImage: "calendar",
                                       title: "No workouts yet",
                                       message: "Each workout you finish fills in its day here.")
                                .card()
                        } else {
                            ForEach(months) { month in
                                section(month, proxy: proxy)
                            }
                        }
                    }
                }
                .sprintScreen()
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g8)
            }
            .onAppear { load(proxy) }
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .navigationTitle("Calendar")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func load(_ proxy: ScrollViewProxy) {
        guard months == nil else { return }
        let cal = TrainingLog.calendar
        let list = CalendarMonth.months(logs: TrainingLog.logs, sets: LiftHistory.all, calendar: cal, now: .now)
        months = list
        guard let focus else { return }
        let day = cal.startOfDay(for: focus)
        highlighted = day
        // Its first workout, else the top of its month.
        let target: String?
        if let first = list.flatMap(\.days).first(where: { $0.date == day })?.workouts.first {
            target = Self.rowID(first)
        } else if let month = list.first(where: { $0.days.contains { $0.date == day } }) {
            target = Self.monthID(month)
        } else {
            target = nil
        }
        guard let target else { return }
        // After the months are laid out.
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            proxy.scrollTo(target, anchor: .center)
        }
    }

    // MARK: A month

    private func section(_ month: CalendarMonth, proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .firstTextBaseline) {
                Text(month.start.formatted(.dateTime.month(.wide).year()))
                    .font(.displayS)
                    .textCase(.uppercase)
                Spacer(minLength: Space.g2)
                Text(month.summary).tCap()
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .id(Self.monthID(month))

            grid(month, proxy: proxy)

            let workouts = month.workouts
            if workouts.isEmpty {
                Text("No workouts this month.").tSub()
            } else {
                let busy = busyDays(workouts)
                ListCard {
                    ForEach(Array(workouts.enumerated()), id: \.element.id) { i, w in
                        row(w, showsTime: busy.contains(TrainingLog.calendar.startOfDay(for: w.start)),
                            divider: i < workouts.count - 1)
                            .id(Self.rowID(w))
                    }
                }
            }
        }
    }

    private func grid(_ month: CalendarMonth, proxy: ScrollViewProxy) -> some View {
        let initials = weekdayInitials(TrainingLog.calendar)
        return VStack(spacing: Space.g1) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { c in
                    Text(c < initials.count ? initials[c] : "")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Sprint.faint)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ForEach(month.rows.indices, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { c in
                        dayCell(month.rows[r][c], proxy: proxy)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(month.start.formatted(.dateTime.month(.wide).year())) calendar")
    }

    @ViewBuilder
    private func dayCell(_ day: HeatmapDay?, proxy: ScrollViewProxy) -> some View {
        if let day {
            let cell = HeatmapCell(level: day.level, isToday: day.isToday,
                                   isSelected: highlighted == day.date, size: Self.cell,
                                   label: "\(TrainingLog.calendar.component(.day, from: day.date))")
            if day.trained {
                Button { select(day, proxy: proxy) } label: {
                    cell
                        .frame(width: Space.minHit, height: Space.minHit)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.spoken)
                .accessibilityHint("Shows this day's workouts.")
                .accessibilityAddTraits(highlighted == day.date ? .isSelected : [])
            } else {
                // Rest days and days to come say nothing to VoiceOver; the
                // workout list below carries every trained day.
                cell
                    .frame(height: Space.minHit)
                    .accessibilityHidden(true)
            }
        } else {
            Color.clear
                .frame(height: Space.minHit)
                .accessibilityHidden(true)
        }
    }

    private func select(_ day: HeatmapDay, proxy: ScrollViewProxy) {
        if highlighted != day.date { Feel.selection() }
        highlighted = day.date
        guard let first = day.workouts.first else { return }
        withAnimation(reduceMotion ? nil : Motion.calm) {
            proxy.scrollTo(Self.rowID(first), anchor: .center)
        }
    }

    // MARK: A workout

    private func row(_ w: CalendarWorkout, showsTime: Bool, divider: Bool) -> some View {
        let on = highlighted == TrainingLog.calendar.startOfDay(for: w.start)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                Text(w.title).tTitle().lineLimit(1)
                Spacer(minLength: Space.g2)
                if !w.records.isEmpty {
                    Tag(text: countLabel(w.records.count, "record"))
                }
            }
            Text(line(w, showsTime: showsTime)).tSub()
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if on {
                RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                    .fill(Sprint.accentSoft)
                    .padding(.horizontal, -Space.g2)
            }
        }
        .overlay(alignment: .bottom) {
            if divider { Rectangle().fill(Sprint.line).frame(height: 1) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// "Tue, Nov 24 · 6 lifts · 18 sets · 14,200 lb", with the time when
    /// the day had more than one workout.
    private func line(_ w: CalendarWorkout, showsTime: Bool) -> String {
        var date = Day.header(w.start)
        if showsTime { date += ", " + w.start.formatted(date: .omitted, time: .shortened) }
        var parts = [date]
        if !w.lifts.isEmpty { parts.append(countLabel(w.lifts.count, "lift")) }
        if w.sets > 0 { parts.append(countLabel(w.sets, "set")) }
        if let d = w.duration { parts.append("\(Int((d / 60).rounded())) min") }
        if w.volume > 0 { parts.append("\(w.volume.grouped) lb") }
        return parts.joined(separator: " · ")
    }

    /// Days with two or more workouts, whose rows show the time.
    private func busyDays(_ workouts: [CalendarWorkout]) -> Set<Date> {
        let cal = TrainingLog.calendar
        var seen: Set<Date> = []
        var busy: Set<Date> = []
        for w in workouts {
            let day = cal.startOfDay(for: w.start)
            if seen.contains(day) { busy.insert(day) } else { seen.insert(day) }
        }
        return busy
    }

    private static func rowID(_ w: CalendarWorkout) -> String {
        "workout-\(Int(w.start.timeIntervalSinceReferenceDate.rounded()))"
    }

    private static func monthID(_ m: CalendarMonth) -> String {
        "month-\(Int(m.start.timeIntervalSinceReferenceDate.rounded()))"
    }
}
