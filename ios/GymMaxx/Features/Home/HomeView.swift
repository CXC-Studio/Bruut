import SwiftUI

/// Home (nav-30, mockups/nav-iter/nav-30-spec.md; DESIGN.md "Home"): a flat
/// near-black page. The red B mark and the avatar, the greeting and the
/// date, this week as a strip of squares with today in glass, then today's
/// workout in the open: the eyebrow in plain words, the name big and
/// stacked, the muscles and the facts over the dot body with today's
/// muscles lit, and the red Start. Under it Steps and Water as two rows,
/// then the glance: Volume and This week, then the last five weeks. Every
/// number is from your own log, your program and Apple Health; the
/// screenshot walk gets its states from its seeded log and its launch
/// arguments (`HomeDemo`).
struct HomeView: View {
    @Environment(WorkoutSession.self) private var session
    /// Under the launch splash Home is already in place: the splash brings
    /// its pieces in (splashArrival), so they don't also rise.
    @State private var shown = Motion.uiTesting || SplashStage.shared.live
    @Binding var path: NavigationPath
    @AppStorage("firstWorkoutDone") private var firstDone = true
    @AppStorage("userName") private var name = ""
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @State private var recovery = Recovery.shared
    @AppStorage("recapSeenWeek") private var recapSeen = 0
    /// The screen, safe areas included: it picks the sizes (`HomeTier`).
    @State private var screen = CGSize(width: 402, height: 874)
    @Environment(\.workoutZoom) private var workoutZoom
    @Environment(\.dynamicTypeSize) private var type

    /// Readiness says rest: Back off (under 50), or forced for screenshots.
    /// No readiness never means rest.
    private var restRecommended: (readiness: Int, sleep: Double)? {
        if Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-restDay") { return (41, 5.2) }
        guard let today = recovery.today, today.band == .backOff, let last = recovery.lastNight else { return nil }
        return (today.score, last.sleep)
    }

    /// Monday and Tuesday, until you've opened it.
    private var showsRecapCard: Bool {
        if Motion.uiTesting { return true }
        let cal = TrainingLog.calendar
        let weekday = cal.component(.weekday, from: .now)
        return (weekday == 2 || weekday == 3) && recapSeen != cal.component(.weekOfYear, from: .now) && TrainingLog.recap().sessions > 0
    }

    /// Bumped by pull to refresh, so the log-based numbers are read again.
    @State private var reloads = 0

    /// Pull to refresh: everything Home shows, read again. Readiness and the
    /// day's numbers from Apple Health, water's day, and the training log.
    private func reload() async {
        await recovery.refresh()
        await StepsStore.shared.refresh()
        await BodyNumbers.shared.refresh()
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
        return HomeTrained.today(logs: TrainingLog.logs, sets: sets, now: now, calendar: TrainingLog.calendar)
    }

    /// This week for the eyebrow's count and the splash: the days trained
    /// from the log, the days planned from the program you picked (Train's
    /// week), today, and the week's target (Train's and Progress's, lowered
    /// by rest days readiness asked for).
    private func week(now: Date, trainedToday: Bool) -> HomeWeek {
        let cal = TrainingLog.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        let today = HomeWeek.dayIndex(now, calendar: cal)
        var plan: [Character]? = TrainingProgram.named(program).map { Array($0.week) }
        var days: Set<Int>
        if let demo = HomeDemo.week {
            // The screenshot walk's week (-homeWeek), UI tests only.
            days = demo.trained
            if plan != nil { plan = demo.plan }
        } else {
            days = Set(TrainingLog.logs.filter { $0.date >= start && $0.date <= now }
                .compactMap { cal.dateComponents([.day], from: start, to: cal.startOfDay(for: $0.date)).day })
            // The walk's "not trained yet" leaves today's demo workout out.
            if Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-untrainedToday") { days.remove(today) }
        }
        if trainedToday { days.insert(today) }
        return HomeWeek.make(trained: days, plan: plan, today: today, target: Self.weekTarget(now: now))
    }

    /// This week's target: Train's and Progress's, lowered by the rest
    /// days readiness asked for. Onboarding's payoff reads the same.
    static func weekTarget(now: Date) -> Int {
        TrainingLog.summary(now: now).current?.target ?? TrainingLog.target
    }

