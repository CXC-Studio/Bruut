import SwiftUI

/// One lift: est. max over time, its goal, bests and sessions.
struct LiftPage: View {
    let name: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lift: Lift
    @State private var series: LiftSeries
    @State private var metric: LiftSeries.Metric
    @State private var span: LiftSeries.Span
    @State private var points: [LiftSeries.Point]
    /// The held session as an index into `points`; nil holds the newest.
    @State private var held: Int?
    @State private var scrubbing = false
    @State private var showAll = false

    /// Library lookup strips the program suffix. Restore it for both the
    /// historical series and the role that owns the saved request.
    static func loggedLift(named name: String) -> Lift {
        let base = LiftKit.lift(named: name) ?? PlateWall.fallback(name)
        guard name.hasSuffix(", volume") else { return base }
        return base.programmed(id: "\(base.id)-volume", name: name, sets: base.sets, reps: base.reps,
                               today: base.today, rest: base.restSeconds, keepsRecords: false)
    }

    @Environment(WorkoutSession.self) private var session

    init(name: String) {
        self.name = name
        let now = HomeDemo.now
        let (lift, series) = Self.read(name, now: now)
        let metric = series.heroMetric
        let span: LiftSeries.Span = .all
        _lift = State(initialValue: lift)
        _series = State(initialValue: series)
        _metric = State(initialValue: metric)
        _span = State(initialValue: span)
        let pts = Self.plotted(series, metric, in: span, now: now)
        _points = State(initialValue: pts)
        _held = State(initialValue: Self.scrubDemo(pts))
    }

    /// Build 28: a workout edited or deleted under this page. Read the lift
    /// again so the chart, bests and sessions match the log.
    private func reread() {
        let now = HomeDemo.now
        let (fresh, next) = Self.read(name, now: now)
        lift = fresh
        series = next
        // "Reps at" goes when no weight is left in two sessions.
        if !next.metrics.contains(metric) { metric = next.heroMetric }
        points = Self.plotted(next, metric, in: span, now: now)
        held = nil
    }

    /// The chart's points. "Reps at" follows the lift's key weight; without
    /// one it has nothing to draw.
    static func plotted(_ series: LiftSeries, _ metric: LiftSeries.Metric, in span: LiftSeries.Span,
                        now: Date) -> [LiftSeries.Point] {
        series.plot(metric, in: span, at: metric == .repsAt ? series.keyWeights().first : nil, now: now).points
    }

    /// The lift as its goal is saved, and the best estimate that goal
    /// starts from. Nil where this page shows no goal card.
    static func goalLift(named name: String, now: Date) -> (name: String, best: Int)? {
        let (lift, series) = read(name, now: now)
        guard TrainingMode.featuresOn, series.sessions.count > 1, LiftGoal.offers(lift.name),
              let estimate = LiftRecordBoard.build(series).estimate else { return nil }
        return (lift.name, estimate.value)
    }

    /// The lift's workouts as this page counts them, for the Progress tab's
    /// row: the same sets, without the drop sets the page prints under them.
    static func sessions(of name: String, now: Date) -> LiftSeries {
        let lift = loggedLift(named: name)
        let key = lift.name.lowercased()
        let sets = Motion.uiTesting ? PlateWall.currentSets(now: now).filter { $0.lift.lowercased() == key && $0.date <= now }
            : LiftHistory.compatibleSets(for: lift)
        return LiftSeries.build(sets, lift: lift)
    }

    private static func read(_ name: String, now: Date) -> (Lift, LiftSeries) {
        let base = Self.loggedLift(named: name)
        let lift = LiftHistory.apply(base)
        var series = LiftSeries.forSheet(lift)
        if Motion.uiTesting {
            // The screenshot walk's log (`DemoLog`): the same sets the
            // Progress tab's maxes, the calendar and the wall read, so the
            // page and its cell agree, with the bench's drop sets.
            let key = lift.name.lowercased()
            series = LiftSeries.build(PlateWall.currentSets(now: now).filter { $0.lift.lowercased() == key && $0.date <= now },
                                      lift: lift)
            let drops = PlateWall.currentDrops(now: now).filter { $0.lift.lowercased() == key && $0.date <= now }
            series.drops = Dictionary(grouping: drops, by: { $0.date })
                .mapValues { LiftHistory.dropLines($0) }
                .filter { !$0.value.isEmpty }
        }
        return (lift, series)
    }

    /// The screenshot walk holds a record session a little back from the end.
    private static func scrubDemo(_ points: [LiftSeries.Point]) -> Int? {
        guard Motion.uiTesting, points.count > 2 else { return nil }
        if let r = points.last(where: { $0.session.record && $0.id < points.count - 1 }) { return r.id }
        return points.count - 3
    }

