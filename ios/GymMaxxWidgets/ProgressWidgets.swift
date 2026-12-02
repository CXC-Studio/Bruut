import AppIntents
import SwiftUI
import WidgetKit

// Round 2's numbers-and-progress widgets and the Lock Screen set: the
// workout track, plate load / rest (StandBy's night pair with State), week
// at a glance, the next record, the record board, the battle against last
// time, week rings, the month, next up and the week on the Lock Screen.
// Every number is from the app's snapshots; a widget with nothing real to
// show says what to do instead of guessing.

// MARK: - Entries and providers

struct ProgressEntry: TimelineEntry {
    let date: Date
    let progress: ProgressSnapshot?
    let today: TodaySnapshot?
    let widget: WidgetSnapshot
    let session: SessionSnapshot?
}

struct ProgressProvider: TimelineProvider {
    func placeholder(in context: Context) -> ProgressEntry { Self.sample(.now) }

    func getSnapshot(in context: Context, completion: @escaping (ProgressEntry) -> Void) {
        completion(context.isPreview ? Self.sample(.now) : Self.load(.now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ProgressEntry>) -> Void) {
        let now = Date.now
        let base = Self.load(now)
        var dates = DayClock.marks(after: now)
        // The rest ends: the session widgets switch look without the app.
        if let end = base.session?.state.restEnds, end > now { dates.append(end) }
        let entries = dates.sorted().map {
            ProgressEntry(date: $0, progress: base.progress, today: base.today, widget: base.widget, session: base.session)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    static func load(_ now: Date) -> ProgressEntry {
        ProgressEntry(date: now, progress: ProgressSnapshot.load(), today: TodaySnapshot.load(), widget: WidgetSnapshot.load(),
                      session: SessionSnapshot.load())
    }

    /// For the widget gallery only.
    static func sample(_ now: Date) -> ProgressEntry {
        let cal = Calendar.autoupdatingCurrent
        let week = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let days = (0..<7).map { i -> ProgressSnapshot.WeekDay in
            let d = cal.date(byAdding: .day, value: i, to: week) ?? week
            let code: String? = [0: "PUS", 1: "PUL", 3: "LEG"][i]
            return ProgressSnapshot.WeekDay(day: d, code: code, record: i == 1)
        }
        let p = ProgressSnapshot(
            day: now, against: "Nov",
            board: [.init(lift: "Deadlift", code: "DL", best: "405 × 3", change: 15, thisMonth: true),
                    .init(lift: "Back Squat", code: "SQT", best: "315 × 5", change: 10, thisMonth: false),
                    .init(lift: "Bench Press", code: "BEN", best: "235 × 5", change: 10, thisMonth: true),
                    .init(lift: "Barbell Row", code: "ROW", best: "205 × 8", change: 5, thisMonth: false),
                    .init(lift: "Overhead Press", code: "OHP", best: "145 × 5", change: 0, thisMonth: false)],
            battle: .init(lift: "Bench Press", code: "BEN", before: now.addingTimeInterval(-7 * 86_400), beforeWeight: 225,
                          beforeReps: 6, latest: now, latestWeight: 235, latestReps: 5),
            next: .init(lift: "Bench Press", code: "BEN", best: 243, target: 250),
            week: .init(start: week, number: cal.component(.weekOfYear, from: now), days: days, done: 3, target: 4,
                        volume: 41_200, lastVolume: 38_000, sets: 54, lastSets: 60, records: 2),
            month: .init(start: now, marks: "dddrddd", goal: 12))
        return ProgressEntry(date: now, progress: p, today: .sample(now: now), widget: .sample, session: .sample(now: now))
    }
}

/// A calm card for "nothing to show yet".
private struct EmptyCard: View {
    let tag: String
    let title: String
    let line: String

    var body: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: tag) }
            VStack(alignment: .leading, spacing: 9) {
                Spacer(minLength: 0)
                DisplayText(title, size: WS.d32)
                BodyText(line)
            }
            .padding(WS.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }
}

/// Every progress widget: the card, its link, and one element to VoiceOver.
@MainActor private func card<V: View>(_ view: V, url: URL? = nil) -> some View {
    view.accessibilityElement(children: .combine)
        .containerBackground(for: .widget) { CardBackground() }
        .widgetURL(url)
}

// MARK: - A · Workout track (medium)

struct WorkoutTrackWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SessionSnapshot.widgetKind, provider: ProgressProvider()) { entry in
            card(WorkoutTrackView(entry: entry), url: BruutScreen.workout.url)
        }
        .configurationDisplayName("Workout track")
        .description("The workout under way as a line of lifts: done, now and next.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

private struct WorkoutTrackView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        if let session = entry.session, session.isLive(at: entry.date), session.state.total > 0 {
            live(session)
        } else if let today = entry.today, !today.lifts.isEmpty {
            plan(today)
        } else {
            EmptyCard(tag: "Track", title: "No workout", line: "Start one in Bruut to see the track")
        }
    }

    private func live(_ session: SessionSnapshot) -> some View {
        let s = session.state
        let groups = WorkoutTrack.parse(s.track ?? "")
        let current = groups.firstIndex { $0.contains(.current) }
        let codes = session.codes ?? groups.indices.map { "\($0 + 1)" }
        let nodes = codes.indices.map { i -> LiftNode.Kind in
            if i == current { return .now }
            if groups.indices.contains(i), groups[i].allSatisfy({ $0 == .done || $0 == .record }) { return .done }
            return .next
        }
        return VStack(spacing: 0) {
            CardHeader {
                Text(session.start, style: .timer)
                    .font(WS.display(WS.tag, .heavy))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 96, alignment: .trailing)
            }
            VStack(spacing: 0) {
                HStack {
                    LabelText([WidgetText.tag(session.name), current.map { "Lift \($0 + 1) of \(codes.count)" }]
                        .compactMap { $0 }.joined(separator: " · "))
                    Spacer(minLength: 4)
                    BodyText("\(s.done) of \(s.total) sets")
                }
                Spacer(minLength: 0)
                LiftLine(codes: codes, kinds: nodes)
                Spacer(minLength: 0)
                HStack(alignment: .lastTextBaseline) {
                    HStack(alignment: .lastTextBaseline, spacing: 10) {
                        DisplayText(WidgetText.code(s.lift), size: WS.d32)
                        DisplayText(s.load, size: WS.d32)
                    }
                    Spacer(minLength: 6)
                    LabelText(s.phase == .allIn ? "All sets in" : "Set \(s.set) of \(s.of)")
                }
            }
            .padding(.horizontal, WS.margin)
            .padding(.top, 12)
            .padding(.bottom, WS.margin)
        }
    }

    private func plan(_ today: TodaySnapshot) -> some View {
        let codes = today.lifts.map { WidgetText.code($0.name) }
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "Up next") }
            VStack(spacing: 0) {
                HStack {
                    LabelText("\(WidgetText.tag(today.name)) · \(codes.count) lifts")
                    Spacer(minLength: 4)
                    BodyText(today.sizeLine)
                }
                Spacer(minLength: 0)
                LiftLine(codes: codes, kinds: codes.map { _ in .next })
                Spacer(minLength: 0)
                HStack(alignment: .lastTextBaseline) {
                    DisplayText(today.name, size: WS.d32)
                    Spacer(minLength: 6)
                    LabelText("Tap to start")
                }
            }
            .padding(.horizontal, WS.margin)
            .padding(.top, 12)
            .padding(.bottom, WS.margin)
        }
    }
}

