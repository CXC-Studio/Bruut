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
    @Environment(\.workoutZoom) private var workoutZoom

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

                    todayHero.workoutZoomSource(workoutZoom).rise(1, $shown)

                    if healthOff { healthOffCard.rise(2, $shown) }

                    if TrainingLog.sessionCount < TrainingLog.firstGoal {
                        FirstSessionsCard(done: TrainingLog.sessionCount).rise(2, $shown)
                    } else {
                        WeeklyStreakCard(summary: TrainingLog.summary()).rise(2, $shown)
                    }

                    if showsRecapCard {
                        RecapCard(recap: TrainingLog.recap()) { session.showsRecap = true }.rise(2, $shown)
                    }
                } else {
                    dayOneHero.workoutZoomSource(workoutZoom).rise(1, $shown)
                    if healthOff { healthOffCard.rise(2, $shown) }
                    FirstSessionsCard(done: 0).rise(2, $shown)
                }

                VStack(alignment: .leading, spacing: Space.g3) {
                    Text("Today's numbers").tCap()
                    DayTiles { path.append(Route.steps) }
                }
                .rise(3, $shown)

                VStack(alignment: .leading, spacing: Space.g3) {
                    HStack {
                        Text("Bruut noticed").tCap()
                        Spacer()
                        NavigationLink("All insights") { InsightsListView() }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Sprint.coral)
                            .accessibilityIdentifier("allInsights")
                    }
                    InsightCard()
                }
                .rise(4, $shown)

                if firstDone {
                    MusclesCard { path.append(Route.muscles) }.rise(4, $shown)
                }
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

    // MARK: Today

    /// The one thing Home is for: how ready you are and what you're
    /// lifting, with Start under your thumb. Readiness used to sit at the
    /// bottom and the plan in the middle; now they read as one decision.
    private var todayHero: some View {
        let rest = restRecommended
        let resting = rest != nil && !session.isActive
        return VStack(alignment: .leading, spacing: Space.g4) {
            if let rest {
                HStack(spacing: Space.g3) {
                    Image(systemName: "moon.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color(red: 0.62, green: 0.6, blue: 1))
                        .frame(width: 40, height: 40)
                        .background(Color(red: 0.37, green: 0.36, blue: 0.9).opacity(0.18), in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rest today. Your streak is safe.").tTitle()
                        Text(String(format: "Readiness %d after %.1f h of sleep. Recommended rest never counts against you.", rest.readiness, rest.sleep)).tSub()
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("restDayCard")
                .onAppear { TrainingLog.noteRecommendedRest() }
            } else if !healthOff && !recovery.loaded {
                SkeletonGate {
                    HStack(spacing: Space.g3) {
                        SkeletonBlock(width: 40, height: 40, radius: 20)
                        VStack(alignment: .leading, spacing: Space.g2) {
                            SkeletonBlock(width: 120, height: 12)
                            SkeletonBlock(height: 10)
                        }
                    }
                }
            } else if !healthOff {
                HStack(spacing: Space.g3) {
                    ReadinessRing(value: recovery.hasData ? recovery.readiness : 84, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(recovery.hasData ? recovery.verdict : "Go heavy").tTitle()
                        Text(recovery.hasData ? recovery.why : "Sleep and HRV are above your normal. Water is lowest.").tSub()
                    }
                }
                .accessibilityElement(children: .combine)
            }

            if !healthOff { Rectangle().fill(Sprint.line).frame(height: 1) }

            VStack(alignment: .leading, spacing: 2) {
                Text("Push · Week 4").tCap().foregroundStyle(resting ? Sprint.muted : Sprint.coral)
                Text(Mock.workoutName).font(.display(52, .black)).textCase(.uppercase)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }

            HStack(spacing: 0) {
                heroStat("6", "lifts")
                heroStat("58", "min")
                heroStat("230", "top set, lb")
            }

            HStack(spacing: Space.g2) {
                Button(session.isActive ? "Back to workout" : (resting ? "Train anyway" : "Start push day")) {
                    session.start()
                }
                .buttonStyle(.sprint(resting ? .secondary : .primary))
                .sensoryFeedback(.start, trigger: session.isActive)
                .accessibilityIdentifier("startWorkout")

                Button { path.append(Route.workout) } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("See the lifts")
                .accessibilityIdentifier("seeLifts")
            }
        }
        .panel()
    }

    private func heroStat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).nM()
            Text(label).tCap()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Day one and Health off

    /// Day one keeps the same shape as every other day: readiness on top,
    /// the first workout under it, so nothing moves once you've trained.
    private var dayOneHero: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            Group {
                if recovery.hasData {
                    HStack(spacing: Space.g3) {
                        ReadinessRing(value: recovery.readiness, size: 40)
                        TitleSub(title: recovery.verdict, sub: recovery.why)
                    }
                } else {
                    HStack(spacing: Space.g3) {
                        Circle()
                            .stroke(Sprint.s3, style: StrokeStyle(lineWidth: 4, dash: [3, 5]))
                            .frame(width: 40, height: 40)
                            .accessibilityHidden(true)
                        TitleSub(title: "Readiness shows up tomorrow", sub: "Wear your Watch to bed and it's here in the morning.")
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("dayOneReadiness")

            Rectangle().fill(Sprint.line).frame(height: 1)

            VStack(alignment: .leading, spacing: Space.g1) {
                Text("Day one").tCap().foregroundStyle(Sprint.coral)
                Text("Your first workout builds everything here").font(.display(32, .black)).textCase(.uppercase)
                Text("Log it once. Next time, Bruut picks the weights.").tSub()
            }

            HStack(spacing: Space.g2) {
                Button("Start a workout") {
                    if !FirstPlan.lifts.isEmpty, !session.isActive { session.lifts = FirstPlan.lifts }
                    session.start()
                }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("dayOneStart")
                Button { path.append(Route.programs) } label: {
                    Text("Programs")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, Space.g4)
                        .frame(height: 52)
                        .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dayOnePrograms")
            }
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

/// Four tiles instead of four list rows: the numbers you check between
/// sets read at a glance, and water gets its button where your thumb is.
private struct DayTiles: View {
    var openSteps: () -> Void
    @AppStorage("waterOz") private var oz = 58

    private var target: Int { BodyNumbers.shared.savedTarget ?? Mock.calorieGoal }

    var body: some View {
        Grid(horizontalSpacing: Space.g3, verticalSpacing: Space.g3) {
            GridRow {
                tile("Calories", value: (target - Mock.eaten).grouped, unit: "left",
                     sub: "\(Mock.eaten.grouped) of \(target.grouped)", fill: Double(Mock.eaten) / Double(target))
                tile("Protein", value: "52", unit: "g to go", sub: "148 of 200 g", fill: 148.0 / 200)
            }
            GridRow {
                Button(action: openSteps) {
                    tile("Steps", value: "8,421", unit: "", sub: "Goal 10,000", fill: 0.84, chevron: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("stepsTile")

                tile("Water", value: "\(oz)", unit: "oz", sub: "of 96 oz", fill: Double(oz) / 96, tint: Color(red: 0.4, green: 0.72, blue: 1))
                    .overlay(alignment: .topTrailing) {
                        Button {
                            withAnimation(Motion.brisk) { oz = min(oz + 8, 160) }
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundStyle(Sprint.coral)
                                .frame(width: 32, height: 32)
                                .background(Sprint.coralSoft, in: .circle)
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.increase, trigger: oz)
                        .padding(Space.g3)
                        .accessibilityLabel("Add 8 ounces of water")
                        .accessibilityIdentifier("addWater")
                    }
            }
        }
    }

    private func tile(_ title: String, value: String, unit: String, sub: String, fill: Double,
                      tint: Color = Sprint.coral, chevron: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack(spacing: 4) {
                Text(title).tCap()
                if chevron {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Sprint.faint)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.display(32, .heavy)).monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1).minimumScaleFactor(0.7)
                if !unit.isEmpty { UnitText(unit) }
            }
            Bar(value: fill, tint: tint, height: 4)
            Text(sub).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).monospacedDigit()
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
