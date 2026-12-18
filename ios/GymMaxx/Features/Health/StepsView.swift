import Charts
import SwiftUI

// MARK: - Steps

/// Steps (b-pages.js P_STEPS): the count as the hero with what's left and a
/// meter with your usual by now, distance, floors and today against your
/// usual; the chart by hour, week, month or year; the last seven days
/// against each day's goal; the goal days of the last five weeks; where the
/// steps come from. The goal sits at the header's right. With no steps
/// from Apple Health it says where they come from and keeps the goal.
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
    @State private var showsGoal = false
    @State private var showsDays = false
    @State private var m = BruutMetrics.phone
    @AppStorage("stepGoalHitDay") private var celebrated = ""
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var type

    /// What the chart's days are built from; they're rebuilt when it changes.
    private var rebuildKey: String {
        "\(history.version)-\(store.revision)-\(store.loaded)-\(store.hasTodayReading)-\(store.count)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PrgBackRow {
                    PrgTextAction(title: "Goal", identifier: "stepGoalKey") { showsGoal = true }
                        .accessibilityHint("Opens the goal settings")
                }
                .padding(.horizontal, m.gutter - 4)
                PrgTitleBlock(label: "", title: "Steps", m: m)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 8)
                if !canConnect || !access.healthAvailable || (!Motion.uiTesting && access.needsAccess)
                    || (store.loaded && !store.hasSteps && history.days.isEmpty) {
                    quiet
                } else if !store.loaded {
                    ProgressView("Loading steps")
                        .tint(BruutColor.grey1)
                        .foregroundStyle(BruutColor.grey1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                } else {
                    content
                }
            }
            .clearsNav(else: 40)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh(on: .black) {
            await StepsStore.shared.refresh()
            await StepHistory.shared.load(force: true)
        }
        .background(BruutColor.page.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .keepsSwipeBack()
        .prgMetrics($m)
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
            StepsHero(store: store, usual: chart.usualByNow, m: m)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 10 : 14)
            StepChartCard(model: chart, store: store, history: history,
                          awards: StepAwards.all(store: store, history: history, remembered: inbox.remembered))
                .padding(.top, m.pad - 2)
                .padding(.horizontal, m.pad)
                .padding(.bottom, m.pad)
                .frame(maxWidth: .infinity, alignment: .leading)
                .bruutSurface()
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 14 : 16)
            HltStepWeek(model: chart, m: m)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
            HltGoalDays(model: chart, store: store, m: m)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
            PrgCard(m: m, bottom: 2) {
                StepGoalRow(store: store, model: chart, m: m) { showsGoal = true }
                daysButton
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.gap)
            StepSourceNote(store: store)
                .padding(.horizontal, m.gutter)
                .padding(.top, 4)
        }
    }

    private var daysButton: some View {
        Button { showsDays = true } label: {
            PrgRow(glyph: .calendar, title: "Daily totals and goals", sub: "Every reading and the goal it had", last: true, m: m)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityHint("Opens readings and original goals by date.")
        .accessibilityIdentifier("stepHistoryList")
    }

    // MARK: No steps

    /// No empty charts: the hero with a dash, where steps come from and
    /// the one key, then the goal you already set.
    private var quiet: some View {
        let goal = store.goal.goal
        let notConnected = canConnect && access.needsAccess && !Motion.uiTesting
        let why = !access.healthAvailable ? "Apple Health is unavailable on this device."
            : access.readFailed ? "Apple Health didn’t finish the request. Try connecting again."
            : notConnected ? HealthPageWords.stepsQuiet.why
            : "There may be nothing recorded yet today, or step access may be off for BRUUT in the Health app."
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                PrgCardLabel(label: notConnected ? "Today · not connected" : "Today · no reading")
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    BruutNumber(value: "–", unit: goal > 0 ? "/ \(HltSteps.short(goal))" : nil, size: m.small ? 34 : 40,
                                color: BruutColor.grey2, unitSize: 15)
                    Spacer(minLength: 0)
                }
                .padding(.top, 4)
                BruutMeter(fraction: 0)
                    .padding(.top, 10)
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.small ? 10 : 14)
            PrgCard(m: m) {
                Text(notConnected ? "Steps come from Apple Health" : "No steps came back from Apple Health")
                    .font(BruutFont.text(17, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(why)
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                if notConnected {
                    VStack(spacing: 0) {
                        ForEach(Array(StepPermissionCopy.healthRows.enumerated()), id: \.offset) { i, row in
                            PrgRow(glyph: .heart, glyphColor: BruutColor.grey2, title: row.title, chevron: false,
                                   last: i == StepPermissionCopy.healthRows.count - 1, m: m)
                        }
                    }
                    .padding(.top, 8)
                    Button {
                        requesting = true
                        Task {
                            await store.connect()
                            if access.asked { await history.load(force: true) }
                            requesting = false
                        }
                    } label: {
                        Text(requesting ? "Connecting…" : "Connect Apple Health")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BruutPillStyle(ink: BruutColor.ink, fill: BruutColor.text))
                    .disabled(requesting)
                    .accessibilityIdentifier("connectSteps")
                    .padding(.top, 10)
                } else if canConnect, access.healthAvailable, let url = URL(string: "x-apple-health://") {
                    Button { openURL(url) } label: {
                        Text("Open the Health app").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BruutPillStyle(ink: BruutColor.text, fill: BruutColor.raised, outline: BruutColor.rim2))
                    .accessibilityIdentifier("reviewStepsAccess")
                    .padding(.top, 12)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("stepsEmpty")
            .padding(.horizontal, m.gutter)
            .padding(.top, 18)
            PrgCard(m: m, bottom: 2) {
                Button { showsGoal = true } label: {
                    PrgRow(glyph: .steps, title: "Daily goal", sub: "5 of 7 goal days keep a week",
                           value: goal > 0 ? goal.formatted() : "Paused", valueColor: BruutColor.text,
                           last: chart.targets.isEmpty, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step goal")
                .accessibilityValue(goal > 0 ? goal.formatted() : "Paused")
                .accessibilityHint("Opens the goal settings")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("stepGoal")
                if !chart.targets.isEmpty { daysButton }
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.gap)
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

/// Today (P_STEPS hero): the count as the hero number with the goal beside
/// it (a green tick once it's met, gold only for a new best day, which is a
/// record), what's left at the right, the meter with your usual by now,
/// then distance, floors and today against your usual.
struct StepsHero: View {
    let store: StepsStore
    let usual: Int?
    var m: BruutMetrics = .phone

    private var goal: Int { store.goal.goal }
    private var count: Int { store.count }
    private var comparing: Bool { goal > 0 && store.kind != .save && !NotificationPlanner.isSuppressed }
    private var met: Bool { comparing && count >= goal }
    private var best: Bool { comparing && store.isNewBest }

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let reading = store.hasTodayReading
        VStack(alignment: .leading, spacing: 0) {
            PrgCardLabel(label: "Today · from Apple Health")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                BruutNumber(value: reading ? count.formatted() : "–", size: m.small ? 34 : 40,
                            color: best ? BruutColor.gold : BruutColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                unit
                Spacer(minLength: 4)
                Text(right)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .padding(.top, 4)
            HltStepMeter(share: goal > 0 ? Double(count) / Double(goal) : 0,
                         usual: comparing ? usual.map { Double($0) / Double(goal) } : nil,
                         met: met)
                .padding(.top, 8)
            axis
                .padding(.top, 2)
            let stats = self.stats
            if !stats.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: m.small ? 16 : 22) {
                    ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                        Text("\(Text(stat.0).font(BruutFont.wide(15, type)).foregroundStyle(BruutColor.text)) \(stat.1)")
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
                .padding(.top, m.small ? 8 : 10)
            }
            if best, reading, let was = store.best?.steps {
                PrgCaption("Best day in 70 days · it was \(was.formatted())", color: BruutColor.gold)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("stepDial")
    }

    @ViewBuilder private var unit: some View {
        if store.sick {
            Text("goal paused")
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.grey2)
        } else if met {
            HStack(spacing: 3) {
                BruutGlyphView(glyph: .check, size: 12, color: BruutColor.green)
                Text(count > goal ? "+" + (count - goal).formatted() : "goal")
            }
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.green)
            .monospacedDigit()
        } else if goal > 0 {
            Text("/ \(HltSteps.short(goal))")
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.grey2)
                .monospacedDigit()
        }
    }

    /// "1,234 to go", "Goal 8,000", or nothing.
    private var right: String {
        guard store.hasTodayReading, comparing else { return "" }
        if store.kind == .save { return "Saved today" }
        return met ? "Goal \(goal.formatted())" : "\((goal - count).formatted()) to go"
    }

    /// "Usual by now 5,210" on the left, the goal on the right.
    private var axis: some View {
        HStack {
            if comparing, !met, let usual, usual > 0 {
                Text("usual by now \(usual.formatted())")
            } else if goal == 0 {
                Text("Paused days keep the week; steps still count")
            }
            Spacer(minLength: 6)
            if goal > 0, !met { Text(goal.formatted()) }
        }
        .font(BruutFont.text(11, .medium, type))
        .foregroundStyle(BruutColor.grey2)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(minHeight: 14)
    }

    /// ("3.4", "mi"), ("6", "floors"), ("1,605", "ahead of usual").
    private var stats: [(String, String)] {
        guard store.hasTodayReading else { return [] }
        let t = store.today
        var out: [(String, String)] = []
        if let miles = t.miles, miles > 0 { out.append((miles.formatted(.number.precision(.fractionLength(1))), "mi")) }
        if t.floors > 0 { out.append(("\(t.floors)", t.floors == 1 ? "floor" : "floors")) }
        if let usual, usual > 0, comparing {
            let diff = count - usual
            out.append((abs(diff).formatted(), diff >= 0 ? "ahead of usual" : "behind usual"))
        }
        return out
    }

    private var spoken: String {
        guard store.hasTodayReading else { return "No step reading available today." }
        var parts = ["Today, \(count.formatted()) steps"]
        if store.kind == .save { parts.append("Saved for your streak today") }
        else if store.sick { parts.append("Goal paused") }
        else if comparing { parts.append(met ? "goal met" : "\((goal - count).formatted()) to go of \(goal.formatted())") }
        if best { parts.append("best day in 70 days") }
        let t = store.today
        if let miles = t.miles, miles > 0 { parts.append("\(miles.formatted(.number.precision(.fractionLength(1)))) miles") }
        if t.floors > 0 { parts.append("\(t.floors) floors") }
        if let usual, usual > 0, comparing {
            let diff = count - usual
            parts.append("\(abs(diff).formatted()) \(diff >= 0 ? "ahead of" : "behind") your usual by now")
        }
        return parts.joined(separator: ". ")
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

/// "From Apple Health · iPhone and Watch, combined" at the foot; a tap
/// says how today splits and why other apps can disagree.
struct StepSourceNote: View {
    let store: StepsStore
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button { Motion.perform(Motion.settle, reduceMotion: reduceMotion) { open.toggle() } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                PrgGlyphView(glyph: .heart, size: 12, color: BruutColor.grey2)
                Text(open
                     ? "Apple Health combines available sources. Totals can change as devices sync. Only days with a reading and a recorded target count toward the goal comparison. Saved and paused days are excused."
                     : "From Apple Health · iPhone and Watch, combined")
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("stepSource")
    }
}

// MARK: - The goal

/// The goal as one row: the day streak and the last day the goal was met,
/// the goal at the right. Opens the goal settings.
struct StepGoalRow: View {
    let store: StepsStore
    let model: StepChartModel
    var m: BruutMetrics = .phone
    let open: () -> Void

    var body: some View {
        let goal = store.goal.goal
        Button(action: open) {
            PrgRow(glyph: .steps, title: "Daily goal", sub: detail, value: goal > 0 ? goal.formatted() : "Paused",
                   valueColor: BruutColor.text, m: m)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Daily goal, \(goal > 0 ? "\(goal.formatted()) steps" : "paused"). \(detail)")
        .accessibilityHint("Opens the goal settings")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("stepGoal")
    }

    /// "1-day run · goal met Saturday", or the floor before any day met.
    private var detail: String {
        let cal = model.calendar
        let today = cal.startOfDay(for: HomeDemo.now)
        let streak = "\(model.streak)-day run"
        let last = model.days.values.filter { $0.met && !$0.excused && $0.date < today }.map(\.date).max()
        guard let last else { return "Step floor \(store.floor.formatted())" }
        let when = cal.isDateInYesterday(last) ? "yesterday" : last.formatted(.dateTime.month(.abbreviated).day())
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
                    .tint(BruutToggleStyle.on)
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
                    .tint(BruutToggleStyle.on)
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
                                .foregroundStyle(store.streak > 0 ? BruutColor.green : Color.white)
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
            .tint(BruutToggleStyle.on)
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
