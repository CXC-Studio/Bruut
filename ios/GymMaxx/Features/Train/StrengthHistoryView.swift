import Charts
import SwiftUI

/// The strength time machine, in the lift sheet's History pane: one lift's
/// real sessions on a chart you scrub through.
///
/// - Pick what the chart shows (Top set, Est. 1RM, Volume) and how far
///   back it looks (3 months, 1 year, All). Each point is a workout you
///   logged; nothing is drawn for the days between.
/// - Dragging snaps to the nearest session. The header rewrites in place
///   with its date, top set, value and change, a marker follows, and one
///   selection tick plays per session reached, never per frame. Letting go
///   keeps the session; Latest goes back to the newest.
/// - The load beside the header follows the finger without animating and
///   settles once when the drag ends.
/// - VoiceOver: the chart is one adjustable element (swipe up or down to
///   move between sessions); the list under it selects by tap too.
///
/// Points for a metric and span are worked out when either changes and
/// kept in state, so a drag only finds the nearest of them.
struct StrengthHistoryView: View {
    let series: LiftSeries

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var metric: LiftSeries.Metric = .topSet
    @State private var span: LiftSeries.Span
    @State private var points: [LiftSeries.Point]
    /// Sessions in the span with no value for the metric (no set of 1 to
    /// 10 reps, for the estimate).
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

    private static let listLimit = 8
    private static let chartHeight: CGFloat = 170

    init(series: LiftSeries) {
        self.series = series
        let span = series.defaultSpan()
        let points = series.points(.topSet, in: span)
        _span = State(initialValue: span)
        _points = State(initialValue: points)
        _unplotted = State(initialValue: series.inSpan(span).count - points.count)
        _selected = State(initialValue: Self.scrubDemo(points))
    }

    /// Screenshots pass -chartScrub to show a held scrub: the newest record
    /// before the last session, or a session a little back from the end.
    private static func scrubDemo(_ points: [LiftSeries.Point]) -> Int? {
        guard ProcessInfo.processInfo.arguments.contains("-chartScrub"), points.count > 1 else { return nil }
        if let r = points.last(where: { $0.session.record && $0.id < points.count - 1 }) { return r.id }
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
        VStack(alignment: .leading, spacing: Space.g5) {
            VStack(alignment: .leading, spacing: Space.g4) {
                metricChips
                if let p = shown {
                    header(p)
                    chart
                        .frame(height: Self.chartHeight)
                } else {
                    emptySpan
                }
                spanRow
            }
            .card()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("strengthChart")

            sessionList
        }
        .onChange(of: metric) { reload() }
        .onChange(of: span) { reload() }
    }

    // MARK: Controls

    private var metricChips: some View {
        HStack(spacing: Space.tile) {
            ForEach(series.metrics) { m in
                Chip(title: m.title, selected: metric == m) { metric = m }
                    .accessibilityIdentifier("metric-\(m.rawValue)")
            }
        }
    }

    private var spanRow: some View {
        HStack(spacing: Space.tile) {
            ForEach(LiftSeries.Span.allCases) { s in
                Chip(title: s.short, selected: span == s) { span = s }
                    .accessibilityLabel(s.spoken)
                    .accessibilityIdentifier("span-\(s.rawValue)")
            }
            Spacer(minLength: Space.g2)
            Button("Latest") { backToLatest() }
                .buttonStyle(.sprint(.tint, .small))
                .opacity(atLatest ? 0 : 1)
                .disabled(atLatest)
                .accessibilityHidden(atLatest)
                .accessibilityHint("Shows your newest session")
                .accessibilityIdentifier("historyLatest")
        }
    }

    // MARK: Header

