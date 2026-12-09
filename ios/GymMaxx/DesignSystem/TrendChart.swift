import Charts
import SwiftUI

/// One point on a Bruut chart. Ids are positions, 0 to count - 1.
nonisolated struct TrendPoint: Identifiable, Hashable, Sendable {
    let id: Int
    let date: Date
    let value: Double
    var record = false
    /// The current week, still filling in.
    var partial = false

    static func series(_ values: [Double], dates: [Date], records: Set<Int> = [], partialLast: Bool = false) -> [TrendPoint] {
        zip(values, dates).enumerated().map { i, p in
            TrendPoint(id: i, date: p.1, value: p.0, record: records.contains(i), partial: partialLast && i == values.count - 1)
        }
    }

    /// Dates spaced `days` apart, the last one today.
    static func dates(_ count: Int, every days: Int, endingOn end: Date = .now) -> [Date] {
        let cal = Calendar.current
        let last = cal.startOfDay(for: end)
        return (0..<count).map { cal.date(byAdding: .day, value: -(count - 1 - $0) * days, to: last) ?? last }
    }
}

/// Bruut's one chart system (section 27): strength, volume, bodyweight and
/// sleep share the header, axes, motion and scrub.
///
/// - The header is a caption, a big rolling number and one line of context.
///   Scrubbing rewrites the number and the line in place, no floating
///   callout, and letting go puts them back.
/// - Lines for trends with a dynamic range, bars for totals from zero.
///   White data, gold only on records, never the primary (primary is the screen's
///   one action). Bars speak the goal charts' language (`GoalBars`): 2 pt
///   corners, faint dotted grid, the week still filling in as a dashed
///   outline. Amber marks a short night against a dashed 8 hour goal.
/// - Lines draw left to right in 900 ms and the fill fades in after; bars
///   rise 30 ms apart. Reduce Motion crossfades instead.
/// - One selection tick each time the scrub lands on a new point, never per
///   frame.
struct TrendChart: View {
    enum Kind { case strength, volume, bodyweight, sleep }

    let kind: Kind
    let points: [TrendPoint]
    let caption: String
    /// The line under the number when nothing is selected.
    let context: String
    var contextTint: Color = Sprint.green
    var height: CGFloat = 150
    var identifier = "trendChart"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: Date?
    @State private var selected: Int? = TrendChart.scrubDemo
    @State private var drawn = Motion.uiTesting
    @State private var filled = Motion.uiTesting
    @State private var faded = Motion.uiTesting
    @State private var heights: [Int: Double] = [:]

    /// Screenshots pass -chartScrub to show a held scrub.
    private static var scrubDemo: Int? {
        ProcessInfo.processInfo.arguments.contains("-chartScrub") ? -1 : nil
    }

    private var isBars: Bool { kind == .volume || kind == .sleep }

    private var selectedPoint: TrendPoint? {
        guard let selected else { return nil }
        if selected == -1 { return demoPoint }
        return points.indices.contains(selected) ? points[selected] : nil
    }

    /// The held point in the scrub screenshots: the newest record, or a
    /// point a little back from the end.
    private var demoPoint: TrendPoint? {
        if let r = points.last(where: { $0.record && $0.id < points.count - 1 }) { return r }
        if kind == .sleep, let short = points.last(where: { $0.value < 6 }) { return short }
        return points.count > 3 ? points[points.count - 3] : points.last
    }

    /// The point the header shows when nothing is held: the newest full one.
    private var headlinePoint: TrendPoint? {
        points.last(where: { !$0.partial }) ?? points.last
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            header
            chart
                .frame(height: height)
                .opacity(faded || !reduceMotion ? 1 : 0)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
        .task { await play() }
    }

    // MARK: Header

