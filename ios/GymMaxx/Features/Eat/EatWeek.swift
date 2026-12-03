import Charts
import HealthKit
import Observation
import SwiftUI

// Eat's last seven days: calories eaten each day against the target, read
// from Apple Health (what other food apps saved there; Bruut keeps no food
// log of its own), as a chart that diverges around the goal line and a
// row a day. Read only: nothing here logs food.

// MARK: - A day of food

/// One day: what Health has eaten and the active energy burnt.
nonisolated struct EatDay: Identifiable, Hashable, Sendable {
    /// The start of the day.
    let date: Date
    let eaten: Int
    /// Active energy from Health; 0 when it has none.
    var active = 0
    var isToday = false
    var id: Date { date }
}

/// The arithmetic and the words for a day against the target. Pure, for
/// the tests.
nonisolated enum EatDayWords {
    /// Under this a past day reads as not logged rather than a fast, the
    /// floor `BodyNumbers` uses for its average.
    static let loggedFloor = 400
    /// Within this share of the target either way is on target.
    static let band = 0.10

    /// The day has enough food in Health to judge it. Today always does,
    /// once anything is counted.
    static func logged(_ day: EatDay) -> Bool {
        day.isToday ? day.eaten > 0 : day.eaten >= loggedFloor
    }

    /// Eaten minus the target: above zero over, below under.
    static func delta(_ day: EatDay, target: Int) -> Int { day.eaten - target }

    /// Within 10% of the target either way.
    static func onTarget(_ day: EatDay, target: Int) -> Bool {
        guard target > 0, logged(day) else { return false }
        return Double(abs(delta(day, target: target))) <= Double(target) * band
    }

    /// The bar's look: green on target, white off it, today dashed.
    static func bar(_ day: EatDay, target: Int) -> GoalBarState {
        guard logged(day) else { return .future }
        return GoalBarState.of(met: onTarget(day, target: target), isCurrent: day.isToday)
    }

    nonisolated struct Row: Equatable, Sendable {
        let state: String
        let tone: DateStackTone
        let detail: String
    }

    /// - on target, green: "On target", "2,610 eaten · 520 active"
    /// - today under it: "1,200 left", white: "1,480 eaten so far · 482 active"
    /// - an earlier day under it: "450 under", white
    /// - over it: "320 over", white
    /// - an earlier day with too little to judge: "Not logged", steel
    static func row(_ day: EatDay, target: Int, locale: Locale = .autoupdatingCurrent) -> Row {
        func n(_ v: Int) -> String { v.formatted(.number.grouping(.automatic).locale(locale)) }
        var parts = [day.isToday ? "\(n(day.eaten)) eaten so far" : "\(n(day.eaten)) eaten"]
        if day.active > 0 { parts.append("\(n(day.active)) active") }
        let detail = parts.joined(separator: " · ")
        guard logged(day) else {
            if day.isToday {
                return Row(state: "\(n(target)) left", tone: .open, detail: "Nothing counted yet")
            }
            return Row(state: "Not logged", tone: .rest, detail: "Target \(n(target))")
        }
        if onTarget(day, target: target) {
            return Row(state: "On target", tone: .met, detail: detail)
        }
        let d = delta(day, target: target)
        if d > 0 { return Row(state: "\(n(d)) over", tone: .open, detail: detail) }
        return Row(state: day.isToday ? "\(n(-d)) left" : "\(n(-d)) under", tone: .open, detail: detail)
    }

    /// The y axis's reach either side of the goal line: the biggest gap,
    /// with room, and never less than the on-target band twice over.
    static func reach(_ days: [EatDay], target: Int) -> Int {
        let gaps = days.filter(logged).map { abs(delta($0, target: target)) }
        let floor = max(100, Int(Double(target) * band * 2))
        return max(floor, Int(Double(gaps.max() ?? 0) * 1.15))
    }

    /// "+400", "−400", "Goal".
    static func axis(_ v: Int) -> String {
        if v == 0 { return "Goal" }
        return v > 0 ? "+\(v)" : "−\(-v)"
    }
}

// MARK: - Reading Health

/// The last seven days of food and active energy from Apple Health,
/// today last. Today's eaten is set by the caller from `FoodToday`, so the
/// week and the Today board always agree.
@Observable
final class EatHistory {
    static let shared = EatHistory()