/// Lifts as nodes on a line: done green and solid, now white and big
/// (coral is only for buttons), next hollow.
private struct LiftNode {
    enum Kind { case done, now, next }
}

private struct LiftLine: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let codes: [String]
    let kinds: [LiftNode.Kind]

    var body: some View {
        let full = renderingMode == .fullColor
        let shown = Array(codes.prefix(8))
        let doneUpTo = kinds.lastIndex { $0 == .done || $0 == .now } ?? -1
        GeometryReader { g in
            let step = shown.count > 1 ? (g.size.width - 24) / CGFloat(shown.count - 1) : 0
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.white.opacity(0.2)).frame(width: max(0, g.size.width - 24), height: 2)
                    .offset(x: 12, y: 7)
                if doneUpTo > 0 {
                    Rectangle().fill(full ? WS.green : Color.white).frame(width: step * CGFloat(doneUpTo), height: 2)
                        .offset(x: 12, y: 7)
                }
                ForEach(shown.indices, id: \.self) { i in
                    let kind = kinds.indices.contains(i) ? kinds[i] : .next
                    VStack(spacing: 6) {
                        node(kind, full: full)
                        LabelText(shown[i], color: kind == .now ? .white : WS.muted)
                            .fixedSize()
                    }
                    .frame(width: 44)
                    .offset(x: 12 + step * CGFloat(i) - 22, y: kind == .now ? -1 : 1)
                }
            }
        }
        .frame(height: 34)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func node(_ kind: LiftNode.Kind, full: Bool) -> some View {
        switch kind {
        case .done: Circle().fill(full ? WS.green : Color.white).frame(width: 12, height: 12)
        case .now: Circle().fill(Color.white).frame(width: 16, height: 16)
                .overlay { Circle().stroke(WS.card, lineWidth: 3) }
        case .next: Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 2).frame(width: 12, height: 12)
        }
    }
}

