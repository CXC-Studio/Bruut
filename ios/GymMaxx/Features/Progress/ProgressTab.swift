import SwiftUI

/// Progress, a main tab: C, the Bento (design/bruut-ahead/DESIGN.md,
/// "Progress: C, the Bento tab"). The streak as the hero on the day's
/// wash, its twelve weeks, the stats line, then every door as a live tile
/// with its own headline: the estimated maxes, the calendar's last five
/// weeks, the records, the newest badge, this week's muscles, the last
/// month; below the fold Year in Iron and this month so far. Every number
/// is from this phone's log (the demo's under -uiTesting); a young log's
/// tiles say what's true without a made-up number (`ProgressTileRules`).
struct ProgressTab: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("firstWorkoutDone") private var firstDone = true
    /// Bumped by pull to refresh, so the log-based tiles are read again.
    @State private var reloads = 0
    @State private var steps = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var inbox = BadgeInbox.shared
    /// The tab stack's namespace, for the screens pushed through `Route`.
    @Environment(\.zoomNamespace) private var stackZoom
    /// Year in Iron, open as a book over the tabs.
    @State private var book: YearInIronLink?

    /// Direct destinations for retained logs. Each works with no readings
    /// and without asking for access on navigation.
    private var personalLogs: some View {
        VStack(spacing: 0) {
            NavigationLink(value: Route.steps) {
                HealthRow(icon: "figure.walk", title: "Step history", sub: "Trends, goals and streaks")
                    .zoomSource(ZoomID.steps, in: stackZoom, cornerRadius: Ahead.tileRadius)
            }
            .accessibilityIdentifier("progressSteps")
            TileRule()
            NavigationLink(value: Route.body) {
                HealthRow(icon: "scalemass.fill", title: "Body", sub: "Weight, measurements and calculators")
            }
            .accessibilityIdentifier("progressBody")
            TileRule()
            NavigationLink(value: Route.supplements) {
                HealthRow(icon: "pill.fill", title: "Supplements", sub: "Personal log")
            }
            .accessibilityIdentifier("progressSupplements")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .aheadTile()
    }

    var body: some View {
        let _ = reloads
        let now = HomeDemo.now
        let awards = StepAwards.all(store: steps, history: history, remembered: inbox.remembered).map(\.info)
        let board = ProgressBoard.make(now: now, session: session, program: program, firstDone: firstDone, awards: awards)
        ScrollViewReader { scroller in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DayHeader(title: "Progress", date: now)
                hero(board)
                    .padding(.top, 6)
                WeekBars(weeks: board.weeks)
                    .padding(.top, 26)
                stats(board)
                    .padding(.top, 20)
                personalLogs
                    .padding(.top, 18)
                ProgressMaxesTile(maxes: board.maxes)
                    .padding(.top, 18)
                HStack(spacing: ProgressLook.gap) {
                    NavigationLink(value: CalendarLink()) { CalendarTile(window: board.window) }
                        .buttonStyle(.plain)
                        .pressFeel()
                        .accessibilityIdentifier("progressCalendar")
                    NavigationLink(value: Route.records) { RecordsTile(words: board.records) }
                        .buttonStyle(.plain)
                        .pressFeel()
                        .accessibilityIdentifier("plateWall")
                }
                .padding(.top, ProgressLook.gap)
                HStack(spacing: ProgressLook.gap) {
                    NavigationLink(value: Route.badges) { BadgesTile(words: board.badges, medal: board.medal) }
                        .buttonStyle(.plain)
                        .pressFeel()
                        .accessibilityIdentifier("progressBadges")
                    NavigationLink(value: Route.muscles) {
                        ProgressMusclesTile(sets: board.muscleSets, lit: board.muscleLit, logged: board.muscleHistory)
                            .zoomSource(ZoomID.muscles, in: stackZoom, cornerRadius: Ahead.tileRadius)
                    }
                    .buttonStyle(.plain)
                    .pressFeel()
                    .accessibilityIdentifier("progressMuscles")
                    monthTile(board)
                }
                .padding(.top, ProgressLook.gap)
                yearTile(board)
                    .id("below")
                    .padding(.top, 12)
                NavigationLink(value: CalendarLink()) { MonthSoFarTile(words: board.monthSoFar) }
                    .buttonStyle(.plain)
                    .pressFeel()
                    .accessibilityIdentifier("monthSoFar")
                    .padding(.top, ProgressLook.gap)
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        // The walk's second stop: scrolled down to Year in Iron and this month.
        .defaultScrollAnchor(Motion.uiTesting && UserDefaults.standard.string(forKey: "screen") == "progressDoors" ? .bottom : .top)
        .bruutRefresh {
            await StepsStore.shared.refresh()
            if history.loaded { await history.load(force: true) }
            await BodyStore.shared.refresh()
            SupplementStore.shared.reload()
            reloads += 1
        }
        }
        .dayWash(rest: board.rest)
        .bruutBackground()
        .statusFade(wash: board.rest)
        // A badge newly earned from the log lands here once (BadgeInbox).
        .badgeMoments(board.liftBadges)
        .task(id: steps.loaded) {
            if steps.loaded { await history.load() }
        }
        .fullScreenCover(item: $book) { link in
            YearInIronPage(year: link.year)
                .environment(session)
        }
        .task {
            // The screenshot walk's book: opened over the tab once it's drawn,
            // and asked again if a busy launch dropped it.
            guard Motion.uiTesting, UserDefaults.standard.string(forKey: "screen") == "yearInIron",
                  case .ready(let y) = YearInIron.currentStatus(now: HomeDemo.now) else { return }
            for _ in 0..<5 {
                try? await Task.sleep(for: .milliseconds(1500))
                if ScreenStage.coverUp { return }
                book = nil
                try? await Task.sleep(for: .milliseconds(250))
                book = YearInIronLink(year: y)
            }
        }
    }

    // MARK: Hero

    /// "11 weeks / on target" and the week's maths on the right.
    private func hero(_ board: ProgressBoard) -> some View {
        let h = board.hero
        return HStack(alignment: .top, spacing: Space.g2) {
            ProgressHero(number: h.number, noun: h.noun, state: h.state, tick: h.tick)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 4)
            ProgressSideLines(first: h.first, second: h.second)
                .padding(.top, 8)
                .layoutPriority(-1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progressHero")
    }

    // MARK: Stats

    @ViewBuilder
    private func stats(_ board: ProgressBoard) -> some View {
        if board.stats.isEmpty {
            Text("Your numbers start with your first workout.")
                .font(ProgressLook.statWord)
                .foregroundStyle(ProgressLook.washWord)
                .accessibilityIdentifier("progressStats")
        } else {
            ProgressStats(stats: board.stats)
                .accessibilityIdentifier("progressStats")
        }
    }

    // MARK: The month and the year

    @ViewBuilder
    private func monthTile(_ board: ProgressBoard) -> some View {
        if let month = board.recap {
            NavigationLink(value: Route.monthlyRecap) {
                RecapTile(caps: month.name, bars: Array(month.weekBars.suffix(4)), workouts: month.workouts, quiet: nil)
                    .zoomSource(ZoomID.monthlyRecap, in: stackZoom, cornerRadius: Ahead.tileRadius)
            }
            .buttonStyle(.plain)
            .pressFeel()
            .accessibilityIdentifier("monthlyRecap")
        } else {
            // No month behind you yet: this month, its first recap's day.
            RecapTile(caps: board.monthSoFar.month, bars: [], workouts: 0, quiet: board.firstRecap)
                .accessibilityIdentifier("monthlyRecap")
        }
    }

    @ViewBuilder
    private func yearTile(_ board: ProgressBoard) -> some View {
        if case .ready(let y) = board.year {
            Button { book = YearInIronLink(year: y) } label: { YearTile(year: y, line: ProgressTileRules.yearLine(board.year), opens: true) }
                .buttonStyle(.plain)
                .pressFeel()
                .accessibilityIdentifier("yearInIron")
        } else {
            let december = TrainingLog.calendar.component(.month, from: board.now) == 12
            YearTile(year: board.year.shownYear(now: board.now), line: ProgressTileRules.yearLine(board.year, december: december),
                     opens: false)
                .accessibilityIdentifier("yearInIron")
        }
    }
}

private extension YearInIronStatus {
    /// The year the tile names while the book isn't ready.
    func shownYear(now: Date) -> Int {
        switch self {
        case .ready(let y), .waiting(let y, _, _): y
        case .nextYear, .hidden: TrainingLog.calendar.component(.year, from: now)
        }
    }
}

// MARK: - The board

/// Everything the tab shows, read once a redraw from the log, the plates,
/// the badges, the program and the session.
struct ProgressBoard {
    let now: Date
    let rest: Bool
    let hero: ProgressHeroWords
    let weeks: [WeekColumn]
    let stats: [ProgressStat]
    let maxes: [ProgressMax]
    let window: CalendarWindow
    let records: RecordsTileWords
    let badges: BadgesTileWords
    /// The newest earned badge, for the medal.
    let medal: BadgeInfo?
    let liftBadges: [BadgeInfo]
    let muscleSets: Int
    let muscleLit: Set<Muscle>
    let muscleHistory: Bool
    let recap: MonthRecap?
    /// "Recap Jan 1": the first recap's day, while no month is behind you.
    let firstRecap: String
    let year: YearInIronStatus
    let monthSoFar: MonthSoFarWords

    static func make(now: Date, session: WorkoutSession, program: String, firstDone: Bool, awards: [BadgeInfo]) -> ProgressBoard {
        let cal = TrainingLog.calendar
        let logs = TrainingLog.logs.filter { $0.date <= now }
        let summary = TrainingLog.summary(now: now)
        let plates = PlateWall.current(now: now).filter { $0.date <= now }
        let restToday = DayKind.isRest
        let train = TrainBoardState.make(now: now, session: session, program: program, firstDone: firstDone,
                                         restRecommended: restToday)

        // The hero.
        let week = summary.current
        let weekStart = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let dayIndex = cal.dateComponents([.day], from: weekStart, to: cal.startOfDay(for: now)).day ?? 0
        let hero = ProgressTileRules.hero(streak: summary.streak, done: week?.sessions ?? 0,
                                          target: week?.target ?? TrainingLog.target, workouts: logs.count,
                                          todayPending: train.today == .toDo, todayName: train.todayName(session: session),
                                          daysLeft: max(1, 7 - dayIndex))

        // The stats.
        let stronger = ProgressMax.stronger(now: now)
        let stats = ProgressTileRules.stats(workouts: logs.count, records: plates.count, stronger: stronger)
            .map { ProgressStat(value: $0.value, word: $0.word, gold: $0.gold) }

        // The calendar's window: the program's days from Train's week.
        let plan = train.plan ?? []
        let planned = Set(plan.indices.filter { plan[$0] != "-" })
        let window = ProgressTileRules.window(trained: logs.map(\.date), records: plates.map(\.date), planned: planned,
                                              first: logs.map(\.date).min(), today: now, calendar: cal)

        // Records and badges.
        let records = ProgressTileRules.records(plates: plates.map { (date: $0.date, weight: $0.weight, setText: $0.setText, lift: $0.lift) },
                                                now: now, calendar: cal)
        let liftBadges = LiftBadge.all.map(\.info)
        let all = liftBadges + awards
        let badges = ProgressTileRules.badges(all, now: now)
        let medal = badges.medal.flatMap { id in all.first { $0.id == id } }

        // This week's muscles.
        let muscles = MuscleActivity.summary(of: MuscleActivity.loggedSets(session: session, now: now), now: now)
        let lit = Set(Muscle.allCases.filter { muscles.sets($0) >= 1 })

        // The month behind you, or when the first one closes.
        let monthStart = cal.dateInterval(of: .month, for: now)?.start ?? now
        let next = cal.date(byAdding: .month, value: 1, to: monthStart) ?? now
        let firstRecap = "Recap " + next.formatted(.dateTime.month(.abbreviated).day())

        return ProgressBoard(
            now: now, rest: restToday, hero: hero, weeks: Self.columns(summary, now: now), stats: stats,
            maxes: ProgressMax.current(now: now), window: window, records: records, badges: badges, medal: medal,
            liftBadges: liftBadges, muscleSets: muscles.hardSets, muscleLit: lit, muscleHistory: muscles.hasHistory,
            recap: MonthRecap.latest, firstRecap: firstRecap, year: YearInIron.currentStatus(now: now),
            monthSoFar: ProgressTileRules.monthSoFar(logs: logs, recordDates: plates.map(\.date), now: now, calendar: cal))
    }

    /// The last twelve weeks as columns, oldest first; a young log still
    /// shows twelve, the weeks before it empty.
    static func columns(_ summary: TrainingLog.Summary, now: Date) -> [WeekColumn] {
        let cal = TrainingLog.calendar
        var out = summary.weeks.suffix(12).map { w in
            WeekColumn(id: w.start, done: min(w.sessions, max(1, w.target)), target: max(1, w.target),
                       current: w.state == .current)
        }
        var start = out.first?.id ?? (cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now)
        if out.isEmpty {
            out = [WeekColumn(id: start, done: 0, target: TrainingLog.target, current: true)]
        }
        while out.count < 12 {
            start = cal.date(byAdding: .day, value: -7, to: start) ?? start
            out.insert(WeekColumn(id: start, done: 0, target: TrainingLog.target, current: false), at: 0)
        }
        return out
    }
}

// MARK: - Estimated maxes

/// One main lift's max over 90 days: the estimate now, its rise, the
/// sessions it was in, and a line of the estimate as it stood each week.
struct ProgressMax: Identifiable {
    let lift: MainLift
    let value: Int?
    let gain: Int?
    let line: [Double]
    var sessions: Int = 0
    var id: String { lift.rawValue }

    /// "Bench Press", "Overhead Press".
    var name: String { lift == .press ? "Overhead Press" : lift.exercise }

    var words: MaxCellWords {
        // Whole kilograms in kilograms; the gain as the gap between them.
        ProgressTileRules.maxCell(value: value.map { Units.whole($0) },
                                  gain: value.flatMap { v in gain.map { Units.whole(v) - Units.whole(v - $0) } },
                                  sessions: sessions, points: line.count)
    }

    static func sets(_ lift: MainLift, now: Date) -> [LoggedSet] {
        let all = Motion.uiTesting
            ? PlateWall.currentSets(now: now).filter { $0.lift.lowercased() == lift.exercise.lowercased() }
            : LiftHistory.sets(for: lift.exercise)
        return all.filter { $0.date <= now }
    }

    /// The tile's order: Bench Press, Back Squat, Deadlift, Overhead Press.
    static let order: [MainLift] = [.bench, .squat, .deadlift, .press]

    static func current(now: Date = .now) -> [ProgressMax] {
        let cal = TrainingLog.calendar
        return order.map { lift in
            let sets = sets(lift, now: now)
            let best = StrengthTrend.best(sets, through: now)
            var line: [Double] = []
            for back in stride(from: 91, through: 0, by: -7) {
                guard let day = cal.date(byAdding: .day, value: -back, to: now),
                      let b = StrengthTrend.best(sets, through: day) else { continue }
                line.append(Double(b.e1rm))
            }
            if let b = best, line.last != Double(b.e1rm) { line.append(Double(b.e1rm)) }
            let gain = best.flatMap { b in baseline(sets, now: now).map { b.e1rm - $0 } }
            let sessions = Set(sets.map { cal.startOfDay(for: $0.date) }).count
            return ProgressMax(lift: lift, value: best?.e1rm, gain: gain, line: line, sessions: sessions)
        }
    }

    /// The estimate the 90 days are measured from: the best as of 90 days
    /// ago, or, when the log is younger than that, the first workout's.
    static func baseline(_ sets: [LoggedSet], now: Date) -> Int? {
        let cal = TrainingLog.calendar
        guard let then = cal.date(byAdding: .day, value: -90, to: now) else { return nil }
        if let old = StrengthTrend.best(sets, through: then) { return old.e1rm }
        guard let first = sets.map(\.date).filter({ $0 <= now }).min() else { return nil }
        return StrengthTrend.best(sets, through: first)?.e1rm
    }

    /// Change in logged bests over up to 90 days, as one percent:
    /// the summed estimates now against their baselines.
    static func stronger(now: Date = .now) -> Int? {
        var before = 0, after = 0
        for lift in MainLift.allCases {
            let sets = sets(lift, now: now)
            guard let old = baseline(sets, now: now), let new = StrengthTrend.best(sets, through: now) else { continue }
            before += old
            after += new.e1rm
        }
        guard before > 0 else { return nil }
        return Int((Double(after - before) / Double(before) * 100).rounded())
    }
}

/// The four main lifts in one tile, 2 × 2, split by hairlines: the lift,
/// the max with its 90-day rise in green, and its line at the top right. A
/// cell opens the lift; "All lifts ›" opens All lifts. A log with none of
/// the four says where they'll land.
struct ProgressMaxesTile: View {
    let maxes: [ProgressMax]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TrainCaps(text: "Best estimates · 90d trend")
                Spacer(minLength: Space.g2)
                NavigationLink(value: Route.allLifts) {
                    HStack(spacing: 5) {
                        Text("All lifts")
                        Image(systemName: "chevron.right").font(ProgressLook.actionChevron)
                    }
                    .font(ProgressLook.tileAction)
                    .foregroundStyle(ProgressLook.second)
                    .frame(minHeight: Space.minHit)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("allLifts")
            }
            .padding(.leading, 16)
            .padding(.trailing, 14)
            .frame(height: 40)
            if maxes.allSatisfy({ $0.value == nil }) {
                Text("Best estimates use sets of 1 to 10 reps for bench, squat, deadlift and overhead press. See All lifts for other sets.")
                    .font(ProgressLook.line)
                    .foregroundStyle(ProgressLook.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
            } else {
                grid
            }
        }
        .frame(height: ProgressLook.maxesHeight)
        .aheadTile()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("maxesBoard")
    }

    private var grid: some View {
        VStack(spacing: 0) {
            ForEach(Array(stride(from: 0, to: maxes.count, by: 2)), id: \.self) { (i: Int) in
                HStack(spacing: 0) {
                    cell(maxes[i])
                    if (i + 1) < maxes.count {
                        Rectangle().fill(TrainLook.hairline).frame(width: 1).accessibilityHidden(true)
                        cell(maxes[i + 1])
                    }
                }
                .overlay(alignment: .top) { TrainRule() }
            }
        }
    }

    private func cell(_ m: ProgressMax) -> some View {
        let w = m.words
        return NavigationLink(value: Route.lift(m.lift.exercise)) {
            VStack(alignment: .leading, spacing: 7) {
                Text(m.name)
                    .font(ProgressLook.cellName)
                    .foregroundStyle(ProgressLook.second)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    if let v = w.value {
                        Text(v)
                            .font(ProgressLook.cellValue)
                            .tracking(-0.04 * 22)
                            .foregroundStyle(Color.white)
                    }
                    change(w, logged: m.sessions > 0)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 16)
            .padding(.top, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .topTrailing) {
                if w.line {
                    MaxSpark(values: m.line)
                        .frame(width: 46, height: 22)
                        .padding(.top, 20)
                        .padding(.trailing, 16)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(m))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("max-\(m.lift.rawValue.lowercased())")
    }

    @ViewBuilder
    private func change(_ w: MaxCellWords, logged: Bool) -> some View {
        switch w.change {
        case .up(let g):
            Text("▲ \(g)").font(ProgressLook.rise).foregroundStyle(Sprint.green)
        case .held:
            Text("Held").font(ProgressLook.rise).foregroundStyle(ProgressLook.quiet)
        case .first:
            Text("1 session").font(ProgressLook.rise).foregroundStyle(ProgressLook.quiet)
        case .missing:
            Text(logged ? "No estimate" : "Not logged").font(ProgressLook.notLogged).foregroundStyle(ProgressLook.quiet)
                .padding(.top, 6)
        }
    }

    private func spoken(_ m: ProgressMax) -> String {
        guard let raw = m.value else {
            return m.sessions > 0 ? "\(m.name), no estimate yet" : "\(m.name), not logged yet"
        }
        let v = "\(Units.whole(raw)) \(Units.current.spoken)"
        switch m.words.change {
        case .up(let g): return "\(m.name), \(v) best estimated max, up \(g) over up to 90 days"
        case .first: return "\(m.name), \(v) estimated max, one session so far"
        default: return "\(m.name), \(v) best estimated max, unchanged over up to 90 days"
        }
    }
}

// MARK: - Calendar and records

/// The last five weeks as rows of seven bars: green trained, gold a record
/// day, dark otherwise, today ringed; at the foot the count of what's drawn.
private struct CalendarTile: View {
    let window: CalendarWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgressTileHead(caps: "Calendar", chevron: true)
            VStack(spacing: 3) {
                ForEach(Array(window.weeks.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 3) {
                        ForEach(week) { c in square(c) }
                    }
                }
            }
            .padding(.top, 8)
            Spacer(minLength: 4)
            if window.count > 0 {
                TileFoot(number: "\(window.count)", word: window.span, size: 22)
            } else {
                Text(window.quiet)
                    .font(ProgressLook.footWord)
                    .foregroundStyle(ProgressLook.quiet)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(16)
        .frame(height: ProgressLook.pairHeight)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(window.count > 0 ? "Calendar. \(window.count) workouts \(window.span)." : "Calendar. \(window.quiet).")
        .accessibilityAddTraits(.isButton)
    }

    private func square(_ c: CalendarCell) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        return ZStack {
            switch c.kind {
            case .record: shape.fill(Sprint.gold)
            case .trained: shape.fill(Sprint.green)
            default: shape.fill(c.isToday ? Color.clear : ProgressLook.off)
            }
            if c.isToday { shape.strokeBorder(Color.white, lineWidth: 1.5) }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 9)
    }
}

/// The plates, gold, and the newest record with its own day.
private struct RecordsTile: View {
    let words: RecordsTileWords

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgressTileHead(caps: "Records", chevron: true)
            if words.quiet {
                Text("No plates yet")
                    .font(ProgressLook.quietTitle)
                    .foregroundStyle(Color.white)
                    .padding(.top, 14)
                Spacer(minLength: 4)
                Text("Beat a best and it hangs here.")
                    .font(ProgressLook.footWord)
                    .foregroundStyle(ProgressLook.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(words.count)")
                        .font(ProgressLook.recordCount)
                        .tracking(-0.04 * 30)
                        .foregroundStyle(Sprint.gold)
                    Text(words.count == 1 ? "plate" : "plates")
                        .font(ProgressLook.footWord)
                        .foregroundStyle(ProgressLook.goldWord)
                }
                .padding(.top, 10)
                Spacer(minLength: 4)
                Text(words.caps)
                    .font(ProgressLook.footCaps)
                    .tracking(0.8)
                    .foregroundStyle(ProgressLook.quiet)
                    .lineLimit(1)
                Text("\(Text(words.weight).font(ProgressLook.recordSet).foregroundStyle(Sprint.gold))\(Text(words.tail).font(ProgressLook.recordTail).foregroundStyle(ProgressLook.goldWord))")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 5)
            }
        }
        .padding(16)
        .frame(height: ProgressLook.pairHeight)
        .aheadTile()
        .overlay(alignment: .topTrailing) {
            PlateMark(size: 40)
                .saturation(words.quiet ? 0 : 1)
                .opacity(words.quiet ? 0.3 : 1)
                .padding(.top, 40)
                .padding(.trailing, 16)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.quiet ? "Records. No plates yet." : "Records, \(words.count) plates. Newest \(words.weight)\(words.tail).")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Badges, muscles and the month

