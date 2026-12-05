import SwiftUI

/// Train: today's workout as a board with START at its foot, then quick
/// links (exercises, history, records, muscles), the week, workouts to start
/// from, and the program. Every number is from this phone's log; UI tests
/// see the demo.
struct TrainView: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage(SavedRoutines.key) private var routinesData = Data()
    @State private var browsing = false
    /// The kit the library opens filtered to, from a dumbbell link.
    @State private var libraryKit: Equipment?
    @State private var editing = false
    @State private var waveDone = ProcessInfo.processInfo.arguments.contains("-waveDone") || UserDefaults.standard.bool(forKey: "waveDonePending")
    @State private var deload = ProcessInfo.processInfo.arguments.contains("-deloadSuggested") || UserDefaults.standard.bool(forKey: "deloadSuggested")
    @State private var welcomeDays: Int? = {
        guard let d = TrainingLog.daysSinceLast(), d >= 7 else { return nil }
        return d
    }()
    /// Whether the banner above the board is open to its full card.
    @State private var bannerOpen = false
    /// Bumped by pull to refresh, so the log, records and program are read again.
    @State private var reloads = 0
    /// The library sheet zooms out of its tile.
    @Namespace private var zoom
    /// The tab stack's namespace: the program card zooms into Programs, the
    /// muscles tile into the map.
    @Environment(\.zoomNamespace) private var stackZoom

    /// The program you picked; nil for My plan (never picked one).
    private var current: TrainingProgram? { TrainingProgram.named(program) }
    /// Today's workout, the one Start opens (see `TodayWorkout`): the waves'
    /// day only when you picked them and have a bar, rack and bench; else
    /// today's plan, and the program card says why.
    private var today: TodayWorkout { session.today }
    /// Today is a Training Max Waves day (and no workout is under way): it
    /// has its day page, welcome back and its own Start.
    private var onWaves: Bool { !session.isActive && today.isWaves }
    /// Reduce Motion: cards swap and fold without the spring.
    private var calm: Animation? { reduceMotion ? nil : Motion.glide }

    /// What sits above the board. One at a time, most urgent first.
    private enum Interstitial { case welcomeBack(Int), deload, waveDone }

    private var interstitial: Interstitial? {
        if let d = welcomeDays, onWaves { return .welcomeBack(d) }
        if deload { return .deload }
        if waveDone { return .waveDone }
        return nil
    }

    /// What today is, which decides the band at the board's foot.
    private enum TodayState { case planned, active, trained(WorkoutLog), rest(TodayReadiness?) }

    private var todayState: TodayState {
        if session.isActive { return .active }
        let args = ProcessInfo.processInfo.arguments
        // The demo history can hold a workout today; the screenshot walk
        // keeps Start unless it asks for the trained state.
        if !Motion.uiTesting || args.contains("-trainedToday"),
           let log = TrainingLog.logs.last(where: { TrainingLog.calendar.isDateInToday($0.date) }) {
            return .trained(log)
        }
        if args.contains("-restDay") { return .rest(nil) }
        if let today = Recovery.shared.today, today.band == .backOff { return .rest(today) }
        return .planned
    }

    /// Pull to refresh: readiness again (it shapes today's top set), the
    /// banners' saved flags, then the log, records and program.
    private func reload() async {
        await Recovery.shared.refresh()
        let args = ProcessInfo.processInfo.arguments
        let wave: Bool = args.contains("-waveDone") || UserDefaults.standard.bool(forKey: "waveDonePending")
        let lighter: Bool = args.contains("-deloadSuggested") || UserDefaults.standard.bool(forKey: "deloadSuggested")
        withAnimation(calm) {
            waveDone = wave
            deload = lighter
        }
        reloads += 1
    }

    var body: some View {
        let _ = reloads
        let streak = TrainingLog.summary().streak
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                // The week's count is the week board's hero, so the small
                // line carries the streak instead of saying it twice.
                RootHeader(small: Voice.streak(streak), title: "Train")

                if let interstitial { banner(interstitial) }

                todayBoard
                weekBoard
                quickLinks
                startFrom
                programSection

                if TrainingLog.logs.contains(where: { $0.volume > 0 }) { volumeChart }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh { await reload() }
        .bruutBackground()
        .sheet(isPresented: $browsing) {
            ExerciseLibraryView(startKit: libraryKit)
                .navigationTransition(.zoom(sourceID: "library", in: zoom))
        }
        .sheet(isPresented: $editing) { PlanEditorSheet() }
    }

    // MARK: Banner

    /// The one interstitial, folded to a row until tapped. Its buttons are
    /// all secondary, so START stays the only coral on the screen.
    @ViewBuilder private func banner(_ kind: Interstitial) -> some View {
        switch kind {
        case .welcomeBack(let days):
            TrainBanner(id: "welcomeBack", icon: "calendar", tint: Sprint.muted, title: "Welcome back",
                        detail: "\(days) days off. Day \(ProgramState.day + 1) is waiting.", open: $bannerOpen) {
                WelcomeBackCard(daysOff: days) { percent in
                    UserDefaults.standard.set(percent, forKey: "comebackPercent")
                    dismissBanner { welcomeDays = nil }
                    path.append(Route.programDay)
                }
            }
            .transition(.blurReplace)
        case .deload:
            TrainBanner(id: "deloadCard", icon: "leaf.fill", tint: Sprint.green, title: "A lighter week",
                        detail: "Lifts stalled, readiness low", open: $bannerOpen) {
                DeloadCard {
                    Feel.entered()
                    UserDefaults.standard.set(3, forKey: "waveWeek")
                    UserDefaults.standard.set(false, forKey: "deloadSuggested")
                    dismissBanner { deload = false }
                } notYet: {
                    UserDefaults.standard.set(false, forKey: "deloadSuggested")
                    dismissBanner { deload = false }
                }
            }
            .transition(.blurReplace)
        case .waveDone:
            TrainBanner(id: "waveDone", icon: "arrow.up.right", tint: Sprint.green,
                        title: "Wave \(max(1, ProgramState.wave - 1)) done",
                        detail: WaveDoneCard.summary, open: $bannerOpen) {
                WaveDoneCard {
                    UserDefaults.standard.set(false, forKey: "waveDonePending")
                    dismissBanner { waveDone = false }
                }
            }
            .transition(.blurReplace)
        }
    }

    /// Takes the banner away; the next one, if any, comes in folded.
    private func dismissBanner(_ change: () -> Void) {
        withAnimation(calm) {
            change()
            bannerOpen = false
        }
    }

    // MARK: Today

    /// One lift as the board shows it.
    private struct Line: Identifiable {
        let id: String
        let name: String
        let glyph: EquipmentGlyph.Kind
        let scheme: String
        let weight: String
        var unit: String? = nil
        var done = false
    }

    /// The day's lifts as Start opens them: a workout under way shows each
    /// lift's progress; otherwise today's workout, set for set.
    private func lines(_ t: TodayWorkout) -> [Line] {
        if session.isActive {
            return session.lifts.map { lift in
                let w = lift.boardWeight(session.plannedTop(lift))
                let list = session.sets[lift.id] ?? []
                let done = list.filter(\.done).count
                return Line(id: lift.id, name: lift.name, glyph: lift.glyph, scheme: "\(done) of \(list.count)",
                            weight: w.value, unit: w.unit, done: !list.isEmpty && done == list.count)
            }
        }
        return t.items.map { item in
            let w = item.lift.boardWeight(item.top)
            return Line(id: item.lift.id, name: item.lift.name, glyph: item.lift.glyph, scheme: item.scheme,
                        weight: w.value, unit: w.unit)
        }
    }

    private func setCount(_ t: TodayWorkout) -> Int {
        session.isActive ? session.setsTotal : t.setCount
    }

    private func boardTitle(_ t: TodayWorkout) -> String {
        if session.isActive { return session.title == TodayPlan.defaultName ? "Today's workout" : session.title }
        return t.title
    }

    /// The hero's ring: empty on the plan, the sets so far under way. A
    /// trained or rest day says its state at the board's foot instead.
    private func heroMark(_ state: TodayState, _ t: TodayWorkout) -> StateMark? {
        switch state {
        case .planned:
            let count = setCount(t)
            return count > 0 ? .ring(progress: 0, value: "\(count)", unit: "sets") : nil
        case .active:
            guard !session.isEmptyWorkout else { return nil }
            let total = max(1, session.setsTotal)
            return .ring(progress: Double(session.setsDone) / Double(total), value: "\(session.setsDone)",
                         unit: "of \(session.setsTotal)")
        case .trained, .rest:
            return nil
        }
    }

    /// One quiet line under the name: what changes the day, then its size.
    private func boardLine(_ t: TodayWorkout) -> String {
        let count = setCount(t)
        if session.isActive { return "\(session.setsDone) of \(count) sets done" }
        if t.ownDays {
            var bits: [String] = []
            if let note = t.note { bits.append(note) }
            if t.readiness != .green { bits.append("readiness \(t.readiness.tag.lowercased())") }
            bits.append("\(Voice.count(t.items.count, "lift", "lifts")) · \(Voice.count(count, "set", "sets"))")
            return bits.joined(separator: " · ")
        }
        if t.isProgramDay {
            var bits: [String] = []
            if let top = t.topSet {
                bits.append("Top set \(top.weight) × \(top.reps)\(top.allOut ? "+" : "")")
            }
            if (1...99).contains(t.comeback) { bits.append("back at \(t.comeback)%") }
            else if t.readiness != .green { bits.append("readiness \(t.readiness.tag.lowercased())") }
            bits.append("\(count) sets")
            return bits.joined(separator: " · ")
        }
        let n = t.items.count
        return "\(Voice.count(n, "lift", "lifts")) · \(Voice.count(count, "set", "sets"))"
    }

    /// Today's workout: the tag header, the name, a row per lift, quiet
    /// actions, and the band that says what today is. START is the band.
    private var todayBoard: some View {
        let state = todayState
        let t = today
        let program = !session.isActive && t.isProgramDay
        let rows = lines(t)
        let shown = Array(rows.prefix(6))
        return VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text(program ? "Day \((t.day ?? 0) + 1) · \(t.program ?? "")" : (session.isActive ? "Under way" : "Today · \(Day.today)"))
                    .boardTag()
                    .minimumScaleFactor(0.7)
            } trailing: {
                if program && t.deload {
                    StateTag(text: "Lighter week")
                } else if program {
                    Text(t.weekText ?? "").boardTag(14).foregroundStyle(Sprint.muted)
                } else {
                    Text("\(setCount(t)) sets").boardTag(14).foregroundStyle(Sprint.muted)
                }
            }

            HStack(alignment: .center, spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(boardTitle(t))
                        .font(.display(40, .black))
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .accessibilityAddTraits(.isHeader)
                    Text(boardLine(t)).tSub().lineLimit(2)
                }
                Spacer(minLength: 0)
                // The ring of sets: empty on the plan, filling under way.
                if let mark = heroMark(state, t) { MarkView(mark: mark, size: .hero) }
            }
            .padding(.horizontal, 14)
            .padding(.top, Space.g3)
            .padding(.bottom, Space.g2)

            if case .active = state, !session.isEmptyWorkout {
                SetTrackLine(track: .workout(session), leading: "\(session.setsDone) of \(session.setsTotal) sets",
                             trailing: "\(session.lifts.count) \(session.lifts.count == 1 ? "lift" : "lifts")")
            }

            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, l in
                    LiftRow(name: l.name, glyph: l.glyph, scheme: l.scheme, weight: l.weight, unit: l.unit,
                            done: l.done, divider: (i < shown.count - 1) || (rows.count > shown.count))
                }
                if rows.count > shown.count {
                    Text("+ \(rows.count - shown.count) more")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.muted)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                }
            }
            .overlay(alignment: .top) { BoardRule() }

            actions(state)
                .padding(.horizontal, Space.g3)
                .padding(.vertical, Space.g1)
                .overlay(alignment: .top) { BoardRule() }

            band(state)
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("todayBoard")
    }

    /// The quiet actions: what you can do besides START. Never coral.
    @ViewBuilder private func actions(_ state: TodayState) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.g2) {
                switch state {
                case .active:
                    detailsLink
                case .planned:
                    if onWaves { programDayLink } else { editButton }
                    emptyButton
                    if !onWaves { detailsLink }
                case .trained, .rest:
                    quietStart(state)
                    if onWaves { programDayLink } else { editButton }
                    emptyButton
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private var editButton: some View {
        Button { editing = true } label: { QuietButton(title: "Edit", icon: "slider.horizontal.3") }
            .buttonStyle(.plain)
            .accessibilityHint("Add, remove, swap or reorder today's lifts")
            .accessibilityIdentifier("trainEdit")
    }

    private var emptyButton: some View {
        Button { session.startEmpty() } label: { QuietButton(title: "Empty workout", icon: "plus") }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the logger with no lifts; add them as you go. \(Voice.justToday(plan: today.title))")
            .accessibilityIdentifier("trainEmpty")
    }

    private var detailsLink: some View {
        NavigationLink(value: Route.workout) { QuietButton(title: "Details", icon: "list.bullet") }
            .buttonStyle(.plain)
            .accessibilityLabel("Today's plan")
            .accessibilityIdentifier("trainPlan")
    }

    private var programDayLink: some View {
        NavigationLink(value: Route.programDay) { QuietButton(title: "Plan", icon: "list.bullet") }
            .buttonStyle(.plain)
            .accessibilityLabel("Today's plan")
            .accessibilityIdentifier("programToday")
    }

    /// Start, demoted on a day that's done or a rest day.
    private func quietStart(_ state: TodayState) -> some View {
        let title: String
        if case .trained = state { title = "Start another" } else { title = "Train anyway" }
        return Button { start() } label: { QuietButton(title: title, icon: "play.fill") }
            .buttonStyle(.plain)
            .accessibilityIdentifier(onWaves ? "waveStart" : "trainStart")
    }

    /// Start opens exactly the workout on the board.
    private func start() {
        session.start(today)
    }

    @ViewBuilder private func band(_ state: TodayState) -> some View {
        switch state {
        case .planned:
            // What START starts: the empty set track, then the button.
            let lifts = today.items.map(\.shown)
            if !lifts.isEmpty {
                SetTrackLine(track: .empty(lifts.map(\.sets)),
                             leading: "\(setCount(today)) sets in \(lifts.count) \(lifts.count == 1 ? "lift" : "lifts")",
                             trailing: Voice.about(TrainPace.estimate(today)))
            }
            Button { start() } label: {
                ActionButtonLabel(title: (onWaves || today.ownDays) && !session.isActive ? "Start \(today.name.lowercased())" : "Start",
                                  note: lifts.first.map { "\($0.name) first" })
            }
            .pressFeel()
            .accessibilityLabel(onWaves ? "Start \(today.name.lowercased())" : "Start workout")
            .accessibilityIdentifier(onWaves ? "waveStart" : "trainStart")
        case .active:
            Button { session.showsLogger = true } label: {
                ActionButtonLabel(title: "Resume", detail: "\(session.lift.name) · \(session.setsDone) of \(session.setsTotal) sets", trailing: .resume)
            }
            .pressFeel()
            .accessibilityLabel("Back to workout")
            .accessibilityIdentifier("trainResume")
        case .trained(let log):
            StateHeadline(kind: .trained, title: "Trained today", line: trainedLine(log), size: .foot,
                          mark: .ring(progress: 1))
                .accessibilityElement(children: .combine)
        case .rest(let readiness):
            StateHeadline(kind: .rest, title: "Rest day",
                      line: readiness.map { "Readiness \($0.score). Rest keeps the week on track, or train lighter." }
                        ?? "Readiness says rest. Rest keeps the week on track, or train lighter.",
                      size: .foot)
                .accessibilityElement(children: .combine)
        }
    }

    /// "Push Day · 19 sets · 21,300 lb · 48 min", from the log.
    private func trainedLine(_ log: WorkoutLog) -> String {
        var bits: [String] = []
        if let name = log.name { bits.append(name) }
        let sets = LiftHistory.all.filter { $0.date == log.date }.count
        if sets > 0 { bits.append("\(sets) sets") }
        if log.volume > 0 { bits.append("\(log.volume.formatted()) lb") }
        if let end = log.finished {
            let minutes = Int((end.timeIntervalSince(log.date) / 60).rounded())
            if (1...300).contains(minutes) { bits.append("\(minutes) min") }
        }
        return bits.isEmpty ? "Saved to your log" : bits.joined(separator: " · ")
    }

    // MARK: Quick links

    /// Four ways off Train, each with its real number.
    private var quickLinks: some View {
        let cal = TrainingLog.calendar
        let month = TrainingLog.logs.filter { cal.isDate($0.date, equalTo: .now, toGranularity: .month) }.count
        let plates = PlateWall.current()
        let sets = MuscleActivity.summary(of: MuscleActivity.loggedSets(session: session)).hardSets
        let dumbbells = KitFit.dumbbellFirst
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    libraryKit = dumbbells ? .dumbbell : nil
                    browsing = true
                } label: {
                    QuickTile(tag: "Exercises", icon: "magnifyingglass",
                              value: "\(dumbbells ? ExerciseLibrary.dumbbell.count : ExerciseLibrary.all.count)",
                              label: dumbbells ? "dumbbell lifts" : "lifts")
                }
                .pressFeel()
                .matchedTransitionSource(id: "library", in: zoom)
                .accessibilityIdentifier("exerciseLibrary")

                NavigationLink(value: CalendarLink()) {
                    QuickTile(tag: "History", icon: "calendar", value: "\(month)", label: "this month")
                }
                .pressFeel()
                .accessibilityIdentifier("trainHistory")
            }
            HStack(spacing: 10) {
                NavigationLink {
                    PlateWallView(plates: plates)
                } label: {
                    QuickTile(tag: "Records", icon: "trophy.fill", value: "\(plates.count)",
                              label: plates.count == 1 ? "record" : "records", gold: !plates.isEmpty)
                }
                .pressFeel()
                .accessibilityIdentifier("trainRecords")

                NavigationLink(value: Route.muscles) {
                    QuickTile(tag: "Muscles", icon: "figure.arms.open", value: "\(sets)", label: "sets · 7 days")
                        .zoomSource(ZoomID.muscles, in: stackZoom, cornerRadius: Radius.card)
                }
                .pressFeel()
                .accessibilityIdentifier("trainMuscles")
            }
        }
    }

    // MARK: This week

    /// The week's count as the board's hero ("2 of 4", the ring, "2 done
    /// this week. 2 to go."), the days as squares, then sets per muscle
    /// from the logged sets (and any ticked today), one dot a set.
    private var weekBoard: some View {
        let cal = TrainingLog.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
        let todayIndex = min(6, max(0, cal.dateComponents([.day], from: start, to: cal.startOfDay(for: .now)).day ?? 0))
        var trained = Set(TrainingLog.logs.filter { $0.date >= start }
            .compactMap { cal.dateComponents([.day], from: start, to: cal.startOfDay(for: $0.date)).day })
        if session.isActive, session.setsDone > 0 { trained.insert(todayIndex) }
        let week = TrainingLog.summary().current
        let days = week?.sessions ?? 0
        let target = week?.target ?? TrainingLog.target
        let summary = MuscleActivity.summary(of: MuscleActivity.loggedSets(session: session))
        return VStack(spacing: 0) {
            BoardHeader {
                Text("This week").boardTag()
            } trailing: {
                Text(Self.range(from: start, calendar: cal)).boardTag(14).foregroundStyle(Sprint.muted)
            }
            WeekHero(done: days, target: target)
            WeekSquares(trained: trained, today: todayIndex, plan: Array(current?.week ?? "-------"))
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g3)
            BoardRule()
            NavigationLink(value: Route.muscles) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Sets per muscle").boardTag(14)
                        Spacer()
                        HStack(spacing: 4) {
                            Text("Map").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                            Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Sprint.faint)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    if summary.hasHistory {
                        let muscles = Muscle.major
                        ForEach(Array(muscles.enumerated()), id: \.element.id) { i, m in
                            MuscleDotsRow(name: m.name, sets: summary.sets(m), divider: i < muscles.count - 1)
                        }
                        .padding(.bottom, Space.g2)
                    } else {
                        Text("Log a workout and its sets land here, per muscle, one dot a set.")
                            .tSub()
                            .padding(.horizontal, 14)
                            .padding(.bottom, Space.g3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the muscle map")
            .accessibilityIdentifier("trainMuscleSets")
        }
        .boardCard()
    }

    /// "Nov 30 – Dec 6": the week the board counts, Monday to Sunday.
    private static func range(from start: Date, calendar cal: Calendar) -> String {
        let end = cal.date(byAdding: .day, value: 6, to: start) ?? start
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return "\(start.formatted(style)) – \(end.formatted(style))"
    }

    // MARK: Start from

    /// Saved routines and the last few workouts, each one tap from the logger.
    @ViewBuilder private var startFrom: some View {
        let routines = SavedRoutines.decode(routinesData)
        let recent = session.isActive ? [] : PastWorkout.recent(limit: 3)
        if !session.isActive, !(routines.isEmpty && recent.isEmpty) {
            VStack(spacing: 0) {
                BoardHeader {
                    Text("Start from").boardTag()
                } trailing: {
                    Text(routines.isEmpty ? "Recent" : "Routines · recent").boardTag(14).foregroundStyle(Sprint.muted)
                }
                ForEach(Array(routines.prefix(4).enumerated()), id: \.element.name) { i, r in
                    startRow(title: r.name, sub: "Routine · \(r.lifts.count) \(r.lifts.count == 1 ? "lift" : "lifts") · \(r.setCount) sets",
                             icon: "bookmark.fill", divider: true, id: "routine-\(i)") {
                        // Trains the routine without making it today's plan.
                        session.start(lifts: r.liftList, name: r.name)
                    }
                    .contextMenu {
                        Button("Delete routine", systemImage: "trash", role: .destructive) { SavedRoutines.delete(r.name) }
                    }
                }
                ForEach(Array(recent.enumerated()), id: \.element.id) { i, w in
                    startRow(title: w.name, sub: "\(Day.header(w.date)) · \(w.liftsLine)",
                             icon: "clock.arrow.circlepath", divider: i < recent.count - 1, id: "recent-\(i)") {
                        session.start(lifts: w.lifts, name: w.name)
                    }
                }
                // What a start here touches: only today, never the plan.
                Text(Voice.justToday(plan: today.title))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .padding(.horizontal, 14)
                    .padding(.vertical, Space.g3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // The last routine row already draws its hairline.
                    .overlay(alignment: .top) { if !recent.isEmpty { BoardRule() } }
                    .accessibilityIdentifier("startFromScope")
            }
            .boardCard()
        }
    }

    private func startRow(title: String, sub: String, icon: String, divider: Bool, id: String,
                          action: @escaping () -> Void) -> some View {
        HStack(spacing: Space.g3) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Sprint.muted)
                .frame(width: 34, height: 34)
                .background(Sprint.s2, in: .rect(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(sub).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).lineLimit(1)
            }
            Spacer(minLength: Space.g2)
            Button(action: action) { QuietButton(title: "Start", icon: "play.fill") }
                .buttonStyle(.plain)
                .accessibilityLabel("Start \(title)")
                .accessibilityIdentifier(id)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) { if divider { BoardRule().padding(.leading, 14) } }
        .accessibilityElement(children: .contain)
    }

    // MARK: Program

    /// Your program and its progress, then the others as cards, the ones
    /// your kit fits first.
    private var programSection: some View {
        let others = KitFit.ordered(TrainingProgram.all.filter { $0.name != program })
        let barbell = KitFit.barbellStation
        return VStack(alignment: .leading, spacing: Space.g3) {
            NavigationLink(value: Route.programs) {
                programCard
                    .zoomSource(ZoomID.programs, in: stackZoom, cornerRadius: Radius.card)
            }
            .pressFeel()
            .accessibilityIdentifier("changeProgram")

            if !barbell {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("The dumbbell programs fit your kit. The barbell ones need a bar, a rack and a bench.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        libraryKit = .dumbbell
                        browsing = true
                    } label: { QuietButton(title: "Dumbbell lifts", icon: "dumbbell.fill") }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("trainDumbbellLifts")
                }
            }

            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(others) { p in
                        NavigationLink {
                            ProgramDetailView(program: p) { path = NavigationPath() }
                        } label: {
                            programTile(p)
                        }
                        .pressFeel()
                        .accessibilityIdentifier("programCard-\(p.id)")
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }

    private var programCard: some View {
        let p = current
        let week = ProgramState.week
        return VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Your program").boardTag()
            } trailing: {
                HStack(spacing: 4) {
                    Text("Change").boardTag(14).foregroundStyle(Sprint.muted)
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Sprint.faint)
                }
            }
            VStack(alignment: .leading, spacing: Space.g2) {
                Text(program.isEmpty ? "My plan" : program)
                    .font(.display(28, .heavy))
                    .textCase(.uppercase)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                if p?.kind == .waves {
                    HStack(spacing: 4) {
                        ForEach(0..<4, id: \.self) { i in
                            Capsule()
                                .fill((i < week) ? Sprint.done : (i == week) ? Color.white : ((i == 3) ? BoardPalette.steel : Sprint.s3))
                                .frame(height: 5)
                        }
                    }
                    .frame(maxWidth: 180)
                    .accessibilityHidden(true)
                    Text("Wave \(ProgramState.wave) · week \(week + 1) of 4\(week == 3 ? " · lighter week" : "")")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                } else if let p {
                    Text(ProgramRun.status(p) ?? "\(p.daysText) a week · \(p.cycle) · \(p.level)")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Your saved lifts, on weights from your log · pick a program")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
                if let p, !KitFit.fits(p) {
                    StateTag(text: "Needs a \(KitFit.needs(p).lowercased())", tint: Sprint.amber, ink: TrainInk.amber)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
        }
        .boardCard()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(programLabel(p, week: week))
    }

    private func programLabel(_ p: TrainingProgram?, week: Int) -> String {
        guard let p else { return "Your program, My plan. Change program" }
        if p.kind == .waves { return "Your program, \(program), wave \(ProgramState.wave), week \(week + 1) of 4. Change program" }
        return "Your program, \(program). \(ProgramRun.status(p) ?? ""). Change program"
    }

    private func programTile(_ p: TrainingProgram) -> some View {
        let fits = KitFit.fits(p)
        return VStack(alignment: .leading, spacing: 6) {
            Text(p.name)
                .font(.display(20, .heavy))
                .textCase(.uppercase)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(p.daysText) · \(p.minutes) min · \(p.level)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Label(fits ? "Fits your kit" : "Needs a barbell", systemImage: fits ? "checkmark" : "exclamationmark.triangle.fill")
                .font(.caption2.weight(.bold))
                .foregroundStyle(fits ? Sprint.done : Sprint.amber)
        }
        .padding(14)
        .frame(width: 196, height: 128, alignment: .topLeading)
        .boardCard()
        .accessibilityElement(children: .combine)
    }

    // MARK: Volume

    /// Weight moved each week for the last 8 weeks. This week's bar is pale
    /// and marked "so far" until Sunday.
    private var volumeChart: some View {
        let cal = TrainingLog.calendar
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let starts = (0..<8).reversed().map { cal.date(byAdding: .weekOfYear, value: -$0, to: thisWeek) ?? thisWeek }
        let logs = TrainingLog.logs
        let totals = starts.map { start -> Double in
            let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
            return Double(logs.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.volume })
        }
        let last = starts.count >= 2 ? starts[starts.count - 2] : thisWeek
        return TrendChart(kind: .volume, points: TrendPoint.series(totals, dates: starts, partialLast: true),
                          caption: "Weekly volume",
                          context: "Last full week · \(last.formatted(.dateTime.month(.abbreviated).day()))",
                          contextTint: Sprint.muted, height: 140, identifier: "volumeChart")
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .boardCard()
    }
}

