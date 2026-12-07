import SwiftUI

/// Home (CE2, design/bruut-ahead/home.html): the date and a greeting by
/// name, then today as one dark card on the wash (the eyebrow, the day's
/// title, its stats, the body it trains and the week along its foot), then
/// steps and water as two tiles, then the button. Every number is from
/// your own log, your program and Apple Health; the screenshot walk gets
/// its states from its seeded log and its launch arguments (`HomeDemo`).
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
    /// Bumped once Home is on screen, so the first screen is fitted again
    /// with the window's safe area as laid out.
    @State private var placed = 0
    @Environment(\.workoutZoom) private var workoutZoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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

    /// Bumped by pull to refresh, so the log-based boards are read again.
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

    /// Everything saved today: the trained card.
    private func trained(now: Date) -> HomeTrained? {
        if Motion.uiTesting {
            // The screenshot walk picks today's state whatever hour it runs
            // at (the demo log's workouts start at 6 PM): not trained yet,
            // or today's workout saved. UI tests only.
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-untrainedToday") { return nil }
            if args.contains("-trainedToday") { return HomeDemo.trained(name: session.today.name, now: now) }
        }
        return HomeTrained.today(logs: TrainingLog.logs, sets: LiftHistory.all, now: now, calendar: TrainingLog.calendar)
    }

    /// This week on the card's foot: the days trained from the log, the
    /// days planned from the program you picked (Train's week), today, and
    /// the week's target (Train's and Progress's, lowered by rest days
    /// readiness asked for).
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

    // MARK: Page

    var body: some View {
        let _ = reloads
        let _ = program
        let _ = placed
        let now = HomeDemo.now
        let done = trained(now: now)
        // Today's workout, the one Start opens: Train shows the same.
        let workout = session.today
        let thisWeek = week(now: now, trainedToday: done != nil)
        let today = day(done, workout, week: thisWeek)
        let block = hero(today, trained: done, workout: workout, week: thisWeek, now: now)
        let rest = restRecommended != nil
        let more = (firstDone && showsRecapCard) || !Insight.all.isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                // The first screen ends on the button, a clear gap above
                // the nav; what follows starts below the screen.
                firstScreen(block, now: now, more: more)
                    .onChange(of: session.isActive) { _, active in
                        if active { Feel.entered() }
                    }

                if firstDone, showsRecapCard {
                    RecapCard(recap: TrainingLog.recap()) { session.showsRecap = true }.rise(3, $shown)
                }

                // Insights aren't worked out from your data yet, so only the
                // screenshot walk shows the sample one.
                if !Insight.all.isEmpty {
                    // The card carries its own "Bruut noticed" tag; the
                    // list of every insight is one quiet link under it.
                    VStack(alignment: .leading, spacing: Space.g1) {
                        InsightCard()
                        NavigationLink { InsightsListView() } label: {
                            HStack(spacing: 3) {
                                Text("See all insights")
                                Image(systemName: "chevron.right").font(HomeLook.chevron)
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Sprint.muted)
                            .frame(maxWidth: .infinity, minHeight: Space.minHit, alignment: .trailing)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("allInsights")
                    }
                    .rise(4, $shown)
                }
                // No readiness card on Home: without sleep in Apple Health
                // there's nothing to show yet, and Health says what it needs.
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh { await reload() }
        // The splash lands its plates on this week (SplashLanding).
        .onChange(of: SplashHome(day: today, week: thisWeek, rest: rest), initial: true) { _, state in
            SplashStage.shared.noteHome(state)
        }
        // The day's wash: red on a training day, violet when readiness says rest.
        .dayWash(rest: rest)
        .bruutBackground()
        .statusFade(DayKind.top(rest: rest))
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
            placed += 1
        }
    }

    @State private var toast: String?
    @State private var toastToken = 0

    /// Shows what the water tile added, with Undo.
    private func note(_ message: String) {
        withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { toast = message }
        toastToken += 1
    }

    // MARK: Top row

    /// The header (D2, design/bruut-ahead/home-header.png): BRUUT in black
    /// at the row's centre (1.5 pt right of it), the avatar that opens
    /// Profile at the right, the date on the left ("SUN" over "Dec 6"),
    /// then the greeting centred under the mark. The calendar lives on
    /// Progress.
    private func topRow(_ now: Date) -> some View {
        HomeTopRow(greeting: Self.greeting(now, name: name), splash: true) {
            HStack(alignment: .center, spacing: 0) {
                HomeDateMark(date: now)
                    .splashArrival(.date)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HomeWordmark(splash: true)
                ProfileButton(size: 36)
                    .splashArrival(.avatar)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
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

    // MARK: Today

    /// Today, whatever the day's state: the card, and what sits in the
    /// button's slot under the tiles (`HomeSlot`).
    private struct Hero {
        var card: HomeCardContent
        var slot: HomeSlot
        var button: String = ""
        var buttonID: String = "startWorkout"
        /// The record strip, once today set one.
        var record: HomeRecordSet? = nil
        var notesRest = false
        var action: () -> Void = {}
    }

    private func hero(_ today: HomeDay, trained: HomeTrained?, workout: TodayWorkout, week: HomeWeek, now: Date) -> Hero {
        let lifts = workout.items.map(\.shown)
        let slot = HomeSlot.pick(today)
        let eyebrow = HomeCardWords.eyebrow(today, week: week, trainedToday: trained != nil,
                                            doneAt: trained?.finished.map { $0.formatted(date: .omitted, time: .shortened) },
                                            daysOff: TrainingLog.daysSinceLast(now: now))
        switch today {
        case .dayOne:
            // The same card onboarding's payoff shows, from the same
            // constructor, so the hand-off is this card in this frame.
            let card = HomeCardContent.dayOne(workout, minutes: TrainPace.estimate(workout), week: week)
            return Hero(card: card, slot: slot, button: "Start", buttonID: "dayOneStart") {
                // Outside UI tests the onboarding plan is already today's
                // plan, saved, so it survives a relaunch.
                if Motion.uiTesting, !FirstPlan.lifts.isEmpty, !session.isActive { session.lifts = FirstPlan.lifts }
                session.start()
            }
        case .underWay:
            let empty = session.isEmptyWorkout
            let word = session.title == TodayPlan.defaultName ? "Workout" : HomeName.short(session.title)
            // The sets done and the lift on now. No clock: the workout bar
            // over the nav keeps the time, live.
            var rows: [HomeCardRow] = [HomeCardRow(value: "\(session.setsDone)",
                                                   word: empty ? (session.setsDone == 1 ? "set" : "sets") : "of \(session.setsTotal) sets")]
            if !empty { rows.append(HomeCardRow(value: session.lift.name, lift: true)) }
            let card = HomeCardContent(eyebrow: eyebrow, title: word, rows: rows,
                                       lit: Self.muscles(session.lifts), week: week, heroID: "todayHero")
            return Hero(card: card, slot: slot, button: "Resume") { session.start() }
        case .trained:
            let t = trained
            let name = (t?.name).flatMap { $0.isEmpty ? nil : HomeName.short($0) } ?? "Workout"
            // The muscles of the lifts done today; the walk's demo day has
            // no sets, so it shows today's plan.
            let worked = Self.muscles(names: t?.names ?? [])
            let card = HomeCardContent(eyebrow: eyebrow, title: name, trained: true,
                                       rows: t.map(trainedRows) ?? [],
                                       lit: worked.isEmpty ? Self.muscles(lifts) : worked, week: week, heroID: "trainedBand")
            // No Start of any kind once today is trained: a second workout
            // starts from Train.
            return Hero(card: card, slot: slot, record: t?.best ?? t?.records.first.map { HomeRecordSet(lift: $0, weight: 0, reps: 0) })
        case .rest:
            let rest = restRecommended
            // "Next · tomorrow" over the next workout's name, then the
            // readiness and sleep when readiness asked for the rest.
            var rows: [HomeCardRow] = [HomeCardRow(value: planWord(workout), lift: true)]
            if let rest {
                rows.append(HomeCardRow(value: "\(rest.readiness)", word: "readiness"))
                rows.append(HomeCardRow(value: Self.hours(rest.sleep), word: "h sleep"))
            }
            let card = HomeCardContent(eyebrow: eyebrow, title: "Rest", note: HomeCardWords.next(week.nextDay), rows: rows,
                                       lit: [], week: week, heroID: "restDayCard")
            return Hero(card: card, slot: slot, button: "Train anyway", notesRest: rest != nil) { session.start(workout) }
        case .comeback:
            let back = Lift.comeback
            var rows: [HomeCardRow] = [HomeCardRow(value: "\(back.count)", word: back.count == 1 ? "lift" : "lifts"),
                                       HomeCardRow(value: "90%", word: "of last time")]
            if let first = back.first { rows.append(HomeCardRow(value: first.name, lift: true)) }
            var card = HomeCardContent(eyebrow: eyebrow, title: "Comeback", rows: rows, lit: Self.muscles(back),
                                       week: week, heroID: "comebackCard")
            card.opens = false
            return Hero(card: card, slot: slot, button: "Start Comeback", buttonID: "startComeback") {
                // The comeback's own lifts, without changing today's plan.
                if !session.isActive, !back.isEmpty {
                    session.start(lifts: back, name: "Comeback")
                } else {
                    session.start()
                }
            }
        case .plan(let deload):
            let word = planWord(workout)
            let card = HomeCardContent(eyebrow: eyebrow, title: word, rows: planRows(workout), lit: Self.muscles(lifts),
                                       week: week, heroID: deload ? "homeDeload" : "todayHero")
            return Hero(card: card, slot: slot, button: "Start \(word)") { session.start(workout) }
        }
    }

    /// "49 min", "5 exercises", then the day's main lift, its first.
    private func planRows(_ workout: TodayWorkout) -> [HomeCardRow] {
        HomeCardContent.planRows(workout, minutes: TrainPace.estimate(workout))
    }

    /// A trained day's three rows (CE2-later): the time, the weight moved
    /// and the records in gold; the sets fill in for any that's missing.
    private func trainedRows(_ t: HomeTrained) -> [HomeCardRow] {
        HomeTrainedRows.rows(minutes: t.minutes, volume: t.volume, sets: t.sets, records: t.records.count).map { r in
            HomeCardRow(value: r.value, word: r.word, tone: r.gold ? .gold : .plain)
        }
    }

    /// "5.2", or "6" for a whole number of hours.
    private static func hours(_ sleep: Double) -> String {
        let h = (sleep * 10).rounded() / 10
        return h == h.rounded() ? "\(Int(h))" : "\(h)"
    }

    /// The first screen, top to bottom: the top row, the workout card, the
    /// steps and water tiles, and the slot. It fits the room above the nav
    /// (`HomeFold`): the card takes what the rest leaves, and inside it the
    /// figure gives first, then the title, then the padding
    /// (`HomeCardMetrics`), so the button ends 20 pt over the nav. Once
    /// today is trained without a record the slot is left out and the
    /// tiles close the screen. What follows starts below the screen.
    private func firstScreen(_ hero: Hero, now: Date, more: Bool) -> some View {
        let fold = HomeFold.window(floating: BottomNav.floating(workout: session.isActive), lead: Space.g1, more: more)
        let room = fold?.fit
        let gap = HomeLook.cardGap(room: room)
        return HomeFirstScreen(fold: fold, flexible: 1, bodyRange: Self.cardRange(hero.card)) {
            topRow(now)
                .padding(.bottom, Space.g3)
                .rise(0, $shown)

            HomeWorkoutCard(content: hero.card,
                            openWorkout: { path.append(Route.workout) },
                            openMuscles: { path.append(Route.muscles) },
                            openWeek: { path.append(CalendarLink()) })
                .splashArrival(.card)
                .rise(1, $shown)

            // Steps and water, side by side, between the card and the slot.
            HomeTilePair(openSteps: { path.append(Route.steps) },
                         openWater: { path.append(Route.water) },
                         added: note, splash: true)
                .padding(.top, gap)
                .task {
                    // Reads only: Home never asks for Health access. Each
                    // tile shows a dash until its number is in.
                    if !StepsStore.shared.loaded { await StepsStore.shared.refresh() }
                }
                .rise(2, $shown)

            slot(hero)
                .splashArrival(.slot)
                .padding(.top, hero.slot == .empty ? 0 : HomeLook.slotGap(room: room))
                .rise(1, $shown)
        }
        .onAppear { if hero.notesRest { TrainingLog.noteRecommendedRest() } }
    }

    /// How tall the card may be (`HomeFirstScreen.bodyRange`): from its
    /// tightest to its natural height plus the room it may grow by.
    /// Onboarding's payoff sizes the same card with the same range.
    static func cardRange(_ card: HomeCardContent) -> ClosedRange<CGFloat> {
        let low = HomeCardMetrics.tightest(status: card.hasStatus)
            .height(rows: card.rows.count, status: card.hasStatus) { HomeCardMetrics.titleBlock(size: $0, lines: 1) }
        let high = HomeCardMetrics.natural(status: card.hasStatus)
            .height(rows: card.rows.count, status: card.hasStatus) { HomeCardMetrics.titleBlock(size: $0, lines: 1) }
            + HomeCardMetrics.extraRoom
        return low...max(low, high)
    }

    /// The button's slot (`HomeSlot`).
    @ViewBuilder
    private func slot(_ hero: Hero) -> some View {
        switch hero.slot {
        case .start, .trainAnyway:
            let primary = hero.slot == .start
            Button(action: hero.action) {
                HStack(spacing: Space.g2) {
                    if primary { Image(systemName: "play.fill").imageScale(.small) }
                    Text(hero.button)
                }
            }
            .buttonStyle(HomePillStyle(primary: primary))
            // The workout grows out of the button.
            .workoutZoomSource(workoutZoom)
            .accessibilityIdentifier(hero.buttonID)
        case .startWithPrograms:
            HStack(spacing: Space.g2) {
                Button(action: hero.action) {
                    HStack(spacing: Space.g2) {
                        Image(systemName: "play.fill").imageScale(.small)
                        Text(hero.button)
                    }
                }
                .buttonStyle(HomePillStyle(primary: true))
                .workoutZoomSource(workoutZoom)
                .accessibilityIdentifier(hero.buttonID)
                Button("Pick a program") { path.append(Route.programs) }
                    .buttonStyle(HomePillStyle(primary: false, wide: false))
                    .fixedSize()
                    .accessibilityIdentifier("dayOnePrograms")
            }
        case .record:
            if let record = hero.record {
                Button { path.append(Route.records) } label: { HomeRecordStrip(record: record) }
                    .buttonStyle(.plain)
                    .pressFeel()
                    .accessibilityHint("Opens your records")
                    .accessibilityIdentifier("homeRecord")
            }
        case .empty:
            EmptyView()
        }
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

/// Home's top row and the greeting centred under it (D2): the row at least
/// 44 tall, the greeting 8 under it. Home fills the row with the date, the
/// wordmark and the avatar; onboarding fills it with its own controls, so
/// its wordmark (step 1) and its payoff's card sit exactly where Home's do.
struct HomeTopRow<Row: View>: View {
    /// Nil leaves the greeting out (onboarding's question steps).
    var greeting: String?
    /// Home's: the greeting arrives as the launch splash ends.
    var splash = false
    @ViewBuilder var row: Row

    var body: some View {
        VStack(alignment: .center, spacing: Space.g2) {
            row.frame(minHeight: Space.minHit)
            if let greeting {
                Text(greeting)
                    .font(HomeLook.greetingLine)
                    .foregroundStyle(Color.white.opacity(0.86))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .splashArrival(splash ? .greeting : nil)
                    .accessibilityIdentifier(splash ? "homeGreeting" : "obGreeting")
            }
        }
    }
}

/// BRUUT at the centre of Home's top row, 1.5 pt right of it (its heavy B
/// reads left of centre), with clear space either side. On Home the launch
/// splash's word lands exactly here (SplashStage), so it reads the mark's
/// frame as drawn, nudge and all.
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
            .offset(x: HomeLook.wordmarkNudge)
            .padding(.horizontal, HomeLook.wordmarkClear)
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
