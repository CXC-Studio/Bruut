import SwiftUI

/// Train: today's workout as a board with START at its foot, then the
/// week, the exercise library, workouts to start from, and the program.
/// History, records and muscles live on Progress. It wears the day's wash.
/// Every number is from this phone's log; UI tests see the demo.
struct TrainView: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage(SavedRoutines.key) private var routinesData = Data()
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
        let rest = DayKind.isRest
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DayHeader(title: "Train")

                if let interstitial {
                    banner(interstitial).padding(.top, Space.g2)
                }

                hero
                    .padding(.top, Space.g2)

                VStack(alignment: .leading, spacing: Space.g3) {
                    startFrom
                    exercisesRow
                    programSection
                    if TrainingLog.logs.contains(where: { $0.volume > 0 }) { volumeChart }
                }
                .padding(.top, Space.g6)
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, 96)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh { await reload() }
        .dayWash(rest: rest)
        .bruutBackground()
        .statusFade(DayKind.top(rest: rest))
        .sheet(isPresented: $editing) { PlanEditorSheet() }
        .onAppear {
            // Design-review renders (Scripts/screens.sh): the plan editor over Train.
            if Motion.uiTesting, UserDefaults.standard.string(forKey: "screen") == "editor", !editing {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(500))
                    editing = true
                }
            }
        }
    }

    // MARK: The week

    /// This week's days as squares, Monday first, from the log and the plan.
    private var weekDays: (trained: Set<Int>, today: Int) {
        let cal = TrainingLog.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
        let todayIndex = min(6, max(0, cal.dateComponents([.day], from: start, to: cal.startOfDay(for: .now)).day ?? 0))
        var trained = Set(TrainingLog.logs.filter { $0.date >= start }
            .compactMap { cal.dateComponents([.day], from: start, to: cal.startOfDay(for: $0.date)).day })
        if session.isActive, session.setsDone > 0 { trained.insert(todayIndex) }
        return (trained, todayIndex)
    }

    private var weekSquares: AheadWeek {
        let w = weekDays
        return AheadWeek(trained: w.trained, today: w.today, plan: Array(current?.week ?? "-------"))
    }

    /// Sessions this week and the target.
    private var weekCount: (done: Int, target: Int) {
        let week = TrainingLog.summary().current
        return (week?.sessions ?? 0, week?.target ?? TrainingLog.target)
    }

    /// "2 of 4 this week. 2 to go.", the count in bold.
    private var weekLine: some View {
        let c = weekCount
        let left = max(0, c.target - c.done)
        let count = Text("\(c.done) of \(c.target)").fontWeight(.bold)
        let tail = left == 0 ? "Week done." : "\(left) to go."
        return Text("\(count) this week. \(tail)")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.white.opacity(0.9))
            .accessibilityIdentifier("trainWeekHero")
    }

    /// The week's target is met and nothing is under way: the week is the hero.
    private var weekDone: Bool {
        let c = weekCount
        guard !session.isActive, c.target > 0, c.done >= c.target else { return false }
        if case .trained = todayState { return false }
        return true
    }

    // MARK: Hero

    @ViewBuilder private var hero: some View {
        if weekDone {
            weekDoneHero
            todayTile
                .padding(.top, Space.g5)
        } else {
            todayHero
        }
    }

    /// Today's workout: the week, the maths, the day in the wide face, the
    /// stats, the lifts on one tile, the grey pills and Start.
    private var todayHero: some View {
        let state = todayState
        let t = today
        let rows = lines(t)
        let shown = Array(rows.prefix(6))
        return VStack(alignment: .leading, spacing: 0) {
            weekSquares
            weekLine.padding(.top, Space.g3)

            titleBlock(state, t)
                .padding(.top, Space.g4)

            if !rows.isEmpty, !isRest(state) {
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, l in
                        AheadLiftRow(name: l.name, glyph: l.glyph, scheme: l.scheme, weight: l.weight, unit: l.unit,
                                     done: l.done)
                        if i < shown.count - 1 { TileRule().padding(.leading, 56) }
                    }
                    if rows.count > shown.count {
                        Text("+ \(rows.count - shown.count) more")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Sprint.muted)
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                    }
                }
                .padding(.vertical, 6)
                .aheadTile()
                .padding(.top, Space.g4)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("todayBoard")
            }

            actions(state)
                .padding(.top, Space.g3)

            startButton(state)
                .padding(.top, Space.g3)
        }
    }

    private func isRest(_ state: TodayState) -> Bool {
        if case .rest = state { return true }
        return false
    }

    /// The state word when there is one, the day in the wide face and its stats.
    @ViewBuilder private func titleBlock(_ state: TodayState, _ t: TodayWorkout) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            switch state {
            case .trained:
                HStack(spacing: 6) {
                    GreenTick(size: 16)
                    Text("Trained today").font(.subheadline.weight(.bold)).foregroundStyle(Color.white)
                }
            case .active:
                Text("Under way").font(.subheadline.weight(.bold)).foregroundStyle(Color.white)
            case .rest(let readiness):
                Text(readiness.map { "Readiness \($0.score). Rest keeps the week on track, or train lighter." }
                     ?? "Readiness says rest. Rest keeps the week on track, or train lighter.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.86))
                    .fixedSize(horizontal: false, vertical: true)
            case .planned:
                if t.isProgramDay, t.deload {
                    Text("Lighter week").font(.subheadline.weight(.bold)).foregroundStyle(Color.white)
                }
            }
            Text(title(state, t))
                .wide(.title)
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.55)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            StatsRow(stats: stats(state, t))
            if case .planned = state, let note = planNote(t) {
                Text(note)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .lineLimit(2)
            }
        }
    }

    private func title(_ state: TodayState, _ t: TodayWorkout) -> String {
        switch state {
        case .trained(let log): return (log.name?.isEmpty == false ? log.name : nil) ?? "Workout"
        case .rest: return "Rest day"
        default: return boardTitle(t)
        }
    }

    /// "48 min · 6 lifts · 20 sets", or what a trained day moved.
    private func stats(_ state: TodayState, _ t: TodayWorkout) -> [AheadStat] {
        switch state {
        case .trained(let log):
            var out: [AheadStat] = []
            if let end = log.finished {
                let minutes = Int((end.timeIntervalSince(log.date) / 60).rounded())
                if (1...300).contains(minutes) { out.append(AheadStat(value: "\(minutes)", word: "min")) }
            }
            let sets = LiftHistory.all.filter { $0.date == log.date }.count
            if sets > 0 { out.append(AheadStat(value: "\(sets)", word: sets == 1 ? "set" : "sets")) }
            if log.volume > 0 { out.append(AheadStat(value: log.volume.grouped, word: "lb")) }
            if !log.records.isEmpty {
                out.append(AheadStat(value: "\(log.records.count)", word: log.records.count == 1 ? "record" : "records", gold: true))
            }
            return out
        case .active:
            return [AheadStat(value: "\(session.setsDone)", word: "of \(session.setsTotal) sets"),
                    AheadStat(value: "\(session.lifts.count)", word: session.lifts.count == 1 ? "lift" : "lifts")]
        default:
            var out: [AheadStat] = []
            if let minutes = TrainPace.estimate(t) { out.append(AheadStat(value: "\(minutes)", word: "min")) }
            out.append(AheadStat(value: "\(t.items.count)", word: t.items.count == 1 ? "lift" : "lifts"))
            out.append(AheadStat(value: "\(t.setCount)", word: t.setCount == 1 ? "set" : "sets"))
            return out
        }
    }

    /// What changes the day, when something does: the waves' top set, a
    /// comeback, readiness, the program's note.
    private func planNote(_ t: TodayWorkout) -> String? {
        guard t.isProgramDay else { return nil }
        var bits: [String] = []
        if let top = t.topSet { bits.append("Top set \(top.weight) × \(top.reps)\(top.allOut ? "+" : "")") }
        if (1...99).contains(t.comeback) { bits.append("back at \(t.comeback)%") }
        else if t.readiness != .green { bits.append("readiness \(t.readiness.tag.lowercased())") }
        if let note = t.note { bits.append(note) }
        if let week = t.weekText, let name = t.program { bits.append("\(name), \(week.lowercased())") }
        return bits.isEmpty ? nil : bits.joined(separator: " · ")
    }

    /// Week done: "4 of 4" big, the green mark and the verdict, the week's
    /// time, sets and volume, and the squares.
    private var weekDoneHero: some View {
        let c = weekCount
        let records = Self.recordsThisWeek()
        let verdict = Text("Week done.").fontWeight(.bold)
        let tail = "\(c.done) \(c.done == 1 ? "workout" : "workouts")\(records > 0 ? ", \(records) \(records == 1 ? "record" : "records")" : "")."
        return VStack(alignment: .leading, spacing: Space.g3) {
            Text("\(c.done) of \(c.target)")
                .wide(.hero)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                GreenTick(size: 18).alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 3 }
                Text("\(verdict) \(tail)")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Color.white)
            }
            StatsRow(stats: weekStats)
            weekSquares
                .padding(.top, Space.g1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trainWeekHero")
    }

    /// "3h 14m · 82 sets · ▲ 9% volume", from this week's log.
    private var weekStats: [AheadStat] {
        let cal = TrainingLog.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
        let lastStart = cal.date(byAdding: .weekOfYear, value: -1, to: start) ?? start
        let logs = TrainingLog.logs
        let week = logs.filter { $0.date >= start }
        let seconds = week.reduce(0.0) { sum, log in
            guard let end = log.finished else { return sum }
            let s = end.timeIntervalSince(log.date)
            return (s > 0 && s < 5 * 3600) ? sum + s : sum
        }
        var out: [AheadStat] = []
        if seconds >= 60 {
            let m = Int((seconds / 60).rounded())
            out.append(AheadStat(value: m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)", word: m >= 60 ? "" : "min"))
        }
        let sets = LiftHistory.all.filter { $0.date >= start }.count
        if sets > 0 { out.append(AheadStat(value: "\(sets)", word: "sets")) }
        let volume = week.reduce(0) { $0 + $1.volume }
        let before = logs.filter { $0.date >= lastStart && $0.date < start }.reduce(0) { $0 + $1.volume }
        if before > 0, volume > 0 {
            let change = Int((Double(volume - before) / Double(before) * 100).rounded())
            out.append(AheadStat(value: "\(change >= 0 ? "▲" : "▼") \(abs(change))%", word: "volume"))
        }
        return out
    }

    /// Records set this calendar week, from the log.
    private static func recordsThisWeek() -> Int {
        let cal = TrainingLog.calendar
        guard let week = cal.dateInterval(of: .weekOfYear, for: .now) else { return 0 }
        return TrainingLog.logs.filter { week.contains($0.date) }.reduce(0) { $0 + $1.records.count }
    }

    /// Under the week done hero: today as a tile with grey pills. No white
    /// button: the week is done.
    private var todayTile: some View {
        let state = todayState
        let t = today
        let resting = isRest(state)
        return VStack(alignment: .leading, spacing: Space.g2) {
            HStack {
                Caps(text: "Today")
                Spacer()
                if let p = current, let status = ProgramRun.status(p) {
                    Text(status).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).lineLimit(1)
                }
            }
            Text(resting ? "Rest day" : title(state, t))
                .wide(.tile)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(spacing: Space.g2) {
                Button { start() } label: { GreyPill(title: resting ? "Train anyway" : "Start anyway", icon: "play.fill") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(onWaves ? "waveStart" : "trainStart")
                emptyButton
            }
        }
        .padding(14)
        .aheadTile()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("todayBoard")
    }

    // MARK: Banner

    /// The one interstitial, folded to a row until tapped. Its buttons are
    /// all secondary, so START stays the only primary on the screen.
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

    /// One lift as the tile shows it.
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
                return Line(id: lift.id, name: lift.name, glyph: lift.glyph, scheme: "\(done) of \(list.count) sets",
                            weight: w.value, unit: w.unit, done: !list.isEmpty && done == list.count)
            }
        }
        return t.items.map { item in
            let w = item.lift.boardWeight(item.top)
            return Line(id: item.lift.id, name: item.lift.name, glyph: item.lift.glyph, scheme: item.scheme,
                        weight: w.value, unit: w.unit)
        }
    }

    private func boardTitle(_ t: TodayWorkout) -> String {
        if session.isActive { return session.title == TodayPlan.defaultName ? "Today's workout" : session.title }
        return t.title
    }

    /// The grey pills: what you can do besides Start. Never the primary.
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
        Button { editing = true } label: { GreyPill(title: "Edit", icon: "slider.horizontal.3", onWash: true) }
            .buttonStyle(.plain)
            .accessibilityHint("Add, remove, swap or reorder today's lifts")
            .accessibilityIdentifier("trainEdit")
    }

    private var emptyButton: some View {
        Button { session.startEmpty() } label: { GreyPill(title: "Empty workout", icon: "plus", onWash: true) }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the logger with no lifts; add them as you go. \(Voice.justToday(plan: today.title))")
            .accessibilityIdentifier("trainEmpty")
    }

    private var detailsLink: some View {
        NavigationLink(value: Route.workout) { GreyPill(title: "Details", icon: "list.bullet", onWash: true) }
            .buttonStyle(.plain)
            .accessibilityLabel("Today's plan")
            .accessibilityIdentifier("trainPlan")
    }

    private var programDayLink: some View {
        NavigationLink(value: Route.programDay) { GreyPill(title: "Plan", icon: "list.bullet", onWash: true) }
            .buttonStyle(.plain)
            .accessibilityLabel("Today's plan")
            .accessibilityIdentifier("programToday")
    }

    /// Start, demoted on a day that's done or a rest day.
    private func quietStart(_ state: TodayState) -> some View {
        let title: String
        if case .trained = state { title = "Start another" } else { title = "Train anyway" }
        return Button { start() } label: { GreyPill(title: title, icon: "play.fill", onWash: true) }
            .buttonStyle(.plain)
            .accessibilityIdentifier(onWaves ? "waveStart" : "trainStart")
    }

    /// Start opens exactly the workout on the tile.
    private func start() {
        session.start(today)
    }

    /// The one white button: Start, or Resume naming the lift and sets.
    /// A trained or rest day has none: its grey pill starts.
    @ViewBuilder private func startButton(_ state: TodayState) -> some View {
        switch state {
        case .planned:
            let word = boardTitle(today)
            Button { start() } label: {
                HStack(spacing: Space.g2) {
                    Image(systemName: "play.fill").imageScale(.small)
                    Text(word == "Today's workout" ? "Start workout" : "Start \(word.lowercased())")
                }
            }
            .buttonStyle(.sprint())
            .accessibilityLabel(onWaves ? "Start \(today.name.lowercased())" : "Start workout")
            .accessibilityIdentifier(onWaves ? "waveStart" : "trainStart")
        case .active:
            Button { session.showsLogger = true } label: {
                VStack(spacing: 1) {
                    Text("Resume")
                    Text("\(session.lift.name) · \(session.setsDone) of \(session.setsTotal) sets")
                        .font(.caption.weight(.semibold))
                        .opacity(0.7)
                }
            }
            .buttonStyle(.sprint())
            .accessibilityLabel("Back to workout")
            .accessibilityIdentifier("trainResume")
        case .trained, .rest:
            EmptyView()
        }
    }

    // MARK: Exercises

    /// The library as one row tile, 52 tall: the search glyph, "Exercises",
    /// the count and a chevron. On a dumbbell-only kit it opens on the
    /// dumbbell lifts. A pushed page, with the nav.
    private var exercisesRow: some View {
        let dumbbells = KitFit.dumbbellFirst
        let count = dumbbells ? ExerciseLibrary.dumbbell.count : ExerciseLibrary.all.count
        return NavigationLink(value: Route.library(dumbbells: dumbbells)) {
            HStack(spacing: Space.g3) {
                Image(systemName: "magnifyingglass")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.white)
                    .accessibilityHidden(true)
                Text("Exercises").font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
                Spacer(minLength: Space.g2)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(count)").wide(.row).foregroundStyle(Color.white)
                    Text(dumbbells ? "dumbbell lifts" : "lifts").font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                }
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Sprint.faint)
            }
            .padding(.horizontal, Space.g4)
            .frame(minHeight: 52)
            .aheadTile()
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityIdentifier("exerciseLibrary")
    }

    // MARK: Start from

    /// Saved routines and the last few workouts, each one tap from the logger.
    @ViewBuilder private var startFrom: some View {
        let routines = SavedRoutines.decode(routinesData)
        let recent = session.isActive ? [] : PastWorkout.recent(limit: 3)
        if !session.isActive, !(routines.isEmpty && recent.isEmpty) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Caps(text: "Start from")
                    Spacer()
                    Text(routines.isEmpty ? "Recent" : "Routines · recent").font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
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
                    .overlay(alignment: .top) { TileRule() }
                    .accessibilityIdentifier("startFromScope")
            }
            .aheadTile()
        }
    }

    private func startRow(title: String, sub: String, icon: String, divider: Bool, id: String,
                          action: @escaping () -> Void) -> some View {
        HStack(spacing: Space.g3) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(Sprint.muted)
                .frame(width: 30, height: 30)
                .background(Sprint.s2, in: .rect(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(sub).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).lineLimit(1)
            }
            Spacer(minLength: Space.g2)
            Button(action: action) { GreyPill(title: "Start", icon: "play.fill") }
                .buttonStyle(.plain)
                .accessibilityLabel("Start \(title)")
                .accessibilityIdentifier(id)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 52)
        .overlay(alignment: .bottom) { if divider { TileRule().padding(.leading, 56) } }
        .accessibilityElement(children: .contain)
    }

    // MARK: Program

    /// Your program as a tile (its wave as bars on Training Max Waves), then
    /// the others, the ones your kit fits first.
    private var programSection: some View {
        let others = KitFit.ordered(TrainingProgram.all.filter { $0.name != program })
        let barbell = KitFit.barbellStation
        return VStack(alignment: .leading, spacing: Space.g3) {
            NavigationLink(value: Route.programs) {
                programCard
                    .zoomSource(ZoomID.programs, in: stackZoom, cornerRadius: Ahead.tileRadius)
            }
            .pressFeel()
            .accessibilityIdentifier("changeProgram")

            if !barbell {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("The dumbbell programs fit your kit. The barbell ones need a bar, a rack and a bench.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                    NavigationLink(value: Route.library(dumbbells: true)) {
                        GreyPill(title: "Dumbbell lifts", icon: "dumbbell.fill")
                    }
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

    /// "YOUR PROGRAM · WAVE 3", Change, the name and its four weeks.
    private var programCard: some View {
        let p = current
        let week = ProgramState.week
        return VStack(alignment: .leading, spacing: Space.g2) {
            HStack {
                Caps(text: p?.kind == .waves ? "Your program · wave \(ProgramState.wave)" : "Your program")
                Spacer()
                HStack(spacing: 4) {
                    Text("Change").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Sprint.faint)
                }
            }
            Text(program.isEmpty ? "My plan" : program)
                .wide(.name)
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            if p?.kind == .waves {
                WaveBars(week: week)
                    .padding(.top, Space.g1)
            } else if let p {
                Text(ProgramRun.status(p) ?? "\(p.daysText) a week · \(p.cycle) · \(p.level)")
                    .font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Your saved lifts, on weights from your log · pick a program")
                    .font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
            }
            if let p, !KitFit.fits(p) {
                Text("Needs a \(KitFit.needs(p).lowercased())")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.amber)
            }
        }
        .padding(14)
        .frame(minHeight: 106, alignment: .topLeading)
        .aheadTile()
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
                .wide(.row)
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(p.daysText) · \(p.minutes) min · \(p.level)")
                .font(.caption.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Label(fits ? "Fits your kit" : "Needs a barbell", systemImage: fits ? "checkmark" : "exclamationmark.triangle.fill")
                .font(.caption2.weight(.bold))
                .foregroundStyle(fits ? Sprint.done : Sprint.amber)
        }
        .padding(14)
        .frame(width: 196, height: 120, alignment: .topLeading)
        .aheadTile()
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
            .aheadTile()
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

    private var editable: Bool { !session.isActive && (programDay?.editable ?? true) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                header
                if let day = programDay {
                    titleBlock(day.title, stats: dayStats(day), note: day.ownDays ? day.note : "The program's day, so it isn't edited here.")
                    programDayTile(day)
                } else {
                    titleBlock(session.title == TodayPlan.defaultName ? "Today's workout" : session.title,
                               stats: sessionStats, note: nil)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(groups, id: \.first.id) { group in
                            if let second = group.second {
                                supersetBlock(group.first, second)
                            } else {
                                liftRow(group.first, tag: nil)
                                if let stall = stall(for: group.first), !kept.contains(stall.liftID), swapped[stall.liftID] == nil {
                                    stallCard(stall, name: group.first.name)
                                }
                            }
                            TileRule()
                        }
                        Button { adding = true } label: {
                            Label("Add a lift", systemImage: "plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .pressFeel()
                        .accessibilityIdentifier("previewAddLift")
                    }
                    .aheadTile()
                }
                if let line = mathsLine {
                    Text(line)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("previewMaths")
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g6)
        }
        .scrollIndicators(.hidden)
        .dayWash(rest: false)
        .bruutBackground()
        .statusFade(DayKind.top(rest: false))
        // Start sits in the bottom safe area, so the list scrolls clear of it.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                session.start()
            } label: {
                HStack(spacing: Space.g2) {
                    if !session.isActive { Image(systemName: "play.fill").imageScale(.small) }
                    Text(session.isActive ? "Back to workout" : startWord)
                }
            }
            .buttonStyle(.sprint())
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g2)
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
        .aheadPage()
    }

    /// "Start push day", from the day's real name.
    private var startWord: String {
        let title = programDay?.title ?? session.title
        if Motion.uiTesting && programDay == nil { return "Start push day" }
        return title == TodayPlan.defaultName || title.isEmpty ? "Start workout" : "Start \(title.lowercased())"
    }

    /// Back, "Fri, Dec 4 · Today", then Edit and Share as circles.
    private var header: some View {
        BackHeader(title: session.isActive ? "Under way" : "Today", onWash: true) {
            HStack(spacing: Space.g2) {
                // Train together has no real friends yet: only the screenshot walk shows it.
                if Motion.uiTesting {
                    NavigationLink(value: Route.together) {
                        Image(systemName: "person.2.fill")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 40, height: 40)
                            .background(Ahead.onWash, in: .circle)
                            .contentShape(MinHitShape())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Train together")
                    .accessibilityIdentifier("trainTogether")
                }
                if editable {
                    HeaderCircle(systemName: "slider.horizontal.3", label: "Edit", onWash: true) { editing = true }
                        .accessibilityIdentifier("previewEdit")
                }
                HeaderCircle(systemName: "square.and.arrow.up", label: "Share routine", onWash: true) { sharing = true }
                    .accessibilityIdentifier("shareRoutineButton")
            }
        }
    }

    /// The day's name in the wide face, its numbers, and a line under them.
    private func titleBlock(_ title: String, stats: [AheadStat], note: String?) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(title)
                .wide(.title)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("previewTitle")
            StatsRow(stats: stats)
            if let note {
                Text(note).font(.footnote.weight(.medium)).foregroundStyle(Color.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, Space.g2)
    }

    private var sessionStats: [AheadStat] {
        let lifts = session.lifts
        var out: [AheadStat] = []
        if let m = TrainPace.estimate(lifts) { out.append(AheadStat(value: "\(m)", word: "min")) }
        out.append(AheadStat(value: "\(lifts.count)", word: lifts.count == 1 ? "lift" : "lifts"))
        out.append(AheadStat(value: "\(session.setsTotal)", word: session.setsTotal == 1 ? "set" : "sets"))
        return out
    }

    private func dayStats(_ t: TodayWorkout) -> [AheadStat] {
        var out: [AheadStat] = []
        if let m = TrainPace.estimate(t) { out.append(AheadStat(value: "\(m)", word: "min")) }
        out.append(AheadStat(value: "\(t.items.count)", word: t.items.count == 1 ? "lift" : "lifts"))
        out.append(AheadStat(value: "\(t.setCount)", word: t.setCount == 1 ? "set" : "sets"))
        return out
    }

    /// "About 48 min. Done by 7:30 PM. Bench Press first."
    private var mathsLine: String? {
        guard !session.isActive else { return nil }
        let minutes = programDay.flatMap { TrainPace.estimate($0) } ?? TrainPace.estimate(session.lifts)
        let first = programDay?.items.first?.lift.name ?? session.lifts.first?.name
        var bits: [String] = []
        if let minutes, (minutes > 0) {
            bits.append("About \(minutes) min.")
            let end = Date.now.addingTimeInterval(TimeInterval(minutes * 60))
            bits.append("Done by \(end.formatted(date: .omitted, time: .shortened)).")
        }
        if let first { bits.append("\(first) first.") }
        return bits.isEmpty ? nil : bits.joined(separator: " ")
    }

    /// A program day: the day's lifts, set for set as Start opens them.
    private func programDayTile(_ t: TodayWorkout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TileHead(title: "Day \((t.day ?? 0) + 1) · \(t.program ?? "")",
                     trailing: t.deload ? "Lighter week" : t.weekText)
            ForEach(Array(t.items.enumerated()), id: \.element.lift.id) { i, item in
                let w = item.lift.boardWeight(item.top)
                Button { detail = item.lift } label: {
                    AheadLiftRow(name: item.lift.name, glyph: item.lift.glyph, scheme: item.scheme, weight: w.value,
                                 unit: w.unit, inline: true)
                }
                .pressFeel()
                .matchedTransitionSource(id: item.lift.id, in: zoom)
                .accessibilityIdentifier("lift-\(item.lift.id)")
                if i < t.items.count - 1 { TileRule().padding(.leading, 56) }
            }
        }
        .aheadTile()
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

    private func liftRow(_ lift: Lift, tag: String?, first: Bool = true) -> some View {
        let name = swapped[lift.id] ?? lift.name
        let w = lift.boardWeight(session.plannedTop(lift))
        let scheme = session.plannedItem(lift)?.scheme ?? lift.target
        return HStack(spacing: 0) {
            if let tag { SupersetTag(tag: tag, first: first) }
            Button { detail = lift } label: {
                AheadLiftRow(name: name, glyph: lift.glyph, scheme: scheme, weight: w.value, unit: w.unit, inline: true)
            }
            .pressFeel()
            .matchedTransitionSource(id: lift.id, in: zoom)
            .accessibilityHint("History, records and how to")
            .accessibilityIdentifier("lift-\(lift.id)")
            if tag == nil {
                Button { pairing = lift } label: {
                    Image(systemName: "link").font(.caption.weight(.bold)).foregroundStyle(Sprint.muted)
                        .frame(width: 30, height: 30)
                        .background(Sprint.s2, in: .circle)
                        .frame(width: 44, height: 48)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 6)
                .accessibilityLabel("Superset \(lift.name) with another lift")
                .accessibilityIdentifier("pair-\(lift.id)")
            }
        }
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
    }

    private func supersetBlock(_ a: Lift, _ b: Lift) -> some View {
        let rest = session.pairRest[a.id] ?? 90
        return VStack(alignment: .leading, spacing: 0) {
            SupersetHead(rest: rest, breakID: "break-\(a.id)") {
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.breakSuperset(a.id) }
            }
            liftRow(a, tag: "A1", first: true)
            liftRow(b, tag: "A2", first: false)
        }
        .background(Color.white.opacity(0.02))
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
