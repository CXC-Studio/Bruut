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
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var eligibility = ""
    private var canConnect: Bool {
        _ = eligibility
        return ExternalAccess.featuresOn
    }
    @State private var store = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var chart = StepChartModel()
    @State private var access = HealthAccess.shared
    @State private var requesting = false
    @State private var inbox = BadgeInbox.shared
    @State private var tileStyles = HomeTileStyles.shared
    @State private var showsGoal = false
    @State private var showsDays = false
    @AppStorage("stepGoalHitDay") private var celebrated = ""
    @Environment(\.openURL) private var openURL

    /// What the chart's days are built from; they're rebuilt when it changes.
    private var rebuildKey: String {
        "\(history.version)-\(store.revision)-\(store.loaded)-\(store.hasTodayReading)-\(store.count)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Steps", date: Day.header(HomeDemo.now))
                    .padding(.bottom, 8)
                if !canConnect || !access.healthAvailable || (!Motion.uiTesting && access.needsAccess)
                    || (store.loaded && !store.hasSteps && history.days.isEmpty) {
                    quiet
                } else if !store.loaded {
                    ProgressView("Loading steps").padding(.vertical, Space.g4)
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
        .sheet(isPresented: $showsDays) { StepDaysSheet(chart: chart) }
        .task {
            if !store.loaded { await store.refresh() }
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
            StepChartCard(model: chart, store: store, history: history,
                          awards: StepAwards.all(store: store, history: history, remembered: inbox.remembered))
                .padding(16)
                .aheadTile()
                .padding(.top, 20)
            StepWeekBars(model: chart)
                .padding(.top, 10)
            daysButton
            StepGoalRow(store: store, model: chart) { showsGoal = true }
                .padding(.top, 10)
            StepSourceNote(store: store)
                .padding(.top, 4)
        }
    }

    private var daysButton: some View {
        Button { showsDays = true } label: {
            HealthRow(icon: "calendar", title: "Daily totals and goals")
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .aheadTile()
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens readings and original goals by date.")
        .accessibilityIdentifier("stepHistoryList")
        .padding(.top, 10)
    }

    // MARK: No steps

    private var quiet: some View {
        let goal = store.goal.goal
        let awards = StepAwards.all(store: store, history: history, remembered: inbox.remembered)
        let why = !access.healthAvailable ? "Apple Health is unavailable on this device."
            : access.readFailed ? "Apple Health didn’t finish the request. Try connecting again."
            : !Motion.uiTesting && access.needsAccess ? HealthPageWords.stepsQuiet.why
            : "No step readings available. There may be no data, or access may be off."
        return VStack(alignment: .leading, spacing: 0) {
            HealthQuietHero(caps: HealthPageWords.stepsQuiet.caps, title: HealthPageWords.stepsQuiet.title,
                            why: why) {
                if canConnect, access.needsAccess && !Motion.uiTesting {
                    Text(StepPermissionCopy.healthRows.map(\.title).joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button {
                        requesting = true
                        Task {
                            await store.connect()
                            if access.asked { await history.load(force: true) }
                            requesting = false
                        }
                    } label: {
                        HealthPill(title: requesting ? "Connecting…" : "Connect Apple Health")
                    }
                    .buttonStyle(.plain)
                    .disabled(requesting)
                    .accessibilityIdentifier("connectSteps")
                } else if access.healthAvailable, let url = URL(string: "x-apple-health://") {
                    Button { openURL(url) } label: {
                        HealthPill(title: "Open Apple Health")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("reviewStepsAccess")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("stepsEmpty")
            .padding(.top, 10)
            VStack(spacing: 0) {
                HealthTileHead(title: "Your goal").padding(.bottom, 4)
                Button { showsGoal = true } label: {
                    HealthRow(icon: "flag.fill", title: "Step goal", sub: "Adjust your step floor") {
                        HealthValue(value: goal > 0 ? goal.formatted() : "Paused", step: .value)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step goal")
                .accessibilityValue(goal > 0 ? goal.formatted() : "Paused")
                .accessibilityHint("Opens the goal settings")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("stepGoal")
                .overlay(alignment: .bottom) { TileRule() }
                Button { showsGoal = true } label: {
                    HealthRow(icon: "clock.fill", title: "The week", sub: "5 of 7 days at goal keeps it") {
                        HealthQuietValue(text: "Saves \(store.savesLeft)", color: BruutColor.grey1)
                    }
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) { TileRule() }
                Button { showsGoal = true } label: {
                    HealthRow(icon: "shoeprints.fill", title: "Home tile",
                              sub: tileStyles.walker ? "With the walker" : "Without the walker") {
                        HealthQuietValue(text: tileStyles.steps.title, color: BruutColor.grey1)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.bottom, 6)
            .aheadTile()
            .padding(.top, 22)
            if !chart.targets.isEmpty { daysButton }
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
                                .foregroundStyle(BruutColor.grey1)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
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
    }

    // MARK: Goal hit, once a day

    /// One success haptic the first time today's goal is met.
    private func celebrateIfNeeded() {
        let key = Date.now.formatted(.iso8601.year().month().day())
        let goal = store.goal.goal
        guard !NotificationPlanner.isSuppressed, store.kind != .save, (goal > 0), (store.count >= goal), (celebrated != key), !Motion.uiTesting else { return }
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
    private var comparing: Bool { goal > 0 && store.kind != .save && !NotificationPlanner.isSuppressed }
    private var met: Bool { comparing && count >= goal }
    private var best: Bool { comparing && store.isNewBest }

    @Environment(\.dynamicTypeSize) private var type

    /// Health round 06's page pattern: a title block (eyebrow, title, facts;
    /// 8 between them, 16 under), then one card with today's number, the
    /// sentence, the lane and the stats.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HealthTitleBlock(eyebrow: "Today · from Apple Health", title: "Steps", facts: facts)
            VStack(alignment: .leading, spacing: 0) {
                HomeNumberLine(number: store.hasTodayReading ? count.formatted() : "–", unit: "steps", size: 34)
                    .progressLine()
                sentence
                    .font(HomeType.font(15, .semibold, type))
                    .foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                    .progressLine()
                StepLane(share: goal > 0 ? Double(count) / Double(goal) : 0,
                         usual: comparing ? usual.map { Double($0) / Double(goal) } : nil,
                         goal: goal, met: met)
                    .padding(.top, 14)
                let stats = self.stats
                if !stats.isEmpty {
                    StatsRow(stats: stats)
                        .padding(.top, 12)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeOpenSurface()
            .padding(.top, 16)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("stepDial")
        }
    }

    /// "7,412 of 8,000 · 3.4 mi".
    private var facts: String {
        guard store.hasTodayReading else { return "No reading yet today" }
        var parts = [goal > 0 && comparing ? "\(count.formatted()) of \(goal.formatted())" : "\(count.formatted()) steps"]
        if let miles = store.today.miles, miles > 0 {
            parts.append("\(miles.formatted(.number.precision(.fractionLength(1)))) mi")
        }
        return parts.joined(separator: " · ")
    }

    private var sentence: Text {
        guard store.hasTodayReading else { return Text("No step reading available today.") }
        if store.kind == .save { return Text("Saved for your streak today.") }
        if NotificationPlanner.isSuppressed { return Text("Steps recorded today.") }
        if best, goal > 0 {
            let was = store.best?.steps.formatted() ?? ""
            return Text("\(Text("Best in the last 70 days.").foregroundStyle(BruutColor.gold)) It was \(was).")
        }
        let line = HealthPageWords.stepsLine(count: count, goal: goal)
        guard let lead = line.lead else { return Text(line.rest) }
        return Text("\(Text(lead).foregroundStyle(BruutColor.green))\(line.rest)")
    }

    /// "3.4 mi · 6 floors · ▲ 1,605 vs usual".
    private var stats: [AheadStat] {
        guard store.hasTodayReading else { return [] }
        let t = store.today
        var out: [AheadStat] = []
        if let miles = t.miles, miles > 0 { out.append(AheadStat(value: miles.formatted(.number.precision(.fractionLength(1))), word: "mi")) }
        if t.floors > 0 { out.append(AheadStat(value: "\(t.floors)", word: t.floors == 1 ? "floor" : "floors")) }
        if let usual, (usual > 0), comparing {
            let diff = count - usual
            out.append(AheadStat(value: "\(diff >= 0 ? "▲" : "▼") \(abs(diff).formatted())", word: "vs usual"))
        }
        return out
    }

    private var spoken: String {
        guard store.hasTodayReading else { return "No step reading available today." }
        var parts = ["Today, \(count.formatted()) steps"]
        if store.kind == .save { parts.append("Saved for your streak today") }
        else if store.sick { parts.append("Goal paused") }
        else if comparing { parts.append(met ? "goal met" : "\((goal - count).formatted()) to go of \(goal.formatted())") }
        let t = store.today
        if let miles = t.miles, miles > 0 { parts.append("\(miles.formatted(.number.precision(.fractionLength(1)))) miles") }
        if t.floors > 0 { parts.append("\(t.floors) floors") }
        if let usual, (usual > 0), comparing {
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
        let ink: Color = met ? BruutColor.green : Color.white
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

/// Keep empty slots on their dates and draw a rule only for a common goal.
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
        let judged = days.compactMap { $0.value }.filter { !$0.excused && $0.goal > 0 }
        let goals = Set(judged.map(\.goal))
        let allJudged = judged.count == days.compactMap { $0.value }.count
        let goal = goals.count == 1 && allJudged ? goals.first ?? 0 : 0
        let met = judged.filter { $0.met }.count
        let top = max(Double(goal) * 1.7, Double(days.compactMap { $0.value?.steps }.max() ?? 0), 1)
        let h: CGFloat = 72
        VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "Last 7 days",
                           trailing: judged.isEmpty ? nil : HealthCounts.text([(met, "of \(judged.count) at goal")]))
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
                                shape.fill(d.value?.excused == true ? BruutColor.grey1 : d.value?.met == true ? BruutColor.green : Sprint.primary)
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
        .accessibilityValue(days.map { day -> String in
            let name = day.date.formatted(.dateTime.weekday(.wide))
            guard let value = day.value else { return "\(name), no reading" }
            let result = value.excused ? "excused" : value.goal == 0 ? "no goal recorded"
                : "goal \(value.goal.formatted()), \(value.met ? "met" : "below goal")"
            return "\(name), \(value.steps.formatted()) steps, \(result)"
        }.joined(separator: ". "))
        .accessibilityIdentifier("stepDays")
    }
}

/// A text alternative to scrubbing. Each entry has a reading or a
/// recorded goal, including days when Apple Health returned nothing.
private struct StepDaysSheet: View {
    let chart: StepChartModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let dates = Set(chart.days.keys).union(chart.targets.keys).sorted(by: >)
        VStack(spacing: Space.g2) {
            SheetHeader(title: "Daily totals and goals") { dismiss() }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Space.g3) {
                    HealthFootnote(text: "Apple Health readings can change as devices sync. A missing reading is different from a recorded zero.")
                    if dates.isEmpty { Text("No daily entries available.").tSub() }
                    ForEach(dates, id: \.self) { date in
                        VStack(alignment: .leading, spacing: Space.g1) {
                            Text(date.formatted(.dateTime.weekday(.wide).month(.wide).day().year()))
                                .font(.subheadline.weight(.semibold))
                            Text(detail(on: date)).font(.body).foregroundStyle(BruutColor.grey1)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                        TileRule()
                    }
                }
                .padding(.vertical, Space.g3)
            }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g4)
        .accessibilityIdentifier("dailyStepTotals")
        .bruutSheet()
    }

    private func detail(on date: Date) -> String {
        let day = chart.days[date]
        let target = chart.targets[date]
        let goal = day?.goal ?? target?.goal ?? 0
        var parts = [day.map { "\($0.steps.formatted()) steps" } ?? "No reading"]
        if goal > 0 { parts.append("Goal \(goal.formatted())") }
        if target?.kind == .legDay { parts.append("After leg training") }
        if (day?.excused ?? target?.excused) == true {
            parts.append(goal > 0 ? "Day saved" : "Goal paused")
        } else if goal == 0 {
            parts.append("No goal recorded")
        } else if day?.met == true {
            parts.append("Goal met")
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Where the steps come from

/// "From Apple Health · combined total" at the foot; a tap
/// says how today splits and why other apps can disagree.
struct StepSourceNote: View {
    let store: StepsStore
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button { Motion.perform(Motion.settle, reduceMotion: reduceMotion) { open.toggle() } } label: {
            Text(open
                 ? "Apple Health combines available sources. Totals can change as devices sync. Only days with a reading and a recorded target count toward the goal comparison. Saved and paused days are excused."
                 : "From Apple Health · combined total")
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
        guard let last else { return "Step floor \(store.floor.formatted())" }
        let when = cal.isDateInYesterday(last) ? "yesterday" : last.formatted(.dateTime.month().day().year())
        return "\(streak) · goal met \(when)"
    }
}

/// The goal settings include the floor, a pause and how the goal changes
/// after leg training, and the week streak with its saves.
struct StepGoalSheet: View {
    @State private var store = StepsStore.shared
    @State private var confirmSave = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let g = store.goal
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Caps(text: "Today's goal")
                        Text(g.goal > 0 ? g.goal.formatted() : "Paused").nL()
                            .accessibilityIdentifier("stepCurrentGoal")
                    }
                    Spacer(minLength: Space.g2)
                    CloseButton { dismiss() }
                }
                Text(g.reason).tSub()
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    Stepper("Step floor · \(store.floor.formatted())",
                            value: Binding(get: { store.floor }, set: { store.floor = $0 }),
                            in: 4_000...20_000, step: 500)
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .padding(.vertical, Space.g3)
                        .accessibilityIdentifier("stepFloor")
                    Toggle(isOn: Binding(get: { store.adjustAfterLegs }, set: { store.adjustAfterLegs = $0 })) {
                        TitleSub(title: "Lower step goal after leg workouts",
                                 sub: "Off by default. When on, a qualifying workout lowers your goal for 36 hours. Turn off to return to your floor.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .tint(Sprint.done)
                    .padding(.vertical, Space.g3)
                    .accessibilityIdentifier("stepAdjustAfterLegs")
                    if store.usualGoal > 4_000 || store.personalGoal != nil {
                        Menu {
                            if store.personalGoal != nil {
                                Button("Undo today's choice") { store.chooseGoalForToday(nil) }
                            }
                            ForEach(Array(stride(from: 4_000, to: store.usualGoal, by: 500)), id: \.self) { value in
                                Button(value.formatted()) { store.chooseGoalForToday(value) }
                            }
                        } label: {
                            TitleSub(title: "Lower today’s goal", sub: "Choose a target until midnight. Your usual settings stay in place.")
                        }
                        .padding(.vertical, Space.g3)
                        .accessibilityIdentifier("stepTodayOnly")
                    }
                    Toggle(isOn: Binding(get: { store.sick }, set: { store.sick = $0 })) {
                        TitleSub(title: "Pause step goals", sub: "Pausing takes priority. Step goals never change your workouts.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .tint(Sprint.done)
                    .padding(.vertical, Space.g3)
                    .accessibilityIdentifier("stepSick")
                }
                .padding(.horizontal, 14)
                .boardCard()
                if store.goalSaveFailed {
                    Text("Can’t save today’s goal history. Your earlier data is still on this phone.").tSub()
                        .accessibilityIdentifier("stepStorageIssue")
                }
                VStack(alignment: .leading, spacing: Space.g2) {
                    Caps(text: "Optional leg adjustment")
                    let adjusted = StepGoal.goal(floor: store.floor, kind: .legDay, adjustAfterLegs: true).goal
                    Text("With the adjustment on, a workout with six or more working sets for quads, glutes or hamstrings sets your goal to 70% of your floor, rounded to the nearest 500.").tSub()
                        .fixedSize(horizontal: false, vertical: true)
                    Text("At your floor of \(store.floor.formatted()), that would be \(adjusted.formatted()) steps. Your measured steps and past goals stay the same.").tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .boardCard()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("stepAdjustmentExample")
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
                    Text("Meet your goal on five days from Monday to Sunday to keep your weekly streak. Lowered goals, pauses and saved days count. You get two free saves each month for days with a reading below goal.").tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .boardCard()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("stepStreak")
                if store.canSaveToday {
                    Button { confirmSave = true } label: {
                        HealthPill(title: "Use a save for today", icon: "calendar")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("stepSave")
                    .confirmationDialog("Use one of this month’s saves?", isPresented: $confirmSave, titleVisibility: .visible) {
                        Button("Use save") { store.saveToday() }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Today will count toward your streak. You can’t undo this, even if you meet the goal later.")
                    }
                }
                StepTileStyleBoard()
                Text("Changing the floor applies from today. Past days keep their recorded goals.").tCap()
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

/// How Steps looks on Home: the small widget's three styles,
/// and the walker on Track and Stride.
struct StepTileStyleBoard: View {
    @State private var tileStyles = HomeTileStyles.shared

    var body: some View {
        VStack(spacing: 0) {
            Text("Home tile").tTitle()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, Space.g3)
            SegmentedTrack(options: StepsTileStyle.allCases, selected: tileStyles.steps, title: { $0.title },
                           identifier: { "stepsTile-\($0.rawValue)" }, label: "Home tile") { style in
                tileStyles.setSteps(style)
            }
            .accessibilityIdentifier("stepsTileStyle")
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
/// A horizontal line across its frame, for dashing.
nonisolated struct DashedRule: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}
