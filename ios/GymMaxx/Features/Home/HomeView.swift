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
        // Today's workout, the one Start opens: Train shows the same.
        let workout = session.today
        let today = day(done, workout)
        let block = hero(today, trained: done, workout: workout)
        let rest = restRecommended != nil
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                topRow
                    .rise(0, $shown)

                heroBlock(block)
                    .onChange(of: session.isActive) { _, active in
                        if active { Feel.entered() }
                    }
                    .rise(1, $shown)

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
        .onAppear { shown = true }
    }

    @State private var toast: String?
    @State private var toastToken = 0

    /// Shows what the water tile added, with Undo.
    private func note(_ message: String) {
        withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { toast = message }
        toastToken += 1
    }

    // MARK: Top row

    /// BRUUT in black on the wash and the avatar that opens Profile, then
    /// one line: "Fri, Dec 4 · Good evening, Sam". The calendar lives
    /// on Progress.
    private var topRow: some View {
        let now = Date.now
        return VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .center, spacing: Space.g2) {
                BrandWordmark(height: 24, ink: Sprint.onRed)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Space.g2)
                ProfileButton(size: 36)
            }
            .frame(minHeight: Space.minHit)
            Text(greetingLine(now))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityIdentifier("homeGreeting")
        }
    }

    /// "Fri, Dec 4 · Good evening, Sam"
    private func greetingLine(_ now: Date) -> String {
        let hello = name.isEmpty ? Self.greeting(now) : "\(Self.greeting(now)), \(name)"
        return "\(Day.header(now)) · \(hello)"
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
    /// line, and the pill. The primary when training is the next step.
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
        /// "52 min · 6 exercises · 3 muscles" under the title, in place of the line.
        var stats: [AheadStat]? = nil
        /// The state word is a done state: white with the small green mark.
        var tick = false
        /// No state word over the title (today's plan says it with the title).
        var plainTitle = false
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
            return Hero(kicker: record ? "Trained · new record" : "Trained",
                        title: (t?.name).flatMap { $0.isEmpty ? nil : $0 } ?? "Workout",
                        line: line, button: "Start another", primary: false,
                        buttonID: "startWorkout", heroID: "trainedBand", lifts: lifts, tick: true) { session.start(workout) }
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
            let word = planWord(workout)
            return Hero(kicker: deload ? "Deload week · same lifts, lighter" : "Today",
                        title: word,
                        line: deload ? "Deload week. Same lifts, lighter. \(muscles)" : muscles,
                        button: "Start \(word.lowercased())", primary: true, buttonID: "startWorkout",
                        heroID: deload ? "homeDeload" : "todayHero", lifts: lifts,
                        stats: planStats(workout, lifts: lifts), plainTitle: !deload) { session.start(workout) }
        }
    }

    /// "52 min · 6 exercises · 3 muscles": the plan's time, lifts and the
    /// muscles they work first.
    private func planStats(_ workout: TodayWorkout, lifts: [Lift]) -> [AheadStat] {
        var out: [AheadStat] = []
        if let minutes = TrainPace.estimate(workout) { out.append(AheadStat(value: "\(minutes)", word: "min")) }
        let n = workout.items.count
        out.append(AheadStat(value: "\(n)", word: n == 1 ? "exercise" : "exercises"))
        let m = Self.muscles(lifts).count
        if m > 0 { out.append(AheadStat(value: "\(m)", word: m == 1 ? "muscle" : "muscles")) }
        return out
    }

    /// The day, top to bottom: the state word (not on a plain plan day),
    /// the title in the wide face, the stats or one line, then the half of
    /// the body today trains (tap for the muscle map), the steps and water
    /// tiles, and the button.
    private func heroBlock(_ hero: Hero) -> some View {
        let muscles = Self.muscles(hero.lifts)
        let side = HalftonePick.side(for: muscles)
        let region = HalftonePick.region(for: muscles, side: side)
        return VStack(alignment: .leading, spacing: 0) {
            titleAndLine(hero)

            Button { path.append(Route.muscles) } label: {
                HalftoneBody(side: side, lit: muscles, region: region)
                    .frame(width: HomeLook.bodySize.width, height: HomeLook.bodySize.height)
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.top, Space.g2)
            .accessibilityLabel("Muscles")
            .accessibilityValue(muscles.isEmpty ? "" : "Today: \(Self.names(muscles, limit: 4))")
            .accessibilityHint("Opens the muscle map")
            .accessibilityIdentifier("homeBody")

            // Steps and water, side by side, between the body and the button.
            HomeTilePair(openSteps: { path.append(Route.steps) },
                         openWater: { path.append(Route.water) },
                         added: note)
                .padding(.top, Space.g2)
                .task {
                    // Reads only: Home never asks for Health access. Each
                    // tile shows a dash until its number is in.
                    if !StepsStore.shared.loaded { await StepsStore.shared.refresh() }
                }
                .rise(2, $shown)

            Button(action: hero.action) {
                HStack(spacing: Space.g2) {
                    if hero.primary { Image(systemName: "play.fill").imageScale(.small) }
                    Text(hero.button)
                }
            }
            .buttonStyle(HomePillStyle(primary: hero.primary))
            // The workout grows out of the button.
            .workoutZoomSource(workoutZoom)
            .padding(.top, Space.g3)
            .accessibilityIdentifier(hero.buttonID)
            if hero.dayOne {
                Button("Or pick a program") { path.append(Route.programs) }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(maxWidth: .infinity, minHeight: Space.minHit)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("dayOnePrograms")
            }
        }
        .onAppear { if hero.notesRest { TrainingLog.noteRecommendedRest() } }
    }

    @ViewBuilder
    private func titleAndLine(_ hero: Hero) -> some View {
        let text = VStack(alignment: .leading, spacing: Space.g2) {
            if !hero.plainTitle {
                HStack(spacing: 6) {
                    if hero.tick { GreenTick(size: 16) }
                    Text(hero.kicker)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            Text(hero.title)
                .wide(.day)
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .fixedSize(horizontal: false, vertical: true)
            if let stats = hero.stats {
                StatsRow(stats: stats)
            } else {
                Text(hero.line)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.78))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
