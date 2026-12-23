import Charts
import SwiftUI

/// The lift sheet's History section: where you stand, the strength time
/// machine, then every session as a board.
///
/// - The hero is one honest number: the best estimated 1RM ever (lifts that
///   move a load) or the best top set, with how much it rose in the last 30
///   and 90 days, green only when it did.
/// - The time machine: pick what the chart shows (Top set, Est. 1RM,
///   Volume, Reps at one weight) and how far back (1M, 3M, 1Y, All). Each
///   point is a workout you logged, gold where the line hit a new best; nothing is
///   drawn between them. A year or all time with more than 60 sessions
///   thins to the best session of each week or month, still real sessions.
/// - Dragging snaps to the nearest session. The readout rewrites in place
///   with its date, top set, value and change, a marker follows, and one
///   selection tick plays per session reached, never per frame. Letting go
///   keeps the session; Latest goes back to the newest.
/// - The load beside the readout follows the finger without animating and
///   settles once when the drag ends.
/// - Sessions: newest first, five then Show all. Every set as weight × reps,
///   the top set bold, the record set gold (the one the Plate Wall hangs),
///   session volume, and the top set against last time. Tapping one holds
///   it on the chart and scrolls back up to it.
/// - VoiceOver: the chart is one adjustable element (swipe up or down to
///   move between sessions); each session board is one element.
struct StrengthHistoryView: View {
    let series: LiftSeries
    /// Asks the sheet to scroll the chart back into view.
    var showChart: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var metric: LiftSeries.Metric = .topSet
    @State private var span: LiftSeries.Span
    /// The weight the "Reps at" chart follows.
    @State private var weight: Int?
    @State private var points: [LiftSeries.Point]
    @State private var thinned: LiftSeries.Thinning?
    /// Sessions in the span with no value for the metric (no set of 1 to
    /// 10 reps for the estimate, no set at the weight for Reps at).
    @State private var unplotted: Int
    /// The held session as an index into `points`. Nil shows the newest.
    @State private var selected: Int?
    @State private var picked: Date? = nil
    @State private var scrubbing = false
    /// The session shown when the drag began, to settle only on a change.
    @State private var scrubStart: Int? = nil
    /// Bumped to play the load's settle once.
    @State private var settles = 0
    @State private var showAll = false

    private let metrics: [LiftSeries.Metric]
    private let keyWeights: [Int]
    private let recordCount: Int

    private static let listLimit = 5
    private static let chartHeight: CGFloat = 200

    init(series: LiftSeries, recordCount: Int = 0, showChart: @escaping () -> Void = {}) {
        self.series = series
        self.showChart = showChart
        self.recordCount = recordCount
        metrics = series.metrics
        let weights = series.keyWeights()
        keyWeights = weights
        let span = series.defaultSpan()
        let plot = series.plot(.topSet, in: span)
        _span = State(initialValue: span)
        _weight = State(initialValue: weights.first)
        _points = State(initialValue: plot.points)
        _thinned = State(initialValue: plot.thinned)
        _unplotted = State(initialValue: max(0, series.inSpan(span).count - plot.points.count))
        _selected = State(initialValue: Self.scrubDemo(plot.points))
    }

    /// Screenshots pass -chartScrub to show a held scrub: the newest record
    /// before the last session, or a session a little back from the end.
    private static func scrubDemo(_ points: [LiftSeries.Point]) -> Int? {
        guard Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-chartScrub"), points.count > 1 else { return nil }
        if let r = points.last(where: { $0.best && $0.id < points.count - 1 }) { return r.id }
        return max(0, points.count - 3)
    }

    // MARK: Selection

    private var shownIndex: Int? {
        guard !points.isEmpty else { return nil }
        if let selected, points.indices.contains(selected) { return selected }
        return points.count - 1
    }

    private var shown: LiftSeries.Point? { shownIndex.map { points[$0] } }