// MARK: - D + E · Plate load and rest (small): StandBy's night partner

struct SessionSmallWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SessionSnapshot.smallKind, provider: ProgressProvider()) { entry in
            card(SessionSmallView(entry: entry), url: BruutScreen.workout.url)
        }
        .configurationDisplayName("Plate load")
        .description("During a workout: the plates for the next set, or the rest countdown.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

private struct SessionSmallView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        let mode = InkMode(renderingMode)
        if let session = entry.session, session.isLive(at: entry.date), session.state.total > 0 {
            let s = session.state
            if s.phase == .resting, let start = s.restStarts, let end = s.restEnds, start < end, end > entry.date {
                rest(s, range: start...end, mode: mode)
            } else if let plates = s.plates, !plates.isEmpty {
                load(s, plates: plates, mode: mode)
            } else {
                nextSet(s, mode: mode)
            }
        } else {
            EmptyCard(tag: "Load", title: "No workout", line: "Plates show here mid-workout")
        }
    }

    /// The rest countdown; at night in StandBy, one number on black.
    private func rest(_ s: WorkoutActivityAttributes.ContentState, range: ClosedRange<Date>, mode: InkMode) -> some View {
        VStack(spacing: 0) {
            CardHeader(line: mode != .vibrant) { TagText(text: "Rest") }
            VStack(alignment: .leading, spacing: 10) {
                Spacer(minLength: 0)
                LabelText("Rest · \(WidgetText.code(s.lift)) next", color: mode.grey)
                Text(timerInterval: range, countsDown: true)
                    .font(WS.display(WS.d64))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: WS.d64 * 0.8)
            }
            .padding(WS.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    /// Plates a side, drawn as the icon's slanted bars.
    private func load(_ s: WorkoutActivityAttributes.ContentState, plates: [Double], mode: InkMode) -> some View {
        let weight = s.load.split(separator: " ").first.map { String($0) } ?? s.load
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "Load") }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom) {
                    PlatesView(plates: plates, scale: 0.66)
                    Spacer(minLength: 4)
                    LabelText("a side", color: mode.grey)
                }
                Spacer(minLength: 0)
                HStack(alignment: .lastTextBaseline, spacing: 7) {
                    DisplayText(weight, size: WS.d44)
                    LabelText("lb", color: mode.grey)
                }
                BodyText(WidgetText.plates(plates), color: mode.grey).padding(.top, 9)
            }
            .padding(.horizontal, WS.margin)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
    }

    private func nextSet(_ s: WorkoutActivityAttributes.ContentState, mode: InkMode) -> some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: WidgetText.code(s.lift)) }
            VStack(alignment: .leading, spacing: 9) {
                Spacer(minLength: 0)
                LabelText(s.phase == .allIn ? "All sets in" : "Set \(s.set) of \(s.of)", color: mode.grey)
                DisplayText(s.phase == .allIn ? "Finish" : s.load, size: WS.d44)
            }
            .padding(WS.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }
}

