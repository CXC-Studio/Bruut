import SwiftUI

/// The Train tab (mockups/app-v1 t-train.js): Home's header; the program
/// card with this week's days, the chosen day's lifts and its key (START
/// today, TRAIN NOW on the next program day once today is settled, View
/// workout on a day trained); then Your routines and Library. The week and
/// the day come from Home's own context, so the two tabs agree.
struct TrainView: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.workoutZoom) private var workoutZoom
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.tabTops) private var tops
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("firstWorkoutDone") private var firstDone = true
    @AppStorage(SavedRoutines.key) private var routinesData = Data()
    /// The screenshot walk's "editor" stage opens the routine editor.
    @State private var editing = false
    @State private var waveDone = TrainView.hasFinishedWave
    private static var hasFinishedWave: Bool {
        (Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-waveDone")) ||
            UserDefaults.standard.bool(forKey: "waveDonePending")
    }
    @State private var welcomeDays: Int? = {
        guard let d = TrainingLog.daysSinceLast(), d >= TrainingLog.returnDays else { return nil }
        return d
    }()
    /// The day chosen in the strip; nil is today.
    @State private var picked: Int?
    @State private var visit: Date?
    @State private var preview: RoutineReference?
    @State private var creating = false
    @State private var quickLog = false
    @State private var reorderFailed = false
    @State private var comebackChanged = false
    @State private var reloads = 0
    /// The screen, safe areas included: it picks the sizes.
    @State private var screen = CGSize(width: 402, height: 874)
    /// The week complete (S7), while it plays: today's tile fill, 0 to 1.
    @State private var weekFill: CGFloat?
    /// The empty workout's page (t-empty).
    @State private var emptyPage = false
    /// Where the day's card ends, where all above Your routines ends, and
    /// how tall the page shows, in the page's own points: they place the
    /// two section heads after them (`TrnFold`).
    @State private var cardEnd: CGFloat = 0
    @State private var aboveEnd: CGFloat = 0
    @State private var pageHeight: CGFloat = 0
    @Environment(\.navRoom) private var navRoom
    nonisolated private static let pageSpace = "trainPage"

    private var quiet: Bool { session.hasStoppedWork || NotificationPlanner.isSuppressed }

    var body: some View {
        let _ = reloads
        let _ = session.historyRevision
        let _ = routinesData
        let _ = program
        let m = BruutMetrics.pick(height: screen.height)
        let grid = HomeGrid.pick(height: screen.height)
        let model = TrnTabModel.make(session: session, program: program, firstDone: firstDone, quiet: quiet)
        let today = model.ctx.today
        let shown = min(6, max(0, picked ?? today))
        let day = model.row[shown]
        let card = HomeBuild.day(shown, model.ctx, session: session)
        let line = TrnTabRules.line(day: day, card: card, today: today, quiet: quiet, hasRoutine: model.routine != nil)
        let key = TrnTabRules.key(day: day, card: card, quiet: quiet, active: session.isActive,
                                  waves: session.today.isWaves)
        let plans = SavedRoutines.shown
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TrnTabHeader(date: model.ctx.now, sub: model.program == nil ? model.headerLine : model.weekLine, m: m,
                             program: model.program, open: { openProgram(model) })
                    .padding(.horizontal, m.gutter)
                    .id("trainTop")
                // Build 30: Home's week strip in Home's place, with a program
                // or without; the card under it is the tab's one hero.
                TrnDayStrip(days: model.row, selected: shown, m: m, fill: weekFill,
                            behind: BruutColor.homePage) { i in select(i, today: model.ctx.today) }
                    .padding(.horizontal, m.gutter)
                    .padding(.top, grid.strip)
                VStack(alignment: .leading, spacing: 0) {
                    programCard(model, line: line, key: key, card: card, shown: shown, m: m, grid: grid)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.frame(in: .named(Self.pageSpace)).maxY
                        } action: { cardEnd = $0 }
                        // Home's card sits this far under its strip too.
                        .padding(.top, grid.section)
                    comingUp(model, m: m)
                    if !quiet, let n = currentNotice() {
                        noticeRow(n, m: m)
                    }
                }
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .named(Self.pageSpace)).maxY
                } action: { aboveEnd = $0 }
                routines(plans, logs: model.ctx.logs, m: m)
                library(m)
            }
            .environment(\.trnMetrics, TrnMetrics(m: m))
            .padding(.top, 4)
            .coordinateSpace(.named(Self.pageSpace))
            .clearsNav()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { pageHeight = $0 }
        .scrollIndicators(.hidden)
        .tabTop(.train)
        // The screenshot walk's look at the tab's foot (-homeScrolled).
        .defaultScrollAnchor(HomeDemo.scrolled ? .bottom : nil)
        .bruutRefresh { await reload() }
        .statusFade(BruutColor.page)
        .bruutBackground(BruutColor.page)
        .navigationDestination(item: $visit) { date in TrainingVisitPage(date: date) }
        .navigationDestination(item: $preview) { ref in
            if let routine = SavedRoutines.resolve(ref) {
                LibraryWorkout(title: routine.name, routine: routine)
            } else {
                PlansView()
            }
        }
        .navigationDestination(isPresented: $creating) { PlanEditorSheet(newPlan: true) }
        .navigationDestination(isPresented: $editing) { PlanEditorSheet() }
        .navigationDestination(for: TrainNotice.self) { n in noticePage(n) }
        .sheet(isPresented: $quickLog) { ManualTrainingView() }
        .alert("Couldn’t reorder routines", isPresented: $reorderFailed) { Button("Close", role: .cancel) {} }
        .alert("Workout updated", isPresented: $comebackChanged) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your plan or equipment changed. Check today’s workout before starting.")
        }
        // Another tab and back: the card opens on today.
        .onChange(of: tops.train) { _, _ in picked = nil }
        .onChange(of: model.ctx.today) { _, _ in picked = nil }
        .onGeometryChange(for: CGSize.self) { proxy in
            CGSize(width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                   height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom)
        } action: { size in
            screen = size
        }
        .onAppear {
            reloads += 1
            if ScreenStage.screen == "editor" { editing = true }
        }
        .task { await weekMoment() }
        .navigationDestination(isPresented: $emptyPage) { TrnEmptyWorkout() }
    }

    /// S7 on Train, once a week: the first visit after the workout that
    /// completes the program's week. 300 ms: the count rolls on and today's
    /// tile fills from its foot; 600 ms: Full.
    private func weekMoment() async {
        let model = TrnTabModel.make(session: session, program: program, firstDone: firstDone, quiet: quiet)
        let today = model.ctx.today
        guard !Motion.uiTesting,
              TrnWeekFill.due(planned: model.planned, done: model.done,
                              todayDone: model.row[safe: today]?.look == .done,
                              weekStart: model.ctx.weekStart, played: TrnWeekFill.played) else { return }
        TrnWeekFill.markPlayed(model.ctx.weekStart)
        weekFill = 0
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { weekFill = nil; return }
        withAnimation(BruutSpring.pick(BruutSpring.fill, reduceMotion: reduceMotion)) { weekFill = 1 }
        try? await Task.sleep(for: .milliseconds(300))
        Feel.play(.full)
        try? await Task.sleep(for: .milliseconds(400))
        weekFill = nil
    }

    private func reload() async {
        waveDone = Self.hasFinishedWave
        reloads += 1
    }

    // MARK: The program card

    private func openProgram(_ model: TrnTabModel) {
        Feel.selection()
        if let name = model.program { path.append(Route.program(name)) } else { path.append(Route.programs) }
    }

    private func programCard(_ model: TrnTabModel, line: TrnDayLine, key: TrnDayKey, card: HomeCardModel,
                             shown: Int, m: BruutMetrics, grid: HomeGrid) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // With a program its name heads the tab (build 27); with none,
            // the card says so and opens the programs.
            if model.program == nil {
                Button {
                    openProgram(model)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        TrnLabel(text: model.label.text, note: weekFill == 0 ? model.doneNote(back: 1) : model.label.note,
                                 chevron: true)
                        if let name = model.program {
                            Text.tight(name, -0.04 * m.title)
                                .font(BruutFont.wide(m.title, type))
                                .foregroundStyle(BruutColor.text)
                                .lineLimit(type.isAccessibilitySize ? 3 : 1)
                                .minimumScaleFactor(0.6)
                                .frame(minHeight: m.small ? 30 : 32, alignment: .leading)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityElement(children: .combine)
                .accessibilityHint(model.program == nil ? "Choose a program" : "Open your program")
                .accessibilityIdentifier("changeProgram")
            }

            Group {
                if card.rows.isEmpty {
                    TrnDayLineView(line: line, m: m, action: lineAction(line, model: model, shown: shown))
                        .padding(.top, model.program == nil ? (m.small ? 8 : 10) : 0)
                } else {
                    TrnDayLifts(line: line, card: card, keyed: key != .none, m: m,
                                action: lineAction(line, model: model, shown: shown), hero: model.program != nil)
                        .padding(.top, model.program == nil ? (m.small ? 8 : 10) : 0)
                }
                dayKey(key, card: card, model: model, shown: shown, m: m)
            }
            .id(shown)
            .transition(.opacity)
        }
        // Home's card has the same margin, so Start is one width on both.
        .padding(grid.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if model.program != nil, !card.rows.isEmpty, !type.isAccessibilitySize { TrnHeroArt() }
        }
        .bruutHero()
        .padding(.horizontal, m.gutter)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trainProgramCard")
    }

    /// A tap on a day shows its line; today again goes back to today.
    private func select(_ index: Int, today: Int) {
        let next: Int? = index == today ? nil : index
        guard next != picked else { return }
        Feel.selection()
        withAnimation(BruutSpring.pick(BruutSpring.page, reduceMotion: reduceMotion)) { picked = next }
    }

    private func lineAction(_ line: TrnDayLine, model: TrnTabModel, shown: Int) -> (() -> Void)? {
        switch line.opens {
        case .nothing:
            return nil
        case .preview:
            return {
                Feel.selection()
                if shown == model.ctx.today, let routine = model.routine { preview = routine.reference }
                else { path.append(Route.workout) }
            }
        case .logger:
            return {
                Feel.selection()
                if session.isActive { session.showsLogger = true } else { path.append(CalendarLink()) }
            }
        case .calendar:
            return { Feel.selection(); path.append(CalendarLink()) }
        case .visit(let date):
            return { Feel.selection(); visit = date }
        case .day(let i):
            return { select(i, today: model.ctx.today) }
        }
    }

    /// The key sits close under the day's line, and Home's 14 under a list.
    private func keyGap(_ card: HomeCardModel, _ m: BruutMetrics) -> CGFloat {
        card.rows.isEmpty ? (m.small ? 4 : 6) : 14
    }

    @ViewBuilder
    private func dayKey(_ key: TrnDayKey, card: HomeCardModel, model: TrnTabModel, shown: Int, m: BruutMetrics) -> some View {
        switch key {
        case .none:
            Color.clear.frame(height: 2)
        case .start(let id):
            Button { start(model) } label: { BruutPlayLabel("Start") }
                .buttonStyle(BruutPrimaryStyle(height: BruutButton.primaryHeight))
                .accessibilityLabel("Start \(card.title)")
                .workoutZoomSource(workoutZoom)
                .accessibilityIdentifier(id)
                .padding(.top, keyGap(card, m))
        case .resume:
            Button {
                Feel.selection()
                session.showsLogger = true
            } label: {
                // Build 29: the rest pill beside the nav keeps the time.
                BruutPlayLabel("Resume")
            }
            .buttonStyle(BruutPrimaryStyle(height: BruutButton.primaryHeight))
            .accessibilityLabel("Resume workout")
            .workoutZoomSource(workoutZoom)
            .accessibilityIdentifier("trainResume")
            .padding(.top, keyGap(card, m))
            // Build 29: while this key (and its rest time) is on screen the
            // workout bar steps aside, so two timers never show at once.
            .onScrollVisibilityChange(threshold: 0.2) { visible in
                TrainResumeShown.shared.visible = visible
            }
            .onDisappear { TrainResumeShown.shared.visible = false }
        case .anyway:
            Button {
                Feel.play(.start)
                session.start(model.workout)
            } label: { Text("Train anyway") }
                .buttonStyle(BruutSecondaryStyle(height: BruutButton.secondaryHeight, onHero: true))
                .workoutZoomSource(workoutZoom)
                .accessibilityLabel("Train anyway")
                .accessibilityIdentifier("trainAnyway")
                .padding(.top, keyGap(card, m))
        case .trainNow:
            Button {
                Feel.play(.start)
                session.start(session.today)
            } label: { Text("Train now") }
                .buttonStyle(BruutSecondaryStyle(height: BruutButton.secondaryHeight, onHero: true))
                .workoutZoomSource(workoutZoom)
                .accessibilityLabel("Train now: \(card.title)")
                .accessibilityIdentifier("trainNow")
                .padding(.top, keyGap(card, m))
        case .view:
            Button {
                Feel.selection()
                visit = model.ctx.date(shown)
            } label: { Text("See workout") }
            .buttonStyle(BruutSecondaryStyle(height: BruutButton.secondaryHeight, onHero: true))
            .accessibilityIdentifier("trainViewWorkout")
            .padding(.top, keyGap(card, m))
        case .program:
            Button {
                Feel.selection()
                path.append(Route.program(model.program ?? ""))
            } label: { Text("View program") }
                .buttonStyle(BruutSecondaryStyle(height: BruutButton.secondaryHeight, onHero: true))
                .accessibilityIdentifier("trainViewProgram")
                .padding(.top, keyGap(card, m))
        case .review(let active):
            Button {
                Feel.selection()
                if active { session.showsLogger = true } else { path.append(CalendarLink()) }
            } label: { Text(active ? "Review log" : "History") }
                .buttonStyle(BruutKeyStyle(height: m.key, ink: BruutColor.text))
                .accessibilityIdentifier("trainReview")
                .padding(.top, keyGap(card, m))
        }
    }

    /// Today's Start, as Home's: day one, the comeback (checked against
    /// what the card showed), a routine, an empty day or the workout.
    private func start(_ model: TrnTabModel) {
        switch model.state {
        case .dayOne:
            Feel.play(.start)
            if Motion.uiTesting, !FirstPlan.lifts.isEmpty, !session.isActive { session.lifts = FirstPlan.lifts }
            session.start()
        case .comeback:
            guard !session.isActive else { return }
            let current = TrainingLog.isLapsed ? Lift.comeback : []
            guard !current.isEmpty, ComebackPreview(model.back) == ComebackPreview(current) else {
                Feel.play(.nope)
                reloads += 1
                comebackChanged = true
                return
            }
            Feel.play(.start)
            session.start(lifts: current, name: "Comeback", comeback: true)
        default:
            if let routine = model.routine {
                guard let fresh = SavedRoutines.resolve(routine.reference) else {
                    Feel.play(.nope)
                    reloads += 1
                    return
                }
                Feel.play(.start)
                session.start(lifts: fresh.liftList, name: fresh.name)
            } else if model.workout.items.isEmpty {
                Feel.play(.start)
                session.startEmpty()
            } else {
                Feel.play(.start)
                session.start(model.workout)
            }
        }
    }

    // MARK: Notices

    /// The one notice, most urgent first.
    private func currentNotice() -> TrainNotice? {
        if let d = welcomeDays, !session.isActive, session.today.isWaves { return .welcomeBack(d) }
        if waveDone { return .waveDone }
        return nil
    }

    private func noticeRow(_ n: TrainNotice, m: BruutMetrics) -> some View {
        Button {
            Feel.selection()
            path.append(n)
        } label: {
            HStack(spacing: 8) {
                Text("\(Text(n.title + ".").font(BruutFont.text(15, .semibold, type)).foregroundStyle(BruutColor.text)) \(Text(n.detail).font(BruutFont.text(15, .medium, type)).foregroundStyle(BruutColor.grey1))")
                Spacer(minLength: 4)
                BruutEndChevron(size: 11, color: BruutColor.grey3)
            }
            .lineLimit(type.isAccessibilitySize ? 4 : 2)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .padding(.horizontal, m.gutter)
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityIdentifier(n.id)
        .padding(.top, 8)
    }

    private func noticePage(_ n: TrainNotice) -> some View {
        TrnPage(title: n.title) {
            TrnTitle(label: n == .waveDone ? "Program" : "Welcome back", title: n.title)
            if case .welcomeBack(let days) = n {
                TrnNote(text: "\(days) days off. Day \(ProgramState.day + 1) is waiting.", size: 15, color: BruutColor.grey1)
                    .padding(.top, 8)
            }
            VStack(alignment: .leading, spacing: 16) {
                switch n {
                case .welcomeBack(let days):
                    WelcomeBackCard(daysOff: days) { percent in
                        UserDefaults.standard.set(percent, forKey: TodayWorkout.comebackKey)
                        welcomeDays = nil
                        var t = Transaction()
                        t.disablesAnimations = true
                        withTransaction(t) {
                            if !path.isEmpty { path.removeLast() }
                            path.append(Route.programDay)
                        }
                    }
                case .waveDone:
                    WaveDoneCard {
                        UserDefaults.standard.set(false, forKey: "waveDonePending")
                        waveDone = false
                        if !path.isEmpty { path.removeLast() }
                    }
                }
            }
            .padding(.horizontal, TrnMetrics.pick(height: screen.height).gutter)
            .padding(.top, 16)
        }
    }

    // MARK: Coming up

    /// The next sessions the program has planned: when, the workout, its
    /// top lift and how long; a tap shows that day (this week) or the
    /// program (next week).
    @ViewBuilder
    private func comingUp(_ model: TrnTabModel, m: BruutMetrics) -> some View {
        let next = model.comingUp()
        let k = TrnMetrics(m: m)
        if !next.isEmpty, !quiet {
            VStack(alignment: .leading, spacing: 0) {
                TrnSection(title: "Coming up", link: model.program == nil ? nil : "Program", linkID: "trainComingProgram",
                           onLink: { openProgram(model) }, top: sectionTop(after: cardEnd, m: m))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(next.enumerated()), id: \.element.id) { i, c in
                        if i > 0 {
                            Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, k.textX - k.gutter).accessibilityHidden(true)
                        }
                        comingRow(c, model: model, m: m)
                    }
                }
                .padding(.horizontal, m.gutter)
                .padding(.top, TrnFold.rowsTop)
            }
        }
    }

    /// The space over a section that starts after `end`: the tab's own, and
    /// more where the nav would cover the section's first row.
    private func sectionTop(after end: CGFloat, m: BruutMetrics) -> CGFloat {
        let top = TrnMetrics(m: m).sectionTop
        guard navRoom > 0, end > 0, pageHeight > 0 else { return top }
        return top + TrnFold.extra(top: end + top, factor: HomeType.factor(type),
                                   navTop: pageHeight - BottomNav.floating(workout: false), solid: NavEdgeFade.solid)
    }

    private func comingRow(_ c: TrnComing, model: TrnTabModel, m: BruutMetrics) -> some View {
        // The date takes the other rows' glyph column, so the words line up.
        let k = TrnMetrics(m: m)
        return Button {
            if c.index < 7 { select(c.index, today: model.ctx.today) } else { openProgram(model) }
        } label: {
            HStack(spacing: k.textX - k.gutter - Self.dateWidth) {
                VStack(spacing: 0) {
                    Text(c.weekday)
                        .font(BruutFont.text(11, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                    Text("\(c.day)")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .monospacedDigit()
                }
                .frame(width: Self.dateWidth)
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.name)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1)
                    if !c.top.isEmpty {
                        Text(c.top)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if let minutes = c.minutes {
                    Text("\(minutes) min")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
                BruutEndChevron(size: 11, color: BruutColor.grey3)
            }
            .frame(minHeight: TrnFold.row)
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trainComing\(c.index)")
    }

    /// "Mon" over "14", at the left of a coming-up row.
    private static let dateWidth: CGFloat = 28

    // MARK: Your routines

    private func routines(_ plans: [SavedPlan], logs: [WorkoutLog], m: BruutMetrics) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: "Your routines", note: plans.isEmpty ? "" : "\(plans.count) saved",
                       link: plans.isEmpty ? (logs.isEmpty ? nil : "Recent") : "All", linkID: "trainPlans",
                       onLink: { Feel.selection(); path.append(Route.plans) }, top: sectionTop(after: aboveEnd, m: m))
            VStack(alignment: .leading, spacing: 0) {
                if plans.isEmpty {
                    TrnNote(text: "None yet")
                        .padding(.vertical, 6)
                }
                ForEach(Array(plans.enumerated()), id: \.offset) { i, plan in
                    let lifts = plan.liftList
                    Button {
                        Feel.selection()
                        preview = plan.reference
                    } label: {
                        TrnRow(title: plan.name, sub: TrnWords.liftsAndMinutes(lifts)) {
                            BruutLiftIcon(key: BruutIcons.key(lift: lifts.first?.name ?? plan.name), size: 22,
                                          color: BruutColor.grey1)
                        }
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityIdentifier("routine-\(i)")
                    .contextMenu {
                        if i > 0 { Button("Move up") { reorderFailed = !SavedRoutines.move(plan, by: -1) } }
                        if i + 1 < plans.count { Button("Move down") { reorderFailed = !SavedRoutines.move(plan, by: 1) } }
                    }
                }
                Button {
                    Feel.selection()
                    creating = true
                } label: {
                    TrnRow(title: "New routine", last: true) { TrnGlyph(kind: .plus) }
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityIdentifier("newRoutine")
            }
            .padding(.top, 4)
            .accessibilityIdentifier("yourPlans")
        }
    }

    // MARK: Library

    private func library(_ m: BruutMetrics) -> some View {
        let ready = !session.isActive && !quiet
        return VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: "Library")
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    Feel.selection()
                    path.append(Route.programs)
                } label: {
                    TrnRow(title: "Programs", value: "\(TrainingProgram.all.count)") { TrnGlyph(kind: .program) }
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityIdentifier("trainPrograms")
                Button {
                    Feel.selection()
                    path.append(Route.library(dumbbells: false))
                } label: {
                    TrnRow(title: "Exercises", value: "\(ExerciseLibrary.everything.count)", last: !ready) {
                        BruutLiftIcon(key: "bench", size: 22, color: BruutColor.grey1)
                    }
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityIdentifier("exerciseLibrary")
                if ready {
                    Button {
                        // Under way: back to it. Otherwise pick lifts, then START.
                        if session.isActive {
                            Feel.selection()
                            session.showsLogger = true
                        } else {
                            Feel.selection()
                            emptyPage = true
                        }
                    } label: {
                        TrnRow(title: "Empty workout") { TrnGlyph(kind: .watch) }
                    }
                    .buttonStyle(BruutPressStyle())
                    .workoutZoomSource(workoutZoom)
                    .accessibilityIdentifier("trainEmpty")
                    Button {
                        Feel.selection()
                        quickLog = true
                    } label: {
                        TrnRow(title: "Quick log", sub: "A set done without the logger", last: true) { TrnGlyph(kind: .log) }
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityIdentifier("quickLog")
                }
            }
            .padding(.top, 4)
        }
    }
}

