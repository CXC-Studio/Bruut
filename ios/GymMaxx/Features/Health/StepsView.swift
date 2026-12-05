import Charts
import SwiftUI

// MARK: - Steps

/// Steps (DESIGN.md, "Steps"): flat black, no white button, because
/// there is nothing to add. Today's count, how far is left in one
/// sentence, distance, floors and today against your usual; the chart by
/// hour, week, month or year with its insights and awards; the last seven
/// days as rows; the goal.
struct StepsView: View {
    @State private var store = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var chart = StepChartModel()
    @State private var showsGoal = false
    @State private var scrolled = false
    @AppStorage("stepGoalHitDay") private var celebrated = ""
    @AppStorage("stepCutDismissed") private var cutDismissed = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What the chart's days are built from; they're rebuilt when it changes.
    private var rebuildKey: String {
        "\(history.version)-\(store.loaded)-\(store.count)-\(store.history.count)-\(store.history.first?.steps ?? 0)-\(store.floor)-\(store.sick)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                StepsHero(store: store, usual: chart.usualByNow)
                    .padding(.bottom, Space.g5)
                StepChartCard(model: chart, store: store, history: history)
                    .padding(.bottom, Space.g5)
                StepDaysBoard(model: chart, history: history)
                    .padding(.bottom, Space.g5)
                if let cut = store.cutCheck, (Date.now.timeIntervalSince1970 - cutDismissed > 7 * 86_400) {
                    cutCard(cut)
                        .padding(.bottom, Space.g4)
                }
                StepGoalRow(store: store) { showsGoal = true }
                    .padding(.bottom, Space.g3)
                StepSourceNote(store: store)
            }
            .sprintScreen()
            .padding(.top, 60)
            .padding(.bottom, Space.g8 * 2)
        }
        .scrollIndicators(.hidden)
        .trackScrolled($scrolled, threshold: 110)
        .bruutRefresh {
            await StepsStore.shared.refresh()
            await StepHistory.shared.load(force: true)
        }
        .overlay(alignment: .top) {
            PinnedBackHeader(title: "Steps", scrolled: scrolled) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(store.loaded ? store.count.formatted() : "–").wide(.row).foregroundStyle(Color.white)
                    Text("today").font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                }
                .lineLimit(1)
                .fixedSize()
            }
        }
        .aheadPage()
        .sheet(isPresented: $showsGoal) { StepGoalSheet() }
        .task {
            if !store.loaded { await store.connect() }
            celebrateIfNeeded()
        }
        .task(id: store.loaded) {
            if store.loaded { await history.load() }
        }
        .task(id: rebuildKey) {
            chart.rebuild(store: store, history: history)
        }
    }

    // MARK: Steps on a cut

    private func cutCard(_ cut: StepsStore.CutCheck) -> some View {
        let kcal = cut.kcal(weight: Double(Loading.bodyweight))
        return VStack(spacing: 0) {
            TileHead(title: "Steps on a cut", trailing: "Bruut noticed")
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    Text("\(cut.percent)%").wide(.screen).foregroundStyle(Sprint.amber)
                    Text("fewer steps since your cut started \(cut.since.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("\(cut.drop.formatted()) fewer steps a day is roughly \(kcal) kcal at your weight. Walking quietly drops when calories do, and the deficit shrinks with it.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Space.g2) {
                    Button("Set floor to \(max(store.floor, 10_000).formatted())") {
                        store.floor = max(store.floor, 10_000)
                        Feel.entered()
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { cutDismissed = Date.now.timeIntervalSince1970 }
                        Task { await store.refresh() }
                    }
                    .buttonStyle(.sprint(.primary, .medium))
                    .accessibilityIdentifier("setStepFloor")
                    Button("Not now") { Motion.perform(Motion.glide, reduceMotion: reduceMotion) { cutDismissed = Date.now.timeIntervalSince1970 } }
                        .buttonStyle(.sprint(.secondary, .medium))
                }
            }
            .padding(14)
        }
        .aheadTile(radius: 22)
        .accessibilityIdentifier("stepCut")
    }

    // MARK: Goal hit, once a day

    /// One success haptic the first time today's goal is met.
    private func celebrateIfNeeded() {
        let key = Date.now.formatted(.iso8601.year().month().day())
        let goal = store.goal.goal
        guard (goal > 0), (store.count >= goal), (celebrated != key), !Motion.uiTesting else { return }
        celebrated = key
        Feel.setDone()
    }
}

