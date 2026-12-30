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

/// The last seven days against the goal (b-pages.js P_WATER): the average
/// of the full days, the day under the finger or the most you drank, and a
/// bar a day (green at the goal, blue under it) with the goal dashed,
/// scrubbed with a finger like the Steps chart.
struct WaterWeekBoard: View {
    let water: WaterStore
    var m: BruutMetrics = .phone

    @State private var picked: Int?
    @State private var selected: Int?
    @State private var plotWidth: CGFloat = 300

    var body: some View {
        let days = water.days(7)
        let goal = water.goalMilliliters
        let full = days.filter { !water.isToday($0.day) && $0.milliliters > 0 }
        let met = full.filter { water.unit.reached($0.milliliters, goal: goal) }.count
        let average: Double? = full.isEmpty ? nil : full.reduce(0) { $0 + $1.milliliters } / Double(full.count)
        let most = full.max { $0.milliliters < $1.milliliters }
        PrgCard(m: m, bottom: m.pad - 1) {
            PrgCardLabel(label: "Last 7 days", note: water.hasGoal && !full.isEmpty ? "\(met) of \(full.count) at goal" : nil)
            PrgNumberRow(value: average.map { water.number($0) } ?? "–", unit: "\(water.unit.label) a day", size: m.tileNumber)
            PrgCaption(readout(days, most: most, goal: goal))
            chart(days, goal: goal)
                .frame(height: m.small ? 84 : 96)
                .padding(.top, 14)
        }
    }

    private func dayName(_ day: Date) -> String {
        water.isToday(day) ? "Today" : day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// "Tue, Dec 8 · 64 oz · goal met", "Most Tue, Dec 8 · 80 oz".
    private func readout(_ days: [WaterDay], most: WaterDay?, goal: Double) -> Text {
        if let selected, days.indices.contains(selected) {
            let day = days[selected]
            let name = Text(dayName(day.day)).foregroundStyle(BruutColor.text)
            guard day.milliliters > 0 else { return Text("\(name) · nothing logged") }
            guard water.hasGoal else { return Text("\(name) · \(water.format(day.milliliters))") }
            if water.unit.reached(day.milliliters, goal: goal) {
                return Text("\(name) · \(water.format(day.milliliters)) · \(Text("goal met").foregroundStyle(BruutColor.green))")
            }
            let gap = water.format(goal - day.milliliters)
            return Text("\(name) · \(water.format(day.milliliters)) · \(gap) \(water.isToday(day.day) ? "to go" : "short")")
        }
        if let most {
            return Text("Most \(Text(dayName(most.day)).foregroundStyle(BruutColor.text)) · \(water.format(most.milliliters))")
        }
        return Text("Your average shows tomorrow")
    }

    private func state(_ day: WaterDay, goal: Double) -> GoalBarState {
        GoalBarState.of(met: water.unit.reached(day.milliliters, goal: goal), isCurrent: water.isToday(day.day))
    }

    private func chart(_ days: [WaterDay], goal: Double) -> some View {
        // Swift Charts' closures get locals, never main-actor statics.
        let fills: [Color] = days.map { goal > 0 && water.unit.reached($0.milliliters, goal: goal) ? BruutColor.green : BruutColor.blue }
        let values = days.map(\.milliliters)
        let todayIndex = days.firstIndex { water.isToday($0.day) }
        let letters = days.map { $0.day.formatted(.dateTime.weekday(.narrow)) }
        let radius = GoalBars.radius
        let dimmed = GoalBars.dimmed
        let rule = GoalBars.goal
        let ruleStroke = GoalBars.goalStroke
        let grid = GoalBars.grid
        let gridStroke = GoalBars.gridStroke
        let faint = BruutColor.grey2
        let todayLetter = BruutColor.redText
        let chosen = selected
        let top = max(goal * 1.15, (values.max() ?? 0) * 1.08, 1)
        let width = max(4, min(26, plotWidth / 7 * 0.56))
        return Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { i, ml in
                BarMark(x: .value("Day", i), yStart: .value("Floor", 0.0), yEnd: .value("Water", ml), width: .fixed(width))
                    .cornerRadius(radius)
                    .foregroundStyle(fills[i])
                    .opacity((chosen == nil) || (chosen == i) ? 1 : dimmed)
            }
            if goal > 0 {
                RuleMark(y: .value("Goal", goal))
                    .foregroundStyle(rule)
                    .lineStyle(ruleStroke)
            }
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
                        Text(letters[i]).foregroundStyle(i == todayIndex ? todayLetter : faint)
                    }
                }
                .font(.caption2.weight(.semibold))
            }
        }
        .chartXSelection(value: $picked)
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
        // The numbers on the card: finished days with a drink in them.
        let full = days.filter { !water.isToday($0.day) && $0.milliliters > 0 }
        return WaterDayWords.week(met: full.filter { water.unit.reached($0.milliliters, goal: goal) }.count,
                                  milliliters: full.map(\.milliliters), goal: goal, unit: water.unit)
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
            .navigationTitle("Today’s drinks")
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
