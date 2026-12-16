import SwiftUI

/// One month at a time. A selected date can have multiple visits.
struct WorkoutCalendarView: View {
    var focus: Date? = nil
    @State private var month: Date?
    @State private var picked: Date?
    @State private var revision = 0

    var body: some View {
        let _ = revision
        let board = Dashboard(now: HomeDemo.now)
        let log = board.log
        let start = log.month(month ?? min(focus ?? log.today, log.today))
        let prior = log.add(.month, -1, to: start)
        let title = start.formatted(.dateTime.month(.wide))
        let workouts = board.weeks.flatMap(\.workouts)
        let byDay = Dictionary(grouping: workouts, by: { log.calendar.startOfDay(for: $0.start) })
        let current = workouts.filter { log.month($0.start) == start }
        let previous = workouts.filter { log.month($0.start) == prior }
        let day = picked ?? (month == nil ? focus.map { log.calendar.startOfDay(for: $0) } : nil)
            ?? current.first.map { log.calendar.startOfDay(for: $0.start) } ?? min(start, log.today)
        let records = board.plates.filter { log.month($0.date) == start }
        ProgressDetailPage(title: title, eyebrow: "Calendar · \(log.calendar.component(.year, from: start))",
                           facts: facts(current.count, previous.count, prior: prior, closed: start < log.month(log.today)),
                           action: today(log, start: start), besideTitle: AnyView(arrows(log, start: start))) {
            grid(log, start: start, day: day, gold: board.gold)
            if let sessions = byDay[day] {
                ForEach(sessions) { workout in
                    NavigationLink {
                        WorkoutDetailView(workout: workout)
                    } label: {
                        visit(workout, plates: records.filter { $0.date == workout.start }, cal: log.calendar)
                    }
                    .accessibilityIdentifier("calendarDayCard")
                }
                let notes = Self.notes(on: day, cal: log.calendar)
                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in NoteLine(text: note, lines: 3) }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("calendarDayNotes")
                }
            } else if !workouts.isEmpty {
                Text("\(ProgressInk.day(day)) · No workouts logged").progressCaption().progressCard()
            }
            if workouts.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ProgressHeading(text: "As you train")
                    Text("Finish a workout to turn a day green. A gold dot marks a new heaviest main lift.").progressCaption()
                }.progressCard()
            } else {
                monthStats(log, start: start, workouts: current, previous: previous)
                if let first = log.visits.first {
                    VStack(spacing: 10) {
                        ProgressHeading(text: "Since " + ProgressInk.day(first))
                        Text("\(countLabel(workouts.count, "workout")) · \(log.streak)-week streak")
                            .font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                        ProgressHeatmap(log: log, gold: [], highlight: start)
                    }.progressCard()
                }
                if !records.isEmpty {
                    NavigationLink { PlateWallView(plates: records) } label: {
                        ProgressRecordsCard(plates: records, month: true)
                    }
                }
            }
        }
        .accessibilityIdentifier("calendarView")
        .onAppear { revision += 1 }
    }

    private func facts(_ n: Int, _ priorCount: Int, prior: Date, closed: Bool) -> String {
        if n == 0 { return "No workouts yet." }
        let count = countLabel(n, "workout")
        guard priorCount > 0, closed else { return count }
        let change = n == priorCount ? "Same as" : "\(abs(n - priorCount)) \(n < priorCount ? "fewer" : "more") than"
        return count + " · " + change + " " + prior.formatted(.dateTime.month(.wide))
    }

    private func today(_ log: TrainingCalendar, start: Date) -> AnyView? {
        guard start != log.month(log.today) else { return nil }
        return AnyView(Button {
            month = log.today
            picked = log.today
        } label: { Text("Today").progressKey() })
    }

    private func move(_ log: TrainingCalendar, start: Date, step: Int) {
        let target = log.add(.month, step, to: start)
        guard target >= log.month(log.visits.first ?? log.today), target <= log.month(log.today) else { return }
        month = target
        picked = nil
        Feel.selection()
    }

    private func arrows(_ log: TrainingCalendar, start: Date) -> some View {
        HStack(spacing: 0) {
            ForEach([-1, 1], id: \.self) { step in
                let disabled = step < 0 ? start <= log.month(log.visits.first ?? log.today) : start >= log.month(log.today)
                Button { move(log, start: start, step: step) } label: {
                    Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                        .font(.headline).frame(width: 44, height: 44).contentShape(.rect)
                }
                .disabled(disabled).opacity(disabled ? 0.3 : 1)
                .accessibilityLabel(step < 0 ? "Previous month" : "Next month")
            }
        }
    }

    /// The month as plain rows, so the card always holds every week (the
    /// lazy grid measured short in build 17 and the last week ran out of it).
    private func grid(_ log: TrainingCalendar, start: Date, day: Date, gold: Set<Date>) -> some View {
        let dates = log.grid(start)
        let weeks = (dates.count + 6) / 7
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(HomeGlance.letters[i]).font(.caption.bold()).foregroundStyle(BruutColor.grey1)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 4).accessibilityHidden(true)
                }
            }
            ForEach(0..<weeks, id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(Array(dates[(week * 7)..<min(dates.count, week * 7 + 7)]), id: \.self) { date in
                        cell(log, date: date, start: start, day: day, gold: gold)
                    }
                }
            }
        }
        .progressCard()
        .simultaneousGesture(DragGesture(minimumDistance: 32).onEnded { gesture in
            if abs(gesture.translation.width) > abs(gesture.translation.height) {
                move(log, start: start, step: gesture.translation.width > 0 ? -1 : 1)
            }
        })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendarGrid")
    }

    private func cell(_ log: TrainingCalendar, date: Date, start: Date, day: Date, gold: Set<Date>) -> some View {
        let here = log.month(date) == start
        let trained = log.days.contains(date)
        let today = date == log.today
        let record = gold.contains(date)
        let before = date < (log.visits.first.map { log.calendar.startOfDay(for: $0) } ?? log.today)
        let ink = trained && here ? BoardPalette.greenInk : today ? Color.white : BruutColor.grey1
        let shape = RoundedRectangle(cornerRadius: 11)
        return Button {
            picked = date
            month = start
            Feel.selection()
        } label: {
            ZStack {
                shape.fill(!here || before ? Color.clear : trained ? BruutColor.green : .white.opacity(date > log.today ? 0.035 : 0.08))
                Text(String(log.calendar.component(.day, from: date))).font(ProgressLook.sentence).foregroundStyle(ink).progressLine()
                if today || (here && date == day && trained) {
                    shape.strokeBorder(.white, lineWidth: 2).padding(today ? 0 : -3)
                }
            }
            .overlay(alignment: .topTrailing) {
                if here && record { Circle().fill(ProgressInk.gold).frame(width: 7, height: 7).padding(4) }
            }
            .overlay(alignment: .bottom) {
                if !here && trained { Circle().fill(BruutColor.green).frame(width: 4, height: 4).padding(4) }
            }
            .frame(height: 42)
            .padding(2)
            .frame(maxWidth: .infinity, minHeight: 46)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!here || date > log.today || before)
        .accessibilityLabel(ProgressInk.day(date) + (trained ? ", trained" : "") + (record ? ", new heaviest" : "") + (today ? ", today" : ""))
        .accessibilityAddTraits(here && date == day ? .isSelected : [])
    }

    private func visit(_ w: CalendarWorkout, plates: [RecordPlate], cal: Calendar) -> some View {
        let facts = [w.sets > 0 ? countLabel(w.sets, "set") : nil,
                     w.volume > 0 ? "\(Units.total(w.volume)) \(Units.current.symbol)" : nil,
                     w.durationText].compactMap { $0 }
        return HStack(spacing: 12) {
            if let first = w.lifts.first { ProgressFigure(lift: first) }
            VStack(alignment: .leading, spacing: 8) {
                ProgressHeading(text: ProgressInk.day(w.start) + " · " + w.start.formatted(date: .omitted, time: .shortened))
                Text(w.title).font(TileType.number(22))
                if !facts.isEmpty { Text(facts.joined(separator: " · ")).progressCaption() }
                if let lead = RecordPlate.lead(plates, calendar: cal) {
                    HStack {
                        HomeGoldPlate(size: 15)
                        Text(ProgressInk.name(lead.lift) + " " + lead.fullText + (plates.count > 1 ? " · \(plates.count - 1) more" : ""))
                            .font(ProgressLook.rise).foregroundStyle(ProgressInk.gold)
                    }
                }
            }
            TileChevron()
        }.progressCard()
    }

    private func monthStats(_ log: TrainingCalendar, start: Date, workouts: [CalendarWorkout], previous: [CalendarWorkout]) -> some View {
        let mondays = log.grid(start).filter { log.calendar.component(.weekday, from: $0) == 2 && $0 <= log.today }
        let weeks = Set(workouts.compactMap { log.calendar.dateInterval(of: .weekOfYear, for: $0.start)?.start })
        let sets = workouts.reduce(0) { $0 + $1.sets }
        let prior = previous.reduce(0) { $0 + $1.sets }
        let series = workouts.reversed().map { Double($0.sets) }
        return HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                ProgressHeading(text: "Weeks trained")
                Text("\(weeks.count) of \(mondays.count)").font(TileType.number(19))
                HStack {
                    ForEach(mondays, id: \.self) { day in
                        RoundedRectangle(cornerRadius: 4).fill(weeks.contains(day) ? BruutColor.green : .white.opacity(0.08))
                    }
                }.frame(height: 40).accessibilityHidden(true)
            }.progressCard()
            VStack(alignment: .leading, spacing: 8) {
                ProgressHeading(text: "Sets · " + start.formatted(.dateTime.month(.abbreviated)))
                Text(String(sets)).font(TileType.number(19))
                if series.count > 1 {
                    MaxSpark(values: series).frame(height: 40).accessibilityLabel("Sets per workout")
                } else if prior > 0 {
                    Text("\(prior) last month").progressCaption()
                }
            }.progressCard()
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
            return "\(row.lift) · set \(set)\(child): \(note)"
        }
    }
}