// MARK: - B · Week at a glance (medium)

struct WeekGlanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "week", provider: ProgressProvider()) { entry in
            card(WeekGlanceView(entry: entry), url: BruutScreen.calendar.url)
        }
        .configurationDisplayName("Week")
        .description("Seven days, Monday first: green when trained, gold on a record day.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

private struct WeekGlanceView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        if let week = entry.progress?.week {
            let full = renderingMode == .fullColor
            let cal = Calendar.autoupdatingCurrent
            VStack(spacing: 0) {
                CardHeader { TagText(text: "Week \(week.number)") }
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        ForEach(week.days.indices, id: \.self) { i in
                            let d = week.days[i]
                            let isToday = cal.isDate(d.day, inSameDayAs: entry.date)
                            VStack(spacing: 7) {
                                LabelText(String(d.day.formatted(.dateTime.weekday(.narrow))), color: isToday ? .white : WS.muted)
                                tile(d, today: isToday, full: full)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    HStack(alignment: .lastTextBaseline) {
                        HStack(alignment: .lastTextBaseline, spacing: 8) {
                            DisplayText("\(week.done) of \(week.target)", size: WS.code)
                            BodyText(week.done >= week.target ? "done · on target" : "done · \(week.target - week.done) to go")
                        }
                        Spacer(minLength: 6)
                        if week.volume > 0 { BodyText("\(WidgetText.short(week.volume)) lb") }
                    }
                }
                .padding(.horizontal, WS.margin)
                .padding(.top, 12)
                .padding(.bottom, WS.margin)
            }
        } else {
            EmptyCard(tag: "Week", title: "Your week", line: "Finish a workout to fill the week")
        }
    }

    @ViewBuilder
    private func tile(_ d: ProgressSnapshot.WeekDay, today: Bool, full: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack(alignment: .topTrailing) {
            if let code = d.code {
                shape.fill(full ? WS.green : Color.white.opacity(0.85)).widgetAccentable()
                DisplayText(code, size: 17, color: full ? WS.greenInk : WS.card)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if d.record { PlateGlyph(size: 10, color: full ? WS.goldInk : WS.card).padding(3) }
            } else if today {
                shape.strokeBorder(Color.white, lineWidth: 1.5)
            } else {
                shape.fill(Color.white.opacity(0.06))
            }
        }
        .frame(height: 42)
    }
}

// MARK: - C · Next record (small)

struct NextRecordWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next-record", provider: ProgressProvider()) { entry in
            card(NextRecordView(entry: entry), url: BruutScreen.calendar.url)
        }
        .configurationDisplayName("Next record")
        .description("The next round number above your best on the lift you trained last.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

private struct NextRecordView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        if let n = entry.progress?.next {
            let mode = InkMode(renderingMode)
            let gold = mode.color(WS.gold)
            VStack(spacing: 0) {
                CardHeader { TagText(text: n.code) }
                VStack(alignment: .leading, spacing: 0) {
                    LabelText("Next record", color: gold)
                    Spacer(minLength: 0)
                    HStack(alignment: .bottom, spacing: 7) {
                        DisplayText("\(n.target - n.best)", size: WS.d64)
                        VStack(alignment: .leading, spacing: 6) {
                            DisplayText("lb to", size: WS.d22)
                            DisplayText("\(n.target)", size: WS.d22)
                        }
                        .padding(.bottom, 4)
                    }
                    Spacer(minLength: 0)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(WS.track)
                            Capsule().fill(gold).frame(width: g.size.width * Milestone.progress(best: n.best, target: n.target))
                                .widgetAccentable()
                        }
                    }
                    .frame(height: 5)
                    HStack {
                        BodyText("best \(n.best)", color: mode.grey)
                        Spacer(minLength: 4)
                        BodyText("\(n.target)", color: mode.grey)
                    }
                    .padding(.top, 7)
                }
                .padding(.horizontal, WS.margin)
                .padding(.top, 12)
                .padding(.bottom, 14)
            }
        } else {
            EmptyCard(tag: "Record", title: "Next record", line: "Log a weighted lift first")
        }
    }
}

