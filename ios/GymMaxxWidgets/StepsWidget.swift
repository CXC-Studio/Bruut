import SwiftUI
import WidgetKit

// Steps in the round-2 language and the new Steps screen's: the count as
// the hero, "of 10,000 · 1,579 to go", a band that turns green at the goal,
// today by the hour (green from 250 an hour, the nudge the screen uses) and
// the week with its goal line. The app writes the numbers (StepsSnapshot)
// after reading Apple Health; the extension never queries Health itself, so
// a snapshot older than 30 minutes says when it's from.

struct StepsEntry: TimelineEntry {
    let date: Date
    let steps: StepsSnapshot?
}

/// Re-reads what the app last saved every 30 minutes, and at midnight.
struct StepsProvider: TimelineProvider {
    func placeholder(in context: Context) -> StepsEntry { StepsEntry(date: .now, steps: .sample(now: .now)) }

    func getSnapshot(in context: Context, completion: @escaping (StepsEntry) -> Void) {
        completion(StepsEntry(date: .now, steps: context.isPreview ? .sample(now: .now) : Self.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StepsEntry>) -> Void) {
        let now = Date.now
        let snap = Self.load()
        var dates = [now, now.addingTimeInterval(StepsSnapshot.freshFor)]
        let cal = Calendar.autoupdatingCurrent
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) { dates.append(midnight) }
        completion(Timeline(entries: dates.sorted().map { StepsEntry(date: $0, steps: snap) }, policy: .atEnd))
    }

    /// The steps snapshot, or the older WidgetSnapshot fields an earlier
    /// build saved (today only, no week).
    static func load() -> StepsSnapshot? {
        if let s = StepsSnapshot.load() { return s }
        let w = WidgetSnapshot.load()
        guard let steps = w.steps else { return nil }
        let goal = w.stepGoal ?? 10_000
        let day = Calendar.autoupdatingCurrent.startOfDay(for: .now)
        return StepsSnapshot(asOf: .distantPast, day: day, steps: steps, goal: goal,
                             hours: w.stepHours ?? Array(repeating: 0, count: 24), week: [])
    }
}

struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: StepsSnapshot.widgetKind, provider: StepsProvider()) { entry in
            StepsWidgetView(entry: entry)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(URL(string: "bruut://health"))
        }
        .configurationDisplayName("Steps")
        .description("Today's steps against a goal that knows you lift, by the hour and over the week.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

private struct StepsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: StepsEntry

    private var cal: Calendar { .autoupdatingCurrent }
    private var snap: StepsSnapshot? { entry.steps }
    private var steps: Int { snap?.steps(on: entry.date, calendar: cal) ?? 0 }
    private var goal: Int { snap?.goal ?? 10_000 }
    private var met: Bool { snap != nil && goal > 0 && steps >= goal }
    private var progress: Double { goal > 0 ? min(1, Double(steps) / Double(goal)) : 0 }
    private var mode: InkMode { InkMode(renderingMode) }
    private var number: String { snap == nil ? "–" : steps.formatted() }

    /// "of 10,000 · 1,579 to go", "Goal reached · +2,410", or when the app
    /// last read Health, once that's more than 30 minutes ago.
    private var status: String {
        guard let snap else { return "Open Bruut to read Apple Health" }
        if !snap.isFresh(at: entry.date) {
            if snap.asOf == .distantPast { return "of \(goal.formatted()) · open Bruut to update" }
            return "of \(goal.formatted()) · as of \(snap.asOf.formatted(date: .omitted, time: .shortened))"
        }
        return met ? StepsSnapshot.status(steps: steps, goal: goal) : "of \(goal.formatted()) · \(StepsSnapshot.status(steps: steps, goal: goal))"
    }

    /// "1,579 to go", "+2,410 over goal", or "as of 3:40 PM".
    private var smallStatus: String {
        guard let snap else { return "Open Bruut" }
        if !snap.isFresh(at: entry.date) {
            return snap.asOf == .distantPast ? "Open Bruut to update" : "as of \(snap.asOf.formatted(date: .omitted, time: .shortened))"
        }
        return met ? "+\((steps - goal).formatted()) over goal" : "\(max(0, goal - steps).formatted()) to go"
    }

    private var spoken: String {
        snap == nil ? "Steps. Open Bruut to read Apple Health." : "\(number) steps. \(status)."
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            case .accessoryInline: Text(snap == nil ? "Steps · open Bruut" : "\(number) steps · \(StepsSnapshot.status(steps: steps, goal: goal))")
            case .systemMedium: medium
            case .systemLarge: large
            default: small
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    // MARK: Home Screen

    private var hero: some View {
        VStack(alignment: .leading, spacing: 9) {
            DisplayText(number, size: WS.d44)
            BodyText(status, color: met ? mode.color(WS.green) : mode.grey)
        }
    }

    /// The band along the foot: progress in white, the whole band green at
    /// the goal (with GOAL and a check as its second signal).
    private func band(height: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            if met {
                BandFill(color: WS.green)
                HStack {
                    DisplayText("Goal", size: WS.d22, color: mode.color(WS.greenInk))
                    Spacer(minLength: 4)
                    Glyph("check", size: 18, color: mode.color(WS.greenInk))
                }
                .padding(.horizontal, WS.margin)
            } else {
                WS.track
                GeometryReader { g in
                    Rectangle().fill(Color.white).frame(width: g.size.width * progress).widgetAccentable()
                }
            }
        }
        .frame(height: height)
    }

    /// 1 · small: the number and the band; the line is shorter to fit.
    private var small: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: "Steps") }
            VStack(alignment: .leading, spacing: 9) {
                DisplayText(number, size: WS.d44)
                BodyText(smallStatus, color: met ? mode.color(WS.green) : mode.grey)
            }
                .padding(.horizontal, WS.margin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(.bottom, 14)
            band(height: met ? 34 : 6)
        }
    }

    /// 2 · medium: the number left, today's 24 hours right.
    private var medium: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: "Steps") }
            HStack(alignment: .bottom, spacing: 16) {
                hero
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 8) {
                    LabelText("By the hour", color: mode.grey)
                    HourBars(hours: snap.map { $0.steps(on: entry.date, calendar: cal) > 0 ? $0.hours : [] } ?? [],
                             now: cal.component(.hour, from: entry.date), full: mode.isFull)
                        .frame(width: 150, height: 44)
                }
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 14)
            .frame(maxHeight: .infinity, alignment: .bottom)
            band(height: met ? 26 : 6)
        }
    }

    /// 3 · large: the number, the week with its goal line, best / goal
    /// days / streak, and today by the hour.
    private var large: some View {
        let week = snap?.week ?? []
        let best = week.max { $0.steps < $1.steps }
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "Steps") }
            VStack(alignment: .leading, spacing: 0) {
                hero.padding(.top, 14)
                Spacer(minLength: 10)
                if week.isEmpty {
                    BodyText("The week shows once Bruut has read it", color: mode.grey)
                } else {
                    LabelText("This week", color: mode.grey)
                    WeekBars(days: week, today: entry.date, full: mode.isFull)
                        .frame(height: 96)
                        .padding(.top, 8)
                    HStack(alignment: .top, spacing: 0) {
                        trio(best.map { WidgetText.short($0.steps) } ?? "–", "Best day",
                             best.map { $0.day.formatted(.dateTime.weekday(.abbreviated)) } ?? "")
                        trio("\(week.filter(\.met).count)/\(week.count)", "Goal days", "met this week")
                        trio("\(StepsSnapshot.streak(week))", "Streak", "days on goal",
                             color: StepsSnapshot.streak(week) > 0 ? mode.color(WS.green) : .white)
                    }
                    .padding(.top, 12)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 14)
            band(height: met ? 34 : 6)
        }
    }

    private func trio(_ value: String, _ label: String, _ sub: String, color: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabelText(label, color: mode.grey)
            DisplayText(value, size: WS.d22, color: color)
            BodyText(sub, color: mode.grey)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Lock Screen

    private var circular: some View {
        Gauge(value: progress) {
            Image(systemName: "figure.walk")
        } currentValueLabel: {
            DisplayText(snap == nil ? "–" : WidgetText.short(steps).replacingOccurrences(of: ".0K", with: "K"), size: 17)
        }
        .gaugeStyle(.accessoryCircular)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                IconMarkView(height: 11)
                LabelText(met ? "Steps · goal" : "Steps", color: WS.vibrantGrey)
            }
            DisplayText(number, size: WS.d32)
            Gauge(value: progress) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Today's 24 hours: green from 250 steps an hour, the current hour white,
/// later hours empty.
private struct HourBars: View {
    let hours: [Int]
    let now: Int
    let full: Bool

    var body: some View {
        let peak = max(1, hours.max() ?? 1)
        GeometryReader { g in
            let w = (g.size.width - 23 * 2) / 24
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<24, id: \.self) { h in
                    let v = hours.indices.contains(h) ? hours[h] : 0
                    let color: Color = h > now ? WS.track : (h == now ? .white : (v >= 250 && full ? WS.green : Color.white.opacity(0.45)))
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(v == 0 ? WS.track : color)
                        .frame(width: w, height: max(2, g.size.height * CGFloat(v) / CGFloat(peak)))
                }
            }
            .frame(height: g.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// The week as bars with the goal line: green on goal-met days, today white
/// until it's met.
private struct WeekBars: View {
    let days: [StepsSnapshot.Day]
    let today: Date
    let full: Bool

    var body: some View {
        let cal = Calendar.autoupdatingCurrent
        let goal = days.last?.goal ?? 10_000
        let top = max(Double(goal) * 1.25, Double(days.map(\.steps).max() ?? 0))
        GeometryReader { g in
            let labelH: CGFloat = 16
            let h = g.size.height - labelH
            ZStack(alignment: .topLeading) {
                Path { p in
                    let y = h - h * CGFloat(Double(goal) / top)
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: g.size.width, y: y))
                }
                .stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(days.indices, id: \.self) { i in
                        let d = days[i]
                        let isToday = cal.isDate(d.day, inSameDayAs: today)
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(d.met ? (full ? WS.green : .white) : (isToday ? Color.white : Color.white.opacity(0.35)))
                                .frame(height: max(3, h * CGFloat(Double(d.steps) / top)))
                            Text(d.day.formatted(.dateTime.weekday(.narrow)))
                                .font(WS.label())
                                .foregroundStyle(isToday ? Color.white : WS.muted)
                                .frame(height: labelH - 4)
                        }
                        .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
