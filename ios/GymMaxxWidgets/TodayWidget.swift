import AppIntents
import SwiftUI
import WidgetKit

// Today's Workout (medium and large) and State (small and medium) on the
// round-2 grid: 16 pt margins, the 48 pt header with the coral mark, seven
// type steps, the leaderboard rows. Colour only as the state's band, with
// its word and glyph as the second signal on tinted, clear and StandBy.

struct TodayEntry: TimelineEntry {
    let date: Date
    /// Nil until the app has written one.
    let today: TodaySnapshot?
    let widget: WidgetSnapshot
}

/// Now, then at the next midnight (today's states end) and 7 AM (readiness).
struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, today: .sample(now: .now), widget: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let now = Date.now
        if context.isPreview {
            completion(TodayEntry(date: now, today: .sample(now: now), widget: .sample))
        } else {
            completion(TodayEntry(date: now, today: TodaySnapshot.load(), widget: WidgetSnapshot.load()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date.now
        let today = TodaySnapshot.load()
        let widget = WidgetSnapshot.load()
        let entries = DayClock.marks(after: now).map { TodayEntry(date: $0, today: today, widget: widget) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// Now, the next 7 AM and the next midnight, sorted.
enum DayClock {
    static func marks(after now: Date) -> [Date] {
        let cal = Calendar.autoupdatingCurrent
        var dates = [now]
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) {
            dates.append(midnight)
            if let seven = cal.date(bySettingHour: 7, minute: 0, second: 0, of: now), seven > now {
                dates.append(seven)
            } else if let seven = cal.date(bySettingHour: 7, minute: 0, second: 0, of: midnight) {
                dates.append(seven)
            }
        }
        return dates.sorted()
    }
}

// MARK: - Today's Workout

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodaySnapshot.todayKind, provider: TodayProvider()) { entry in
            TodayView(entry: entry)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(BruutScreen.workout.url)
        }
        .configurationDisplayName("Today's workout")
        .description("Today's lifts, one tap from starting. Green once you've trained.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

private struct TodayView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: TodayEntry

    private var cal: Calendar { .autoupdatingCurrent }
    private var snap: TodaySnapshot? { entry.today }
    private var large: Bool { family == .systemLarge }
    private var mode: InkMode { InkMode(renderingMode) }

    private var name: String {
        let n = snap?.name ?? entry.widget.workoutName
        return n.isEmpty ? "Open Bruut" : n
    }

    /// The tag is the week, not a repeat of the name.
    private var weekTag: String {
        if let s = snap, s.programWeek > 0 { return s.deload ? "Deload" : "Week \(s.programWeek)" }
        return "Week \(cal.component(.weekOfYear, from: entry.date))"
    }

    private var setCount: Int { snap?.lifts.reduce(0) { $0 + $1.sets } ?? 0 }

    var body: some View {
        if let t = snap?.todaysTrained(on: entry.date, calendar: cal) {
            StateCard(state: .trained(t), today: snap, date: entry.date, size: .systemMedium, grow: large)
        } else if snap?.isRestDay(on: entry.date, calendar: cal) == true {
            StateCard(state: .restDay(done: entry.widget.week.filter { $0 }.count, target: entry.widget.week.count),
                      today: snap, date: entry.date, size: .systemMedium, grow: large)
        } else if large {
            plan
        } else {
            planMedium
        }
    }

    /// "6 lifts · first up Bench 230 × 6"
    private var firstUp: String {
        guard let s = snap, let first = s.lifts.first else {
            return entry.widget.workoutDetail.isEmpty ? "Your plan shows here once the app has it." : entry.widget.workoutDetail
        }
        let short = first.name.split(separator: " ").first.map { String($0) } ?? first.name
        let set = first.top.isEmpty || first.top == "BW" ? "× \(first.reps)" : "\(first.top) × \(first.reps)"
        let lifts = "\(s.lifts.count) \(s.lifts.count == 1 ? "lift" : "lifts")"
        return s.deload ? "\(lifts) · deload week, lighter" : "\(lifts) · first up \(short) \(set)"
    }

    /// 02 · medium: the name, one detail line, the size as a number, START.
    private var planMedium: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: weekTag) }
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 9) {
                    DisplayText(name, size: WS.d44)
                    BodyText(firstUp)
                }
                Spacer(minLength: 4)
                if setCount > 0 {
                    VStack(alignment: .trailing, spacing: 9) {
                        DisplayText("\(setCount)", size: WS.d44)
                        LabelText("sets")
                    }
                }
            }
            .padding(.horizontal, WS.margin)
            .padding(.top, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            StartBand(height: 40, title: WS.code, icon: 18)
        }
    }

    /// 01 · large: a plain sub-row, then the lifts as leaderboard rows.
    private var plan: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: weekTag) }
            VStack(spacing: 0) {
                HStack {
                    BodyText(name, size: WS.t15, weight: .semibold, color: .white)
                    Spacer(minLength: 8)
                    BodyText(snap.map { "\($0.lifts.count) lifts · \(setCount) sets" } ?? "")
                }
                .frame(height: 44)
                if let lifts = snap?.lifts, !lifts.isEmpty {
                    ForEach(Array(lifts.prefix(TodaySnapshot.maxLifts).enumerated()), id: \.offset) { _, lift in
                        PlanRow(lift: lift, grey: mode.grey)
                    }
                } else {
                    BodyText(firstUp).frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, WS.margin)
            StartBand(height: 56, title: WS.d32, icon: 22)
        }
    }
}