// MARK: - The hero

/// Today: the count in Unbounded 72 (green once the goal is met, gold only
/// for a new best day, which is a record), one sentence on the goal, and
/// distance, floors and today against your usual by this time of day.
struct StepsHero: View {
    let store: StepsStore
    let usual: Int?

    private var goal: Int { store.goal.goal }
    private var count: Int { store.count }
    private var met: Bool { (goal > 0) && (count >= goal) }
    private var best: Bool { store.isNewBest }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            Text(store.loaded ? count.formatted() : "–")
                .wide(.hero)
                .foregroundStyle(best ? Sprint.gold : met ? Sprint.done : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            MathLine(text: sentence, size: HealthLook.sentence)
            let stats = self.stats
            if !stats.isEmpty {
                StatsRow(stats: stats, step: .figure)
                    .padding(.top, Space.g2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("stepDial")
    }

    private var sentence: Text {
        guard store.loaded else { return Text("Steps come from Apple Health.") }
        guard goal > 0 else { return Text("Goal paused. Sick mode is on.") }
        if best {
            let was = store.best?.steps.formatted() ?? ""
            return Text("\(Text("New best day.").foregroundStyle(Sprint.gold).fontWeight(.heavy)) It was \(was).")
        }
        if met {
            let past = Text((count - goal).formatted()).foregroundStyle(Color.white).fontWeight(.heavy)
            let lead = Text("Goal met.").foregroundStyle(Sprint.done).fontWeight(.heavy)
            return count == goal ? lead : Text("\(lead) \(past) past \(goal.formatted()).")
        }
        let left = Text((goal - count).formatted()).foregroundStyle(Color.white).fontWeight(.heavy)
        return Text("\(left) short of \(goal.formatted()).")
    }

    /// "3.4 mi · 6 floors · ▲ 640 vs usual".
    private var stats: [AheadStat] {
        let t = store.today
        var out: [AheadStat] = []
        if t.miles > 0 { out.append(AheadStat(value: t.miles.formatted(.number.precision(.fractionLength(1))), word: "mi")) }
        if t.floors > 0 { out.append(AheadStat(value: "\(t.floors)", word: t.floors == 1 ? "floor" : "floors")) }
        if let usual, (usual > 0), !store.sick {
            let diff = count - usual
            out.append(AheadStat(value: "\(diff >= 0 ? "▲" : "▼") \(abs(diff).formatted())", word: "vs usual"))
        }
        return out
    }

    private var spoken: String {
        var parts = ["Today, \(count.formatted()) steps"]
        if goal > 0 { parts.append(met ? "goal met" : "\((goal - count).formatted()) short of \(goal.formatted())") }
        let t = store.today
        if t.miles > 0 { parts.append("\(t.miles.formatted(.number.precision(.fractionLength(1)))) miles") }
        if t.floors > 0 { parts.append("\(t.floors) floors") }
        if let usual, (usual > 0), !store.sick {
            let diff = count - usual
            parts.append("\(abs(diff).formatted()) \(diff >= 0 ? "ahead of" : "behind") your usual by now")
        }
        return parts.joined(separator: ". ")
    }
}

// MARK: - The last seven days

/// The last seven days as rows, newest first: the date stacked on the
/// left, the day's state in its colour ("Goal met" green, "2,100 short"
/// white, "Excused" steel) and the steps, goal and distance under it.
/// Days before Health's history starts are left out; nothing shows until
/// there is a day to list.
struct StepDaysBoard: View {
    let model: StepChartModel
    let history: StepHistory

    var body: some View {
        let rows = days
        if !rows.isEmpty {
            VStack(spacing: 0) {
                HealthCaps(title: "Last 7 days")
                    .padding(.bottom, Space.g1)
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                    dayRow(row.value, miles: row.miles, isToday: i == 0, last: i == rows.count - 1)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("stepDays")
        }
    }

    private func dayRow(_ day: StepDayValue, miles: Double?, isToday: Bool, last: Bool) -> some View {
        let words = StepDayWords.row(day, miles: miles, isToday: isToday)
        return DateStack(date: day.date, state: words.state, tone: words.tone, detail: words.detail,
                         divider: !last, isToday: isToday, calendar: model.calendar)
    }

    /// Today back six days, the ones Health has a day for or that come
    /// after its first day, with each day's distance when Health has it.
    private var days: [StepDayRow] {
        let cal = model.calendar
        let today = cal.startOfDay(for: .now)
        let miles = Dictionary(history.days.map { (cal.startOfDay(for: $0.date), $0.miles) }, uniquingKeysWith: { a, _ in a })
        guard let first = model.firstDay else { return [] }
        var out: [StepDayRow] = []
        for back in 0..<7 {
            guard let raw = cal.date(byAdding: .day, value: -back, to: today) else { continue }
            let day = cal.startOfDay(for: raw)
            guard day >= first else { break }
            let value = model.days[day] ?? StepDayValue(date: day, steps: 0, goal: model.days[today]?.goal ?? 0)
            out.append(StepDayRow(value: value, miles: miles[day] ?? nil))
        }
        return out
    }
}

/// One row of `StepDaysBoard`.
private struct StepDayRow: Identifiable {
    let value: StepDayValue
    let miles: Double?
    var id: Date { value.date }
}

// MARK: - Where the steps come from

/// "From Apple Health · Watch and iPhone, counted once" at the foot; a tap
/// says how today splits and why other apps can disagree.
struct StepSourceNote: View {
    let store: StepsStore
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button { Motion.perform(Motion.settle, reduceMotion: reduceMotion) { open.toggle() } } label: {
            Text(open
                 ? "Watch \(store.today.watch.formatted()) + iPhone \(store.today.phone.formatted()) today. Apple Health counts each step once, which is why other apps can disagree. Days before Bruut kept your goal are judged against today's floor."
                 : "From Apple Health · Watch and iPhone, counted once")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Sprint.faint)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: Space.minHit, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("stepSource")
    }
}

// MARK: - The goal

/// The goal as one row: today's goal, why it's what it is, and the week
/// streak. Opens the goal settings.
struct StepGoalRow: View {
    let store: StepsStore
    let open: () -> Void

    var body: some View {
        let goal = store.goal.goal
        Button(action: open) {
            HStack(spacing: Space.g3) {
                GlyphTile(systemName: "target", size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Step goal").font(HealthLook.rowName).foregroundStyle(Color.white)
                    Text(detail)
                        .font(HealthLook.rowNote)
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(2)
                }
                Spacer(minLength: Space.g2)
                Text(goal > 0 ? goal.formatted() : "Paused")
                    .wide(.row)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Sprint.faint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            .frame(minHeight: 60)
            .aheadTile(radius: 22)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Daily goal, \(goal > 0 ? "\(goal.formatted()) steps" : "paused"). \(detail)")
        .accessibilityHint("Opens the goal settings")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("stepGoal")
    }

    private var detail: String {
        let day = store.kind == .normal ? "Normal day" : store.kind.short
        let weeks = store.streak == 1 ? "1 week streak" : "\(store.streak) week streak"
        return "\(day) · \(store.phase.rawValue) floor \(store.floor.formatted()) · \(weeks)"
    }
}

/// The goal's settings: the phase, the floor, sick mode, how the goal bends
/// on leg-recovery and short-sleep days, and the week streak with its saves.
struct StepGoalSheet: View {
    @State private var store = StepsStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let g = store.goal
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Caps(text: "Today's goal")
                        Text(g.goal > 0 ? g.goal.formatted() : "Paused").nL()
                    }
                    Spacer(minLength: Space.g2)
                    CloseButton { dismiss() }
                }
                Text(g.reason).tSub()
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    Row {
                        Text("Phase").tTitle()
                    } trailing: {
                        SegmentedTrack(options: StepPhase.allCases, selected: store.phase, title: { $0.rawValue },
                                       identifier: { "stepPhase-\($0.rawValue)" }, label: "Phase") { p in
                            store.phase = p
                            store.floor = p.floor
                            Task { await store.refresh() }
                        }
                        .frame(width: 228)
                        .accessibilityIdentifier("stepPhase")
                    }
                    Row {
                        TitleSub(title: "Step floor", sub: "Coaches raise it 500 a week on a cut")
                    } trailing: {
                        Stepper(store.floor.formatted(), value: Binding(get: { store.floor }, set: { store.floor = $0; Task { await store.refresh() } }),
                                in: 4_000...20_000, step: 500)
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                            .fixedSize()
                    }
                    Toggle(isOn: Binding(get: { store.sick }, set: { on in
                        store.sick = on
                        Task { await store.refresh() }
                    })) {
                        TitleSub(title: "Sick mode", sub: "Pauses goals and the streak")
                    }
                    .tint(Sprint.done)
                    .padding(.vertical, Space.g3)
                    .accessibilityIdentifier("stepSick")
                }
                .padding(.horizontal, 14)
                .boardCard()
                StepTileStyleBoard()

                VStack(alignment: .leading, spacing: Space.g2) {
                    Caps(text: "How your goal bends")
                    ForEach([StepDayKind.normal, .legDay, .lowSleep, .sick], id: \.self) { k in
                        let v = StepGoal.goal(floor: store.floor, kind: k).goal
                        HStack {
                            Text(k == .normal ? "Normal day" : k == .legDay ? "After heavy legs" : k == .lowSleep ? "After a short night" : "Sick")
                                .font(.subheadline.weight(k == store.kind ? .semibold : .regular))
                                .foregroundStyle(k == store.kind ? Color.white : Sprint.muted)
                            Spacer()
                            Text(v > 0 ? v.formatted() : "Paused").font(.subheadline.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(k == store.kind ? Color.white : Sprint.muted)
                        }
                        .frame(minHeight: 28)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(14)
                .boardCard()
                VStack(alignment: .leading, spacing: Space.g2) {
                    HStack(alignment: .firstTextBaseline) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(store.streak)").bigNumber(34)
                                .foregroundStyle(store.streak > 0 ? Sprint.done : Color.white)
                            Text("week streak").tTitle()
                        }
                        Spacer()
                        Text(store.savesLeft == 1 ? "1 save left" : "\(store.savesLeft) saves left").tCap()
                    }
                    Text("5 of 7 days keeps the week. Leg-recovery and sick days count. Saves are free, never sold.").tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .boardCard()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("stepStreak")
                Text("A new goal applies from today on. Past days keep the goal they had, so your history stays true.").tCap()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g5)
            .padding(.bottom, Space.g4)
        }
        .scrollIndicators(.hidden)
        .bruutSheet()
    }
}

/// How Steps looks on Home and Health: the small widget's three styles,
/// and the walker on Track and Stride.
struct StepTileStyleBoard: View {
    @State private var tileStyles = HomeTileStyles.shared

    var body: some View {
        VStack(spacing: 0) {
            Row {
                Text("Home tile").tTitle()
            } trailing: {
                SegmentedTrack(options: StepsTileStyle.allCases, selected: tileStyles.steps, title: { $0.title },
                               identifier: { "stepsTile-\($0.rawValue)" }, label: "Home tile") { style in
                    tileStyles.setSteps(style)
                }
                .frame(width: 228)
                .accessibilityIdentifier("stepsTileStyle")
            }
            Toggle(isOn: Binding(get: { tileStyles.walker }, set: { tileStyles.setWalker($0) })) {
                TitleSub(title: "Walker", sub: "Walks the lane on Track and the line on Stride")
            }
            .tint(Sprint.done)
            .padding(.vertical, Space.g3)
            .accessibilityIdentifier("stepsTileWalker")
        }
        .padding(.horizontal, 14)
        .boardCard()
    }
}