/// The program's notices, opened from the program tile's line.
/// The program's notices: a line on Train that opens a page.
enum TrainNotice: Identifiable, Hashable {
    case welcomeBack(Int)
    case waveDone

    var id: String {
        switch self {
        case .welcomeBack: "welcomeBack"
        case .waveDone: "waveDone"
        }
    }

    var title: String {
        switch self {
        case .welcomeBack: "Welcome back"
        case .waveDone: "Wave \(max(1, ProgramState.wave - 1)) done"
        }
    }

    /// The words after the title on Train's line.
    var detail: String {
        switch self {
        case .welcomeBack(let days): "\(days) days off: ease in"
        case .waveDone: WaveDoneCard.summary
        }
    }

    /// The tile's line while the notice waits.
    var line: TileWords {
        switch self {
        case .welcomeBack(let days): TileWords([.bold("Welcome back."), .plain(" \(days) days off: ease in ›")])
        case .waveDone: TileWords([.bold("\(title)."), .plain(" \(WaveDoneCard.summary) ›")])
        }
    }
}

// MARK: - The board's state

/// Everything the tab shows, worked out once a redraw from the log, the
/// program and the session.
struct TrainBoardState {
    let days: [TrainDay]
    let today: TrainToday
    let todayIndex: Int
    let weekStart: Date
    let week: HomeWeek
    /// This week's trained days, 0 for Monday.
    let trained: Set<Int>
    let plan: [Character]?
    let hasVolume: Bool
    /// Today's workout, the one Start opens (`WorkoutSession.today`), read once.
    let todayWorkout: TodayWorkout

