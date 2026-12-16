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
    private(set) var targets: [Date: StepTarget] = [:]
    /// Your usual steps by this time of day, or nil without enough history.
    private(set) var usualByNow: Int?

    /// The chart's calendar: Monday-first weeks, like the streak and the log.
    var calendar: Calendar { TrainingLog.calendar }

    func rebuild(store: StepsStore, history: StepHistory) {
        let cal = calendar
        let now = HomeDemo.now
        let today = cal.startOfDay(for: now)
        targets = StepAwards.recordedDays(store.targets, through: today, calendar: cal)
        var out: [Date: StepDayValue] = [:]
        // Older readings have no implied target. Only an actual saved
        // target can support a goal comparison for that date.
        for d in history.days {
            let day = cal.startOfDay(for: d.date)
            let kept = targets[day]
            out[day] = StepDayValue(date: day, steps: d.steps, goal: kept?.goal ?? 0,
                                    excused: kept?.excused ?? false)
        }
        // The store's ten weeks know leg days, sick days and saves.
        for d in store.history {
            let day = cal.startOfDay(for: d.date)
            out[day] = StepDayValue(date: day, steps: d.steps, goal: d.goal,
                                    excused: d.kind == .sick || d.kind == .save)
        }
        if store.hasTodayReading {
            out[today] = StepDayValue(date: today, steps: store.count, goal: store.goal.goal, excused: store.sick || store.kind == .save)
        }
        if !store.hasTodayReading { out[today] = nil }
        days = out
        firstDay = out.keys.min()
        let exemptions = targets.filter { $0.value.excused }
        streak = StepBuckets.goalStreak(out, today: now, calendar: cal, exemptDates: Set(exemptions.keys))
        usualByNow = StepBuckets.usualByNow(history.recentHours, now: now, calendar: cal)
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
        guard Feel.hapticsOn, !Motion.uiTesting, !NotificationPlanner.isSuppressed else { return }
        soft.prepare()
        firm.prepare()
    }

    static func tick(strong: Bool) {
        guard Feel.hapticsOn, !Motion.uiTesting, !NotificationPlanner.isSuppressed else { return }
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

// MARK: - The chart

/// The range switch (D, W, M, Y as a white pill), the period's caps and,
/// for a week or longer, its average a day with one sentence; then the
/// bars to drag along with a callout over the one under the finger, and
/// three insights over a hairline: the best, the streak, and the newest
/// awards.
struct StepChartCard: View {
    let model: StepChartModel
    let store: StepsStore
    let history: StepHistory
    /// Compute these in the parent. Scrubbing a bar must not scan years of daily goals.
    let awards: [StepAward]
    @Environment(\.dynamicTypeSize) private var typeSize

    @AppStorage("stepChartRange") private var rangeRaw = StepRange.day.rawValue
    /// Pages back from now: 0 is this day, week, month or year.
    @State private var offset = 0
    /// The category under the finger, from Swift Charts.
    @State private var raw: String?
    /// The bar the callout shows, from the scrub or VoiceOver.
    @State private var selected: Int?
    /// An earlier day's hours, for Day paged back.
    @State private var pastHours: [Int] = []
    @State private var pastHoursKey = ""
    @State private var plotWidth: CGFloat = 300
    @State private var open: BadgeInfo?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var range: StepRange { StepRange(rawValue: rangeRaw) ?? .day }
    private var cal: Calendar { model.calendar }
    private var anchor: Date { StepBuckets.shift(HomeDemo.now, range, by: offset, calendar: cal) }

    private func period(_ range: StepRange, at date: Date) -> StepPeriod {
        let hours = offset == 0 ? (store.hasTodayReading ? store.today.hours : [])
            : (pastHoursKey == dayKey ? pastHours : [])
        let mask = offset == 0 ? store.today.hourMask : history.hourMask(on: date)
        return StepBuckets.period(range, containing: date, days: model.days, hours: hours, hourMask: mask,
                                  hourTarget: StepRules.hourTarget, firstDay: model.firstDay,
                                  now: HomeDemo.now, calendar: cal)
    }

    var body: some View {
        let p = period(range, at: anchor)
        let previous = range == .day ? nil : period(range, at: StepBuckets.shift(anchor, range, by: -1, calendar: cal))
        VStack(alignment: .leading, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: Space.g2) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Space.g1) {
                        ViewThatFits(in: .horizontal) {
                            Caps(text: title(p)).fixedSize()
                            Caps(text: range == .day ? "By hour" : "A day").fixedSize()
                        }
                            .contentTransition(.opacity)
                            .accessibilityAddTraits(.isHeader)
                        if canGoBack(p) || offset < 0 {
                            arrow(-1, enabled: canGoBack(p))
                            arrow(1, enabled: offset < 0)
                        }
                    }
                    if range != .day {
                        Text(p.counted > 0 ? p.average.formatted() : "–")
                            .wide(.profile)
                            .foregroundStyle(Color.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .contentTransition(.numericText())
                    }
                }
                MiniTrack(options: StepRange.allCases, selected: range, title: { String($0.rawValue.prefix(1)) },
                          identifier: { "stepRange-\($0.rawValue)" }, label: "Range", spokenTitle: { $0.rawValue }) { r in
                    Motion.perform(Motion.snap, reduceMotion: reduceMotion) {
                        rangeRaw = r.rawValue
                        offset = 0
                    }
                }
            }
            if range != .day, p.counted > 0 {
                weekLine(p, previous: previous)
                HealthFootnote(text: "\(p.total.formatted()) steps across \(p.counted) days with readings. Missing days are excluded.")
            }
            if p.counted > 0, range != .day || hasHourlyData {
                chart(p)
                if let selected, p.bars.indices.contains(selected) {
                    HealthFootnote(text: spoken(p.bars[selected]))
                }
            } else {
                HealthFootnote(text: range == .day ? "No hourly readings for this day. Try Week for daily totals."
                               : "No step readings for this period.")
            }
            insights(p)
                .padding(.top, Space.g2)
        }
        .accessibilityIdentifier("stepHours")
        .sheet(item: $open) { BadgeDetailSheet(info: $0) }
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
            if offset == 0 { return "Today by hour" }
            if offset == -1 { return "Yesterday by hour" }
            return start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        case .week:
            if offset == 0 { return "This week · a day" }
            if offset == -1 { return "Last week · a day" }
            let end = cal.date(byAdding: .day, value: -1, to: p.interval.end) ?? start
            return "\(start.formatted(.dateTime.month(.abbreviated).day())) – \(end.formatted(.dateTime.month(.abbreviated).day())) · a day"
        case .month:
            let name = cal.isDate(start, equalTo: HomeDemo.now, toGranularity: .year)
                ? start.formatted(.dateTime.month(.wide))
                : start.formatted(.dateTime.month(.abbreviated).year())
            return name + " · a day"
        case .year:
            return start.formatted(.dateTime.year()) + " · a day"
        }
    }

    /// Unknown targets never count as misses.
    private func weekLine(_ p: StepPeriod, previous: StepPeriod?) -> some View {
        let lead = Text("\(p.met) of \(p.goalDays)").foregroundStyle(Color.white).fontWeight(.heavy)
        var line = p.goalDays == 0 ? Text("No recorded goals") : Text("\(lead) goals met or excused")
        if let previous, let change = StepBuckets.change(p, from: previous) {
            let arrow = Text("\(change >= 0 ? "▲" : "▼") \(abs(change))%").foregroundStyle(change >= 0 ? Sprint.done : BruutColor.grey1)
            line = Text("\(line) · \(arrow) on last \(range.rawValue.lowercased())")
        }
        return line
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.white.opacity(0.86))
            .fixedSize(horizontal: false, vertical: true)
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
                .font(.caption2.weight(.heavy))
                .foregroundStyle(Color.white)
                .frame(width: 22, height: 22)
                .background(Sprint.s2, in: .circle)
                .hitArea44()
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.3)
        .disabled(!enabled)
        .accessibilityLabel(step < 0 ? "Previous \(range.rawValue.lowercased())" : "Next \(range.rawValue.lowercased())")
        .accessibilityIdentifier(step < 0 ? "stepPrev" : "stepNext")
    }

    // MARK: Callout words

    /// "4 – 5 PM", "Tue, Dec 1", "October".
    private func label(_ b: StepBar) -> String {
        switch range {
        case .day: hourSpan(b)
        case .week, .month: b.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        case .year: b.start.formatted(.dateTime.month(.wide)) + " · a day"
        }
    }

    /// "2 – 3 PM". The end is kept at or after the start, so the hour a
    /// clock change skips can't make an inverted range.
    private func hourSpan(_ b: StepBar) -> String {
        guard b.end > b.start else { return "Skipped hour" }
        return (b.start..<b.end).formatted(.interval.hour())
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
        guard b.hasReading else { return "\(when), no reading" }
        let steps = range == .year ? "\(b.steps.formatted()) steps a day on average" : "\(b.steps.formatted()) steps"
        var parts = [when, steps]
        if range == .week || range == .month {
            let kept = model.targets[b.start]
            if let g = b.goal, g > 0 { parts.append("goal \(g.formatted())") }
            if kept?.kind == .legDay { parts.append("after leg training") }
            if b.excused { parts.append(b.goal == 0 ? "paused" : "saved") }
            else if b.met { parts.append("goal met") }
            else if b.goal == 0 || b.goal == nil { parts.append("no recorded goal") }
        } else if b.met {
            parts.append(range == .day ? "at the hourly target" : "average reached target")
        }
        if b.isBest { parts.append("best of the \(range.rawValue.lowercased())") }
        if b.isCurrent { parts.append(range == .day ? "this hour" : range == .year ? "this month" : "today") }
        return parts.joined(separator: ", ")
    }

    private func spokenSummary(_ p: StepPeriod) -> String {
        guard p.counted > 0 else { return "No readings for this period." }
        if range != .day && p.goalDays == 0 {
            return "Average \(p.average.formatted()) steps a day, total \(p.total.formatted()). No recorded goals."
        }
        return switch range {
        case .day: "\(p.total.formatted()) steps, \(p.met) of \(p.counted) hours at \(StepRules.hourTarget) or more"
        case .week, .month, .year: "Average \(p.average.formatted()) steps a day, total \(p.total.formatted()), \(p.met) of \(p.goalDays) goals met or excused"
        }
    }

    // MARK: Bars

    private func chart(_ p: StepPeriod) -> some View {
        // Swift Charts' closures can't read main-actor statics, so every
        // colour and label they need is captured here first. By hour: white
        // at 250 or more, grey under it. By day: green met, white short.
        // The bar still filling in is dashed (drawn by the overlay).
        let day = range == .day
        let quiet = HealthLook.quietBar
        let fills = Dictionary(uniqueKeysWithValues: p.bars.map { b in
            (b.index, day ? (b.met ? Color.white : quiet) : GoalBars.fill(Self.state(b)))
        })
        let radius: CGFloat = day ? 3 : 8
        let dimmed = 0.3
        let rule: Color = Color.white.opacity(0.4)
        let ruleStroke = StrokeStyle(lineWidth: 1, dash: [3, 4])
        let faint = Sprint.faint
        let chip = Sprint.s1.opacity(0.85)
        let picked = selected
        let keys = p.bars.map { "\($0.index)" }
        let labels = axisLabels(p)
        let labelKeys = Array(labels.keys).sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }
        let width = barWidth(count: p.bars.count)
        let goal = p.goalLine
        let goalLabel = day ? "\(StepRules.hourTarget) an hour" : goal.map { StepAwards.compact($0) } ?? ""
        let current = p.bars.first { $0.isCurrent && $0.hasReading }
        let currentKey = current.map { "\($0.index)" }
        let currentInk: Color = day ? Color.white : current.map { GoalBars.outline(Self.state($0)) } ?? Color.white
        let currentOpacity = (picked == nil) || (picked == current?.index) ? 1 : dimmed
        let held = picked.flatMap { i in p.bars.indices.contains(i) ? p.bars[i] : nil }
        let heldTitle = held.map { label($0) } ?? ""
        let heldUnit = range == .year ? "a day" : "steps"
        let calloutFont: Font = .wide(.row)
        // Every bar sits in a faint slot as tall as the chart, fainter for
        // what's still to come, so an empty hour or day still reads as a place.
        let tallest = max(p.bars.map(\.steps).max() ?? 0, goal ?? 0)
        let top = max(1, Int((Double(tallest) * 1.08).rounded(.up)))
        return Chart {
            ForEach(p.bars) { b in
                BarMark(x: .value("Bar", "\(b.index)"), yStart: .value("Floor", 0), yEnd: .value("Slot", top), width: .fixed(width))
                    .cornerRadius(min(radius, width / 2))
                    .foregroundStyle(Color.white.opacity(b.isFuture ? 0.02 : 0.045))
                BarMark(x: .value("Bar", "\(b.index)"), yStart: .value("Floor", 0), yEnd: .value("Steps", b.steps), width: .fixed(width))
                    .cornerRadius(min(radius, width / 2))
                    .foregroundStyle(fills[b.index] ?? Color.clear)
                    .opacity((picked == nil) || (picked == b.index) ? 1 : dimmed)
            }
            if let goal {
                RuleMark(y: .value("Goal", goal))
                    .foregroundStyle(rule)
                    .lineStyle(ruleStroke)
                    // At the right end, on a chip of the tile's black: the
                    // early hours' bars never cover it, and a late bar under
                    // it still leaves it readable.
                    .annotation(position: .top, alignment: .trailing, spacing: 2) {
                        Text(goalLabel)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.white.opacity(0.7))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(chip, in: .capsule)
                    }
            }
            if let held {
                RuleMark(x: .value("Bar", "\(held.index)"))
                    .foregroundStyle(Color.clear)
                    .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        VStack(spacing: 0) {
                            Text(heldTitle)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.black.opacity(0.6))
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                if held.hasReading {
                                    Text(held.steps.formatted()).font(calloutFont)
                                    Text(heldUnit).font(.caption2.weight(.semibold))
                                } else {
                                    Text("No reading").font(.caption.weight(.semibold))
                                }
                            }
                            .foregroundStyle(Color.black)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white, in: .rect(cornerRadius: 10, style: .continuous))
                    }
            }
        }
        .chartXScale(domain: keys)
        .chartYScale(domain: 0...top)
        .chartXSelection(value: $raw)
        .chartOverlay { proxy in
            if let current {
                DashedBar(proxy: proxy, x: "\(current.index)", from: 0, to: current.steps, width: width,
                          color: currentInk, opacity: currentOpacity)
            }
        }
        .chartYAxis(.hidden)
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
        .frame(height: day ? 140 : 150)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { w in
            plotWidth = max(120, w)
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
                    out["\(h)"] = h == 0 ? "12 AM" : h == 12 ? "12 PM" : h < 12 ? "\(h) AM" : "\(h - 12) PM"
                } else if b.index == 23 {
                    // The day's end, under the last slot.
                    out["23"] = "12 AM"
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
    /// Bars still to come are skipped; letting go brings the chart back.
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
        guard range == .day, offset < 0 else { return "live" }
        return "\(history.version)-\(cal.startOfDay(for: anchor).timeIntervalSince1970)"
    }

    private var hasHourlyData: Bool {
        if offset == 0 { return store.hasTodayReading && store.today.hours.count == 24 }
        guard pastHoursKey == dayKey, let day = model.days[cal.startOfDay(for: anchor)] else { return false }
        return pastHours.count == 24 && (day.steps == 0 || pastHours.contains { $0 > 0 })
    }

    private func loadPastHours() async {
        pastHours = []
        pastHoursKey = ""
        guard range == .day, offset < 0 else { return }
        let key = dayKey
        let result = await history.hours(on: anchor)
        guard !Task.isCancelled, dayKey == key else { return }
        pastHours = result
        pastHoursKey = key
    }

    // MARK: Insights

    /// The best hour (or day, or month), the day streak in green, and the
    /// three newest awards as medals, over a hairline. Awards › opens All
    /// badges.
    private func insights(_ p: StepPeriod) -> some View {
        let best = p.best
        let bestValue = best.map { $0.steps.formatted() } ?? "–"
        let bestLabel: String
        let bestWhen: String
        switch range {
        case .day:
            bestLabel = "Best hour"
            bestWhen = best.map { $0.start.formatted(.dateTime.hour()) } ?? (p.counted == 0 ? "No readings" : "No steps yet")
        case .week, .month:
            bestLabel = "Best day"
            bestWhen = best.map { $0.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) } ?? (p.counted == 0 ? "No readings" : "No steps yet")
        case .year:
            bestLabel = "Best month"
            bestWhen = best.map { $0.start.formatted(.dateTime.month(.abbreviated)) + " · a day" } ?? (p.counted == 0 ? "No readings" : "No steps yet")
        }
        let infos = awards.map(\.info)
        let newest = Array(awards.filter { !$0.locked }
            .sorted { ($0.earnedOn ?? .distantPast) > ($1.earnedOn ?? .distantPast) }
            .prefix(3))
        let fresh = Date.now.addingTimeInterval(-2 * 86_400)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.g3))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.g1))
        return VStack(alignment: .leading, spacing: Space.g3) {
            TileRule()
            layout {
                insight(bestValue, "\(bestLabel)\n\(bestWhen)")
                    .frame(maxWidth: .infinity, alignment: .leading)
                insight("\(model.streak)", "Day streak\non goal", tint: model.streak > 0 ? Sprint.done : Color.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                NavigationLink(value: Route.badges) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: -8) {
                            ForEach(newest) { a in
                                let isNew = !NotificationPlanner.isSuppressed && (a.earnedOn ?? .distantPast) > fresh
                                StepMedal(award: a, size: 40)
                                    .padding(3)
                                    .overlay { if isNew { Circle().strokeBorder(Sprint.done, lineWidth: 2) } }
                            }
                        }
                        .frame(height: 46, alignment: .leading)
                        HStack(spacing: 3) {
                            Text("Awards")
                            Image(systemName: "chevron.right").imageScale(.small)
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(BruutColor.grey1)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Awards, \(infos.filter { !$0.locked }.count) of \(infos.count) earned")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("allStepAwards")
            }
        }
        .badgeMoments(infos, ready: store.loaded && history.loaded)
        .accessibilityElement(children: .contain)
    }

    /// A number in Unbounded 18 over two grey lines.
    private func insight(_ value: String, _ words: String, tint: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .wide(.figure)
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(words)
                .font(.caption.weight(.medium))
                .foregroundStyle(BruutColor.grey1)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
