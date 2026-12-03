import Charts
import SwiftUI

// MARK: - Steps

/// Steps, compact: today as the hero board, the Day / Week / Month / Year
/// chart with its scrub and insights, the cut check when it applies, the
/// awards in one row and the goal as one row that opens its settings.
/// About a screen and a half, in the order the leading step apps use
/// (Pedometer++, Duffy, Stepz, StepsApp): the number, then the chart.
struct StepsView: View {
    @State private var store = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var chart = StepChartModel()
    @State private var showsGoal = false
    @AppStorage("stepGoalHitDay") private var celebrated = ""
    @AppStorage("stepCutDismissed") private var cutDismissed = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What the chart's days are built from; they're rebuilt when it changes.
    private var rebuildKey: String {
        "\(history.version)-\(store.loaded)-\(store.count)-\(store.history.count)-\(store.history.first?.steps ?? 0)-\(store.floor)-\(store.sick)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                StepsHero(store: store, usual: chart.usualByNow)
                StepChartCard(model: chart, store: store, history: history)
                StepDaysBoard(model: chart, history: history)
                if let cut = store.cutCheck, (Date.now.timeIntervalSince1970 - cutDismissed > 7 * 86_400) {
                    cutCard(cut)
                }
                StepAwardsSection()
                StepGoalRow(store: store) { showsGoal = true }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh {
            await StepsStore.shared.refresh()
            await StepHistory.shared.load(force: true)
        }
        .bruutBackground()
        .navigationTitle("Steps")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .minimizingTopBar()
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
            BoardHeader {
                Text("Steps on a cut").boardTag()
            } trailing: {
                Text("Bruut noticed").boardTag(14).foregroundStyle(Sprint.muted)
            }
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    Text("\(cut.percent)%").bigNumber(40).foregroundStyle(Sprint.amber)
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
        .boardCard()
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

/// Today as the lead board: the steps as the hero number with the goal said
/// in words, distance, floors and active energy as icon stats (each only
/// when Health has it), a band to the goal, and today against your usual
/// by this time of day when there's enough history to know it. Green once
/// the goal is met; gold only for a new best day, which is a record.
struct StepsHero: View {
    let store: StepsStore
    let usual: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var goal: Int { store.goal.goal }
    private var count: Int { store.count }
    private var met: Bool { (goal > 0) && (count >= goal) }
    private var best: Bool { store.isNewBest }
    private var tint: Color { best ? Sprint.gold : (met ? Sprint.done : Color.white) }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.g3))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: Space.g3))
        VStack(spacing: 0) {
            BoardHeader {
                Text("Today · \(Date.now.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))").boardTag()
            } trailing: {
                Text(store.sick ? "Sick mode" : "\(store.phase.rawValue) · \(store.floor / 1000)K floor")
                    .boardTag(14)
                    .foregroundStyle(store.sick ? Sprint.amber : Sprint.muted)
            }
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    // The goal met says so in green above the number.
                    if met {
                        Text("Goal met")
                            .font(.displaySection)
                            .textCase(.uppercase)
                            .foregroundStyle(Sprint.done)
                    }
                    Text(count.formatted())
                        .bigNumber(TypeScale.xxl)
                        .foregroundStyle(best ? Sprint.gold : Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(caption)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle((met || best) ? tint : Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                // The ring to the goal, in place of a bar: it closes on a
                // check at the goal. None while the goal is paused.
                if goal > 0 {
                    ProgressRing(progress: Double(count) / Double(goal),
                                 value: "\(min(999, Int((Double(count) / Double(goal) * 100).rounded())))", unit: "%")
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            stats
                .padding(.horizontal, 14)
                .padding(.top, Space.g3)
            pace
                .padding(.horizontal, 14)
                .padding(.top, Space.g2)
                .padding(.bottom, 14)
        }
        .boardCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("stepDial")
    }

    private var caption: String {
        guard goal > 0 else { return "Goal paused · sick mode" }
        if best { return "New best day · was \(store.best?.steps.formatted() ?? "")" }
        if met { return count == goal ? "Goal reached" : "Goal reached · +\((count - goal).formatted())" }
        return "of \(goal.formatted()) · \((goal - count).formatted()) to go"
    }

    @ViewBuilder
    private var stats: some View {
        let t = store.today
        HStack(spacing: Space.g4) {
            if t.miles > 0 {
                IconStat(mark: .symbol("figure.walk"), value: t.miles.formatted(.number.precision(.fractionLength(1))), label: "mi")
            }
            if t.floors > 0 {
                IconStat(mark: .symbol("stairs"), value: "\(t.floors)", label: t.floors == 1 ? "floor" : "floors")
            }
            if t.activeKcal > 0 {
                IconStat(mark: .symbol("flame.fill"), value: t.activeKcal.formatted(), label: "kcal")
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var pace: some View {
        if let usual, (usual > 0), !store.sick {
            let diff = count - usual
            let ahead = diff >= 0
            let by = Date.now.formatted(.dateTime.hour().minute())
            HStack(spacing: 5) {
                Image(systemName: ahead ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                    .font(.system(size: 9, weight: .bold))
                Text("\(abs(diff).formatted()) \(ahead ? "ahead of" : "behind") your usual by \(by)")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(ahead ? Sprint.done : Sprint.muted)
            .monospacedDigit()
        } else {
            HStack {
                Text("From Apple Health")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.faint)
                Spacer(minLength: 0)
            }
        }
    }

    private var spoken: String {
        var parts = ["Today, \(count.formatted()) steps", caption]
        let t = store.today
        if t.miles > 0 { parts.append("\(t.miles.formatted(.number.precision(.fractionLength(1)))) miles") }
        if t.floors > 0 { parts.append("\(t.floors) floors") }
        if t.activeKcal > 0 { parts.append("\(t.activeKcal) active calories") }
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
            let met = rows.filter { $0.value.met }.count
            VStack(spacing: 0) {
                BoardHeader {
                    Text("Last 7 days").boardTag()
                } trailing: {
                    Text("\(met) of \(rows.count) on goal")
                        .boardTag(14)
                        .foregroundStyle(Sprint.muted)
                }
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                    dayRow(row.value, miles: row.miles, isToday: i == 0, last: i == rows.count - 1)
                }
            }
            .boardCard()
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
                Image(systemName: "target")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Sprint.muted)
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily goal").tTitle()
                    Text(detail)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(2)
                }
                Spacer(minLength: Space.g2)
                Text(goal > 0 ? goal.formatted() : "Paused")
                    .font(.numeralRow)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            .frame(minHeight: 60)
            .boardCard()
            .contentShape(.rect)
        }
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

