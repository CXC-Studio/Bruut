import Charts
import Observation
import SwiftUI
import UIKit

// The Steps chart: Day / Week / Month / Year bars from Apple Health, with a
// scrub that rewrites the readout, a tick per bar, and VoiceOver that reads
// every bar. The arithmetic is in StepBuckets; this file is the view.

// MARK: - What the chart draws from

/// Every day the chart can show, judged against its goal, rebuilt when
/// Health or the Steps store change, not on every frame of a scrub.
@Observable
final class StepChartModel {
    private(set) var days: [Date: StepDayValue] = [:]
    private(set) var firstDay: Date?
    /// Days in a row that met their goal, today included once met.
    private(set) var streak = 0
    /// Your usual steps by this time of day, or nil without enough history.
    private(set) var usualByNow: Int?

    /// The chart's calendar: Monday-first weeks, like the streak and the log.
    var calendar: Calendar { TrainingLog.calendar }

    func rebuild(store: StepsStore, history: StepHistory) {
        let cal = calendar
        let log = store.goalLog
        let normal = StepGoal.goal(floor: store.floor, kind: .normal).goal
        var out: [Date: StepDayValue] = [:]
        // Ten years from Health, each judged against the goal kept that day,
        // or today's normal goal for days from before Bruut kept one.
        for d in history.days {
            let day = cal.startOfDay(for: d.date)
            let kept = log.isEmpty ? nil : log[store.dayKey(day)]
            out[day] = StepDayValue(date: day, steps: d.steps, goal: kept ?? normal)
        }
        // The store's ten weeks know leg days, sick days and saves.
        for d in store.history {
            let day = cal.startOfDay(for: d.date)
            out[day] = StepDayValue(date: day, steps: max(d.steps, out[day]?.steps ?? 0), goal: d.goal,
                                    excused: d.kind == .sick || d.kind == .save)
        }
        let today = cal.startOfDay(for: .now)
        if store.loaded {
            out[today] = StepDayValue(date: today, steps: store.count, goal: store.goal.goal, excused: store.sick)
        }
        days = out
        firstDay = out.keys.min()
        streak = StepBuckets.goalStreak(out, today: .now, calendar: cal)
        usualByNow = StepBuckets.usualByNow(history.recentHours, now: .now, calendar: cal)
    }
}

// MARK: - Scrub haptics

/// One soft tick each time the finger reaches a new bar, a firmer one on a
/// bar that met its goal or is the period's best. Follows the Haptics
/// setting, silent under UI tests, and never more than one tick every 45 ms,
/// so a fast swipe doesn't buzz.
enum StepScrubFeel {
    private static let soft = UISelectionFeedbackGenerator()
    private static let firm = UIImpactFeedbackGenerator(style: .rigid)
    private static var last = Date.distantPast

    static func prepare() {
        guard Feel.hapticsOn, !Motion.uiTesting else { return }
        soft.prepare()
        firm.prepare()
    }

    static func tick(strong: Bool) {
        guard Feel.hapticsOn, !Motion.uiTesting else { return }
        let now = Date.now
        guard now.timeIntervalSince(last) > 0.045 else { return }
        last = now
        if strong {
            firm.impactOccurred(intensity: 0.6)
            firm.prepare()
        } else {
            soft.selectionChanged()
            soft.prepare()
        }
    }
}

// MARK: - The chart board

/// The range control, the period's header with its arrows, the readout,
/// the bars and the period's three insights, as one board.
struct StepChartCard: View {
    let model: StepChartModel
    let store: StepsStore
    let history: StepHistory

    @AppStorage("stepChartRange") private var rangeRaw = StepRange.week.rawValue
    /// Pages back from now: 0 is this day, week, month or year.
    @State private var offset = 0
    /// The category under the finger, from Swift Charts.
    @State private var raw: String?
    /// The bar the readout shows, from the scrub or VoiceOver.
    @State private var selected: Int?
    /// An earlier day's hours, for Day paged back.
    @State private var pastHours: [Int] = []
    @State private var showSource = false
    @State private var plotWidth: CGFloat = 300
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var range: StepRange { StepRange(rawValue: rangeRaw) ?? .week }
    private var cal: Calendar { model.calendar }
    private var anchor: Date { StepBuckets.shift(.now, range, by: offset, calendar: cal) }

