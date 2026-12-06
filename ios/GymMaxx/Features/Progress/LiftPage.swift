import SwiftUI

/// One lift's strength history as a page (design/bruut-ahead/DESIGN.md,
/// "A lift"): on black, the estimated max huge (or the best top set for a
/// lift that doesn't move a load), its change over 90 days with the span
/// switch, what the chart shows, the chart (a dot per session, gold where
/// it set a new best, nothing drawn between them), one sentence of maths
/// for the session held, the records in three columns and the sessions.
/// Drag along the chart: one tick per session, the session's dot ringed,
/// a callout, the other dots dimmed. Letting go keeps that session.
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

    init(name: String) {
        self.name = name
        let base = LiftKit.lift(named: name) ?? PlateWall.fallback(name)
        let lift = LiftHistory.apply(base)
        var series = LiftSeries.forSheet(lift)
        if Motion.uiTesting {
            // The screenshot walk's log (`DemoLog`): the same sets the
            // Progress tab's maxes, the calendar and the wall read, so the
            // page and its cell agree, with the bench's drop sets.
            let key = lift.name.lowercased()
            series = LiftSeries.build(PlateWall.currentSets().filter { $0.lift.lowercased() == key }, lift: lift)
            let drops = PlateWall.currentDrops().filter { $0.lift.lowercased() == key }
            series.drops = Dictionary(grouping: drops, by: { $0.date })
                .mapValues { LiftHistory.dropLines($0) }
                .filter { !$0.value.isEmpty }
        }
        let board = LiftRecordBoard.build(series)
        let metric = series.heroMetric
        let span: LiftSeries.Span = series.sessions.count > 3 ? .threeMonths : series.defaultSpan()
        _lift = State(initialValue: lift)
        _series = State(initialValue: series)
        _plates = State(initialValue: board.plates.count)
        _metric = State(initialValue: metric)
        _span = State(initialValue: span)
        let pts = series.plot(metric, in: span).points
        _points = State(initialValue: pts)
        _held = State(initialValue: Self.scrubDemo(pts))
    }

    /// The screenshot walk holds a record session a little back from the end.
    private static func scrubDemo(_ points: [LiftSeries.Point]) -> Int? {
        guard Motion.uiTesting, points.count > 2 else { return nil }
        if let r = points.last(where: { $0.best && $0.id < points.count - 1 }) { return r.id }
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
                    BackHeader(title: lift.name) {
                        NavigationLink(value: Route.howTo(lift.name)) {
                            LiftThumb(name: lift.name, glyph: lift.glyph, size: 40)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("How to do \(lift.name)")
                        .accessibilityIdentifier("liftHowTo")
                    }
                    .padding(.bottom, Space.g4)
                    if series.isEmpty {
                        EmptyState(systemImage: "chart.dots.scatter", title: "No sets logged yet",
                                   message: "Log \(lift.name) in a workout and its history starts here.")
                            .padding(.top, Space.g6)
                    } else {
                        hero
                            .id("liftTop")
                            .padding(.bottom, Space.g2)
                        changeRow
                            .padding(.bottom, Space.g3)
                        if series.metrics.count > 1 {
                            SegmentedTrack(options: Self.ordered(series.metrics), selected: metric, title: Self.title,
                                           identifier: { "metric-\($0.rawValue)" }, label: "Chart shows") { m in
                                metric = m
                                reload()
                            }
                            .padding(.bottom, Space.g4)
                        }
                        LiftDots(points: points, held: heldIndex, scrubbing: scrubbing, gold: Sprint.gold,
                                 callout: callout) { i, active in
                            if let i, i != held {
                                held = i
                                Feel.selection()
                            }
                            scrubbing = active
                        }
                        .frame(height: 150)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(Self.title(metric)) history, \(span.spoken.lowercased())")
                        .accessibilityValue(heldIndex.map { callout(points[$0]).joined(separator: ", ") } ?? "")
                        .accessibilityAdjustableAction { d in step(d == .increment ? 1 : -1) }
                        .accessibilityIdentifier("strengthScrub")
                        .padding(.bottom, Space.g3)
                        if let i = heldIndex {
                            MathLine(text: maths(points[i]), size: .body.weight(.semibold))
                                .padding(.bottom, Space.g5)
                        }
                        TileRule().padding(.bottom, Space.g4)
                        recordsRow
                            .padding(.bottom, Space.g6)
                        sessions(scroller)
                    }
                }
                .sprintScreen()
                .padding(.top, Space.g1)
                .padding(.bottom, Space.g8 * 2)
            }
            .scrollIndicators(.hidden)
        }
        .aheadPage()
        .accessibilityIdentifier("liftPage")
    }

    private static func title(_ m: LiftSeries.Metric) -> String { m == .estimate ? "Est. max" : m.title }

    /// The switch reads Est. max, Top set, Volume, Reps at, as drawn: the
    /// estimate first wherever a lift has one.
    private static func ordered(_ metrics: [LiftSeries.Metric]) -> [LiftSeries.Metric] {
        metrics.filter { $0 == .estimate } + metrics.filter { $0 != .estimate }
    }

    private func reload() {
        let pts = series.plot(metric, in: span, at: metric == .repsAt ? series.keyWeights().first : nil).points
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

    private var hero: some View {
        let m = series.heroMetric
        let best = series.best(m)
        let value = best.map { LiftSeries.valueText($0.value) } ?? "–"
        let unit = series.unit(m).uppercased()
        // "EST. MAX" sits on the number's baseline, "LB" over it.
        return HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text(value)
                .font(.wide(.number))
                .tracking(-0.05 * Wide.number.rawValue)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            VStack(alignment: .leading, spacing: 1) {
                Text(unit)
                Text(m == .estimate ? "EST. MAX" : "TOP SET")
            }
            .font(.caption2.weight(.bold))
            .tracking(0.6)
            .foregroundStyle(Sprint.muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(series.unit(m)), \(m == .estimate ? "estimated max" : "best top set")")
        .accessibilityIdentifier("liftHero")
    }

    /// "▲ 18 lb in 90 days." green when up, "Held" grey; the span switch right.
    private var changeRow: some View {
        let m = series.heroMetric
        let d = series.improvement(m, days: 90).map { Int($0.rounded()) }
        let unit = series.unit(m)
        return HStack(spacing: Space.g2) {
            Group {
                if let d, d > 0 {
                    Text("\(Text("▲ \(d) \(unit)").foregroundStyle(Sprint.green)) in 90 days.")
                } else if d != nil {
                    Text("\(Text("Held").foregroundStyle(Sprint.muted)) over 90 days.")
                } else {
                    Text("\(series.sessions.count) \(series.sessions.count == 1 ? "session" : "sessions") so far.")
                }
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            MiniTrack(options: LiftSeries.Span.allCases, selected: span, title: { $0.short },
                      identifier: { "span-\($0.rawValue)" }, label: "Span") { s in
                span = s
                reload()
            }
        }
    }

    // MARK: The held session

    /// The callout's two lines: "Fri, Nov 6 · 185 × 9" and "241 lb".
    private func callout(_ p: LiftSeries.Point) -> [String] {
        let top = series.compactSet(p.session.top)
        return ["\(p.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(top)",
                "\(LiftSeries.valueText(p.value)) \(series.unit(metric))"]
    }

    /// "**Your best.** 7 lb over the session before." (gold), or the change
    /// on the session before.
    private func maths(_ p: LiftSeries.Point) -> Text {
        let unit = series.unit(metric)
        let change = p.change.map { Int($0.rounded()) }
        if p.best {
            let lead = Text("Your best.").foregroundStyle(Sprint.gold).bold()
            if let c = change, c != 0 {
                return Text("\(lead) \(abs(c)) \(unit) over the session before.")
            }
            return Text("\(lead) The highest yet.")
        }
        guard let c = change else { return Text("Your first session with this lift.") }
        if c == 0 { return Text("Same as the session before.") }
        let up = series.higherIsBetter(metric) ? c > 0 : c < 0
        if up {
            return Text("\(Text("▲ \(abs(c)) \(unit)").foregroundStyle(Sprint.green)) on the session before.")
        }
        return Text("\(abs(c)) \(unit) under the session before.")
    }

    // MARK: Records

    /// Heaviest set (gold), most reps at the working weight, and the gold
    /// plates with a way to the wall.
    private var recordsRow: some View {
        let top = series.sessions.map(\.top).reduce(nil as LiftSeries.SetLine?) { best, l in
            guard let b = best else { return l }
            return LiftSeries.isBetter(l, than: b, rule: series.rule) ? l : b
        }
        let working = series.keyWeights().first
        let mostReps = working.map { w in series.allSets.filter { $0.weight == w }.map(\.reps).max() ?? 0 } ?? 0
        return HStack(alignment: .top, spacing: Space.g2) {
            column(value: top.map { series.compactSet($0) } ?? "–", label: "Heaviest set", gold: top != nil)
            column(value: mostReps > 0 ? "\(mostReps) reps" : "–", label: working.map { "Most at \($0)" } ?? "Most reps")
            NavigationLink(value: Route.records) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        PlateMark(size: 20)
                        Text("\(plates)").wide(.stat).foregroundStyle(plates > 0 ? Sprint.gold : Color.white)
                    }
                    Text("On the wall ›").font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(plates) records on the wall")
            .accessibilityIdentifier("liftOnTheWall")
        }
    }

    private func column(value: String, label: String, gold: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .wide(.stat)
                .foregroundStyle(gold ? Sprint.gold : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Sessions

    @ViewBuilder
    private func sessions(_ scroller: ScrollViewProxy) -> some View {
        let all = Array(series.sessions.reversed())
        let shown = showAll ? all : Array(all.prefix(5))
        VStack(alignment: .leading, spacing: 0) {
            ProgressCaps(text: "Sessions", trailing: sessionsTag(all))
                .padding(.bottom, Space.g2)
            ForEach(shown) { s in
                Button {
                    if let i = points.firstIndex(where: { $0.session.date == s.date }) {
                        held = i
                        Feel.selection()
                        withAnimation(reduceMotion ? nil : Motion.glide) { scroller.scrollTo("liftTop", anchor: .top) }
                    }
                } label: {
                    SessionRow(series: series, session: s)
                }
                .buttonStyle(.plain)
            }
            if all.count > 5 {
                Button(showAll ? "Show fewer" : "Show all \(all.count)") {
                    withAnimation(reduceMotion ? nil : Motion.fade) { showAll.toggle() }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.white)
                .frame(minHeight: Space.minHit)
                .accessibilityIdentifier("liftShowAll")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("liftSessions")
    }

    /// "13 in 3 months".
    private func sessionsTag(_ all: [LiftSeries.Session]) -> String {
        guard let first = all.last?.date else { return "" }
        let months = max(1, TrainingLog.calendar.dateComponents([.month], from: first, to: .now).month ?? 1)
        return "\(all.count) in \(months) \(months == 1 ? "month" : "months")"
    }
}

/// One session: the date stacked, the sets with the top set wide, the sets
/// and volume (or the drop set) under it, and the top set against last time.
private struct SessionRow: View {
    let series: LiftSeries
    let session: LiftSeries.Session

    var body: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(session.date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Sprint.muted)
                Text(session.date.formatted(.dateTime.day()))
                    .wide(.stat)
                    .foregroundStyle(Color.white)
            }
            .frame(width: 34, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                setsLine
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(detail)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: Space.g2)
            change
        }
        .frame(minHeight: 50)
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Holds this session on the chart.")
    }

    /// "185 × 8 · 8 · 8 · 8", the top set wide.
    private var setsLine: Text {
        let top = Text(series.compactSet(session.top)).font(.wide(.row)).foregroundStyle(Color.white)
        let topIndex = series.topIndex(in: session)
        let rest = session.sets.indices.filter { $0 != topIndex }.map { i -> String in
            let s = session.sets[i]
            return s.weight == session.top.weight ? "\(s.reps)" : series.chipText(s)
        }
        if rest.isEmpty { return top }
        return Text("\(top) \(Text("· " + rest.joined(separator: " · ")).font(.subheadline.weight(.semibold)).foregroundStyle(Color.white.opacity(0.86)))")
    }

    /// "4 sets · 5,920 lb", or "↳ D1 135 × 10 · 7,110 lb".
    private var detail: String {
        let volume = session.volume > 0 ? " · \(session.volume.formatted()) lb" : ""
        if let drop = series.drops[session.date]?.first {
            return "↳ D1 \(drop.set.replacingOccurrences(of: "×", with: " × "))\(volume)"
        }
        return "\(session.setCount) \(session.setCount == 1 ? "set" : "sets")\(volume)"
    }

    @ViewBuilder private var change: some View {
        if session.record {
            HStack(spacing: 4) {
                PlateMark(size: 16)
                Text("Record").font(.caption.weight(.bold)).foregroundStyle(Sprint.gold)
            }
        } else {
            switch series.change(of: session) {
            case .up(let s):
                Text("▲ \(s)").font(.caption.weight(.bold)).foregroundStyle(Sprint.green)
            case .down(let s):
                Text(s).font(.caption.weight(.bold)).foregroundStyle(Color.white)
            case .same:
                Text("Same").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            case .first:
                Text("First").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
        }
    }
}

// MARK: - The chart

/// A dot per session, white, gold where it set a new best, nothing drawn
/// between them; dashed guides at two round values labelled right; months
/// under it. The held session gets a ring, a line up to its callout, and
/// the other dots dim while scrubbing.
private struct LiftDots: View {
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
                    .stroke(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    Text(Self.axis(v))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Sprint.faint)
                        .position(x: plot.maxX + right / 2 + 4, y: y)
                }
                // Months.
                ForEach(monthTicks(xs: xs), id: \.x) { t in
                    Text(t.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Sprint.faint)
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
                                .strokeBorder(p.best ? gold : Color.white, lineWidth: 2)
                                .frame(width: 20, height: 20)
                                .background(Sprint.bg, in: .circle)
                        }
                        Circle()
                            .fill(p.best ? gold : Color.white)
                            .frame(width: 10, height: 10)
                    }
                    .opacity(scrubbing && !isHeld ? 0.3 : 1)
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
        return "\(Int(v.rounded()))"
    }
}
