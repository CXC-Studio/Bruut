import SwiftUI

/// A queue of program sessions, independent of the dates in the week strip.
struct TrainView: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.workoutZoom) private var workoutZoom
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("firstWorkoutDone") private var firstDone = true
    @State private var editing = false
    /// The program's notices (a wave done, a lighter week, welcome back),
    /// opened from the program tile's line.
    @State private var notice: TrainNotice?
    @State private var waveDone = TrainView.hasFinishedWave
    private static var hasFinishedWave: Bool {
        (Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-waveDone")) ||
            UserDefaults.standard.bool(forKey: "waveDonePending")
    }
    @State private var welcomeDays: Int? = {
        guard let d = TrainingLog.daysSinceLast(), d >= TrainingLog.returnDays else { return nil }
        return d
    }()
    @State private var offset = 0
    @State private var expanded = false
    @State private var calendarDate: Date?
    @State private var selectedProgram: String?
    @State private var selectedRoutine: RoutineReference?
    @State private var creating = false
    @State private var reloads = 0
    /// Where the page rests when it appears (shared rules §7): chosen once.
    @State private var rest: CGFloat?
    @AppStorage(SavedRoutines.key) private var routinesData = Data()

    private var quiet: Bool { session.hasStoppedWork || NotificationPlanner.isSuppressed }
    private var still: Bool { reduceMotion || Motion.uiTesting }

    var body: some View {
        let _ = reloads
        let _ = routinesData
        let now = HomeDemo.now
        let board = TrainBoardState.make(now: now, session: session, program: program, firstDone: firstDone, restRecommended: DayKind.isRest)
        let snapshot = TrainSnapshot(board: board, session: session, now: now, offset: quiet ? 0 : offset, firstDone: firstDone)
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        BruutTabHeader(title: "", date: now).id("trainTop")
                        headline(snapshot)
                        TrainWeekStrip(board: board, logs: snapshot.logs, name: snapshot.todayName, selected: snapshot.index) { index in
                            if let i = snapshot.days.firstIndex(of: index) { show(i - snapshot.days.count + 1, proxy) }
                        }
                        .padding(.bottom, 12)
                        workout(snapshot, geo: geo, proxy: proxy)
                        if !quiet, let n = currentNotice(board) {
                            Button { notice = n } label: { Text(n.line.string).frame(minHeight: 44) }
                                .accessibilityIdentifier(n.id)
                        }
                        if board.todayWorkout.program == nil {
                            RoutinesList(plans: snapshot.plans, logs: snapshot.logs) { creating = true }.padding(.top, 24)
                        }
                        links(snapshot)
                    }
                    .padding(.horizontal, 17)
                    .padding(.top, rest ?? 0)
                    .padding(.bottom, BottomNav.floating(workout: session.isActive) + 24)
                }
                .scrollIndicators(.hidden)
                .tabTop(.train)
                .progressRest($rest, gap: 20)
                .bruutRefresh { await reload() }
                .onChange(of: board.today) { show(0, proxy) }
                .onChange(of: program) { show(0, proxy) }
                .onChange(of: routinesData) { show(0, proxy) }
            }
        }
        .bruutBackground()
        .navigationDestination(item: $calendarDate) { date in TrainingVisitPage(date: date) }
        .navigationDestination(item: $selectedProgram) { name in LibraryWorkout(title: name) }
        .navigationDestination(item: $selectedRoutine) { ref in
            if let routine = SavedRoutines.resolve(ref) {
                LibraryWorkout(title: routine.name, routine: routine)
            } else { PlansView() }
        }
        .sheet(isPresented: $creating) { PlanEditorSheet(newPlan: true) }
        .sheet(isPresented: $editing) { PlanEditorSheet() }
        .sheet(item: $notice) { n in noticeSheet(n) }
        .onAppear {
            reloads += 1
            if ScreenStage.screen == "editor" { editing = true }
        }
    }

    private func reload() async {
        waveDone = Self.hasFinishedWave
        reloads += 1
    }

    private func show(_ value: Int, _ proxy: ScrollViewProxy) {
        Feel.selection()
        withAnimation(still ? nil : Motion.glide) {
            offset = value
            expanded = false
            proxy.scrollTo("trainTop", anchor: .top)
        }
    }

    private func headline(_ s: TrainSnapshot) -> some View {
        let program = s.board.todayWorkout.program
        let calendar = TrainingCalendar(visits: s.logs.map(\.date), now: s.now, calendar: TrainingLog.calendar)
        let streak = calendar.streak
        return HStack(spacing: 6) {
            Button { if let program { selectedProgram = program } else { path.append(Route.programs) } } label: {
                HStack(spacing: 4) {
                    Text(program ?? "No program")
                    if let week = TrainKit.week(s.board.todayWorkout) { Text("· Week \(week)").foregroundStyle(TrainKit.muted) }
                    Image(systemName: "chevron.right").foregroundStyle(TrainKit.muted)
                }.frame(minHeight: 44)
            }.accessibilityIdentifier("changeProgram")
            Spacer(minLength: 0)
            if s.offset != 0 {
                Button { withAnimation(still ? nil : Motion.glide) { offset = 0; expanded = false } } label: {
                    Text("Today").padding(.horizontal, 16).frame(height: 36).background(TrainKit.key, in: .capsule).frame(height: 44)
                }.accessibilityIdentifier("trainBackToToday")
            } else if streak > 0 {
                if calendar.trainedThisWeek { Image(systemName: "checkmark").foregroundStyle(TrainKit.green) }
                Text("\(streak)-week streak").foregroundStyle(calendar.trainedThisWeek ? Color.white : TrainKit.muted)
            }
        }.font(TrainKit.row).lineLimit(1).minimumScaleFactor(0.75).buttonStyle(.plain)
    }

    private func workout(_ s: TrainSnapshot, geo: GeometryProxy, proxy: ScrollViewProxy) -> some View {
        let small = geo.size.height < 670
        let width = geo.size.width - 66
        let beside = width - 116 // barbell 96, gap 12, 8 spare for the estimate
        let fit = TrainKit.heroFit(name: s.name, names: s.names, beside: beside, small: small)
        let withBar = fit.withBar
        let size = fit.size
        let lines = ceil(TrainKit.width(s.name, size: size) / max(1, width))
        let titleHeight = max(40, lines * size * 1.25)
        let budget = geo.size.height - BottomNav.floating(workout: session.isActive) - 12
        let fixed: CGFloat = (small ? 189 : 197) + 16 + 14 + titleHeight + 28 + 40 + 84
        let count = s.items.count
        let visible = expanded || session.isActive || s.done != nil || quiet ? count : TrainLayout.visible(total: count, available: budget - fixed, pitch: 46)
        let hidden = s.items.dropFirst(visible).map { $0.lift.name }
        let pad = min(42, max(0, budget - fixed - CGFloat(visible + (hidden.isEmpty ? 0 : 1)) * 46))
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if quiet && session.isActive { session.showsLogger = true }
                else if s.done != nil || quiet { calendarDate = s.board.date(s.index) }
                else if let routine = s.routine { selectedRoutine = routine.reference }
                else if s.offset == 0 && s.routine == nil { path.append(Route.workout) }
                else { path.append(Route.plans) }
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(s.eyebrow).trainCaps().frame(minHeight: 14)
                    HStack(spacing: 12) {
                        // Beside the barbell the name stays on one line (owner, option b):
                        // the ladder picks 40/34/28 and the scale factor only covers the
                        // estimate's last few points, so it never wraps there.
                        Text(s.name).font(TileType.number(size)).tracking(-0.04 * size).layoutPriority(1)
                            .lineLimit(withBar ? 1 : 3)
                            .minimumScaleFactor(withBar ? 0.8 : 1)
                            .fixedSize(horizontal: false, vertical: !withBar)
                        if withBar {
                            TrainBarbell(progress: s.progress).frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }.frame(maxWidth: .infinity, minHeight: titleHeight, alignment: .leading)
                    Text(s.muscles).font(TrainKit.muscle).padding(.top, 8)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }.buttonStyle(.plain).accessibilityIdentifier(quiet ? "trainStopped" : session.isActive ? "trainUnderWay" : "trainPlan")
            if !quiet {
                HStack {
                    Text(s.counts)
                    Spacer()
                    Text(s.done != nil ? "Lifted" : s.offset > 0 ? "Planned" : "Target")
                }.trainCaps().frame(height: 24).padding(.top, 16).overlay(alignment: .bottom) { TrainRule() }
                workoutRows(s, visible: visible, hidden: hidden)
            }
            key(s).padding(.top, 16)
        }
        .padding(.top, hidden.isEmpty ? 0 : pad)
        .trainPanel()
        .padding(.bottom, BottomNav.floating(workout: session.isActive) + 12)
        .id("trainPanel")
        .padding(.bottom, -(BottomNav.floating(workout: session.isActive) + 12))
        .onChange(of: expanded) { _, open in
            if open { withAnimation(still ? nil : Motion.glide) { proxy.scrollTo("trainPanel", anchor: UnitPoint(x: 0.5, y: 1)) } }
        }
        .simultaneousGesture(DragGesture(minimumDistance: 28).onEnded { gesture in
            let delta = gesture.translation
            guard !quiet, abs(delta.width) > abs(delta.height) * 1.3 else { return }
            let next = offset + (delta.width < 0 ? 1 : -1)
            if s.range.contains(next) { show(next, proxy) }
        })
        .accessibilityAdjustableAction { direction in
            let next = offset + (direction == .increment ? 1 : -1)
            if !quiet, s.range.contains(next) { show(next, proxy) }
        }
    }

    @ViewBuilder private func workoutRows(_ s: TrainSnapshot, visible: Int, hidden: [String]) -> some View {
        if let done = s.done {
            ForEach(done.done) { lift in
                HStack {
                    Image(systemName: "checkmark").foregroundStyle(TrainKit.green)
                    VStack(alignment: .leading) {
                        Text(lift.name).font(TrainKit.row)
                        Text(lift.scheme).font(.caption).foregroundStyle(TrainKit.muted)
                    }
                    Spacer()
                    Text(lift.value + " " + lift.tail).font(.subheadline.bold()).foregroundStyle(lift.record ? Sprint.gold : Color.white)
                }.frame(minHeight: 46).overlay(alignment: .bottom) { TrainRule() }
            }
        } else if session.isActive {
            ForEach(Array(s.live.enumerated()), id: \.offset) { _, line in
                HStack {
                    Image(systemName: line.done ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(line.done ? TrainKit.green : TrainKit.label)
                    Text(line.name)
                    Spacer()
                    Text(line.scheme).foregroundStyle(TrainKit.muted)
                }.font(.subheadline.weight(.semibold)).frame(minHeight: 46)
            }
        } else {
            ForEach(Array(s.items.prefix(visible).enumerated()), id: \.offset) { _, item in
                Button { path.append(Route.lift(item.lift.name)) } label: { TrainTarget(item: item) }.buttonStyle(.plain)
            }
            if !hidden.isEmpty {
                TrainFold(names: hidden) {
                    withAnimation(still ? nil : Motion.glide) { expanded = true }
                }
            }
        }
    }

    @ViewBuilder private func key(_ s: TrainSnapshot) -> some View {
        if quiet {
            Button {
                if session.isActive { session.showsLogger = true } else { path.append(CalendarLink()) }
            } label: { TrainKey(title: session.isActive ? "Review log" : "History", primary: false) }
                .buttonStyle(.plain).accessibilityIdentifier("trainReview")
        } else if s.done != nil {
            Button { calendarDate = s.board.date(s.index) } label: { TrainKey(title: "See workout", primary: false) }.buttonStyle(.plain)
        } else if session.isActive {
            Button { session.showsLogger = true } label: { TrainKey(title: "Resume") }
                .buttonStyle(.plain).workoutZoomSource(workoutZoom).accessibilityIdentifier("trainResume")
        } else if s.offset > 0 && s.ahead > 0 {
            Button { path.append(Route.program(s.board.todayWorkout.program ?? "")) } label: {
                TrainKey(title: "View program", primary: false)
            }.buttonStyle(.plain)
        } else {
            Button {
                if let routine = s.routine {
                    guard let fresh = SavedRoutines.resolve(routine.reference) else { reloads += 1; return }
                    session.start(lifts: fresh.liftList, name: fresh.name)
                }
                else if s.items.isEmpty { session.startEmpty() }
                else { session.start(session.today) }
            } label: {
                TrainKey(title: s.offset > 0 ? "Train now" : "Start", primary: s.offset == 0)
            }.buttonStyle(.plain).workoutZoomSource(workoutZoom)
                .accessibilityLabel("Start \(s.name)")
                .accessibilityIdentifier(s.board.todayWorkout.isWaves ? "waveStart" : "trainStart")
        }
    }

    private func links(_ s: TrainSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("History").trainCaps().padding(.bottom, 8)
            TrainRule()
            if let last = s.logs.last {
                link(last.name ?? "Workout", TrainKit.date(last.date)) { calendarDate = last.date }
            }
            link("Calendar", "\(s.board.trained.count) this week") { path.append(CalendarLink()) }
            Text("More").trainCaps().padding(.top, 32).padding(.bottom, 8)
            TrainRule()
            link("Routines", "\(s.plans.count) saved") { path.append(Route.plans) }.accessibilityIdentifier("trainPlans")
            link("Programs", "\(TrainingProgram.all.count) programs") { path.append(Route.programs) }.accessibilityIdentifier("trainPrograms")
            link("Exercises", "\(ExerciseLibrary.everything.count) lifts") { path.append(Route.library(dumbbells: false)) }.accessibilityIdentifier("exerciseLibrary")
            if !session.isActive && !quiet {
                link("Empty workout", "", plus: true) { session.startEmpty() }.accessibilityIdentifier("trainEmpty")
                QuickLogLink()
            }
        }.padding(.top, 32)
    }

    private func link(_ name: String, _ detail: String, plus: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(name)
                Spacer()
                Text(detail).foregroundStyle(TrainKit.label)
                Image(systemName: plus ? "plus" : "chevron.right").font(.caption.bold())
            }.font(TrainKit.row).frame(minHeight: 48).contentShape(.rect)
        }.buttonStyle(.plain).overlay(alignment: .bottom) { TrainRule() }
    }

    // MARK: Notices

    /// The one notice, most urgent first, as the program tile's line.
    private func currentNotice(_ board: TrainBoardState) -> TrainNotice? {
        if let d = welcomeDays, !session.isActive, session.today.isWaves { return .welcomeBack(d) }
        if waveDone { return .waveDone }
        return nil
    }

    private func noticeSheet(_ n: TrainNotice) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                SheetHeader(title: n.title) { notice = nil }
                switch n {
                case .welcomeBack(let days):
                    Text("\(days) days off. Day \(ProgramState.day + 1) is waiting.").tSub()
                    WelcomeBackCard(daysOff: days) { percent in
                        UserDefaults.standard.set(percent, forKey: TodayWorkout.comebackKey)
                        welcomeDays = nil
                        notice = nil
                        path.append(Route.programDay)
                    }
                case .waveDone:
                    WaveDoneCard {
                        UserDefaults.standard.set(false, forKey: "waveDonePending")
                        waveDone = false
                        notice = nil
                    }
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g4)
        }
        .bruutSheet([.medium, .large])
    }

}

/// The program's notices, opened from the program tile's line.
enum TrainNotice: Identifiable, Equatable {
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
            Text(l.name)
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