    private var atLatest: Bool { shownIndex == nil || shownIndex == points.count - 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            hero
            machine
            sessions
        }
        .onChange(of: metric) { reload() }
        .onChange(of: span) { reload() }
        .onChange(of: weight) { reload() }
    }

    // MARK: Hero

    private var heroMetric: LiftSeries.Metric { series.heroMetric }

    private var heroTag: String {
        if heroMetric == .estimate { return "Best est. 1RM" }
        switch series.lift.equipment {
        case .bodyweight: return "Most reps"
        case .assisted: return "Least assist"
        case .weighted: return "Most added"
        default: return "Heaviest set"
        }
    }

    private var hero: some View {
        let best = series.best(heroMetric)
        return Board(heroTag) {
            Text("All time").boardTag(14).foregroundStyle(BruutColor.grey1)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: Space.g3) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(best.map { heroNumber($0.value) } ?? "–")
                                .font(.numeral(64))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text(series.unit(heroMetric))
                                .boardTag(18)
                                .foregroundStyle(BruutColor.grey1)
                        }
                        if let best {
                            Text(heroSource(best.session))
                                .tSub()
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: Space.g2)
                    VStack(alignment: .trailing, spacing: Space.g2) {
                        gain(days: 30, label: "30 days")
                        gain(days: 90, label: "90 days")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, Space.g3)
                .padding(.bottom, Space.g3)
                BoardRule()
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.g4) { heroStats }
                    VStack(alignment: .leading, spacing: Space.g2) { heroStats }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(heroSpoken(best))
        .accessibilityIdentifier("liftHero")
    }

    @ViewBuilder private var heroStats: some View {
        IconStat(mark: .symbol("calendar"), value: "\(series.sessions.count)",
                  label: series.sessions.count == 1 ? "session" : "sessions", size: 20)
        if let last = series.sessions.last {
            IconStat(mark: .symbol("clock"), value: LiftSeries.shortDay(last.date), label: "last", size: 20)
        }
        if series.lift.keepsRecords {
            IconStat(mark: .plate, value: "\(recordCount)", label: recordCount == 1 ? "record" : "records",
                      gold: recordCount > 0, size: 20)
        }
    }

    private func heroNumber(_ v: Double) -> String {
        series.lift.equipment == .weighted && heroMetric == .topSet ? "+\(LiftSeries.valueText(v))" : LiftSeries.valueText(v)
    }

    /// "From 245 × 1 on Nov 18 · estimate", "12 reps on Nov 18".
    private func heroSource(_ s: LiftSeries.Session) -> String {
        if heroMetric == .estimate, let from = s.estimateFrom {
            return "From \(series.compactSet(from)) on \(LiftSeries.shortDay(s.date)) · estimate"
        }
        return "\(series.setText(s.top)) on \(LiftSeries.shortDay(s.date))"
    }

    /// The rise over the last `days`: green and up when it rose, a quiet
    /// "held" when it didn't, nothing when there's nothing that old.
    @ViewBuilder
    private func gain(days: Int, label: String) -> some View {
        if let d = series.improvement(heroMetric, days: days) {
            let n = Int(d.rounded())
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if n > 0 {
                    Image(systemName: "arrowtriangle.up.fill")
                        .font(.system(size: 11, weight: .black))
                        .foregroundStyle(Sprint.positive)
                }
                Text(n > 0 ? "+\(n.formatted())" : "Held")
                    .font(.numeral(22))
                    .foregroundStyle(n > 0 ? Sprint.positive : BruutColor.grey1)
                Text(label)
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.6)
                    .textCase(.uppercase)
                    .foregroundStyle(BruutColor.grey1)
            }
            .fixedSize()
        }
    }

    private func heroSpoken(_ best: (session: LiftSeries.Session, value: Double)?) -> String {
        guard let best else { return heroTag }
        let unit = series.unit(heroMetric).replacingOccurrences(of: "lb", with: "pounds").replacingOccurrences(of: "kg", with: "kilograms")
        var parts = ["\(heroTag), all time: \(heroNumber(best.value)) \(unit)", heroSource(best.session)]
        for (days, word) in [(30, "30 days"), (90, "90 days")] {
            if let d = series.improvement(heroMetric, days: days) {
                let n = Int(d.rounded())
                parts.append(n > 0 ? "up \(n) in \(word)" : "held over \(word)")
            }
        }
        parts.append("\(series.sessions.count) sessions")
        if series.lift.keepsRecords { parts.append("\(recordCount) records") }
        return parts.joined(separator: ". ")
    }

    // MARK: Time machine

    private var machine: some View {
        Board("Time machine") {
            Text(thinned?.note ?? (points.count > 1 ? "Drag to go back" : ""))
                .boardTag(14)
                .foregroundStyle(BruutColor.grey1)
        } content: {
            VStack(alignment: .leading, spacing: Space.g3) {
                metricChips
                if metric == .repsAt, !keyWeights.isEmpty { weightChips }
                if let p = shown {
                    readout(p)
                    chart
                        .frame(height: Self.chartHeight)
                } else {
                    emptySpan
                }
                spanRow
                if unplotted > 0, metric == .estimate || metric == .repsAt {
                    Text(unplottedNote).tSub().fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("strengthChart")
        .id(LiftDetailSheet.chartAnchor)
    }

    private var metricChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.tile) {
                ForEach(metrics) { m in
                    Chip(title: m.title, selected: metric == m) { metric = m }
                        .accessibilityIdentifier("metric-\(m.rawValue)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private var weightChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.tile) {
                ForEach(keyWeights, id: \.self) { w in
                    Chip(title: series.lift.weightText(w), selected: weight == w, small: true) { weight = w }
                        .accessibilityLabel("Reps at \(series.lift.weightText(w).replacingOccurrences(of: "lb", with: "pounds").replacingOccurrences(of: "kg", with: "kilograms"))")
                        .accessibilityIdentifier("repsAt-\(w)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private var spanRow: some View {
        HStack(spacing: Space.tile) {
            ForEach(LiftSeries.Span.allCases) { s in
                Chip(title: s.short, selected: span == s, small: true) { span = s }
                    .accessibilityLabel(s.spoken)
                    .accessibilityIdentifier("span-\(s.rawValue)")
            }
            Spacer(minLength: Space.g2)
            if !atLatest {
                Button("Latest") { backToLatest() }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityHint("Shows your newest session")
                    .accessibilityIdentifier("historyLatest")
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : Motion.fade, value: atLatest)
    }

    /// The held session: the metric's number, its date and top set, and
    /// what changed. Rewrites in place while scrubbing; no floating callout.
    private func readout(_ p: LiftSeries.Point) -> some View {
        // Gold only for a new best on this line; the boards below mark the
        // record set itself.
        let gold = p.best
        // Read here: the phase animator's closure may run off the main actor.
        let dip: Animation = Motion.fade
        let back: Animation = Motion.snap
        return HStack(alignment: .top, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 3) {
                Text(series.caption(metric, at: weight)).tCap()
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    RollNumber(LiftSeries.valueText(p.value), font: .numeral(44),
                               color: gold ? BruutColor.gold : .white, animation: Motion.snap)
                    Text(series.unit(metric)).tTitle().foregroundStyle(BruutColor.grey1)
                    if gold { RecordTag() }
                }
                Text("\(LiftSeries.dayText(p.date)) · top \(series.setText(p.session.top))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                changeLine(p)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if HistoryLoadVisual.draws(series.lift, weight: p.session.top.weight) {
                // Follows the finger with no animation; settles once on release.
                HistoryLoadVisual(lift: series.lift, weight: p.session.top.weight)
                    .frame(width: 108, height: 76)
                    .animation(nil, value: p.session.top.weight)
                    .phaseAnimator([false, true], trigger: settles) { content, dipped in
                        content
                            .scaleEffect(dipped ? 0.94 : 1)
                            .offset(y: dipped ? 2 : 0)
                    } animation: { dipped in
                        dipped ? dip : back
                    }
            }
        }
    }

    /// "▲ +5 vs previous · +25 since Sep 2", green when it's progress.
    private func changeLine(_ p: LiftSeries.Point) -> some View {
        let up = series.higherIsBetter(metric)
        var better = false
        var bits: [String] = []
        if let c = p.change {
            let n = Int(c.rounded())
            better = up ? n > 0 : n < 0
            bits.append(LiftSeries.delta(c).map { "\($0) vs previous" } ?? "Same as previous")
        } else {
            bits.append("First session logged")
        }
        if p.id > 0, let first = points.first {
            let day = LiftSeries.shortDay(first.date)
            bits.append(LiftSeries.delta(p.sinceFirst).map { "\($0) since \(day)" } ?? "same as \(day)")
        }
        return HStack(spacing: 4) {
            if better {
                Image(systemName: "arrowtriangle.up.fill").font(.system(size: 9, weight: .black))
            }
            Text(bits.joined(separator: " · "))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(better ? Sprint.positive : BruutColor.grey1)
    }

    // MARK: Chart

    private var chart: some View {
        // Read once here: the chart's closures may run off the main actor.
        let ink = Color.white
        let gold = BruutColor.gold
        let ring = BoardPalette.surface
        let faint = Sprint.faint
        let format = xFormat
        let ticks = xTicks
        return Chart {
            if points.count > 1 {
                ForEach(points) { p in
                    LineMark(x: .value("Date", p.date), y: .value("Value", p.value))
                        .interpolationMethod(.linear)
                        .foregroundStyle(ink.opacity(0.8))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
            }
            if let p = shown, !atLatest {
                RuleMark(x: .value("Date", p.date))
                    .foregroundStyle(ink.opacity(0.32))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            // A marker on every real session; gold where the line hit a new best.
            ForEach(points) { p in
                PointMark(x: .value("Date", p.date), y: .value("Value", p.value))
                    .symbolSize(p.best ? 64 : 30)
                    .foregroundStyle(p.best ? gold : ink.opacity(0.7))
            }
            // The held session: a ring in the board's colour, then the dot.
            if let p = shown {
                PointMark(x: .value("Date", p.date), y: .value("Value", p.value))
                    .symbolSize(220)
                    .foregroundStyle(ring)
                PointMark(x: .value("Date", p.date), y: .value("Value", p.value))
                    .symbolSize(96)
                    .foregroundStyle(p.best ? gold : ink)
            }
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: yDomain)
        .chartXSelection(value: $picked)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(ink.opacity(0.12))
                AxisValueLabel {
                    if let d = v.as(Double.self) { Text(Self.axisText(d)) }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(faint)
            }
        }
        .chartXAxis {
            AxisMarks(values: ticks) { _ in
                AxisValueLabel(format: format, centered: true)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(faint)
            }
        }
        .onChange(of: picked) { _, date in scrub(to: date) }
        // One adjustable element in place of the Audio Graph: swipe up or
        // down to move a session, and hear all of it.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(metric.title) history, \(span.spoken.lowercased())")
        .accessibilityValue(shown.map(spoken) ?? "")
        .accessibilityHint("Swipe up or down to move between sessions.")
        .accessibilityAdjustableAction { direction in
            step(direction == .increment ? 1 : -1)
        }
        .accessibilityIdentifier("strengthScrub")
    }

    private var xDomain: ClosedRange<Date> {
        guard let a = points.first?.date, let b = points.last?.date else {
            return Date.now.addingTimeInterval(-86_400)...Date.now
        }
        let width = b.timeIntervalSince(a)
        let pad = width > 0 ? width * 0.04 : 10 * 86_400
        return a.addingTimeInterval(-pad)...b.addingTimeInterval(pad)
    }

    private var yDomain: ClosedRange<Double> {
        let vs = points.map(\.value)
        guard let lo = vs.min(), let hi = vs.max() else { return 0...1 }
        let pad = max(hi - lo, hi * 0.15, 4) * 0.22
        return max(0, lo - pad)...(hi + pad)
    }

    /// Three dates set in from the ends, so the last never runs off the
    /// plot; a short history labels its sessions.
    private var xTicks: [Date] {
        guard points.count > 3, let a = points.first?.date, let b = points.last?.date, b > a else { return points.map(\.date) }
        return [0.1, 0.5, 0.9].map { a.addingTimeInterval(b.timeIntervalSince(a) * $0) }
    }

    private var xFormat: Date.FormatStyle {
        guard let a = points.first?.date, let b = points.last?.date, b.timeIntervalSince(a) > 300 * 86_400 else {
            return Date.FormatStyle().month(.abbreviated).day()
        }
        return Date.FormatStyle().month(.abbreviated).year()
    }

    nonisolated private static func axisText(_ v: Double) -> String {
        if v >= 10_000 { return "\(Int(v / 1000))k" }
        if v >= 1000 { return String(format: "%.1fk", v / 1000) }
        return "\(Int(v.rounded()))"
    }

    // MARK: Scrub

    /// Snaps the finger to the nearest session; a tick only when that
    /// changes. Nil means the finger lifted: the session stays held.
    private func scrub(to date: Date?) {
        guard let date else {
            guard scrubbing else { return }
            scrubbing = false
            if scrubStart != shownIndex { settle() }
            return
        }
        if !scrubbing {
            scrubbing = true
            scrubStart = shownIndex
        }
        guard let i = nearest(date), i != shownIndex else { return }
        selected = i
        Feel.selection()
    }

    private func nearest(_ date: Date) -> Int? {
        points.indices.min { abs(points[$0].date.timeIntervalSince(date)) < abs(points[$1].date.timeIntervalSince(date)) }
    }

    /// VoiceOver's swipe: one session older or newer.
    private func step(_ by: Int) {
        guard let i = shownIndex else { return }
        let j = min(max(0, i + by), points.count - 1)
        guard j != i else { return }
        selected = j
    }

    private func select(_ i: Int) {
        guard i != shownIndex else { return }
        selected = i
        Feel.selection()
        settle()
    }

    private func backToLatest() {
        selected = nil
        Feel.selection()
        settle()
    }

    private func settle() {
        guard !reduceMotion else { return }
        settles += 1
    }

    /// New points for a new metric, span or weight. The held session stays
    /// held when it's still on the chart.
    private func reload() {
        let keep = atLatest ? nil : shown?.date
        let plot = series.plot(metric, in: span, at: metric == .repsAt ? weight : nil)
        points = plot.points
        thinned = plot.thinned
        unplotted = max(0, series.inSpan(span).count - plot.points.count)
        selected = keep.flatMap { d in points.firstIndex { $0.date == d } }
        showAll = false
    }

    // MARK: Words

    private func spoken(_ p: LiftSeries.Point) -> String {
        var parts = [LiftSeries.spokenDay(p.date), "top set \(series.spokenSet(p.session.top))"]
        if metric != .topSet {
            let unit = series.unit(metric).replacingOccurrences(of: "lb", with: "pounds").replacingOccurrences(of: "kg", with: "kilograms")
            parts.append("\(series.caption(metric, at: weight).lowercased()) \(LiftSeries.valueText(p.value)) \(unit)")
        }
        if let c = p.change {
            parts.append(spokenDelta(c, "the previous session"))
        } else {
            parts.append("first session logged")
        }
        if p.id > 0, let first = points.first {
            parts.append(spokenDelta(p.sinceFirst, LiftSeries.shortDay(first.date)))
        }
        if series.lift.equipment == .barbell {
            let side = Loading.perSide(p.session.top.weight, bar: LiftBars.bar(for: series.lift).weight)
            parts.append(side.list.isEmpty ? "just the bar" : "\(Plates.line(side.list)) a side")
        }
        if p.best { parts.append("new best") }
        if p.session.record { parts.append("record set that day") }
        parts.append("session \(p.id + 1) of \(points.count)")
        return parts.joined(separator: ", ")
    }

    private func spokenDelta(_ d: Double, _ against: String) -> String {
        let n = Int(d.rounded())
        guard n != 0 else { return "same as \(against)" }
        let unit = series.unit(metric).replacingOccurrences(of: "lb", with: "pounds").replacingOccurrences(of: "kg", with: "kilograms")
        return "\(n > 0 ? "up" : "down") \(abs(n).formatted()) \(unit) on \(against)"
    }

    private var unplottedNote: String {
        let why = metric == .estimate
            ? "no set of 1 to 10 reps, so no estimate"
            : "no set at \(weight.map { series.lift.weightText($0) } ?? "that weight")"
        return unplotted == 1 ? "1 session in this range had \(why)." : "\(unplotted) sessions in this range had \(why)."
    }

    // MARK: Empty span

    private var emptySpan: some View {
        let message: String = unplotted > 0
            ? (metric == .estimate ? "No set of 1 to 10 reps in this range, so there’s no estimate."
                                   : "No set at this weight in this range.")
            : "No sessions in the \(span.spoken.lowercased())."
        return VStack(spacing: Space.g3) {
            Text(message)
                .tSub()
                .multilineTextAlignment(.center)
            if span != .all {
                Button("Show all time") { span = .all }
                    .buttonStyle(.sprint(.secondary, .small))
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.chartHeight)
    }

    // MARK: Sessions

    /// Every session in the span, newest first, whatever the chart shows.
    private var sessions: some View {
        let list = Array(series.inSpan(span).reversed())
        let rows = showAll ? list : Array(list.prefix(Self.listLimit))
        return VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .firstTextBaseline) {
                Text("Sessions").boardTag()
                Spacer()
                Text(span == .all ? "\(list.count) logged" : "\(list.count) in \(span.spoken.lowercased())")
                    .tCap()
            }
            .padding(.top, Space.g3)
            .padding(.horizontal, 2)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            ForEach(rows) { s in
                SessionBoard(series: series, session: s, held: s.date == shown?.date) {
                    if let i = points.firstIndex(where: { $0.date == s.date }) { select(i) }
                    showChart()
                }
                .accessibilityIdentifier("historySession-\(list.firstIndex(of: s) ?? 0)")
            }
            if list.count > rows.count {
                Button("Show all \(list.count) sessions") { showAll = true }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("historyShowAll")
            }
        }
    }
}

// MARK: - One session

/// One workout of the lift as a board: the day as the tag, set and volume
/// counts, every set as weight × reps (top set bold, the record set gold),
/// and the top set against the session before. Tap to hold it on the chart.
struct SessionBoard: View {
    let series: LiftSeries
    let session: LiftSeries.Session
    /// The session the time machine is showing.
    var held = false
    let tap: () -> Void

    var body: some View {
        let top = series.topIndex(in: session)
        let record = series.recordIndex(in: session)
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 0) {
                BoardHeader {
                    HStack(spacing: 6) {
                        Text(LiftSeries.dayText(session.date)).boardTag()
                        if record != nil {
                            BoardPlate(size: 14)
                            Text("Record").boardTag(14).foregroundStyle(BruutColor.gold)
                        }
                    }
                } trailing: {
                    Text(summary).boardTag(14).foregroundStyle(BruutColor.grey1)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: Space.tile, alignment: .top)], alignment: .leading, spacing: Space.tile) {
                    ForEach(Array(session.sets.enumerated()), id: \.offset) { i, set in
                        VStack(alignment: .leading, spacing: 2) {
                            chip(set, top: i == top, record: i == record)
                            ForEach(Array(drops(after: i).enumerated()), id: \.offset) { k, drop in
                                Text("↳ D\(k + 1)  \(Self.spaced(drop.set))")
                                    .tCap()
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .padding(.leading, 4)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g3)
                BoardRule()
                HStack(spacing: Space.g2) {
                    change
                    Spacer(minLength: Space.g2)
                    if let e = session.estimate {
                        Text("Est. 1RM \(Units.number(e))").tCap()
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 40)
            }
            .boardCard()
            .overlay {
                if held {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5)
                }
            }
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(record: record))
        .accessibilityHint("Shows this session on the chart")
        .accessibilityAddTraits(held ? [.isButton, .isSelected] : .isButton)
    }

    /// The drop sets that followed the set at `index`, in order.
    private func drops(after index: Int) -> [DropLine] {
        (series.drops[session.date] ?? []).filter { $0.after == index }
    }

    /// "185×8" as "185 × 8".
    private static func spaced(_ set: String) -> String {
        LiftHistory.shownSet(set).replacingOccurrences(of: "×", with: " × ")
    }

    /// "4 sets · 5,280 lb"
    private var summary: String {
        let sets = countLabel(session.setCount, "set")
        guard session.volume > 0, series.countsVolume else { return sets }
        return "\(sets) · \(Units.whole(session.volume).grouped) \(Units.current.symbol)"
    }

    private func chip(_ set: LoggedSet, top: Bool, record: Bool) -> some View {
        HStack(spacing: 4) {
            if record { BoardPlate(size: 10) }
            Text(series.chipText(set))
                .font(.subheadline.weight(top || record ? .heavy : .medium))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(record ? BruutColor.gold : top ? Color.white : BruutColor.grey1)
        .padding(.horizontal, Space.g2)
        .frame(maxWidth: .infinity, minHeight: 32)
        .background(record ? BruutColor.raised : top ? Sprint.s3 : Sprint.s2,
                    in: .rect(cornerRadius: Radius.small, style: .continuous))
    }

    @ViewBuilder private var change: some View {
        switch series.change(of: session) {
        case .first:
            Text("First time logged").tCap()
        case .same:
            Text("Same top set as last time").tCap()
        case .up(let text):
            HStack(spacing: 4) {
                Image(systemName: "arrowtriangle.up.fill").font(.system(size: 9, weight: .black))
                Text("\(text) top set vs last time")
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(Sprint.positive)
        case .down(let text):
            Text("\(text) top set vs last time").tCap()
        }
    }

    private func spoken(record: Int?) -> String {
        var parts = [LiftSeries.spokenDay(session.date), countLabel(session.setCount, "set")]
        let sets = session.sets.map { series.spokenSet(series.line($0)) }
        parts.append(sets.joined(separator: "; "))
        parts.append("top set \(series.spokenSet(session.top))")
        if let record { parts.append("record set: \(series.spokenSet(series.line(session.sets[record])))") }
        for drop in series.drops[session.date] ?? [] {
            parts.append("drop set after set \(drop.after + 1): \(drop.set.replacingOccurrences(of: "×", with: " by "))")
        }
        if session.volume > 0, series.countsVolume { parts.append("volume \(Units.whole(session.volume).grouped) \(Units.current.spoken)") }
        switch series.change(of: session) {
        case .first: parts.append("first time logged")
        case .same: parts.append("same top set as last time")
        case .up(let t): parts.append("\(t) on last time")
        case .down(let t): parts.append("\(t) on last time")
        }
        if held { parts.append("shown on the chart") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Load visual

/// The load of the held session, drawn beside the time machine's readout
/// with the rendered equipment: a dumbbell from the rack (the same 96 pt
/// render as the load sheet, its number engraved on the head) or the bar
/// end loaded with the app's own plate maths. Bells, cables, machines and
/// bodyweight lifts show nothing; the readout already says the weight.
///
/// Neither animates here: the bar is `animated: false`, and the readout
/// turns animation off while scrubbing and plays its own settle once on
/// release. This is the only place the time machine draws equipment.
struct HistoryLoadVisual: View {
    let lift: Lift
    let weight: Int

    /// Whether there's anything to draw for this kit. The readout leaves
    /// the slot out when there isn't.
    static func draws(_ lift: Lift, weight: Int) -> Bool {
        guard lift.equipment == .barbell else { return lift.equipment == .dumbbell }
        let side = Loading.perSide(weight, bar: LiftBars.bar(for: lift).weight)
        return side.left == 0 && side.list.count <= PlateStack.maxPerSide
    }

    var body: some View {
        Group {
            switch lift.equipment {
            case .barbell:
                // Only exact loads from the selected setup get a drawing.
                let bar = LiftBars.bar(for: lift)
                BarbellLoadView(perSide: Loading.perSide(weight, bar: bar.weight).list,
                                barWeight: Int(bar.weight), bar: bar.type ?? .standard, animated: false)
            case .dumbbell:
                // Per hand, as logged: one bell with its number, never doubled.
                DumbbellArtView(pounds: weight, pair: lift.isPair, compact: true)
            default:
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}
