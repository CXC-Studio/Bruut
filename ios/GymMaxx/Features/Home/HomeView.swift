import SwiftUI

struct HomeView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var shown = Motion.uiTesting
    @Binding var path: NavigationPath
    @AppStorage("firstWorkoutDone") private var firstDone = true
    @AppStorage(Recovery.offKey) private var healthOff = false
    @AppStorage("userName") private var name = ""
    @State private var recovery = Recovery.shared
    @Environment(\.openURL) private var openURL
    @AppStorage("recapSeenWeek") private var recapSeen = 0

    /// Readiness says rest: under 50, or forced for screenshots.
    private var restRecommended: (readiness: Int, sleep: Double)? {
        if ProcessInfo.processInfo.arguments.contains("-restDay") { return (41, 5.2) }
        guard recovery.hasData, recovery.readiness < 50, let last = recovery.nights.last else { return nil }
        return (recovery.readiness, last.sleep)
    }

    /// Monday and Tuesday, until you've opened it.
    private var showsRecapCard: Bool {
        if Motion.uiTesting { return true }
        let cal = TrainingLog.calendar
        let weekday = cal.component(.weekday, from: .now)
        return (weekday == 2 || weekday == 3) && recapSeen != cal.component(.weekOfYear, from: .now) && TrainingLog.recap().sessions > 0
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                ScreenHeader(small: Day.today, title: firstDone ? "Today" : (name.isEmpty ? "Hey" : "Hey, \(name)")).rise(0, $shown)

                if firstDone {
                    if TrainingLog.isLapsed { ComebackCard().rise(1, $shown) }

                    if TrainingLog.sessionCount < TrainingLog.firstGoal {
                        FirstSessionsCard(done: TrainingLog.sessionCount).rise(1, $shown)
                    } else {
                        WeeklyStreakCard(summary: TrainingLog.summary()).rise(1, $shown)
                    }

                    if let rest = restRecommended {
                        RestDayCard(readiness: rest.readiness, sleep: rest.sleep)
                            .rise(2, $shown)
                            .onAppear { TrainingLog.noteRecommendedRest() }
                    }

                    if healthOff { healthOffCard.rise(2, $shown) }

                    workoutPanel.rise(2, $shown)

                    MusclesCard { path.append(Route.muscles) }.rise(3, $shown)

                    if showsRecapCard {
                        RecapCard(recap: TrainingLog.recap()) { session.showsRecap = true }.rise(3, $shown)
                    }

                    if !healthOff && !recovery.loaded {
                        SkeletonGate {
                            HStack(spacing: Space.g4) {
                                SkeletonBlock(width: 84, height: 60, radius: 10)
                                VStack(alignment: .leading, spacing: Space.g2) {
                                    SkeletonBlock(width: 70, height: 10)
                                    SkeletonBlock(width: 130, height: 14)
                                    SkeletonBlock(height: 10)
                                }
                            }
                        }
                    } else if !healthOff {
                        HStack(spacing: Space.g4) {
                            Text("\(recovery.hasData ? recovery.readiness : 84)").nXL().contentTransition(.numericText())
                            VStack(alignment: .leading, spacing: Space.g1) {
                                Text("Readiness").tCap()
                                Text(recovery.hasData ? recovery.verdict : "Train as planned").tTitle()
                                Text(recovery.hasData ? recovery.why : "Sleep and HRV are above your normal. Water is lowest.").tSub()
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .rise(3, $shown)
                    }
                } else {
                    dayOneReadiness.rise(1, $shown)
                    dayOnePanel.rise(2, $shown)
                    if healthOff { healthOffCard.rise(3, $shown) }
                    FirstSessionsCard(done: 0).rise(3, $shown)
                }

                VStack(alignment: .trailing, spacing: Space.g1) {
                    InsightCard()
                    NavigationLink("All insights") { InsightsListView() }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.coral)
                        .accessibilityIdentifier("allInsights")
                }
                .rise(3, $shown)

                VStack(spacing: 0) {
                    StatRow(title: "Calories", sub: "\(Mock.eaten.grouped) eaten of \((BodyNumbers.shared.savedTarget ?? Mock.calorieGoal).grouped)", value: ((BodyNumbers.shared.savedTarget ?? Mock.calorieGoal) - Mock.eaten).grouped, unit: "left")
                    StatRow(title: "Protein", sub: "148 of 200 g", value: "52", unit: "g to go")
                    WaterRow()
                    StatRow(title: "Steps", sub: "Goal 10,000", value: "8,421", divider: false)
                }
                .rise(4, $shown)
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .plateRefresh { await Recovery.shared.refresh() }
        .background(Sprint.bg)
        .fullScreenCover(isPresented: Binding(get: { session.showsRecap }, set: { session.showsRecap = $0 }), onDismiss: {
            recapSeen = TrainingLog.calendar.component(.weekOfYear, from: .now)
        }) {
            RecapView(recap: TrainingLog.recap())
        }
        // Content is local, so there's nothing to wait for: the blocks rise
        // in on first appear, with no placeholder pause.
        .onAppear { shown = true }
    }

    private var workoutPanel: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            VStack(alignment: .leading, spacing: Space.g1) {
                Text("Push · Week 4").tCap()
                Text(Mock.workoutName).tL()
                Text("6 lifts · about 58 min · bench 4 × 6 at 230").tSub()
            }
            // On a recommended rest day the rest card leads, so the start
            // button steps down to secondary instead of competing with it.
            let resting = restRecommended != nil && !session.isActive
            Button(session.isActive ? "Back to workout" : (resting ? "Train anyway" : "Start push day")) {
                session.start()
            }
            .buttonStyle(.sprint(resting ? .secondary : .primary))
            .sensoryFeedback(.start, trigger: session.isActive)
            .accessibilityIdentifier("startWorkout")

            Button("See the lifts") { path.append(Route.workout) }
                .buttonStyle(.sprint(.secondary, .small))
                .accessibilityIdentifier("seeLifts")
        }
        .panel()
    }

    // MARK: Day one and Health off

    private var dayOneReadiness: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack {
                Text("Readiness").tCap()
                Spacer()
                Text(recovery.hasData ? "Today" : "Tomorrow").tCap()
            }
            if recovery.hasData {
                HStack(spacing: Space.g4) {
                    ReadinessRing(value: recovery.readiness, size: 56)
                    TitleSub(title: recovery.verdict, sub: recovery.why)
                }
            } else {
                HStack(spacing: Space.g4) {
                    Circle()
                        .stroke(Sprint.s3, style: StrokeStyle(lineWidth: 6, dash: [4, 6]))
                        .frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                    TitleSub(title: "Needs one night of sleep", sub: "Wear your Watch to bed and your score shows up here in the morning.")
                }
            }
        }
        .panel()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dayOneReadiness")
    }

    private var dayOnePanel: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            Text("Day one").tCap().foregroundStyle(Sprint.coral)
            Text("Your first workout builds everything here").font(.display(28, .heavy)).textCase(.uppercase)
            Text("Log it once. Next time, Bruut picks the weights.").tSub()
            Button("Start a workout") {
                if !FirstPlan.lifts.isEmpty, !session.isActive { session.lifts = FirstPlan.lifts }
                session.start()
            }
            .buttonStyle(.sprint())
            .accessibilityIdentifier("dayOneStart")
            Button("Pick a program") { path.append(Route.programs) }
                .buttonStyle(.sprint(.secondary, .medium))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("dayOnePrograms")
        }
        .panel()
    }

    private var healthOffCard: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack {
                Text("Readiness").tCap()
                Spacer()
                Tag(text: "Off", tint: Sprint.muted)
            }
            TitleSub(title: "Bruut can't see your sleep or heart rate",
                     sub: "Weights still come from your logs, so nothing breaks. Turn Health on and Adapt starts reading your recovery.")
            Button("Open Health settings") {
                if let url = URL(string: "x-apple-health://") { openURL(url) }
            }
            .buttonStyle(.sprint(.tint, .medium))
            .accessibilityIdentifier("openHealthSettings")
        }
        .panel()
        .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).stroke(Sprint.amber.opacity(0.35), lineWidth: 1))
        .accessibilityIdentifier("healthOffCard")
    }
}
