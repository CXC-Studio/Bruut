import SwiftUI

/// Home (the Dec 2026 restyle): the date and a greeting by name, today's
/// workout beside the half of the body it trains (a halftone you can tap
/// for the muscle map), then steps and water as two tiles of the same
/// size. Every number is from your own log and Apple Health; the
/// screenshot walk gets its states from its seeded log.
struct HomeView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var shown = Motion.uiTesting
    @Binding var path: NavigationPath
    @AppStorage("firstWorkoutDone") private var firstDone = true
    @AppStorage(Recovery.offKey) private var healthOff = false
    @AppStorage("userName") private var name = ""
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @State private var recovery = Recovery.shared
    @Environment(\.openURL) private var openURL
    @AppStorage("recapSeenWeek") private var recapSeen = 0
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
        await MealImports.shared.refresh()
        WaterStore.shared.refreshDay()
        reloads += 1
    }

    // MARK: Today's state, from the log

    /// Everything saved today, for the TRAINED band.
    private var trained: HomeTrained? {
        HomeTrained.today(logs: TrainingLog.logs, sets: LiftHistory.all, now: .now, calendar: TrainingLog.calendar)
    }

    /// The deload band follows today's workout: a lighter week of the
    /// program you're on, only on its day.
    private func day(_ trained: HomeTrained?, _ workout: TodayWorkout) -> HomeDay {
        HomeDay.resolve(firstDone: firstDone, active: session.isActive, trainedToday: trained != nil,
                        recordToday: !(trained?.records.isEmpty ?? true), lapsed: TrainingLog.isLapsed,
                        restRecommended: restRecommended != nil, deload: workout.deload)
    }

    // MARK: Page

    var body: some View {
        let _ = reloads
        let _ = program
        let done = trained
        // Today's workout, the one Start opens: Train and the Start tab show the same.
        let workout = session.today
        let today = day(done, workout)
        let block = hero(today, trained: done, workout: workout)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                topRow
                    .rise(0, $shown)

                heroBlock(block)
                    .onChange(of: session.isActive) { _, active in
                        if active { Feel.entered() }
                    }
                    .rise(1, $shown)

                VStack(spacing: Space.g3) {
                    HomeStepsTile { path.append(Route.steps) }
                    HomeWaterTile { path.append(Route.water) }
                }
                .task {
                    // Reads only: Home never asks for Health access. Each
                    // tile shows a dash until its number is in.
                    if !StepsStore.shared.loaded { await StepsStore.shared.refresh() }
                }
                .rise(2, $shown)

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

                if healthOff { healthOffCard.rise(4, $shown) }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh { await reload() }
        .bruutBackground()
        .fullScreenCover(isPresented: Binding(get: { session.showsRecap }, set: { session.showsRecap = $0 }), onDismiss: {
            recapSeen = TrainingLog.calendar.component(.weekOfYear, from: .now)
        }) {
            RecapView(recap: TrainingLog.recap())
        }
        // Content is local, so there's nothing to wait for: the blocks rise
        // in on first appear, with no placeholder pause.
        .onAppear { shown = true }
    }

    // MARK: Top row

    /// The date, the calendar and the avatar that opens Profile, then a
    /// greeting by name for the time of day.
    private var topRow: some View {
        let now = Date.now
        return VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .center, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(now.formatted(.dateTime.day())).font(HomeLook.dayNumber)
                    Text(now.formatted(.dateTime.month(.abbreviated))).font(HomeLook.month)
                    Text(now.formatted(.dateTime.weekday(.wide)))
                        .font(HomeLook.weekday)
                        .foregroundStyle(Sprint.muted)
                        .padding(.leading, Space.g1)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Space.g2)
                Button { path.append(CalendarLink()) } label: {
                    Image(systemName: "calendar")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: Space.minHit, height: Space.minHit)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Calendar")
                .accessibilityIdentifier("homeCalendar")
                ProfileButton()
            }
            HStack(spacing: 0) {
                Text(Self.greeting(now))
                    .foregroundStyle(Sprint.muted)
                if !name.isEmpty {
                    Text(", ").foregroundStyle(Sprint.muted)
                    Text(name).foregroundStyle(Color.white)
                }
            }
            .font(HomeLook.greeting)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("homeGreeting")
        }
    }

    /// Good morning until noon, good afternoon until five, then good evening.
    static func greeting(_ date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        if hour >= 5, hour < 12 { return "Good morning" }
        if hour >= 12, hour < 17 { return "Good afternoon" }
        return "Good evening"
    }

    // MARK: Today

    /// Today's block, whatever the day's state: a kicker, the big title, one
    /// line, and the pill. Coral when training is the next step.
    private struct Hero {
        var kicker: String
        var title: String
        var line: String
        var button: String
        var primary: Bool
        var buttonID: String
        var heroID: String
        /// The lifts whose muscles light up on the body.
        var lifts: [Lift]
        /// A tap on the title opens today's lifts.
        var opens = true
        var dayOne = false
        var notesRest = false
        var action: () -> Void
    }

    private func hero(_ today: HomeDay, trained: HomeTrained?, workout: TodayWorkout) -> Hero {
        let lifts = workout.items.map(\.shown)
        let about = Voice.about(TrainPace.estimate(workout))
        switch today {
        case .dayOne:
            return Hero(kicker: ["Day one", about].compactMap { $0 }.joined(separator: " · "),
                        title: "First workout", line: "Log it once. Next time, Bruut picks the weights.",
                        button: "Start", primary: true, buttonID: "dayOneStart", heroID: "todayHero",
                        lifts: lifts, dayOne: true) {
                // Outside UI tests the onboarding plan is already today's
                // plan, saved, so it survives a relaunch.
                if Motion.uiTesting, !FirstPlan.lifts.isEmpty, !session.isActive { session.lifts = FirstPlan.lifts }
                session.start()
            }
        case .underWay:
            let empty = session.isEmptyWorkout
            let word = session.title == TodayPlan.defaultName ? "Workout" : session.title
            return Hero(kicker: "Under way", title: word,
                        line: Voice.underWay(done: session.setsDone, total: empty ? 0 : session.setsTotal,
                                             now: empty ? nil : session.lift.name),
                        button: "Resume", primary: true, buttonID: "startWorkout", heroID: "todayHero",
                        lifts: session.lifts) { session.start() }
        case .trained(let record):
            let t = trained
            let saved = t.map { Voice.trained(name: $0.name, minutes: $0.minutes, sets: $0.sets, volume: $0.volume) } ?? ""
            let line = record ? "\(Voice.records(t?.records ?? [])) \(saved)" : saved
            return Hero(kicker: record ? "New record" : "Done today",
                        title: (t?.name).flatMap { $0.isEmpty ? nil : $0 } ?? "Workout",
                        line: line, button: "Start another", primary: false,
                        buttonID: "startWorkout", heroID: "trainedBand", lifts: lifts) { session.start(workout) }
        case .rest:
            let rest = restRecommended
            return Hero(kicker: "Today", title: "Rest day",
                        line: rest.map { Voice.rest(readiness: $0.readiness, sleep: $0.sleep) } ?? sizeLine(workout),
                        button: "Train anyway", primary: false, buttonID: "startWorkout", heroID: "restDayCard",
                        lifts: lifts, notesRest: rest != nil) { session.start(workout) }
        case .comeback:
            let back = Lift.comeback
            return Hero(kicker: "Welcome back", title: "Comeback",
                        line: Voice.comeback(lifts: back.count, plan: workout.title),
                        button: "Start comeback", primary: true, buttonID: "startComeback", heroID: "comebackCard",
                        lifts: back, opens: false) {
                // The comeback's own lifts, without changing today's plan.
                if !session.isActive, !back.isEmpty {
                    session.start(lifts: back, name: "Comeback")
                } else {
                    session.start()
                }
            }
        case .plan(let deload):
            let muscles = musclesLine(lifts) ?? planLine(workout)
            return Hero(kicker: ["Today", about].compactMap { $0 }.joined(separator: " · "),
                        title: planWord(workout),
                        line: deload ? "Deload week. Same lifts, lighter. \(muscles)" : muscles,
                        button: "Start", primary: true, buttonID: "startWorkout",
                        heroID: deload ? "homeDeload" : "todayHero", lifts: lifts) { session.start(workout) }
        }
    }

    /// The kicker, the title, the line and the pill on the left; the half of
    /// the body today trains on the right, behind them.
    private func heroBlock(_ hero: Hero) -> some View {
        let muscles = Self.muscles(hero.lifts)
        let side = HalftonePick.side(for: muscles)
        let region = HalftonePick.region(for: muscles, side: side)
        return ZStack(alignment: .topTrailing) {
            Button { path.append(Route.muscles) } label: {
                HalftoneBody(side: side, lit: muscles, region: region)
                    .frame(width: HomeLook.bodySize.width, height: HomeLook.bodySize.height)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Muscles")
            .accessibilityValue(muscles.isEmpty ? "" : "Today: \(Self.names(muscles, limit: 4))")
            .accessibilityHint("Opens the muscle map")
            .accessibilityIdentifier("homeBody")

            VStack(alignment: .leading, spacing: 0) {
                HomeKicker(text: hero.kicker)
                titleAndLine(hero)
                    .padding(.top, Space.g2)
                Button(action: hero.action) {
                    HStack(spacing: Space.g2) {
                        Text(hero.button)
                        if hero.primary { Image(systemName: "play.fill").imageScale(.small) }
                    }
                }
                .buttonStyle(HomePillStyle(primary: hero.primary))
                // The workout grows out of the pill. On the whole block, the
                // zoom's rounded clip cut into the kicker's first letter.
                .workoutZoomSource(workoutZoom)
                .padding(.top, Space.g4)
                .accessibilityIdentifier(hero.buttonID)
                if hero.dayOne {
                    Button("Or pick a program") { path.append(Route.programs) }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.muted)
                        .frame(minHeight: Space.minHit)
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("dayOnePrograms")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: HomeLook.bodySize.height, alignment: .top)
        .onAppear { if hero.notesRest { TrainingLog.noteRecommendedRest() } }
    }

    @ViewBuilder
    private func titleAndLine(_ hero: Hero) -> some View {
        let text = VStack(alignment: .leading, spacing: Space.g2) {
            Text(Self.stacked(hero.title))
                .font(HomeLook.title)
                .foregroundStyle(Color.white)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
            Text(hero.line)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 200, alignment: .leading)
        .multilineTextAlignment(.leading)
        if hero.opens {
            Button { path.append(Route.workout) } label: { text.contentShape(.rect) }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens the lifts")
                .accessibilityIdentifier(hero.heroID)
        } else {
            text
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(hero.heroID)
        }
    }

    /// "Push day" on two lines, the way Home sets it: the first word, then
    /// the rest. One word, or more than three, stays as it is.
    static func stacked(_ title: String) -> String {
        let words = title.split(separator: " ")
        guard words.count > 1, words.count <= 3, let first = words.first else { return title }
        return "\(first)\n\(words.dropFirst().joined(separator: " "))"
    }

    /// The muscles today's lifts work first: each lift's primary muscles.
    static func muscles(_ lifts: [Lift]) -> Set<Muscle> {
        Set(lifts.flatMap { MuscleTargets.of(lift: $0.name)?.primary ?? [] })
    }

    /// "Chest, front delts, triceps": the muscles worked by the most lifts.
    private func musclesLine(_ lifts: [Lift]) -> String? {
        var counts: [Muscle: Int] = [:]
        for lift in lifts {
            for m in MuscleTargets.of(lift: lift.name)?.primary ?? [] { counts[m, default: 0] += 1 }
        }
        guard !counts.isEmpty else { return nil }
        let order = Muscle.allCases
        let top = counts.sorted { a, b in
            a.value == b.value ? (order.firstIndex(of: a.key) ?? 0) < (order.firstIndex(of: b.key) ?? 0) : a.value > b.value
        }
        return Self.sentence(top.prefix(3).map(\.key))
    }

    static func names(_ muscles: Set<Muscle>, limit: Int) -> String {
        sentence(Muscle.allCases.filter { muscles.contains($0) }.prefix(limit).map { $0 })
    }

    /// "Chest, front delts, triceps": the first name as it is, the rest
    /// in lower case.
    private static func sentence(_ muscles: [Muscle]) -> String {
        muscles.enumerated().map { i, m in i == 0 ? m.name : m.name.lowercased() }.joined(separator: ", ")
    }

    /// "6 lifts, 19 sets. Bench Press first."
    private func planLine(_ workout: TodayWorkout) -> String {
        Voice.plan(lifts: workout.items.count, sets: workout.setCount, first: workout.items.first?.lift.name)
    }

    /// "6 lifts, 19 sets. About 48 min.": the plan's size and how long it
    /// should take, for a day that's resting.
    private func sizeLine(_ workout: TodayWorkout) -> String {
        let size = Voice.plan(lifts: workout.items.count, sets: workout.setCount, first: nil)
        guard let time = Voice.about(TrainPace.estimate(workout)) else { return size }
        return "\(size) \(time)."
    }

    /// The plan's word: its name, or WORKOUT for the unnamed plan.
    private func planWord(_ workout: TodayWorkout) -> String {
        workout.name == TodayPlan.defaultName ? "Workout" : workout.name
    }


    // MARK: Health off

    /// Health off is a nudge, not today's plan, so it's one slim row at
    /// the bottom instead of a full card under the hero.
    private var healthOffCard: some View {
        HStack(spacing: Space.g3) {
            Image(systemName: "heart.slash.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Sprint.amber)
                .frame(width: 38, height: 38)
                .background(Sprint.amber.opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text("No readiness yet").tTitle()
                Text("It appears after a few nights of sleep in Apple Health. Until then, workouts run as written.").tSub()
            }
            Spacer(minLength: Space.g2)
            Button(recovery.needsAccess ? "Connect" : "Open Health") {
                if recovery.needsAccess {
                    Task { await recovery.connect() }
                } else if let url = URL(string: "x-apple-health://") {
                    openURL(url)
                }
            }
            .buttonStyle(.sprint(.secondary, .small))
            .fixedSize()
            .accessibilityIdentifier("openHealthSettings")
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Sprint.amber.opacity(0.3), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("healthOffCard")
    }
}

// MARK: - Home pieces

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

/// The day's numbers as half boards: calories and protein (each opens
/// Eat), then Steps (its own screen) and Water, its own card with the
/// bottle and the quick add where your thumb is. Each food board is the
/// tag with its icon, the number, a thin bar (white for calories, green
/// for protein) and the target under it. Every number is today's from
/// Apple Health or from you; without one the board shows a dash and what
/// fills it.
private struct DayTiles: View {
    var openEat: () -> Void
    var openSteps: () -> Void
    var openWater: () -> Void
    @State private var steps = StepsStore.shared
    @State private var meals = MealImports.shared
    @State private var numbers = BodyNumbers.shared

    var body: some View {
        let target = FoodToday.target
        let eaten = FoodToday.eaten
        let proteinTarget = FoodToday.proteinTarget
        let protein = FoodToday.protein
        let hasFood = FoodToday.hasFood
        VStack(spacing: Space.g3) {
            pair {
                Button(action: openEat) {
                    FoodBoard(icon: "flame", title: "Calories",
                              value: target.map { FoodToday.left(target: $0, eaten: eaten).grouped } ?? "–",
                              unit: target == nil ? nil : "left",
                              sub: target.map { hasFood ? "\(eaten.grouped) of \($0.grouped)" : "Nothing counted yet" } ?? "Set a target",
                              fill: target.map { Double(eaten) / Double(max(1, $0)) } ?? 0,
                              tint: Color.white)
                }
                .pressFeel()
                .accessibilityIdentifier("caloriesTile")
            } trailing: {
                Button(action: openEat) {
                    FoodBoard(icon: "fork.knife", title: "Protein",
                              value: proteinTarget.map { "\(max(0, $0 - protein))" } ?? "–",
                              unit: proteinTarget == nil ? nil : "g to go",
                              sub: proteinTarget.map { hasFood ? "\(protein) of \($0) g" : "Nothing counted yet" } ?? "Set a target",
                              fill: proteinTarget.map { Double(protein) / Double(max(1, $0)) } ?? 0,
                              tint: Sprint.done)
                }
                .pressFeel()
                .accessibilityIdentifier("proteinTile")
            }
            pair {
                StepsTile(open: openSteps)
            } trailing: {
                // The bottle, today against the goal and the quick add
                // ("addWater"); Steps stretches to its height.
                WaterCard(open: openWater)
            }
        }
        .task {
            // Reads only: Home never asks for Health access. Each tile shows
            // a dash until its number is in.
            if !steps.loaded { await steps.refresh() }
            if !numbers.loaded { await numbers.refresh() }
            await meals.refresh()
        }
    }

    /// Two half boards side by side at the same height.
    private func pair<A: View, B: View>(@ViewBuilder _ leading: () -> A,
                                        @ViewBuilder trailing: () -> B) -> some View {
        HStack(alignment: .top, spacing: Space.g3) {
            leading().frame(maxHeight: .infinity)
            trailing().frame(maxHeight: .infinity)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// One food number on a half board: the number in tile figures with its
/// unit, a thin bar toward the target, and the target under it. Never
/// coral: the bar is white for calories and green for protein.
private struct FoodBoard: View {
    let icon: String
    let title: String
    let value: String
    let unit: String?
    let sub: String
    let fill: Double
    let tint: Color

    var body: some View {
        HalfBoard(icon: icon, title: title) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.numeralTile)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                if let unit { UnitText(unit) }
            }
            Spacer(minLength: 0)
            Bar(value: fill, tint: tint, height: 4)
            Text(sub)
                .font(.caption.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value)\(unit.map { " \($0)" } ?? ""), \(sub)")
        .accessibilityAddTraits(.isButton)
    }
}