    /// The deload band follows today's workout: a lighter week of the
    /// program you're on, only on its day.
    private func day(_ trained: HomeTrained?, _ workout: TodayWorkout, week: HomeWeek) -> HomeDay {
        HomeDay.resolve(firstDone: firstDone, active: session.isActive, trainedToday: trained != nil,
                        recordToday: !(trained?.records.isEmpty ?? true), lapsed: TrainingLog.isLapsed,
                        restRecommended: restRecommended != nil, deload: workout.deload,
                        restPlanned: week.restsToday)
    }

    // MARK: The glance, from the log

    /// The strip's, the tiles' and the calendar card's numbers.
    private struct Glance {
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
        let logs = TrainingLog.logs
        let start = HomeGlance.weekStart(now, calendar: cal)

        var days = logs.map(\.date).filter { $0 <= now }
        if let demo = HomeDemo.week {
            days.removeAll { $0 >= start }
            days += demo.trained.sorted().compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        }
        days.removeAll { cal.isDate($0, inSameDayAs: now) }
        if done != nil { days.append(now) }
        let joined = days.min()

        var volumes = logs.filter { !cal.isDate($0.date, inSameDayAs: now) }.map { (date: $0.date, volume: $0.volume) }
        if let done { volumes.append((date: now, volume: done.volume)) }
        let volume = HomeGlance.volumeWeeks(volumes, now: now, calendar: cal).map { Units.whole($0) }

        var starts = sets.map(\.date).filter { !cal.isDate($0, inSameDayAs: now) }
        if let done { starts += Array(repeating: now, count: done.sets) }
        let perDay = HomeGlance.setsByDay(starts, now: now, calendar: cal)
        let todayIndex = HomeWeek.dayIndex(now, calendar: cal)
        let bars: [HomeWeekBar] = (0..<7).map { i in
            var count = perDay[i]
            let kind: HomeWeekBar.Kind
            if count > 0 {
                kind = .trained
            } else if i == todayIndex, today == .rest {
                kind = .rest
            } else if i == todayIndex, done == nil, workout.setCount > 0 {
                kind = .planned
                count = workout.setCount
            } else {
                kind = .none
            }
            return HomeWeekBar(index: i, letter: HomeGlance.letters[i], sets: count, kind: kind, isToday: i == todayIndex)
        }
        let line = HomeGlance.setsLine(this: perDay.reduce(0, +),
                                       last: HomeGlance.setsLastWeek(starts, now: now, calendar: cal),
                                       firstWeek: !starts.contains { $0 < start })

        var records = logs.filter { !$0.records.isEmpty && !cal.isDate($0.date, inSameDayAs: now) }.map(\.date)
        if let done, !done.records.isEmpty { records.append(now) }
        let planned: Set<Int> = TrainingProgram.named(program).map { p in
            Set(Array(p.week).enumerated().filter { $0.element != "-" }.map(\.offset))
        } ?? []
        let month = HomeGlance.month(trained: days, records: records, planned: planned, joined: joined, now: now, calendar: cal)
        return Glance(strip: HomeGlance.strip(trained: days, joined: joined, now: now, calendar: cal),
                      volume: volume, bars: bars, setsLine: line, month: month, none: days.isEmpty)
    }

    // MARK: Page

