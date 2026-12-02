import Charts
import SwiftUI

// MARK: - The dial

/// One coral ring that fills, then keeps lapping past the goal so 2x and 3x
/// still mean something. Gold only when today beats your best day.
struct StepDial: View {
    let steps: Int
    let goal: Int
    var gold = false
    var size: CGFloat = 220
    var compact = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: Double = Motion.uiTesting ? 1 : 0

    private var progress: Double { goal > 0 ? Double(steps) / Double(goal) : 0 }
    private var line: CGFloat { compact ? size * 0.12 : size * 0.075 }
    private var laps: Int { max(1, Int(progress.rounded(.up))) }

    var body: some View {
        ZStack {
            Circle().stroke(Sprint.s2, lineWidth: line)
            ForEach(0..<min(laps, 4), id: \.self) { lap in
                let fill = min(1, max(0, progress * drawn - Double(lap)))
                Circle()
                    .trim(from: 0, to: fill)
                    .stroke(tint(lap), style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    // A later lap casts a soft shadow so the overlap reads.
                    .shadow(color: .black.opacity(lap > 0 ? 0.5 : 0), radius: line * 0.3)
            }
            if !compact { center }
        }
        .frame(width: size, height: size)
        .padding(line / 2)
        .task {
            guard drawn == 0 else { return }
            if reduceMotion { drawn = 1; return }
            withAnimation(Motion.reveal) { drawn = 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(goal > 0 ? "\(steps.formatted()) steps of \(goal.formatted())" : "\(steps.formatted()) steps, goal paused")
    }

    private func tint(_ lap: Int) -> Color {
        if gold && lap == laps - 1 && progress >= 1 { return Sprint.gold }
        return lap == 0 ? Sprint.coral : Color(red: 1, green: 0.58, blue: 0.46)
    }

    private var center: some View {
        VStack(spacing: 2) {
            RollNumber(steps, from: 0, font: .numeral(size * 0.24), color: gold ? Sprint.gold : .white)
            Text(goal > 0 ? "of \(goal.formatted())" : "Goal paused").tCap()
            if progress >= 1 {
                Text(progress >= 2 ? "\(Int(progress))x goal" : "Goal hit")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(gold ? Sprint.gold : Sprint.coral)
                    .padding(.top, 2)
            }
        }
    }
}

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
    @State private var drawn: Double = Motion.uiTesting ? 1 : 0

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
                    Text(count.formatted())
                        .bigNumber(76, .black, slanted: true)
                        .foregroundStyle(best ? Sprint.gold : Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(caption)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle((met || best) ? tint : Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                stats
                    .padding(.bottom, 4)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            band
                .padding(.horizontal, 14)
                .padding(.top, Space.g3)
            pace
                .padding(.horizontal, 14)
                .padding(.top, Space.g2)
                .padding(.bottom, 14)
        }
        .boardCard()
        .task {
            guard drawn == 0 else { return }
            Motion.perform(Motion.reveal, reduceMotion: reduceMotion) { drawn = 1 }
        }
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
        VStack(alignment: .leading, spacing: 9) {
            if t.miles > 0 {
                BoardStat(mark: .symbol("figure.walk"), value: t.miles.formatted(.number.precision(.fractionLength(1))), label: "mi")
            }
            if t.floors > 0 {
                BoardStat(mark: .symbol("stairs"), value: "\(t.floors)", label: t.floors == 1 ? "floor" : "floors")
            }
            if t.activeKcal > 0 {
                BoardStat(mark: .symbol("flame.fill"), value: t.activeKcal.formatted(), label: "kcal")
            }
        }
    }

    /// The band to the goal: white while short of it, green once met, gold
    /// on a new best. Full once the goal is passed; the caption says by how much.
    private var band: some View {
        let progress = goal > 0 ? min(1, Double(count) / Double(goal)) : 0
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule().fill(tint)
                    .frame(width: max(progress > 0 ? 8 : 0, geo.size.width * progress * drawn))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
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
                    .font(.numeral(22))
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
                        Picker("Phase", selection: Binding(get: { store.phase }, set: { p in
                            store.phase = p
                            store.floor = p.floor
                            Task { await store.refresh() }
                        })) {
                            ForEach(StepPhase.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 210)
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
            .padding(.horizontal, Space.g4)
            .padding(.top, Space.g5)
            .padding(.bottom, Space.g4)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

/// The Health Today row for steps: a small ring, the number and why the
/// goal is what it is. Opens Steps.
struct StepsSummaryCard: View {
    @State private var store = StepsStore.shared

    var body: some View {
        NavigationLink(value: Route.steps) {
            HStack(spacing: Space.g4) {
                StepDial(steps: store.count, goal: store.goal.goal, gold: store.isNewBest, size: 52, compact: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Steps").tCap()
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        RollNumber(store.count, font: .numeral(28))
                        Text(store.goal.goal > 0 ? "of \(store.goal.goal.formatted())" : "paused").tCap()
                    }
                    Text(store.kind == .normal ? hourLine : store.goal.reason).tSub().lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
            }
            .panel()
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityIdentifier("stepsCard")
        .task { if !store.loaded { await store.connect() } }
    }

    private var hourLine: String {
        let h = Calendar.current.component(.hour, from: .now)
        let now = store.today.hours.indices.contains(h) ? store.today.hours[h] : 0
        return now >= StepRules.hourTarget ? "This hour's 250 is done." : "\(StepRules.hourTarget - now) more this hour keeps you moving."
    }
}