    static func make(now: Date, session: WorkoutSession, program: String, firstDone: Bool,
                     restRecommended: Bool) -> TrainBoardState {
        let cal = TrainingLog.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        let todayIndex = min(6, max(0, cal.dateComponents([.day], from: start, to: cal.startOfDay(for: now)).day ?? 0))
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        var trained = Set(logs.filter { $0.date >= start && $0.date <= now }
            .compactMap { cal.dateComponents([.day], from: start, to: cal.startOfDay(for: $0.date)).day })
        // The walk's "not trained yet" leaves today's demo workout out.
        if Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-untrainedToday") { trained.remove(todayIndex) }
        let trainedToday = trained.contains(todayIndex)
        var plan: [Character]? = ProgramRun.activeWeek(program)
        if let demo = HomeDemo.week, plan != nil { plan = demo.plan }
        let target = TrainingLog.summary(now: now).current?.target ?? TrainingLog.target
        let week = HomeWeek.make(trained: trained, plan: plan, today: todayIndex, target: target)
        let workout = session.today
        let day = HomeDay.resolve(firstDone: firstDone, active: session.isActive, trainedToday: trainedToday,
                                  recordToday: false, lapsed: false, restRecommended: restRecommended,
                                  deload: workout.deload, restPlanned: week.restsToday)
        let today = TrainToday.from(day)
        let days = TrainDays.make(trained: trained, plan: plan, today: todayIndex, state: today)
        return TrainBoardState(days: days, today: today, todayIndex: todayIndex, weekStart: start, week: week,
                               trained: trained, plan: plan, hasVolume: logs.contains { $0.volume > 0 },
                               todayWorkout: workout)
    }