    private var header: some View {
        let p = selectedPoint ?? headlinePoint
        let value = p?.value ?? 0
        let gold = selectedPoint?.record == true
        return VStack(alignment: .leading, spacing: 2) {
            Text(caption).tCap()
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                RollNumber(format(value), from: rollFrom, font: .numeralBig,
                           color: gold ? Sprint.gold : .white,
                           animation: selectedPoint == nil ? .spring(duration: 0.9, bounce: 0.05) : .snappy(duration: 0.22))
                Text(unit).tTitle().foregroundStyle(Sprint.muted)
                if gold { RecordTag().transition(.opacity.combined(with: .offset(x: -6))) }
            }
            Text(selectedPoint.map(scrubLine) ?? context)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selectedPoint == nil ? contextTint : Sprint.muted)
                .contentTransition(.opacity)
                .lineLimit(1)
        }
        .animation(.snappy(duration: 0.2), value: selected)
        .accessibilityElement(children: .combine)
    }

    private var rollFrom: String? {
        switch kind {
        case .strength, .bodyweight: points.first.map { format($0.value) }
        case .volume, .sleep: headlinePoint.map { RollNumber.zeroed(format($0.value)) }
        }
    }

    private var unit: String { kind == .sleep ? "h" : Units.current.symbol }

    private func format(_ v: Double) -> String {
        switch kind {
        case .strength: Int(v.rounded()).formatted()
        case .volume: Int(v.rounded()).formatted(.number.grouping(.automatic))
        case .bodyweight, .sleep: String(format: "%.1f", v)
        }
    }

    private func scrubLine(_ p: TrendPoint) -> String {
        let day = p.date.formatted(.dateTime.month(.abbreviated).day())
        switch kind {
        case .strength: return p.record ? "\(day) · Record" : day
        case .volume: return p.partial ? "This week so far" : "Week of \(day)"
        case .bodyweight: return "\(day) · weighed \(format(p.value))"
        case .sleep:
            let full = p.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
            return p.value < 6 ? "\(full) · short night" : full
        }
    }

    // MARK: Chart

    private var yDomain: ClosedRange<Double> {
        let vs = points.map(\.value)
        guard let lo = vs.min(), let hi = vs.max() else { return 0...1 }
        if isBars { return 0...max(kind == .sleep ? 9 : 1, hi * 1.12) }
        let pad = max(1, (hi - lo) * 0.18)
        return (lo - pad)...(hi + pad)
    }

    private var xUnit: Calendar.Component { kind == .volume ? .weekOfYear : .day }

    private var chart: some View {
        // The week still filling in, worked out here so the overlay's
        // closure reads only locals.
        let partial = kind == .volume ? points.last(where: \.partial) : nil
        let partialValue = partial.map { heights[$0.id] ?? (drawn ? $0.value : 0) } ?? 0
        let partialOpacity = (selected == nil) || (selectedPoint?.id == partial?.id) ? 1 : GoalBars.dimmed
        let ink = GoalBars.missed
        return Chart {
            if let p = selectedPoint {
                RuleMark(x: ruleX(p))
                    .foregroundStyle(Color.white.opacity(0.28))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .zIndex(-1)
            }
            switch kind {
            case .strength: strengthMarks
            case .bodyweight: bodyweightMarks
            case .volume, .sleep: barMarks
            }
        }
        .chartYScale(domain: yDomain)
        .chartXSelection(value: $picked)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine(stroke: GoalBars.gridStroke)
                    .foregroundStyle(GoalBars.grid)
                AxisValueLabel {
                    if let d = v.as(Double.self) { Text(axisText(d)) }
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(Sprint.faint)
            }
        }
        .chartXAxis {
            // Sleep labels every night; the rest get three dates set in from
            // the ends, so the last one never runs off the plot and truncates.
            AxisMarks(values: kind == .sleep ? points.map(\.date) : xTicks) { _ in
                AxisValueLabel(format: xFormat, centered: true)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Sprint.faint)
            }
        }
        .chartPlotStyle { plot in
            plot.mask(alignment: .leading) {
                Rectangle()
                    .padding(.horizontal, -8)
                    .scaleEffect(x: drawn || isBars || reduceMotion ? 1 : 0, anchor: .leading)
            }
        }
        .chartOverlay { proxy in
            if let partial {
                DashedWeekBar(proxy: proxy, date: partial.date, value: partialValue, ratio: 0.56,
                              color: ink, opacity: partialOpacity)
            }
        }
        .onChange(of: picked) { _, date in
            guard let date else { selected = nil; return }
            let i = points.indices.min { abs(points[$0].date.timeIntervalSince(date)) < abs(points[$1].date.timeIntervalSince(date)) }
            if let i, i != selected {
                selected = i
                Feel.selection()
            }
        }
        // Swift Charts builds the Audio Graph from the marks and their labels.
        .accessibilityLabel(caption)
    }

    private func ruleX(_ p: TrendPoint) -> PlottableValue<Date> {
        isBars ? PlottableValue.value("Date", p.date, unit: xUnit) : PlottableValue.value("Date", p.date)
    }

    private var xTicks: [Date] {
        guard let a = points.first?.date, let b = points.last?.date, b > a else { return points.map(\.date) }
        return [0.1, 0.5, 0.9].map { a.addingTimeInterval(b.timeIntervalSince(a) * $0) }
    }

    private var xFormat: Date.FormatStyle {
        kind == .sleep ? Date.FormatStyle().weekday(.narrow) : Date.FormatStyle().month(.abbreviated).day()
    }

    private func axisText(_ v: Double) -> String {
        switch kind {
        case .volume: v >= 1000 ? "\(Int(v / 1000))k" : "\(Int(v))"
        case .sleep: "\(Int(v)) h"
        default: "\(Int(v.rounded()))"
        }
    }

    private func label(_ p: TrendPoint) -> String {
        p.date.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    private func spoken(_ p: TrendPoint) -> String {
        let v = format(p.value)
        switch kind {
        case .strength: return "\(v) \(Units.current.spoken) estimated max\(p.record ? ", record" : "")"
        case .volume: return "\(v) \(Units.current.spoken)\(p.partial ? ", so far this week" : "")"
        case .bodyweight: return "\(v) \(Units.current.spoken)"
        case .sleep: return "\(v) hours\(p.value < 6 ? ", short night" : "")"
        }
    }

    @ChartContentBuilder
    private var strengthMarks: some ChartContent {
        ForEach(points) { p in
            AreaMark(x: .value("Date", p.date),
                     yStart: .value("Floor", yDomain.lowerBound),
                     yEnd: .value("Estimated max", p.value))
                .interpolationMethod(.monotone)
                .foregroundStyle(Color.white.opacity(filled ? 0.08 : 0))
            LineMark(x: .value("Date", p.date), y: .value("Estimated max", p.value))
                .interpolationMethod(.monotone)
                .foregroundStyle(Color.white)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .accessibilityLabel(label(p))
                .accessibilityValue(spoken(p))
        }
        ForEach(points.filter(\.record)) { p in
            PointMark(x: .value("Date", p.date), y: .value("Estimated max", p.value))
                .foregroundStyle(Sprint.gold)
                .symbolSize(selected == p.id ? 110 : 52)
                .accessibilityHidden(true)
        }
        if let p = selectedPoint, !p.record {
            PointMark(x: .value("Date", p.date), y: .value("Estimated max", p.value))
                .foregroundStyle(Color.white)
                .symbolSize(70)
                .accessibilityHidden(true)
        }
    }

    @ChartContentBuilder
    private var bodyweightMarks: some ChartContent {
        ForEach(points) { p in
            PointMark(x: .value("Date", p.date), y: .value("Weigh-in", p.value))
                .foregroundStyle(Color.white.opacity(selected == p.id ? 1 : 0.38))
                .symbolSize(selected == p.id ? 70 : 22)
                .accessibilityLabel(label(p))
                .accessibilityValue(spoken(p))
        }
        ForEach(average) { p in
            LineMark(x: .value("Date", p.date), y: .value("7-day average", p.value), series: .value("Series", "Average"))
                .interpolationMethod(.monotone)
                .foregroundStyle(Color.white)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .accessibilityHidden(true)
        }
    }

    @ChartContentBuilder
    private var barMarks: some ChartContent {
        if kind == .sleep {
            RuleMark(y: .value("Goal", 8.0))
                .foregroundStyle(Color.white.opacity(0.4))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .annotation(position: .top, alignment: .leading, spacing: 2) {
                    Text("8 h goal").font(.caption2.weight(.semibold)).foregroundStyle(Sprint.faint)
                }
        }
        ForEach(points) { p in
            BarMark(x: .value("Date", p.date, unit: xUnit),
                    y: .value(kind == .sleep ? "Sleep" : "Volume", heights[p.id] ?? (drawn ? p.value : 0)),
                    width: .ratio(kind == .sleep ? 0.62 : 0.56))
                .cornerRadius(GoalBars.radius)
                .foregroundStyle(barColor(p))
                .opacity(selected == nil || selectedPoint?.id == p.id ? 1 : 0.35)
                .accessibilityLabel(label(p))
                .accessibilityValue(spoken(p))
                .annotation(position: .top, spacing: 3) {
                    if p.partial {
                        Text("so far").font(.caption2.weight(.semibold)).foregroundStyle(Sprint.faint)
                    }
                }
        }
    }

    private func barColor(_ p: TrendPoint) -> Color {
        switch kind {
        case .sleep: p.value < 6 ? Sprint.amber : Color.white
        // The week still filling in is the dashed outline over the chart.
        default: p.partial ? Color.clear : Color.white
        }
    }

    /// Trailing 7-day average of the weigh-ins.
    private var average: [TrendPoint] {
        points.map { p in
            let window = points.filter { $0.date <= p.date && $0.date > p.date.addingTimeInterval(-7 * 86_400) }
            let mean = window.map(\.value).reduce(0, +) / Double(max(1, window.count))
            return TrendPoint(id: p.id, date: p.date, value: mean)
        }
    }

    // MARK: Motion

    private func play() async {
        guard !Motion.uiTesting else { return }
        if reduceMotion {
            drawn = true; filled = true
            withAnimation(.easeOut(duration: 0.3)) { faded = true }
            return
        }
        faded = true
        if isBars {
            for p in points {
                withAnimation(.spring(duration: 0.5, bounce: 0.22)) { heights[p.id] = p.value }
                try? await Task.sleep(for: .milliseconds(30))
            }
            drawn = true
        } else {
            withAnimation(.easeOut(duration: 0.9)) { drawn = true }
            try? await Task.sleep(for: .milliseconds(820))
            withAnimation(.easeOut(duration: 0.4)) { filled = true }
        }
    }
}

