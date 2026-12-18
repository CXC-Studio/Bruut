import SwiftUI

/// Home (mockups/app-v1, step 1 of the Bruut port): the header with the
/// red mark, the date and the program's week, and the avatar; this week as
/// seven tiles, done in emerald and the day shown ringed; that day's card
/// with its lifts, the coach's line and the red Start; then Steps and Water,
/// This week's tiles, the last five weeks and Edit Home. Every number is
/// from your own log, your program and Apple Health; the screenshot walk
/// gets its states from its seeded log and its launch arguments
/// (`HomeDemo`).
struct HomeView: View {
    @Environment(WorkoutSession.self) private var session
    /// Under the launch splash Home is already in place: the splash brings
    /// its pieces in (splashArrival), so they don't also rise.
    @State private var shown = Motion.uiTesting || SplashStage.shared.live
    @Binding var path: NavigationPath
    @AppStorage("firstWorkoutDone") private var firstDone = true
    @AppStorage("userName") private var name = ""
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @State private var tileStyles = HomeTileStyles.shared
    @AppStorage(SavedRoutines.key) private var routines = Data()
    @State private var preview: SavedPlan?
    @AppStorage("recapSeenWeek") private var recapSeen = 0
    /// The screen, safe areas included: it picks the sizes (`BruutMetrics`).
    @State private var screen = CGSize(width: 402, height: 874)
    @Environment(\.workoutZoom) private var workoutZoom
    @Environment(\.zoomNamespace) private var stackZoom
    @Environment(\.dynamicTypeSize) private var type

    /// Only the screenshot walk can request a rest-day preview.
    private var restRecommended: Bool { DayKind.isRest }

    /// Monday and Tuesday, until you've opened it.
    private var showsRecapCard: Bool {
        if Motion.uiTesting { return true }
        let cal = TrainingLog.calendar
        let weekday = cal.component(.weekday, from: .now)
        return (weekday == 2 || weekday == 3) && recapSeen != cal.component(.weekOfYear, from: .now) && TrainingLog.recap().sessions > 0
    }

    /// The recap's moment: the demo history's when the walk pins it to
    /// Home's (-demoAtHomeNow), else now. The recap and the week row then
    /// read the same weeks.
    private var recapNow: Date {
        Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-demoAtHomeNow") ? HomeDemo.now : .now
    }

    /// Bumped by pull to refresh, so the log-based numbers are read again.
    @State private var reloads = 0
    @State private var comebackChanged = false

    /// Only refresh the readings used on Home.
    private func reload() async {
        await StepsStore.shared.refresh()
        WaterStore.shared.refreshDay()
        reloads += 1
    }

    // MARK: Today's state, from the log

    /// Everything saved today: the done state.
    private func trained(now: Date, sets: [LoggedSet]) -> HomeTrained? {
        if Motion.uiTesting {
            // The screenshot walk picks today's state whatever hour it runs
            // at (the demo log's workouts start at 6 PM): not trained yet,
            // or today's workout saved. UI tests only.
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-untrainedToday") { return nil }
            if args.contains("-trainedToday") { return HomeDemo.trained(name: session.today.name, now: now) }
        }
        return HomeTrained.today(logs: TrainingLog.verifiedVisits(TrainingLog.logs, now: now), sets: sets, now: now, calendar: TrainingLog.calendar)
    }

    /// This week for the eyebrow's count and the splash: the days trained
    /// from the log, the days planned from the program you picked (Train's
    /// week), today and the same target as Train and Progress.
    private func week(now: Date, trainedToday: Bool) -> HomeWeek {
        let cal = TrainingLog.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        let today = HomeWeek.dayIndex(now, calendar: cal)
        var plan: [Character]? = ProgramRun.activeWeek(program)
        var days: Set<Int>
        if let demo = HomeDemo.week {
            // The screenshot walk's week (-homeWeek), UI tests only.
            days = demo.trained
            if plan != nil { plan = demo.plan }
        } else {
            days = Set(TrainingLog.verifiedVisits(TrainingLog.logs, now: now).filter { $0.date >= start }
                .compactMap { cal.dateComponents([.day], from: start, to: cal.startOfDay(for: $0.date)).day })
            // The walk's "not trained yet" leaves today's demo workout out.
            if Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-untrainedToday") { days.remove(today) }
        }
        if trainedToday { days.insert(today) }
        return HomeWeek.make(trained: days, plan: plan, today: today, target: Self.weekTarget(now: now))
    }