// MARK: - 13 · Record board (large, Lock Screen)

struct RecordBoardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "records", provider: ProgressProvider()) { entry in
            card(RecordBoardView(entry: entry), url: BruutScreen.calendar.url)
        }
        .configurationDisplayName("Record board")
        .description("Your heaviest lifts, their change since last month, gold when set this month.")
        .supportedFamilies([.systemLarge, .accessoryRectangular, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

private struct RecordBoardView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        let rows = entry.progress?.board ?? []
        let mode = InkMode(renderingMode)
        switch family {
        case .accessoryCircular:
            if let top = rows.first {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) {
                        PlateGlyph(size: 12, color: .white)
                        DisplayText(top.best.split(separator: " ").first.map { String($0) } ?? top.best, size: WS.d22)
                        LabelText(top.code, color: WS.vibrantGrey)
                    }
                }
            } else {
                ZStack { AccessoryWidgetBackground(); Glyph("plate", size: 22) }
            }
        case .accessoryRectangular:
            VStack(spacing: 2) {
                if rows.isEmpty { LabelText("Records"); BodyText("Log a lift to start", color: .white) }
                ForEach(Array(rows.prefix(3).enumerated()), id: \.offset) { i, r in
                    HStack(spacing: 6) {
                        DisplayText(r.code, size: 17).frame(width: 40, alignment: .leading)
                        BodyText(r.best, size: WS.t15, weight: .semibold, color: .white)
                        Spacer(minLength: 2)
                        if let c = r.change, c > 0 { BodyText("▲\(c)", size: WS.t13, weight: .semibold, color: .white) }
                    }
                    .overlay(alignment: .top) { if i > 0 { WS.vibrantDim.frame(height: 0.5) } }
                }
            }
        default:
            if rows.isEmpty {
                EmptyCard(tag: "Records", title: "Record board", line: "Log a few workouts to fill the board")
            } else {
                VStack(spacing: 0) {
                    CardHeader { TagText(text: "Records") }
                    HStack {
                        BodyText("Top lifts", size: WS.t15, weight: .semibold, color: .white)
                        Spacer(minLength: 8)
                        Text("best set · vs \(Text(entry.progress?.against ?? "").foregroundStyle(.white))")
                            .font(WS.text(WS.t13)).foregroundStyle(mode.grey)
                    }
                    .frame(height: 50)
                    .padding(.horizontal, WS.margin)
                    VStack(spacing: 0) {
                        ForEach(Array(rows.prefix(5).enumerated()), id: \.offset) { i, r in
                            HStack(spacing: 0) {
                                BodyText("\(i + 1)", size: WS.t15, color: mode.grey).frame(width: 28, alignment: .leading)
                                DisplayText(r.code, size: WS.code).frame(width: 76, alignment: .leading)
                                BodyText(r.best, size: WS.t15, weight: .medium, color: .white)
                                Spacer(minLength: 4)
                                change(r.change, mode: mode).frame(width: 48, alignment: .trailing)
                                Group { if r.thisMonth { PlateGlyph(size: 15, color: mode.color(WS.gold)) } }
                                    .frame(width: 30, alignment: .trailing)
                            }
                            .frame(height: WS.rowBoard)
                            .overlay(alignment: .top) { WS.hairline.frame(height: 0.5) }
                        }
                    }
                    .padding(.horizontal, WS.margin)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    @ViewBuilder
    private func change(_ c: Int?, mode: InkMode) -> some View {
        if let c, c > 0 {
            BodyText("▲ \(c)", weight: .semibold, color: mode.color(WS.green))
        } else {
            BodyText("—", weight: .semibold, color: mode.grey)
        }
    }
}

// MARK: - 14 · Battle (medium, Lock Screen)

struct BattleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "battle", provider: ProgressProvider()) { entry in
            card(BattleView(entry: entry), url: BruutScreen.calendar.url)
        }
        .configurationDisplayName("Battle")
        .description("Your last top set on a lift against the time before.")
        .supportedFamilies([.systemMedium, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

private struct BattleView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    /// "+10 lb", "+2 reps", "Same".
    static func gap(_ b: ProgressSnapshot.Battle) -> (text: String, up: Bool) {
        let dw = b.latestWeight - b.beforeWeight
        if dw != 0 { return ("\(dw > 0 ? "+" : "−")\(abs(dw)) lb", dw > 0) }
        let dr = b.latestReps - b.beforeReps
        if dr != 0 { return ("\(dr > 0 ? "+" : "−")\(abs(dr)) \(abs(dr) == 1 ? "rep" : "reps")", dr > 0) }
        return ("Same", false)
    }

    var body: some View {
        let mode = InkMode(renderingMode)
        if let b = entry.progress?.battle {
            let g = Self.gap(b)
            let cal = Calendar.autoupdatingCurrent
            if family == .accessoryRectangular {
                VStack(alignment: .leading, spacing: 2) {
                    LabelText("\(b.code) · vs last", color: WS.vibrantGrey)
                    DisplayText(g.text, size: WS.d32)
                    BodyText("\(b.beforeWeight) × \(b.beforeReps) → \(b.latestWeight) × \(b.latestReps)", color: WS.vibrantGrey)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 0) {
                    CardHeader { TagText(text: b.lift.split(separator: " ").first.map { String($0) } ?? b.code) }
                    HStack(alignment: .bottom, spacing: 0) {
                        side(LabelText(b.before.formatted(.dateTime.day().month(.abbreviated)), color: mode.grey),
                             b.beforeWeight, b.beforeReps, mode: mode, leading: true)
                        VStack(spacing: 12) {
                            BodyText("Top set vs last time", color: mode.grey)
                            DisplayText(g.text, size: WS.d44, color: g.up ? mode.color(WS.green) : .white)
                        }
                        .frame(maxWidth: .infinity)
                        side(LabelText(cal.isDateInToday(b.latest) ? "Today" : b.latest.formatted(.dateTime.day().month(.abbreviated)),
                                       color: .white),
                             b.latestWeight, b.latestReps, mode: mode, leading: false)
                    }
                    .padding(WS.margin)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
        } else if family == .accessoryRectangular {
            VStack(alignment: .leading) { LabelText("Battle"); BodyText("Two sessions of a lift first", color: .white) }
        } else {
            EmptyCard(tag: "Battle", title: "You vs last time", line: "Log a lift twice to see the gap")
        }
    }

    private func side<L: View>(_ label: L, _ w: Int, _ r: Int, mode: InkMode, leading: Bool) -> some View {
        VStack(alignment: leading ? .leading : .trailing, spacing: 0) {
            label
            DisplayText("\(w)", size: WS.d32).padding(.top, 12)
            BodyText("× \(r)", color: mode.grey).padding(.top, 7)
        }
        .frame(width: 72, alignment: leading ? .leading : .trailing)
    }
}

// MARK: - 15 · Week rings (medium)

struct WeekRingsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "rings", provider: ProgressProvider()) { entry in
            card(WeekRingsView(entry: entry), url: BruutScreen.calendar.url)
        }
        .configurationDisplayName("Week rings")
        .description("This week's volume, with workouts, volume and sets against last week as rings.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

private struct WeekRingsView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        if let w = entry.progress?.week {
            let mode = InkMode(renderingMode)
            let rings: [Double] = [
                Double(w.done) / Double(max(1, w.target)),
                w.lastVolume > 0 ? Double(w.volume) / Double(w.lastVolume) : (w.volume > 0 ? 1 : 0),
                w.lastSets > 0 ? Double(w.sets) / Double(w.lastSets) : (w.sets > 0 ? 1 : 0),
            ]
            VStack(spacing: 0) {
                CardHeader { TagText(text: "Week \(w.number)") }
                HStack(spacing: 18) {
                    Rings(values: rings, full: mode.isFull).frame(width: 98, height: 98)
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .lastTextBaseline, spacing: 5) {
                            DisplayText(WidgetText.short(w.volume), size: WS.d64)
                            DisplayText("lb", size: WS.d22, color: mode.grey)
                        }
                        HStack(spacing: 20) {
                            stat("\(w.done)/\(w.target)", "workouts", mode: mode)
                            stat("\(w.sets)", "sets", mode: mode)
                            if w.records > 0 {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 5) {
                                        PlateGlyph(size: 14, color: mode.color(WS.gold))
                                        DisplayText("\(w.records)", size: WS.d22)
                                    }
                                    LabelText(w.records == 1 ? "record" : "records", color: mode.grey)
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, WS.margin)
                .frame(maxHeight: .infinity)
            }
        } else {
            EmptyCard(tag: "Week", title: "Week rings", line: "Finish a workout to start the rings")
        }
    }

    private func stat(_ v: String, _ l: String, mode: InkMode) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            DisplayText(v, size: WS.d22)
            LabelText(l, color: mode.grey)
        }
    }
}

