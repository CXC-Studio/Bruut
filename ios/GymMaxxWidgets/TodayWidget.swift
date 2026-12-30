import AppIntents
import SwiftUI
import WidgetKit

// Today (medium and large) and State (small and medium) in the app's state
// language (round 3): no state is a fill. The state word takes its colour,
// one mark sits in the slot on the right (a ring that closes, a glyph on a
// 14% disc, the gold plate for a record), numbers are white upright
// numerals, the set track shows the workout's shape, and primary is only the
// rounded inset button.

struct TodayEntry: TimelineEntry {
    let date: Date
    /// Nil until the app has written one.
    let today: TodaySnapshot?
    let widget: WidgetSnapshot
    /// The workout under way, when there is one.
    let session: SessionSnapshot?
}

/// Now, then at every midnight the app has saved a day for: today's states
/// end, and the next day's plan or rest shows.
struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, today: TrainingMode.featuresOn ? .sample(now: .now) : nil, widget: TrainingMode.featuresOn ? .sample : .empty, session: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let now = Date.now
        if context.isPreview && TrainingMode.featuresOn {
            completion(TodayEntry(date: now, today: .sample(now: now), widget: .sample, session: nil))
        } else {
            let value = SessionSnapshot.entry(at: now, today: TodaySnapshot.stored(),
                                              widget: WidgetSnapshot.stored() ?? .empty, session: SessionSnapshot.load())
            completion(TodayEntry(date: now, today: value.plan, widget: value.summary, session: value.live))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date.now
        // As written: each entry works out its own day.
        let today = TodaySnapshot.stored()
        let widget = WidgetSnapshot.stored() ?? .empty
        let session = liveSession(SessionSnapshot.load(), at: now)
        var dates = DayClock.marks(after: now)
        if let session, session.isLive(at: now) { dates.append(session.expires) }
        let entries = Set(dates).sorted().map { date in
            let value = SessionSnapshot.entry(at: date, today: today, widget: widget, session: session)
            return TodayEntry(date: date, today: value.plan, widget: value.summary, session: value.live)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// A workout under way, as Today shows it: written in the last 3 hours, not
/// finished, with sets.
func liveSession(_ s: SessionSnapshot?, at now: Date) -> SessionSnapshot? {
    guard let s, s.isLive(at: now) else { return nil }
    return s
}

/// "PSH" style track of a plan: every set to come, grouped by lift.
func planTrack(_ lifts: [TodaySnapshot.PlanLift]) -> String {
    WorkoutTrack.encode(lifts.map { l in Array(repeating: (done: false, record: false), count: max(0, l.sets)) }, current: nil)
}

/// A small stat: a muted glyph, a white numeral, an 11 pt caps unit.
struct InlineStat: View {
    /// Nil where three stats share a medium card with a mark.
    let glyph: String?
    let value: String
    let unit: String

    var body: some View {
        HStack(spacing: 5) {
            if let glyph { Glyph(glyph, size: 14, color: WS.muted) }
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                NumberText(value, size: glyph == nil ? WS.numberAccessory : WS.numberStat).fixedSize()
                LabelText(unit)
            }
        }
    }
}

// MARK: - Today

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodaySnapshot.todayKind, provider: TodayProvider()) { entry in
            TodayView(entry: entry)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(entry.session == nil ? BruutScreen.home.url : URL(string: "bruut://resume"))
        }
        .configurationDisplayName("Today")
        .description("Today's lifts, one tap from starting, the workout under way, and done when you've trained.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

private struct TodayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    private var cal: Calendar { .autoupdatingCurrent }
    private var snap: TodaySnapshot? { entry.today }
    private var large: Bool { family == .systemLarge }

    private var name: String {
        let n = snap?.name ?? entry.widget.workoutName
        return n.isEmpty ? "Open Bruut" : n
    }

    private var weekTag: String {
        if let s = snap, s.programWeek > 0 { return s.deload ? "Deload" : "Week \(s.programWeek)" }
        return "Week \(cal.component(.weekOfYear, from: entry.date))"
    }

    private var setCount: Int { snap?.lifts.reduce(0) { $0 + $1.sets } ?? 0 }

    var body: some View {
        Group {
            if let live = liveSession(entry.session, at: entry.date) {
                if large {
                    ViewThatFits(in: .vertical) {
                        underWay(live, rows: 4)
                        underWay(live, rows: 3)
                    }
                } else {
                    underWay(live, rows: 0)
                }
            } else if let r = snap?.todaysRecord(on: entry.date, calendar: cal) {
                recordDay(r, trained: snap?.todaysTrained(on: entry.date, calendar: cal))
            } else if let t = snap?.todaysTrained(on: entry.date, calendar: cal) {
                trained(t)
            } else if snap?.rests(on: entry.date, calendar: cal) == true {
                rest
            } else if snap == nil {
                // Nothing saved for this day: no plan to name, and no Start.
                VStack(alignment: .leading, spacing: 8) {
                    LabelText("Today")
                    BodyText("No workout summary available", color: .white)
                }
            } else if large {
                // One lift fewer where four don't fit (the small iPhone).
                ViewThatFits(in: .vertical) {
                    planned(rows: 4)
                    planned(rows: 3)
                }
            } else {
                planned(rows: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Planned

    private var firstNote: String? {
        guard let first = snap?.lifts.first else { return nil }
        return "\(first.name) first"
    }

    /// A medium card's ring is too small for its unit, so the header says it.
    private var plannedTag: String {
        large || setCount == 0 ? weekTag : "\(weekTag) · \(setCount) sets"
    }

    private func planned(rows: Int) -> some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: plannedTag) }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: large ? 4 : 6) {
                        DisplayText(name, size: large ? WS.titleLarge : WS.titleMedium)
                        if large {
                            BodyText(snap?.sizeLine ?? entry.widget.workoutDetail)
                        } else if let lifts = snap?.lifts, !lifts.isEmpty {
                            // Medium: the track under the title, beside the ring.
                            SetTrackView(track: planTrack(lifts))
                        }
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 4)
                    SlotMarkView(mark: .ring(progress: 0, value: setCount > 0 ? "\(setCount)" : "–", unit: "sets"),
                                 diameter: large ? WS.slotHero : WS.slotMedium)
                }
                .padding(.top, 6)
                if large, let lifts = snap?.lifts, !lifts.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(lifts.prefix(rows).enumerated()), id: \.offset) { _, lift in
                            PlanRow(lift: lift, status: nil)
                        }
                    }
                    .padding(.top, 10)
                }
                Spacer(minLength: large ? 6 : 0)
                if large, let lifts = snap?.lifts, !lifts.isEmpty {
                    SetTrackView(track: planTrack(lifts))
                    SetTrackFoot(leading: lifts.count > rows ? "+\(lifts.count - rows) more \(lifts.count - rows == 1 ? "lift" : "lifts")" : "\(lifts.count) lifts",
                                 trailing: "\(setCount) sets")
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, large ? 8 : 6)
            Button(intent: StartWorkoutIntent()) {
                ActionButtonFace(title: "Start", note: firstNote, trailing: .play, size: large ? .large : .medium)
            }
            .buttonStyle(.plain)
            .padding([.horizontal, .bottom], WS.buttonInset)
            .accessibilityLabel("Start workout")
        }
    }

    // MARK: Under way

    private func underWay(_ live: SessionSnapshot, rows: Int) -> some View {
        let s = live.state
        let groups = WorkoutTrack.parse(s.track ?? "")
        let current = groups.firstIndex { $0.contains(.current) }
        return VStack(spacing: 0) {
            CardHeader { TagText(text: large ? "Under way" : "\(s.done) of \(s.total) sets") }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: large ? 4 : 6) {
                        DisplayText(live.name, size: large ? WS.titleLarge : WS.titleMedium)
                        if large {
                            BodyText(s.resumeOnly == true || s.phase == .allIn
                                     ? "\(s.done) of \(s.total) sets logged"
                                     : "\(s.done) of \(s.total) sets · next \(s.lift) \(s.labeledLoad)")
                        } else if let t = s.track {
                            SetTrackView(track: t)
                        }
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 4)
                    SlotMarkView(mark: .ring(progress: Double(s.done) / Double(max(1, s.total)), value: "\(s.done)",
                                             unit: "of \(s.total)"), diameter: large ? WS.slotHero : WS.slotMedium)
                }
                .padding(.top, 6)
                if large, let lifts = snap?.lifts, !lifts.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(lifts.prefix(rows).enumerated()), id: \.offset) { i, lift in
                            PlanRow(lift: lift, status: rowStatus(i, groups: groups, current: current, state: s))
                        }
                    }
                    .padding(.top, 10)
                }
                Spacer(minLength: large ? 6 : 0)
                if large, let t = s.track { SetTrackView(track: t) }
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, large ? 8 : 6)
            if let url = URL(string: "bruut://resume") {
                Link(destination: url) {
                    ActionButtonFace(title: "Resume", note: s.pausedElapsed.map { WidgetText.duration($0) },
                                     trailing: s.pausedElapsed == nil ? .resume(s.trainingStart ?? live.start) : .play,
                                     size: large ? .large : .medium)
                }
                .padding([.horizontal, .bottom], WS.buttonInset)
                .accessibilityLabel("Resume workout")
            }
        }
    }

    private func rowStatus(_ i: Int, groups: [[WorkoutTrack.Mark]], current: Int?,
                           state: WorkoutActivityAttributes.ContentState) -> PlanRow.Status {
        guard groups.indices.contains(i) else { return .later }
        let g = groups[i]
        let done = g.filter { $0 == .done || $0 == .record }.count
        if done == g.count, !g.isEmpty { return .done("\(done) of \(g.count)") }
        if i == current { return .now("set \(done + 1) of \(g.count)") }
        return .later
    }

    // MARK: Trained and record

    private func stats(_ t: TodaySnapshot.Trained) -> some View {
        HStack(spacing: large ? 14 : 12) {
            if let sec = t.seconds { InlineStat(glyph: large ? "clock" : nil, value: "\(max(1, Int((Double(sec) / 60).rounded())))", unit: "min") }
            InlineStat(glyph: large ? "stack" : nil, value: "\(t.sets)", unit: "sets")
            if t.volume > 0 { InlineStat(glyph: large ? "barbell" : nil, value: WidgetText.number(Units.whole(t.volume)), unit: Units.current.symbol) }
        }
    }

    /// The plan that's next, under a hairline: what comes after today.
    private var nextFoot: some View {
        VStack(spacing: 8) {
            WS.hairline.frame(height: 0.5)
            HStack {
                LabelText("Up next")
                Spacer(minLength: 6)
                BodyText(snap.map { "\($0.name) · \($0.lifts.count) lifts · \(setCount) sets" } ?? "", weight: .semibold)
            }
        }
    }

    private func trained(_ t: TodaySnapshot.Trained) -> some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: "Today") }
            VStack(alignment: .leading, spacing: 0) {
                if large {
                    StateHeadline(kind: .trained, words: ["Trained"], line: nil,
                                  mark: .ring(progress: 1), diameter: WS.slotHero)
                        .padding(.top, 6)
                    stats(t).padding(.top, 2)
                } else {
                    compactState("Trained", kind: .trained, line: nil, stats: t, mark: .ring(progress: 1))
                }
                Spacer(minLength: 0)
                if large, let lifts = snap?.lifts, !lifts.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(lifts.prefix(4).enumerated()), id: \.offset) { _, lift in
                            PlanRow(lift: lift, status: .later)
                        }
                    }
                    Spacer(minLength: 0)
                }
                nextFoot
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, large ? 14 : 12)
        }
    }

    /// A medium card's state: the word, its line and the day's stats,
    /// beside the mark.
    private func compactState(_ word: String, kind: WidgetStateKind, line: String?, stats t: TodaySnapshot.Trained?,
                              mark: SlotMark) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                StateWord(text: word, kind: kind, size: WS.titleMedium)
                if let line { StateLineText(text: line) }
                if let t { stats(t) }
            }
            Spacer(minLength: 0)
            SlotMarkView(mark: mark, diameter: WS.slotMedium)
        }
        .padding(.top, 4)
    }

    /// The program rests today: the state, and the workout after it. No
    /// Start: Home's Train anyway is a second thought too.
    private var rest: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: weekTag) }
            VStack(alignment: .leading, spacing: 0) {
                if large {
                    StateHeadline(kind: .rest, words: ["Rest"], line: nil, mark: .disc(.rest), diameter: WS.slotHero)
                        .padding(.top, 6)
                } else {
                    compactState("Rest", kind: .rest, line: nil, stats: nil, mark: .disc(.rest))
                }
                Spacer(minLength: 0)
                if large, let lifts = snap?.lifts, !lifts.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(lifts.prefix(4).enumerated()), id: \.offset) { _, lift in
                            PlanRow(lift: lift, status: .later)
                        }
                    }
                    Spacer(minLength: 0)
                }
                nextFoot
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, large ? 14 : 12)
        }
    }

    private func recordDay(_ line: String, trained t: TodaySnapshot.Trained?) -> some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: "Today") }
            VStack(alignment: .leading, spacing: 0) {
                if large {
                    StateHeadline(kind: .record, words: ["New record"], line: line, mark: .plate, diameter: 64)
                        .padding(.top, 4)
                    if let t { stats(t).padding(.top, 10) }
                } else {
                    compactState("New record", kind: .record, line: line, stats: t, mark: .plate)
                }
                Spacer(minLength: 0)
                // With a record's line and the day's stats, a medium card is full.
                if large || t == nil { nextFoot }
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, large ? 14 : 12)
        }
    }

}