    private var cal: Calendar { TrainingLog.calendar }

    /// The day's date.
    func date(_ index: Int) -> Date {
        cal.date(byAdding: .day, value: index, to: weekStart) ?? weekStart
    }

    /// The day of the month.
    func dayNumber(_ index: Int) -> Int {
        cal.component(.day, from: date(index))
    }

    // MARK: The initials

    func initials(now: Date) -> [TrainInitial] {
        let fullNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        var openedNext = false
        return days.map { d in
            let dot: TrainInitial.Dot
            switch d.kind {
            case .trained: dot = .done
            case .today: dot = .today
            case .rest: dot = .rest
            case .planned: dot = .toCome
            }
            let opens = d.nextWeek && !openedNext && days.contains(where: { !$0.nextWeek })
            if d.nextWeek { openedNext = true }
            let label = d.isToday ? "TODAY" : "\(HomeWeek.names[d.weekday].uppercased()) \(dayNumber(d.index))"
            let state: String = switch d.kind {
            case .trained: "trained"
            case .today: "today"
            case .rest: "rest day"
            case .planned: "planned"
            }
            return TrainInitial(id: d.index, letter: HomeWeek.letters[d.weekday], label: label, dot: dot,
                                isToday: d.isToday, opensNextWeek: opens,
                                spoken: "\(fullNames[d.weekday]) \(dayNumber(d.index))\(d.isToday ? ", today" : ""), \(state)")
        }
    }

