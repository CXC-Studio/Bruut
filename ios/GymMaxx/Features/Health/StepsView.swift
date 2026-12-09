import Charts
import SwiftUI

// MARK: - Steps

/// Steps (DESIGN.md, "Steps"): flat black, no white button, because
/// there is nothing to add. The hero is the tile's count with the goal at
/// the right and what's left in one sentence; the tile's lane straightened
/// into the gauge's place with the upright walker and a tick at your usual
/// by now; distance, floors and today against your usual; the chart by
/// hour, week, month or year with its insights and awards; the last seven
/// days as bars; the goal. With no steps from Apple Health it says the
/// phone counts them, the goal you already set, and the first awards.
struct StepsView: View {
    @State private var store = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var chart = StepChartModel()
    @State private var recovery = Recovery.shared
    @State private var inbox = BadgeInbox.shared
    @State private var tileStyles = HomeTileStyles.shared
    @State private var showsGoal = false
    @AppStorage("stepGoalHitDay") private var celebrated = ""
    @AppStorage("stepCutDismissed") private var cutDismissed = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    /// What the chart's days are built from; they're rebuilt when it changes.
    private var rebuildKey: String {
        "\(history.version)-\(store.loaded)-\(store.count)-\(store.history.count)-\(store.history.first?.steps ?? 0)-\(store.floor)-\(store.sick)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Steps", date: Day.header(HomeDemo.now))
                    .padding(.bottom, 8)
                if store.loaded, !store.hasSteps {
                    quiet
                } else {
                    content
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh(on: .black) {
            await StepsStore.shared.refresh()
            await StepHistory.shared.load(force: true)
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
        .accessibilityIdentifier("stepsPage")
    }

    // MARK: With steps

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepsHero(store: store, usual: chart.usualByNow)
            StepChartCard(model: chart, store: store, history: history)
                .padding(16)
                .aheadTile()
                .padding(.top, 20)
            StepWeekBars(model: chart)
                .padding(.top, 10)
            if let cut = store.cutCheck, (Date.now.timeIntervalSince1970 - cutDismissed > 7 * 86_400) {
                cutCard(cut)
                    .padding(.top, 10)
            }
            StepGoalRow(store: store, model: chart) { showsGoal = true }
                .padding(.top, 10)
            StepSourceNote(store: store)
                .padding(.top, 4)
        }
    }

    // MARK: No steps

    private var quiet: some View {
        let goal = store.goal.goal
        let awards = StepAwards.all(store: store, history: history, remembered: inbox.remembered)
        return VStack(alignment: .leading, spacing: 0) {
            HealthQuietHero(caps: HealthPageWords.stepsQuiet.caps, title: HealthPageWords.stepsQuiet.title,
                            why: HealthPageWords.stepsQuiet.why) {
                HealthConnectPill(recovery: recovery, openURL: openURL)
            }
            .padding(.top, 10)
            VStack(spacing: 0) {
                HealthTileHead(title: "Your goal").padding(.bottom, 4)
                Button { showsGoal = true } label: {
                    HealthRow(icon: "flag.fill", title: "Step goal", sub: "\(store.phase.rawValue) floor, set when you joined") {
                        HealthValue(value: goal > 0 ? goal.formatted() : "Paused", step: .value)
                    }
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) { TileRule() }
                Button { showsGoal = true } label: {
                    HealthRow(icon: "clock.fill", title: "The week", sub: "5 of 7 days at goal keeps it") {
                        HealthQuietValue(text: "Saves \(store.savesLeft)", color: Sprint.muted)
                    }
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) { TileRule() }
                Button { showsGoal = true } label: {
                    HealthRow(icon: "shoeprints.fill", title: "Home tile",
                              sub: tileStyles.walker ? "With the walker" : "Without the walker") {
                        HealthQuietValue(text: tileStyles.steps.title, color: Sprint.muted)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.bottom, 6)
            .aheadTile()
            .padding(.top, 22)
            VStack(spacing: 0) {
                NavigationLink(value: Route.badges) {
                    HealthTileHead(title: "First awards") {
                        HStack(spacing: 5) {
                            Text("All \(awards.count)").foregroundStyle(Color.white).fontWeight(.semibold)
                            Image(systemName: "chevron.right").foregroundStyle(HealthLook.chevron)
                        }
                    }
                }
                .buttonStyle(.plain)
                HStack(alignment: .top) {
                    ForEach(Array(awards.prefix(3).enumerated()), id: \.element.id) { i, a in
                        if i > 0 { Spacer(minLength: Space.g2) }
                        VStack(spacing: 9) {
                            StepMedal(award: a, size: 48)
                                .opacity(0.34)
                                .saturation(0.6)
                            Text(a.info.name)
                                .font(HealthLook.rowSub)
                                .foregroundStyle(Sprint.muted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(width: 96)
                    }
                }
                .padding(.top, 14)
                Text("They count from the day steps arrive, never before.")
                    .font(HealthLook.rowNote)
                    .foregroundStyle(Sprint.faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
            }
            .padding(.horizontal, 16)
            .aheadTile()
            .padding(.top, 10)
        }
        .accessibilityIdentifier("stepsEmpty")
    }

    // MARK: Steps on a cut

    private func cutCard(_ cut: StepsStore.CutCheck) -> some View {
        // The calories only with a body weight you gave; never an assumed one.
        let burn = Loading.bodyweight.map { " is roughly \(cut.kcal(weight: Double($0))) kcal at your weight" } ?? ""
        return VStack(spacing: 0) {
            TileHead(title: "Steps on a cut", trailing: "Bruut noticed")
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    Text("\(cut.percent)%").wide(.screen).foregroundStyle(Sprint.amber)
                    Text("fewer steps a day than eight weeks ago")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("\(cut.drop.formatted()) fewer steps a day\(burn). Walking quietly drops when calories do, and the deficit shrinks with it.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Space.g2) {
                    Button("Set floor to \(max(store.floor, 10_000).formatted())") {
                        store.floor = max(store.floor, 10_000)
                        Feel.entered()
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { cutDismissed = Date.now.timeIntervalSince1970 }
                        Task { await store.refresh() }
                    }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .accessibilityIdentifier("setStepFloor")
                    Button("Not now") { Motion.perform(Motion.glide, reduceMotion: reduceMotion) { cutDismissed = Date.now.timeIntervalSince1970 } }
                        .buttonStyle(.sprint(.secondary, .medium))
                }
            }
            .padding(14)
        }
        .aheadTile()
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

/// Today: the count as the hero (green once the goal is met, gold only for
/// a new best day, which is a record) with the goal at the right, what's
/// left in one sentence, the lane with the walker and your usual by now,
/// then distance, floors and today against your usual.
struct StepsHero: View {
    let store: StepsStore
    let usual: Int?

    private var goal: Int { store.goal.goal }
    private var count: Int { store.count }
    private var met: Bool { (goal > 0) && (count >= goal) }
    private var best: Bool { store.isNewBest }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HealthHero(headline: HealthHeadline(text: store.loaded ? count.formatted() : "–",
                                                color: best ? Sprint.gold : met ? Sprint.green : Color.white),
                       sentence: HealthSentence(sentence)) {
                HealthFigure(caps: "Goal", value: goal > 0 ? goal.formatted() : "Paused")
            }
            StepLane(share: goal > 0 ? Double(count) / Double(goal) : 0,
                     usual: (goal > 0 && !store.sick) ? usual.map { Double($0) / Double(goal) } : nil,
                     goal: goal, met: met)
                .padding(.top, 14)
            let stats = self.stats
            if !stats.isEmpty {
                StatsRow(stats: stats)
                    .padding(.top, 12)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("stepDial")
    }

    private var sentence: Text {
        guard store.loaded else { return Text("Steps come from Apple Health.") }
        if best, goal > 0 {
            let was = store.best?.steps.formatted() ?? ""
            return Text("\(Text("New best day.").foregroundStyle(Sprint.gold)) It was \(was).")
        }
        let line = HealthPageWords.stepsLine(count: count, goal: goal)
        guard let lead = line.lead else { return Text(line.rest) }
        return Text("\(Text(lead).foregroundStyle(Sprint.green))\(line.rest)")
    }

    /// "3.4 mi · 6 floors · ▲ 1,605 vs usual".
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
        if goal > 0 { parts.append(met ? "goal met" : "\((goal - count).formatted()) to go of \(goal.formatted())") }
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

/// The tile's lane straightened into the gauge's place: a 4.5 pt track,
/// today's share white (green at the goal) with the upright walker at its
/// end facing on, a grey tick at your usual by now and the goal's tick at
/// the end, "USUAL BY NOW" and the goal under them.
struct StepLane: View {
    /// Today against the goal, and your usual by now against it.
    let share: Double
    let usual: Double?
    let goal: Int
    let met: Bool

    private static let y: CGFloat = 27
    private static let stroke: CGFloat = 4.5

    var body: some View {
        let lane = HealthLook.lane
        let tick = Sprint.faint
        let ink: Color = met ? Sprint.green : Color.white
        let walkerInk: Color = Color.white
        let bg = Sprint.bg
        let shown = min(max(share, 0), 1)
        let usualShare = usual.map { min(max($0, 0), 1) }
        let laneY = Self.y
        let laneStroke = Self.stroke
        let walking = met
        VStack(alignment: .leading, spacing: 0) {
            Canvas { ctx, size in
                let w = size.width
                let y = laneY
                let sw = laneStroke
                var track = Path()
                track.move(to: CGPoint(x: 2, y: y))
                track.addLine(to: CGPoint(x: w - 2, y: y))
                ctx.stroke(track, with: .color(lane), style: StrokeStyle(lineWidth: sw, lineCap: .round))
                let x = max(2, min(w - 2, CGFloat(shown) * w))
                if shown > 0 {
                    var walked = Path()
                    walked.move(to: CGPoint(x: 2, y: y))
                    walked.addLine(to: CGPoint(x: x, y: y))
                    ctx.stroke(walked, with: .color(ink), style: StrokeStyle(lineWidth: sw, lineCap: .round))
                }
                if let u = usualShare, !walking {
                    let ux = CGFloat(u) * w
                    ctx.fill(Path(roundedRect: CGRect(x: ux - 1.1, y: y - sw / 2 - 2, width: 2.2, height: sw + 4), cornerRadius: 1.1),
                             with: .color(tick))
                }
                if !walking {
                    ctx.fill(Path(roundedRect: CGRect(x: w - 3.2, y: y - sw / 2 - 3, width: 2.2, height: sw + 6), cornerRadius: 1.1),
                             with: .color(tick))
                }
                let h: CGFloat = 26
                let t = WalkerFigure.upright(center: CGPoint(x: x, y: y - sw / 2 - h / 2 - 0.5), height: h)
                WalkerDraw.draw(in: ctx, transform: t, phase: .pi / 2, pose: walking ? .cheer : .walk,
                                color: walkerInk, surface: bg, stroke: WalkerFigure.bigStroke)
            }
            .frame(height: 36)
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    if let u = usualShare, !met, u > 0.12, u < 0.8 {
                        Text("Usual by now")
                            .fixedSize()
                            .position(x: CGFloat(u) * geo.size.width, y: 6)
                    }
                    Text(goal > 0 ? goal.formatted() : "")
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(height: 12)
            .font(HealthLook.gaugeLabel)
            .tracking(0.76)
            .textCase(.uppercase)
            .foregroundStyle(HealthLook.footInk)
            .padding(.top, 4)
        }
        .accessibilityHidden(true)
        .accessibilityIdentifier("stepLane")
    }
}

// MARK: - The last seven days

/// The last seven days as bars, 26 wide r8, oldest first: green met, white
/// short, today dashed, the goal a dashed line labelled "10K", the weekday
/// under each; "3 of 7 at 10,000" at the head. Days before Health's
/// history starts are left out.
struct StepWeekBars: View {
    let model: StepChartModel

    var body: some View {
        let cal = model.calendar
        // Now, or the screenshot walk's moment (-homeNow), as the chart above.
        let today = cal.startOfDay(for: HomeDemo.now)
        let days: [(date: Date, value: StepDayValue?)] = (0..<7).reversed().compactMap { (back: Int) -> (date: Date, value: StepDayValue?)? in
            guard let d = cal.date(byAdding: .day, value: -back, to: today) else { return nil }
            let day = cal.startOfDay(for: d)
            if let first = model.firstDay, day < first { return (day, nil) }
            return (day, model.days[day])
        }
        let goal = model.days[today]?.goal ?? days.compactMap { $0.value?.goal }.last ?? 0
        let met = days.filter { $0.value?.met == true }.count
        let top = max(Double(goal) * 1.7, Double(days.compactMap { $0.value?.steps }.max() ?? 0), 1)
        let h: CGFloat = 72
        VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "Last 7 days",
                           trailing: goal > 0 ? HealthCounts.text([(met, "of 7 at \(goal.formatted())")]) : nil)
            ZStack(alignment: .topLeading) {
                if goal > 0 {
                    let gy = h - CGFloat(Double(goal) / top) * h
                    DashedRule()
                        .stroke(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .frame(height: 1)
                        .offset(y: gy)
                    Text(ProfileGoalsPage.stepsText(goal))
                        .font(HealthLook.gaugeLabel)
                        .tracking(0.6)
                        .foregroundStyle(HealthLook.footInk)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .offset(y: gy - 14)
                }
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                        if i > 0 { Spacer(minLength: 4) }
                        let isToday = i == days.count - 1
                        let steps = d.value?.steps ?? 0
                        let bh = max(4, CGFloat(Double(steps) / top) * h)
                        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                        Group {
                            if isToday {
                                shape.strokeBorder(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5]))
                            } else if d.value == nil {
                                shape.fill(Color.white.opacity(0.05))
                            } else {
                                shape.fill(d.value?.met == true ? Sprint.green : Sprint.primary)
                            }
                        }
                        .frame(width: 26, height: d.value == nil && !isToday ? 4 : bh)
                    }
                }
                .frame(height: h, alignment: .bottom)
            }
            .frame(height: h)
            .padding(.top, 12)
            HStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                    if i > 0 { Spacer(minLength: 4) }
                    Text(String(d.date.formatted(.dateTime.weekday(.narrow))))
                        .font(HealthLook.change)
                        .foregroundStyle(i == days.count - 1 ? Color.white : HealthLook.footInk)
                        .frame(width: 26)
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .padding(.horizontal, 16)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last 7 days")
        .accessibilityValue(days.compactMap { d in
            d.value.map { "\(d.date.formatted(.dateTime.weekday(.wide))) \($0.steps.formatted())\($0.met ? ", goal met" : "")" }
        }.joined(separator: ", "))
        .accessibilityIdentifier("stepDays")
    }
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

/// The goal as one row on a tile: the day streak and the last day the goal
/// was met, the goal at the right. Opens the goal settings.
struct StepGoalRow: View {
    let store: StepsStore
    let model: StepChartModel
    let open: () -> Void

    var body: some View {
        let goal = store.goal.goal
        Button(action: open) {
            HealthRow(icon: "flag.fill", title: "Step goal", sub: detail) {
                HealthValue(value: goal > 0 ? goal.formatted() : "Paused", step: .value)
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.vertical, 4)
            .aheadTile()
        }
        .buttonStyle(.plain)
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Daily goal, \(goal > 0 ? "\(goal.formatted()) steps" : "paused"). \(detail)")
        .accessibilityHint("Opens the goal settings")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("stepGoal")
    }

    /// "1 day streak · goal met Saturday", or the floor before any day met.
    private var detail: String {
        let cal = model.calendar
        let today = cal.startOfDay(for: HomeDemo.now)
        let streak = model.streak == 1 ? "1 day streak" : "\(model.streak) day streak"
        let last = model.days.values.filter { $0.met && !$0.excused && $0.date < today }.map(\.date).max()
        guard let last else { return "\(store.phase.rawValue) floor \(store.floor.formatted())" }
        let when = cal.isDateInYesterday(last) ? "yesterday" : last.formatted(.dateTime.weekday(.wide))
        return "\(streak) · goal met \(when)"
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