    private var heldIndex: Int? {
        guard !points.isEmpty else { return nil }
        if let held, points.indices.contains(held) { return held }
        return points.count - 1
    }

    @AppStorage("hideStrengthLevels") private var hideLevels = false
    @AppStorage(LiftGoal.key) private var savedGoal = Data()
    @State private var m = BruutMetrics.phone
    @Environment(\.dynamicTypeSize) private var type
    /// At the accessibility sizes a line wraps where it is cut below them.
    private var large: Bool { type.isAccessibilitySize }

    // The Lift page (mockups/app-v1 src/c-pages2.js P_LIFT): the title,
    // the hero (the range, est. max, the chart with gold medals on
    // records, the held session's line), the compact goal, bests, sessions, then
    // the muscles, the how-to and All lifts.
    var body: some View {
        let board = LiftRecordBoard.build(series)
        let first = series.sessions.first
        let unread = series.isEmpty && StationBook.requires(lift.kit) ? Self.savedSets(lift, now: HomeDemo.now) : 0
        let sessions = series.isEmpty ? (unread > 0 ? countLabel(unread, "set") + " logged" : "No sessions yet")
            : countLabel(series.sessions.count, "session") + (first.map { " since " + Self.short($0.date) } ?? "")
        let facts = [lift.primary, lift.kitLabel, sessions].filter { !$0.isEmpty }.joined(separator: " · ")
        PrgPage(title: ProgressInk.name(lift.name), identifier: "liftPage") {
            PrgPageTitle(title: ProgressInk.name(lift.name), facts: facts, m: m)
            if series.isEmpty {
                empty(saved: unread)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.small ? 12 : 16)
            } else {
                hero
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.small ? 12 : 16)
                if TrainingMode.featuresOn, series.sessions.count > 1, let estimate = board.estimate, LiftGoal.offers(lift.name) {
                    LiftGoalControl(lift: lift.name, value: estimate.value, m: m)
                        .padding(.horizontal, m.gutter)
                        .padding(.top, m.gap)
                }
                if series.sessions.count > 1 {
                    bests(board)
                        .padding(.horizontal, m.gutter)
                        .padding(.top, m.gap)
                }
                sessionRows
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
                PlanHistoryButton(lift: lift)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
                if TrainingMode.featuresOn, !hideLevels, let estimate = board.estimate, HomeGlance.isMainLift(lift.name) {
                    level(estimate.value)
                        .padding(.horizontal, m.gutter)
                        .padding(.top, m.gap)
                }
            }
            if !lift.primary.isEmpty {
                muscles
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
            }
            more
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
        }
        .prgMetrics($m)
        .onChange(of: session.historyRevision) { reread() }
    }

    /// "Sep 2".
    private static func short(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// "Tue, Dec 8".
    private static func day(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// This lift's goal in the chart's unit, when the chart shows est. max.
    private var goalValue: Double? {
        guard metric == .estimate, let goal = LiftGoal.read(savedGoal), goal.name == lift.name else { return nil }
        return Units.value(goal.target)
    }

    // MARK: Hero

    private var hero: some View {
        // Always what the two switches say: this metric, this range.
        let head = LiftHeadline.make(series, metric, in: span, now: HomeDemo.now)
        let newBest = head?.newBest ?? false
        let label = (newBest ? "New best " : "Best ") + metricTitle(metric).lowercased()
        return PrgCard(m: m, bottom: m.pad - 2) {
            // The range first, as on Body and Steps: it changes everything
            // under it, the number included.
            PrgSegment(options: LiftSeries.Span.allCases.map { ($0, $0.short) },
                       selected: Binding(get: { span }, set: { span = $0; reload() }),
                       identifier: { "span-\($0.rawValue)" }, label: "Range", spokenTitle: { $0.spoken })
                .padding(.bottom, m.small ? 12 : 16)
            PrgCardLabel(label: label, note: head?.source, labelColor: head?.record == true ? BruutColor.gold : BruutColor.grey2)
            if let head {
                let shown = series.amount(metric, head.value)
                PrgNumberRow(value: shown.value, unit: shown.unit,
                             color: head.record ? BruutColor.gold : BruutColor.text, size: m.small ? 26 : 30)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("liftHero")
                PrgCaption(sinceText(head))
            } else {
                Text(metric == .estimate && series.best(.estimate) == nil
                     ? "An estimate needs a set of 1 to 10 reps" : "No sets in this range")
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .frame(minHeight: 36)
                    .accessibilityIdentifier("liftHero")
            }
            if series.metrics.count > 1 {
                PrgSegment(options: Self.ordered(series.metrics).map { ($0, metricTitle($0)) },
                           selected: Binding(get: { metric }, set: { metric = $0; reload() }),
                           identifier: { "metric-\($0.rawValue)" }, label: "Chart shows")
                    .padding(.top, 10)
            }
            if points.isEmpty {
                // The headline says why; the chart keeps its floor.
                BruutColor.hair.frame(height: 1)
                    .frame(height: 60, alignment: .bottom)
            } else {
                // A new metric or range is a new chart: the old one fades
                // out under it, in the same place.
                ZStack {
                    PrgLiftChart(points: points, held: held, goal: goalValue) { i, active in
                        if let i, i != held {
                            held = i
                            Feel.selection()
                        }
                        scrubbing = active
                    }
                    .id("\(metric.rawValue)-\(span.rawValue)")
                    .transition(.opacity)
                }
                .frame(height: m.small ? 108 : 132)
                .padding(.top, 10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(metricTitle(metric)) history, \(span.spoken.lowercased())")
                .accessibilityValue(heldIndex.map { callout(points[$0]).joined(separator: ", ") } ?? "")
                .accessibilityAdjustableAction { d in step(d == .increment ? 1 : -1) }
                .accessibilityIdentifier("strengthScrub")
                if let first = points.first?.date, let last = points.last?.date {
                    BruutAxis(leading: Self.short(first), trailing: Self.short(last))
                        .padding(.trailing, PrgLiftScale.gutter(points.map(\.value), goal: goalValue, factor: HomeType.factor(type)))
                        .padding(.top, 4)
                }
                heldLine
                    .padding(.top, m.small ? 6 : 8)
            }
        }
    }

    /// "+15 lb since Sep 2" with the change in green.
    private func sinceText(_ head: LiftHeadline) -> Text {
        guard series.sessions.count > 1 else { return Text("Your first session set the baseline") }
        guard head.count > 1 else { return Text("One session in this range") }
        guard head.gain != 0 else { return Text(span == .all ? "Your best so far" : "Your best in this range") }
        // The best never trails the range's first session, so any change is
        // progress: less help on an assisted lift counts too.
        let lead = Text("\(head.gain > 0 ? "+" : "−")\(series.gapText(metric, head.gain))").foregroundStyle(BruutColor.green)
        return Text("\(lead) since \(LiftSeries.shortDay(head.from, now: HomeDemo.now))")
    }

    /// The held session, or the legend when none is held.
    @ViewBuilder private var heldLine: some View {
        if let h = held, points.indices.contains(h) {
            let p = points[h]
            let set = series.compactSet(p.session.top)
            let value = series.amountText(metric, p.value)
            let tail = p.session.record ? Text(" · \(Text("record").foregroundStyle(BruutColor.gold))") : Text("")
            Text("\(Text(Self.day(p.session.date)).foregroundStyle(BruutColor.text).fontWeight(.semibold)) · \(set) · \(value)\(tail)")
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .monospacedDigit()
                .lineLimit(large ? nil : 1)
                .minimumScaleFactor(large ? 1 : 0.8)
        } else {
            // The key to the medals, while one is drawn.
            HStack(spacing: 6) {
                BruutMedal(size: 10)
                Text("Record")
            }
            .font(BruutFont.text(11, .medium, type))
            .foregroundStyle(BruutColor.grey2)
            .opacity(points.contains { $0.session.record } ? 1 : 0)
            .accessibilityHidden(!points.contains { $0.session.record })
        }
    }

    // MARK: Bests

    private func bests(_ board: LiftRecordBoard) -> some View {
        let plates = board.plates.count
        let reps = Array(board.reps.sorted { $0.reps < $1.reps }.prefix(5))
        return VStack(alignment: .leading, spacing: 0) {
            PrgCardLabel(label: "Bests", note: plates > 0 ? "\(countLabel(plates, "record")) since \(series.sessions.first.map { Self.short($0.date) } ?? "")" : nil,
                         noteColor: BruutColor.grey2)
            VStack(spacing: 0) {
                if let e = board.estimate {
                    bestRow(title: "Est. max", sub: Self.day(e.date) + (e.set.map { " · from \(series.compactSet($0))" } ?? ""),
                            value: Units.number(e.value), unit: Units.current.symbol, record: board.isRecord(e), last: board.topSet == nil)
                }
                if let t = board.topSet {
                    bestRow(title: lift.isTimedHold ? "Longest hold" : (lift.equipment == .bodyweight ? "Most reps" : series.isBand ? "Highest band" : "Heaviest set"), sub: Self.day(t.date),
                            value: t.set.map { series.compactSet($0) } ?? Units.number(t.value), unit: nil, record: board.isRecord(t), last: true)
                }
            }
            .padding(.top, 2)
            if !reps.isEmpty && !lift.isTimedHold {
                BruutEyebrow(text: "Rep maxes")
                    .padding(.top, 10)
                // Five columns, or at the accessibility sizes a row each.
                let list = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                let cell = large ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
                    : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                list {
                    ForEach(reps) { r in
                        cell {
                            Text(countLabel(r.reps, "rep"))
                                .font(BruutFont.text(11, .semibold, type))
                                .foregroundStyle(BruutColor.grey2)
                                .lineLimit(1)
                            Text(lift.equipment == .bodyweight ? "\(r.reps)" : series.isBand ? "\(r.weight)" : Units.number(r.weight))
                                .font(BruutFont.wide(17, type))
                                .tracking(-0.5)
                                .foregroundStyle(BruutColor.text)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, 8)
                PrgCaption(series.isBand ? "Highest band for each rep count" : "Heaviest weight for each rep count", color: BruutColor.grey2)
                    .padding(.top, 10)
            }
        }
        .padding(.top, m.pad - 2)
        .padding(.horizontal, m.pad)
        .padding(.bottom, m.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
    }

    /// Gold and the medal only for a best that was saved as a record: the
    /// first workout sets a baseline, which beat nothing.
    private func bestRow(title: String, sub: String, value: String, unit: String?, record: Bool, last: Bool) -> some View {
        let ink = record ? BruutColor.gold : BruutColor.text
        return HStack(spacing: 0) {
            Group {
                if record {
                    BruutMedal(size: 16)
                } else {
                    BruutLiftIcon(key: BruutIcons.key(lift: lift.name), size: 16, color: BruutColor.grey2)
                }
            }
            .frame(width: m.prgIcon + m.prgTextGap, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                Text(sub)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(large ? nil : 1)
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            BruutNumber(value: value, unit: unit, size: m.small ? 16 : 17, color: ink, unitColor: ink, unitSize: 11)
        }
        .frame(minHeight: m.prgRow2)
        .overlay(alignment: .bottom) {
            if !last { BruutColor.hair.frame(height: 1).padding(.leading, m.prgIcon + m.prgTextGap) }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Sessions

    private var sessionRows: some View {
        let all = Array(series.sessions.reversed())
        let shown = showAll ? all : Array(all.prefix(5))
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: HomeDemo.now)
        let indexed = Dictionary(grouping: logs, by: \.date)
        return VStack(alignment: .leading, spacing: 0) {
            PrgCardLabel(label: "Sessions", note: "\(all.count) since \(series.sessions.first.map { Self.short($0.date) } ?? "")")
            VStack(spacing: 0) {
                ForEach(shown) { visit in
                    if let log = indexed[visit.date]?.first {
                        NavigationLink {
                            WorkoutDetailView(workout: CalendarWorkout(log: log, sets: PlateWall.currentSets(now: HomeDemo.now).filter { $0.date == log.date }))
                        } label: {
                            SessionRow(series: series, session: visit, m: m, chevron: true, last: visit.id == shown.last?.id && all.count <= 5)
                        }
                        .buttonStyle(PrgRowButtonStyle())
                    } else {
                        SessionRow(series: series, session: visit, m: m, chevron: false, last: visit.id == shown.last?.id && all.count <= 5)
                    }
                }
                if all.count > 5 {
                    Button {
                        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { showAll.toggle() }
                    } label: {
                        PrgRow(title: showAll ? "Show fewer" : "All \(all.count) sessions", chevron: !showAll, last: true, dim: true, m: m) {
                            EmptyView()
                        }
                    }
                    .buttonStyle(PrgRowButtonStyle())
                    .accessibilityIdentifier("liftShowAll")
                }
            }
            .padding(.top, 2)
        }
        .padding(.top, m.pad - 2)
        .padding(.horizontal, m.pad)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("liftSessions")
    }

    // MARK: Strength level, muscles, more

    private func level(_ estimate: Int) -> some View {
        let store = BodyStore.shared
        return PrgCard(m: m) {
            HStack {
                PrgCardLabel(label: "Strength level")
                Button("Hide") { hideLevels = true }
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.grey1)
                    .frame(minWidth: 44, minHeight: 44)
                    .padding(.vertical, -14)
            }
            if let kg = store.latest?.value, kg.isFinite, kg > 0 {
                let weight = kg / BodyUnits.kgPerLb
                let ratio = Double(estimate) / weight
                PrgNumberRow(value: String(format: "%.2f", ratio), unit: "× body weight", size: m.tileNumber)
                // The existing threshold table applies to men only.
                if BodyNumbers.shared.stats.male == true,
                   let main = MainLift.allCases.first(where: { $0.exercise == lift.name }),
                   let level = SmartSets.level(lift: main.rawValue, estimated: estimate, bodyweight: weight) {
                    BruutMeter(fraction: min(1, (Double(level.index) + level.progress) / Double(max(1, SmartSets.levels.count))),
                               color: BruutColor.text)
                        .padding(.top, 8)
                    PrgCaption(level.name, color: BruutColor.text)
                        .padding(.top, 6)
                }
                PrgCaption("A rough guide from your est. max and body weight", color: BruutColor.grey2)
                    .padding(.top, 6)
            } else {
                NavigationLink { BodyPage() } label: {
                    PrgRow(glyph: .scale, title: "Log weight", sub: "Shows your max against body weight", last: true, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
            }
        }
    }

    private var muscles: some View {
        let targets = MuscleTargets.of(lift: lift.name)
        let marks = Dictionary((targets?.all ?? []).map { ($0, 1.0) }, uniquingKeysWith: { a, _ in a })
        return PrgCard(m: m) {
            PrgCardLabel(label: "Muscles")
            HStack(spacing: 16) {
                HStack(spacing: 0) {
                    StoryMuscleFigure(side: .front, sets: marks)
                    StoryMuscleFigure(side: .back, sets: marks)
                }
                .frame(width: 96, height: 120)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    muscleLine("Main", lift.primary)
                    if !lift.secondary.isEmpty { muscleLine("Helping", lift.secondary) }
                    muscleLine("Equipment", lift.kitLabel)
                }
            }
            .padding(.top, 8)
        }
    }

    private func muscleLine(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            BruutEyebrow(text: label)
            Text(value)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var more: some View {
        VStack(spacing: 0) {
            NavigationLink { LiftHowToPage(name: lift.name) } label: {
                PrgRow(title: "How to " + ProgressInk.name(lift.name).lowercased(), m: m) { EmptyView() }
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("liftHowTo")
            NavigationLink { AllLiftsPage() } label: {
                PrgRow(title: "All lifts", last: true, m: m) { EmptyView() }
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("liftAllLifts")
        }
        .padding(.horizontal, m.pad)
        .bruutSurface()
    }

    /// Every set saved under the lift's name, on any machine or none: the
    /// page's own list leaves out those not on the machine picked for it.
    private static func savedSets(_ lift: Lift, now: Date) -> Int {
        Motion.uiTesting ? 0 : LiftHistory.sets(for: lift.name).filter { $0.date <= now }.count
    }

    /// What the page says with no session to show. A cable, machine or
    /// assisted lift keeps one history a machine, so sets can be in the log
    /// and none be here: it never says then that nothing was logged.
    nonisolated static func emptyWords(saved: Int, needsMachine: Bool, picked: Bool) -> (title: String, line: String) {
        guard saved > 0, needsMachine else { return (title: "No sets yet", line: "Log one set and its history starts here.") }
        let sets = countLabel(saved, "set")
        if picked { return (title: "No sets on this machine yet", line: "\(sets) logged without it \(saved == 1 ? "stays" : "stay") in your log.") }
        return (title: "\(sets) logged, no machine picked",
                line: "Pick your machine in Profile, under Equipment, to track this lift here. Past sets stay in your log.")
    }

    /// A lift with nothing to show: one card that says why.
    private func empty(saved: Int) -> some View {
        let words = Self.emptyWords(saved: saved, needsMachine: StationBook.requires(lift.kit),
                                    picked: StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID) != nil)
        return PrgCard(m: m) {
            PrgCardLabel(label: series.isBand ? "Top set" : "Est. max")
            Text(words.title)
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 36, alignment: .leading)
            PrgNote(text: words.line)
        }
    }

    /// "Est. max", "Top set", "Volume", "Reps at 185".
    private func metricTitle(_ m: LiftSeries.Metric) -> String {
        switch m {
        case .estimate: return "Est. max"
        case .repsAt: return series.keyWeights().first.map { series.isBand ? "Reps at band \($0)" : "Reps at \(Units.number($0))" } ?? "Reps at"
        default: return m.title
        }
    }

    /// The switch reads Est. max, Top set, Volume, Reps at, as drawn: the
    /// estimate first wherever a lift has one.
    private static func ordered(_ metrics: [LiftSeries.Metric]) -> [LiftSeries.Metric] {
        metrics.filter { $0 == .estimate } + metrics.filter { $0 != .estimate }
    }

    private func reload() {
        let pts = Self.plotted(series, metric, in: span, now: HomeDemo.now)
        withAnimation(reduceMotion ? nil : Motion.fade) {
            points = pts
            held = nil
        }
    }

    private func step(_ by: Int) {
        guard let i = heldIndex else { return }
        held = min(max(0, i + by), points.count - 1)
    }

    // MARK: The held session

    /// The callout's two lines: "Mon, Nov 9 · 185 × 9" and "241 lb".
    private func callout(_ p: LiftSeries.Point) -> [String] {
        let top = series.compactSet(p.session.top)
        return ["\(p.session.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(top)",
                series.amountText(metric, p.value) + (p.session.record ? ", record" : "")]
    }

    /// "**Your best.** 6 lb over Oct 26." (gold), or the change on the
    /// session before.
    private func maths(_ i: Int) -> Text {
        let p = points[i]
        let unit = series.unit(metric)
        // Whole numbers, or halves in kilograms: "2.5 kg over Oct 26".
        let change: Double? = p.change.map { Units.current == .kg ? ($0 * 2).rounded() / 2 : $0.rounded() }
        let c2: (Double) -> String = { Units.current == .kg ? LiftSeries.valueText(abs($0)) : "\(Int(abs($0)))" }
        let before = i > 0 ? points[i - 1].session.date.formatted(.dateTime.month(.abbreviated).day()) : "the session before"
        if p.best {
            let lead = Text("Your best.").foregroundStyle(BruutColor.gold).bold()
            if let c = change, c != 0 {
                return Text("\(lead) \(c2(c)) \(unit) over \(before).")
            }
            return Text("\(lead) The highest yet.")
        }
        guard let c = change else { return Text("Your first session with this lift.") }
        if c == 0 { return Text("Same as \(before).") }
        let up = series.higherIsBetter(metric) ? c > 0 : c < 0
        if up {
            return Text("\(Text("▲ \(c2(c)) \(unit)").foregroundStyle(BruutColor.green)) on \(before).")
        }
        return Text("\(c2(c)) \(unit) under \(before).")
    }

}

/// The lift page's headline: the best of the chosen metric among the
/// sessions in the chosen range, and how far it's come since the range's
/// first session. Read from every session, never from a thinned chart.
struct LiftHeadline: Equatable {
    /// The best value in the range, and the workout that first reached it.
    let value: Double
    let date: Date
    /// "from 205 × 5 · Dec 8": the set it came from, where one set did.
    let source: String
    /// The latest session set it, and it beats every session before.
    let newBest: Bool
    /// `newBest`, on a workout that saved a record: what gold means here. A
    /// new high in volume is no record.
    let record: Bool
    /// Against the range's first session, in the metric's own sign.
    let gain: Double
    /// The range's first session with this metric.
    let from: Date
    /// Sessions in the range with this metric.
    let count: Int

    static func make(_ series: LiftSeries, _ metric: LiftSeries.Metric, in span: LiftSeries.Span,
                     now: Date, calendar: Calendar = .current) -> LiftHeadline? {
        let weight = metric == .repsAt ? series.keyWeights().first : nil
        let points = series.points(metric, in: span, at: weight, now: now, calendar: calendar)
        guard let first = points.first else { return nil }
        let up = series.higherIsBetter(metric)
        var best = first
        for p in points where (up ? p.value > best.value : p.value < best.value) { best = p }
        let day = LiftSeries.shortDay(best.date, now: now)
        let set: String?
        switch metric {
        case .estimate: set = best.session.estimateFrom.map { "from \(series.compactSet($0))" }
        case .topSet: set = series.compactSet(best.session.top)
        case .volume, .repsAt: set = nil
        }
        let newBest = best.best && best.date == series.sessions.last?.date
        return LiftHeadline(value: best.value, date: best.date, source: set.map { "\($0) · \(day)" } ?? day,
                            newBest: newBest, record: newBest && metric != .volume && best.session.record,
                            gain: best.value - first.value, from: first.date, count: points.count)
    }
}

/// One session (P_LIFT's rows): the sets with the top set first, the day
/// and its est. max or volume under them, notes, and on the right Record in
/// gold, the change on last time, or Same / First.
private struct SessionRow: View {
    let series: LiftSeries
    let session: LiftSeries.Session
    let m: BruutMetrics
    var chevron = true
    var last = false
    @Environment(\.dynamicTypeSize) private var type
    private var large: Bool { type.isAccessibilitySize }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                setsLine
                    .font(BruutFont.text(15, .semibold, type))
                    .monospacedDigit()
                    .lineLimit(large ? nil : 1)
                    .minimumScaleFactor(large ? 1 : 0.75)
                Text(detail)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(large ? nil : 1)
                // Notes written on its sets, each with its set number.
                ForEach(notes, id: \.self) { note in
                    NoteLine(text: note, lines: 2)
                }
            }
            .padding(.vertical, m.small ? 7 : 9)
            .layoutPriority(1)
            Spacer(minLength: 4)
            change
            if chevron {
                BruutEndChevron()
            }
        }
        .frame(minHeight: m.prgRow2)
        .overlay(alignment: .bottom) {
            if !last { BruutColor.hair.frame(height: 1) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// "205 × 5 · 5 · 4", the top set first.
    private var setsLine: Text {
        let top = Text(series.compactSet(session.top)).foregroundStyle(BruutColor.text)
        let topIndex = series.topIndex(in: session)
        let rest = session.sets.indices.filter { $0 != topIndex }.map { i -> String in
            let s = session.sets[i]
            if series.lift.isTimedHold { return series.chipText(s) }
            return s.weight == session.top.weight ? "\(s.reps)" : series.chipText(s).replacingOccurrences(of: "×", with: " × ")
        }
        if rest.isEmpty { return top }
        return Text("\(top)\(Text(" · " + rest.joined(separator: " · ")).foregroundStyle(BruutColor.grey1))")
    }

    /// "Set 2: felt fast", one per set with a note.
    private var notes: [String] {
        session.sets.compactMap { s in s.note.map { "Set \(s.position + 1): \($0)" } }
    }

    /// "Tue, Dec 8 · est. max 241", or the sets and volume, or the drop set.
    private var detail: String {
        let day = session.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        if let drop = series.drops[session.date]?.first {
            return "\(day) · ↳ D1 \(LiftHistory.shownSet(drop.set).replacingOccurrences(of: "×", with: " × "))"
        }
        if let e = session.estimate { return "\(day) · est. max \(Units.number(e))" }
        let volume = session.volume > 0 ? " · \(Units.total(session.volume)) \(Units.current.symbol)" : ""
        return "\(day) · \(countLabel(session.setCount, "set"))\(volume)"
    }

    @ViewBuilder private var change: some View {
        if session.record {
            HStack(spacing: 5) {
                BruutMedal(size: 10)
                Text("Record")
            }
            .font(BruutFont.text(11, .semibold, type))
            .foregroundStyle(BruutColor.gold)
        } else {
            switch series.change(of: session) {
            case .up(let s):
                BruutChip(kind: .up(s))
            case .down(let s):
                Text(s).font(BruutFont.text(11, .semibold, type)).foregroundStyle(BruutColor.grey1)
            case .same:
                Text("Same").font(BruutFont.text(11, .semibold, type)).foregroundStyle(BruutColor.grey2)
            case .first:
                Text("Baseline").font(BruutFont.text(11, .semibold, type)).foregroundStyle(BruutColor.grey2)
            }
        }
    }
}

// MARK: - The chart

/// A dot per session, white, gold where the session set a record; dashed guides at two round values labelled right; months
/// under it. The held session gets a ring, a line up to its callout, and
/// the other dots dim while scrubbing.
struct LiftDots: View {
    let points: [LiftSeries.Point]
    let held: Int?
    let scrubbing: Bool
    let gold: Color
    let callout: (LiftSeries.Point) -> [String]
    /// The session under the finger (nil when none), and whether a drag is on.
    let pick: (Int?, Bool) -> Void

    private let top: CGFloat = 52
    private let bottom: CGFloat = 18
    private let right: CGFloat = 30

    var body: some View {
        GeometryReader { g in
            let plot = CGRect(x: 6, y: top, width: g.size.width - right - 12, height: g.size.height - top - bottom)
            let xs = xPositions(in: plot)
            let scale = yScale()
            ZStack(alignment: .topLeading) {
                // Guides.
                ForEach(scale.guides, id: \.self) { v in
                    let y = yFor(v, scale, plot)
                    Path { p in
                        p.move(to: CGPoint(x: plot.minX, y: y))
                        p.addLine(to: CGPoint(x: plot.maxX + 6, y: y))
                    }
                    .stroke(Color.white.opacity(0.24), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    Text(Self.axis(v))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.6))
                        .position(x: plot.maxX + right / 2 + 4, y: y)
                }
                // Months.
                ForEach(monthTicks(xs: xs), id: \.x) { t in
                    Text(t.label.uppercased())
                        .font(.caption2.weight(.bold))
                        .tracking(0.9)
                        .foregroundStyle(Color.white.opacity(0.55))
                        .position(x: t.x, y: g.size.height - bottom / 2 + 2)
                }
                // The held session's line and callout.
                if let h = held, points.indices.contains(h) {
                    let x = xs[h]
                    let y = yFor(points[h].value, scale, plot)
                    Path { p in
                        p.move(to: CGPoint(x: x, y: 40))
                        p.addLine(to: CGPoint(x: x, y: y))
                    }
                    .stroke(Color.white.opacity(0.5), lineWidth: 1)
                    calloutView(points[h])
                        .position(x: min(max(x, 70), g.size.width - 70), y: 20)
                }
                Path { path in
                    for point in points {
                        let position = CGPoint(x: xs[point.id], y: yFor(point.value, scale, plot))
                        if point.id == 0 { path.move(to: position) } else { path.addLine(to: position) }
                    }
                }.stroke(.white.opacity(0.8), lineWidth: 1.5)
                // Dots.
                ForEach(points) { p in
                    let isHeld = p.id == held
                    let x = xs[p.id]
                    let y = yFor(p.value, scale, plot)
                    ZStack {
                        if isHeld {
                            Circle()
                                .strokeBorder(p.session.record ? gold : Color.white, lineWidth: 2)
                                .frame(width: 22, height: 22)
                        }
                        Circle()
                            .fill(p.session.record ? gold : Color.white)
                            .frame(width: 10, height: 10)
                    }
                    .opacity(isHeld || held == nil ? 1 : (scrubbing ? 0.3 : 0.55))
                    .position(x: x, y: y)
                }
            }
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in pick(nearest(v.location.x, xs), true) }
                    .onEnded { v in pick(nearest(v.location.x, xs), false) }
            )
        }
    }

    private func calloutView(_ p: LiftSeries.Point) -> some View {
        let lines = callout(p)
        return VStack(spacing: 0) {
            Text(lines.first ?? "")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.black.opacity(0.6))
            Text(lines.count > 1 ? lines[1] : "")
                .wide(.small)
                .foregroundStyle(Color.black)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color.white, in: .rect(cornerRadius: 10, style: .continuous))
    }

    private func xPositions(in plot: CGRect) -> [CGFloat] {
        guard let a = points.first?.date, let b = points.last?.date, b > a else {
            return points.map { _ in plot.midX }
        }
        let span = b.timeIntervalSince(a)
        return points.map { plot.minX + plot.width * CGFloat($0.date.timeIntervalSince(a) / span) }
    }

    private func nearest(_ x: CGFloat, _ xs: [CGFloat]) -> Int? {
        xs.indices.min { abs(xs[$0] - x) < abs(xs[$1] - x) }
    }

    private struct Scale { let lo: Double; let hi: Double; let guides: [Double] }

    private func yScale() -> Scale {
        let vs = points.map(\.value)
        guard let lo = vs.min(), let hi = vs.max() else { return Scale(lo: 0, hi: 1, guides: []) }
        let pad = max(hi - lo, max(hi * 0.08, 4)) * 0.25
        let a = max(0, lo - pad), b = hi + pad
        let range = b - a
        let raw = range / 3
        let steps: [Double] = [1, 2, 5, 10, 20, 25, 50, 100, 200, 250, 500, 1000, 2000, 5000, 10_000, 20_000, 50_000]
        let step = steps.first { $0 >= raw } ?? raw
        let first = (a / step).rounded(.up) * step
        var guides: [Double] = []
        var v = first
        while v < b, guides.count < 2 {
            guides.append(v)
            v += step
        }
        return Scale(lo: a, hi: b, guides: guides)
    }

    private func yFor(_ v: Double, _ s: Scale, _ plot: CGRect) -> CGFloat {
        let t = (v - s.lo) / max(0.0001, s.hi - s.lo)
        return plot.maxY - plot.height * CGFloat(t)
    }

    private struct Tick { let x: CGFloat; let label: String }

    private func monthTicks(xs: [CGFloat]) -> [Tick] {
        guard let a = points.first?.date, let b = points.last?.date, b > a, let fx = xs.first, let lx = xs.last else { return [] }
        let cal = TrainingLog.calendar
        var out: [Tick] = []
        var m = cal.dateInterval(of: .month, for: a)?.start ?? a
        let span = b.timeIntervalSince(a)
        let fmt = Date.FormatStyle().month(.abbreviated)
        while m <= b {
            let t = m.timeIntervalSince(a) / span
            let x = fx + (lx - fx) * CGFloat(max(0, t))
            if out.last.map({ x - $0.x > 34 }) ?? true { out.append(Tick(x: max(fx + 10, x), label: m.formatted(fmt))) }
            m = cal.date(byAdding: .month, value: 1, to: m) ?? b.addingTimeInterval(1)
        }
        return out
    }

    nonisolated private static func axis(_ v: Double) -> String {
        if v >= 10_000 { return "\(Int(v / 1000))k" }
        if abs(v - v.rounded()) >= 0.05 { return Units.trim(v) }
        return "\(Int(v.rounded()))"
    }
}
