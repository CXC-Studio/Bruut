import SwiftUI

/// Home (build 30, "Refined"; build 32, "One screen"): the header with the
/// date and the program's week; the week strip, done in emerald and today in
/// white; the chosen day's card (the coach's line, a row a lift and the red
/// Start); steps, water and supplements, which open Health; then Coming up,
/// This week, which opens Progress, Your routines and Library
/// (`HomeSections`). The week's seven cards stand side by side and follow
/// the finger (`HomePager`). Every edge is on one margin and the
/// spaces come from one grid (`HomeGrid`). Every number is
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
    @AppStorage(SavedRoutines.key) private var routines = Data()
    @State private var preview: RoutineReference?
    @AppStorage("recapSeenWeek") private var recapSeen = 0
    /// The screen, safe areas included: it picks the sizes (`BruutMetrics`).
    @State private var screen = CGSize(width: 402, height: 874)
    @Environment(\.workoutZoom) private var workoutZoom
    @Environment(\.zoomNamespace) private var stackZoom
    @Environment(\.dynamicTypeSize) private var type

    /// Only the screenshot walk can request a rest-day preview.
    private var restRecommended: Bool { DayKind.isRest }

    /// Bumped by pull to refresh, so the log-based numbers are read again.
    @State private var reloads = 0
    @State private var comebackChanged = false

    // What the sections under the card open (build 32), and the notices.
    @State private var creating = false
    /// The screenshot walk's "editor" stage opens the plan's editor.
    @State private var editing = false
    @State private var quickLog = false
    @State private var emptyPage = false
    @State private var reorderFailed = false
    @State private var notices = TrainNoticeBoard.shared
    /// Goes up when Coming up shows a day: the card it is on is at the top.
    @State private var toTop = 0
    /// The week complete (S7), while it plays: today's tile fill, 0 to 1.
    @State private var weekFill: CGFloat?
    /// How tall the page shows: `foldTop` is read again when it changes.
    @State private var pageHeight: CGFloat = 0
    @Environment(\.navRoom) private var navRoom
    @Environment(\.tabShown) private var tabShown

    private static let pageTop: CGFloat = 4

    /// The nav's top edge in the page's column; nil with no nav.
    private var foldTop: CGFloat? {
        let shown = pageHeight
        guard navRoom > 0 else { return nil }
        if let top = NavFold.windowNavTop() { return top - Self.pageTop }
        return shown > 0 ? shown - BottomNav.floating(workout: false) - Self.pageTop : nil
    }

    /// Only refresh the readings used on Home.
    private func reload() async {
        await StepsStore.shared.refresh()
        WaterStore.shared.refreshDay()
        notices.read()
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
    /// from the log, the days planned from the program you picked, today and
    /// the same target as Progress.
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
        return HomeWeek.make(trained: days, plan: plan, today: today, target: Self.weekTarget(now: now, program: program))
    }

    static func weekTarget(now: Date) -> Int {
        TrainingLog.summary(now: now).current?.target ?? TrainingLog.target
    }

    /// Build 29: on a program, the week counts the program's own training
    /// days (a six-day program is "3 of 6", never "3 of 4"); with none,
    /// your weekly target.
    static func weekTarget(now: Date, program: String) -> Int {
        ProgramRun.trainingDays(program) ?? weekTarget(now: now)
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
        let active = today == .underWay && session.finishedAt == nil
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

    @State private var picked = HomeDemo.day
    /// The date `picked` was chosen on, and Home was last seen on: another
    /// week's Friday is another day (`newDay`).
    @State private var seenOn = HomeDemo.now
    /// Where the day cards are under the finger. The body never reads what a
    /// swipe changes in it (`HomePager`).
    @State private var pager = HomePager(day: HomeDemo.day ?? HomeWeek.dayIndex(HomeDemo.now, calendar: TrainingLog.calendar))
    @Environment(\.scenePhase) private var scenePhase
    @State private var why: HomeWhy?
    @State private var visit: Date?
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

    /// The day the program's plan begins to count; nil under the walk's own
    /// week (-homeWeek), whose earlier days are drawn as given.
    private func planStart() -> Date? {
        HomeDemo.week == nil ? ProgramRun.activeSince(program) : nil
    }

    /// Everything Home reads for a pass. `base` is today's workout as the
    /// session has it.
    private func context(_ base: TodayWorkout) -> HomeContext {
        let now = HomeDemo.now
        let cal = TrainingLog.calendar
        // Use the same verified history as Progress. The simulator fixture
        // has workout receipts but LiftHistory.all is intentionally empty.
        let sets = PlateWall.currentSets(now: now)
        let done = trained(now: now, sets: sets)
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
        let plan = weekPlan()
        let trainedSet = Set(thisWeek.days.filter { $0.kind == .trained }.map(\.index))
        return HomeContext(now: now, cal: cal, weekStart: HomeGlance.weekStart(now, calendar: cal), today: thisWeek.today,
                           logs: logs, sets: sets, plates: PlateWall.current(now: now), week: thisWeek, plan: plan,
                           state: today, done: done,
                           workout: workout, routine: routine, back: back,
                           trainDays: TrainDays.make(trained: trainedSet, plan: plan, today: thisWeek.today,
                                                     state: TrainToday.from(today)),
                           firstDone: firstDone, planStart: planStart())
    }

    var body: some View {
        let _ = reloads
        let _ = session.historyRevision
        let _ = routines
        let _ = program
        // Today's workout, the one Start opens.
        let base = session.today
        let ctx = context(base)
        let numbers = glance(now: ctx.now, done: ctx.done, sets: ctx.sets, today: ctx.state, workout: ctx.workout)
        let page = self.page(ctx, base: base, glance: numbers)
        ScrollView {
            // Each section rests readable above the nav, or wholly under it.
            NavFoldStack(navTop: foldTop, solid: NavEdgeFade.solid) {
                ForEach(page.parts) { part($0, page) }
            }
            .environment(\.trnMetrics, TrnMetrics(m: page.m))
            .environment(\.rowGround, BruutColor.homePage)
            .padding(.top, Self.pageTop)
            .clearsNav()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { pageHeight = $0 }
        .scrollIndicators(.hidden)
        .tabTop(.home, ask: toTop)
        .navigationDestination(item: $preview) { ref in
            if let routine = SavedRoutines.resolve(ref) {
                LibraryWorkout(title: routine.name, routine: routine)
            } else {
                PlansView()
            }
        }
        .navigationDestination(item: $visit) { date in TrainingVisitPage(date: date) }
        // What the sections under the card open.
        .navigationDestination(isPresented: $creating) { PlanEditorSheet(newPlan: true) }
        .navigationDestination(isPresented: $editing) { PlanEditorSheet() }
        .navigationDestination(isPresented: $emptyPage) { TrnEmptyWorkout() }
        .navigationDestination(for: TrainNotice.self) { n in TrainNoticePage(notice: n, path: $path) }
        .sheet(isPresented: $quickLog) { ManualTrainingView() }
        .alert("Couldn’t reorder routines", isPresented: $reorderFailed) { Button("Close", role: .cancel) {} }
        // The screenshot walk's looks under the card (-homeScrolled,
        // -homeMiddle).
        .defaultScrollAnchor(HomeDemo.scrolled ? .bottom : HomeDemo.middle ? .center : nil)
        .bruutRefresh { await reload() }
        .alert("Workout updated", isPresented: $comebackChanged) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your plan or equipment changed. Check today’s workout before starting.")
        }
        .sheet(item: $why) { HomeWhySheet(lines: $0.lines) }
        // The splash lands on Home; with no wordmark here it cross-fades.
        .onChange(of: SplashHome(day: ctx.state, week: ctx.week, rest: ctx.state == .rest), initial: true) { _, state in
            SplashStage.shared.noteHome(state)
        }
        // Another tab and back: Home opens on today.
        .onChange(of: tops.home) { _, _ in picked = nil }
        // Midnight, a new time zone, or back from the background on a later
        // day.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in newDay() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { newDay() } }
        .onGeometryChange(for: CGSize.self) { proxy in
            CGSize(width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                   height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom)
        } action: { size in
            screen = size
        }
        .statusFade(BruutColor.homePage, tab: true)
        .bruutBackground(BruutColor.homePage)
        .fullScreenCover(isPresented: Binding(get: { session.showsRecap }, set: { session.showsRecap = $0 }), onDismiss: {
            recapSeen = TrainingLog.calendar.component(.weekOfYear, from: .now)
        }) {
            RecapView(recap: TrainingLog.recap())
        }
        // Content is local, so there's nothing to wait for: the blocks rise
        // in on first appear, with no placeholder pause.
        .onAppear {
            shown = true
            notices.read()
            if ScreenStage.screen == "editor" { editing = true }
        }
        // Home is alive from launch: what changed under the logger or behind
        // another tab is read when it shows again.
        .onChange(of: stage) { _, now in if now.seen { notices.read() } }
        // The shell's foot takes Home's grey only under Home's own page.
        .onChange(of: pushed || editing, initial: true) { _, away in HomeFront.shared.atRoot = !away }
        .task(id: stage) { await weekMoment() }
    }

    // MARK: The parts

    /// What the parts are drawn from, read once a pass.
    private struct Page {
        let ctx: HomeContext
        let m: BruutMetrics
        let grid: HomeGrid
        let glance: Glance
        let row: [HomeRowDay]
        let shownDay: Int
        let mode: HomePagerRules.Mode
        /// The day cards by their day: all seven side by side, or the chosen
        /// day's alone where nothing swipes.
        let cards: [Int: HomeCardModel]
        /// Today is a day with no program: its card offers what the sections
        /// would.
        let free: Bool
        let oneLine: Bool
        let coming: [TrnComing]
        let notice: TrainNotice?
        /// The program's name, nil with none.
        let program: String?
        let parts: [HomePart]
    }

    private func page(_ ctx: HomeContext, base: TodayWorkout, glance: Glance) -> Page {
        let row = HomeBuild.row(ctx, session: session)
        let shownDay = HomePagerRules.shown(picked: picked, on: seenOn, now: ctx.now, today: ctx.today, calendar: ctx.cal)
        let mode = HomePagerRules.mode(active: session.isActive, reduceMotion: reduceMotion)
        let free = HomeBuild.isFreeDay(ctx)
        let todays = free ? HomeBuild.freeCard() : HomeBuild.day(ctx.today, ctx, session: session)
        var cards = [ctx.today: todays]
        for i in mode == .pages ? Array(HomePagerRules.days) : [shownDay] where i != ctx.today {
            cards[i] = otherCard(i, ctx, row)
        }
        let coming = ctx.comingUp(skipping: HomeSections.comingSkips(ctx.state))
        let notice = notices.current(active: session.isActive, waves: base.isWaves)
        return Page(ctx: ctx, m: BruutMetrics.pick(height: screen.height), grid: HomeGrid.pick(height: screen.height),
                    glance: glance, row: row, shownDay: shownDay, mode: mode, cards: cards, free: free,
                    oneLine: HomeSections.oneLine(todays, state: ctx.state), coming: coming, notice: notice,
                    program: base.program.flatMap { $0.isEmpty ? nil : $0 },
                    parts: HomeSections.parts(active: session.isActive, coming: !coming.isEmpty, notice: notice != nil,
                                              free: free))
    }

    /// A day's card that isn't today's, with its key.
    private func otherCard(_ i: Int, _ ctx: HomeContext, _ row: [HomeRowDay]) -> HomeCardModel {
        HomeCardRules.keyed(HomeBuild.day(i, ctx, session: session), day: row[i], active: session.isActive)
    }

    @ViewBuilder
    private func part(_ part: HomePart, _ p: Page) -> some View {
        let grid = p.grid
        let m = p.m
        let factor = HomeType.factor(type)
        let lead = TrnMetrics(m: m).sectionTop
        switch part {
        case .header:
            HomeHeader(title: p.ctx.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()),
                       line: HomeHeaderLine.make(program: p.program, week: p.ctx.workout.weekText,
                                                 greeting: Self.greeting(p.ctx.now, name: name)), m: m,
                       openProgram: { openProgram(p.program) })
                .padding(.horizontal, m.gutter)
                .rise(0, $shown)
        case .strip:
            TrnDayStrip(days: p.row, selected: p.shownDay, m: m, fill: weekFill, stripID: "homeWeek",
                        behind: BruutColor.homePage, coming: BruutColor.homeTile, capped: true, splash: true) { i in
                select(i, today: p.ctx.today)
            }
            // The white edge goes to the day a swipe settled on.
            .animation(Motion.animation(Motion.change, reduceMotion: reduceMotion), value: p.shownDay)
            .padding(.horizontal, m.gutter)
            .padding(.top, grid.strip)
            .rise(0, $shown)
        case .card:
            dayCards(p)
        case .numbers:
            HomeQuietLine(grid: grid, oneLine: p.oneLine) { AppNavigator.shared.request = .healthHub }
                .padding(.horizontal, m.gutter)
                .padding(.top, grid.section)
                .rise(2, $shown)
                .navFold(HomeRests.numbers(grid, oneLine: p.oneLine, factor: factor, large: type.isAccessibilitySize))
        case .comingUp:
            TrnComingUp(next: p.coming, linked: p.program != nil, openProgram: { openProgram(p.program) },
                        openDay: { i in
                            select(i, today: p.ctx.today)
                            toTop += 1
                        })
                .rise(3, $shown)
                .navFold(TrnFold.rest(lead: lead, factor: factor))
        case .notice:
            if let n = p.notice {
                TrainNoticeRow(notice: n) { path.append(n) }
                    .rise(3, $shown)
                    .navFold(HomeRests.notice(factor: factor))
            }
        case .thisWeek:
            HomeWeekRow(grid: grid, volume: p.glance.volume.last ?? 0, done: p.ctx.week.done, target: p.ctx.week.target) {
                AppNavigator.shared.request = .progress
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, lead)
            .rise(3, $shown)
            .navFold(HomeRests.thisWeek(grid, lead: lead, factor: factor))
        case .routines:
            TrnRoutines(plans: SavedRoutines.shown, hasLogs: !p.ctx.logs.isEmpty,
                        openAll: { path.append(Route.plans) }, open: { preview = $0.reference },
                        create: { creating = true }, moved: { reorderFailed = !$0 })
                .rise(3, $shown)
                .navFold(TrnFold.rest(lead: lead, factor: factor))
        case .library:
            TrnLibrary(rows: TrnLibraryRow.shown(ready: !session.isActive, offered: p.free),
                       headed: !p.free, open: openLibrary)
                .padding(.top, p.free ? grid.rule : 0)
                .rise(3, $shown)
                .navFold(p.free ? HomeRests.bareLibrary(grid, row: TrnMetrics(m: m).row1, factor: factor)
                         : TrnFold.rest(lead: lead, factor: factor))
        }
    }

    /// The week's day cards, or the chosen day's alone (`HomePagerRules.Mode`).
    /// What happens once, happens here: the rise, the splash's arrival and the
    /// haptic of a workout that started elsewhere. A stack and not a `Group`,
    /// so all that outlives the change from the one to the other.
    private func dayCards(_ p: Page) -> some View {
        ZStack(alignment: .top) {
            if p.mode == .pages {
                HomeCardPager(pager: pager, day: p.shownDay, gutter: p.m.gutter,
                              landed: { landed(on: $0, today: p.ctx.today) }) { i in dayCard(i, p) }
            } else {
                HomeStillCard(pager: pager, day: p.shownDay, gutter: p.m.gutter, swipes: p.mode == .still,
                              turned: { select($0, today: p.ctx.today) }) { dayCard(p.shownDay, p) }
            }
        }
        .splashArrival(.card)
        .padding(.top, p.grid.section)
        .rise(1, $shown)
        .onChange(of: session.isActive) { _, active in
            guard active else { return }
            // Start's own haptic has already played.
            if let startedHere, Date.now.timeIntervalSince(startedHere) < 2 { return }
            Feel.entered()
        }
        .modifier(HomePagerFold(pager: pager))
    }

    @ViewBuilder
    private func dayCard(_ i: Int, _ p: Page) -> some View {
        if let card = p.cards[i] {
            // Train now starts a workout too, so the logger grows out of it.
            let isToday = i == p.ctx.today
            HomeDayCard(model: card, m: p.m, grid: p.grid, actions: actions(p, card, on: i),
                        zoom: isToday || card.trainsNow ? workoutZoom : nil, pen: isToday, day: i, front: i == p.shownDay,
                        pager: p.mode == .pages ? pager : nil, focus: pager, covered: session.showsLogger)
        }
    }

    // MARK: What the sections open

    private func openProgram(_ name: String?) {
        Feel.selection()
        path.append(HomeSections.program(name))
    }

    private func openLibrary(_ row: TrnLibraryRow) {
        switch row {
        case .programs: path.append(Route.programs)
        case .exercises: path.append(Route.library(dumbbells: false))
        case .empty: emptyPage = true
        case .quickLog: quickLog = true
        }
    }

    // MARK: The week complete

    /// A page is open over Home on its own stack.
    private var pushed: Bool { !path.isEmpty || preview != nil || visit != nil || creating || emptyPage }

    /// What is over Home now: while something is, the moment waits.
    private var stage: TrnWeekFill.Stage {
        TrnWeekFill.Stage(tabShown: tabShown,
                          covered: session.showsDone || session.showsLogger || pushed || SplashStage.shared.live,
                          revision: session.historyRevision)
    }

    /// S7, once a week: the first time Home is seen after the workout that
    /// completes the program's week, today's tile fills from its foot, then
    /// Full.
    private func weekMoment() async {
        guard stage.seen, !Motion.uiTesting else { return }
        let ctx = context(session.today)
        // The program's real training days (a six-day program is "of 6").
        let planned = ProgramRun.trainingDays(program) ?? ctx.plan.map { ProgramRun.trainingDays(in: $0) } ?? 0
        guard TrnWeekFill.due(planned: planned, done: ctx.week.done,
                              todayDone: HomeBuild.row(ctx, session: session)[safe: ctx.today]?.look == .done,
                              weekStart: ctx.weekStart, played: TrnWeekFill.played) else { return }
        weekFill = 0
        try? await Task.sleep(for: .milliseconds(300))
        // Left before it began: it plays the next time Home is seen.
        guard !Task.isCancelled else { weekFill = nil; return }
        TrnWeekFill.markPlayed(ctx.weekStart)
        withAnimation(BruutSpring.pick(BruutSpring.fill, reduceMotion: reduceMotion)) { weekFill = 1 }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { weekFill = nil; return }
        Feel.play(.full)
        try? await Task.sleep(for: .milliseconds(400))
        weekFill = nil
    }

    // MARK: Header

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

    /// A tap on a day slides its card in, however far it is, and marks its
    /// tile at once; today's tile goes back to today. The newest tap wins:
    /// each one sends the cards on from wherever they are.
    private func select(_ index: Int, today: Int) {
        let next: Int? = index == today ? nil : index
        guard next != picked || !pager.rests(on: index) else { return }
        if next != picked { Feel.selection() }
        seenOn = HomeDemo.now
        withAnimation(BruutSpring.pick(BruutSpring.page, reduceMotion: reduceMotion)) {
            pager.turn(to: index)
            picked = next
        }
    }

    /// A swipe came to rest. One that sprang back changes nothing.
    private func landed(on index: Int, today: Int) {
        let next: Int? = index == today ? nil : index
        guard next != picked else { return }
        Feel.selection()
        seenOn = HomeDemo.now
        picked = next
    }

    /// VoiceOver's flick on the title: one day on or back, said once, with
    /// the focus on that day's title.
    private func turnDay(from i: Int, on: Bool, _ p: Page) {
        guard let next = HomePagerRules.adjusted(i, on: on) else {
            return AccessibilityNotification.Announcement(HomePagerWords.end(last: on)).post()
        }
        select(next, today: p.ctx.today)
        pager.spoken = next
        let card = p.cards[next] ?? otherCard(next, p.ctx, p.row)
        AccessibilityNotification.Announcement(HomePagerWords.turned(to: p.row[next], card)).post()
    }

    /// The date changed since Home was last seen: it opens on the new today.
    private func newDay() {
        let now = HomeDemo.now
        guard HomePagerRules.isNewDay(seenOn, now, TrainingLog.calendar) else { return }
        seenOn = now
        picked = nil
    }

    // MARK: The card's controls

    /// What the keys of day `i`'s card do.
    private func actions(_ p: Page, _ card: HomeCardModel, on i: Int) -> HomeCardActions {
        var a = keys(p, card).unless(swiping: { pager.takesPress() })
        if p.mode != .locked { a.turnDay = { turnDay(from: i, on: $0, p) } }
        return a
    }

    private func keys(_ p: Page, _ card: HomeCardModel) -> HomeCardActions {
        let today = p.ctx.state
        let workout = p.ctx.workout
        let routine = p.ctx.routine
        let back = p.ctx.back
        let program = p.program
        var a = HomeCardActions()
        let opens = card.opens
        let path = $path
        a.openTitle = {
            switch opens {
            case .nothing: break
            case .workout:
                if let routine { preview = routine.reference } else { path.wrappedValue.append(Route.workout) }
            case .logger:
                if session.isActive { session.showsLogger = true }
            case .calendar:
                path.wrappedValue.append(CalendarLink())
            case .visit(let date):
                visit = date
            }
        }
        a.resume = {
            Feel.selection()
            session.showsLogger = true
        }
        a.anyway = {
            startedHere = .now
            Feel.play(.start)
            session.start(workout)
        }
        a.openRecords = { path.wrappedValue.append(Route.records) }
        a.pickProgram = {
            Feel.selection()
            path.wrappedValue.append(Route.programs)
        }
        a.openRoutines = {
            Feel.selection()
            path.wrappedValue.append(Route.plans)
        }
        a.quickLog = {
            Feel.selection()
            quickLog = true
        }
        a.trainNow = {
            startedHere = .now
            Feel.play(.start)
            session.start(session.today)
        }
        a.openProgram = { openProgram(program) }
        a.openNext = { i in select(i, today: HomeWeek.dayIndex(HomeDemo.now, calendar: TrainingLog.calendar)) }
        let lines = card.why
        a.why = {
            Feel.selection()
            why = HomeWhy(lines: lines)
        }
        if HomeSections.picksLiftsFirst(card) {
            // No program: an empty workout, its lifts picked first.
            a.start = {
                Feel.selection()
                emptyPage = true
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

    /// Opens Home or Health halfway down (-homeMiddle), for the walk's look
    /// at what is between its ends.
    static var middle: Bool {
        Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-homeMiddle")
    }

    /// The day on Home's card (-homeDay 4 is Friday), as a tap on the strip
    /// puts it there; nil is today.
    static var day: Int? {
        argument("-homeDay").flatMap { Int($0) }.flatMap { (0..<7).contains($0) ? $0 : nil }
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
