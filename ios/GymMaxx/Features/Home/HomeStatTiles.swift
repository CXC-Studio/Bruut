import SwiftUI

// Home's tiles (mockups/app-v1 home.js TILE, T_STEPS, T_WATER, T_VOLUME,
// T_WEEK, T_BENCH, T_BW, LAST5), each from this phone's own numbers. A
// tile with nothing to show says so instead of drawing a sample.

/// "10k" for 10,000; the number as it is otherwise.
private func shortGoal(_ n: Int) -> String {
    n >= 1_000 && n % 1_000 == 0 ? "\(n / 1_000)k" : n.formatted()
}

/// A number with "/ goal" after it.
private struct HomeOfLine: View {
    let value: String
    let of: String?
    let size: CGFloat
    var color: Color = BruutColor.text
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            BruutNumber(value: value, size: size, color: color)
            if let of {
                Text(of)
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.grey2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }
}

// MARK: - Steps

struct HomeStepsGlance: View {
    let m: BruutMetrics
    let open: () -> Void
    @State private var steps = StepsStore.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let goal = steps.goal.goal
        let has = steps.hasTodayReading
        let count = has ? steps.count : 0
        let met = has && !NotificationPlanner.isSuppressed && steps.kind != .save && goal > 0 && count >= goal
        Button(action: open) {
            BruutTile(label: "Steps", height: m.smallTile, pad: m.pad, caption: has ? nil : Text("No reading today")) {
                if has {
                    HStack(spacing: 3) {
                        BruutGlyphView(glyph: .heart, size: 10, color: BruutColor.grey2)
                        Text("Health")
                            .font(BruutFont.text(11, .semibold, type))
                            .foregroundStyle(BruutColor.grey2)
                            .lineLimit(1)
                    }
                }
            } number: {
                if has {
                    HomeOfLine(value: count.formatted(), of: goal > 0 ? "/ " + shortGoal(goal) : nil, size: m.tileNumber)
                } else {
                    BruutNumber(value: "–", size: m.tileNumber, color: BruutColor.grey2)
                }
            } viz: {
                BruutMeter(fraction: goal > 0 ? Double(count) / Double(goal) : 0,
                           color: met ? BruutColor.green : BruutColor.text)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steps")
        .accessibilityValue(spoken(has: has, count: count, goal: goal))
        .accessibilityHint("Opens steps")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("homeSteps")
        .task {
            // Reads only: Home never asks for Health access.
            if !steps.hasTodayReading { await steps.refresh() }
        }
    }

    private func spoken(has: Bool, count: Int, goal: Int) -> String {
        guard has else { return "No step reading available today." }
        var parts = ["\(count.formatted()) steps"]
        if steps.kind == .save { parts.append("Day saved") }
        else if goal > 0 { parts.append("goal \(goal.formatted())") }
        else { parts.append("Goal paused") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Water

struct HomeWaterGlance: View {
    let m: BruutMetrics
    let open: () -> Void
    var added: (String) -> Void = { _ in }
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let amount = Int(water.unit.rounded(water.todayMilliliters))
        let goal = Int(water.unit.rounded(water.goalMilliliters))
        let unit = water.unit.label
        let segments = 8
        let filled = water.hasGoal ? min(segments, Int((water.progress * Double(segments)).rounded(.down))) : 0
        BruutTile(label: "Water", height: m.smallTile, pad: m.pad,
                  caption: water.hasGoal ? nil : Text("No goal set")) {
            EmptyView()
        } number: {
            HomeOfLine(value: amount.formatted(), of: goal > 0 ? "/ \(goal) \(unit)" : unit, size: m.tileNumber)
        } viz: {
            BruutSegments(count: segments, filled: filled, color: water.reachedGoal ? BruutColor.green : BruutColor.blue)
        }
        .overlay(alignment: .topTrailing) {
            chip.padding(.top, 8).padding(.trailing, 8)
        }
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Water")
        .accessibilityValue(water.accessibilitySummary)
        .accessibilityAction(named: "Open water") { open() }
        .accessibilityIdentifier("homeWater")
    }

    private var chip: some View {
        Button {
            let entry: WaterEntry? = moments.perform { water.addQuick() }
            if let entry { added("Added " + water.unit.drinkLabel(entry.milliliters)) }
        } label: {
            Text(water.quickAddText)
                .minimumScaleFactor(0.7)
        }
        .buttonStyle(BruutPillStyle(ink: BruutColor.blueText, fill: BruutColor.waterChip, outline: nil))
        .accessibilityLabel("Add \(water.unit.spoken(water.quickAddMilliliters, style: .preset))")
        .accessibilityIdentifier("addWater")
    }
}

// MARK: - Volume

struct HomeVolumeGlance: View {
    /// Each of the last 8 weeks' volume in the display unit, oldest first.
    let weeks: [Int]
    let now: Date
    let m: BruutMetrics

    var body: some View {
        let unit = Units.current.symbol
        let this = weeks.last ?? 0
        let before = weeks.count >= 2 ? weeks[weeks.count - 2] : 0
        let top = max(1, weeks.max() ?? 1)
        let cal = TrainingLog.calendar
        let first = cal.date(byAdding: .day, value: -7 * max(0, weeks.count - 1), to: HomeGlance.weekStart(now, calendar: cal)) ?? now
        BruutTile(label: "Volume", height: m.mediumTile, pad: m.pad,
                  caption: Text(before > 0 ? "Last week \(HomeGlance.shortVolume(before)) \(unit)" : "This week"), axis: true) {
            BruutGlyphView(glyph: .chevron, size: 10, color: BruutColor.grey2)
        } number: {
            BruutNumber(value: HomeGlance.shortVolume(this), unit: unit, size: m.tileNumber)
        } viz: {
            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(weeks.indices, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(i == weeks.count - 1 ? BruutColor.text : BruutColor.key)
                            .frame(maxWidth: .infinity)
                            .frame(height: max(3, 34 * CGFloat(weeks[i]) / CGFloat(top)))
                    }
                }
                .frame(height: 34, alignment: .bottom)
                BruutAxis(leading: first.formatted(.dateTime.month(.abbreviated).day()), trailing: "This wk")
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Volume")
        .accessibilityValue("\(this.formatted()) \(Units.current.spoken) this week" + (before > 0 ? ", \(before.formatted()) last week" : ""))
    }
}

// MARK: - This week

struct HomeWeekGlance: View {
    let week: HomeWeek
    let summary: TrainingLog.Summary
    let m: BruutMetrics

    var body: some View {
        let pips = Array(summary.weeks.suffix(10))
        let caption: Text = {
            if week.met { return Text("Target met").foregroundStyle(BruutColor.green) }
            if week.target > 0 { return Text("\(week.target - week.done) to go this week") }
            return Text(week.done == 1 ? "1 workout" : "\(week.done) workouts")
        }()
        BruutTile(label: "This week", height: m.mediumTile, pad: m.pad, caption: caption, axis: true) {
            BruutGlyphView(glyph: .chevron, size: 10, color: BruutColor.grey2)
        } number: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                BruutNumber(value: "\(week.done)", size: m.tileNumber, color: week.met ? BruutColor.green : BruutColor.text)
                if week.target > 0 {
                    BruutNumber(value: "of \(week.target)", size: m.tileNumber, color: BruutColor.grey2)
                }
            }
        } viz: {
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    ForEach(pips) { w in
                        pip(w)
                    }
                }
                .frame(height: 14)
                BruutAxis(leading: summary.streak > 0 ? "\(summary.streak)-week streak" : "\(pips.count) weeks",
                          trailing: "This wk")
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week")
        .accessibilityValue("\(week.count) workouts" + (summary.streak > 0 ? ", \(summary.streak) week streak" : ""))
    }

    @ViewBuilder
    private func pip(_ w: TrainingWeek) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        switch w.state {
        case .hit:
            shape.fill(BruutColor.green).frame(maxWidth: .infinity)
        case .frozen:
            shape.fill(BruutColor.grey3).frame(maxWidth: .infinity)
        case .missed:
            shape.fill(BruutColor.track).frame(maxWidth: .infinity)
        case .current:
            if w.target > 0, w.sessions >= w.target {
                shape.fill(BruutColor.green).frame(maxWidth: .infinity)
            } else {
                shape.strokeBorder(BruutColor.rim3, lineWidth: 1).frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - Bench, estimated max

struct HomeBenchGlance: View {
    let tile: MaxTileModel?
    /// The best estimated max after each workout with bench, oldest first.
    let points: [Double]
    let m: BruutMetrics

    var body: some View {
        let value = tile?.value
        BruutTile(label: "Bench · est. max", height: m.mediumTile, pad: m.pad,
                  caption: Text(tile?.line ?? "Log a set to see it")
                    .foregroundStyle(tile?.tone == .green ? BruutColor.green : BruutColor.grey1),
                  axis: points.count >= 2) {
            BruutGlyphView(glyph: .chevron, size: 10, color: BruutColor.grey2)
        } number: {
            if let value {
                BruutNumber(value: Units.number(value), unit: Units.current.symbol, size: m.tileNumber)
            } else {
                BruutNumber(value: "–", size: m.tileNumber, color: BruutColor.grey2)
            }
        } viz: {
            if points.count >= 2 {
                VStack(spacing: 0) {
                    BruutTrend(points: points)
                        .frame(height: 30)
                    BruutAxis(leading: "Then", trailing: "Now")
                }
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bench estimated max")
        .accessibilityValue(tile?.spoken ?? "No estimate yet")
    }

    /// The running best estimated max after each workout with the lift.
    static func points(_ sets: [LoggedSet], lift: String, limit: Int = 12) -> [Double] {
        let name = lift.lowercased()
        let mine = sets.filter { $0.lift.lowercased() == name && $0.dropOf == nil }
        let days = Dictionary(grouping: mine, by: { $0.date }).sorted { $0.key < $1.key }
        var best = 0
        var out: [Double] = []
        for (_, list) in days {
            for s in list {
                if let e = SmartSets.estimatedMax(weight: s.weight, reps: s.reps), e > best { best = e }
            }
            if best > 0 { out.append(Units.value(best)) }
        }
        return Array(out.suffix(limit))
    }
}

// MARK: - Body weight

struct HomeBodyGlance: View {
    let m: BruutMetrics
    @State private var store = BodyStore.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let units = store.units
        let trend = store.trend.map { units.mass($0) }
        let points = store.trendDays.suffix(42).map { units.mass($0.trend) }
        BruutTile(label: "Body weight", height: m.mediumTile, pad: m.pad, caption: caption(units), axis: points.count >= 2) {
            BruutGlyphView(glyph: .chevron, size: 10, color: BruutColor.grey2)
        } number: {
            if let trend {
                BruutNumber(value: trend.formatted(.number.precision(.fractionLength(1))), unit: units.massSymbol + " avg",
                            size: m.tileNumber)
            } else {
                BruutNumber(value: "–", size: m.tileNumber, color: BruutColor.grey2)
            }
        } viz: {
            if points.count >= 2 {
                VStack(spacing: 0) {
                    BruutTrend(points: Array(points))
                        .frame(height: 30)
                    BruutAxis(leading: "6 wk", trailing: "Now")
                }
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Body weight")
        .accessibilityValue(trend.map { "\($0.formatted(.number.precision(.fractionLength(1)))) \(units.massSymbol) trend" } ?? "No weigh-ins yet")
    }

    private func caption(_ units: BodyUnits) -> Text {
        guard store.trend != nil else { return Text("No weigh-ins yet") }
        guard let rate = store.weeklyRate else { return Text("Trend after 2 weeks") }
        let shown = units.mass(rate)
        if abs(shown) < 0.05 { return Text("Steady") }
        let sign = shown > 0 ? "+" : "−"
        return Text("\(sign)\(abs(shown).formatted(.number.precision(.fractionLength(1)))) \(units.massSymbol) a week")
    }
}

// MARK: - Last 5 weeks

struct HomeLastWeeks: View {
    struct Cell: Identifiable {
        let id: Int
        let look: BruutWeekTile.Look
        let icon: String
        let record: Bool
    }

    struct Week: Identifiable {
        let id: Int
        let label: String
        let cells: [Cell]
    }

    let weeks: [Week]
    let workouts: Int
    let records: Int
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let side: CGFloat = m.small ? 28 : 32
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                BruutEyebrow(text: "Last 5 weeks")
                Spacer(minLength: 4)
                BruutGlyphView(glyph: .chevron, size: 10, color: BruutColor.grey2)
            }
            HStack(alignment: .firstTextBaseline) {
                BruutNumber(value: "\(workouts)", unit: workouts == 1 ? "workout" : "workouts", size: m.tileNumber)
                Spacer(minLength: 4)
                if records > 0 {
                    Text(records == 1 ? "1 record" : "\(records) records")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.gold)
                }
            }
            .padding(.top, 6)
            VStack(spacing: 6) {
                HStack(spacing: 0) {
                    Color.clear.frame(width: 52, height: 1)
                    ForEach(0..<7, id: \.self) { i in
                        Text(HomeWeek.letters[i])
                            .font(BruutFont.text(11, .semibold, type))
                            .foregroundStyle(BruutColor.grey2)
                            .frame(maxWidth: .infinity)
                    }
                }
                ForEach(weeks) { w in
                    HStack(spacing: 0) {
                        Text(w.label)
                            .font(BruutFont.text(13, w.id == weeks.count - 1 ? .semibold : .medium, type))
                            .foregroundStyle(w.id == weeks.count - 1 ? BruutColor.text : BruutColor.grey1)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(width: 52, alignment: .leading)
                        ForEach(w.cells) { c in
                            BruutWeekTile(look: c.look, iconKey: c.icon, record: c.record, side: side,
                                          iconSize: (side * 0.5).rounded(), medalSize: 11, behind: BruutColor.surface)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .padding(.top, 12)
            .accessibilityHidden(true)
        }
        .padding(m.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Last 5 weeks, \(workouts) workouts" + (records > 0 ? ", \(records) records" : ""))
    }

    /// The five weeks to today: trained days in emerald (a record pinned),
    /// today, this week's days to come as the row shows them, and nothing
    /// for a day with no workout (the app keeps no plan history to call a
    /// past day missed).
    static func make(_ c: HomeContext, row: [HomeRowDay]) -> (weeks: [Week], workouts: Int, records: Int) {
        let cal = c.cal
        var names: [Date: String] = [:]
        for log in c.logs { names[cal.startOfDay(for: log.date)] = log.name ?? "" }
        if let done = c.done { names[cal.startOfDay(for: c.now)] = done.name }
        let recordDays = Set(c.plates.map { cal.startOfDay(for: $0.date) })
        let first = cal.date(byAdding: .day, value: -28, to: c.weekStart) ?? c.weekStart
        var weeks: [Week] = []
        for r in 0..<5 {
            let start = cal.date(byAdding: .day, value: 7 * r, to: first) ?? first
            let label = r == 4 ? "This wk" : start.formatted(.dateTime.month(.abbreviated).day())
            let cells: [Cell] = (0..<7).map { i in
                if r == 4, i < row.count {
                    let d = row[i]
                    return Cell(id: i, look: d.look, icon: d.icon, record: d.record)
                }
                let day = cal.startOfDay(for: cal.date(byAdding: .day, value: i, to: start) ?? start)
                if let name = names[day] {
                    return Cell(id: i, look: .done, icon: BruutIcons.key(workout: name), record: recordDays.contains(day))
                }
                return Cell(id: i, look: .none, icon: "generic", record: false)
            }
            weeks.append(Week(id: r, label: label, cells: cells))
        }
        let workouts = c.logs.filter { $0.date >= first && $0.date <= c.now }.count + (c.done != nil && !c.logs.contains { cal.isDate($0.date, inSameDayAs: c.now) } ? 1 : 0)
        let records = c.plates.filter { $0.date >= first && $0.date <= c.now }.count
        return (weeks, workouts, records)
    }
}
