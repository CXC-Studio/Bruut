import SwiftUI

// Steps in the prototype's kit (b-pages.js P_STEPS): today's count over a
// meter, the last seven days against each day's own goal, and the goal days
// of the last five weeks, a day a cell, where five of seven keep a week.
// Every number comes from the steps store and the chart model the page
// already builds; nothing here reads Apple Health on its own.

// MARK: - Today's meter

/// A 6 pt meter: today's share white, green at the goal. How you stand
/// against your usual is said in words under it, not marked on it.
struct HltStepMeter: View {
    let share: Double
    let met: Bool

    var body: some View {
        BruutMeter(fraction: share, color: met ? BruutColor.green : BruutColor.text)
            .frame(height: 12)
            .accessibilityHidden(true)
            .accessibilityIdentifier("stepLane")
    }
}

// MARK: - Days in a row

/// How the page says your days at goal in a row. Pure, for the tests.
nonisolated enum HltStepWords {
    /// "2 in a row", beside "Goal days"; nil until there are two.
    static func streakNote(_ days: Int) -> String? {
        days > 1 ? "\(days) in a row" : nil
    }

    /// The two lines under the number in the chart's foot: "2", "days in a
    /// row at goal".
    static func streakLabel(_ days: Int) -> String {
        days == 1 ? "Day at goal" : "Days in a row\nat goal"
    }

    /// The goal row's second line: "Met yesterday · 2 days in a row".
    static func lastMet(_ when: String, streak: Int) -> String {
        let met = "Met \(when)"
        return streak > 1 ? "\(met) · \(streak) days in a row" : met
    }
}

// MARK: - The last seven days

/// The last seven days against each day's own goal: the average of the full
/// days, the best of them, a bar a day (green at goal, white today), and
/// the goal as a dashed line when the days share one.
struct HltStepWeek: View {
    let model: StepChartModel
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    private struct Day: Identifiable {
        let date: Date
        let value: StepDayValue?
        let today: Bool
        var id: Date { date }
    }

    var body: some View {
        let cal = model.calendar
        let today = cal.startOfDay(for: HomeDemo.now)
        let days: [Day] = (0..<7).reversed().compactMap { back in
            guard let d = cal.date(byAdding: .day, value: -back, to: today) else { return nil }
            let day = cal.startOfDay(for: d)
            if let first = model.firstDay, day < first { return Day(date: day, value: nil, today: back == 0) }
            return Day(date: day, value: model.days[day], today: back == 0)
        }
        let full = days.filter { !$0.today && $0.value != nil }
        let judged = full.compactMap(\.value).filter { $0.excused || $0.goal > 0 }
        let met = judged.filter(\.met).count
        let average: Int? = full.isEmpty ? nil : full.reduce(0) { $0 + ($1.value?.steps ?? 0) } / full.count
        let best = full.max { ($0.value?.steps ?? 0) < ($1.value?.steps ?? 0) }
        let goals = Set(days.compactMap { $0.value }.filter { $0.goal > 0 }.map(\.goal))
        let goal = goals.count == 1 ? goals.first ?? 0 : 0
        let top = max(Double(goal) * 1.15, Double(days.compactMap { $0.value?.steps }.max() ?? 0) * 1.04, 1)
        return PrgCard(m: m, bottom: m.pad - 1) {
            PrgCardLabel(label: "Last 7 days", note: judged.isEmpty ? "goal counts from today" : "\(met) of \(judged.count) at goal")
            PrgNumberRow(value: average.map { $0.formatted() } ?? "–", unit: "a day", size: m.tileNumber)
            if let best, let steps = best.value?.steps {
                PrgCaption(Text("Best \(Text(best.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).foregroundStyle(BruutColor.text)) · \(steps.formatted())"))
            } else {
                PrgCaption("Your average shows tomorrow")
            }
            bars(days, goal: goal, top: top)
                .padding(.top, 14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last 7 days")
        .accessibilityValue(spoken(days, average: average))
        .accessibilityIdentifier("stepDays")
    }

    private func bars(_ days: [Day], goal: Int, top: Double) -> some View {
        let h: CGFloat = m.small ? 84 : 116
        return VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                if goal > 0 {
                    let gy = h - CGFloat(Double(goal) / top) * h
                    DashedRule()
                        .stroke(BruutColor.grey2, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .frame(height: 1)
                        .offset(y: gy)
                    Text(ProfileGoalsPage.stepsText(goal))
                        .font(BruutFont.text(11, .semibold, markType))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .offset(y: max(0, gy - 15))
                }
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(Array(days.enumerated()), id: \.element.id) { i, d in
                        if i > 0 { Spacer(minLength: 4) }
                        bar(d, top: top, height: h)
                    }
                }
                .frame(height: h, alignment: .bottom)
            }
            .frame(height: h)
            HStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.element.id) { i, d in
                    if i > 0 { Spacer(minLength: 4) }
                    Text(String(d.date.formatted(.dateTime.weekday(.narrow))))
                        .font(BruutFont.text(11, .semibold, markType))
                        .foregroundStyle(d.today ? BruutColor.redText : BruutColor.grey2)
                        .frame(width: 26)
                }
            }
        }
    }

    /// The chart's columns are a fixed width, so its marks stop growing.
    private var markType: DynamicTypeSize { min(type, .xxLarge) }

    @ViewBuilder private func bar(_ d: Day, top: Double, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        if let v = d.value {
            let bh = max(4, CGFloat(Double(v.steps) / top) * height)
            let fill: Color = d.today ? BruutColor.text : v.excused ? BruutColor.grey1 : v.met ? BruutColor.green : BruutColor.key
            shape.fill(fill).frame(width: 26, height: bh)
        } else {
            shape.fill(BruutColor.track).frame(width: 26, height: 4)
        }
    }

    private func spoken(_ days: [Day], average: Int?) -> String {
        var parts: [String] = []
        if let average { parts.append("Average \(average.formatted()) steps a day") }
        for day in days {
            let name = day.today ? "Today" : day.date.formatted(.dateTime.weekday(.wide))
            guard let value = day.value else { parts.append("\(name), no reading"); continue }
            let result = value.excused ? "excused" : value.goal == 0 ? "no goal recorded"
                : "goal \(value.goal.formatted()), \(value.met ? "met" : day.today ? "\((value.goal - value.steps).formatted()) to go" : "below goal")"
            parts.append("\(name), \(value.steps.formatted()) steps, \(result)")
        }
        return parts.joined(separator: ". ")
    }
}