    var body: some View {
        let _ = reloads
        let _ = program
        let now = HomeDemo.now
        let sets = LiftHistory.all
        let done = trained(now: now, sets: sets)
        // Today's workout, the one Start opens: Train shows the same.
        let workout = session.today
        let thisWeek = week(now: now, trainedToday: done != nil)
        let today = day(done, workout, week: thisWeek)
        let block = hero(today, trained: done, workout: workout, week: thisWeek, now: now)
        let numbers = glance(now: now, done: done, sets: sets, today: today, workout: workout)
        let tier = HomeTier.pick(width: screen.width, height: screen.height)
        let rest = today == .rest
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(now)
                    .rise(0, $shown)

                strip(numbers.strip, today: today, week: thisWeek)
                    .padding(.top, 19)
                    .rise(0, $shown)

                heroBlock(block, tier: tier)
                    .padding(.top, tier.stripGap)
                    .rise(1, $shown)
                    .onChange(of: session.isActive) { _, active in
                        if active { Feel.entered() }
                    }

                // Steps and Water: two open rows between hairlines.
                VStack(spacing: 0) {
                    HomeRule()
                    HomeStepsRow { path.append(Route.steps) }
                        .splashArrival(.steps)
                    HomeRule()
                    HomeWaterRow(open: { path.append(Route.water) }, added: note)
                        .splashArrival(.water)
                    HomeRule()
                }
                .padding(.top, hasSlot(block) ? tier.rowsGap : 20)
                .rise(2, $shown)

                tiles(numbers, tier: tier)
                    .padding(.top, tier.tilesGap)
                    .rise(3, $shown)

                HomeMonthCard(month: numbers.month, target: thisWeek.target, empty: numbers.none) {
                    path.append(CalendarLink())
                }
                .padding(.top, 14)
                .rise(3, $shown)

                if firstDone, showsRecapCard {
                    RecapCard(recap: TrainingLog.recap()) { session.showsRecap = true }
                        .padding(.top, 14)
                        .rise(4, $shown)
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, 4)
            // 20 clear above the nav (and the workout bar): the floating
            // chrome is the scroll view's bottom safe area.
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        // The screenshot walk's look at the glance (-homeScrolled).
        .defaultScrollAnchor(HomeDemo.scrolled ? .bottom : nil)
        .bruutRefresh { await reload() }
        // The splash lands on Home; with no wordmark here it cross-fades.
        .onChange(of: SplashHome(day: today, week: thisWeek, rest: rest), initial: true) { _, state in
            SplashStage.shared.noteHome(state)
        }
        .onGeometryChange(for: CGSize.self) { proxy in
            CGSize(width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                   height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom)
        } action: { size in
            screen = size
        }
        // The page's colour over what scrolls under the nav and the bar.
        .overlay { HomeChromeFade(tier: tier, workout: session.isActive) }
        .statusFade(HomeOpen.page)
        .bruutBackground(HomeOpen.page)
        .fullScreenCover(isPresented: Binding(get: { session.showsRecap }, set: { session.showsRecap = $0 }), onDismiss: {
            recapSeen = TrainingLog.calendar.component(.weekOfYear, from: .now)
        }) {
            RecapView(recap: TrainingLog.recap())
        }
        // A drink added from the water row: "Added 12 oz · Undo" for 5 s.
        .overlay(alignment: .bottom) {
            if let toast {
                UndoToast(message: toast) {
                    _ = WaterMoments.shared.perform { WaterStore.shared.undo() }
                    withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { self.toast = nil }
                }
                .padding(.bottom, 96)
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
            if block.notesRest { TrainingLog.noteRecommendedRest() }
        }
    }

    @State private var toast: String?
    @State private var toastToken = 0

    /// Shows what the water row added, with Undo.
    private func note(_ message: String) {
        withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { toast = message }
        toastToken += 1
    }

    // MARK: Header

    /// The red B mark on the gutter and the avatar that opens Profile; under
    /// them the greeting and the date. The calendar lives on Progress.
    private func header(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                HomeBMark()
                Spacer(minLength: Space.g3)
                ProfileButton(size: 36)
                    .splashArrival(.avatar)
            }
            .frame(minHeight: Space.minHit)
            HomeOpenGreeting(greeting: Self.greeting(now, name: name), date: now)
                .padding(.top, 7)
                .splashArrival(.greeting)
        }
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

    // MARK: This week

    private func strip(_ days: [HomeStripDay], today: HomeDay, week: HomeWeek) -> some View {
        let mark: HomeTodayMark
        switch today {
        case .trained: mark = .done
        case .rest: mark = .rest
        default: mark = .train
        }
        let said = days.map { d -> String in
            let state: String
            switch d.kind {
            case .trained: state = "trained"
            case .none: state = d.isToday ? "today" : "no workout"
            case .before: state = "before your first workout"
            }
            return "\(HomeWeek.names[d.index % 7]) \(state)"
        }
        let count = week.target > 0 ? "\(week.done) of \(week.target) workouts" : "\(week.done) workouts"
        return HomeOpenStrip(days: days, mark: mark, summary: "\(count). " + said.joined(separator: ", ")) {
            path.append(CalendarLink())
        }
    }