    // MARK: Words

    /// The day's short name: "Pull" for "Pull · deadlift", "Workout" for the
    /// plan's stand-in.
    static func shortName(_ name: String) -> String {
        let n = name == TodayPlan.defaultName || name.isEmpty ? "Workout" : name
        return HomeName.short(n)
    }

    /// Today's workout's short name, as Start says it.
    func todayName(session: WorkoutSession) -> String {
        if session.isActive { return Self.shortName(session.title) }
        return Self.shortName(todayWorkout.name)
    }

    /// The workout a day to come holds: the one Start opens next for `ahead`
    /// 0, else the program's day that many on. Your own plan comes round
    /// again as it is.
    func workout(ahead k: Int, session: WorkoutSession) -> TodayWorkout? {
        let base = todayWorkout
        if k == 0 { return base }
        if let w = TodayWorkout.ahead(k) { return w }
        return base.isProgramDay ? nil : base
    }

    /// "NEXT Push · Mon · lighter week": the next day to come.
    func nextWords(now: Date, session: WorkoutSession) -> (name: String, detail: String) {
        guard let next = TrainDays.next(in: days), let k = next.ahead else {
            return (Self.shortName(session.isActive ? session.title : todayWorkout.name), "your plan")
        }
        let w = workout(ahead: k, session: session)
        var detail = TrainTileRules.when(dayIndex: next.index, today: todayIndex)
        if detail.hasPrefix("on ") { detail.removeFirst(3) }
        if w?.deload == true { detail += " · lighter week" }
        return (Self.shortName(w?.name ?? "Workout"), detail)
    }

    // MARK: A card

    func cardModel(_ day: TrainDay, now: Date, session: WorkoutSession, restRecommended: Bool) -> TrainCardModel {
        let weekday = day.weekday
        let number = dayNumber(day.index)
        if day.isToday && (session.hasStoppedWork || NotificationPlanner.isSuppressed) {
            let eyebrow = TrainCardWords.eyebrow(weekday: weekday, day: number, tail: "Today")
            let title = session.pausedForSafety || !session.isActive ? "Stopped" : "Review"
            let detail = session.isActive ? "\(session.setsDone) completed sets" : "View your workout history."
            var card = TrainCardModel(id: day.index, kind: .rest, eyebrow: eyebrow, title: title,
                                      spoken: "\(eyebrow). \(title). \(detail)")
            card.sentence = TileWords([.plain(detail)])
            card.opens = session.isActive ? .preview : .calendar
            card.identifier = "trainStopped"
            return card
        }
        switch day.kind {
        case .trained:
            return trainedCard(day, now: now)
        case .rest:
            return restCard(day, now: now, session: session, restRecommended: restRecommended)
        case .today:
            if session.isActive { return underWayCard(day, session: session) }
            var m = planCard(todayWorkout, id: day.index,
                             eyebrow: TrainCardWords.eyebrow(weekday: weekday, day: number, tail: "Today"))
            m.opens = .preview
            m.identifier = "trainPlan"
            return m
        case .planned(let k):
            guard let w = workout(ahead: k, session: session) else {
                return TrainCardModel(id: day.index, kind: .plan,
                                      eyebrow: TrainCardWords.eyebrow(weekday: weekday, day: number, tail: nil),
                                      title: "Planned", spoken: "Planned")
            }
            let tail = w.deload ? "Lighter week" : nil
            return planCard(w, id: day.index, eyebrow: TrainCardWords.eyebrow(weekday: weekday, day: number, tail: tail))
        }
    }

    /// "WEEK 3 · 95%" on a waves day, "LIGHTER · 60%" on its lighter week,
    /// the program's week elsewhere.
    static func weekCaps(_ w: TodayWorkout) -> String? {
        guard w.isProgramDay, let week = w.week else { return nil }
        if w.isWaves {
            let tops = [85, 90, 95, 60]
            let i = min(3, max(0, week))
            return i == 3 ? "Lighter · \(tops[i])%" : "Week \(i + 1) · \(tops[i])%"
        }
        if w.deload { return "Lighter week" }
        return w.weekText
    }

    /// A row's weight and its small caps unit: "LB", "EACH", "ASSIST", none.
    static func weight(_ lift: Lift, top: Int) -> (value: String, unit: String?) {
        let w = lift.boardWeight(top)
        if w.value == "BW" || w.value == "–" { return (w.value, nil) }
        switch w.unit {
        case "each": return (w.value, "EACH")
        case "assist": return (w.value, "ASSIST")
        default: return (w.value, Units.current.caps)
        }
    }