/// One lift: glyph · name · sets × reps · top set, on fixed columns.
private struct PlanRow: View {
    let lift: TodaySnapshot.PlanLift
    let grey: Color

    var body: some View {
        HStack(spacing: 0) {
            Glyph(lift.glyph, size: 22, color: Color(white: 0.72)).frame(width: 34, alignment: .leading)
            BodyText(lift.name, size: WS.t15, weight: .medium, color: .white)
            Spacer(minLength: 6)
            BodyText("\(lift.sets) × \(lift.reps)", color: grey).frame(width: 52, alignment: .trailing)
            DisplayText(lift.top.isEmpty ? "–" : lift.top, size: WS.d22).frame(width: 52, alignment: .trailing)
        }
        .frame(height: WS.rowToday)
        .overlay(alignment: .top) { WS.hairline.frame(height: 0.5) }
        .accessibilityElement(children: .combine)
    }
}

/// START: the coral band that is the button (StartWorkoutIntent).
private struct StartBand: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    var height: CGFloat
    var title: CGFloat
    var icon: CGFloat

    var body: some View {
        let ink = InkMode(renderingMode).color(WS.coralInk)
        Button(intent: StartWorkoutIntent()) {
            HStack {
                DisplayText("Start", size: title, weight: .black, color: ink)
                Spacer(minLength: 8)
                Glyph("play", size: icon, color: ink)
            }
            .padding(.horizontal, WS.margin)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background { BandFill(color: WS.coral) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start workout")
    }
}

// MARK: - State

struct StateBandWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodaySnapshot.stateKind, provider: TodayProvider()) { entry in
            StateBandView(entry: entry)
                .containerBackground(for: .widget) { CardBackground() }
        }
        .configurationDisplayName("Today's state")
        .description("One band for what matters today: a record, trained, rest, readiness or your streak.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct StateBandView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    var body: some View {
        let state = DayState.pick(today: entry.today, widget: entry.widget, now: entry.date, calendar: .autoupdatingCurrent)
        StateCard(state: state, today: entry.today, date: entry.date, size: family)
    }
}