    // MARK: Today

    /// The dot body behind the hero's words.
    private struct Figure {
        var side: MuscleSide
        var lit: Set<Muscle>
        var region: HalftoneRegion
        var ink: Color
    }

    /// Today, whatever the day's state: the words, the figure, and what
    /// sits in the slot under them (`HomeSlot`).
    private struct Hero {
        var eyebrow: String
        /// Today's workout is saved: the eyebrow is green with the check.
        var done = false
        var name: String
        /// The muscles line: its lead in white, the rest in grey ("Pull"
        /// and " tomorrow").
        var lead: String
        var trail = ""
        var facts: String
        var slot: HomeSlot
        var button = ""
        var buttonID = "startWorkout"
        /// The record slot, once today set one.
        var record: HomeRecordSet? = nil
        var notesRest = false
        var heroID = "todayHero"
        var figure: Figure? = nil
        /// A tap on the words: today's workout (nil: nothing).
        var open: (() -> Void)? = nil
        var action: () -> Void = {}
    }

    private func hero(_ today: HomeDay, trained: HomeTrained?, workout: TodayWorkout, week: HomeWeek, now: Date) -> Hero {
        let lifts = workout.items.map(\.shown)
        let slot = HomeSlot.pick(today)
        let eyebrow = HomeCardWords.eyebrow(today, week: week, trainedToday: trained != nil,
                                            doneAt: trained?.finished.map { $0.formatted(date: .omitted, time: .shortened) },
                                            daysOff: TrainingLog.daysSinceLast(now: now))
        let word = planWord(workout)
        let path = $path
        let openWorkout: () -> Void = { path.wrappedValue.append(Route.workout) }
        switch today {
        case .dayOne:
            // The plan onboarding picked; "Pick a program" lives on Train.
            return Hero(eyebrow: HomeHeroWords.dayOneEyebrow, name: word, lead: Self.groups(lifts),
                        facts: HomeHeroWords.dayOne(exercises: lifts.count), slot: slot,
                        button: "Start \(word)", buttonID: "dayOneStart",
                        figure: Self.figure(Self.muscles(lifts), ink: HomeOpen.red), open: openWorkout,
                        action: {
                            // Outside UI tests the onboarding plan is already
                            // today's plan, saved, so it survives a relaunch.
                            if Motion.uiTesting, !FirstPlan.lifts.isEmpty, !session.isActive { session.lifts = FirstPlan.lifts }
                            session.start()
                        })
        case .underWay:
            // No slot: the workout bar over the nav is the way back in.
            let title = session.title == TodayPlan.defaultName ? "Workout" : HomeName.short(session.title)
            let finished = session.lifts.filter { lift in
                let entries = session.sets[lift.id] ?? []
                return !entries.isEmpty && entries.allSatisfy(\.done)
            }.count
            let n = session.setsDone
            let facts = session.isEmptyWorkout ? "\(n) \(n == 1 ? "set" : "sets") done"
                : HomeHeroWords.underWay(done: finished, total: session.lifts.count)
            return Hero(eyebrow: eyebrow, name: title, lead: Self.groups(session.lifts), facts: facts, slot: .empty,
                        figure: Self.figure(Self.muscles(session.lifts), ink: HomeOpen.red),
                        open: { session.start() })
        case .trained:
            let t = trained
            let title = (t?.name).flatMap { $0.isEmpty ? nil : HomeName.short($0) } ?? "Workout"
            // The lifts done today; the walk's demo day has no sets, so it
            // shows today's plan.
            let names = t?.names ?? []
            let worked = Self.muscles(names: names)
            let lead = names.isEmpty ? Self.groups(lifts)
                : HomeHeroWords.line(HomeHeroWords.muscles(names.map { MuscleTargets.of(lift: $0)?.primary ?? [] }))
            let pounds = t?.volume ?? 0
            let volume = pounds > 0 ? "\(Units.whole(pounds).formatted(.number.grouping(.automatic))) \(Units.current.symbol)" : nil
            let facts = HomeHeroWords.done(exercises: names.isEmpty ? lifts.count : names.count, sets: t?.sets ?? 0, volume: volume)
            // No Start of any kind once today is trained: a second workout
            // starts from Train.
            return Hero(eyebrow: eyebrow, done: true, name: title, lead: lead, facts: facts, slot: slot,
                        record: t?.best ?? t?.records.first.map { HomeRecordSet(lift: $0, weight: 0, reps: 0) },
                        heroID: "trainedBand",
                        figure: Self.figure(worked.isEmpty ? Self.muscles(lifts) : worked, ink: HomeOpen.green))
        case .rest:
            // "Pull tomorrow": the next workout, its muscles on the back
            // view in white 60%.
            let next = HomeHeroWords.next(word, day: week.nextDay)
            let lit = Self.muscles(lifts)
            return Hero(eyebrow: eyebrow, name: "Rest", lead: next.name, trail: next.when,
                        facts: HomeHeroWords.rest(done: week.done, target: week.target), slot: slot,
                        button: "Train anyway", notesRest: restRecommended != nil, heroID: "restDayCard",
                        figure: Figure(side: .back, lit: lit, region: HalftonePick.region(for: lit), ink: Color.white.opacity(0.6)),
                        open: openWorkout,
                        action: { session.start(workout) })
        case .comeback:
            let back = Lift.comeback
            let facts = "\(back.count) \(back.count == 1 ? "lift" : "lifts") · 90% of last time"
            return Hero(eyebrow: eyebrow, name: "Comeback", lead: Self.groups(back), facts: facts, slot: slot,
                        button: "Start Comeback", buttonID: "startComeback", heroID: "comebackCard",
                        figure: Self.figure(Self.muscles(back), ink: HomeOpen.red),
                        action: {
                            // The comeback's own lifts, without changing today's plan.
                            if !session.isActive, !back.isEmpty {
                                session.start(lifts: back, name: "Comeback")
                            } else {
                                session.start()
                            }
                        })
        case .plan(let deload):
            return Hero(eyebrow: eyebrow, name: word, lead: Self.groups(lifts),
                        facts: HomeHeroWords.plan(exercises: lifts.count, first: lifts.first?.name),
                        slot: slot, button: "Start \(word)", heroID: deload ? "homeDeload" : "todayHero",
                        figure: Self.figure(Self.muscles(lifts), ink: HomeOpen.red), open: openWorkout,
                        action: { session.start(workout) })
        }
    }