// MARK: - Goal days

/// The last five weeks, a day a cell (Home's Last 5 weeks grid): green at
/// goal with a tick, the day saved or paused grey, today ringed, the days to
/// come dashed. Five of seven keep a week.
struct HltGoalDays: View {
    let model: StepChartModel
    let store: StepsStore
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    private static let keep = 5

    var body: some View {
        let cal = model.calendar
        let today = cal.startOfDay(for: HomeDemo.now)
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let weeks: [Date] = (0..<5).reversed().compactMap { back in
            guard let start = cal.date(byAdding: .day, value: -7 * back, to: thisWeek) else { return nil }
            if back > 0, let first = model.firstDay,
               let end = cal.date(byAdding: .day, value: 7, to: start), end <= first { return nil }
            return start
        }
        let hits = hitCount(thisWeek, today: today)
        let todayMet = model.days[today]?.met == true
        let after = (1...6).filter { offset in
            guard let d = cal.date(byAdding: .day, value: offset, to: thisWeek) else { return false }
            return d > today
        }.count
        let left = after + (todayMet ? 0 : 1)
        let need = max(0, Self.keep - hits)
        return PrgCard(m: m, bottom: m.pad - 1) {
            PrgCardLabel(label: "Goal days", note: HltStepWords.streakNote(model.streak))
            PrgNumberRow(value: "\(hits) of 7", unit: "this week", size: m.tileNumber)
            PrgCaption(needLine(need: need, left: left))
            grid(weeks, thisWeek: thisWeek, today: today)
                .padding(.top, 12)
            let foot = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
            foot {
                Text("5 of 7 keep a week · \(countLabel(store.savesLeft, "save")) left")
                if store.streak > 0 {
                    if !type.isAccessibilitySize { Spacer(minLength: 0) }
                    Text("\(store.streak)-week streak")
                }
            }
            .font(BruutFont.text(11, .medium, type))
            .foregroundStyle(BruutColor.grey2)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.top, 10)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("stepGoalDays")
    }

    private func hitCount(_ start: Date, today: Date) -> Int {
        let cal = model.calendar
        return (0..<7).filter { offset in
            guard let d = cal.date(byAdding: .day, value: offset, to: start), d <= today else { return false }
            return model.days[cal.startOfDay(for: d)]?.met == true
        }.count
    }