    static func weekTarget(now: Date) -> Int {
        TrainingLog.summary(now: now).current?.target ?? TrainingLog.target
    }

    /// The deload band follows today's workout: a lighter week of the
    /// program you're on, only on its day.
    private func day(_ trained: HomeTrained?, _ workout: TodayWorkout, week: HomeWeek, hasReturn: Bool) -> HomeDay {
        HomeDay.resolve(firstDone: firstDone, active: session.isActive, trainedToday: trained != nil,
                        recordToday: !(trained?.records.isEmpty ?? true), lapsed: hasReturn,
                        restRecommended: restRecommended, deload: workout.deload,
                        restPlanned: week.restsToday)
    }

    // MARK: The glance, from the log

    /// The strip's, the tiles' and the calendar card's numbers.
    private struct Glance {
        var streak: Int
        var names: [Int: String]
        var strip: [HomeStripDay]
        /// Each of the last 8 weeks' volume in the display unit, oldest first.
        var volume: [Int]
        var bars: [HomeWeekBar]
        var setsLine: (amount: String, rest: String)
        var month: HomeMonth
        /// No workout saved yet.
        var none: Bool
    }

    /// From the log, with today as `done` says (the walk can say either
    /// way), and this week as the walk's `-homeWeek` says when it's given.
    private func glance(now: Date, done: HomeTrained?, sets: [LoggedSet], today: HomeDay, workout: TodayWorkout) -> Glance {
        let cal = TrainingLog.calendar
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let start = HomeGlance.weekStart(now, calendar: cal)

        var days = logs.map(\.date).filter { $0 <= now }
        if let demo = HomeDemo.week {
            days.removeAll { $0 >= start }
            days += demo.trained.sorted().compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        }
        days.removeAll { cal.isDate($0, inSameDayAs: now) }
        if let done { days += Array(repeating: now, count: done.workouts) }
        let joined = days.min()

        var volumes = logs.filter { !cal.isDate($0.date, inSameDayAs: now) }.map { (date: $0.date, volume: $0.volume) }
        if let done { volumes.append((date: now, volume: done.volume)) }
        let active = today == .underWay && session.finishedAt == nil && !session.hasStoppedWork
        if active { volumes.append((date: now, volume: session.volume)) }
        let volume = HomeGlance.volumeWeeks(volumes, now: now, calendar: cal).map { Units.whole($0) }

        var starts = sets.filter { $0.date <= now }.map(\.date).filter { !cal.isDate($0, inSameDayAs: now) }
        if let done { starts += Array(repeating: now, count: done.sets) }
        if active { starts += Array(repeating: now, count: session.setsDone) }
        let perDay = HomeGlance.setsByDay(starts, now: now, calendar: cal)
        let todayIndex = HomeWeek.dayIndex(now, calendar: cal)
        let expected = active ? session.setsTotal : workout.setCount
        let bars: [HomeWeekBar] = (0..<7).map { i in
            var count = perDay[i]
            let kind: HomeWeekBar.Kind
            if count > 0 {
                kind = .trained
            } else if i == todayIndex, today == .rest {
                kind = .rest
            } else if i == todayIndex, done == nil, expected > 0 {
                kind = .planned
                count = expected
            } else {
                kind = .none
            }
            return HomeWeekBar(index: i, letter: HomeGlance.letters[i], sets: count, kind: kind, isToday: i == todayIndex)
        }
        let line = (amount: "", rest: HomeGlance.weekLine(workouts: days.filter { $0 >= start }.count, active: active))
        let records = PlateWall.current(now: now).filter {
            HomeGlance.isMainLift($0.lift) && $0.newHeaviest
        }.map(\.date)
        let month = HomeGlance.month(trained: days, records: records, planned: [], joined: joined, now: now, calendar: cal)
        var names: [Int: String] = [:]
        for log in logs.filter({ $0.date >= start }).sorted(by: { $0.date < $1.date }) {
            if let name = log.name {
                names[HomeWeek.dayIndex(log.date, calendar: cal)] = HomeGlance.stripName(HomeName.short(name))
            }
        }
        if active || done == nil {
            names[todayIndex] = HomeGlance.stripName(active ? HomeName.short(session.title) : planWord(workout))
        }
        return Glance(streak: HomeGlance.streak(days, now: now, calendar: cal), names: names,
                      strip: HomeGlance.strip(trained: days, joined: joined, now: now, calendar: cal),
                      volume: volume, bars: bars, setsLine: line, month: month, none: days.isEmpty)
    }