    private func planCard(_ w: TodayWorkout, id: Int, eyebrow: String) -> TrainCardModel {
        var stats: [TrainStat] = []
        if let m = TrainPace.estimate(w) { stats.append(TrainStat(value: "\(m)", word: "min")) }
        stats.append(TrainStat(value: "\(w.setCount)", word: w.setCount == 1 ? "set" : "sets"))
        let lifts: [TrainCardModel.LiftLine] = w.items.map { item in
            let wt = Self.weight(item.lift, top: item.top)
            return TrainCardModel.LiftLine(name: item.lift.name, glyph: item.lift.glyph,
                                           scheme: TrainCardWords.scheme(reps: item.sets.map(\.reps), allOut: item.topRow?.allOut ?? false, topReps: item.topRow?.reps, weights: item.sets.map(\.weight)),
                                           weight: wt.value, unit: wt.unit, done: false,
                                           sets: TrainCardWords.sets(item.sets.map { (weight: $0.weight, reps: $0.reps, allOut: $0.allOut) }))
        }
        var m = TrainCardModel(id: id, kind: .plan, eyebrow: eyebrow, title: Self.shortName(w.name),
                               spoken: "\(eyebrow). \(Self.shortName(w.name)). \(w.items.count) lifts")
        m.right = Self.weekCaps(w).map { .caps($0) } ?? .none
        m.stats = stats
        m.lifts = lifts
        return m
    }

    private func underWayCard(_ day: TrainDay, session: WorkoutSession) -> TrainCardModel {
        let eyebrow = TrainCardWords.eyebrow(weekday: day.weekday, day: dayNumber(day.index), tail: "Under way")
        let lifts: [TrainCardModel.LiftLine] = session.lifts.map { lift in
            let list = session.sets[lift.id] ?? []
            let done = list.filter(\.done).count
            let wt = Self.weight(lift, top: session.plannedTop(lift))
            return TrainCardModel.LiftLine(name: lift.name, glyph: lift.glyph, scheme: "\(done) of \(list.count) sets",
                                           weight: wt.value, unit: wt.unit, done: !list.isEmpty && done == list.count)
        }
        let title = Self.shortName(session.title)
        var m = TrainCardModel(id: day.index, kind: .plan, eyebrow: eyebrow, title: title,
                               spoken: "\(eyebrow). \(title). \(session.setsDone) of \(session.setsTotal) sets")
        m.stats = [TrainStat(value: "\(session.setsDone)", word: "of \(session.setsTotal) sets")]
        m.lifts = lifts
        m.identifier = "trainUnderWay"
        return m
    }

    /// The day's saved workouts, from the log: what was lifted.
    private func trainedCard(_ day: TrainDay, now: Date) -> TrainCardModel {
        TrainCardModel.trained(on: date(day.index), id: day.index, now: now, calendar: cal)
    }

    /// Today's rest: the week so far and the next day.
    private func restCard(_ day: TrainDay, now: Date, session: WorkoutSession, restRecommended: Bool) -> TrainCardModel {
        let eyebrow = TrainCardWords.eyebrow(weekday: day.weekday, day: dayNumber(day.index), tail: "Today")
        let next = TrainDays.next(in: days)
        let nextWorkout = next.flatMap { d in d.ahead.flatMap { workout(ahead: $0, session: session) } }
        let nextInfo: (name: String, when: String)? = next.map { d in
            (Self.shortName(nextWorkout?.name ?? "Workout"), TrainTileRules.when(dayIndex: d.index, today: todayIndex))
        }
        var m = TrainCardModel(id: day.index, kind: .rest, eyebrow: eyebrow, title: "Rest day",
                               spoken: "\(eyebrow). Rest day")
        m.sentence = TrainTileRules.restLine(done: week.done, target: week.target, next: nextInfo)
        var lines: [TrainCardModel.WeekLine] = []
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let allSets = PlateWall.currentSets(now: now)
        for i in trained.sorted() where i < todayIndex {
            let dayStart = date(i)
            let dayLogs = logs.filter { cal.isDate($0.date, inSameDayAs: dayStart) && $0.date <= now }
            let starts = Set(dayLogs.map(\.date))
            let lifts = TrainDoneLift.lifts(allSets.filter { starts.contains($0.date) })
            let shown = lifts.first(where: \.record) ?? lifts.first
            let top = shown.map { "\($0.labeledValue()) \($0.tail(pair: SetStyle.of($0.name) == .pair))" } ?? ""
            lines.append(TrainCardModel.WeekLine(id: i, caps: "\(HomeWeek.names[i % 7].uppercased()) \(dayNumber(i))",
                                                 name: Self.shortName(dayLogs.last?.name ?? "Workout"), top: top,
                                                 done: true, record: shown?.record ?? false, glyph: .barbell))
        }
        if let next, let w = nextWorkout {
            let first = w.items.first
            let top: String = first.map { item in
                let last = item.topRow
                let reps = last.map { "\($0.reps)\($0.allOut ? "+" : "")" } ?? ""
                return item.top > 0 ? "\(Units.number(item.top)) × \(reps)" : "\(reps) reps"
            } ?? ""
            lines.append(TrainCardModel.WeekLine(id: next.index, caps: "\(HomeWeek.names[next.weekday].uppercased()) \(dayNumber(next.index))",
                                                 name: Self.shortName(w.name), top: top, done: false, record: false,
                                                 glyph: first?.lift.glyph ?? .barbell))
        }
        m.week = lines
        return m
    }

    // MARK: The program tile