/// Rings, outside in; white until closed, then green.
private struct Rings: View {
    let values: [Double]
    let full: Bool

    var body: some View {
        GeometryReader { g in
            let size = min(g.size.width, g.size.height)
            ZStack {
                ForEach(values.indices, id: \.self) { i in
                    let d = size - CGFloat(i) * 26
                    let v = min(1, max(0, values[i]))
                    Circle().stroke(Color.white.opacity(0.13), lineWidth: 10).frame(width: d - 10, height: d - 10)
                    Circle().trim(from: 0, to: v)
                        .stroke(v >= 1 && full ? WS.green : Color.white, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: d - 10, height: d - 10)
                }
            }
            .frame(width: size, height: size)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 20 · Month (small, Lock Screen circular)

struct MonthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "month", provider: ProgressProvider()) { entry in
            card(MonthView(entry: entry), url: BruutScreen.calendar.url)
        }
        .configurationDisplayName("Month")
        .description("One dot per workout of the month's goal (your weekly target × the month's weeks).")
        .supportedFamilies([.systemSmall, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

private struct MonthView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        if let m = entry.progress?.month {
            let marks = Array(m.marks)
            let done = marks.count
            let pct = Int((Double(done) / Double(max(1, m.goal)) * 100).rounded())
            if family == .accessoryCircular {
                ZStack {
                    ForEach(0..<min(m.goal, 24), id: \.self) { i in
                        let a = Double(i) / Double(max(1, min(m.goal, 24))) * 2 * .pi - .pi / 2
                        Circle().fill(i < done ? Color.white : WS.vibrantDim)
                            .frame(width: 6, height: 6)
                            .offset(x: 30 * cos(a), y: 30 * sin(a))
                    }
                    VStack(spacing: 0) {
                        DisplayText("\(done)", size: WS.d22)
                        LabelText("of \(m.goal)", color: WS.vibrantGrey)
                    }
                }
            } else {
                let mode = InkMode(renderingMode)
                VStack(spacing: 0) {
                    CardHeader { TagText(text: m.start.formatted(.dateTime.month(.abbreviated))) }
                    VStack(alignment: .leading, spacing: 0) {
                        let shown = min(m.goal, 18)
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(0..<((shown + 5) / 6), id: \.self) { r in
                                HStack(spacing: 6) {
                                    ForEach((r * 6)..<min(shown, r * 6 + 6), id: \.self) { i in
                                        dot(i < done ? marks[i] : (i == done ? "n" : "o"), mode: mode)
                                    }
                                }
                            }
                        }
                        Spacer(minLength: 0)
                        DisplayText("\(pct)%", size: WS.d44)
                        BodyText("\(done) of \(m.goal) workouts", color: mode.grey).padding(.top, 9)
                    }
                    .padding(.horizontal, WS.margin)
                    .padding(.top, 12)
                    .padding(.bottom, 14)
                }
            }
        } else if family == .accessoryCircular {
            ZStack { AccessoryWidgetBackground(); Glyph("check", size: 20) }
        } else {
            EmptyCard(tag: "Month", title: "This month", line: "Finish a workout to start")
        }
    }

    @ViewBuilder
    private func dot(_ c: Character, mode: InkMode) -> some View {
        switch c {
        case "r": Circle().fill(mode.color(WS.gold)).frame(width: 13, height: 13)
        case "d": Circle().fill(mode.color(WS.green)).frame(width: 13, height: 13)
        case "n": Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: 13, height: 13)
        default: Circle().fill(Color.white.opacity(0.14)).frame(width: 13, height: 13)
        }
    }
}