/// Dark text on an amber chip.
enum TrainInk {
    static let amber = Color(red: 0.169, green: 0.09, blue: 0.0)
}

// MARK: - Workout preview

/// Today's lifts before you start, as a board: tap a lift for its history
/// and how to, superset neighbours, add a lift, or Edit to reorder, remove
/// and swap. START is pinned to the bottom.
struct WorkoutPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @State private var detail: Lift?
    @State private var pairing: Lift?
    @State private var swapping: Stall?
    @State private var sharing = false
    @State private var editing = false
    @State private var kept: Set<String> = []
    @State private var swapped: [String: String] = [:]
    @State private var adding = false
    /// A lift's sheet zooms out of the row that opened it.
    @Namespace private var zoom

    /// The demo's stuck lift exists only in the screenshot walk.
    private func stall(for lift: Lift) -> Stall? { Motion.uiTesting ? Stall.all[lift.id] : nil }

    /// Today is a program day: the preview shows that day, read only (it's
    /// the program's), the same as Train and Home.
    private var programDay: TodayWorkout? {
        guard !session.isActive else { return nil }
        let t = session.today
        return t.isProgramDay ? t : nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                if let day = programDay {
                    programDayBoard(day)
                } else {
                VStack(alignment: .leading, spacing: 0) {
                    BoardHeader {
                        Text(session.isActive ? "Under way" : "Today · \(Day.today)").boardTag()
                    } trailing: {
                        Text("\(session.setsTotal) sets").boardTag(14).foregroundStyle(Sprint.muted)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.title == TodayPlan.defaultName ? "Today's workout" : session.title)
                            .font(.display(36, .black))
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                            .accessibilityAddTraits(.isHeader)
                        Text(planLine).tSub()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, Space.g3)
                    .overlay(alignment: .bottom) { BoardRule() }

                    ForEach(groups, id: \.first.id) { group in
                        if let second = group.second {
                            supersetBlock(group.first, second)
                        } else {
                            liftRow(group.first, tag: nil, divider: true)
                            if let stall = stall(for: group.first), !kept.contains(stall.liftID), swapped[stall.liftID] == nil {
                                stallCard(stall, name: group.first.name)
                            }
                        }
                    }
                    Button { adding = true } label: {
                        Label("Add a lift", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("previewAddLift")
                }
                .boardCard()
                }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g6)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        // Start sits in the bottom safe area, so the list scrolls clear of it.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(session.isActive ? "Back to workout" : (Motion.uiTesting ? "Start push day" : "Start workout")) { session.start() }
                .buttonStyle(.sprint())
                .padding(.horizontal, Space.g3)
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g2)
                .background(Sprint.bg)
                .accessibilityIdentifier("previewStart")
        }
        .sheet(item: $detail) { lift in
            LiftDetailSheet(lift: lift, footer: "Close")
                .navigationTransition(.zoom(sourceID: lift.id, in: zoom))
        }
        .sheet(isPresented: $adding) {
            ExerciseLibraryView { e in
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                    session.addLift(e)
                    session.select(0)
                    if !session.isActive { TodayPlan.save(name: session.title, lifts: session.lifts) }
                }
            }
        }
        .sheet(isPresented: $editing) { PlanEditorSheet() }
        .sheet(item: $swapping) { stall in
            SwapSheet(stall: stall, name: session.lifts.first { $0.id == stall.liftID }?.name ?? "") { pick in
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { swapped[stall.liftID] = pick }
            }
        }
        .sheet(item: $pairing) { lift in
            PairSheet(lift: lift)
        }
        .sheet(isPresented: $sharing) {
            ShareRoutineSheet()
        }
        .toolbar {
            if !session.isActive && (programDay?.editable ?? true) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit", systemImage: "slider.horizontal.3") { editing = true }
                        .accessibilityIdentifier("previewEdit")
                }
            }
            // Train together has no real friends yet: only the screenshot
            // walk shows it.
            if Motion.uiTesting {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.together) {
                        Label("Train together", systemImage: "person.2.fill")
                    }
                    .accessibilityIdentifier("trainTogether")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Share routine", systemImage: "square.and.arrow.up") { sharing = true }
                    .accessibilityIdentifier("shareRoutineButton")
            }
        }
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// A program day: its tag, name, top set and the day's lifts, set for
    /// set as Start opens them.
    private func programDayBoard(_ t: TodayWorkout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Day \((t.day ?? 0) + 1) · \(t.program ?? "")").boardTag().minimumScaleFactor(0.7)
            } trailing: {
                if t.deload {
                    StateTag(text: "Lighter week")
                } else {
                    Text(t.weekText ?? "").boardTag(14).foregroundStyle(Sprint.muted)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(t.title)
                    .font(.display(36, .black))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .accessibilityAddTraits(.isHeader)
                Text(t.ownDays ? "\(t.setCount) sets · \(t.note ?? "Edit keeps a change for this day")"
                               : "\(t.setCount) sets · the program's day, so it isn't edited here").tSub()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            .overlay(alignment: .bottom) { BoardRule() }
            ForEach(Array(t.items.enumerated()), id: \.element.lift.id) { i, item in
                let w = item.lift.boardWeight(item.top)
                Button { detail = item.lift } label: {
                    LiftRow(name: item.lift.name, glyph: item.lift.glyph, scheme: item.scheme, weight: w.value,
                            unit: w.unit, divider: i < t.items.count - 1)
                }
                .pressFeel()
                .matchedTransitionSource(id: item.lift.id, in: zoom)
            }
        }
        .boardCard()
    }

    /// "4 lifts · 15 sets · About 40 min": the time from your measured
    /// pace, else each lift's sets and rest (`WorkoutEstimate`).
    private var planLine: String {
        let lifts = session.lifts
        let line = "\(Voice.count(lifts.count, "lift", "lifts")) · \(Voice.count(session.setsTotal, "set", "sets"))"
        guard let time = Voice.about(TrainPace.estimate(lifts)) else { return line }
        return "\(line) · \(time)"
    }

    private struct LiftGroup { let first: Lift; let second: Lift? }

    /// Lifts in order, with each superset folded into one group.
    private var groups: [LiftGroup] {
        var out: [LiftGroup] = []
        var used: Set<String> = []
        for lift in session.lifts where !used.contains(lift.id) {
            used.insert(lift.id)
            if let id = session.pairs[lift.id], let b = session.lifts.first(where: { $0.id == id }) {
                used.insert(b.id)
                out.append(LiftGroup(first: lift, second: b))
            } else {
                out.append(LiftGroup(first: lift, second: nil))
            }
        }
        return out
    }

    private func liftRow(_ lift: Lift, tag: String?, divider: Bool) -> some View {
        let name = swapped[lift.id] ?? lift.name
        let w = lift.boardWeight(session.plannedTop(lift))
        let scheme = session.plannedItem(lift)?.scheme ?? lift.target
        return HStack(spacing: 0) {
            if let tag {
                Text(tag).font(.caption.weight(.heavy)).foregroundStyle(Sprint.muted)
                    .frame(width: 28, alignment: .trailing)
            }
            Button { detail = lift } label: {
                LiftRow(name: name, glyph: lift.glyph, scheme: scheme, weight: w.value, unit: w.unit, divider: false)
            }
            .pressFeel()
            .matchedTransitionSource(id: lift.id, in: zoom)
            .accessibilityHint("History, records and how to")
            .accessibilityIdentifier("lift-\(lift.id)")
            if tag == nil {
                Button { pairing = lift } label: {
                    Image(systemName: "link").font(.system(size: 13, weight: .bold)).foregroundStyle(Sprint.muted)
                        .frame(width: 32, height: 32)
                        .background(Sprint.s2, in: .circle)
                        .frame(width: 44, height: 48)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.trailing, Space.g1)
                .accessibilityLabel("Superset \(lift.name) with another lift")
                .accessibilityIdentifier("pair-\(lift.id)")
            }
        }
        .overlay(alignment: .bottom) { if divider { BoardRule().padding(.leading, 14) } }
    }

    private func stallCard(_ stall: Stall, name: String) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(CoachVoice.current.stalled(name, weeks: stall.weeks)).tTitle()
            Text(stall.detail).tSub()
            HStack(spacing: Space.g2) {
                Button { swapping = stall } label: { Label("See swaps", systemImage: "arrow.triangle.2.circlepath") }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityIdentifier("seeSwaps")
                Button("Keep it") { Motion.perform(Motion.glide, reduceMotion: reduceMotion) { _ = kept.insert(stall.liftID) } }
                    .buttonStyle(.sprint(.secondary, .small))
            }
            .padding(.top, Space.g1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.04))
        .overlay(alignment: .bottom) { BoardRule() }
    }

    private func supersetBlock(_ a: Lift, _ b: Lift) -> some View {
        let rest = session.pairRest[a.id] ?? 90
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Superset · rest \(TimeInterval(rest).clock) after both").tCap()
                Spacer()
                Button("Break") { Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.breakSuperset(a.id) } }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("break-\(a.id)")
            }
            .padding(.horizontal, 14)
            liftRow(a, tag: "A1", divider: true)
            liftRow(b, tag: "A2", divider: false)
        }
        .background(Color.white.opacity(0.03))
        .overlay(alignment: .bottom) { BoardRule() }
    }
}