    // MARK: Page

    @State private var picked: Int?
    @State private var editing = false
    @State private var why: [HomeWhyLine] = []
    @State private var showsWhy = false
    @State private var visit: Date?
    @State private var layoutStore = HomeLayoutStore.shared
    /// When Home's Start was last tapped: its own haptic has played.
    @State private var startedHere: Date?
    @Environment(\.tabTops) private var tops
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The program's week, a letter per day and "-" for rest; nil with no
    /// program (the walk's -homeWeek stands in under UI tests).
    private func weekPlan() -> [Character]? {
        var plan: [Character]? = ProgramRun.activeWeek(program)
        if let demo = HomeDemo.week, plan != nil { plan = demo.plan }
        return plan
    }

    var body: some View {
        let _ = reloads
        let _ = session.historyRevision
        let _ = routines
        let _ = program
        let now = HomeDemo.now
        let cal = TrainingLog.calendar
        // Use the same verified history as Progress. The simulator fixture
        // has workout receipts but LiftHistory.all is intentionally empty.
        let sets = PlateWall.currentSets(now: now)
        let done = trained(now: now, sets: sets)
        // Today's workout, the one Start opens: Train shows the same.
        let base = session.today
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let routine: SavedPlan? = !base.isProgramDay && !session.isActive && firstDone
            ? TrainKit.suggestedRoutine(now: now, logs: logs) : nil
        let workout = routine.map { plan in
            TodayWorkout(source: .plan, name: plan.name, program: nil, week: nil, day: nil, deload: false,
                         items: TrainKit.routineItems(plan), readiness: base.readiness, comeback: base.comeback)
        } ?? base
        let thisWeek = week(now: now, trainedToday: done != nil)
        let back = TrainingLog.isLapsed ? Lift.comeback : []
        let today = day(done, workout, week: thisWeek, hasReturn: !back.isEmpty)
        let quiet = session.hasStoppedWork || NotificationPlanner.isSuppressed
        let numbers = glance(now: now, done: done, sets: sets, today: today, workout: workout)
        let m = BruutMetrics.pick(height: screen.height)
        let plan = weekPlan()
        let trainedSet = Set(thisWeek.days.filter { $0.kind == .trained }.map(\.index))
        let ctx = HomeContext(now: now, cal: cal, weekStart: HomeGlance.weekStart(now, calendar: cal), today: thisWeek.today,
                              logs: logs, sets: sets, plates: PlateWall.current(now: now), week: thisWeek, plan: plan,
                              state: today, quiet: quiet, done: done, workout: workout, routine: routine, back: back,
                              trainDays: TrainDays.make(trained: trainedSet, plan: plan, today: thisWeek.today,
                                                        state: TrainToday.from(today)),
                              firstDone: firstDone)
        let row = HomeBuild.row(ctx, session: session)
        let shownDay = min(6, max(0, picked ?? thisWeek.today))
        let isToday = shownDay == thisWeek.today
        let card = isToday && HomeBuild.isFreeDay(ctx) ? HomeBuild.freeCard() : HomeBuild.day(shownDay, ctx, session: session)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HomeHeader(title: now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()),
                           sub: headerLine(workout, now: now), m: m)
                    .rise(0, $shown)

