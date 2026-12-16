import Charts
import SwiftUI

// MARK: - Today by hour

/// Twenty-four slim bars, one per hour of today, real data, in the goal
/// charts' language (`GoalBars`): white bars on faint slots, the hour now
/// a dashed outline because it's still filling in. An hour has no target,
/// so nothing here is green. Drag a finger across to read an hour: one
/// soft selection tick per bar, the app's chart scrub (`chartXSelection`
/// and `Feel.selection()`). Swift Charts builds the Audio Graph for
/// VoiceOver.
struct WaterHourStrip: View {
    /// Millilitres per hour, 0 to 23.
    let hours: [Double]
    /// The hour now, for the dashed bar; nil on another day.
    let current: Int?
    @Binding var selected: Int?
    /// The bars' colour: white in the goal charts, blue on Water's page.
    var tint: Color? = nil

    @State private var picked: Int?
    @State private var plotWidth: CGFloat = 300

    private var peak: Double { max(hours.max() ?? 0, 1) }

    var body: some View {
        // Swift Charts' closures get locals, never main-actor statics.
        let radius = GoalBars.radius
        let bar = tint ?? GoalBars.missed
        // The empty hour slots: faint white, or the tint's own faint wash
        // on Water's page, fainter still for hours to come.
        let slot: Color = tint ?? Color.white
        let slotOn: Double = tint == nil ? 0.04 : 0.09
        let slotLater: Double = tint == nil ? 0.04 : 0.035
        let slotChosen: Double = tint == nil ? 0.12 : 0.2
        let dimmed = GoalBars.dimmed
        let faint = Sprint.faint
        let chosen = selected
        let now = current
        let slotOpacity: (Int) -> Double = { h in
            if h == chosen { return slotChosen }
            if let n = now, h > n { return slotLater }
            return slotOn
        }
        let top = peak
        let width = max(2, plotWidth / 24 * 0.6)
        let nowValue = now.map { hours.indices.contains($0) ? hours[$0] : 0 } ?? 0
        Chart {
            ForEach(0..<24, id: \.self) { h in
                // The slot, so an empty hour still reads as a place.
                BarMark(x: .value("Hour", h), yStart: .value("Floor", 0), yEnd: .value("Top", top), width: .fixed(width))
                    .foregroundStyle(slot.opacity(slotOpacity(h)))
                    .cornerRadius(radius)
                if hours[h] > 0 {
                    BarMark(x: .value("Hour", h), yStart: .value("Floor", 0), yEnd: .value("Water", hours[h]), width: .fixed(width))
                        .foregroundStyle(h == now ? Color.clear : bar)
                        .opacity((chosen == nil) || (chosen == h) ? 1 : dimmed)
                        .cornerRadius(radius)
                }
            }
        }
        .chartXScale(domain: -0.5...23.5)
        .chartYScale(domain: 0...top)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                // Under its own hour, not halfway to the next tick.
                AxisValueLabel(centered: false, anchor: .top) {
                    if let h = value.as(Int.self) { Text(Self.label(h)) }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(faint)
            }
        }
        .chartXSelection(value: $picked)
        .chartOverlay { proxy in
            if let now, (nowValue > 0) {
                DashedBar(proxy: proxy, x: now, from: 0.0, to: nowValue, width: width, color: bar,
                          opacity: (chosen == nil) || (chosen == now) ? 1 : dimmed)
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { w in
            plotWidth = max(120, w)
        }
        .onChange(of: picked) { _, hour in
            guard let hour else {
                selected = nil
                return
            }
            let h = min(23, max(0, hour))
            if h != selected {
                selected = h
                Feel.selection()
            }
        }
        .accessibilityLabel("Water by hour today")
    }

    /// "12A", "6A", "12P", "6P", "11P".
    static func label(_ hour: Int) -> String {
        let h = hour % 12 == 0 ? 12 : hour % 12
        return "\(h)\(hour < 12 ? "A" : "P")"
    }
}

// MARK: - The last seven days

/// The last seven days against the goal: a bar a day in the goal charts'
/// language (green met, white short, today dashed, the goal a dashed
/// line), scrubbed with a finger like the Steps chart (a tick per bar,
/// the header reads the day), then the same days as rows, newest first,
/// each a `DateStack`: "Goal met" in green, "36 oz short" in white,
/// "Nothing logged" in steel, and the amount and drinks under it.
struct WaterWeekBoard: View {
    let water: WaterStore