// MARK: - Goal bars: the one bar language

/// How one bar against a target reads, in every goal chart (Steps, Water,
/// Eat): green when it met the target, white when it didn't, and a dashed
/// outline for the bar still filling in (today, this hour, this month),
/// green dashed once it has already met the target. Nothing drawn for a
/// bar still to come. Pure, for the tests.
nonisolated enum GoalBarState: Equatable, Sendable {
    case met, missed, today, todayMet, future

    static func of(met: Bool, isCurrent: Bool, isFuture: Bool = false) -> GoalBarState {
        if isFuture { return .future }
        if isCurrent { return met ? .todayMet : .today }
        return met ? .met : .missed
    }

    /// Drawn as a dashed outline rather than a solid bar.
    var isDashed: Bool { self == .today || self == .todayMet }
    /// In the goal's green.
    var isGreen: Bool { self == .met || self == .todayMet }
}

/// The look every goal chart shares. Swift Charts' closures can't read
/// these main-actor statics: copy what a chart needs into locals first.
enum GoalBars {
    /// Bars keep a 2 pt corner, like track segments.
    static let radius: CGFloat = 2
    static let met: Color = Sprint.done
    static let missed: Color = Color.white
    /// The faint dotted hairline behind the bars.
    static let grid: Color = Color.white.opacity(0.12)
    static let gridStroke = StrokeStyle(lineWidth: 0.5, lineCap: .round, dash: [1, 3])
    /// The dashed goal line.
    static let goal: Color = Color.white.opacity(0.45)
    static let goalStroke = StrokeStyle(lineWidth: 1, dash: [3, 3])
    /// Today's dashed outline.
    static let todayStroke = StrokeStyle(lineWidth: 1.25, dash: [3, 2])
    /// Bars away from the one under the finger.
    static let dimmed: Double = 0.35