                // Build 28: Train's day squares, the same strip.
                TrnDayStrip(days: row, selected: shownDay, m: m, dayID: "homeDayTile", stripID: "homeWeek",
                            behind: BruutColor.homePage, splash: true) { i in
                    select(i, today: thisWeek.today)
                }
                .padding(.top, 10)
                .rise(0, $shown)

                HomeDayCard(model: card, m: m,
                            actions: actions(card, today: today, workout: workout, routine: routine, back: back),
                            zoom: isToday ? workoutZoom : nil, pen: isToday)
                    .id(shownDay)
                    .transition(.opacity)
                    .padding(.top, 16)
                    .rise(1, $shown)
                    .onChange(of: session.isActive) { _, active in
                        guard active else { return }
                        // Start's own haptic has already played.
                        if let startedHere, Date.now.timeIntervalSince(startedHere) < 2 { return }
                        Feel.entered()
                    }

                tilesSection(ctx: ctx, row: row, numbers: numbers, m: m)
                    .rise(2, $shown)

                if !quiet, firstDone, showsRecapCard {
                    RecapCard(recap: TrainingLog.recap(now: recapNow)) { session.showsRecap = true }
                        .padding(.top, 14)
                        .rise(3, $shown)
                }

                Button {
                    Feel.play(.tick)
                    editing = true
                } label: {
                    HStack(spacing: 10) {
                        BruutGlyphView(glyph: .sliders, size: 16, color: BruutColor.grey1)
                        Text("Edit Home")
                    }
                }
                .buttonStyle(BruutKeyStyle(height: 52, ink: BruutColor.text, fill: Color.clear))
                .accessibilityIdentifier("homeEdit")
                .padding(.top, 24)
                .rise(3, $shown)
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, 4)
            .clearsNav()
        }
        .scrollIndicators(.hidden)
        .tabTop(.home)
        .navigationDestination(isPresented: Binding(
            get: { preview != nil }, set: { if !$0 { preview = nil } }
        )) {
            if let preview { LibraryWorkout(title: preview.name, routine: preview) }
        }
        .navigationDestination(item: $visit) { date in TrainingVisitPage(date: date) }
        // The screenshot walk's look at the glance (-homeScrolled).
        .defaultScrollAnchor(HomeDemo.scrolled ? .bottom : nil)
        .bruutRefresh { await reload() }
        .alert("Workout updated", isPresented: $comebackChanged) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your plan or equipment changed. Check today’s workout before starting.")
        }
        .sheet(isPresented: $editing) { HomeEditSheet() }
        .sheet(isPresented: $showsWhy) { HomeWhySheet(lines: why) }
        // The splash lands on Home; with no wordmark here it cross-fades.
        .onChange(of: SplashHome(day: today, week: thisWeek, rest: today == .rest), initial: true) { _, state in
            SplashStage.shared.noteHome(state)
        }
        // Another tab and back: Home opens on today.
        .onChange(of: tops.home) { _, _ in picked = nil }
        .onGeometryChange(for: CGSize.self) { proxy in
            CGSize(width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                   height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom)
        } action: { size in
            screen = size
        }
        .statusFade(BruutColor.homePage)
        .bruutBackground(BruutColor.homePage)
        .fullScreenCover(isPresented: Binding(get: { session.showsRecap }, set: { session.showsRecap = $0 }), onDismiss: {
            recapSeen = TrainingLog.calendar.component(.weekOfYear, from: .now)
        }) {
            RecapView(recap: TrainingLog.recap())
        }
        // A drink added from the water tile: "Added 12 oz · Undo" for 5 s.
        .overlay(alignment: .bottom) {
            if let toast {
                UndoToast(message: toast) {
                    _ = WaterMoments.shared.perform { WaterStore.shared.undo() }
                    withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { self.toast = nil }
                }
                .clearsNav()
                .transition(.opacity)
            }
        }
        .task(id: toastToken) {
            guard toastToken > 0 else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { toast = nil }
        }
        // Content is local, so there's nothing to wait for: the blocks rise
        // in on first appear, with no placeholder pause.
        .onAppear {
            shown = true
        }
    }

    @State private var toast: String?
    @State private var toastToken = 0

    /// Shows what the water tile added, with Undo.
    private func note(_ message: String) {
        withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { toast = message }
        toastToken += 1
    }

    // MARK: Header

    /// "Push Pull Legs · week 3" on a program, else the greeting.
    private func headerLine(_ workout: TodayWorkout, now: Date) -> String {
        if let program = workout.program, !program.isEmpty {
            return [program, workout.weekText?.lowercased()].compactMap { $0 }.joined(separator: " · ")
        }
        return Self.greeting(now, name: name)
    }

    /// "Good morning, Sam", or "Good morning" with no name. Onboarding's
    /// strip says the same as you type.
    static func greeting(_ now: Date, name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? greeting(now) : "\(greeting(now)), \(trimmed)"
    }

    /// Good morning until noon, good afternoon until five, then good evening.
    static func greeting(_ date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        if hour >= 5, hour < 12 { return "Good morning" }
        if hour >= 12, hour < 17 { return "Good afternoon" }
        return "Good evening"
    }

    // MARK: The week row

    /// A tap on a day shows its card; today's tile (or today again) goes
    /// back to today.
    private func select(_ index: Int, today: Int) {
        let next: Int? = index == today ? nil : index
        guard next != picked else { return }
        Feel.play(.tick)
        withAnimation(BruutSpring.pick(BruutSpring.page, reduceMotion: reduceMotion)) { picked = next }
    }

    // MARK: The card's controls

    private func actions(_ card: HomeCardModel, today: HomeDay, workout: TodayWorkout, routine: SavedPlan?,
                         back: [Lift]) -> HomeCardActions {
        var a = HomeCardActions()
        let opens = card.opens
        let path = $path
        a.openTitle = {
            switch opens {
            case .nothing: break
            case .workout:
                if let routine { preview = routine } else { path.wrappedValue.append(Route.workout) }
            case .logger:
                if session.isActive { session.showsLogger = true }
            case .calendar:
                path.wrappedValue.append(CalendarLink())
            case .visit(let date):
                visit = date
            }
        }
        a.resume = {
            Feel.play(.tick)
            session.showsLogger = true
        }
        a.anyway = {
            startedHere = .now
            Feel.play(.start)
            session.start(workout)
        }
        a.openRecords = { path.wrappedValue.append(Route.records) }
        a.pickProgram = {
            Feel.play(.tick)
            path.wrappedValue.append(Route.programs)
        }
        a.openRoutines = {
            Feel.play(.tick)
            path.wrappedValue.append(Route.plans)
        }
        a.openNext = { i in select(i, today: HomeWeek.dayIndex(HomeDemo.now, calendar: TrainingLog.calendar)) }
        let lines = card.why
        a.why = {
            Feel.play(.tick)
            why = lines
            showsWhy = true
        }
        if card.free {
            // No program: an empty workout.
            a.start = {
                startedHere = .now
                Feel.play(.start)
                session.startEmpty()
            }
            return a
        }
        switch today {
        case .dayOne:
            a.start = {
                startedHere = .now
                Feel.play(.start)
                // Outside UI tests the onboarding plan is already today's
                // plan, saved, so it survives a relaunch.
                if Motion.uiTesting, !FirstPlan.lifts.isEmpty, !session.isActive { session.lifts = FirstPlan.lifts }
                session.start()
            }
        case .comeback:
            let receipt = ComebackPreview(back)
            a.start = {
                guard !session.isActive else { return }
                let current = TrainingLog.isLapsed ? Lift.comeback : []
                guard !current.isEmpty, receipt == ComebackPreview(current) else {
                    Feel.play(.nope)
                    reloads += 1
                    comebackChanged = true
                    return
                }
                startedHere = .now
                Feel.play(.start)
                session.start(lifts: current, name: "Comeback", comeback: true)
            }
        default:
            a.start = {
                startedHere = .now
                Feel.play(.start)
                if let routine { session.start(lifts: routine.liftList, name: routine.name) }
                else if workout.items.isEmpty { session.startEmpty() }
                else { session.start(workout) }
            }
        }
        return a
    }

    // MARK: The tiles

    @ViewBuilder
    private func tilesSection(ctx: HomeContext, row: [HomeRowDay], numbers: Glance, m: BruutMetrics) -> some View {
        let layout = layoutStore.layout
        let daily = layout.shown.filter(\.daily)
        let glanceKinds = layout.shown.filter { !$0.daily && $0 != .last5 }
        let showsLast = layout.isShown(.last5)
        let large = type.isAccessibilitySize
        VStack(alignment: .leading, spacing: 0) {
            if !daily.isEmpty {
                if tileStyles.steps != .standard || tileStyles.water != .standard {
                    // A look picked in Steps or Water: the tiles as they were.
                    HomeTilePair(openSteps: { path.append(Route.steps) },
                                 openWater: { path.append(Route.water) },
                                 added: note, splash: true)
                        .padding(.top, m.gap + 6)
                    let others = daily.filter { $0 != .steps && $0 != .water }
                    if !others.isEmpty {
                        grid(others, ctx: ctx, row: row, numbers: numbers, m: m, large: large)
                            .padding(.top, m.gap)
                    }
                } else {
                    grid(daily, ctx: ctx, row: row, numbers: numbers, m: m, large: large)
                        .padding(.top, m.gap + 6)
                }
            }
            if !glanceKinds.isEmpty || showsLast {
                HStack(alignment: .firstTextBaseline) {
                    Text("This week")
                        .font(BruutFont.text(20, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button {
                        AppNavigator.shared.request = .progress
                    } label: {
                        HStack(spacing: 4) {
                            Text("Progress")
                            BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey2)
                        }
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("homeProgress")
                }
                .padding(.top, 28)
                if !glanceKinds.isEmpty {
                    grid(glanceKinds, ctx: ctx, row: row, numbers: numbers, m: m, large: large)
                        .padding(.top, 4)
                }
                if showsLast {
                    tile(.last5, ctx: ctx, row: row, numbers: numbers, m: m)
                        .padding(.top, m.gap)
                }
            }
        }
    }

    /// Tiles two by two, one column at the accessibility sizes.
    @ViewBuilder
    private func grid(_ kinds: [HomeTileKind], ctx: HomeContext, row: [HomeRowDay], numbers: Glance,
                      m: BruutMetrics, large: Bool) -> some View {
        let pairs: [[HomeTileKind]] = stride(from: 0, to: kinds.count, by: 2).map { Array(kinds[$0..<min($0 + 2, kinds.count)]) }
        VStack(spacing: m.gap) {
            ForEach(pairs, id: \.self) { pair in
                if large {
                    VStack(spacing: m.gap) {
                        ForEach(pair) { kind in tile(kind, ctx: ctx, row: row, numbers: numbers, m: m) }
                    }
                } else {
                    HStack(alignment: .top, spacing: m.gap) {
                        ForEach(pair) { kind in tile(kind, ctx: ctx, row: row, numbers: numbers, m: m) }
                        if pair.count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func tile(_ kind: HomeTileKind, ctx: HomeContext, row: [HomeRowDay], numbers: Glance, m: BruutMetrics) -> some View {
        switch kind {
        case .steps:
            HomeStepsGlance(m: m) { path.append(Route.steps) }
                .zoomSource(ZoomID.steps, in: stackZoom, cornerRadius: BruutRadius.card)
                .splashArrival(.steps)
        case .water:
            HomeWaterGlance(m: m, open: { path.append(Route.water) }, added: note)
                .zoomSource(ZoomID.water, in: stackZoom, cornerRadius: BruutRadius.card)
                .splashArrival(.water)
        case .volume:
            NavigationLink {
                TrainingWeeksPage(board: Dashboard(now: HomeDemo.now), time: false)
            } label: {
                HomeVolumeGlance(weeks: numbers.volume, now: ctx.now, m: m)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("homeVolume")
        case .week:
            Button { path.append(CalendarLink()) } label: {
                HomeWeekGlance(week: ctx.week, summary: TrainingLog.summary(now: ctx.now), m: m)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("homeWeekSets")
        case .bench:
            Button { path.append(Route.lift(MainLift.bench.exercise)) } label: {
                HomeBenchGlance(tile: MaxTileModel.current(now: ctx.now).first { $0.lift == .bench },
                                points: HomeBenchGlance.points(ctx.sets, lift: MainLift.bench.exercise), m: m)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("homeBench")
        case .supplements:
            Button { path.append(Route.supplements) } label: {
                HomeSupplementGlance(m: m)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("homeSupplements")
        case .bodyweight:
            Button { path.append(Route.body) } label: {
                HomeBodyGlance(m: m)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("homeBody")
        case .last5:
            let last = HomeLastWeeks.make(ctx, row: row)
            Button { path.append(CalendarLink()) } label: {
                HomeLastWeeks(weeks: last.weeks, workouts: last.workouts, records: last.records, m: m)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("homeLast5")
        }
    }

    // MARK: Shared words

    /// How tall the card may be (`HomeFirstScreen.bodyRange`): from its
    /// tightest to its natural height plus the room it may grow by.
    /// Onboarding's payoff sizes its card with this range.
    static func cardRange(_ card: HomeCardContent) -> ClosedRange<CGFloat> {
        let low = HomeCardMetrics.tightest(status: card.hasStatus)
            .height(rows: card.rows.count, status: card.hasStatus) { HomeCardMetrics.titleBlock(size: $0, lines: 1) }
        let high = HomeCardMetrics.natural(status: card.hasStatus)
            .height(rows: card.rows.count, status: card.hasStatus) { HomeCardMetrics.titleBlock(size: $0, lines: 1) }
            + HomeCardMetrics.extraRoom
        return low...max(low, high)
    }

    /// The muscles today's lifts work first: each lift's primary muscles.
    static func muscles(_ lifts: [Lift]) -> Set<Muscle> {
        muscles(names: lifts.map(\.name))
    }

    static func muscles(names: [String]) -> Set<Muscle> {
        Set(names.flatMap { MuscleTargets.of(lift: $0)?.primary ?? [] })
    }

    static func names(_ muscles: Set<Muscle>, limit: Int) -> String {
        sentence(Muscle.allCases.filter { muscles.contains($0) }.prefix(limit).map { $0 })
    }

    /// "Chest, front delts, triceps": the first name as it is, the rest
    /// in lower case.
    private static func sentence(_ muscles: [Muscle]) -> String {
        muscles.enumerated().map { i, m in i == 0 ? m.name : m.name.lowercased() }.joined(separator: ", ")
    }

    /// The plan's word: its short name ("Pull" for "Pull · deadlift"), or
    /// Workout for the unnamed plan.
    private func planWord(_ workout: TodayWorkout) -> String {
        workout.name == TodayPlan.defaultName ? "Workout" : HomeName.short(workout.name)
    }
}

/// The screenshot walk's Home, from launch arguments (UI tests only; never
/// in a real run): `-homeNow 2026-12-06T07:42` is the moment Home reads
/// (the greeting, the week, today's place in it), `-homeWeek x-x-x-p` the
/// week Monday first (x trained, p planned, - neither; the plan counts
/// only with a program picked), `-trainedToday` a saved workout (52 min,
/// 17,790 lb, 18 sets, done 8:31 AM) and `-trainedRecord` a record in it
/// (Barbell Row 160 × 8): the mockup's numbers.
enum HomeDemo {
    private static func argument(_ name: String) -> String? {
        guard Motion.uiTesting else { return nil }
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// Now, or the walk's moment.
    static var now: Date {
        guard let text = argument("-homeNow") else { return .now }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return f.date(from: text) ?? .now
    }

    /// The walk opens Home scrolled to the bottom, to show the glance.
    static var scrolled: Bool {
        Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-homeScrolled")
    }

    /// Opens Health halfway down (-homeMiddle), for the walk's look at the
    /// cards between its ends.
    static var middle: Bool {
        Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-homeMiddle")
    }

    /// The walk's week: the days trained and the plan.
    static var week: (trained: Set<Int>, plan: [Character])? {
        guard let text = argument("-homeWeek"), text.count == 7 else { return nil }
        let chars = Array(text.lowercased())
        let trained = Set(chars.indices.filter { chars[$0] == "x" })
        let plan: [Character] = chars.map { c -> Character in c == "-" ? "-" : "A" }
        return (trained, plan)
    }

    static func trained(name: String, now: Date) -> HomeTrained {
        let record = Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-trainedRecord")
        let finished = Calendar.current.date(bySettingHour: 8, minute: 31, second: 0, of: now)
        return HomeTrained(name: name, workouts: 1, minutes: 52, sets: 18, volume: 17_790,
                           records: record ? ["Barbell Row"] : [], finished: finished,
                           best: record ? HomeRecordSet(lift: "Barbell Row", weight: 160, reps: 8) : nil)
    }

    /// The walk's saved workout, lift by lift: today's plan done as planned
    /// (the demo log's own sets for today come later in the day).
    static func doneLifts(_ w: TodayWorkout) -> [TrainDoneLift] {
        let record = Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-trainedRecord")
        // The record is the day's first weighted lift, so the card's record
        // row names a lift in its own list.
        let best = w.items.firstIndex { $0.top > 0 }
        return w.items.enumerated().map { i, item in
            TrainDoneLift(name: item.lift.name, sets: item.sets.count, weight: item.top,
                          reps: item.topRow?.reps ?? item.lift.reps,
                          record: record && i == best, even: true)
        }
    }
}

// MARK: - Home pieces

/// Home's top row and the greeting's line under it (L4): the row at least
/// 44 tall, the line 8 under it. Home fills the row with the wordmark and
/// the avatar; onboarding fills it with its own controls (`ObTop`), so its
/// wordmark (step 1) and its payoff's card sit where Home's do.
struct HomeTopRow<Row: View>: View {
    /// Nil leaves the greeting's line out (onboarding's question steps).
    var greeting: String?
    /// The day at the line's right; nil leaves it out.
    var date: Date? = nil
    /// Home's: the line arrives as the launch splash ends.
    var splash = false
    @ViewBuilder var row: Row

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            row.frame(maxWidth: .infinity, minHeight: Space.minHit)
            if let greeting {
                HomeGreetingLine(greeting: greeting, date: date, identifier: splash ? "homeGreeting" : "obGreeting")
                    .splashArrival(splash ? .greeting : nil)
            }
        }
    }
}

/// BRUUT at the left of Home's top row, its box in from the gutter by
/// the shear's overhang so the B's foot is on the gutter. On Home the
/// launch splash's word lands exactly here (SplashStage), so it reports
/// the mark's own box, as drawn.
struct HomeWordmark: View {
    var splash = false

    var body: some View {
        let reports = splash
        BrandWordmark(height: HomeLook.wordmarkHeight, ink: Sprint.onRed)
            .fixedSize()
            .splashTarget { frame in
                if reports { SplashStage.shared.noteWordmark(frame) }
            }
            .splashArrival(reports ? .wordmark : nil)
            .padding(.leading, HomeLook.wordmarkFoot)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The room day one's button takes under the tiles, drawn as nothing: one
/// line in the button's face in a 56 pt pill (`HomePillStyle`). A screen
/// that lays out Home's first screen without the button (onboarding's
/// payoff) gives the card the same height with it.
struct HomeSlotSpace: View {
    var body: some View {
        Text("Start")
            .font(.system(.body, weight: .semibold))
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 56)
            .hidden()
            .accessibilityHidden(true)
    }
}

/// A section's caps label with an optional link at the trailing edge.
private struct SectionLabel<Trailing: View>: View {
    let text: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Caps(text: text)
            Spacer()
            trailing
        }
        .padding(.horizontal, 2)
    }
}

extension SectionLabel where Trailing == EmptyView {
    init(text: String) { self.init(text: text) { EmptyView() } }
}
