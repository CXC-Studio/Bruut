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
            withAnimation(.spring(duration: 1.1, bounce: 0)) { drawn = 1 }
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
            RollNumber(steps, from: 0, font: .display(size * 0.24, .heavy), color: gold ? Sprint.gold : .white)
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

/// Steps, built to beat the step apps (section 30).
struct StepsView: View {
    @State private var store = StepsStore.shared
    @State private var hour: Int?
    @State private var day: Date?
    @State private var range: Range = .week
    @State private var showSource = false
    @State private var badge: LiftBadge?
    @State private var burst = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("stepGoalHitDay") private var celebrated = ""
    @AppStorage("stepCutDismissed") private var cutDismissed = 0.0

    enum Range: String, CaseIterable, Identifiable { case week = "Week", month = "Month"; var id: Self { self } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                header
                dialBlock
                hourly
                goalCard
                if let cut = store.cutCheck, Date.now.timeIntervalSince1970 - cutDismissed > 7 * 86_400 {
                    cutCard(cut)
                }
                trends
                streakCard
                awards
                recap
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $badge) { BadgeSheet(badge: $0) }
        .task {
            if !store.loaded { await store.connect() }
            celebrateIfNeeded()
        }
        .refreshable { await store.refresh() }
    }

    // MARK: Header and dial

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Day.today).tCap()
                Text("Steps").tXL()
            }
            Spacer()
            Tag(text: store.sick ? "Sick mode" : "\(store.phase.rawValue) · floor \(store.floor / 1000)k",
                tint: store.sick ? Sprint.amber : Sprint.coral)
        }
    }

    /// The dial, the status and the day's three numbers as one hero card,
    /// the same flat surface as Home and Health, with the numbers in a
    /// tray, instead of a bare ring over three boxes.
    private var dialBlock: some View {
        VStack(spacing: Space.g4) {
            ZStack {
                StepDial(steps: store.count, goal: store.goal.goal, gold: store.isNewBest, size: 208)
                Circle()
                    .stroke(Sprint.coral.opacity(burst ? 0 : 0.6), lineWidth: burst ? 1 : 8)
                    .frame(width: 224, height: 224)
                    .scaleEffect(burst ? 1.35 : 0.95)
                    .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, Space.g3)
            .accessibilityIdentifier("stepDial")
            Text(status).tTitle().multilineTextAlignment(.center).frame(maxWidth: .infinity)
            stats
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                Sprint.s1
            }
            .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }

    private var status: String {
        let g = store.goal.goal
        guard g > 0 else { return "Paused. Turn off sick mode when you're back." }
        if store.isNewBest { return "A new best day. Your record was \(store.best?.steps.formatted() ?? "")." }
        if store.count >= g { return "Goal hit. Every lap past it still counts." }
        return "\((g - store.count).formatted()) to your goal."
    }

    private var stats: some View {
        HStack(spacing: 0) {
            stat(String(format: "%.1f", store.today.miles), "Miles")
            Rectangle().fill(Sprint.line).frame(width: 1, height: 30)
            stat("\(store.today.floors)", "Floors")
            Rectangle().fill(Sprint.line).frame(width: 1, height: 30)
            stat("\(store.today.activeKcal)", "Active kcal")
        }
        .padding(.vertical, Space.g3)
        .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.display(24, .heavy)).monospacedDigit()
            Text(label)
                .font(.caption2.weight(.bold)).tracking(0.6).textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: By the hour

    private var currentHour: Int { Calendar.current.component(.hour, from: .now) }

    private var hourly: some View {
        let hours = store.today.hours
        let shown = hour ?? (Motion.uiTesting ? 17 : currentHour)
        return VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .firstTextBaseline) {
                Text("By the hour").tM()
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(hour == nil ? "This hour" : hourLabel(shown)).tCap()
                    let count = hours.indices.contains(shown) ? hours[shown] : 0
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        RollNumber(count, font: .display(24, .heavy), animation: .snappy(duration: 0.2))
                        Text("steps").tCap()
                    }
                    HStack(spacing: 3) {
                        if count >= StepRules.hourTarget {
                            Image(systemName: "checkmark").font(.caption2.weight(.heavy)).foregroundStyle(Sprint.green)
                        }
                        Text("Hour goal \(StepRules.hourTarget)").tCap()
                    }
                }
            }
            Chart {
                RuleMark(y: .value("Hourly target", StepRules.hourTarget))
                    .foregroundStyle(Color.white.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                ForEach(Array(hours.enumerated()), id: \.offset) { h, v in
                    BarMark(x: .value("Hour", h), y: .value("Steps", v), width: .fixed(8))
                        .cornerRadius(2)
                        .foregroundStyle(v >= StepRules.hourTarget ? Sprint.coral : Color.white.opacity(0.3))
                        .opacity(hour == nil || hour == h ? 1 : 0.35)
                        .accessibilityLabel(hourLabel(h))
                        .accessibilityValue("\(v) steps")
                }
            }
            .chartXScale(domain: -1...24)
            .chartXSelection(value: $hour)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3])).foregroundStyle(Color.white.opacity(0.12))
                    AxisValueLabel().font(.caption2).foregroundStyle(Sprint.faint)
                }
            }
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18]) { v in
                    AxisValueLabel {
                        if let h = v.as(Int.self) { Text(shortHour(h)) }
                    }
                    .font(.caption2).foregroundStyle(Sprint.faint)
                }
            }
            .frame(height: 120)
            .onChange(of: hour) { _, h in if h != nil { Feel.selection() } }
            .accessibilityIdentifier("stepHours")

            Button { withAnimation(Motion.brisk) { showSource.toggle() } } label: {
                Text(showSource
                     ? "Watch \(store.today.watch.formatted()) + iPhone \(store.today.phone.formatted()). Apple Health counts each step once, which is why other apps can disagree."
                     : "From Apple Health · Watch and iPhone, counted once")
                    .tCap()
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("stepSource")
        }
        .panel()
    }

    private func hourLabel(_ h: Int) -> String {
        let start = Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: .now) ?? .now
        return start.formatted(.dateTime.hour())
    }

    private func shortHour(_ h: Int) -> String {
        switch h {
        case 0: "12a"
        case 12: "12p"
        default: h < 12 ? "\(h)a" : "\(h - 12)p"
        }
    }

    // MARK: Goals that know you lift

    private var goalCard: some View {
        let g = store.goal
        return VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today's goal").tCap()
                    Text(g.goal > 0 ? g.goal.formatted() : "Paused").nL()
                }
                Spacer()
                Tag(text: store.kind.short, tint: store.kind == .normal ? Sprint.muted : Sprint.coral)
            }
            Text(g.reason).tSub()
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
                .tint(Sprint.coral)
                .padding(.vertical, Space.g3)
                .accessibilityIdentifier("stepSick")
            }
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("How your goal bends").tCap()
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
                    .accessibilityElement(children: .combine)
                }
            }
            Text("A new goal applies from today on. Past days keep the goal they had, so your history stays true.").tCap()
        }
        .panel()
        .accessibilityIdentifier("stepGoal")
    }

    // MARK: Steps on a cut

    private func cutCard(_ cut: StepsStore.CutCheck) -> some View {
        let kcal = cut.kcal(weight: Double(Loading.bodyweight))
        return VStack(alignment: .leading, spacing: Space.g3) {
            Text("Bruut noticed").tCap()
            Text("Steps on a cut").tM()
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                Text("\(cut.percent)%").nL().foregroundStyle(Sprint.amber)
                Text("fewer steps since your cut started \(cut.since.formatted(.dateTime.month(.abbreviated).day()))").tSub()
            }
            Text("\(cut.drop.formatted()) fewer steps a day is roughly \(kcal) kcal at your weight. Walking quietly drops when calories do, and the deficit shrinks with it.")
                .font(.subheadline)
            HStack(spacing: Space.g2) {
                Button("Set floor to \(max(store.floor, 10_000).formatted())") {
                    store.floor = max(store.floor, 10_000)
                    Feel.entered()
                    withAnimation(Motion.calm) { cutDismissed = Date.now.timeIntervalSince1970 }
                    Task { await store.refresh() }
                }
                .buttonStyle(.sprint(.primary, .medium))
                .accessibilityIdentifier("setStepFloor")
                Button("Not now") { withAnimation(Motion.calm) { cutDismissed = Date.now.timeIntervalSince1970 } }
                    .buttonStyle(.sprint(.secondary, .medium))
            }
        }
        .panel()
        .accessibilityIdentifier("stepCut")
    }

    // MARK: Trends

    private var trendDays: [StepDay] { Array(store.history.suffix(range == .week ? 7 : 30)) }

    private var trends: some View {
        let days = trendDays
        let avg = days.isEmpty ? 0 : days.map(\.steps).reduce(0, +) / days.count
        let picked = day.flatMap { d in days.min { abs($0.date.timeIntervalSince(d)) < abs($1.date.timeIntervalSince(d)) } }
        return VStack(alignment: .leading, spacing: Space.g3) {
            HStack {
                Text("Trends").tM()
                Spacer()
                Picker("Range", selection: $range.animation(Motion.calm)) {
                    ForEach(Range.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(picked.map { $0.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) } ?? "Average").tCap()
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    RollNumber(picked?.steps ?? avg, font: .display(32, .heavy), animation: .snappy(duration: 0.22))
                    Text("steps").tCap()
                    if let p = picked, p.kind == .legDay { Tag(text: "Leg day", tint: Sprint.coral) }
                }
            }
            Chart {
                ForEach(days) { d in
                    BarMark(x: .value("Day", d.date, unit: .day), y: .value("Steps", d.steps), width: .ratio(0.62))
                        .cornerRadius(3)
                        .foregroundStyle(d.hit ? Sprint.coral : Sprint.s3)
                        .opacity(picked == nil || picked?.id == d.id ? 1 : 0.35)
                        .accessibilityLabel(d.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                        .accessibilityValue("\(d.steps) steps, \(d.hit ? "goal hit" : "under goal")")
                }
                RuleMark(y: .value("Goal", store.floor))
                    .foregroundStyle(Color.white.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            .chartXSelection(value: $day)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3])).foregroundStyle(Color.white.opacity(0.12))
                    AxisValueLabel {
                        if let n = v.as(Int.self) { Text(n >= 1000 ? "\(n / 1000)k" : "\(n)") }
                    }
                    .font(.caption2).foregroundStyle(Sprint.faint)
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: range == .week ? 1 : 7)) { _ in
                    AxisValueLabel(format: range == .week ? Date.FormatStyle().weekday(.narrow) : Date.FormatStyle().month(.abbreviated).day())
                        .font(.caption2).foregroundStyle(Sprint.faint)
                }
            }
            .frame(height: 140)
            .onChange(of: picked?.id) { _, id in if id != nil { Feel.selection() } }
            .accessibilityIdentifier("stepTrends")
        }
        .panel()
    }

    // MARK: Streak

    private var streakCard: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    RollNumber(store.streak, font: .display(34, .heavy))
                    Text("week streak").tTitle()
                }
                Spacer()
                Text(store.savesLeft == 1 ? "1 save left" : "\(store.savesLeft) saves left").tCap()
            }
            HStack(spacing: 0) {
                ForEach(Array(store.lastSeven.enumerated()), id: \.offset) { i, d in
                    let today = i == store.lastSeven.count - 1
                    VStack(spacing: 4) {
                        ZStack {
                            Circle().fill(d.hit && !today ? (d.kind == .save ? Sprint.s3 : Sprint.coral) : Sprint.s2)
                            if today { Circle().strokeBorder(Sprint.coral, lineWidth: 2) }
                            Group {
                                switch d.kind {
                                case .legDay: Text("L").font(.display(15, .heavy))
                                case .save: Text("S").font(.display(15, .heavy))
                                default:
                                    if d.hit && !today { Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)) }
                                }
                            }
                            .foregroundStyle(d.hit && !today && d.kind != .save ? Sprint.coralInk : Color.white)
                        }
                        .frame(width: 34, height: 34)
                        Text(d.date.formatted(.dateTime.weekday(.narrow))).tCap()
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(d.date.formatted(.dateTime.weekday(.wide))), \(d.kind == .save ? "save used" : d.hit ? "goal hit" : today ? "today" : "under goal")")
                }
            }
            Text("5 of 7 days keeps the week. Leg-recovery and sick days count. Saves are free, never sold.").tCap()
        }
        .panel()
        .accessibilityIdentifier("stepStreak")
    }

    // MARK: Awards

    private var stepAwards: [LiftBadge] {
        let best = store.best
        let kText = best.map { String(format: "%.1fk", Double($0.steps) / 1000) } ?? "0"
        let miles = Double(store.history.filter { Calendar.current.isDate($0.date, equalTo: .now, toGranularity: .month) }
            .map(\.steps).reduce(0, +)) / 2_100
        return [
            LiftBadge(id: "steps-best", name: "Best day", mark: .text(kText), tone: .gold,
                      rule: "Your most steps in a day. Gold only ever means a record.",
                      earned: best.map { "\($0.steps.formatted()) · \($0.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))" }),
            LiftBadge(id: "steps-month", name: "Perfect month", mark: .text("30"), tone: .coral,
                      rule: "Hit your goal every day of a month. Leg days and saves count.", earned: "November"),
            LiftBadge(id: "steps-million", name: "Million steps", mark: .text("1M"), tone: .coral,
                      rule: "1,000,000 steps since you joined Bruut.", earned: "Oct 30"),
            LiftBadge(id: "steps-marathon", name: "Marathon month", mark: .text("26.2"), tone: .white,
                      rule: "Walk 26.2 miles this month.", earned: nil,
                      progress: min(1, miles / 26.2), toGo: String(format: "%.1f of 26.2 miles this month", min(26.2, miles))),
        ]
    }

    private var awards: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            Text("Awards").tM()
            HStack(alignment: .top, spacing: Space.g2) {
                ForEach(stepAwards) { b in
                    Button { badge = b } label: {
                        VStack(spacing: Space.g1) {
                            PlateBadge(badge: b, size: 58)
                            Text(b.name).font(.caption.weight(.semibold))
                                .foregroundStyle(b.locked ? Sprint.muted : .white)
                                .multilineTextAlignment(.center).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(b.locked ? "\(b.name), locked. \(b.toGo)" : "\(b.name), earned. \(b.earned ?? "")")
                    .accessibilityIdentifier("stepAward-\(b.id)")
                }
            }
        }
    }

    // MARK: Recap

    private var recap: some View {
        let avg = store.weekAverage, prior = store.priorWeekAverage
        let change = prior > 0 ? Int((Double(avg - prior) / Double(prior) * 100).rounded()) : 0
        let week = Array(store.history.suffix(8).dropLast())
        let best = week.max { $0.steps < $1.steps }
        let legs = week.filter { $0.kind == .legDay }.count
        var text = "Averaged \(avg.formatted()), \(change >= 0 ? "up" : "down") \(abs(change))% on the week before."
        if let best { text += " Best day was \(best.date.formatted(.dateTime.weekday(.wide)))." }
        if legs > 0 { text += legs == 1 ? " Steps dipped after your leg day, which is the plan working." : " Steps dipped after \(legs) leg days, which is the plan working." }
        return VStack(alignment: .leading, spacing: Space.g2) {
            Text("Last 7 days").tCap()
            Text(text).font(.subheadline)
        }
        .panel()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stepRecap")
    }

    // MARK: Goal hit, once a day

    private func celebrateIfNeeded() {
        let key = Date.now.formatted(.iso8601.year().month().day())
        guard store.goal.goal > 0, store.count >= store.goal.goal, celebrated != key, !Motion.uiTesting else { return }
        celebrated = key
        Feel.setDone()
        // The ring only spreads out when motion is welcome; the haptic says it either way.
        if !reduceMotion { withAnimation(.easeOut(duration: 0.8)) { burst = true } }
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
                        RollNumber(store.count, font: .display(28, .heavy))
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
        .buttonStyle(.plain)
        .accessibilityIdentifier("stepsCard")
        .task { if !store.loaded { await store.connect() } }
    }

    private var hourLine: String {
        let h = Calendar.current.component(.hour, from: .now)
        let now = store.today.hours.indices.contains(h) ? store.today.hours[h] : 0
        return now >= StepRules.hourTarget ? "This hour's 250 is done." : "\(StepRules.hourTarget - now) more this hour keeps you moving."
    }
}