/// The newest earned medal inside the ring of earned of all, and the count.
private struct BadgesTile: View {
    let words: BadgesTileWords
    let medal: BadgeInfo?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TrainCaps(text: "Badges")
            MedalRing(fraction: words.fraction, size: 50) {
                if let medal {
                    Medal(spec: medal.spec, size: 36, showsProgress: false)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
            Spacer(minLength: 2)
            if words.quiet {
                TileFoot(number: "\(words.total)", word: "to earn")
            } else {
                TileFoot(number: "\(words.earned)", word: "of \(words.total)")
            }
        }
        .padding(14)
        .frame(height: ProgressLook.trioHeight)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.quiet ? "Badges, \(words.total) to earn" :
            "Badges, \(words.earned) of \(words.total) earned\(medal.map { ". Newest: \($0.name)" } ?? "")")
        .accessibilityAddTraits(.isButton)
    }
}

/// This week's dot body, chest up, and this week's sets.
private struct ProgressMusclesTile: View {
    let sets: Int
    let lit: Set<Muscle>
    let logged: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TrainCaps(text: "Muscles")
            HalftoneBody(side: .front, lit: lit, region: .upper, spacing: 2.2)
                .frame(height: 56)
                .padding(.top, 6)
            Spacer(minLength: 2)
            if sets > 0 {
                TileFoot(number: "\(sets)", word: sets == 1 ? "set" : "sets")
            } else {
                Text(logged ? "None this week" : "None yet")
                    .font(ProgressLook.footWordSmall)
                    .foregroundStyle(ProgressLook.quiet)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .frame(height: ProgressLook.trioHeight)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sets > 0 ? "Muscles, \(sets) sets this week" : "Muscles, no sets this week")
        .accessibilityAddTraits(.isButton)
    }
}

