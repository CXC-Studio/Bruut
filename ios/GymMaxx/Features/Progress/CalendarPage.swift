import SwiftUI

/// History (mockups/app-v1 src/c-pages2.js P_HISTORY): a month at a time.
/// Trained days are solid green with the workout's figure, a record day
/// wears the gold medal; arrows or a swipe change the month; the picked
/// day sits under the grid and opens its workout record; the month's
/// workouts follow as a list.
struct WorkoutCalendarView: View {
    var focus: Date? = nil
    @State private var month: Date?
    @State private var picked: Date?
    @State private var revision = 0
    /// Which way the last month change went: the new month comes in from there.
    @State private var forward = true
    @State private var m = BruutMetrics.phone
    /// The picked day's ring, one view that moves from day to day.
    @Namespace private var ring
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        let _ = revision
        let _ = session.historyRevision
        let board = Dashboard(now: HomeDemo.now)
        let log = board.log
        // The app's one streak: weeks on target, as Progress counts it.
        let streak = TrainingLog.summary(now: HomeDemo.now).streak
        let start = log.month(month ?? min(focus ?? log.today, log.today))
        let prior = log.add(.month, -1, to: start)
        let workouts = board.weeks.flatMap(\.workouts)
        let byDay = Dictionary(grouping: workouts, by: { log.calendar.startOfDay(for: $0.start) })
        let current = workouts.filter { log.month($0.start) == start }.sorted { $0.start > $1.start }
        let previous = workouts.filter { log.month($0.start) == prior }
        let day = picked ?? (month == nil ? focus.map { log.calendar.startOfDay(for: $0) } : nil)
            ?? current.first.map { log.calendar.startOfDay(for: $0.start) } ?? min(start, log.today)
        let records = board.plates.filter { log.month($0.date) == start }
        let since = log.visits.first.map { " since " + $0.formatted(.dateTime.month(.abbreviated).day()) } ?? ""
        PrgPage(title: "History", identifier: "calendarView", action: {
            if start != log.month(log.today) {
                PrgTextAction(title: "Today", identifier: "calendarToday") {
                    show(log.today, picking: log.today, forward: true)
                }
            }
        }, content: {
            PrgPageTitle(title: "History", facts: workouts.isEmpty ? ""
                            : countLabel(workouts.count, "workout") + since + (streak > 0 ? " · \(streak)-week streak" : ""), m: m)
            hero(log, start: start, day: day, current: current, previous: previous, byDay: byDay, records: records,
                 gold: board.gold, empty: workouts.isEmpty)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 10 : 14)
            let notes = Self.notes(on: day, cal: log.calendar)
            if !notes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(notes.enumerated()), id: \.offset) { _, note in NoteLine(text: note, lines: 3) }
                }
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("calendarDayNotes")
            }
            if workouts.isEmpty {
                tips
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
            } else {
                list(current, start: start, records: records)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
            }
        })
        .prgMetrics($m)
        .onAppear { revision += 1 }
    }

    // MARK: The month

    private func hero(_ log: TrainingCalendar, start: Date, day: Date, current: [CalendarWorkout], previous: [CalendarWorkout],
                      byDay: [Date: [CalendarWorkout]], records: [RecordPlate], gold: Set<Date>, empty: Bool) -> some View {
        let recordDays = Set(records.map { log.calendar.startOfDay(for: $0.date) })
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 2) {
                BruutEyebrow(text: start.formatted(.dateTime.month(.wide).year()))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if !empty { arrows(log, start: start) }
            }
            .frame(height: 16)
            PrgNumberRow(value: "\(current.count)", unit: current.count == 1 ? "workout" : "workouts", size: m.tileNumber) {
                if !records.isEmpty {
                    Text(countLabel(records.count, "record"))
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.gold)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            PrgCaption(facts(current.count, previous.count, prior: log.add(.month, -1, to: start),
                             closed: start < log.month(log.today), empty: empty))
            // The old month fades under the new one, in the same place.
            ZStack(alignment: .top) {
                grid(log, start: start, day: day, byDay: byDay, recordDays: recordDays)
                    .id(start)
                    .transition(monthTurn)
            }
            .padding(.top, m.small ? 10 : 12)
            dayFoot(log, day: day, workouts: byDay[day] ?? [], recordDays: recordDays, empty: empty)
                .padding(.top, m.small ? 6 : 10)
        }
        .padding(.top, m.pad - 2)
        .padding(.horizontal, m.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
    }

    private func facts(_ n: Int, _ priorCount: Int, prior: Date, closed: Bool, empty: Bool) -> String {
        if empty { return "Your first workout turns its day green" }
        if n == 0 { return "No workouts this month" }
        guard priorCount > 0, closed else { return "Tap a day for its workout" }
        if n == priorCount { return "Same as " + prior.formatted(.dateTime.month(.wide)) }
        return "\(abs(n - priorCount)) \(n < priorCount ? "fewer" : "more") than " + prior.formatted(.dateTime.month(.wide))
    }

    private func move(_ log: TrainingCalendar, start: Date, step: Int) {
        let target = log.add(.month, step, to: start)
        guard target >= log.month(log.visits.first ?? log.today), target <= log.month(log.today) else { return }
        show(target, picking: nil, forward: step > 0)
        Feel.selection()
    }

    private func show(_ target: Date, picking day: Date?, forward: Bool) {
        self.forward = forward
        withAnimation(BruutSpring.pick(BruutSpring.page, reduceMotion: reduceMotion)) {
            month = target
            picked = day
        }
    }

    /// A short slide in from the side it came from, over a fade; only the
    /// fade under Reduce Motion.
    private var monthTurn: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(insertion: AnyTransition.offset(x: forward ? 24 : -24, y: 0).combined(with: .opacity), removal: .opacity)
    }

    private func arrows(_ log: TrainingCalendar, start: Date) -> some View {
        HStack(spacing: 0) {
            ForEach([-1, 1], id: \.self) { step in
                let disabled = step < 0 ? start <= log.month(log.visits.first ?? log.today) : start >= log.month(log.today)
                Button { move(log, start: start, step: step) } label: {
                    BruutGlyphView(glyph: .chevron, size: 11, color: disabled ? BruutColor.grey3 : BruutColor.text)
                        .scaleEffect(x: step < 0 ? -1 : 1, y: 1)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(BruutPressStyle())
                .disabled(disabled)
                .accessibilityLabel(step < 0 ? "Previous month" : "Next month")
            }
        }
        .padding(.trailing, -14)
    }

    /// The month in rows of weeks, Monday first, so the card always holds
    /// every week.
    private func grid(_ log: TrainingCalendar, start: Date, day: Date, byDay: [Date: [CalendarWorkout]],
                      recordDays: Set<Date>) -> some View {
        let dates = log.grid(start)
        let weeks = (dates.count + 6) / 7
        return VStack(spacing: m.small ? 4 : 6) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(HomeGlance.letters[i])
                        .font(BruutFont.text(11, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            ForEach(0..<weeks, id: \.self) { week in
                let days = Array(dates[(week * 7)..<min(dates.count, week * 7 + 7)])
                let ahead = Self.isAhead(days, today: log.today)
                HStack(spacing: 0) {
                    ForEach(days, id: \.self) { date in
                        cell(log, date: date, start: start, day: day, workouts: byDay[date] ?? [],
                             record: recordDays.contains(date), ahead: ahead)
                    }
                }
            }
        }
        .contentShape(.rect)
        .simultaneousGesture(DragGesture(minimumDistance: 32).onEnded { gesture in
            if abs(gesture.translation.width) > abs(gesture.translation.height) {
                move(log, start: start, step: gesture.translation.width > 0 ? -1 : 1)
            }
        })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendarGrid")
    }

    /// A week still to come: no squares to draw and nothing to tap, so its
    /// row is only the numbers.
    nonisolated static func isAhead(_ days: [Date], today: Date) -> Bool {
        !days.isEmpty && days.allSatisfy { $0 > today }
    }

    private func cell(_ log: TrainingCalendar, date: Date, start: Date, day: Date, workouts: [CalendarWorkout],
                      record: Bool, ahead: Bool) -> some View {
        let here = log.month(date) == start
        let trained = !workouts.isEmpty
        let today = date == log.today
        let future = date > log.today
        let on = here && date == day
        let size: CGFloat = m.small ? 28 : 38
        let shape = RoundedRectangle(cornerRadius: (size * 0.3).rounded(), style: .continuous)
        let number = log.calendar.component(.day, from: date)
        return Button {
            withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
                picked = date
                month = start
            }
            Feel.selection()
        } label: {
            VStack(spacing: m.small ? 2 : 6) {
                if !ahead { ZStack {
                    if trained {
                        shape.fill(BruutColor.green)
                        BruutLiftIcon(key: BruutIcons.key(workout: workouts[0].title), size: m.small ? 15 : 19,
                                      color: BruutColor.onGreen, centred: true)
                    } else if !future {
                        shape.strokeBorder(BruutColor.hair, lineWidth: 1)
                    }
                    if on {
                        shape.stroke(BruutColor.text, lineWidth: 2)
                            .padding(-3)
                            .matchedGeometryEffect(id: ringID(date, month: start), in: ring)
                    }
                }
                .frame(width: size, height: size)
                .overlay(alignment: .topTrailing) {
                    if record {
                        BruutMedal(size: m.small ? 11 : 13, ring: BruutColor.surface)
                            .offset(x: 5, y: -5)
                    }
                } }
                Text("\(number)")
                    .font(BruutFont.text(13, on || today ? .bold : .medium, type))
                    .foregroundStyle(today ? BruutColor.redText : (on ? BruutColor.text : BruutColor.grey2))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            // A day to come is only its number; another month's fall back.
            .opacity(here ? (future ? 0.55 : 1) : 0.28)
            .frame(maxWidth: .infinity, minHeight: ahead ? 28 : 44)
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .disabled(!here || future)
        .accessibilityLabel(ProgressInk.day(date) + (trained ? ", \(workouts[0].title)" : "") + (record ? ", record" : "")
                            + (today ? ", today" : ""))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// One ring a month, so it travels between days but never between two
    /// months' grids; a ring a day under Reduce Motion, so it only fades.
    private func ringID(_ date: Date, month: Date) -> Date { reduceMotion ? date : month }

    // MARK: The picked day

    @ViewBuilder
    private func dayFoot(_ log: TrainingCalendar, day: Date, workouts: [CalendarWorkout], recordDays: Set<Date>,
                         empty: Bool) -> some View {
        if workouts.isEmpty {
            footFrame {
                Color.clear.frame(width: 20)
                VStack(alignment: .leading, spacing: 0) {
                    Text(ProgressInk.day(day))
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                    Text(empty ? "Before your first workout" : "No workout logged")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                }
                Spacer(minLength: 0)
            }
        } else {
            VStack(spacing: 0) {
                ForEach(workouts) { w in
                    NavigationLink { WorkoutDetailView(workout: w) } label: {
                        footFrame {
                            BruutLiftIcon(key: BruutIcons.key(workout: w.title), size: 18, color: BruutColor.green, centred: true)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(w.title)
                                        .font(BruutFont.text(15, .semibold, type))
                                        .foregroundStyle(BruutColor.text)
                                        .lineLimit(1)
                                    if let rel = relative(log, day) {
                                        Text(rel)
                                            .font(BruutFont.text(11, .bold, type))
                                            .foregroundStyle(day == log.today ? BruutColor.redText : BruutColor.grey2)
                                    }
                                    if !w.records.isEmpty {
                                        HStack(spacing: 5) {
                                            BruutMedal(size: 10)
                                            Text("Record")
                                        }
                                        .font(BruutFont.text(11, .semibold, type))
                                        .foregroundStyle(BruutColor.gold)
                                        .lineLimit(1)
                                    }
                                }
                                Text(sub(w))
                                    .font(BruutFont.text(13, .medium, type))
                                    .foregroundStyle(BruutColor.grey2)
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                            .layoutPriority(1)
                            Spacer(minLength: 4)
                            HStack(spacing: 4) {
                                Text("View")
                                BruutEndChevron(color: BruutColor.grey1)
                            }
                            .font(BruutFont.text(13, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                        }
                    }
                    .buttonStyle(PrgRowButtonStyle())
                    .accessibilityIdentifier("calendarDayCard")
                }
            }
        }
    }

    /// The picked day's row: on the card itself, under a hairline.
    private func footFrame<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: m.small ? 10 : 12) {
            content()
        }
        .padding(.vertical, 6)
        .frame(minHeight: m.small ? 50 : 60)
        .overlay(alignment: .top) { BruutColor.hair.frame(height: 1).allowsHitTesting(false) }
        .contentShape(.rect)
    }

    private func relative(_ log: TrainingCalendar, _ day: Date) -> String? {
        let d = log.calendar.dateComponents([.day], from: day, to: log.today).day ?? 99
        return d == 0 ? "Today" : (d == 1 ? "Yesterday" : nil)
    }

    /// "Tue, Dec 8 · 52 min · 13.1k lb".
    private func sub(_ w: CalendarWorkout) -> String {
        [ProgressInk.day(w.start), w.durationText,
         w.volume > 0 ? "\(PrgVolume.short(w.volume)) \(Units.current.symbol)" : nil].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: The list

    private func list(_ workouts: [CalendarWorkout], start: Date, records: [RecordPlate]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PrgCardLabel(label: "Workouts", note: "\(workouts.count) in \(start.formatted(.dateTime.month(.wide)))")
            VStack(spacing: 0) {
                if workouts.isEmpty {
                    Text("Nothing logged this month")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                ForEach(workouts) { w in
                    NavigationLink { WorkoutDetailView(workout: w) } label: {
                        PrgRow(title: w.title, sub: sub(w), last: w.id == workouts.last?.id && records.isEmpty, m: m) {
                            BruutLiftIcon(key: BruutIcons.key(workout: w.title), size: 20, color: BruutColor.green, centred: true)
                                .overlay(alignment: .topTrailing) {
                                    if !w.records.isEmpty { BruutMedal(size: 9).offset(x: 4, y: -4) }
                                }
                        }
                    }
                    .buttonStyle(PrgRowButtonStyle())
                }
                if !records.isEmpty {
                    NavigationLink { PlateWallView(plates: records) } label: {
                        PrgRow(title: countLabel(records.count, "record") + " this month", last: true, m: m) {
                            BruutMedal(size: 16)
                        }
                    }
                    .buttonStyle(PrgRowButtonStyle())
                    .accessibilityIdentifier("calendarRecords")
                }
            }
            .padding(.top, 2)
        }
        .padding(.top, m.pad - 2)
        .padding(.horizontal, m.pad)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendarList")
    }

    private var tips: some View {
        let rows: [(String, String)] = [("Done days turn green", "with the workout’s figure"),
                                        ("A gold medal", "marks a record")]
        return PrgCard(m: m, bottom: m.pad - 6) {
            PrgCardLabel(label: "How this fills in")
            VStack(spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(spacing: 8) {
                        Text(rows[i].0)
                            .font(BruutFont.text(13, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                        Spacer(minLength: 4)
                        Text(rows[i].1)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                    }
                    .frame(minHeight: 32)
                    .overlay(alignment: .bottom) {
                        if i < rows.count - 1 { BruutColor.hair.frame(height: 1) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 4)
        }
    }

    /// The day's workout notes, then its set notes ("Bench Press · set 2: …").
    static func notes(on day: Date, cal: Calendar) -> [String] {
        let visits = TrainingLog.verifiedVisits(TrainingLog.logs, now: HomeDemo.now).filter { cal.isDate($0.date, inSameDayAs: day) }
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
            return "\(HomeLiftName.shown(row.lift)) · set \(set)\(child): \(note)"
        }
    }
}
