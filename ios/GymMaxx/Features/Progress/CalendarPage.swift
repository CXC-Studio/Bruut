import SwiftUI

/// The calendar (design/bruut-ahead/DESIGN.md, "Calendar"; option A, the
/// grid): on the day's wash, back top left, the workouts in the window as
/// the tab's hero, the tab's five weeks grown into a numbered grid with
/// next week under them, the window's stats, the picked day as Train's day
/// card, then each month's trained days as rows. Swipe the grid sideways
/// for earlier weeks; a square or a row picks its day. Pushed from the
/// tab's Calendar and month tiles, Profile's heatmap and the widget.
struct WorkoutCalendarView: View {
    /// A day to open on, from the heatmap's picked day.
    var focus: Date? = nil

    @Environment(WorkoutSession.self) private var session
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("firstWorkoutDone") private var firstDone = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Weeks back from this one that the grid ends.
    @State private var shift = 0
    @State private var picked: Date?
    @State private var opened: CalendarWorkout?
    @State private var placed = false

    private static let top = "calendarTop"

    var body: some View {
        let now = HomeDemo.now
        let cal = TrainingLog.calendar
        let logs = TrainingLog.logs.filter { $0.date <= now }
        let sets = PlateWall.currentSets(now: now)
        let plates = PlateWall.current(now: now).filter { $0.date <= now }
        let byDay = WorkoutHeatmap.workoutsByDay(logs: logs, sets: sets, calendar: cal)
        let train = TrainBoardState.make(now: now, session: session, program: program, firstDone: firstDone,
                                         restRecommended: DayKind.isRest)
        let plan = train.plan ?? []
        let planned = Set(plan.indices.filter { plan[$0] != "-" })
        let first = logs.map(\.date).min()
        let window = ProgressTileRules.window(trained: logs.map(\.date), records: plates.map(\.date), planned: planned,
                                              first: first, today: now, weeksBack: 5, weeksAhead: 1, shift: shift, calendar: cal)
        let day = picked ?? Self.defaultDay(window: window, now: now, cal: cal)
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ProgressPageHeader(title: "Calendar")
                    hero(window: window, train: train, now: now, logs: logs, cal: cal)
                        .id(Self.top)
                        .padding(.top, 6)
                    grid(window, picked: day, now: now, cal: cal, maxShift: maxShift(first: first, now: now, cal: cal))
                        .padding(.top, 24)
                    ProgressStats(stats: stats(window: window, byDay: byDay, cal: cal))
                        .padding(.top, 20)
                    dayCard(day, byDay: byDay, now: now, cal: cal, planned: planned)
                        .padding(.top, 18)
                    monthTiles(window: window, byDay: byDay, logs: logs, plates: plates, now: now, cal: cal, scroller: scroller)
                        .padding(.top, ProgressLook.gap)
                }
                .sprintScreen()
                .padding(.top, Space.g1)
                .padding(.bottom, Space.g8 * 3)
            }
            .scrollIndicators(.hidden)
            // The walk's second calendar stop: scrolled down to the months.
            .defaultScrollAnchor(Motion.uiTesting && UserDefaults.standard.string(forKey: "screen") == "calendarScrolled" ? .bottom : .top)
            .task {
                guard !placed else { return }
                placed = true
                if let focus { picked = cal.startOfDay(for: focus) }
            }
        }
        .progressPage()
        .accessibilityIdentifier("calendarView")
        .sheet(item: $opened) { w in
            NavigationStack { WorkoutDetailView(workout: w) }
        }
    }

    /// The newest trained day in the window, or today.
    private static func defaultDay(window: CalendarWindow, now: Date, cal: Calendar) -> Date {
        window.weeks.flatMap { $0 }.last(where: \.counts)?.date ?? cal.startOfDay(for: now)
    }

    /// How far back the grid can go: to the week of the first workout.
    private func maxShift(first: Date?, now: Date, cal: Calendar) -> Int {
        guard let first, let a = cal.dateInterval(of: .weekOfYear, for: first)?.start,
              let b = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return 0 }
        let weeks = (cal.dateComponents([.day], from: a, to: b).day ?? 0) / 7
        return max(0, weeks - 4)
    }

    // MARK: Hero

    private func hero(window: CalendarWindow, train: TrainBoardState, now: Date, logs: [WorkoutLog], cal: Calendar) -> some View {
        let summary = TrainingLog.summary(now: now)
        let week = summary.current
        let done = week?.sessions ?? 0
        let target = week?.target ?? TrainingLog.target
        let lastHit = summary.weeks.last(where: { $0.state != .current }).map { $0.state == .hit || $0.state == .frozen } ?? false
        let second: ProgressWords
        if shift > 0 {
            second = ProgressWords([.plain("Swipe back to this week")])
        } else if done >= target {
            second = ProgressWords([.plain("This week is on target")])
        } else if train.today == .toDo {
            second = ProgressWords([.plain("\(train.todayName(session: session)) today makes it \(window.count + 1)")])
        } else {
            second = ProgressWords([.plain("\(target - done) more by Sunday")])
        }
        return HStack(alignment: .top, spacing: Space.g2) {
            if window.count > 0 {
                ProgressHero(number: "\(window.count)", noun: window.spanWeeks == 1 ? "this week" : "in \(window.spanWeeks) weeks",
                             state: lastHit && shift == 0 ? "on target" : "", tick: lastHit && shift == 0)
                    .fixedSize(horizontal: true, vertical: false)
            } else {
                ProgressHero(number: "\(TrainingLog.target)", noun: "a week", state: "your target")
                    .fixedSize(horizontal: true, vertical: false)
            }
            Spacer(minLength: 4)
            ProgressSideLines(first: ProgressWords([.bold("\(min(done, target)) of \(target)"), .plain(" this week")]),
                              second: logs.isEmpty ? ProgressWords([.plain("Your first workout lands here")]) : second)
                .padding(.top, 8)
                .layoutPriority(-1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("calendarHero")
    }

    // MARK: The grid

    private func grid(_ window: CalendarWindow, picked: Date, now: Date, cal: Calendar, maxShift: Int) -> some View {
        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { (i: Int) in
                    Text(letters[i])
                        .font(ProgressLook.footCaps)
                        .tracking(0.6)
                        .foregroundStyle(Color.white.opacity(0.62))
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            VStack(spacing: 6) {
                ForEach(Array(window.weeks.enumerated()), id: \.offset) { w, week in
                    HStack(spacing: 6) {
                        ForEach(Array(week.enumerated()), id: \.element.id) { d, c in
                            cell(c, first: w == 0 && d == 0, picked: c.date == picked, cal: cal)
                        }
                    }
                }
            }
        }
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { v in
                    guard abs(v.translation.width) > abs(v.translation.height) else { return }
                    let next = v.translation.width > 0 ? min(maxShift, shift + 5) : max(0, shift - 5)
                    guard next != shift else { return }
                    Feel.selection()
                    withAnimation(reduceMotion ? nil : Motion.glide) {
                        shift = next
                        self.picked = nil
                    }
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendarGrid")
    }

    private func cell(_ c: CalendarCell, first: Bool, picked: Bool, cal: Calendar) -> some View {
        let day = cal.component(.day, from: c.date)
        let tag: String? = (first || day == 1) ? ProgressTileRules.monthCaps(c.date, calendar: cal) : nil
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let fill: Color
        let ink: Color
        switch c.kind {
        case .trained: fill = Sprint.green; ink = BoardPalette.greenInk
        case .record: fill = Sprint.gold; ink = ProgressLook.goldInk
        case .rest: fill = Color.black.opacity(0.24); ink = Color.white.opacity(0.5)
        case .planned: fill = Color.black.opacity(0.24); ink = Color.white
        case .future: fill = Color.black.opacity(0.12); ink = Color.white.opacity(0.4)
        }
        let canPick = c.kind != .future
        return Button {
            guard canPick else { return }
            Feel.selection()
            self.picked = c.date
        } label: {
            ZStack {
                shape.fill(c.isToday && !c.counts ? Color.clear : fill)
                VStack(spacing: 2) {
                    if let tag {
                        Text(tag).font(ProgressLook.calTag).tracking(0.7).opacity(0.85)
                    }
                    Text("\(day)").font(ProgressLook.calNumber(bold: c.counts))
                }
                .foregroundStyle(c.isToday && !c.counts ? Color.white : ink)
                if c.kind == .planned || (c.isToday && !c.counts) {
                    Circle().fill(Color.white).frame(width: 4, height: 4)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 4)
                }
                if c.isToday { shape.strokeBorder(Color.white, lineWidth: 1.5) }
            }
            .frame(height: 32)
            .frame(maxWidth: .infinity)
            .background {
                if picked {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Color.black.opacity(0.55))
                        .padding(-2.5)
                }
            }
            .overlay {
                if picked {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white, lineWidth: 2)
                        .padding(-4.5)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(canPick)
        .accessibilityLabel(spoken(c))
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    private func spoken(_ c: CalendarCell) -> String {
        let d = c.date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        switch c.kind {
        case .trained: return "\(d), trained"
        case .record: return "\(d), record day"
        case .rest: return "\(d)\(c.isToday ? ", today" : ""), rest"
        case .planned: return "\(d)\(c.isToday ? ", today" : ""), planned"
        case .future: return "\(d)"
        }
    }

    // MARK: Stats

    /// "325k lb · 8 records · 52 min a workout" for the weeks drawn.
    private func stats(window: CalendarWindow, byDay: [Date: [CalendarWorkout]], cal: Calendar) -> [ProgressStat] {
        let days = window.weeks.prefix(5).flatMap { $0 }.filter(\.counts)
        let workouts = days.flatMap { byDay[$0.date] ?? [] }
        let volume = workouts.reduce(0) { $0 + max(0, $1.volume) }
        let records = days.filter { $0.kind == .record }.count
        let timed = workouts.compactMap(\.duration)
        var out: [ProgressStat] = []
        if volume > 0 { out.append(ProgressStat(value: ProgressTileRules.shortPounds(Units.whole(volume)), word: Units.current.symbol)) }
        if records > 0 { out.append(ProgressStat(value: "\(records)", word: records == 1 ? "record day" : "record days", gold: true)) }
        if !timed.isEmpty {
            let mins = Int((timed.reduce(0, +) / Double(timed.count) / 60).rounded())
            out.append(ProgressStat(value: "\(mins)", word: "min a workout"))
        }
        return out
    }

    // MARK: The picked day

    @ViewBuilder
    private func dayCard(_ day: Date, byDay: [Date: [CalendarWorkout]], now: Date, cal: Calendar, planned: Set<Int>) -> some View {
        if let workouts = byDay[day], !workouts.isEmpty {
            let model = TrainCardModel.trained(on: day, id: 0, now: now, calendar: cal)
            let rows = min(model.done.count, 5)
            VStack(alignment: .leading, spacing: 10) {
                TrainDayCard(model: model, height: model.rowsTop + CGFloat(rows) * TrainLook.doneRowHeight + 44, current: true) {
                    opened = workouts.last
                }
                .accessibilityIdentifier("calendarDayCard")
                // The notes written that day, on the workout and its sets.
                let notes = Self.notes(on: day, cal: cal)
                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                            NoteLine(text: note, lines: 3)
                        }
                    }
                    .padding(.horizontal, 6)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("calendarDayNotes")
                }
            }
        } else {
            let weekday = (cal.component(.weekday, from: day) - cal.firstWeekday + 7) % 7
            let isToday = cal.isDate(day, inSameDayAs: now)
            let word = planned.contains(weekday) && day >= cal.startOfDay(for: now)
                ? (isToday ? "Today's workout is still to do" : "Planned") : (isToday ? "Nothing logged yet today" : "Rest day")
            VStack(alignment: .leading, spacing: 8) {
                TrainCaps(text: day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                Text(word)
                    .font(ProgressLook.tileTitle(24))
                    .tracking(-0.04 * 24)
                    .foregroundStyle(Color.white)
            }
            .padding(18)
            .aheadTile()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("calendarDayCard")
        }
    }

    /// The day's workout notes, then its set notes ("Bench Press · set 2: …").
    static func notes(on day: Date, cal: Calendar) -> [String] {
        let visits = TrainingLog.logs.filter { cal.isDate($0.date, inSameDayAs: day) }
        let dates = Set(visits.map(\.date))
        let rows = LiftHistory.all.filter { dates.contains($0.date) && $0.note != nil }
        let drops = LiftHistory.allDrops.filter { dates.contains($0.date) && $0.note != nil && $0.dropOf != nil }
        let ordered = (rows + drops).sorted { a, b in
            let left = (a.date, a.lift, a.dropOf ?? a.position, a.dropOf == nil ? -1 : a.position)
            let right = (b.date, b.lift, b.dropOf ?? b.position, b.dropOf == nil ? -1 : b.position)
            return left < right
        }
        return visits.compactMap(\.note) + ordered.compactMap { row -> String? in
            guard let note = row.note else { return nil }
            let set = (row.dropOf ?? row.position) + 1
            let child = row.dropOf == nil ? "" : " · drop \(DropSets.label(row.position))"
            return "\(row.lift) · set \(set)\(child): \(note)"
        }
    }

    // MARK: Months

    /// A tile per month in the window, newest first: its totals and its
    /// trained days as rows.
    private func monthTiles(window: CalendarWindow, byDay: [Date: [CalendarWorkout]], logs: [WorkoutLog],
                            plates: [RecordPlate], now: Date, cal: Calendar, scroller: ScrollViewProxy) -> some View {
        let days = window.weeks.prefix(5).flatMap { $0 }.filter(\.counts).map(\.date)
        let months = Dictionary(grouping: days, by: { cal.dateInterval(of: .month, for: $0)?.start ?? $0 })
        let order = months.keys.sorted(by: >)
        return VStack(spacing: ProgressLook.gap) {
            ForEach(order, id: \.self) { start in
                let range = cal.dateInterval(of: .month, for: start)
                let monthLogs = logs.filter { range?.contains($0.date) ?? false }
                let monthPlates = plates.filter { range?.contains($0.date) ?? false }.count
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        TrainCaps(text: start.formatted(.dateTime.month(.wide)))
                        Spacer(minLength: Space.g2)
                        ProgressLook.text(monthLine(monthLogs, records: monthPlates), size: 12.5, plain: ProgressLook.quiet)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.bottom, 6)
                    ForEach(Array((months[start] ?? []).sorted(by: >).enumerated()), id: \.element) { i, d in
                        Button {
                            Feel.selection()
                            picked = d
                            withAnimation(reduceMotion ? nil : Motion.glide) { scroller.scrollTo(Self.top, anchor: .top) }
                        } label: {
                            dayRow(d, workouts: byDay[d] ?? [], cal: cal)
                        }
                        .buttonStyle(.plain)
                        .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 6)
                .aheadTile()
            }
        }
        .id("months")
    }

    private func monthLine(_ logs: [WorkoutLog], records: Int) -> ProgressWords {
        var runs: [ProgressWords.Run] = [.bold("\(logs.count)"), .plain(logs.count == 1 ? " workout" : " workouts")]
        let volume = logs.reduce(0) { $0 + max(0, $1.volume) }
        if volume > 0 { runs += [.plain(" · "), .bold(ProgressTileRules.shortPounds(Units.whole(volume))), .plain(" \(Units.current.symbol)")] }
        if records > 0 { runs += [.plain(" · "), .gold("\(records)"), .plain(records == 1 ? " record" : " records")] }
        return ProgressWords(runs)
    }

    /// The date stacked, the workout's name over its minutes and pounds,
    /// "Trained" green or the record gold.
    private func dayRow(_ d: Date, workouts: [CalendarWorkout], cal: Calendar) -> some View {
        let w = workouts.last
        let records = workouts.flatMap(\.recordLifts)
        let minutes = workouts.compactMap(\.duration).reduce(0, +)
        let volume = workouts.reduce(0) { $0 + $1.volume }
        var sub: [String] = []
        if minutes > 0 { sub.append("\(Int((minutes / 60).rounded())) min") }
        if volume > 0 { sub.append("\(Units.total(volume)) \(Units.current.symbol)") }
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                TrainCaps(text: d.formatted(.dateTime.weekday(.abbreviated)))
                Text("\(cal.component(.day, from: d))")
                    .font(ProgressLook.rowDay)
                    .tracking(-0.04 * 18)
                    .foregroundStyle(Color.white)
            }
            .frame(width: 36, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Text(TrainBoardState.shortName(w?.title ?? "Workout"))
                    .font(ProgressLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                if !sub.isEmpty {
                    Text(sub.joined(separator: " · ")).font(ProgressLook.rowSub).foregroundStyle(ProgressLook.quiet).lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            if records.count == 1, let r = records.first, let top = r.sets.filter(\.record).max(by: { $0.weight < $1.weight }) {
                HStack(spacing: 6) {
                    PlateMark(size: 14)
                    Text("\(r.name) \(Units.number(top.weight)) × \(top.reps)").font(ProgressLook.rowRight).foregroundStyle(Sprint.gold)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            } else if records.count > 1 {
                HStack(spacing: 6) {
                    PlateMark(size: 14)
                    Text("\(records.count) records").font(ProgressLook.rowRight).foregroundStyle(Sprint.gold)
                }
            } else {
                Text("Trained").font(ProgressLook.rowRight).foregroundStyle(Sprint.green)
            }
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