/// The last month by name: its weeks as bars, the latest white, and its
/// workouts. With no month behind you: this month and its first recap's day.
private struct RecapTile: View {
    let caps: String
    let bars: [Double]
    let workouts: Int
    let quiet: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TrainCaps(text: caps)
            barsView
                .padding(.top, 13)
            Spacer(minLength: 2)
            if let quiet {
                Text(quiet)
                    .font(ProgressLook.footWordSmall)
                    .foregroundStyle(ProgressLook.quiet)
                    .lineLimit(1)
            } else {
                TileFoot(number: "\(workouts)", word: workouts == 1 ? "workout" : "workouts")
            }
        }
        .padding(14)
        .frame(height: ProgressLook.trioHeight)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(quiet.map { "\(caps). \($0)" } ?? "\(caps) recap, \(workouts) workouts")
        .accessibilityAddTraits(quiet == nil ? .isButton : [])
    }

    private var barsView: some View {
        let values = bars.isEmpty ? [0, 0, 0, 0] : bars
        let peak = max(values.max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(bars.isEmpty ? ProgressLook.off : (i == values.count - 1 ? Sprint.primary : ProgressLook.chevron))
                    .frame(width: 11, height: bars.isEmpty ? 6 : max(6, CGFloat(v / peak) * 44))
            }
        }
        .frame(height: 44, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

// MARK: - Below the fold

/// Year in Iron: the year, a line on when it opens, and three pages.
private struct YearTile: View {
    let year: Int
    let line: String
    let opens: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    TrainCaps(text: "Year in Iron")
                    Text(String(year))
                        .font(ProgressLook.tileTitle(30))
                        .tracking(-0.04 * 30)
                        .foregroundStyle(Color.white)
                        .padding(.top, 8)
                }
                Spacer(minLength: Space.g2)
                VStack(alignment: .trailing, spacing: 2) {
                    if opens { TileChevron() }
                    YearPagesMark()
                        .padding(.top, opens ? 2 : 16)
                        .padding(.trailing, 4)
                }
            }
            Spacer(minLength: 4)
            Text(line)
                .font(ProgressLook.line)
                .foregroundStyle(ProgressLook.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(16)
        .frame(height: ProgressLook.yearHeight)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Year in Iron \(year). \(line)")
        .accessibilityAddTraits(opens ? .isButton : [])
    }
}

/// This month so far: its name and what's in it.
private struct MonthSoFarTile: View {
    let words: MonthSoFarWords

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TrainCaps(text: "This month so far")
            Text(words.month)
                .font(ProgressLook.tileTitle(24))
                .tracking(-0.04 * 24)
                .foregroundStyle(Color.white)
                .padding(.top, 10)
            ProgressLook.text(words.line, size: ProgressLook.lineSize, plain: ProgressLook.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 10)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(height: ProgressLook.monthHeight)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This month so far, \(words.month). \(words.line.string)")
        .accessibilityAddTraits(.isButton)
    }
}