    private func needLine(need: Int, left: Int) -> Text {
        if store.sick { return Text("Paused: today keeps the week whatever the count") }
        if need == 0 {
            let spare = left > 0 ? "\(countLabel(left, "day")) to spare" : "every day counted"
            return Text("\(Text("Week kept").foregroundStyle(BruutColor.green)) · \(spare)")
        }
        if need > left { return Text("\(need) more keep the week · \(countLabel(left, "day")) left") }
        if need == left { return Text("Every day left keeps the week") }
        return Text("\(need) more keep the week")
    }

    /// The grid's cells are a fixed height, so its marks stop growing.
    private var markType: DynamicTypeSize { min(type, .xxLarge) }

    private func grid(_ weeks: [Date], thisWeek: Date, today: Date) -> some View {
        let cal = model.calendar
        let labelWidth: CGFloat = m.small ? 44 : 48
        let letters = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: thisWeek) }
            .map { String($0.formatted(.dateTime.weekday(.narrow))) }
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                Color.clear.frame(width: labelWidth, height: 1)
                ForEach(Array(letters.enumerated()), id: \.offset) { _, letter in
                    Text(letter)
                        .font(BruutFont.text(11, .semibold, markType))
                        .foregroundStyle(BruutColor.grey2)
                        .frame(maxWidth: .infinity)
                }
                Color.clear.frame(width: 30, height: 1)
            }
            .accessibilityHidden(true)
            ForEach(weeks, id: \.self) { start in
                week(start, current: start == thisWeek, today: today, labelWidth: labelWidth)
            }
        }
    }

    private func week(_ start: Date, current: Bool, today: Date, labelWidth: CGFloat) -> some View {
        let cal = model.calendar
        let hits = hitCount(start, today: today)
        let kept = hits >= Self.keep
        let name = current ? "This wk" : start.formatted(.dateTime.month(.abbreviated).day())
        return HStack(spacing: 6) {
            Text(name)
                .font(BruutFont.text(11, .medium, markType))
                .foregroundStyle(current ? BruutColor.text : BruutColor.grey2)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: labelWidth, alignment: .leading)
            ForEach(0..<7, id: \.self) { offset in
                let day = cal.date(byAdding: .day, value: offset, to: start).map { cal.startOfDay(for: $0) } ?? start
                cell(day, today: today)
                    .frame(maxWidth: .infinity)
            }
            HStack(spacing: 3) {
                if kept { BruutGlyphView(glyph: .check, size: 9, color: BruutColor.green) }
                Text("\(hits)")
            }
            .font(BruutFont.text(11, .semibold, markType))
            .foregroundStyle(kept ? BruutColor.green : BruutColor.grey2)
            .monospacedDigit()
            .frame(width: 30, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(current ? "This week" : "Week of \(start.formatted(.dateTime.month(.wide).day()))")
        .accessibilityValue("\(hits) of 7 days at goal\(kept ? ", kept" : "")")
    }

    @ViewBuilder private func cell(_ day: Date, today: Date) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let value = model.days[day]
        let isToday = day == today
        if day > today {
            shape.strokeBorder(BruutColor.hair, style: StrokeStyle(lineWidth: 1.3, dash: [3, 2.5]))
                .frame(height: 24)
        } else if let value, value.excused {
            shape.fill(BruutColor.raised)
                .overlay { shape.strokeBorder(isToday ? BruutColor.text : BruutColor.rim2, lineWidth: isToday ? 1.5 : 1) }
                .overlay {
                    Text(value.goal > 0 ? "save" : "off")
                        .font(BruutFont.text(10, .bold, markType))
                        .foregroundStyle(BruutColor.grey1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(height: 24)
        } else if let value, value.met {
            shape.fill(BruutColor.green)
                .overlay { BruutGlyphView(glyph: .check, size: 11, color: BruutColor.onGreen) }
                .padding(isToday ? 2.5 : 0)
                .overlay { if isToday { shape.strokeBorder(BruutColor.text, lineWidth: 1.5) } }
                .frame(height: 24)
        } else if isToday {
            shape.fill(BruutColor.raised)
                .overlay { shape.strokeBorder(BruutColor.text, lineWidth: 1.5) }
                .frame(height: 24)
        } else if let value, value.goal > 0 {
            shape.fill(BruutColor.track)
                .frame(height: 24)
        } else {
            shape.strokeBorder(BruutColor.hair, lineWidth: 1)
                .frame(height: 24)
        }
    }
}