    private func period(_ range: StepRange, at date: Date) -> StepPeriod {
        let hours = (range == .day && offset == 0) ? store.today.hours : pastHours
        return StepBuckets.period(range, containing: date, days: model.days, hours: hours,
                                  hourTarget: StepRules.hourTarget, firstDay: model.firstDay,
                                  now: .now, calendar: cal)
    }

    var body: some View {
        let p = period(range, at: anchor)
        let previous = range == .day ? nil : period(range, at: StepBuckets.shift(anchor, range, by: -1, calendar: cal))
        let bar = selected.flatMap { i in p.bars.indices.contains(i) ? p.bars[i] : nil }
        VStack(spacing: 0) {
            BoardHeader {
                Text(title(p)).boardTag()
                    .contentTransition(.opacity)
                    .accessibilityAddTraits(.isHeader)
            } trailing: {
                HStack(spacing: Space.g1) {
                    arrow(-1, enabled: canGoBack(p))
                    arrow(1, enabled: offset < 0)
                }
            }
            VStack(alignment: .leading, spacing: Space.g3) {
                rangePicker
                readout(p, previous: previous, bar: bar)
                chart(p)
                GoalBarLegend(met: legendMet, today: p.bars.contains(where: { $0.isCurrent && !$0.isFuture }) ? legendToday : nil)
                insights(p)
                    .padding(.top, Space.g1)
                Button { Motion.perform(Motion.settle, reduceMotion: reduceMotion) { showSource.toggle() } } label: {
                    Text(showSource
                         ? "Watch \(store.today.watch.formatted()) + iPhone \(store.today.phone.formatted()) today. Apple Health counts each step once, which is why other apps can disagree. Days before Bruut kept your goal are judged against today's floor."
                         : "From Apple Health · Watch and iPhone, counted once")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Sprint.faint)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: Space.minHit, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("stepSource")
            }
            .padding(.horizontal, 14)
            .padding(.top, Space.g3)
        }
        .boardCard()
        .accessibilityIdentifier("stepHours")
        .task(id: dayKey) { await loadPastHours() }
        .onChange(of: rangeRaw) { _, _ in resetScrub() }
        .onChange(of: offset) { _, _ in resetScrub() }
        .onAppear { StepScrubFeel.prepare() }
    }

    // MARK: Header

    private func title(_ p: StepPeriod) -> String {
        let start = p.interval.start
        switch range {
        case .day:
            if offset == 0 { return "Today" }
            if offset == -1 { return "Yesterday" }
            return start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        case .week:
            if offset == 0 { return "This week" }
            if offset == -1 { return "Last week" }
            let end = cal.date(byAdding: .day, value: -1, to: p.interval.end) ?? start
            return "\(start.formatted(.dateTime.month(.abbreviated).day())) – \(end.formatted(.dateTime.month(.abbreviated).day()))"
        case .month:
            return cal.isDate(start, equalTo: .now, toGranularity: .year)
                ? start.formatted(.dateTime.month(.wide))
                : start.formatted(.dateTime.month(.abbreviated).year())
        case .year:
            return start.formatted(.dateTime.year())
        }
    }

    private func canGoBack(_ p: StepPeriod) -> Bool {
        guard let first = model.firstDay else { return false }
        return p.interval.start > first
    }