    /// Oldest first, today last.
    private(set) var days: [EatDay] = []
    private(set) var loaded = false
    @ObservationIgnored private var loadedAt: Date?

    func load(force: Bool = false) async {
        if !force, let at = loadedAt, Date.now.timeIntervalSince(at) < 600 { return }
        loadedAt = .now
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let dates = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        if Motion.uiTesting {
            // The screenshot walk's week, ending on the mockup's today.
            let eaten = [2_610, 2_940, 2_380, 2_700, 3_120, 0, Mock.eaten]
            let active = [520, 610, 450, 700, 380, 300, Mock.burned]
            days = dates.enumerated().map { i, d in
                EatDay(date: d, eaten: eaten[i], active: active[i], isToday: i == dates.count - 1)
            }
            loaded = true
            return
        }
        guard HKHealthStore.isHealthDataAvailable(), let from = dates.first else {
            loaded = true
            return
        }
        let store = HKHealthStore()
        let eaten = (try? await Self.daily(store, HKQuantityType(.dietaryEnergyConsumed), from: from)) ?? [:]
        let active = (try? await Self.daily(store, HKQuantityType(.activeEnergyBurned), from: from)) ?? [:]
        days = dates.map { d in
            EatDay(date: d, eaten: Int((eaten[d] ?? 0).rounded()), active: Int((active[d] ?? 0).rounded()),
                   isToday: d == today)
        }
        loaded = true
    }

    /// One kcal sum a day, keyed by the start of the day.
    private static func daily(_ store: HKHealthStore, _ type: HKQuantityType, from: Date) async throws -> [Date: Double] {
        let cal = Calendar.current
        let range = HKQuery.predicateForSamples(withStart: from, end: .now)
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: range),
            options: .cumulativeSum, anchorDate: from, intervalComponents: DateComponents(day: 1))
        let collection = try await query.result(for: store)
        var out: [Date: Double] = [:]
        collection.enumerateStatistics(from: from, to: .now) { stats, _ in
            if let v = stats.sumQuantity()?.doubleValue(for: .kilocalorie()) {
                out[cal.startOfDay(for: stats.startDate)] = v
            }
        }
        return out
    }
}

// MARK: - The board

/// The week on one board: the gap to the target each day as a bar from
/// the goal line (up over, down under; green on target, white off it,
/// today dashed), scrubbed with a finger like Steps and Water (a tick per
/// bar, the header reads the day), the legend in words, then a row a day,
/// newest first. Every day is judged against today's target, which the
/// footnote says, since Bruut keeps no record of earlier targets.
struct EatWeekBoard: View {
    /// Oldest first, today last, today's eaten already from `FoodToday`.
    let days: [EatDay]
    let target: Int

    @State private var picked: Int?
    @State private var selected: Int?
    @State private var plotWidth: CGFloat = 300

    private var judged: [EatDay] { days.filter { !$0.isToday && EatDayWords.logged($0) } }