    private static func figure(_ lit: Set<Muscle>, ink: Color) -> Figure {
        Figure(side: HalftonePick.side(for: lit), lit: lit, region: HalftonePick.region(for: lit), ink: ink)
    }

    /// "Chest · Shoulders · Triceps": the groups the lifts work first.
    private static func groups(_ lifts: [Lift]) -> String {
        HomeHeroWords.line(HomeHeroWords.muscles(lifts.map { MuscleTargets.of(lift: $0.name)?.primary ?? [] }))
    }

    /// The slot has something in it.
    private func hasSlot(_ hero: Hero) -> Bool {
        switch hero.slot {
        case .start, .startWithPrograms, .trainAnyway: true
        case .record: hero.record != nil
        case .empty: false
        }
    }

    /// The hero: the words with the figure behind them (from 12 over the
    /// eyebrow to 10 under Start's top, its right edge on the margin), then
    /// the slot 14 under the facts. A long name takes the full width and
    /// the figure goes; so does the figure at the accessibility sizes.
    @ViewBuilder
    private func heroBlock(_ hero: Hero, tier: HomeTier) -> some View {
        let full = max(0, screen.width - 2 * Space.gutter)
        let large = type.isAccessibilitySize
        let fit = HomeNameFit.fit(hero.name, width: large ? full : tier.nameWidth, fullWidth: full,
                                  maximum: tier.nameSize, longBelow: tier.longBelow) { text, size, long in
            HomeMeasure.name(text, size: size, long: long)
        }
        let figure = (fit.long || large) ? nil : hero.figure
        let slot = hasSlot(hero)
        VStack(alignment: .leading, spacing: 0) {
            words(hero, fit: fit)
                .background(alignment: .topTrailing) {
                    if let figure {
                        HomeHeroFigure(side: figure.side, lit: figure.lit, region: figure.region, ink: figure.ink,
                                       spacing: tier == .se ? 3.2 : 3.5)
                            .frame(width: tier.figureWidth)
                            .padding(.top, -12)
                            .padding(.bottom, slot ? -24 : -14)
                    }
                }
                .splashArrival(.card)
            if slot {
                slotView(hero)
                    .padding(.top, 14)
                    // Out while a pull to refresh is open (bruutRefresh).
                    .refreshSlot()
                    .splashArrival(.slot)
            }
        }
    }

