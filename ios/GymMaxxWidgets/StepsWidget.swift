import SwiftUI
import WidgetKit

// Steps in the app's state language: the count is the hero, the ring
// closes at the goal (GOAL MET in green), today by the hour (green from 250
// an hour, the Steps screen's nudge) and the week with its goal line. The app writes the numbers (StepsSnapshot)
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
    private var percent: Int { goal > 0 ? Int((Double(steps) / Double(goal) * 100).rounded()) : 0 }
    private var mode: InkMode { InkMode(renderingMode) }
    private var number: String { snap == nil ? "–" : steps.formatted() }

    /// "84% · 1,579 to go", "+2,410 over", or "as of 3:40 PM" once the app
    /// last read Health more than 30 minutes ago.
    private var line: String {
        guard let snap else { return "Open Bruut to read Apple Health" }
        if !snap.isFresh(at: entry.date) {
            return snap.asOf == .distantPast ? "Open Bruut to update" : "as of \(snap.asOf.formatted(date: .omitted, time: .shortened))"
        }
        return met ? "+\((steps - goal).formatted()) over" : "\(percent)% · \(max(0, goal - steps).formatted()) to go"
    }

    private var ring: SlotMark { .ring(progress: progress, value: snap == nil ? "–" : "\(min(percent, 999))", unit: "%") }

    private var spoken: String {
        snap == nil ? "Steps. Open Bruut to read Apple Health." : "\(number) steps. \(met ? "Goal met. " : "")\(line)."
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            case .accessoryInline:
                Label(snap == nil ? "Steps · open Bruut" : "\(number) steps · \(met ? "goal met" : StepsSnapshot.status(steps: steps, goal: goal))",
                      systemImage: met ? "checkmark" : "figure.walk")
            case .systemMedium: medium
            case .systemLarge: large
            default: small
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    // MARK: Home Screen

    /// The number (32 at five digits on the small card, to clear the ring),
    /// then GOAL MET or the line.
    private func hero(small: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            NumberText(number, size: small && number.count >= 6 ? WS.d32 : WS.d44)
            if met {
                StateWord(text: "Goal met", kind: .trained, size: 17)
                if !small { StateLineText(text: line, size: WS.t13) }
            } else {
                StateLineText(text: line, size: WS.t13)
            }
        }
    }

    /// Small: the ring top-right, the number and its line bottom-left.
    private var small: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: "Steps") }
            ZStack(alignment: .bottomLeading) {
                SlotMarkView(mark: ring, diameter: WS.slotSmall)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, 8)
                hero(small: true)
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 14)
        }
    }

    /// Medium: the number, its line, the 60 ring, today's hours along the foot.
    private var medium: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: "Steps") }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    hero(small: false)
                    Spacer(minLength: 6)
                    SlotMarkView(mark: ring, diameter: WS.slotHero)
                }
                .padding(.top, 4)
                Spacer(minLength: 0)
                HourBars(hours: snap.map { $0.steps(on: entry.date, calendar: cal) > 0 ? $0.hours : [] } ?? [],
                         now: cal.component(.hour, from: entry.date), full: mode.isFull)
                    .frame(width: 250, height: 26)
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 14)
        }
    }

    /// Large: the hero and ring, the week with its goal line, then best day
    /// / goal days / streak under a hairline.
    private var large: some View {
        let week = snap?.week ?? []
        let best = week.max { $0.steps < $1.steps }
        let streak = StepsSnapshot.streak(week)
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "Steps") }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    hero(small: false)
                    Spacer(minLength: 6)
                    SlotMarkView(mark: ring, diameter: WS.slotHero)
                }
                .padding(.top, 6)
                Spacer(minLength: 10)
                if week.isEmpty {
                    BodyText("The week shows once Bruut has read it", color: mode.grey)
                    Spacer(minLength: 0)
                } else {
                    LabelText("This week", color: mode.grey)
                    WeekBars(days: week, today: entry.date, full: mode.isFull)
                        .frame(height: 110)
                        .padding(.top, 8)
                    WS.hairline.frame(height: 0.5).padding(.top, 10)
                    HStack(alignment: .top, spacing: 0) {
                        trio(best.map { WidgetText.short($0.steps) } ?? "–", "Best day",
                             best.map { $0.day.formatted(.dateTime.weekday(.abbreviated)) } ?? "")
                        trio("\(week.filter(\.met).count)/\(week.count)", "Goal days", "met this week")
                        trio("\(streak)", "Streak", "days on goal", color: streak > 0 ? mode.color(WS.green) : .white)
                    }
                    .padding(.top, 10)
                }
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 14)
        }
    }

    private func trio(_ value: String, _ label: String, _ sub: String, color: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabelText(label, color: mode.grey)
            NumberText(value, size: WS.d22, color: color)
            BodyText(sub, color: mode.grey)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Lock Screen

    private var circular: some View {
        ZStack {
            ProgressRingMark(progress: progress, value: met ? nil : WidgetText.short(steps).replacingOccurrences(of: ".0K", with: "K"),
                             unit: met ? nil : "\(percent)%", diameter: WS.slotAccessory)
            if met { LabelText("Steps", color: WS.vibrantGrey).offset(y: 20) }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                IconMarkView(height: 10)
                LabelText("Steps", color: WS.vibrantGrey)
            }
            HStack {
                NumberText(number, size: WS.d32)
                Spacer(minLength: 2)
                ProgressRingMark(progress: progress, diameter: WS.slotAccessoryRow)
            }
            if met {
                DisplayText("Goal met", size: WS.t15)
            } else {
                BodyText(StepsSnapshot.status(steps: steps, goal: goal), weight: .semibold, color: WS.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Today's 24 hours: green from 250 steps an hour, the current hour white,
/// later hours empty. Square ends.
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
                    let color: Color = h > now ? WS.segTodo : (h == now ? .white : (v >= 250 && full ? WS.green : Color.white.opacity(0.45)))
                    Rectangle()
                        .fill(v == 0 ? WS.segTodo : color)
                        .frame(width: w, height: max(2, g.size.height * CGFloat(v) / CGFloat(peak)))
                }
            }
            .frame(height: g.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// The week as square bars with the dashed goal line: green on goal days,
/// today white until it's met.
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
                            Rectangle()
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
