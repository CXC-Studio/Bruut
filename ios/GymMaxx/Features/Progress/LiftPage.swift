import SwiftUI

/// Saved strength history, plan comparisons and optional display goals.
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

    init(name: String) {
        self.name = name
        let now = HomeDemo.now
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
        let metric = series.heroMetric
        let span: LiftSeries.Span = .all
        _lift = State(initialValue: lift)
        _series = State(initialValue: series)
        _metric = State(initialValue: metric)
        _span = State(initialValue: span)
        let pts = series.plot(metric, in: span, now: now).points
        _points = State(initialValue: pts)
        _held = State(initialValue: Self.scrubDemo(pts))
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

    var body: some View {
        let board = LiftRecordBoard.build(series)
        let facts = countLabel(series.sessions.count, "session") + (series.sessions.first.map { " since " + $0.date.formatted(.dateTime.month(.abbreviated).day()) } ?? "")
        ProgressDetailPage(title: ProgressInk.name(lift.name), eyebrow: [lift.primary, lift.kitLabel].filter { !$0.isEmpty }.joined(separator: " · "), facts: facts) {
            if series.isEmpty {
                empty
            } else {
                chart
                if TrainingMode.featuresOn, let estimate = board.estimate, HomeGlance.isMainLift(lift.name) {
                    LiftGoalControl(lift: lift.name, value: estimate.value)
                }
                PlanHistoryButton(lift: lift)
                sessionRows
                if TrainingMode.featuresOn, !hideLevels, let estimate = board.estimate, HomeGlance.isMainLift(lift.name) {
                    level(estimate.value)
                }
                if !board.reps.isEmpty { bests(board.reps) }
            }
            if !lift.primary.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ProgressHeading(text: "Muscles")
                    HStack(spacing: 16) {
                        let targets = MuscleTargets.of(lift: lift.name)
                        let marks = Dictionary((targets?.all ?? []).map { ($0, 1.0) }, uniquingKeysWith: max)
                        HStack(spacing: 0) {
                            StoryMuscleFigure(side: .front, sets: marks)
                            StoryMuscleFigure(side: .back, sets: marks)
                        }.frame(width: 96, height: 120)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Main").progressCaption()
                            Text(lift.primary).font(.headline)
                            if !lift.secondary.isEmpty {
                                Text("Helping").progressCaption()
                                Text(lift.secondary).font(.subheadline)
                            }
                            Text("Kit").progressCaption()
                            Text(lift.kitLabel).font(.subheadline)
                        }
                    }
                }.progressCard()
            }
            NavigationLink { LiftHowToPage(name: lift.name) } label: {
                HealthRow(icon: "book", title: "How to do " + ProgressInk.name(lift.name), sub: "Setup, movement and common mistakes")
                    .progressCard(vertical: 8)
            }.accessibilityIdentifier("liftHowTo")
        }
        .accessibilityIdentifier("liftPage")
    }

    private var chart: some View {
        let m = series.heroMetric
        let best = series.best(m)
        return VStack(spacing: 10) {
            Text(metricTitle(m).uppercased()).font(.caption.bold()).foregroundStyle(BruutColor.grey1)
            if let best {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(LiftSeries.valueText(best.value)).font(TileType.number(38))
                    Text(series.unit(m)).progressCaption()
                }.accessibilityIdentifier("liftHero")
                if let base = series.sessions.first(where: { series.value(m, of: $0) != nil }),
                   let value = series.value(m, of: base), best.value != value {
                    let change = LiftSeries.valueText(abs(best.value - value))
                    Text("\(best.value > value ? "+" : "−")\(change) \(series.unit(m)) since \(ProgressInk.day(base.date))")
                        .font(.caption.bold()).foregroundStyle(BruutColor.green)
                }
                if m == .estimate, let source = best.session.estimateFrom {
                    Text("What you could lift once, estimated from \(series.setText(source))").progressCaption()
                }
            } else {
                Text("An estimate needs a set of 1 to 10 reps.").progressCaption()
            }
            if series.metrics.count > 1 {
                WashSwitch(options: Self.ordered(series.metrics), selected: metric, title: metricTitle,
                           identifier: { "metric-\($0.rawValue)" }, label: "Chart shows") { m in
                    metric = m
                    reload()
                }
            }
            WashSwitch(options: LiftSeries.Span.allCases, selected: span, title: { $0.short },
                       identifier: { "span-\($0.rawValue)" }, label: "Span") { s in
                span = s
                reload()
            }
            ProgressHeading(text: "\(metricTitle(metric)) in \(series.unit(metric))", detail: "● Record")
            if points.isEmpty {
                Text("No matching sets in this period.").progressCaption()
            } else {
                LiftDots(points: points, held: held, scrubbing: scrubbing, gold: ProgressInk.gold,
                         callout: callout) { i, active in
                    if let i, i != held {
                        held = i
                        Feel.selection()
                    }
                    scrubbing = active
                }
                .frame(height: 188)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(metricTitle(metric)) history, \(span.spoken.lowercased())")
                .accessibilityValue(heldIndex.map { callout(points[$0]).joined(separator: ", ") } ?? "")
                .accessibilityAdjustableAction { d in step(d == .increment ? 1 : -1) }
                .accessibilityIdentifier("strengthScrub")
                if let i = heldIndex { maths(i).font(.subheadline) }
            }
        }.progressCard()
    }

    private var sessionRows: some View {
        let all = Array(series.sessions.reversed())
        let shown = showAll ? all : Array(all.prefix(4))
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: HomeDemo.now)
        let indexed = Dictionary(grouping: logs, by: \.date)
        return VStack(alignment: .leading, spacing: 0) {
            ProgressHeading(text: showAll ? "All sessions" : "Last \(shown.count) sessions", detail: "Top set").padding(.top, 8)
            ForEach(shown) { visit in
                if visit.id != shown.first?.id { TileRule() }
                if let log = indexed[visit.date]?.first {
                    NavigationLink {
                        WorkoutDetailView(workout: CalendarWorkout(log: log, sets: PlateWall.currentSets(now: HomeDemo.now).filter { $0.date == log.date }))
                    } label: {
                        SessionRow(series: series, session: visit)
                    }
                } else {
                    SessionRow(series: series, session: visit)
                }
            }
            if all.count > 4 {
                TileRule()
                Button(showAll ? "Show fewer" : "Show all \(all.count)") { showAll.toggle() }
                    .font(.subheadline.bold()).frame(minHeight: 44).accessibilityIdentifier("liftShowAll")
            }
        }.progressCard(vertical: 8).accessibilityElement(children: .contain).accessibilityIdentifier("liftSessions")
    }

    private func level(_ estimate: Int) -> some View {
        let store = BodyStore.shared
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                ProgressHeading(text: "Strength level")
                Button("Hide") { hideLevels = true }.font(.caption.bold()).frame(minWidth: 52, minHeight: 44)
            }
            if let kg = store.trend ?? store.latest?.value, kg.isFinite, kg > 0 {
                let weight = kg / BodyUnits.kgPerLb
                let ratio = Double(estimate) / weight
                Text("\(String(format: "%.2f", ratio)) × body weight").font(TileType.number(19))
                // The existing threshold table applies to men only.
                if BodyNumbers.shared.stats.male == true,
                   let main = MainLift.allCases.first(where: { $0.exercise == lift.name }),
                   let level = SmartSets.level(lift: main.rawValue, estimated: estimate, bodyweight: weight) {
                    ProgressView(value: Double(level.index) + level.progress, total: Double(SmartSets.levels.count))
                        .tint(.white)
                    Text(level.name).font(.headline)
                }
                Text("A rough guide using your estimated max and recorded body weight.").progressCaption()
            } else {
                NavigationLink { BodyPage() } label: {
                    HealthRow(icon: "scalemass", title: "Add weight", sub: "See your estimated max relative to your body weight.")
                }
            }
        }.progressCard()
    }

    private func bests(_ records: [RepRecord]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgressHeading(text: "Best by rep count").padding(.top, 8)
            ForEach(records.sorted { $0.reps < $1.reps }) { record in
                if record.id != records.min(by: { $0.reps < $1.reps })?.id { TileRule() }
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(countLabel(record.reps, "rep")).font(.headline)
                        if let date = record.date { Text(ProgressInk.day(date)).progressCaption() }
                    }
                    Spacer()
                    Text(lift.weightText(record.weight)).font(TileType.number(16)).foregroundStyle(ProgressInk.gold)
                }.frame(minHeight: 58)
            }
        }.progressCard(vertical: 8)
    }


    /// A lift with nothing logged: one tile that says so.
    private var empty: some View {
        VStack(alignment: .leading, spacing: 8) {
            TrainCaps(text: "No sets logged yet")
            Text("Log \(lift.name) in a workout and its history starts here.")
                .font(ProgressLook.line)
                .foregroundStyle(ProgressLook.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .aheadTile(radius: 22)
    }

    /// "Est. max", "Top set", "Volume", "Reps at 185".
    private func metricTitle(_ m: LiftSeries.Metric) -> String {
        switch m {
        case .estimate: return "Est. max"
        case .repsAt: return series.keyWeights().first.map { "Reps at \(Units.number($0))" } ?? "Reps at"
        default: return m.title
        }
    }

    /// The switch reads Est. max, Top set, Volume, Reps at, as drawn: the
    /// estimate first wherever a lift has one.
    private static func ordered(_ metrics: [LiftSeries.Metric]) -> [LiftSeries.Metric] {
        metrics.filter { $0 == .estimate } + metrics.filter { $0 != .estimate }
    }

    private func reload() {
        let pts = series.plot(metric, in: span, at: metric == .repsAt ? series.keyWeights().first : nil, now: HomeDemo.now).points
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
                "\(LiftSeries.valueText(p.value)) \(series.unit(metric))"]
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

/// One session: the date stacked, the top set wide with the rest beside
/// it, the sets and volume (or the drop set) under it, and the top set
/// against last time.
private struct SessionRow: View {
    let series: LiftSeries
    let session: LiftSeries.Session

    var body: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 4) {
                TrainCaps(text: session.date.formatted(.dateTime.weekday(.abbreviated)))
                Text(session.date.formatted(.dateTime.day()))
                    .font(ProgressLook.rowDay)
                    .tracking(-0.04 * 18)
                    .foregroundStyle(Color.white)
            }
            .frame(width: 34, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                setsLine
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(detail)
                    .font(ProgressLook.rowSub)
                    .foregroundStyle(ProgressLook.quiet)
                    .lineLimit(1)
                // Notes written on its sets, each with its set number.
                ForEach(notes, id: \.self) { note in
                    NoteLine(text: note, lines: 2)
                }
            }
            Spacer(minLength: Space.g2)
            change
        }
        .frame(minHeight: 48)
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Holds this session on the chart.")
    }

    /// "205 × 5 · 190 × 3 · 175 × 5", the top set wide.
    private var setsLine: Text {
        let top = Text(series.compactSet(session.top)).font(ProgressLook.rowTop).foregroundStyle(Color.white)
        let topIndex = series.topIndex(in: session)
        let rest = session.sets.indices.filter { $0 != topIndex }.map { i -> String in
            let s = session.sets[i]
            return s.weight == session.top.weight ? "\(s.reps)" : series.chipText(s).replacingOccurrences(of: "×", with: " × ")
        }
        if rest.isEmpty { return top }
        return Text("\(top)\(Text(" · " + rest.joined(separator: " · ")).font(ProgressLook.rowRest).foregroundStyle(ProgressLook.second))")
    }

    /// "Set 2: felt fast", one per set with a note.
    private var notes: [String] {
        session.sets.compactMap { s in s.note.map { "Set \(s.position + 1): \($0)" } }
    }

    /// "4 sets · 5,920 lb", or "↳ D1 135 × 10 · 7,110 lb".
    private var detail: String {
        let volume = session.volume > 0 ? " · \(Units.total(session.volume)) \(Units.current.symbol)" : ""
        if let drop = series.drops[session.date]?.first {
            return "↳ D1 \(LiftHistory.shownSet(drop.set).replacingOccurrences(of: "×", with: " × "))\(volume)"
        }
        return "\(session.setCount) \(session.setCount == 1 ? "set" : "sets")\(volume)"
    }

    @ViewBuilder private var change: some View {
        if session.record {
            HStack(spacing: 6) {
                PlateMark(size: 14)
                Text("Record").font(ProgressLook.rowRight).foregroundStyle(BruutColor.gold)
            }
        } else {
            switch series.change(of: session) {
            case .up(let s):
                Text("▲ \(s)").font(ProgressLook.rowRight).foregroundStyle(BruutColor.green)
            case .down(let s):
                Text(s).font(ProgressLook.rowRight).foregroundStyle(Color.white)
            case .same:
                Text("Same").font(ProgressLook.rowRight).foregroundStyle(ProgressLook.quiet)
            case .first:
                Text("First").font(ProgressLook.rowRight).foregroundStyle(ProgressLook.quiet)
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