    private func arrow(_ step: Int, enabled: Bool) -> some View {
        Button {
            Motion.perform(Motion.snap, reduceMotion: reduceMotion) { offset += step }
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Color.white)
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.09), in: .circle)
                .hitArea44()
        }
        .pressFeel()
        .opacity(enabled ? 1 : 0.3)
        .disabled(!enabled)
        .accessibilityLabel(step < 0 ? "Previous \(range.rawValue.lowercased())" : "Next \(range.rawValue.lowercased())")
        .accessibilityIdentifier(step < 0 ? "stepPrev" : "stepNext")
    }

    // MARK: Range control

    /// Four equal segments on one dark track. The picked one is a light
    /// pill, not primary: picking a range isn't the screen's action.
    private var rangePicker: some View {
        SegmentedTrack(options: StepRange.allCases, selected: range, title: { $0.rawValue },
                       identifier: { "stepRange-\($0.rawValue)" }, label: "Range") { r in
            Motion.perform(Motion.snap, reduceMotion: reduceMotion) {
                rangeRaw = r.rawValue
                offset = 0
            }
        }
    }

    // MARK: Readout

    /// The period's summary, or the bar under the finger, in one fixed
    /// layout so nothing moves while scrubbing.
    private func readout(_ p: StepPeriod, previous: StepPeriod?, bar: StepBar?) -> some View {
        let value = bar?.steps ?? (range == .day ? p.total : p.average)
        return HStack(alignment: .lastTextBaseline, spacing: Space.g2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(bar.map { label($0) } ?? summaryLabel)
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(0.7)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(value.formatted())
                        .bigNumber(40, .heavy)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(range == .year && bar != nil ? "a day" : "steps")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.muted)
                }
            }
            Spacer(minLength: Space.g2)
            readoutTrailing(p, previous: previous, bar: bar)
                .padding(.bottom, 6)
        }
        .frame(minHeight: 62, alignment: .bottomLeading)
        .animation(nil, value: selected)
        .accessibilityHidden(true)
    }

    private var summaryLabel: String {
        switch range {
        case .day: offset == 0 ? "So far today" : "Total"
        case .week, .month, .year: "Average a day"
        }
    }

    @ViewBuilder
    private func readoutTrailing(_ p: StepPeriod, previous: StepPeriod?, bar: StepBar?) -> some View {
        if let bar {
            if bar.met {
                let metText: String = range == .day ? "\(StepRules.hourTarget)+" : "Goal met"
                Label(metText, systemImage: "checkmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.done)
                    .labelStyle(.titleAndIcon)
            } else if bar.isBest {
                Text("Best of the \(range.rawValue.lowercased())").font(.footnote.weight(.semibold)).foregroundStyle(Color.white)
            } else if let goal = bar.goal, (goal > 0), !bar.isFuture {
                Text("\(max(0, goal - bar.steps).formatted()) short")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
        } else if range == .day {
            Text("\(p.met) of \(p.counted) hours at \(StepRules.hourTarget)+")
                .font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                .monospacedDigit()
        } else {
            VStack(alignment: .trailing, spacing: 2) {
                if let previous, let change = StepBuckets.change(p, from: previous) {
                    HStack(spacing: 3) {
                        Image(systemName: change >= 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text("\(abs(change))% on last \(range.rawValue.lowercased())")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(change >= 0 ? Sprint.done : Sprint.muted)
                }
                Text("Total \(p.total.formatted())")
                    .font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                    .monospacedDigit()
            }
        }
    }

    /// "2 – 3 PM", "Tue, Dec 1", "October".
    private func label(_ b: StepBar) -> String {
        switch range {
        case .day: hourSpan(b)
        case .week, .month: b.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        case .year: b.start.formatted(.dateTime.month(.wide)) + " · average"
        }
    }

    /// "2 – 3 PM". The end is kept at or after the start, so the hour a
    /// clock change skips can't make an inverted range.
    private func hourSpan(_ b: StepBar) -> String {
        (b.start..<max(b.start, b.end)).formatted(.interval.hour())
    }

    /// What VoiceOver says for a bar: "Tuesday, December 1, 8,421 steps, goal met".
    private func spoken(_ b: StepBar) -> String {
        let when: String
        switch range {
        case .day: when = hourSpan(b)
        case .week, .month: when = b.start.formatted(.dateTime.weekday(.wide).month(.wide).day())
        case .year: when = b.start.formatted(.dateTime.month(.wide).year())
        }
        if b.isFuture { return "\(when), still to come" }
        let steps = range == .year ? "\(b.steps.formatted()) steps a day on average" : "\(b.steps.formatted()) steps"
        var parts = [when, steps]
        if b.met { parts.append(range == .day ? "at the hourly target" : "goal met") }
        if b.isBest { parts.append("best of the \(range.rawValue.lowercased())") }
        if b.isCurrent { parts.append(range == .day ? "this hour" : range == .year ? "this month" : "today") }
        return parts.joined(separator: ", ")
    }

    private func spokenSummary(_ p: StepPeriod) -> String {
        switch range {
        case .day: "\(p.total.formatted()) steps, \(p.met) of \(p.counted) hours at \(StepRules.hourTarget) or more"
        case .week, .month, .year: "Average \(p.average.formatted()) steps a day, total \(p.total.formatted()), goal met \(p.met) of \(p.counted) days"
        }
    }

    // MARK: Bars

    private func chart(_ p: StepPeriod) -> some View {
        // Swift Charts' closures can't read main-actor statics, so every
        // colour and label they need is captured here first. The bar
        // language is the goal charts' (`GoalBars`): green met, white not,
        // the bar still filling in dashed (drawn by the overlay).
        let fills = Dictionary(uniqueKeysWithValues: p.bars.map { ($0.index, GoalBars.fill(Self.state($0))) })
        let radius = GoalBars.radius
        let dimmed = GoalBars.dimmed
        let rule = GoalBars.goal
        let ruleStroke = GoalBars.goalStroke
        let grid = GoalBars.grid
        let gridStroke = GoalBars.gridStroke
        let faint = Sprint.faint
        let picked = selected
        let keys = p.bars.map { "\($0.index)" }
        let labels = axisLabels(p)
        let labelKeys = Array(labels.keys).sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }
        let width = barWidth(count: p.bars.count)
        let goal = p.goalLine
        // The goal is labelled on the axis, in white, where the dashed line
        // meets it; the automatic labels near it step aside.
        let goalValue = goal ?? -1
        let goalLabel = goal.map { StepAwards.compact($0) } ?? ""
        let goalMarks = goal.map { [$0] } ?? []
        let current = p.bars.first { $0.isCurrent && !$0.isFuture }
        let currentKey = current.map { "\($0.index)" }
        let currentInk = current.map { GoalBars.outline(Self.state($0)) } ?? Color.white
        let currentOpacity = (picked == nil) || (picked == current?.index) ? 1 : dimmed
        return Chart {
            ForEach(p.bars) { b in
                BarMark(x: .value("Bar", "\(b.index)"), y: .value("Steps", b.steps), width: .fixed(width))
                    .cornerRadius(min(radius, width / 2))
                    .foregroundStyle(fills[b.index] ?? Color.clear)
                    .opacity((picked == nil) || (picked == b.index) ? 1 : dimmed)
            }
            if let goal {
                RuleMark(y: .value("Goal", goal))
                    .foregroundStyle(rule)
                    .lineStyle(ruleStroke)
            }
        }
        .chartXScale(domain: keys)
        .chartXSelection(value: $raw)
        .chartOverlay { proxy in
            if let current {
                DashedBar(proxy: proxy, x: "\(current.index)", from: 0, to: current.steps, width: width,
                          color: currentInk, opacity: currentOpacity)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine(stroke: gridStroke).foregroundStyle(grid)
                AxisValueLabel {
                    if let n = v.as(Int.self), !((goalValue > 0) && (abs(n - goalValue) * 5 < goalValue)) {
                        Text(n >= 1000 ? "\(n / 1000)K" : "\(n)")
                    }
                }
                .font(.caption2).foregroundStyle(faint)
            }
            AxisMarks(position: .trailing, values: goalMarks) { _ in
                AxisValueLabel {
                    Text(goalLabel)
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Color.white)
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: labelKeys) { v in
                AxisValueLabel {
                    if let k = v.as(String.self) {
                        Text(labels[k] ?? "")
                            .foregroundStyle(k == currentKey ? Color.white : faint)
                    }
                }
                .font(.caption2.weight(.semibold))
            }
        }
        .frame(height: 150)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { w in
            plotWidth = max(120, w - 30)
        }
        .onChange(of: raw) { _, key in scrub(to: key, in: p) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steps, \(title(p))")
        .accessibilityValue(selected.flatMap { i in p.bars.indices.contains(i) ? spoken(p.bars[i]) : nil } ?? spokenSummary(p))
        .accessibilityHint("Swipe up or down to hear each bar.")
        .accessibilityAdjustableAction { direction in
            adjust(direction, in: p)
        }
        .accessibilityAction(named: "Previous \(range.rawValue.lowercased())") {
            if canGoBack(p) { offset -= 1 }
        }
        .accessibilityAction(named: "Next \(range.rawValue.lowercased())") {
            if offset < 0 { offset += 1 }
        }
    }

    /// A bar in the goal charts' language: green met, white not, the bar
    /// still filling in (this hour, today, this month) dashed.
    static func state(_ b: StepBar) -> GoalBarState {
        GoalBarState.of(met: b.met, isCurrent: b.isCurrent, isFuture: b.isFuture)
    }

    /// The legend's words for this range.
    private var legendMet: String {
        switch range {
        case .day: "hit \(StepRules.hourTarget)+ steps"
        case .week, .month: "met the goal"
        case .year: "averaged the goal"
        }
    }

    private var legendToday: String {
        switch range {
        case .day: "this hour so far"
        case .week, .month: "today so far"
        case .year: "this month so far"
        }
    }

    /// Bars a little narrower than their slot: 62% of it, at most 26 pt.
    private func barWidth(count: Int) -> CGFloat {
        guard count > 0 else { return 8 }
        return max(3, min(26, plotWidth / CGFloat(count) * 0.62))
    }

    /// The bars that get an axis label, and what it says.
    private func axisLabels(_ p: StepPeriod) -> [String: String] {
        var out: [String: String] = [:]
        for b in p.bars {
            switch range {
            case .day:
                if b.index % 6 == 0 {
                    let h = b.index
                    out["\(h)"] = h == 0 ? "12a" : h == 12 ? "12p" : h < 12 ? "\(h)a" : "\(h - 12)p"
                }
            case .week:
                out["\(b.index)"] = b.start.formatted(.dateTime.weekday(.narrow))
            case .month:
                if b.index % 7 == 0 { out["\(b.index)"] = b.start.formatted(.dateTime.day()) }
            case .year:
                out["\(b.index)"] = b.start.formatted(.dateTime.month(.narrow))
            }
        }
        return out
    }

    // MARK: Scrubbing

    /// The finger moved to `key`: show that bar, and tick once per new bar.
    /// Bars still to come are skipped; letting go brings the summary back.
    private func scrub(to key: String?, in p: StepPeriod) {
        guard let key, let i = Int(key), let last = p.lastIndex else {
            if raw == nil { selected = nil }
            return
        }
        let index = min(i, last)
        guard index != selected, p.bars.indices.contains(index) else { return }
        selected = index
        let b = p.bars[index]
        StepScrubFeel.tick(strong: b.met || b.isBest)
    }

    /// VoiceOver's swipe up and down: the next or previous bar, spoken.
    private func adjust(_ direction: AccessibilityAdjustmentDirection, in p: StepPeriod) {
        guard let last = p.lastIndex else { return }
        switch direction {
        case .increment:
            selected = min(last, (selected ?? -1) + 1)
        case .decrement:
            selected = max(0, (selected ?? (last + 1)) - 1)
        @unknown default:
            break
        }
    }

    private func resetScrub() {
        raw = nil
        selected = nil
    }

    // MARK: Day paged back

    private var dayKey: String {
        range == .day && offset < 0 ? "\(Int(anchor.timeIntervalSince1970 / 3600))" : "live"
    }

    private func loadPastHours() async {
        guard range == .day, offset < 0 else {
            pastHours = []
            return
        }
        pastHours = await history.hours(on: anchor)
    }

    // MARK: Insights

    /// Best this period, the average a day, and the goal streak, as three
    /// small numbers over a hairline.
    private func insights(_ p: StepPeriod) -> some View {
        let best = p.best
        let bestValue = best.map { StepAwards.compact($0.steps) } ?? "–"
        let bestLabel: String
        let bestWhen: String
        switch range {
        case .day:
            bestLabel = "Best hour"
            bestWhen = best.map { $0.start.formatted(.dateTime.hour()) } ?? "No steps yet"
        case .week, .month:
            bestLabel = "Best day"
            bestWhen = best.map { $0.start.formatted(.dateTime.weekday(.abbreviated).day()) } ?? "No steps yet"
        case .year:
            bestLabel = "Best month"
            bestWhen = best.map { $0.start.formatted(.dateTime.month(.abbreviated)) + " · a day" } ?? "No steps yet"
        }
        let middle: (String, String, String) = range == .day
            ? ("\(p.met)", "Hours \(StepRules.hourTarget)+", "of \(p.counted) so far")
            : (p.counted > 0 ? "\(p.met)/\(p.counted)" : "–", "Goal days", p.counted > 0 ? "met this \(range.rawValue.lowercased())" : "no history")
        return VStack(spacing: Space.g3) {
            BoardRule()
            HStack(alignment: .center, spacing: 0) {
                insight(bestValue, bestLabel, bestWhen)
                divider
                insight(middle.0, middle.1, middle.2)
                divider
                insight("\(model.streak)", "Streak", model.streak == 1 ? "day on goal" : "days on goal",
                        tint: model.streak > 0 ? Sprint.done : Color.white)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var divider: some View {
        Rectangle().fill(BoardPalette.rule).frame(width: 0.5, height: 34)
            .padding(.top, 2)
    }

    /// One insight, centred in its column like every stat grid (`StatCell`).
    private func insight(_ value: String, _ label: String, _ sub: String, tint: Color = .white) -> some View {
        StatCell(label: label, value: value, sub: sub, valueSize: 22, tint: tint, subTint: Sprint.faint,
                 labelSize: 9.5, inset: Space.g2)
    }
}
