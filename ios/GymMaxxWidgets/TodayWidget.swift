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

/// Now, then at the next midnight (today's states end) and 7 AM (readiness).
struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, today: .sample(now: .now), widget: .sample, session: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let now = Date.now
        if context.isPreview {
            completion(TodayEntry(date: now, today: .sample(now: now), widget: .sample, session: nil))
        } else {
            completion(TodayEntry(date: now, today: TodaySnapshot.load(), widget: WidgetSnapshot.load(),
                                  session: SessionSnapshot.load()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date.now
        let today = TodaySnapshot.load()
        let widget = WidgetSnapshot.load()
        let session = SessionSnapshot.load()
        let entries = DayClock.marks(after: now).map { TodayEntry(date: $0, today: today, widget: widget, session: session) }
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

/// A workout under way, as Today shows it: written in the last 3 hours, not
/// finished, with sets.
func liveSession(_ s: SessionSnapshot?, at now: Date) -> SessionSnapshot? {
    guard let s, s.state.phase != .finished, s.state.total > 0, now.timeIntervalSince(s.updated) < 3 * 3600 else { return nil }
    return s
}

/// "PSH" style track of a plan: every set to come, grouped by lift.
func planTrack(_ lifts: [TodaySnapshot.PlanLift]) -> String {
    WorkoutTrack.encode(lifts.map { l in Array(repeating: (done: false, record: false), count: max(0, l.sets)) }, current: nil)
}

/// A small stat: a muted glyph, a white numeral, an 11 pt caps unit.
struct InlineStat: View {
    let glyph: String
    let value: String
    let unit: String

    var body: some View {
        HStack(spacing: 5) {
            Glyph(glyph, size: 14, color: WS.muted)
            NumberText(value, size: 20).fixedSize()
            LabelText(unit)
        }
    }
}

// MARK: - Today

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodaySnapshot.todayKind, provider: TodayProvider()) { entry in
            TodayView(entry: entry)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(BruutScreen.workout.url)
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
                underWay(live)
            } else if let r = snap?.todaysRecord(on: entry.date, calendar: cal) {
                recordDay(r, trained: snap?.todaysTrained(on: entry.date, calendar: cal))
            } else if let t = snap?.todaysTrained(on: entry.date, calendar: cal) {
                trained(t)
            } else if snap?.isRestDay(on: entry.date, calendar: cal) == true {
                restDay
            } else {
                planned
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Planned

    private var firstNote: String? {
        guard let first = snap?.lifts.first else { return nil }
        return "\(first.name) first"
    }

    private var planned: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: weekTag) }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 9) {
                        DisplayText(name, size: WS.d44)
                        if large { BodyText(snap?.sizeLine ?? entry.widget.workoutDetail) }
                    }
                    Spacer(minLength: 4)
                    SlotMarkView(mark: .ring(progress: 0, value: setCount > 0 ? "\(setCount)" : "–", unit: "sets"),
                                 diameter: WS.slotHero)
                }
                .padding(.top, large ? 6 : 8)
                if large, let lifts = snap?.lifts, !lifts.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(lifts.prefix(4).enumerated()), id: \.offset) { _, lift in
                            PlanRow(lift: lift, status: nil)
                        }
                    }
                    .padding(.top, 10)
                }
                Spacer(minLength: 6)
                if let lifts = snap?.lifts, !lifts.isEmpty {
                    SetTrackView(track: planTrack(lifts))
                        .frame(maxWidth: large ? .infinity : 254, alignment: .leading)
                    if large {
                        SetTrackFoot(leading: lifts.count > 4 ? "+\(lifts.count - 4) more \(lifts.count - 4 == 1 ? "lift" : "lifts")" : "\(lifts.count) lifts",
                                     trailing: "\(setCount) sets")
                            .padding(.top, 6)
                    }
                }
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 8)
            Button(intent: StartWorkoutIntent()) {
                ActionButtonFace(title: "Start", note: firstNote, trailing: .play, size: large ? .large : .medium)
            }
            .buttonStyle(.plain)
            .padding([.horizontal, .bottom], WS.buttonInset)
            .accessibilityLabel("Start workout")
        }
    }

    // MARK: Under way

    private func underWay(_ live: SessionSnapshot) -> some View {
        let s = live.state
        let groups = WorkoutTrack.parse(s.track ?? "")
        let current = groups.firstIndex { $0.contains(.current) }
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "Under way") }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 9) {
                        DisplayText(live.name, size: WS.d44)
                        if large {
                            BodyText("\(s.done) of \(s.total) sets · next \(s.lift) \(s.load)")
                        }
                    }
                    Spacer(minLength: 4)
                    SlotMarkView(mark: .ring(progress: Double(s.done) / Double(max(1, s.total)), value: "\(s.done)",
                                             unit: "of \(s.total)"), diameter: WS.slotHero)
                }
                .padding(.top, large ? 6 : 8)
                if large, let lifts = snap?.lifts, !lifts.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(lifts.prefix(4).enumerated()), id: \.offset) { i, lift in
                            PlanRow(lift: lift, status: rowStatus(i, groups: groups, current: current, state: s))
                        }
                    }
                    .padding(.top, 10)
                }
                Spacer(minLength: 6)
                if let t = s.track { SetTrackView(track: t).frame(maxWidth: large ? .infinity : 254, alignment: .leading) }
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 8)
            if let url = BruutScreen.workout.url {
                Link(destination: url) {
                    ActionButtonFace(title: "Resume", trailing: .resume(live.start), size: large ? .large : .medium)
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
        HStack(spacing: 16) {
            if let sec = t.seconds { InlineStat(glyph: "clock", value: "\(max(1, Int((Double(sec) / 60).rounded())))", unit: "min") }
            InlineStat(glyph: "stack", value: "\(t.sets)", unit: "sets")
            if t.volume > 0 { InlineStat(glyph: "barbell", value: WidgetText.number(Units.whole(t.volume)), unit: Units.current.symbol) }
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
                StateHeadline(kind: .trained, words: ["Trained"], line: nil, size: WS.d44,
                              mark: .ring(progress: 1), diameter: WS.slotHero)
                    .padding(.top, 6)
                stats(t).padding(.top, 2)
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
            .padding(.bottom, 14)
        }
    }

    private func recordDay(_ line: String, trained t: TodaySnapshot.Trained?) -> some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: "Today") }
            VStack(alignment: .leading, spacing: 0) {
                StateHeadline(kind: .record, words: ["New record"], line: line, size: WS.d44, mark: .plate, diameter: 64)
                    .padding(.top, 4)
                if let t { stats(t).padding(.top, 10) }
                Spacer(minLength: 0)
                nextFoot
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 14)
        }
    }

    // MARK: Rest

    private var restDay: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: entry.date.formatted(.dateTime.weekday(.abbreviated))) }
            VStack(alignment: .leading, spacing: 0) {
                StateHeadline(kind: .rest, words: ["Rest day"],
                              line: entry.widget.readiness.map { "Readiness \($0) · the week stays on track" } ?? "The week stays on track",
                              size: WS.d44, mark: .disc(.rest), diameter: WS.slotHero)
                    .padding(.top, 6)
                Spacer(minLength: 0)
                nextFoot
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 14)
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
                default: BodyText("\(lift.sets) × \(lift.reps)")
                }
            }
            .frame(width: 70, alignment: .trailing)
            NumberText(lift.top.isEmpty ? "–" : lift.top, size: WS.d22).frame(width: 48, alignment: .trailing)
            if case .done? = status {
                CheckStroke().stroke(WS.green, style: StrokeStyle(lineWidth: 2, lineCap: .square))
                    .frame(width: 14, height: 14)
                    .padding(.leading, 4)
            }
        }
        .opacity(dim ? 0.55 : 1)
        .frame(height: 37)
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
        .configurationDisplayName("State")
        .description("What matters most today: a record, trained, rest, readiness or your streak, in one word and one mark.")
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
/// and the mark in the slot. Shared by State and the Lock Screen's older
/// Readiness and Streak kinds.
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

    private var look: Look {
        switch state {
        case .record(let line):
            return Look(tag: "Record", kind: .record, words: small ? ["New", "record"] : ["New record"],
                        line: small ? line.replacingOccurrences(of: " Press", with: "") : line, mark: .plate,
                        url: BruutScreen.calendar.url)
        case .trained(let t):
            return Look(tag: "Today", kind: .trained, words: ["Trained"], line: TodaySnapshot.trainedLine(t),
                        mark: .ring(progress: 1), url: BruutScreen.calendar.url)
        case .readiness(let band, let score):
            let kind: WidgetStateKind = band == .ready ? .ready : (band == .hold ? .hold : .backOff)
            let line: String = switch band {
            case .ready: "Train as planned"
            case .hold: "Less volume today"
            case .backOff: "10% lighter, or rest"
            }
            return Look(tag: "\(score)", kind: kind, words: [band.word], line: line, mark: .disc(kind),
                        url: URL(string: "bruut://health"))
        case .streak:
            let left = max(0, week.count - week.filter { $0 }.count)
            return Look(tag: "Streak", kind: .streak, words: [], line: left > 0 ? "\(left) more this week" : "On target this week",
                        mark: weekRing, url: URL(string: "bruut://home"))
        case .restDay(let done, let target):
            return Look(tag: date.formatted(.dateTime.weekday(.abbreviated)), kind: .rest, words: ["Rest day"],
                        line: target > 0 ? "\(done) of \(target) done this week" : "Readiness says rest", mark: .disc(.rest),
                        url: URL(string: "bruut://health"))
        case .deload(let week):
            return Look(tag: week > 0 ? "Week \(week)" : "Deload", kind: .deload, words: ["Deload"],
                        line: "Same lifts, lighter", mark: .disc(.deload), url: BruutScreen.workout.url)
        case .upNext(let name, let detail):
            let sets = today?.lifts.reduce(0) { $0 + $1.sets } ?? 0
            return Look(tag: "Up next", kind: .open, words: [name.isEmpty ? "Open Bruut" : name],
                        line: detail.isEmpty ? "Your plan shows here once the app has it." : detail,
                        mark: .ring(progress: 0, value: sets > 0 ? "\(sets)" : "–", unit: "sets"), url: BruutScreen.workout.url)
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
                        block(l, size: WS.d32)
                    }
                    .padding(.horizontal, WS.margin)
                    .padding(.bottom, 14)
                } else if case .streak = state {
                    HStack {
                        block(l, size: WS.d44)
                        Spacer(minLength: 6)
                        SlotMarkView(mark: l.mark, diameter: WS.slotHero)
                    }
                    .padding(.horizontal, WS.margin)
                    .frame(maxHeight: .infinity)
                } else {
                    StateHeadline(kind: l.kind, words: l.words, line: l.line, size: WS.d44, mark: l.mark,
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
    /// the streak, the numeral and WEEKS / IN A ROW.
    @ViewBuilder
    private func block(_ l: Look, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if case .streak(let weeks) = state {
                HStack(alignment: .bottom, spacing: 8) {
                    NumberText("\(weeks)", size: WS.d64).fixedSize()
                    VStack(alignment: .leading, spacing: 2) {
                        StateWord(text: weeks == 1 ? "Week" : "Weeks", kind: .streak, size: WS.d22)
                        StateWord(text: "In a row", kind: .streak, size: WS.d22)
                    }
                    .padding(.bottom, 6)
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