    /// The eyebrow, the name, the muscles line and the facts line. A tap
    /// opens today's workout.
    @ViewBuilder
    private func words(_ hero: Hero, fit: HomeNameFit.Fit) -> some View {
        let content = VStack(alignment: .leading, spacing: 0) {
            HomeEyebrow(text: hero.eyebrow, done: hero.done)
            HomeHeroName(fit: fit)
                .padding(.top, 5)
            if !hero.lead.isEmpty {
                Text("\(Text(hero.lead).foregroundStyle(Color.white))\(Text(hero.trail).foregroundStyle(HomeOpen.grey))")
                    .font(HomeType.font(16, .semibold, type))
                    .lineLimit(type.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(0.85)
                    .padding(.top, HomeNameFit.gapUnder(fit))
                    .accessibilityIdentifier("homeMuscles")
            }
            Text(hero.facts)
                .font(HomeType.font(14, .medium, type))
                .foregroundStyle(HomeOpen.quiet)
                .lineLimit(type.isAccessibilitySize ? 3 : 1)
                .minimumScaleFactor(0.85)
                .padding(.top, hero.lead.isEmpty ? HomeNameFit.gapUnder(fit) : 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if let open = hero.open {
            Button(action: open) { content.contentShape(.rect) }
                .buttonStyle(.plain)
                .accessibilityIdentifier(hero.heroID)
        } else {
            content
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(hero.heroID)
        }
    }

    /// The slot under the words (`HomeSlot`): the red Start, TRAIN ANYWAY,
    /// or the record.
    @ViewBuilder
    private func slotView(_ hero: Hero) -> some View {
        switch hero.slot {
        case .start, .startWithPrograms:
            Button(action: hero.action) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                        .font(HomeType.font(12, .black, type))
                        .accessibilityHidden(true)
                    Text(hero.button)
                }
            }
            .buttonStyle(HomeStartStyle())
            // The workout grows out of the button.
            .workoutZoomSource(workoutZoom)
            .accessibilityIdentifier(hero.buttonID)
        case .trainAnyway:
            Button(action: hero.action) { Text(hero.button) }
                .buttonStyle(HomeAnywayStyle())
                .workoutZoomSource(workoutZoom)
                .accessibilityIdentifier(hero.buttonID)
        case .record:
            if let record = hero.record {
                Button { path.append(Route.records) } label: { HomeRecordSlot(record: record) }
                    .buttonStyle(.plain)
                    .pressFeel()
                    .accessibilityHint("Opens your records")
                    .accessibilityIdentifier("homeRecord")
            }
        case .empty:
            EmptyView()
        }
    }

    // MARK: The glance

    /// Volume and This week side by side, 9 apart; one column, Volume
    /// first, at the accessibility sizes.
    @ViewBuilder
    private func tiles(_ glance: Glance, tier: HomeTier) -> some View {
        let unit = Units.current.symbol
        if type.isAccessibilitySize {
            VStack(spacing: 9) {
                HomeVolumeTile(weeks: glance.volume, unit: unit, tier: tier)
                HomeSetsTile(bars: glance.bars, line: glance.setsLine, tier: tier)
            }
        } else {
            HStack(alignment: .top, spacing: 9) {
                HomeVolumeTile(weeks: glance.volume, unit: unit, tier: tier)
                HomeSetsTile(bars: glance.bars, line: glance.setsLine, tier: tier)
            }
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

    /// The walk's week: the days trained and the plan.
    static var week: (trained: Set<Int>, plan: [Character])? {
        guard let text = argument("-homeWeek"), text.count == 7 else { return nil }
        let chars = Array(text.lowercased())
        let trained = Set(chars.indices.filter { chars[$0] == "x" })
        let plan: [Character] = chars.map { c -> Character in c == "-" ? "-" : "A" }
        return (trained, plan)
    }

    static func trained(name: String, now: Date) -> HomeTrained {
        let record = ProcessInfo.processInfo.arguments.contains("-trainedRecord")
        let finished = Calendar.current.date(bySettingHour: 8, minute: 31, second: 0, of: now)
        return HomeTrained(name: name, workouts: 1, minutes: 52, sets: 18, volume: 17_790,
                           records: record ? ["Barbell Row"] : [], finished: finished,
                           best: record ? HomeRecordSet(lift: "Barbell Row", weight: 160, reps: 8) : nil)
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

/// No readiness today: the kit's steel state tag on the board's header
/// saying what readiness is waiting for ("Readiness after 3 nights"), with
/// an info mark. A waiting state, not a control: no fill to press, but it
/// opens the explainer. 44 pt to tap without making the 44 pt header
/// taller. The same tag on day one and every day after, never a number.
private struct ReadinessTag: View {
    let recovery: Recovery
    let identifier: String
    let action: () -> Void

    var body: some View {
        let text: String = Self.text(recovery)
        Button(action: action) {
            HStack(spacing: 5) {
                StateTag(text: text)
                Image(systemName: "info.circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.faint)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("No readiness yet. \(text)")
        .accessibilityHint("Shows what readiness needs")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }

    /// Nights of sleep readiness needs: last night and a normal before it.
    static var nightsNeeded: Int { Recovery.baselineNeeded + 1 }

    /// Short, from the same states as `Recovery.emptyState`.
    static func text(_ recovery: Recovery) -> String {
        if recovery.needsAccess { return "Connect Health" }
        if recovery.nights.isEmpty { return "Readiness after \(nightsNeeded) nights" }
        if recovery.lastNight == nil { return "Last night not logged" }
        return "Night \(min(recovery.nights.count, nightsNeeded)) of \(nightsNeeded)"
    }
}

/// What readiness needs, from the tag: Recovery's own words for why there's
/// none today, the three things it reads, and the one next step. An info
/// sheet: the kit's header with its ×, then the reasons on a board.
private struct ReadinessExplainer: View {
    let recovery: Recovery
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let state = recovery.emptyState
        let needed: Int = ReadinessTag.nightsNeeded
        // Only while learning your normal: last night is in, the rest isn't.
        let learning: Bool = (recovery.lastNight != nil) && (recovery.today == nil)
        let counted: Int = min(recovery.nights.count, needed)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: "Readiness")
                    SheetHeader(title: state.title) { dismiss() }
                }

                Text(state.detail).tSub()
                    .fixedSize(horizontal: false, vertical: true)

                if learning {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        HStack(spacing: 4) {
                            ForEach(0..<needed, id: \.self) { (i: Int) in
                                Capsule().fill(i < counted ? Color.white.opacity(0.85) : Sprint.s3).frame(height: 6)
                            }
                        }
                        Text("\(counted) of \(needed) nights").tCap()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(counted) of \(needed) nights of sleep so far")
                }

                VStack(alignment: .leading, spacing: Space.g3) {
                    need("moon.zzz", "Last night's sleep, in Apple Health")
                    need("calendar", "\(Recovery.baselineNeeded) nights before it, to learn your normal")
                    need("heart", "HRV and resting heart rate, when your Apple Watch takes them")
                }
                .padding(Space.g4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .boardCard()

                Text("Until then, workouts run as written.").tSub()
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g4)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Group {
                if recovery.needsAccess {
                    Button("Connect Apple Health") {
                        Task {
                            await recovery.connect()
                            dismiss()
                        }
                    }
                    .buttonStyle(.sprint())
                } else {
                    Button("Got it") { dismiss() }
                        .buttonStyle(.sprint(.secondary))
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, Space.g3)
        }
        .bruutSheet([.medium, .large])
        .accessibilityIdentifier("readinessExplainer")
    }

    private func need(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(text).font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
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