/// Pick a neighbour to superset with and the rest after both.
private struct PairSheet: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let lift: Lift
    @State private var partnerID: String?
    @State private var rest = 90

    private var neighbours: [Lift] {
        guard let i = session.lifts.firstIndex(where: { $0.id == lift.id }) else { return [] }
        return [i + 1, i - 1]
            .filter { session.lifts.indices.contains($0) }
            .map { session.lifts[$0] }
            .filter { session.partner(of: $0.id) == nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            Text("Superset \(lift.name)").tM()
            Text("One set of each back to back, then rest once.").tSub()
            if neighbours.isEmpty {
                Text("The lifts next to this one are already paired.").tSub()
            } else {
                HStack(spacing: Space.g2) {
                    ForEach(neighbours) { other in
                        let on = (partnerID ?? neighbours.first?.id) == other.id
                        Button { partnerID = other.id } label: {
                            Label(other.name, systemImage: on ? "checkmark.circle.fill" : "circle")
                        }
                        .buttonStyle(.sprint(.secondary, .medium))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            HStack(spacing: Space.g3) {
                Text("Rest after both").tTitle()
                Spacer()
                Button("−15") { rest = max(15, rest - 15) }.buttonStyle(.sprint(.secondary, .small))
                Text(TimeInterval(rest).clock).nM().frame(width: 64)
                Button("+15") { rest = min(600, rest + 15) }.buttonStyle(.sprint(.secondary, .small))
            }
            Button("Make superset") {
                if let other = partnerID ?? neighbours.first?.id {
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.makeSuperset(lift.id, with: other, rest: rest) }
                }
                dismiss()
            }
            .buttonStyle(.sprint())
            .disabled(neighbours.isEmpty)
            .accessibilityIdentifier("makeSuperset")
        }
        .padding(Space.g4)
        .frame(maxHeight: .infinity, alignment: .top)
        .bruutSheet([.medium])
    }
}

extension Stall: Identifiable { var id: String { liftID } }

/// Three swaps that train the same thing, best fit first. The demo's stuck
/// lift only: UI tests.
private struct SwapSheet: View {
    @Environment(\.dismiss) private var dismiss
    let stall: Stall
    let name: String
    var onSwap: (String) -> Void
    @State private var choice = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Swap \(name)").tL()
                    Text("For 4 weeks, then you test it again").tSub()
                }
                Spacer()
                IconButton(systemName: "xmark", label: "Close") { dismiss() }
            }
            VStack(spacing: 0) {
                ForEach(Array(stall.swaps.enumerated()), id: \.offset) { i, s in
                    Button { choice = i } label: {
                        HStack(alignment: .top, spacing: Space.g3) {
                            Circle()
                                .strokeBorder(choice == i ? Color.white : Sprint.s3, lineWidth: choice == i ? 7 : 2)
                                .frame(width: 22, height: 22)
                            VStack(alignment: .leading, spacing: Space.g1) {
                                HStack(spacing: Space.g1) {
                                    Text(s.name).tTitle()
                                    if i == 0 { Tag(text: "Best fit", tint: Sprint.muted) }
                                    if let lift = ExerciseLibrary.named(s.name) {
                                        HStack(spacing: 4) {
                                            EquipmentIcon(kind: lift.glyph, filled: choice == i, size: 13)
                                            Text(lift.stations.first(where: \.ownsIcon)?.title ?? lift.equipment.rawValue)
                                        }
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(choice == i ? Color.white : Sprint.muted)
                                        .padding(.horizontal, Space.g2).padding(.vertical, 3)
                                        .background(Color.white.opacity(choice == i ? 0.16 : 0.08), in: .capsule)
                                    }
                                }
                                Text(s.why).tSub()
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, Space.g3)
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityAddTraits(choice == i ? .isSelected : [])
                }
            }
            Text("\(name) comes back on \(stall.retest).").tSub()
            Spacer()
            Button("Swap for 4 weeks") { onSwap(stall.swaps[choice].name); dismiss() }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("confirmSwap")
        }
        .padding(Space.g4)
        .bruutSheet()
    }
}