// MARK: - 21 · Next up (small) and Today on the Lock Screen

struct NextUpWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next-up", provider: ProgressProvider()) { entry in
            card(NextUpView(entry: entry), url: BruutScreen.workout.url)
        }
        .configurationDisplayName("Next up")
        .description("Today's workout and this week's sessions.")
        .supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

private struct NextUpView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    private var name: String {
        let n = entry.today?.name ?? entry.widget.workoutName
        return n.isEmpty ? "Open Bruut" : n
    }

    private var detail: String { entry.today?.detailLine ?? entry.widget.workoutDetail }

    var body: some View {
        let week = entry.widget.week
        switch family {
        case .accessoryInline:
            Text("\(name) · \(detail.split(separator: "·").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "")")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    IconMarkView(height: 11)
                    LabelText("Today", color: WS.vibrantGrey)
                }
                DisplayText(name, size: WS.d32)
                BodyText(detail, color: WS.vibrantGrey)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            let mode = InkMode(renderingMode)
            VStack(spacing: 0) {
                CardHeader { TagText(text: "Next up") }
                VStack(alignment: .leading, spacing: 0) {
                    if !week.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(week.indices, id: \.self) { i in
                                let next = week.firstIndex(of: false)
                                Capsule().fill(week[i] ? Color.white.opacity(0.4) : (i == next ? Color.white : Color.white.opacity(0.14)))
                                    .frame(height: 4)
                            }
                        }
                        LabelText("This week · \(week.filter { $0 }.count) of \(week.count)", color: mode.grey).padding(.top, 7)
                    }
                    Spacer(minLength: 0)
                    DisplayText(name, size: WS.d44)
                    BodyText(detail, color: mode.grey).padding(.top, 9)
                }
                .padding(WS.margin)
            }
        }
    }
}