    /// The held session: the metric's number, its date and top set, and
    /// what changed. Rewrites in place while scrubbing; no floating callout.
    private func header(_ p: LiftSeries.Point) -> some View {
        let gold = p.session.record
        return HStack(alignment: .top, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(series.caption(metric)).tCap()
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    RollNumber(LiftSeries.valueText(p.value), font: .display(40, .heavy),
                               color: gold ? Sprint.gold : .white, animation: .snappy(duration: 0.22))
                    Text(series.unit(metric)).tTitle().foregroundStyle(Sprint.muted)
                    if gold { RecordTag() }
                }
                Text("\(LiftSeries.dayText(p.date)) · \(series.setText(p.session.top))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(changeLine(p))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if HistoryLoadVisual.draws(series.lift) {
                // Follows the finger with no animation; settles once on release.
                HistoryLoadVisual(lift: series.lift, weight: p.session.top.weight)
                    .frame(width: 92, height: 64)
                    .animation(nil, value: p.session.top.weight)
                    .phaseAnimator([false, true], trigger: settles) { content, dipped in
                        content
                            .scaleEffect(dipped ? 0.94 : 1)
                            .offset(y: dipped ? 2 : 0)
                    } animation: { dipped in
                        dipped ? Animation.easeOut(duration: 0.08) : Animation.spring(duration: 0.32, bounce: 0.28)
                    }
            }
        }
    }

    /// "+5 vs previous · +25 since Sep 2".
    private func changeLine(_ p: LiftSeries.Point) -> String {
        var bits: [String] = []
        if let c = p.change {
            bits.append(LiftSeries.delta(c).map { "\($0) vs previous" } ?? "Same as previous")
        } else {
            bits.append("First session logged")
        }
        if p.id > 0, let first = points.first {
            let day = LiftSeries.shortDay(first.date)
            bits.append(LiftSeries.delta(p.sinceFirst).map { "\($0) since \(day)" } ?? "same as \(day)")
        } else if p.change != nil, points.count > 1 {
            bits.append("first in range")
        }
        return bits.joined(separator: " · ")
    }

    // MARK: Chart

    private var chart: some View {
        Chart {
            if points.count > 1 {
                ForEach(points) { p in
                    LineMark(x: .value("Date", p.date), y: .value("Value", p.value))
                        .interpolationMethod(.linear)
                        .foregroundStyle(Sprint.coral)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                }
            }
            if let p = shown, !atLatest {
                RuleMark(x: .value("Date", p.date))
                    .foregroundStyle(Color.white.opacity(0.28))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            // A marker on every real session; gold where a record was set.
            ForEach(points) { p in
                PointMark(x: .value("Date", p.date), y: .value("Value", p.value))
                    .symbolSize(p.session.record ? 46 : 24)
                    .foregroundStyle(p.session.record ? Sprint.gold : Sprint.coral)
            }
            // The held session: a ring in the card's colour, then the dot.
            if let p = shown {
                PointMark(x: .value("Date", p.date), y: .value("Value", p.value))
                    .symbolSize(160)
                    .foregroundStyle(Sprint.s1)
                PointMark(x: .value("Date", p.date), y: .value("Value", p.value))
                    .symbolSize(70)
                    .foregroundStyle(p.session.record ? Sprint.gold : Color.white)
            }
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: yDomain)
        .chartXSelection(value: $picked)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                    .foregroundStyle(Color.white.opacity(0.14))
                AxisValueLabel {
                    if let d = v.as(Double.self) { Text(axisText(d)) }
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(Sprint.faint)
            }
        }
        .chartXAxis {
            AxisMarks(values: xTicks) { _ in
                AxisValueLabel(format: xFormat, centered: true)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Sprint.faint)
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

    private func axisText(_ v: Double) -> String {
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

    /// New points for a new metric or span. The held session stays held
    /// when it's still on the chart.
    private func reload() {
        let keep = atLatest ? nil : shown?.date
        points = series.points(metric, in: span)
        unplotted = series.inSpan(span).count - points.count
        selected = keep.flatMap { d in points.firstIndex { $0.date == d } }
        showAll = false
    }

    // MARK: Words

    private func spoken(_ p: LiftSeries.Point) -> String {
        var parts = [LiftSeries.spokenDay(p.date), "top set \(series.spokenSet(p.session.top))"]
        if metric != .topSet {
            let unit = series.unit(metric).replacingOccurrences(of: "lb", with: "pounds")
            parts.append("\(metric == .estimate ? "estimated max" : "volume") \(LiftSeries.valueText(p.value)) \(unit)")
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
            let side = Plates.perSide(Double(p.session.top.weight), bar: Loading.bar, plates: Loading.plates)
            parts.append(side.list.isEmpty ? "just the bar" : "\(Plates.line(side.list)) a side")
        }
        if p.session.record { parts.append("record") }
        parts.append("session \(p.id + 1) of \(points.count)")
        return parts.joined(separator: ", ")
    }

    private func spokenDelta(_ d: Double, _ against: String) -> String {
        let n = Int(d.rounded())
        guard n != 0 else { return "same as \(against)" }
        let unit = series.unit(metric).replacingOccurrences(of: "lb", with: "pounds")
        return "\(n > 0 ? "up" : "down") \(abs(n).formatted()) \(unit) on \(against)"
    }

    // MARK: Empty span

    private var emptySpan: some View {
        let message: String = unplotted > 0
            ? "No set of 1 to 10 reps in this range, so there's no estimate."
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

    /// Every plotted session, newest first. Tapping one holds it, the
    /// same as scrubbing to it.
    private var sessionList: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: "Sessions")
            if !points.isEmpty {
                let order = Array(points.indices.reversed())
                let rows = showAll ? order : Array(order.prefix(Self.listLimit))
                ListCard {
                    ForEach(rows, id: \.self) { i in
                        sessionRow(i)
                            .overlay(alignment: .bottom) {
                                if i != rows.last { Rectangle().fill(Sprint.line).frame(height: 1) }
                            }
                    }
                }
                if order.count > rows.count {
                    Button("Show all \(order.count) sessions") { showAll = true }
                        .buttonStyle(.sprint(.secondary, .medium))
                        .accessibilityIdentifier("historyShowAll")
                }
            }
            if unplotted > 0, metric == .estimate {
                Text(unplottedNote).tSub()
            }
        }
    }

    private var unplottedNote: String {
        unplotted == 1
            ? "1 session had no set of 1 to 10 reps, so it has no estimate."
            : "\(unplotted) sessions had no set of 1 to 10 reps, so they have no estimate."
    }

    private func sessionRow(_ i: Int) -> some View {
        let p = points[i]
        let isShown = i == shownIndex
        let ink = isShown ? Color.white : Sprint.muted
        return Button { select(i) } label: {
            VStack(alignment: .leading, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    Text(LiftSeries.dayText(p.date))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ink)
                        .lineLimit(1)
                    if p.session.record { Tag(text: "Record") }
                    if i == points.count - 1 { Tag(text: "Latest", tint: Sprint.coral) }
                    Spacer(minLength: Space.g2)
                    rowValue(p)
                        .foregroundStyle(ink)
                }
                setChips(p.session)
            }
            .padding(.vertical, Space.g3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .leading) {
            if isShown {
                Capsule().fill(Sprint.coral)
                    .frame(width: 3)
                    .padding(.vertical, Space.g3)
                    .offset(x: -10)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rowSpoken(p))
        .accessibilityAddTraits(isShown ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("historySession-\(i)")
    }

    /// The top set for the Top set chart; the number and unit otherwise.
    @ViewBuilder
    private func rowValue(_ p: LiftSeries.Point) -> some View {
        if metric == .topSet {
            Text(series.compactSet(p.session.top))
                .font(.display(20, .heavy)).monospacedDigit()
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(LiftSeries.valueText(p.value)).font(.display(20, .heavy)).monospacedDigit()
                UnitText(series.unit(metric))
            }
        }
    }

    /// Every set as a chip, the top set lit. Long sessions show six and a count.
    private func setChips(_ s: LiftSeries.Session) -> some View {
        let topIndex = s.sets.firstIndex { series.line($0) == s.top }
        return HStack(spacing: Space.g1) {
            ForEach(Array(s.sets.prefix(6).enumerated()), id: \.offset) { j, set in
                let top = j == topIndex
                Text(series.chipText(set))
                    .font(.caption.weight(.semibold)).monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(top ? Sprint.coral : Sprint.muted)
                    .padding(.horizontal, Space.g2).padding(.vertical, 4)
                    .background(top ? Sprint.coralSoft : Sprint.s2, in: .capsule)
            }
            if s.sets.count > 6 {
                Text("+\(s.sets.count - 6)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
            }
        }
    }

    private func rowSpoken(_ p: LiftSeries.Point) -> String {
        var parts = [LiftSeries.spokenDay(p.date), "top set \(series.spokenSet(p.session.top))"]
        if metric != .topSet {
            let unit = series.unit(metric).replacingOccurrences(of: "lb", with: "pounds")
            parts.append("\(metric == .estimate ? "estimated max" : "volume") \(LiftSeries.valueText(p.value)) \(unit)")
        }
        parts.append("\(p.session.setCount) \(p.session.setCount == 1 ? "set" : "sets")")
        if p.session.record { parts.append("record") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Load visual

/// The load of the held session, drawn small beside the time machine's
/// header: a barbell's plates, a dumbbell sized by its weight. Bells,
/// cables, machines and bodyweight lifts show nothing; the header already
/// says the weight.
///
/// TODO(equipment-art): swap the vector fallbacks below for the rendered
/// equipment views once they land: `DumbbellArtView(weight:unit:pair:compact:)`
/// for dumbbells and `BarbellLoadView(perSide:barWeight:animated:)` (with
/// `animated: false`, since the time machine plays its own settle) for
/// barbells. This is the only place the time machine draws equipment.
struct HistoryLoadVisual: View {
    let lift: Lift
    let weight: Int

    /// Whether there's anything to draw for this kit. The header leaves the
    /// slot out when there isn't.
    static func draws(_ lift: Lift) -> Bool {
        lift.equipment == .barbell || lift.equipment == .dumbbell
    }

    var body: some View {
        Group {
            switch lift.equipment {
            case .barbell:
                let side = Plates.perSide(Double(weight), bar: Loading.bar, plates: Loading.plates)
                HistoryBarbell(plates: side.list)
            case .dumbbell:
                HistoryDumbbell(weight: weight, pair: lift.isPair)
            default:
                Color.clear
            }
        }
        .accessibilityHidden(true)
    }
}

/// One side of a loaded bar, plates by size, scaled to fit. Same colours
/// as the logger's plate strip: big plates white, small ones grey.
private struct HistoryBarbell: View {
    let plates: [Double]

    var body: some View {
        Canvas { ctx, size in
            let gap: CGFloat = 1.5
            let widths: [CGFloat] = plates.map { $0 >= 25 ? 7 : 5 }
            let shaft: CGFloat = 16, collar: CGFloat = 4, sleeveEnd: CGFloat = 8
            let platesWidth = widths.reduce(0, +) + gap * CGFloat(max(0, widths.count - 1))
            let total = shaft + gap + collar + gap + platesWidth + gap + sleeveEnd
            let k = min(1, size.width / total)
            let midY = size.height / 2
            var x = (size.width - total * k) / 2

            // The bar's shaft runs in from the left, then the collar.
            ctx.fill(Path(CGRect(x: x, y: midY - 2.5, width: shaft * k, height: 5)), with: .color(Sprint.faint))
            x += (shaft + gap) * k
            ctx.fill(Path(roundedRect: CGRect(x: x, y: midY - 8, width: collar * k, height: 16), cornerRadius: 1),
                     with: .color(Sprint.muted))
            x += (collar + gap) * k
            // The sleeve under the plates, ending past them.
            ctx.fill(Path(CGRect(x: x, y: midY - 3, width: (platesWidth + gap + sleeveEnd) * k, height: 6)),
                     with: .color(Sprint.faint))
            for (i, p) in plates.enumerated() {
                let h = 16 + (size.height - 20) * CGFloat(min(p, 45) / 45)
                let rect = CGRect(x: x, y: midY - h / 2, width: widths[i] * k, height: h)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(p >= 25 ? Color.white : Sprint.muted))
                x += (widths[i] + gap) * k
            }
        }
    }
}

/// A dumbbell whose heads grow with its weight, with a second one behind
/// it for a pair. The number in the header is per hand.
private struct HistoryDumbbell: View {
    let weight: Int
    let pair: Bool

    var body: some View {
        // Read on the main actor here: the nested draw function below is not.
        let muted = Sprint.muted
        let faint = Sprint.faint
        return Canvas { ctx, size in
            // 0 for a 5 lb bell, 1 at 120 lb and over.
            let t = CGFloat(min(max(weight, 5), 120) - 5) / 115
            let headH = 22 + 26 * t
            let headW = 9 + 9 * t
            let handle: CGFloat = 20, collar: CGFloat = 3
            let total = headW * 2 + collar * 2 + handle
            let k = min(1, (size.width - 10) / total)

            func draw(_ g: GraphicsContext, dx: CGFloat, dy: CGFloat) {
                var x = (size.width - total * k) / 2 + dx
                let midY = size.height / 2 + dy
                let head = { (x: CGFloat) in
                    CGRect(x: x, y: midY - headH * k / 2, width: headW * k, height: headH * k)
                }
                g.fill(Path(roundedRect: head(x), cornerRadius: 3 * k), with: .color(Color.white))
                x += headW * k
                g.fill(Path(CGRect(x: x, y: midY - 5 * k, width: collar * k, height: 10 * k)), with: .color(muted))
                x += collar * k
                g.fill(Path(roundedRect: CGRect(x: x, y: midY - 2.5 * k, width: handle * k, height: 5 * k), cornerRadius: 2.5 * k),
                       with: .color(faint))
                x += handle * k
                g.fill(Path(CGRect(x: x, y: midY - 5 * k, width: collar * k, height: 10 * k)), with: .color(muted))
                x += collar * k
                g.fill(Path(roundedRect: head(x), cornerRadius: 3 * k), with: .color(Color.white))
            }

            if pair {
                var behind = ctx
                behind.opacity = 0.3
                draw(behind, dx: 5, dy: -6)
                draw(ctx, dx: -3, dy: 4)
            } else {
                draw(ctx, dx: 0, dy: 0)
            }
        }
    }
}