    /// A solid bar's fill; a dashed bar is drawn clear here and outlined
    /// by `DashedBar`.
    static func fill(_ s: GoalBarState) -> Color {
        switch s {
        case .met: met
        case .missed: missed
        case .today, .todayMet, .future: Color.clear
        }
    }

    /// The outline colour for a dashed bar.
    static func outline(_ s: GoalBarState) -> Color {
        s.isGreen ? met : missed
    }

    /// The legend, in words: "Green met the goal · dashed is today so far".
    /// Either half can be left out: a chart with no target has no green,
    /// a page in the past has no bar filling in.
    static func legend(met: String? = "met the goal", today: String? = "today so far") -> String {
        var parts: [String] = []
        if let met { parts.append("Green \(met)") }
        if let today { parts.append(parts.isEmpty ? "Dashed is \(today)" : "dashed is \(today)") }
        return parts.joined(separator: " · ")
    }
}

/// The legend under a goal chart: a green swatch and a dashed one, with the
/// words that say what they mean, so colour is never the only key.
struct GoalBarLegend: View {
    /// Nil on a chart with no target.
    var met: String? = "met the goal"
    /// Nil when the chart has no bar still filling in.
    var today: String? = "today so far"

    var body: some View {
        HStack(spacing: 6) {
            if let met {
                RoundedRectangle(cornerRadius: GoalBars.radius, style: .continuous)
                    .fill(GoalBars.met)
                    .frame(width: 8, height: 8)
                Text("Green \(met)")
            }
            if let today {
                if met != nil { Text("·").foregroundStyle(Sprint.faint) }
                RoundedRectangle(cornerRadius: GoalBars.radius, style: .continuous)
                    .strokeBorder(GoalBars.missed, style: GoalBars.todayStroke)
                    .frame(width: 8, height: 8)
                Text(met == nil ? "Dashed is \(today)" : "dashed is \(today)")
            }
        }
        .tCap()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GoalBars.legend(met: met, today: today))
    }
}