/// One lift: glyph · name · sets × reps (or its progress) · top set.
private struct PlanRow: View {
    enum Status { case done(String), now(String), later }

    let lift: TodaySnapshot.PlanLift
    let status: Status?

    var body: some View {
        let dim: Bool = { if case .later? = status { return true } else { return false } }()
        HStack(spacing: 0) {
            Glyph(lift.glyph, size: 20, color: Color(white: 0.72)).frame(width: 32, alignment: .leading)
            BodyText(lift.name, size: WS.t15, weight: .medium, color: .white)
            Spacer(minLength: 6)
            Group {
                switch status {
                case .done(let t)?: BodyText(t, weight: .semibold, color: WS.green)
                case .now(let t)?: BodyText(t, weight: .semibold, color: .white)
                default: BodyText(lift.scheme)
                }
            }
            .frame(width: 70, alignment: .trailing)
            BodyText(lift.top.isEmpty ? "–" : lift.top, size: WS.t15, weight: .semibold, color: .white)
                .frame(width: 66, alignment: .trailing)
            if case .done? = status {
                CheckStroke().stroke(WS.green, style: StrokeStyle(lineWidth: 2, lineCap: .square))
                    .frame(width: 14, height: 14)
                    .padding(.leading, 4)
            }
        }
        .opacity(dim ? 0.55 : 1)
        .frame(height: WS.rowToday)
        .overlay(alignment: .top) { WS.hairline.frame(height: 0.5) }
    }
}

