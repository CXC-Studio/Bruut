import SwiftUI

/// Home, in the widget language (BoardKit): a slim top row, today as a
/// board with the one coral START band, this week, the muscle map you can
/// touch, then the day's numbers. Every number is from your own log and
/// Apple Health; the screenshot walk gets its states from its seeded log.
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

    @State private var showsWhy = false
    @State private var explainsReadiness = false
    /// Bumped by pull to refresh, so the log-based boards are read again.
    @State private var reloads = 0

    /// Lift rows the Today board shows before "+N more".
    private static let maxRows = 5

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

    private var weekDays: [HomeWeekDay] {
        let rest = (TrainingLog.defaults.array(forKey: TrainingLog.restDaysKey) as? [Double] ?? [])
            .map { Date(timeIntervalSince1970: $0) }
        return HomeWeekDay.week(logs: TrainingLog.logs, restDays: rest, now: .now, calendar: TrainingLog.calendar)
    }

    /// "6 lifts · 19 sets · about 48 min": about 2.5 min a set, rest
    /// included, as everywhere else.
    private func planLine(_ workout: TodayWorkout) -> String {
        let lifts = workout.items.count
        guard (lifts > 0) else { return "Empty workout · add your first lift" }
        let sets = workout.setCount
        let minutes = Int((Double(sets) * 2.5).rounded())
        return "\(lifts) \(lifts == 1 ? "lift" : "lifts") · \(sets) \(sets == 1 ? "set" : "sets") · about \(minutes) min"
    }

    // MARK: Page

    var body: some View {
        let _ = reloads
        let _ = program
        let done = trained
        // Today's workout, the one Start opens: Train and the Start tab show the same.
        let workout = session.today
        let today = day(done, workout)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                topRow
                    .rise(0, $shown)

                todayBoard(today, trained: done, workout: workout)
                    .workoutZoomSource(workoutZoom)
                    .onChange(of: session.isActive) { _, active in
                        if active { Feel.entered() }
                    }
                    .rise(1, $shown)

                WeekBoard(summary: TrainingLog.summary(), days: weekDays, sessions: TrainingLog.sessionCount) {
                    path.append(CalendarLink())
                }
                .rise(2, $shown)

                MusclesTile { path.append(Route.muscles) }
                    .rise(2, $shown)

                if firstDone, showsRecapCard {
                    RecapCard(recap: TrainingLog.recap()) { session.showsRecap = true }.rise(3, $shown)
                }

                VStack(alignment: .leading, spacing: Space.g3) {
                    SectionLabel(text: "Today's numbers")
                    DayTiles(openEat: { path.append(Route.eat) }, openSteps: { path.append(Route.steps) },
                             openWater: { path.append(Route.water) })
                }
                .rise(3, $shown)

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
                                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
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
        .sheet(isPresented: $explainsReadiness) { ReadinessExplainer(recovery: recovery) }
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

    /// One slim row instead of a title: the date, stamped in once, and the
    /// avatar that opens Profile. 44 pt, so the plan starts right under it.
    private var topRow: some View {
        RootHeader(small: name.isEmpty ? "Today" : "Hey, \(name)",
                   title: Date.now.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
    }

    // MARK: Today board

    /// The one thing Home is for: today as a board. The plan's lifts as
    /// rows and Start as the coral band under your thumb; a green band once
    /// it's trained, gold for a record, steel on a rest day and in a deload
    /// week, and the comeback as the only hero after a week off.
    @ViewBuilder
    private func todayBoard(_ today: HomeDay, trained: HomeTrained?, workout: TodayWorkout) -> some View {
        switch today {
        case .dayOne:
            board(tag: "Day one", dayOne: true) {
                titleBlock("Your first workout", "Log it once. Next time, Bruut picks the weights.")
                rows(workout.items.map(\.shown))
                Button { path.append(Route.programs) } label: {
                    HStack {
                        Text("Or pick a program").font(.footnote.weight(.semibold))
                        Spacer(minLength: Space.g2)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(Sprint.muted)
                    .padding(.horizontal, Space.g4)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .pressFeel()
                .accessibilityIdentifier("dayOnePrograms")
                ActionButton(title: "Start") {
                    // Outside UI tests the onboarding plan is already
                    // today's plan, saved, so it survives a relaunch.
                    if Motion.uiTesting, !FirstPlan.lifts.isEmpty, !session.isActive { session.lifts = FirstPlan.lifts }
                    session.start()
                }
                .accessibilityLabel("Start your first workout")
                .accessibilityIdentifier("dayOneStart")
            }
        case .underWay:
            board(tag: "Under way") {
                titleBlock(session.title, session.isEmptyWorkout
                           ? "Empty workout · add your first lift"
                           : "\(session.setsDone) of \(session.setsTotal) sets done · \(session.lift.name) now",
                           mark: session.isEmptyWorkout ? nil : .ring(progress: Double(session.setsDone) / Double(max(1, session.setsTotal)),
                                                                      value: "\(session.setsDone)", unit: "of \(session.setsTotal)"))
                if !session.isEmptyWorkout {
                    SetTrackLine(track: .workout(session), leading: "\(session.setsDone) of \(session.setsTotal) sets",
                                 trailing: "\(session.lifts.count) \(session.lifts.count == 1 ? "lift" : "lifts")")
                    rows(session.lifts)
                }
                ActionButton(title: "Resume", trailing: .resume) { session.start() }
                    .accessibilityLabel("Back to workout")
                    .accessibilityIdentifier("startWorkout")
            }
        case .trained(let record):
            board(tag: "Today") {
                if let trained {
                    trainedHeadline(trained, record: record)
                    // The day's shape: every set green, a record set gold.
                    if !trained.lifts.isEmpty { trainedTrack(trained) }
                }
                nextRow(caption: "Next time", button: "Start another", workout: workout)
            }
        case .rest:
            board(tag: "Today") {
                if let rest = restRecommended {
                    StateHeadline(kind: .rest, title: "Rest day",
                              line: String(format: "Readiness %d, Back off, after %.1f h of sleep. Rest and your streak is safe.",
                                           rest.readiness, rest.sleep))
                        .accessibilityIdentifier("restDayCard")
                        .onAppear { TrainingLog.noteRecommendedRest() }
                }
                nextRow(caption: "Planned", button: "Train anyway", workout: workout)
            }
        case .comeback:
            let lifts = Lift.comeback
            board(tag: "Welcome back") {
                titleBlock("25-min comeback", lifts.isEmpty
                           ? "A busy week happens. Start light and get the rhythm back."
                           : "\(lifts.count == 1 ? "One lift" : "\(lifts.count) lifts") at 90% of last time. One reminder per missed week, then Bruut goes quiet.")
                if !lifts.isEmpty { rows(lifts, opens: false) }
                ActionButton(title: "Start comeback") {
                    // The comeback's own lifts, without changing today's plan.
                    if !session.isActive, !lifts.isEmpty {
                        session.start(lifts: lifts, name: "Comeback")
                    } else {
                        session.start()
                    }
                }
                .accessibilityIdentifier("startComeback")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("comebackCard")
        case .plan(let deload):
            board(tag: "Today") {
                if deload {
                    StateHeadline(kind: .deload, title: "Deload week", line: "Same lifts, lighter. Recovery is the work.", size: .compact)
                        .accessibilityIdentifier("homeDeload")
                }
                let lifts = workout.items.map(\.shown)
                titleBlock(workout.title, planLine(workout),
                           mark: lifts.isEmpty ? nil : .ring(progress: 0, value: "\(workout.setCount)", unit: "sets"))
                rows(lifts)
                // What START starts: the empty set track, then the button.
                if !lifts.isEmpty {
                    SetTrackLine(track: .empty(lifts.map(\.sets)),
                                 leading: "\(workout.setCount) sets in \(lifts.count) \(lifts.count == 1 ? "lift" : "lifts")",
                                 trailing: "about \(Int((Double(workout.setCount) * 2.5).rounded())) min")
                }
                ActionButton(title: workout.isProgramDay ? "Start \(workout.name.lowercased())" : "Start",
                             note: lifts.first.map { "\($0.name) first" }) { session.start(workout) }
                    .accessibilityLabel("Start workout")
                    .accessibilityIdentifier("startWorkout")
            }
        }
    }

    /// TRAINED with the closed ring and the day's minutes, sets and pounds
    /// in white under the word; NEW RECORD with the plate (a record
    /// outranks done) and the line naming the record.
    private func trainedHeadline(_ t: HomeTrained, record: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if record {
                StateHeadline(kind: .record, title: "New record", line: Self.recordLine(t), mark: .plate)
            } else {
                StateHeadline(kind: .trained, title: "Trained", mark: .ring(progress: 1))
                TrainedStats(trained: t)
                    .padding(.horizontal, Space.g4)
                    .padding(.bottom, Space.g3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(record ? "New record. \(Self.recordLine(t))" : "Trained. \(t.line)")
        .accessibilityIdentifier("trainedBand")
    }

    /// The day's set track under TRAINED or NEW RECORD: "18 of 18 sets" on
    /// the left, the lifts or the records on the right.
    private func trainedTrack(_ t: HomeTrained) -> some View {
        let segments: [[SetTrack.Segment]] = t.lifts.map { lift in lift.map { $0 ? .record : .done } }
        let total = t.lifts.reduce(0) { $0 + $1.count }
        let records = t.lifts.reduce(0) { sum, lift in sum + lift.filter { $0 }.count }
        let right = records > 0
            ? (records == 1 ? "1 record" : "\(records) records")
            : (t.lifts.count == 1 ? "1 lift" : "\(t.lifts.count) lifts")
        return SetTrackLine(track: SetTrack(lifts: segments), leading: "\(total) of \(total) sets", trailing: right)
    }

    /// "Bench Press + 1 more · Push Day · 62 min · 18 sets"
    private static func recordLine(_ t: HomeTrained) -> String {
        guard let first = t.records.first else { return t.line }
        let lifts = t.records.count > 1 ? "\(first) + \(t.records.count - 1) more" : first
        return "\(lifts) · \(t.line)"
    }

    /// The board: the tag and readiness in the header, the why line when
    /// it's open, then the state's own content edge to edge.
    private func board<Content: View>(tag: String, dayOne: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            BoardHeader {
                Text(tag).boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                readiness(dayOne: dayOne)
            }
            if showsWhy, let why = recovery.today?.why {
                Text(why)
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.g4)
                    .padding(.top, Space.g3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            content()
        }
        .boardCard()
    }

    /// The plan's name and line, with its mark on the right when there is
    /// one: the ring of sets, empty before the first, filling as they go.
    private func titleBlock(_ title: String, _ line: String, mark: StateMark? = nil) -> some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.displayTitle)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(line)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let mark { MarkView(mark: mark, size: .hero) }
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g3)
        .padding(.bottom, Space.g2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// The plan as hairline rows, five at most and "+N more". A tap opens
    /// the lifts (the workout preview) unless `opens` is false.
    @ViewBuilder
    private func rows(_ lifts: [Lift], opens: Bool = true) -> some View {
        let shown = Array(lifts.prefix(Self.maxRows))
        let more = lifts.count - shown.count
        let list = VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, lift in
                LiftRow(lift: lift, divider: (i < shown.count - 1) || (more > 0))
            }
            if more > 0 {
                HStack {
                    Text("+\(more) more \(more == 1 ? "lift" : "lifts")").font(.footnote.weight(.semibold))
                    Spacer(minLength: Space.g2)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(Sprint.muted)
                .padding(.horizontal, Space.g4)
                .frame(minHeight: 40)
            }
        }
        .padding(.bottom, Space.g1)
        if opens {
            Button { path.append(Route.workout) } label: { list.contentShape(.rect) }
                .pressFeel()
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens the lifts")
                .accessibilityIdentifier("seeLifts")
        } else {
            list.accessibilityElement(children: .combine)
        }
    }

    /// Trained or resting: the plan stays one quiet tap away.
    private func nextRow(caption: String, button: String, workout: TodayWorkout) -> some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Caps(text: caption)
                Text(workout.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(planLine(workout)).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Space.g2)
            Button(button) { session.start(workout) }
                .buttonStyle(.sprint(.secondary, .medium))
                .fixedSize()
                .accessibilityIdentifier("startWorkout")
        }
        .padding(.horizontal, Space.g4)
        .padding(.vertical, Space.g3)
    }

    /// Readiness as a quiet tag on the board's header: the band's dot, the
    /// score and the word, flat. Tap it for the one-line why. Without a
    /// score today, the tag says what readiness is waiting for.
    @ViewBuilder
    private func readiness(dayOne: Bool) -> some View {
        if let today = recovery.today {
            let score = today.score
            let verdict = today.band.word
            Button {
                Motion.perform(Motion.settle, reduceMotion: reduceMotion) { showsWhy.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Circle().fill(today.band.tint).frame(width: 8, height: 8)
                    Text("\(score)").font(.numeral(17))
                    Text(verdict).font(.footnote.weight(.bold)).lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(Sprint.muted)
                        .rotationEffect(.degrees(showsWhy ? 180 : 0))
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Color.white.opacity(0.07), in: .capsule)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Readiness \(score), \(verdict)")
            .accessibilityHint(showsWhy ? Text("Hides why") : Text("Shows why"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(dayOne ? "dayOneReadiness" : "readinessChip")
        } else if !recovery.loaded && !healthOff {
            SkeletonGate { SkeletonBlock(width: 96, height: 28, radius: 14) }
        } else {
            // No readiness today: a quiet tag saying what it waits for, never
            // a number. Tap it for what readiness needs.
            ReadinessTag(recovery: recovery, identifier: dayOne ? "dayOneReadiness" : "readinessEmpty") { explainsReadiness = true }
        }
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

/// The plain trained day's numbers under TRAINED, in white: minutes, sets
/// and pounds lifted, only the ones there are.
private struct TrainedStats: View {
    let trained: HomeTrained

    var body: some View {
        // One row; stacked when the text is too big for it.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.g4) {
                stats
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: Space.g1) { stats }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var stats: some View {
        if let minutes = trained.minutes, minutes > 0 {
            IconStat(mark: .symbol("stopwatch"), value: "\(minutes)", label: "min", size: 20, tint: Color.white)
        }
        if trained.sets > 0 {
            IconStat(mark: .symbol("square.stack.3d.up.fill"), value: "\(trained.sets)",
                     label: trained.sets == 1 ? "set" : "sets", size: 20, tint: Color.white)
        }
        if trained.volume > 0 {
            IconStat(mark: .symbol("chart.bar.fill"),
                     value: trained.volume.formatted(.number.grouping(.automatic)),
                     label: "lb", size: 20, tint: Color.white)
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