    var body: some View {
        VStack(spacing: 0) {
            BoardHeader {
                Text("Last 7 days").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                Text(readout)
                    .boardTag(14)
                    .foregroundStyle(selected == nil ? Sprint.muted : Color.white)
                    .lineLimit(1)
            }
            VStack(alignment: .leading, spacing: Space.g2) {
                EatWeekChart(days: days, target: target, plotWidth: $plotWidth, picked: $picked, selected: $selected)
                    .frame(height: 120)
                GoalBarLegend(met: "is on target", today: (days.last.map(EatDayWords.logged) ?? false) ? "today so far" : nil)
                Text("Each day against today's target of \(target.grouped) kcal. Up is over, down is under.")
                    .tCap()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            BoardRule()
            ForEach(Array(days.reversed().enumerated()), id: \.element.id) { i, day in
                let words = EatDayWords.row(day, target: target)
                DateStack(date: day.date, state: words.state, tone: words.tone, detail: words.detail,
                          divider: i < days.count - 1, isToday: day.isToday)
            }
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("eatWeek")
    }

    /// The day under the finger, or how many days were on target.
    private var readout: String {
        if let selected, days.indices.contains(selected) {
            let day = days[selected]
            let name = day.isToday ? "Today" : day.date.formatted(.dateTime.weekday(.abbreviated))
            return "\(name) · " + EatDayWords.row(day, target: target).state
        }
        let on = judged.filter { EatDayWords.onTarget($0, target: target) }.count
        return judged.isEmpty ? "Nothing logged" : "\(on) of \(judged.count) on target"
    }
}

/// The bars, from the goal line: each day's eaten minus the target.
private struct EatWeekChart: View {
    let days: [EatDay]
    let target: Int
    @Binding var plotWidth: CGFloat
    @Binding var picked: Int?
    @Binding var selected: Int?

    var body: some View {
        // Swift Charts' closures get locals, never main-actor statics.
        let states = days.map { EatDayWords.bar($0, target: target) }
        let fills = states.map { GoalBars.fill($0) }
        let deltas = days.map { Double(EatDayWords.delta($0, target: target)) }
        let shown = days.map(EatDayWords.logged)
        let todayIndex = days.indices.last.flatMap { days[$0].isToday && shown[$0] ? $0 : nil }
        let todayInk = todayIndex.map { GoalBars.outline(states[$0]) } ?? Color.white
        let letters = days.map { $0.date.formatted(.dateTime.weekday(.narrow)) }
        let reach = Double(EatDayWords.reach(days, target: target))
        let radius = GoalBars.radius
        let dimmed = GoalBars.dimmed
        let rule = GoalBars.goal
        let ruleStroke = GoalBars.goalStroke
        let grid = GoalBars.grid
        let gridStroke = GoalBars.gridStroke
        let faint = Sprint.faint
        let chosen = selected
        let width = max(4, min(26, plotWidth / 7 * 0.56))
        let todayOpacity = (chosen == nil) || (chosen == todayIndex) ? 1 : dimmed
        Chart {
            ForEach(Array(deltas.enumerated()), id: \.offset) { i, d in
                if shown[i] {
                    BarMark(x: .value("Day", i), yStart: .value("Goal", 0.0), yEnd: .value("Gap", d), width: .fixed(width))
                        .cornerRadius(radius)
                        .foregroundStyle(fills[i])
                        .opacity((chosen == nil) || (chosen == i) ? 1 : dimmed)
                }
            }
            RuleMark(y: .value("Goal", 0.0))
                .foregroundStyle(rule)
                .lineStyle(ruleStroke)
        }
        .chartXScale(domain: -0.5...6.5)
        .chartYScale(domain: -reach...reach)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [-reach / 2, 0, reach / 2]) { v in
                AxisGridLine(stroke: gridStroke).foregroundStyle(grid)
                AxisValueLabel {
                    if let n = v.as(Double.self) { Text(EatDayWords.axis(Int(n.rounded()))) }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(faint)
            }
        }
        .chartXAxis {
            AxisMarks(values: Array(0..<days.count)) { v in
                AxisValueLabel(centered: true) {
                    if let i = v.as(Int.self), letters.indices.contains(i) {
                        Text(letters[i]).foregroundStyle(i == todayIndex ? Color.white : faint)
                    }
                }
                .font(.caption2.weight(.semibold))
            }
        }
        .chartXSelection(value: $picked)
        .chartOverlay { proxy in
            if let todayIndex {
                DashedBar(proxy: proxy, x: todayIndex, from: 0.0, to: deltas[todayIndex], width: width,
                          color: todayInk, opacity: todayOpacity)
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { w in
            plotWidth = max(120, w - 40)
        }
        .onChange(of: picked) { _, raw in scrub(raw) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calories against your target, last 7 days")
        .accessibilityValue(spokenValue)
        .accessibilityHint("Swipe up or down to hear each day.")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: selected = min(days.count - 1, (selected ?? -1) + 1)
            case .decrement: selected = max(0, (selected ?? days.count) - 1)
            @unknown default: break
            }
        }
    }

    /// The finger moved: show that day, one tick per new day.
    private func scrub(_ raw: Int?) {
        guard let i = GoalScrub.index(raw, last: days.count - 1) else {
            selected = nil
            return
        }
        guard i != selected else { return }
        selected = i
        Feel.selection()
    }

    private var spokenValue: String {
        if let selected, days.indices.contains(selected) {
            let day = days[selected]
            let words = EatDayWords.row(day, target: target)
            return DateStackText.spoken(date: day.date, state: words.state, detail: words.detail,
                                        isToday: day.isToday, calendar: .current)
        }
        let judged = days.filter { !$0.isToday && EatDayWords.logged($0) }
        let on = judged.filter { EatDayWords.onTarget($0, target: target) }.count
        return "\(on) of \(judged.count) logged days on target"
    }
}