// MARK: - State

struct StateWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodaySnapshot.stateKind, provider: TodayProvider()) { entry in
            StateView(entry: entry)
                .containerBackground(for: .widget) { CardBackground() }
        }
        .configurationDisplayName("Latest")
        .description("Your latest record, workout or streak.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct StateView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    var body: some View {
        let state = DayState.pick(today: entry.today, widget: entry.widget, now: entry.date, calendar: .autoupdatingCurrent)
        StateCard(state: state, today: entry.today, week: entry.widget.week, date: entry.date, size: family)
    }
}

/// One state as a card: the header, the word in its colour with its line,
/// and the mark in the slot. Shared by Latest and the Lock Screen's older
/// Steps shortcut and Streak kinds.
struct StateCard: View {
    let state: DayState
    let today: TodaySnapshot?
    var week: [Bool] = []
    let date: Date
    var size: WidgetFamily

    private var small: Bool { size == .systemSmall }

    private struct Look {
        var tag: String
        var kind: WidgetStateKind
        var words: [String]
        var line: String
        var mark: SlotMark
        var url: URL?
    }

    private var weekRing: SlotMark {
        let done = week.filter { $0 }.count
        return .ring(progress: Double(done) / Double(max(1, week.count)), value: "\(done)", unit: "of \(week.count)")
    }