    func tile(now: Date, session: WorkoutSession) -> TrainTile {
        let next = TrainDays.next(in: days)
        let nextWorkout = next.flatMap { d in d.ahead.flatMap { workout(ahead: $0, session: session) } }
        let nextInfo: (name: String, when: String)? = next.map { d in
            (Self.shortName(nextWorkout?.name ?? "Workout"), TrainTileRules.when(dayIndex: d.index, today: todayIndex))
        }
        guard let program = TodayWorkout.chosenProgram, todayWorkout.isProgramDay else {
            return TrainTile(caps: "My plan · \(Self.shortName(todayWorkout.name))", action: "Pick a program",
                             bars: TrainTileRules.targetBars(done: week.done, target: week.target),
                             line: TrainTileRules.planLine(done: week.done, target: week.target))
        }
        let current = todayWorkout
        if program.kind == .waves {
            let caps = "\(program.name) · wave \(ProgramState.wave)"
            // The waves day the line is about: today's while today is to do,
            // else the next one to come.
            let pending = self.today.pending
            let w: TodayWorkout? = pending ? current : nextWorkout
            let when: String = pending ? "today" : (next.map { TrainTileRules.when(dayIndex: $0.index, today: todayIndex) } ?? "next time")
            let waveWeek = w?.week ?? ProgramState.week
            let dayIndex = w?.day ?? ProgramState.day
            let lift = MainLift.allCases[min(3, max(0, dayIndex))]
            let top = w?.topSet.map { (weight: $0.weight, reps: $0.reps) }
            let eased = (1...100).contains(w?.comeback ?? 0)
            let line = TrainTileRules.wavesLine(week: waveWeek, lift: lift.rawValue, trainingMax: lift.trainingMax, lower: lift.lower,
                                                top: top, eased: eased, when: when, bar: Loading.barPounds, plates: Loading.plates)
            return TrainTile(caps: caps, action: "Change",
                             bars: TrainTileRules.wavesBars(week: ProgramState.week, weekDone: false), line: line)
        }
        let line = TrainTileRules.nextLine(today: self.today, todayName: Self.shortName(current.name), next: nextInfo)
        if let weeks = current.weeks, weeks > 1, let wk = current.week {
            return TrainTile(caps: "\(program.name) · \(current.weekText ?? "")", action: "Change",
                             bars: TrainTileRules.blockBars(week: wk, weeks: weeks, lighterLast: current.note != nil || current.deload),
                             line: line)
        }
        let plan = self.plan ?? ProgramRun.week(for: program)
        return TrainTile(caps: "\(program.name) · \(current.weekText ?? "this week")", action: "Change",
                         bars: TrainTileRules.dayBars(plan: plan, trained: trained, today: todayIndex,
                                                      todayDone: self.today == .done),
                         line: line)
    }
}

// MARK: - The card

/// What one card shows.
struct TrainCardModel: Identifiable {
    enum Kind { case plan, trained, rest }
    enum Right { case none, caps(String), trained }
    enum Opens { case nothing, preview, calendar }

    struct LiftLine: Identifiable {
        let name: String
        let glyph: EquipmentGlyph.Kind
        let scheme: String
        let weight: String
        let unit: String?
        let done: Bool
        /// Each set, when their weights differ ("160 × 5 · 185 × 5 · 235
        /// × 1+"), for a tall row.
        var sets: String? = nil
        var id: String { name + scheme }
    }

    struct DoneLine: Identifiable {
        let name: String
        let scheme: String
        let value: String
        let tail: String
        let record: Bool
        var id: String { name }
    }

    struct WeekLine: Identifiable {
        let id: Int
        let caps: String
        let name: String
        let top: String
        let done: Bool
        let record: Bool
        let glyph: EquipmentGlyph.Kind
    }

    let id: Int
    let kind: Kind
    let eyebrow: String
    let title: String
    let spoken: String
    var right: Right = .none
    var stats: [TrainStat] = []
    var sentence: TileWords? = nil
    var lifts: [LiftLine] = []
    var done: [DoneLine] = []
    var week: [WeekLine] = []
    var opens: Opens = .nothing
    var identifier: String? = nil

    /// Where the rows start, from the card's top, and their natural height.
    var rowsTop: CGFloat {
        switch kind {
        case .plan: 96
        case .trained: 114
        case .rest: 128
        }
    }

    var naturalRow: CGFloat { kind == .trained ? TrainLook.doneRowHeight : TrainLook.rowHeight }

    var rowCount: Int {
        switch kind {
        case .plan: lifts.count
        case .trained: done.count
        case .rest: week.count
        }
    }
}

extension TrainCardModel {
    /// A day trained, from the log: its saved workouts and what was
    /// lifted, as Train's trained face shows it. The Calendar's picked day
    /// is the same card.
    static func trained(on dayStart: Date, id: Int, now: Date, calendar cal: Calendar) -> TrainCardModel {
        // Select by calendar start day. A valid Finish can be after midnight.
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let allSets = PlateWall.currentSets(now: now)
        let summary = HomeTrained.today(logs: logs, sets: allSets, now: now, calendar: cal, day: dayStart)
        let starts = Set(logs.filter { cal.isDate($0.date, inSameDayAs: dayStart) }.map(\.date))
        let lifts = TrainDoneLift.lifts(allSets.filter { starts.contains($0.date) })
        let time = (summary?.finished ?? starts.max()).map { $0.formatted(date: .omitted, time: .shortened) }
        let weekday = (cal.component(.weekday, from: dayStart) - cal.firstWeekday + 7) % 7
        let eyebrow = TrainCardWords.eyebrow(weekday: weekday, day: cal.component(.day, from: dayStart), tail: time)
        let title = TrainBoardState.shortName(summary?.name ?? "Workout")
        var m = TrainCardModel(id: id, kind: .trained, eyebrow: eyebrow, title: title,
                               spoken: "\(eyebrow). \(title). Trained")
        m.right = .trained
        if let s = summary {
            m.stats = HomeTrainedRows.rows(minutes: s.minutes, volume: s.volume, sets: s.sets, records: s.records.count)
                .map { TrainStat(value: $0.value, word: $0.word, gold: $0.gold) }
        }
        m.done = lifts.map { l in
            TrainCardModel.DoneLine(name: l.name, scheme: l.scheme, value: l.labeledValue(),
                                    tail: l.tail(pair: SetStyle.of(l.name) == .pair), record: l.record)
        }
        m.opens = .calendar
        return m
    }
}

/// How many rows fit a card and how tall they are: rows tighten from their
/// natural height to 34, then to 32, then the last becomes "+ 2 more" and
/// the rows left share the room it leaves (up to their natural height), so
/// no band is left under them. With room to spare (a short day on a tall
/// card) they grow up to `most`, so the room goes to the rows instead of an
/// empty band under them.
enum TrainRowFit {
    static func fit(available: CGFloat, count: Int, natural: CGFloat,
                    most: CGFloat? = nil) -> (shown: Int, height: CGFloat, more: Int) {
        guard count > 0 else { return (0, natural, 0) }
        let each = available / CGFloat(count)
        if each >= TrainLook.rowMin { return (count, min(max(natural, most ?? natural), each), 0) }
        if each >= TrainLook.rowTight { return (count, each, 0) }
        let shown = min(count, max(1, Int((available - TrainLook.rowMin) / TrainLook.rowMin)))
        let share = (available - TrainLook.rowMin) / CGFloat(shown)
        return (shown, min(natural, max(TrainLook.rowMin, share)), count - shown)
    }

