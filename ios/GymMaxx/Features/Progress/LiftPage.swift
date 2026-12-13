import SwiftUI

/// One lift as a page (design/bruut-ahead/DESIGN.md, "A lift"; option A,
/// one lift as hero): on the day's wash, back top left, the estimated max
/// as the tab's hero (or the best top set for a lift that doesn't move a
/// load) with its 90-day line and How to at the right; what the chart
/// shows as a switch on the wash; the chart (a dot per session, gold where
/// the session set a record); one sentence for the session held with the
/// span switch; the heaviest set, the most reps at the working weight and
/// the plates as a stats row; the sessions on a tile. Drag along the
/// chart: one tick per session, the session's dot ringed, a callout.
/// Every number is from the sets logged on this phone (`LiftSeries`).
struct LiftPage: View {
    let name: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lift: Lift
    @State private var series: LiftSeries
    @State private var plates: Int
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
        let board = LiftRecordBoard.build(series)
        let metric = series.heroMetric
        let span: LiftSeries.Span = series.sessions.count > 3 ? .threeMonths : series.defaultSpan(now: now)
        _lift = State(initialValue: lift)
        _series = State(initialValue: series)
        _plates = State(initialValue: board.plates.count)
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

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ProgressPageHeader(title: lift.name)
                    if series.isEmpty {
                        empty
                            .padding(.top, Space.g4)
                    } else {
                        hero
                            .id("liftTop")
                            .padding(.top, 6)
                        if series.metrics.count > 1 {
                            WashSwitch(options: Self.ordered(series.metrics), selected: metric, title: metricTitle,
                                       identifier: { "metric-\($0.rawValue)" }, label: "Chart shows") { m in
                                metric = m
                                reload()
                            }
                            .padding(.top, 22)
                        }
                        LiftDots(points: points, held: heldIndex, scrubbing: scrubbing, gold: Sprint.gold,
                                 callout: callout) { i, active in
                            if let i, i != held {
                                held = i
                                Feel.selection()
                            }
                            scrubbing = active
                        }
                        .frame(height: 168)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(metricTitle(metric)) history, \(span.spoken.lowercased())")
                        .accessibilityValue(heldIndex.map { callout(points[$0]).joined(separator: ", ") } ?? "")
                        .accessibilityAdjustableAction { d in step(d == .increment ? 1 : -1) }
                        .accessibilityIdentifier("strengthScrub")
                        .padding(.top, 14)
                        mathsRow
                            .padding(.top, 14)
                        ProgressStats(stats: recordStats)
                            .padding(.top, 20)
                        PlanHistoryButton(lift: lift)
                            .padding(.top, 16)
                        sessions(scroller)
                            .padding(.top, 16)
                    }
                }
                .sprintScreen()
                .padding(.top, Space.g1)
                .padding(.bottom, Space.g8 * 3)
            }
            .scrollIndicators(.hidden)
        }
        .progressPage()
        .accessibilityIdentifier("liftPage")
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
        .aheadTile()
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

    // MARK: Hero

    /// "241 lb ▲ 13 in 90 days", the 90-day line and How to at the right.
    private var hero: some View {
        let m = series.heroMetric
        let best = series.best(m)
        let value = best.map { LiftSeries.valueText($0.value) } ?? "–"
        let raw = series.improvement(m, days: 90, now: HomeDemo.now)
        let d = raw.map { Int($0.rounded()) }
        let state: String
        if Units.current == .kg, let raw, raw >= 0.25, let up = LiftSeries.delta(raw) {
            state = "▲ \(up.dropFirst()) in 90 days"
        } else if Units.current == .lb, let d, d > 0 {
            state = "▲ \(d) in 90 days"
        } else if d != nil {
            state = "Held over 90 days"
        } else {
            state = "\(series.sessions.count) \(series.sessions.count == 1 ? "session" : "sessions") so far"
        }
        // The estimate as it stood after each session: a running best.
        let line = series.plot(m, in: .threeMonths, now: HomeDemo.now).points.map(\.value)
            .reduce(into: [Double]()) { out, v in out.append(max(v, out.last ?? v)) }
        return HStack(alignment: .top, spacing: Space.g2) {
            ProgressHero(number: value, noun: series.unit(m), state: state)
                .layoutPriority(1)
                .accessibilityIdentifier("liftHero")
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 14) {
                if line.count > 1 {
                    MaxSpark(values: line)
                        .frame(width: 66, height: 34)
                }
                NavigationLink(value: Route.howTo(lift.name)) {
                    WashPill(title: "How to", glyph: lift.glyph)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("How to do \(lift.name)")
                .accessibilityIdentifier("liftHowTo")
            }
            .fixedSize()
            .padding(.top, 2)
        }
    }

    // MARK: The held session

    /// The callout's two lines: "Mon, Nov 9 · 185 × 9" and "241 lb".
    private func callout(_ p: LiftSeries.Point) -> [String] {
        let top = series.compactSet(p.session.top)
        return ["\(p.session.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(top)",
                "\(LiftSeries.valueText(p.value)) \(series.unit(metric))"]
    }

    /// The held session's sentence and the span switch beside it.
    private var mathsRow: some View {
        HStack(alignment: .center, spacing: Space.g2) {
            if let i = heldIndex {
                maths(i)
                    .font(ProgressLook.sentence)
                    .foregroundStyle(Color.white.opacity(0.8))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            WashSwitch(options: LiftSeries.Span.allCases, selected: span, title: { $0.short }, height: 30, small: true,
                       identifier: { "span-\($0.rawValue)" }, label: "Span") { s in
                span = s
                reload()
            }
            .frame(width: 140)
        }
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
            let lead = Text("Your best.").foregroundStyle(Sprint.gold).bold()
            if let c = change, c != 0 {
                return Text("\(lead) \(c2(c)) \(unit) over \(before).")
            }
            return Text("\(lead) The highest yet.")
        }
        guard let c = change else { return Text("Your first session with this lift.") }
        if c == 0 { return Text("Same as \(before).") }
        let up = series.higherIsBetter(metric) ? c > 0 : c < 0
        if up {
            return Text("\(Text("▲ \(c2(c)) \(unit)").foregroundStyle(Sprint.green)) on \(before).")
        }
        return Text("\(c2(c)) \(unit) under \(before).")
    }

    // MARK: Records

    /// "190 × 5 heaviest" (gold), "9 reps at 185", "3 plates" (gold).
    private var recordStats: [ProgressStat] {
        let top = series.sessions.map(\.top).reduce(nil as LiftSeries.SetLine?) { best, l in
            guard let b = best else { return l }
            return LiftSeries.isBetter(l, than: b, rule: series.rule) ? l : b
        }
        var out: [ProgressStat] = []
        if let top { out.append(ProgressStat(value: series.compactSet(top), word: "heaviest", gold: true)) }
        if let w = series.keyWeights().first, lift.equipment != .bodyweight {
            let most = series.allSets.filter { $0.weight == w }.map(\.reps).max() ?? 0
            if most > 0 { out.append(ProgressStat(value: "\(most)", word: "reps at \(Units.number(w))")) }
        }
        if plates > 0 { out.append(ProgressStat(value: "\(plates)", word: plates == 1 ? "plate" : "plates", gold: true)) }
        return out
    }

    // MARK: Sessions

    @ViewBuilder
    private func sessions(_ scroller: ScrollViewProxy) -> some View {
        let all = Array(series.sessions.reversed())
        let shown = showAll ? all : Array(all.prefix(5))
        VStack(alignment: .leading, spacing: 0) {
            ProgressTileHead(caps: "Sessions", trailing: sessionsTag(all))
                .padding(.bottom, 4)
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, s in
                Button {
                    if let k = points.firstIndex(where: { $0.session.date == s.date }) {
                        held = k
                        Feel.selection()
                        withAnimation(reduceMotion ? nil : Motion.glide) { scroller.scrollTo("liftTop", anchor: .top) }
                    }
                } label: {
                    SessionRow(series: series, session: s)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { if i > 0 { TrainRule() } }
            }
            if all.count > 5 {
                Button(showAll ? "Show fewer" : "Show all \(all.count)") {
                    withAnimation(reduceMotion ? nil : Motion.fade) { showAll.toggle() }
                }
                .font(ProgressLook.tileAction)
                .foregroundStyle(Color.white)
                .frame(minHeight: Space.minHit)
                .overlay(alignment: .top) { TrainRule() }
                .accessibilityIdentifier("liftShowAll")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .aheadTile()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("liftSessions")
    }

    /// "13 in 3 months".
    private func sessionsTag(_ all: [LiftSeries.Session]) -> String {
        guard let first = all.last?.date else { return "" }
        let months = max(1, TrainingLog.calendar.dateComponents([.month], from: first, to: HomeDemo.now).month ?? 1)
        return "\(all.count) in \(months) \(months == 1 ? "month" : "months")"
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
                Text("Record").font(ProgressLook.rowRight).foregroundStyle(Sprint.gold)
            }
        } else {
            switch series.change(of: session) {
            case .up(let s):
                Text("▲ \(s)").font(ProgressLook.rowRight).foregroundStyle(Sprint.green)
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

/// A dot per session, white, gold where the session set a record, nothing drawn
/// between them; dashed guides at two round values labelled right; months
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