    /// "62 min · 18 sets": what fits a small card.
    private static func shortLine(_ t: TodaySnapshot.Trained) -> String {
        let sets = "\(t.sets) \(t.sets == 1 ? "set" : "sets")"
        return t.seconds.map { "\(WidgetText.minutes($0)) · \(sets)" } ?? sets
    }

    private var look: Look {
        switch state {
        case .record(let line):
            return Look(tag: "Record", kind: .record, words: ["New record"],
                        line: small ? line.replacingOccurrences(of: " Press", with: "") : line, mark: .plate,
                        url: BruutScreen.calendar.url)
        case .trained(let t):
            return Look(tag: "Today", kind: .trained, words: ["Trained"], line: small ? Self.shortLine(t) : TodaySnapshot.trainedLine(t),
                        mark: .ring(progress: 1), url: BruutScreen.calendar.url)
        case .streak:
            let left = max(0, week.count - week.filter { $0 }.count)
            return Look(tag: "Streak", kind: .streak, words: [], line: left > 0 ? "\(left) more this week" : "On target this week",
                        mark: weekRing, url: URL(string: "bruut://home"))
        case .deload(let week):
            return Look(tag: week > 0 ? "Week \(week)" : "Deload", kind: .deload, words: ["Deload"],
                        line: "Same lifts, lighter", mark: .disc(.deload), url: today == nil ? BruutScreen.home.url : BruutScreen.plan.url)
        case .upNext(let name, let detail):
            let sets = today?.lifts.reduce(0) { $0 + $1.sets } ?? 0
            return Look(tag: "Up next", kind: .open, words: [name.isEmpty ? "Open Bruut" : name],
                        line: detail.isEmpty ? "Your plan shows here" : (small ? today?.sizeLine ?? detail : detail),
                        mark: .ring(progress: 0, value: sets > 0 ? "\(sets)" : "–", unit: "sets"), url: today == nil ? BruutScreen.home.url : BruutScreen.plan.url)
        }
    }

