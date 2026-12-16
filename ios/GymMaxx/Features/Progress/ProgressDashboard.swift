import SwiftUI

struct Dashboard {
    struct Main: Identifiable {
        let id: String
        let name: String
        let line: [Double]
        let best: StrengthTrend.Best?
    }

    struct Week: Identifiable {
        let id: Date
        let end: Date
        let workouts: [CalendarWorkout]
        var range: String {
            let style = Date.FormatStyle().month(.abbreviated).day()
            return id.formatted(style) + " – " + end.formatted(style)
        }
        var volume: Int { workouts.reduce(0) { $0 + max(0, $1.volume) } }
        var elapsed: TimeInterval { workouts.compactMap(\.elapsed).reduce(0, +) }
        var timedCount: Int { workouts.compactMap(\.elapsed).count }
        var duration: String { timedCount > 0 ? WorkoutText.duration(elapsed) : "No time logged" }
        var timeSummary: String {
            guard timedCount > 0 else { return countLabel(workouts.count, "workout") }
            return "\(countLabel(timedCount, "timed workout")) · \(WorkoutText.duration(elapsed / Double(timedCount))) on average"
        }
        func comparison(to prior: Int) -> String {
            guard prior > 0 else { return "" }
            let pct = Int((100 * Double(volume - prior) / Double(prior)).rounded())
            return pct == 0 ? " · Same to the nearest percent" : " · \(WorkoutText.signed(pct))% on the week before"
        }
        func dailyMinutes(calendar: Calendar) -> [Int] {
            (0..<7).map { i in
                let day = calendar.date(byAdding: .day, value: i, to: id) ?? id
                let times = workouts.filter { calendar.isDate($0.start, inSameDayAs: day) }.compactMap(\.elapsed)
                return Int((times.reduce(0, +) / 60).rounded())
            }
        }
    }

    let now: Date
    let log: TrainingCalendar
    let logs: [WorkoutLog]
    let plates: [RecordPlate]
    let gold: Set<Date>
    let main: [Main]
    let liftCount: Int
    let recent: [Week]
    let weeks: [Week]

    var since: String { log.visits.first.map { " · since " + $0.formatted(.dateTime.month(.abbreviated).day()) } ?? "" }
    var title: String { logs.isEmpty ? "No workouts yet" : countLabel(logs.count, "workout") + since }
    var bodySummary: String {
        guard TrainingMode.featuresOn, let kg = BodyStore.shared.trend, kg.isFinite, kg > 0 else {
            return "Measurements and calculators"
        }
        let lb = kg / BodyUnits.kgPerLb
        let bests = main.compactMap { $0.best?.e1rm }
        let value = Units.trim(Units.value(pounds: lb)) + " " + Units.current.symbol
        guard bests.count == 4 else { return value + " trend" }
        return value + " · four lifts " + String(format: "%.2f", Double(bests.reduce(0, +)) / lb) + " × body weight"
    }

    /// Keep visits a fraction of a second apart separate. WorkoutLog and
    /// its rows share the exact start. Only verified receipts enter here.
    static func visits(_ logs: [WorkoutLog], sets: [LoggedSet], calendar: Calendar) -> [Date: [CalendarWorkout]] {
        let rows = Dictionary(grouping: sets, by: \.date)
        let sessions = logs.map { CalendarWorkout(log: $0, sets: rows[$0.date] ?? []) }
        return Dictionary(grouping: sessions, by: { calendar.startOfDay(for: $0.start) })
    }