/// The bar still filling in, as a dashed outline, laid over a Swift Chart
/// (`.chartOverlay { proxy in DashedBar(...) }`) at the place the chart
/// puts `x`, from `from` to `to` on the y scale. Never takes a touch, so
/// the chart's scrub still works through it.
struct DashedBar<X: Plottable, Y: Plottable>: View {
    let proxy: ChartProxy
    let x: X
    let from: Y
    let to: Y
    let width: CGFloat
    let color: Color
    var opacity: Double = 1

    var body: some View {
        let radius = GoalBars.radius
        let stroke = GoalBars.todayStroke
        GeometryReader { geo in
            if let plot = proxy.plotFrame,
               let px = proxy.position(forX: x),
               let y0 = proxy.position(forY: from),
               let y1 = proxy.position(forY: to) {
                let origin = geo[plot].origin
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(color, style: stroke)
                    .frame(width: width, height: max(4, abs(y1 - y0)))
                    .position(x: origin.x + px, y: origin.y + (y0 + y1) / 2)
                    .opacity(opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The finger's place on a goal chart: one selection tick each time it
/// reaches a new bar, through `Feel`, so the Haptics setting holds.
/// Returns the bar to show, or nil when the finger lifts.
nonisolated enum GoalScrub {
    /// The bar index for a raw scrub position, clamped to the bars that
    /// have happened (`last`); nil when the finger has lifted or there
    /// are none.
    static func index(_ raw: Int?, last: Int?) -> Int? {
        guard let raw, let last, (last >= 0) else { return nil }
        return min(max(0, raw), last)
    }
}

/// A week's bar still filling in, as a dashed outline over a chart whose
/// bars are binned by week (`unit: .weekOfYear`): it spans the week the
/// chart puts `date` in, `ratio` of it wide, from zero to `value`.
struct DashedWeekBar: View {
    let proxy: ChartProxy
    let date: Date
    let value: Double
    let ratio: CGFloat
    let color: Color
    var opacity: Double = 1

    var body: some View {
        let radius = GoalBars.radius
        let stroke = GoalBars.todayStroke
        let week = Calendar.current.dateInterval(of: .weekOfYear, for: date)
        GeometryReader { geo in
            if let week, let plot = proxy.plotFrame,
               let a = proxy.position(forX: week.start),
               let b = proxy.position(forX: week.end),
               let y0 = proxy.position(forY: 0.0),
               let y1 = proxy.position(forY: value) {
                let origin = geo[plot].origin
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(color, style: stroke)
                    .frame(width: max(4, abs(b - a) * ratio), height: max(4, abs(y1 - y0)))
                    .position(x: origin.x + (a + b) / 2, y: origin.y + (y0 + y1) / 2)
                    .opacity(opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