/// One state as a card: the black header strip and a full-bleed band (or
/// none, for "up next"). Shared by State and Today's trained and rest looks.
struct StateCard: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let state: DayState
    let today: TodaySnapshot?
    let date: Date
    var size: WidgetFamily
    /// Large Today: a bigger title.
    var grow = false

    private var small: Bool { size == .systemSmall }

    private struct Look {
        var tag: String
        var color: Color?
        var ink: Color
        var title: String
        var sub: String
        var url: URL?
    }

    private var look: Look {
        switch state {
        case .record(let line):
            return Look(tag: "Record", color: WS.gold, ink: WS.goldInk, title: "New record",
                        sub: small ? line : "\(line) · today", url: BruutScreen.calendar.url)
        case .trained(let t):
            return Look(tag: "Today", color: WS.green, ink: WS.greenInk, title: "Trained",
                        sub: TodaySnapshot.trainedLine(t), url: BruutScreen.calendar.url)
        case .readiness(let band, let score):
            let sub: String = switch band {
            case .ready: "Train as planned"
            case .hold: "Same weights, less volume"
            case .backOff: "10% lighter, or rest"
            }
            return Look(tag: "\(score)", color: band == .ready ? WS.green : WS.amber,
                        ink: band == .ready ? WS.greenInk : WS.amberInk, title: band.word, sub: sub,
                        url: URL(string: "bruut://health"))
        case .streak:
            return Look(tag: "Streak", color: WS.green, ink: WS.greenInk, title: "", sub: "On target every week",
                        url: URL(string: "bruut://home"))
        case .restDay(let done, let target):
            return Look(tag: date.formatted(.dateTime.weekday(.abbreviated)), color: WS.steel, ink: .white,
                        title: "Rest day", sub: target > 0 ? "\(done) of \(target) done this week" : "Readiness says rest",
                        url: URL(string: "bruut://health"))
        case .deload(let week):
            return Look(tag: week > 0 ? "Week \(week)" : "Deload", color: WS.steel, ink: .white,
                        title: "Deload", sub: "Same lifts, lighter", url: BruutScreen.workout.url)
        case .upNext(let name, let detail):
            return Look(tag: "Up next", color: nil, ink: .white, title: name.isEmpty ? "Open Bruut" : name,
                        sub: detail.isEmpty ? "Your plan shows here once the app has it." : detail,
                        url: BruutScreen.workout.url)
        }
    }

    var body: some View {
        let l = look
        let mode = InkMode(renderingMode)
        let ink = mode.color(l.ink)
        VStack(spacing: 0) {
            CardHeader(line: l.color == nil) { TagText(text: l.tag) }
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let color = l.color { BandFill(color: color) } else { Color.clear }
                }
                .overlay(alignment: .topTrailing) { decoration(ink: l.ink, full: mode.isFull) }
                .clipped()
                if small {
                    icon(ink: ink, size: 30)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(WS.margin)
                }
                HStack(alignment: .center, spacing: 8) {
                    titleBlock(l, ink: ink, grey: mode.grey)
                    if !small {
                        Spacer(minLength: 6)
                        icon(ink: ink, size: 40)
                    }
                }
                .padding(WS.margin)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .widgetURL(l.url)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func titleBlock(_ l: Look, ink: Color, grey: Color) -> some View {
        VStack(alignment: .leading, spacing: small ? 7 : 9) {
            if case .streak(let weeks) = state {
                // The word stack is cut to the numeral's height.
                HStack(alignment: .bottom, spacing: 8) {
                    DisplayText("\(weeks)", size: WS.d64, color: ink)
                    VStack(alignment: .leading, spacing: 6) {
                        DisplayText(weeks == 1 ? "Week" : "Weeks", size: WS.d22, color: ink)
                        DisplayText("In a row", size: WS.d22, color: ink)
                    }
                    .padding(.bottom, 4)
                }
            } else {
                DisplayText(l.title, size: small ? WS.d32 : (grow ? WS.d64 : WS.d44), color: ink)
            }
            BodyText(l.sub, size: small ? WS.t13 : WS.t15, weight: .medium,
                     color: l.color == nil ? grey : ink.opacity(0.88))
        }
    }

    @ViewBuilder
    private func icon(ink: Color, size: CGFloat) -> some View {
        switch state {
        case .record: Glyph("plate", size: size, color: ink)
        case .trained: Glyph("check", size: size, color: ink)
        case .readiness(let band, _): GaugeGlyph(size: size + 4, color: ink, band: band)
        case .streak: Glyph("chev", size: 26, color: ink)
        case .restDay: Glyph("moon", size: size, color: ink)
        case .deload: Glyph("lighter", size: size, color: ink)
        case .upNext:
            if let g = today?.lifts.first?.glyph { Glyph(g, size: size, color: WS.muted) }
        }
    }

    /// Plate rings behind a record, hatching for Back off: full colour
    /// only, 10–14% of the band's ink.
    @ViewBuilder
    private func decoration(ink: Color, full: Bool) -> some View {
        if full {
            switch state {
            case .record:
                PlateRings(diameter: 250, color: ink.opacity(0.10)).offset(x: 64, y: -70)
            case .readiness(.backOff, _):
                Hatching(color: ink.opacity(0.14))
            default:
                EmptyView()
            }
        }
    }
}