    init(now: Date) {
        self.now = now
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        self.logs = logs
        let log = TrainingCalendar(visits: logs.map(\.date), now: now, calendar: TrainingLog.calendar)
        self.log = log
        let cal = log.calendar
        let sets = PlateWall.currentSets(now: now).filter { $0.date <= now && $0.dropOf == nil }
        let plates = PlateWall.current(now: now).filter { $0.date <= now }
        self.plates = plates
        gold = Set(plates.filter(\.newHeaviest).map { cal.startOfDay(for: $0.date) })
        liftCount = Set(sets.map { $0.lift.lowercased() }).count
        let rows = Dictionary(grouping: sets, by: { $0.lift.lowercased() })
        let lifts = [("bench", "Bench Press"), ("squat", "Back Squat"), ("row", "Barbell Row"), ("press", "Standing OHP")]
        main = lifts.map { item in
            let mine = rows[item.1.lowercased()] ?? []
            let visits = Dictionary(grouping: mine, by: \.date)
            let line = visits.keys.sorted().compactMap { date in
                StrengthTrend.best(visits[date] ?? [], through: date).map { Double($0.e1rm) }
            }
            return Main(id: item.0, name: item.1, line: line, best: StrengthTrend.best(mine, through: now))
        }
        let byDay = Self.visits(logs, sets: sets, calendar: cal)
        let grouped = Dictionary(grouping: byDay.values.flatMap { $0 }, by: {
            cal.dateInterval(of: .weekOfYear, for: $0.start)?.start ?? $0.start
        })
        func makeWeek(_ start: Date) -> Week {
            Week(id: start, end: log.add(.day, 6, to: start),
                 workouts: (grouped[start] ?? []).sorted { $0.start > $1.start })
        }
        recent = log.weekStarts(8).map(makeWeek)
        weeks = grouped.keys.sorted(by: >).map(makeWeek)
    }
}

struct TrainingWeeksPage: View {
    let board: Dashboard
    let time: Bool
    @State private var m = BruutMetrics.phone
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        // Volume is one page wherever it opens from (Home's tile, Progress's card).
        if time { timePage } else { PrgVolumePage() }
    }

    /// Time training: a card a week, newest first, its total time as the
    /// number and a row a workout.
    private var timePage: some View {
        PrgPage(title: "Time training", identifier: "timeWeeks") {
            PrgTitleBlock(label: "", title: "Time training", m: m)
                .padding(.horizontal, m.gutter)
            if !board.title.isEmpty {
                PrgNote(text: board.title)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 2)
            }
            if board.weeks.isEmpty {
                PrgCard(m: m) {
                    PrgCaption("Finish a workout to start your weekly history.")
                }
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 10 : 14)
            }
            LazyVStack(spacing: m.gap) {
                ForEach(board.weeks) { week in
                    weekCard(week)
                }
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.small ? 10 : 14)
        }
        .prgMetrics($m)
    }

    /// One week: its dates, its time and each workout as a row.
    private func weekCard(_ week: Dashboard.Week) -> some View {
        let year = String(board.log.calendar.component(.year, from: week.id))
        let rows = Array(week.workouts.enumerated())
        return PrgCard(m: m, bottom: 4) {
            PrgCardLabel(label: week.range, note: year)
            PrgNumberRow(value: week.duration, size: m.tileNumber)
            VStack(spacing: 0) {
                ForEach(rows, id: \.element.id) { i, workout in
                    weekRow(workout, last: i == rows.count - 1)
                }
            }
            .padding(.top, 4)
        }
    }

    private func weekRow(_ workout: CalendarWorkout, last: Bool) -> some View {
        let title: String = workout.title
        let icon: String = BruutIcons.key(workout: title)
        return NavigationLink {
            WorkoutDetailView(workout: workout)
        } label: {
            PrgRow(title: title, sub: ProgressInk.day(workout.start),
                   value: workout.durationText ?? "—", last: last, m: m) {
                BruutLiftIcon(key: icon, size: 20, color: BruutColor.grey1, centred: true)
            }
        }
        .buttonStyle(PrgRowButtonStyle())
    }
}

struct ProgressRecordsCard: View {
    let plates: [RecordPlate]
    var since: String = ""
    var month = false
    var body: some View {
        let cal = TrainingLog.calendar
        VStack(alignment: .leading, spacing: 10) {
            ProgressHeading(text: "Records", detail: "\(plates.count)" + since)
            HStack(spacing: 14) {
                HomeGoldPlate(size: 54)
                if let lead = RecordPlate.lead(plates, calendar: cal) {
                    let n = month ? plates.count : plates.filter { cal.isDate($0.date, inSameDayAs: lead.date) }.count
                    let tail = n > 1 ? " · \(n - 1) more " + (month ? "this month" : "that day") : ""
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ProgressInk.name(lead.lift)).font(.headline)
                        Text(lead.fullText).font(ProgressLook.rise).foregroundStyle(ProgressInk.gold)
                        Text(ProgressInk.day(lead.date) + tail).progressCaption()
                    }
                } else {
                    Text("Your first session sets a baseline. Beat it to earn a record.").progressCaption()
                }
                Spacer(minLength: 0)
                TileChevron()
            }
        }.progressCard()
    }
}