// MARK: - The week on the Lock Screen (circular, rectangular, inline)

struct WeekLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "week-lock", provider: ProgressProvider()) { entry in
            card(WeekLockView(entry: entry), url: URL(string: "bruut://home"))
        }
        .configurationDisplayName("This week")
        .description("Sessions this week against your target.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct WeekLockView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProgressEntry

    var body: some View {
        let week = entry.widget.week
        let done = week.filter { $0 }.count
        let target = max(week.count, 1)
        let next = entry.today.map { WidgetText.tag($0.name).capitalized }
        switch family {
        case .accessoryInline:
            Text(week.isEmpty ? "Open Bruut to set your week" :
                    "\(done) of \(target) this week" + (next.map { " · \($0) next" } ?? ""))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    LabelText("Week \(Calendar.autoupdatingCurrent.component(.weekOfYear, from: entry.date))", color: WS.vibrantGrey)
                    Spacer(minLength: 2)
                    if let sets = entry.progress?.week?.sets, sets > 0 { LabelText("\(sets) sets", color: WS.vibrantGrey) }
                }
                HStack(spacing: 6) {
                    ForEach(0..<target, id: \.self) { i in
                        if i < done {
                            Circle().fill(Color.white).frame(width: 15, height: 15)
                        } else {
                            Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: 15, height: 15)
                        }
                    }
                    Spacer(minLength: 2)
                    DisplayText("\(Int((Double(done) / Double(target) * 100).rounded()))%", size: WS.code)
                }
                BodyText("\(done) of \(target) workouts", color: WS.vibrantGrey)
            }
        default:
            ZStack {
                ForEach(0..<target, id: \.self) { i in
                    let gap = 0.025
                    Circle()
                        .trim(from: Double(i) / Double(target) + gap, to: Double(i + 1) / Double(target) - gap)
                        .stroke(i < done ? Color.white : WS.vibrantDim, style: StrokeStyle(lineWidth: 5, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                        .padding(3)
                }
                VStack(spacing: 0) {
                    Glyph("barbell", size: 12)
                    DisplayText("\(done)/\(target)", size: WS.d22)
                    LabelText("Week", color: WS.vibrantGrey)
                }
            }
        }
    }
}