    /// How tall Train's rows may grow on its tall card: a day of three lifts
    /// or fewer up to 84 a row, where each set shows, a longer day up to 14
    /// over its natural height.
    static func most(count: Int, natural: CGFloat, available: CGFloat) -> CGFloat {
        let roomy = natural + TrainLook.rowRoomy
        guard count > 0, count <= 3 else { return roomy }
        return max(roomy, min(TrainLook.rowTall, available / CGFloat(count)))
    }
}

/// One day as a card (AD1): the eyebrow and its right caps or chip, the
/// title and the stats, then the rows.
struct TrainDayCard: View {
    let model: TrainCardModel
    let height: CGFloat
    /// The card in view; its neighbours are shorter, dimmed, and bare.
    let current: Bool
    /// Train's pager: the card's height is what the first screen leaves, so
    /// a short day's rows grow into it (`TrainLook.rowRoomy`). The
    /// Calendar sizes its card to the rows and leaves this off.
    var fills = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let available = height - model.rowsTop - 12
        let fit = TrainRowFit.fit(available: available, count: model.rowCount, natural: model.naturalRow,
                                  most: fills ? TrainRowFit.most(count: model.rowCount, natural: model.naturalRow,
                                                                 available: available) : nil)
        // A day with very few rows (two or three) still leaves room once
        // they've grown: half of it goes above the rows, so the list sits
        // in the card's space rather than over an empty foot.
        let spare = fills ? max(0, available - CGFloat(fit.shown) * fit.height - (fit.more > 0 ? TrainLook.rowMin : 0)) : 0
        ZStack(alignment: .topLeading) {
            // Read from the card in view (`viewID`), not the scroll's
            // transition phase, which a programmatic scroll left stale.
            TrainCardBackground()
                .scaleEffect(x: 1, y: current ? 1 : max(0.5, (height - 32) / max(1, height)))
                .opacity(current ? 1 : 0.5)
            Button(action: action) {
                face(fit, spare: spare)
                    .frame(width: nil, height: height, alignment: .topLeading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // Not `.disabled`: a disabled button dims its words, and a day
            // to come or a rest day reads at full strength.
            .allowsHitTesting(current && model.opens != .nothing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.spoken)
            .accessibilityHidden(!current)
            .accessibilityRemoveTraits(model.opens == .nothing ? .isButton : [])
            .accessibilityHint(model.identifier == "trainStopped" && model.opens == .preview ? "Opens your workout log" : model.opens == .preview ? "Opens the lifts" : model.opens == .calendar ? "Opens the calendar" : "")
            .accessibilityIdentifier(model.identifier ?? "trainCard-\(model.id)")
            .opacity(current ? 1 : 0)
        }
        .animation(reduceMotion || Motion.uiTesting ? nil : Motion.glide, value: current)
    }

    private func face(_ fit: (shown: Int, height: CGFloat, more: Int), spare: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: Space.g2) {
                TrainCaps(text: model.eyebrow)
                Spacer(minLength: Space.g2)
                right
            }
            .frame(height: 14)
            .padding(.top, model.kind == .trained || model.kind == .rest ? 14 : 16)
            .padding(.horizontal, 18)
            titleRow
                .padding(.horizontal, 16)
                .padding(.top, model.kind == .trained || model.kind == .rest ? 6 : 8)
            if model.kind == .trained {
                TrainStats(stats: model.stats)
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
            }
            if let sentence = model.sentence {
                TileType.text(sentence, size: TrainLook.sentenceSize, plain: TrainLook.second)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 18)
                    .padding(.top, 18)
            }
            Spacer(minLength: 0).frame(maxHeight: (model.kind == .plan ? 24 : 12) + spare / 2)
            rows(fit)
                .padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var right: some View {
        switch model.right {
        case .none: EmptyView()
        case .caps(let text): TrainCaps(text: text, color: TrainLook.second)
        case .trained: TrainedChip()
        }
    }

    /// The title, and on a plan its stats to the right.
    private var titleRow: some View {
        HStack(alignment: .lastTextBaseline, spacing: Space.g3) {
            TrainTitle(text: model.title)
                .frame(height: 34, alignment: .leading)
            if model.kind == .plan {
                Spacer(minLength: Space.g2)
                TrainStats(stats: model.stats)
            }
        }
    }

    @ViewBuilder
    private func rows(_ fit: (shown: Int, height: CGFloat, more: Int)) -> some View {
        VStack(spacing: 0) {
            switch model.kind {
            case .plan:
                ForEach(Array(model.lifts.prefix(fit.shown).enumerated()), id: \.offset) { i, l in
                    TrainLiftRow(name: l.name, glyph: l.glyph, scheme: l.scheme, weight: l.weight, unit: l.unit,
                                 done: l.done, height: fit.height, sets: l.sets)
                        .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                }
            case .trained:
                ForEach(Array(model.done.prefix(fit.shown).enumerated()), id: \.offset) { i, l in
                    TrainDoneRow(name: l.name, scheme: l.scheme, value: l.value, tail: l.tail, record: l.record,
                                 height: fit.height)
                        .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                }
            case .rest:
                ForEach(Array(model.week.prefix(fit.shown).enumerated()), id: \.offset) { i, l in
                    weekRow(l, height: fit.height)
                        .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                }
            }
            if fit.more > 0 {
                Text("+ \(fit.more) more")
                    .font(TrainLook.more)
                    .foregroundStyle(TrainLook.quietInk)
                    .frame(maxWidth: .infinity, minHeight: TrainLook.rowMin, alignment: .leading)
                    .padding(.leading, 41)
                    .overlay(alignment: .top) { TrainRule() }
            }
        }
    }

    /// A rest day's row: a day of the week, its workout and its top set.
    private func weekRow(_ l: TrainCardModel.WeekLine, height: CGFloat) -> some View {
        HStack(spacing: 11) {
            if l.done {
                GreenTick(size: 20).frame(width: 30)
            } else {
                LiftThumb(name: l.name, glyph: l.glyph, size: 30)
            }
            Text(l.caps)
                .font(TrainLook.rowCaps)
                .tracking(0.9)
                .foregroundStyle(l.done ? TrainLook.quietInk : Color.white)
                .frame(width: 62, alignment: .leading)
            Text(HomeLiftName.shown(l.name))
                .font(TrainLook.rowName)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 6)
            HStack(spacing: 6) {
                if l.record { HomeGoldPlate(size: 16) }
                Text(l.top)
                    .font(TrainLook.rowTop)
                    .foregroundStyle(l.record ? Sprint.gold : l.done ? Color.white : TrainLook.second)
                    .lineLimit(1)
            }
            .fixedSize()
        }
        .frame(height: height)
        .accessibilityElement(children: .combine)
    }
}