    var body: some View {
        let l = look
        VStack(spacing: 0) {
            CardHeader { TagText(text: l.tag) }
            Group {
                if small {
                    ZStack(alignment: .bottomLeading) {
                        SlotMarkView(mark: l.mark, diameter: WS.slotSmall)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(.top, 8)
                        block(l, size: WS.titleSmall)
                    }
                    .padding(.horizontal, WS.margin)
                    .padding(.bottom, 14)
                } else if case .streak = state {
                    HStack {
                        block(l, size: WS.titleLarge)
                        Spacer(minLength: 6)
                        SlotMarkView(mark: l.mark, diameter: WS.slotHero)
                    }
                    .padding(.horizontal, WS.margin)
                    .frame(maxHeight: .infinity)
                } else {
                    StateHeadline(kind: l.kind, words: l.words, line: l.line, mark: l.mark,
                                  diameter: l.kind == .record ? 64 : WS.slotHero)
                        .padding(.horizontal, WS.margin)
                        .frame(maxHeight: .infinity)
                }
            }
        }
        .widgetURL(l.url)
        .accessibilityElement(children: .combine)
    }

    /// The word block: the state word(s) in its colour and the line; for
    /// the streak, the number and "weeks in a row".
    @ViewBuilder
    private func block(_ l: Look, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: small ? 4 : 6) {
            if case .streak(let weeks) = state {
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    NumberText("\(weeks)", size: small ? WS.numberSmall : WS.numberHero).fixedSize()
                    StateWord(text: (weeks == 1 ? "week" : "weeks") + (small ? "" : " in a row"), kind: .streak, size: WS.name)
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(l.words.indices, id: \.self) { i in StateWord(text: l.words[i], kind: l.kind, size: size) }
                }
            }
            StateLineText(text: l.line, size: small ? WS.t13 : WS.t15)
        }
    }
}

/// A state word in its colour (white on colourless screens).
struct StateWord: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let text: String
    let kind: WidgetStateKind
    var size: CGFloat

    var body: some View {
        DisplayText(text, size: size, color: InkMode(renderingMode).color(StateTint.color(kind)))
            .widgetAccentable()
    }
}

/// The line under a state word: white 78% (opaque grey on the Lock Screen).
struct StateLineText: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let text: String
    var size: CGFloat = WS.t13

    var body: some View {
        BodyText(text, size: size, weight: .semibold,
                 color: InkMode(renderingMode) == .vibrant ? WS.muted : WS.stateLine)
    }
}