    @State private var picked: Int?
    @State private var selected: Int?
    @State private var plotWidth: CGFloat = 300

    var body: some View {
        let days = water.days(7)
        let goal = water.goalMilliliters
        let met = days.filter { WaterDayWords.met($0.milliliters, goal: goal) }.count
        VStack(spacing: 0) {
            BoardHeader {
                Text("Last 7 days").boardTag()
            } trailing: {
                Text(water.hasGoal ? readout(days, met: met) : "Water log")
                    .boardTag(14)
                    .foregroundStyle(selected == nil ? BruutColor.grey1 : Color.white)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            if water.hasGoal {
                VStack(alignment: .leading, spacing: Space.g2) {
                    chart(days, goal: goal)
                        .frame(height: 96)
                    GoalBarLegend(today: (days.last?.milliliters ?? 0) > 0 ? "today so far" : nil)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g3)
            }
            BoardRule()
            ForEach(Array(days.reversed().enumerated()), id: \.element.id) { i, day in
                row(day, goal: goal, last: i == days.count - 1)
            }
        }
        .boardCard()
    }

    /// The day under the finger, or how many days met the goal.
    private func readout(_ days: [WaterDay], met: Int) -> String {
        guard let selected, days.indices.contains(selected) else { return "\(met) of 7 at goal" }
        let day = days[selected]
        let name = water.isToday(day.day) ? "Today" : day.day.formatted(.dateTime.weekday(.abbreviated))
        return "\(name) · " + water.format(day.milliliters)
    }

    private func row(_ day: WaterDay, goal: Double, last: Bool) -> some View {
        let isToday = water.isToday(day.day)
        let words = WaterDayWords.row(milliliters: day.milliliters, drinks: day.entries.count, goal: goal,
                                      unit: water.unit, isToday: isToday)
        let spoken = DateStackText.spoken(date: day.day, state: words.spokenState, detail: words.spokenDetail,
                                          isToday: isToday, calendar: water.calendar)
        return DateStack(date: day.day, state: words.state, tone: words.tone, detail: words.detail,
                         divider: !last, isToday: isToday, calendar: water.calendar, spoken: spoken)
    }

    private func state(_ day: WaterDay, goal: Double) -> GoalBarState {
        GoalBarState.of(met: WaterDayWords.met(day.milliliters, goal: goal), isCurrent: water.isToday(day.day))
    }

    private func chart(_ days: [WaterDay], goal: Double) -> some View {
        // Swift Charts' closures get locals, never main-actor statics.
        let fills = days.map { GoalBars.fill(state($0, goal: goal)) }
        let values = days.map(\.milliliters)
        let todayIndex = days.firstIndex { water.isToday($0.day) }
        let todayInk = todayIndex.map { GoalBars.outline(state(days[$0], goal: goal)) } ?? Color.white
        let letters = days.map { $0.day.formatted(.dateTime.weekday(.narrow)) }
        let radius = GoalBars.radius
        let dimmed = GoalBars.dimmed
        let rule = GoalBars.goal
        let ruleStroke = GoalBars.goalStroke
        let grid = GoalBars.grid
        let gridStroke = GoalBars.gridStroke
        let faint = Sprint.faint
        let chosen = selected
        let top = max(goal * 1.15, (values.max() ?? 0) * 1.08)
        let width = max(4, min(26, plotWidth / 7 * 0.56))
        return Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { i, ml in
                BarMark(x: .value("Day", i), yStart: .value("Floor", 0.0), yEnd: .value("Water", ml), width: .fixed(width))
                    .cornerRadius(radius)
                    .foregroundStyle(fills[i])
                    .opacity((chosen == nil) || (chosen == i) ? 1 : dimmed)
            }
            RuleMark(y: .value("Goal", goal))
                .foregroundStyle(rule)
                .lineStyle(ruleStroke)
        }
        .chartXScale(domain: -0.5...6.5)
        .chartYScale(domain: 0...top)
        .chartYAxis {
            AxisMarks(values: [goal / 2, goal]) { _ in
                AxisGridLine(stroke: gridStroke).foregroundStyle(grid)
            }
        }
        .chartXAxis {
            AxisMarks(values: Array(0..<7)) { v in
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
            if let todayIndex, (values[todayIndex] > 0) {
                DashedBar(proxy: proxy, x: todayIndex, from: 0.0, to: values[todayIndex], width: width,
                          color: todayInk, opacity: (chosen == nil) || (chosen == todayIndex) ? 1 : dimmed)
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { w in
            plotWidth = max(120, w)
        }
        .onChange(of: picked) { _, raw in
            let i = GoalScrub.index(raw, last: days.count - 1)
            guard let i else {
                selected = nil
                return
            }
            if i != selected {
                selected = i
                Feel.selection()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last 7 days")
        .accessibilityValue(spokenValue(days, goal: goal))
        .accessibilityHint("Swipe up or down to hear each day.")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: selected = min(days.count - 1, (selected ?? -1) + 1)
            case .decrement: selected = max(0, (selected ?? days.count) - 1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("waterWeek")
    }

    /// The day VoiceOver is on, or the whole week.
    private func spokenValue(_ days: [WaterDay], goal: Double) -> String {
        if let selected, days.indices.contains(selected) {
            let day = days[selected]
            let isToday = water.isToday(day.day)
            let words = WaterDayWords.row(milliliters: day.milliliters, drinks: day.entries.count, goal: goal,
                                          unit: water.unit, isToday: isToday)
            return DateStackText.spoken(date: day.day, state: words.spokenState, detail: words.spokenDetail,
                                        isToday: isToday, calendar: water.calendar)
        }
        let met = days.filter { WaterDayWords.met($0.milliliters, goal: goal) }.count
        return "\(met) of \(days.count) days at the goal of \(water.unit.spoken(goal))"
    }
}

// MARK: - All of today's drinks

/// Every drink logged today, newest first: tap one to edit it, swipe or Edit
/// to delete. Opened from the tracker's "Show all" row, so the tracker
/// itself never grows past a few rows however many drinks there are.
struct WaterDayListSheet: View {
    @State private var water = WaterStore.shared
    @State private var sheet: WaterEntrySheet.Mode?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let today = Array(water.todayEntries.reversed())
        let totals = WaterDaySummary.totals(today)
        NavigationStack {
            List {
                Section {
                    ForEach(Array(today.enumerated()), id: \.element.id) { index, entry in
                        row(entry)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) { remove(entry) } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .accessibilityAction(named: "Delete") { remove(entry) }
                            .accessibilityIdentifier("waterAllEntry-\(index)")
                    }
                    .onDelete { offsets in
                        for i in offsets where today.indices.contains(i) { remove(today[i]) }
                    }
                    .listRowBackground(Sprint.s1)
                } header: {
                    Caps(text: WaterTrackerView.summaryLine(totals, water: water))
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Sprint.bg)
            .overlay {
                if today.isEmpty {
                    Text("Nothing logged today.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(BruutColor.grey1)
                }
            }
            .navigationTitle("Today's drinks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    EditButton()
                        .disabled(today.isEmpty)
                        .accessibilityIdentifier("waterAllEdit")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("waterAllDone")
                }
            }
            .sheet(item: $sheet) { mode in
                WaterEntrySheet(mode: mode)
            }
        }
        .bruutSheet()
    }

    private func row(_ entry: WaterEntry) -> some View {
        Button { sheet = .edit(entry) } label: {
            HStack(spacing: Space.g3) {
                Text(entry.date, format: .dateTime.hour().minute())
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Spacer(minLength: Space.g2)
                Text(water.format(entry.milliliters).uppercased())
                    .font(.numeral(20))
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Space.minHit)
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.date.formatted(date: .omitted, time: .shortened)), \(water.unit.spoken(entry.milliliters))")
        .accessibilityHint("Edits this drink")
        .accessibilityAddTraits(.isButton)
    }

    private func remove(_ entry: WaterEntry) {
        _ = WaterMoments.shared.perform { water.remove(entry.id) }
    }
}
