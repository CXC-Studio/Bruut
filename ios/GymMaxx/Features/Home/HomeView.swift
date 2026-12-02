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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Readiness says rest: Back off (under 50), or forced for screenshots.
    /// No readiness never means rest.
    private var restRecommended: (readiness: Int, sleep: Double)? {
        if ProcessInfo.processInfo.arguments.contains("-restDay") { return (41, 5.2) }
        guard let today = recovery.today, today.band == .backOff, let last = recovery.lastNight else { return nil }
        return (today.score, last.sleep)
    }

    /// Monday and Tuesday, until you've opened it.
    private var showsRecapCard: Bool {
        if Motion.uiTesting { return true }
        let cal = TrainingLog.calendar
        let weekday = cal.component(.weekday, from: .now)
        return (weekday == 2 || weekday == 3) && recapSeen != cal.component(.weekOfYear, from: .now) && TrainingLog.recap().sessions > 0
    }

    @State private var showsWhy = false
    @State private var explainsReadiness = false
    /// Bumped by pull to refresh, so the log-based tiles are read again.
    @State private var reloads = 0

    /// Pull to refresh: everything Home shows, read again. Readiness and the
    /// day's numbers from Apple Health, water's day, and the training log.
    private func reload() async {
        await recovery.refresh()
        await StepsStore.shared.refresh()
        await BodyNumbers.shared.refresh()
        await MealImports.shared.refresh()
        WaterStore.shared.refreshDay()
        reloads += 1
    }

    var body: some View {
        let _ = reloads
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                // The one stamped title in Home: it lands once as Home first appears.
                ScreenHeader(small: Day.today, title: firstDone ? "Today" : (name.isEmpty ? "Hey" : "Hey, \(name)"), stamps: true)
                    .rise(0, $shown)

                if firstDone {
                    if TrainingLog.isLapsed { ComebackCard().rise(1, $shown) }

                    todayHero.workoutZoomSource(workoutZoom).rise(1, $shown)

                    if TrainingLog.sessionCount < TrainingLog.firstGoal {
                        FirstSessionsCard(done: TrainingLog.sessionCount).rise(2, $shown)
                    } else {
                        StatCardRow {
                            WeekTile(summary: TrainingLog.summary())
                        } trailing: {
                            MusclesTile { path.append(Route.muscles) }
                        }
                        .rise(2, $shown)
                    }

                    if showsRecapCard {
                        RecapCard(recap: TrainingLog.recap()) { session.showsRecap = true }.rise(3, $shown)
                    }
                } else {
                    dayOneHero.workoutZoomSource(workoutZoom).rise(1, $shown)
                    FirstSessionsCard(done: 0).rise(2, $shown)
                }

                VStack(alignment: .leading, spacing: Space.g3) {
                    SectionLabel(text: "Today's numbers")
                    DayTiles(openEat: { path.append(Route.eat) }, openSteps: { path.append(Route.steps) },
                             openWater: { path.append(Route.water) })
                }
                .rise(3, $shown)

                // Insights aren't worked out from your data yet, so only the
                // screenshot walk shows the sample one.
                if !Insight.all.isEmpty {
                    VStack(alignment: .leading, spacing: Space.g3) {
                        SectionLabel(text: "Insight") {
                            NavigationLink("See all") { InsightsListView() }
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Sprint.coral)
                                .accessibilityIdentifier("allInsights")
                        }
                        InsightCard()
                    }
                    .rise(4, $shown)
                }

                if healthOff { healthOffCard.rise(4, $shown) }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh { await reload() }
        .bruutBackground()
        .sheet(isPresented: $explainsReadiness) { ReadinessExplainer(recovery: recovery) }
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

    private static let restTint = Color(red: 0.62, green: 0.6, blue: 1)

    /// The one thing Home is for: what you're lifting today, with Start
    /// under your thumb. Readiness shrank from a full row with a divider
    /// to a glass chip on the plan's top line; tap it for the why.
    private var todayHero: some View {
        let rest = restRecommended
        let resting = rest != nil && !session.isActive
        // Today's plan from the session: the same name, lifts and sets the
        // logger opens. Only UI tests keep the demo's week and top set.
        let names = session.lifts.map(\.name)
        let liftLine = names.prefix(3).joined(separator: " · ") + (names.count > 3 ? "  +\(names.count - 3)" : "")
        let planSets = session.setsTotal
        // About 2.5 min a set, rest included, as everywhere else.
        let planMinutes = Int((Double(planSets) * 2.5).rounded())
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: Space.g2) {
                Caps(text: Motion.uiTesting ? "Push · Week 4" : (session.isActive ? "Under way" : "Today"),
                     color: resting ? Sprint.muted : Sprint.coral)
                Spacer(minLength: Space.g2)
                readinessChip(rest: rest)
            }
            .frame(minHeight: 34)

            if showsWhy, !resting, let why = recovery.today?.why {
                Text(why)
                    .tSub()
                    .padding(.top, Space.g2)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Text(session.title).font(.display(56, .black)).textCase(.uppercase)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, Space.g3)

            Text(liftLine).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                .lineLimit(1).minimumScaleFactor(0.85)

            if let rest {
                HStack(alignment: .top, spacing: Space.g2) {
                    Image(systemName: "moon.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Self.restTint)
                        .padding(.top, 2)
                    Text(String(format: "Readiness %d, Back off, after %.1f h of sleep. Rest today and your streak is safe, or train lighter.", rest.readiness, rest.sleep))
                        .font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Space.g3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Self.restTint.opacity(0.12), in: .rect(cornerRadius: 14, style: .continuous))
                .padding(.top, Space.g4)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("restDayCard")
                .onAppear { TrainingLog.noteRecommendedRest() }
            }

            HStack(spacing: 0) {
                heroStat("\(names.count)", "Lifts")
                statDivider
                if Motion.uiTesting {
                    heroStat("58", "Min")
                    statDivider
                    heroStat("230", "Top set, lb")
                } else {
                    heroStat("\(planSets)", "Sets")
                    statDivider
                    heroStat("\(planMinutes)", "Min, about")
                }
            }
            .padding(.vertical, Space.g3)
            .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))
            .padding(.top, Space.g4)

            HStack(spacing: Space.g2) {
                Button(session.isActive ? "Back to workout" : (resting ? "Train anyway" : (Motion.uiTesting ? "Start push day" : "Start workout"))) {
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
            .padding(.top, Space.g4)
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { HeroBackground(glow: resting ? Self.restTint : Sprint.coral, ghost: .barbell) }
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }

    /// Readiness as one glass chip: the ring and the verdict, or the moon
    /// on a rest day. Tapping it opens the one-line why under it.
    @ViewBuilder private func readinessChip(rest: (readiness: Int, sleep: Double)?) -> some View {
        if rest != nil {
            GlassChip {
                Image(systemName: "moon.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Self.restTint)
                Text("Rest day").font(.footnote.weight(.bold))
            }
            .accessibilityElement(children: .combine)
        } else if let today = recovery.today {
            let score = today.score
            let verdict = today.band.word
            Button {
                Motion.perform(Motion.settle, reduceMotion: reduceMotion) { showsWhy.toggle() }
            } label: {
                GlassChip(leading: 4) {
                    ReadinessRing(value: score, size: 26)
                    Text(verdict).font(.footnote.weight(.bold)).lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(Sprint.muted)
                        .rotationEffect(.degrees(showsWhy ? 180 : 0))
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Readiness \(score), \(verdict)")
            .accessibilityHint(showsWhy ? Text("Hides why") : Text("Shows why"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("readinessChip")
        } else if !recovery.loaded && !healthOff {
            SkeletonGate { SkeletonBlock(width: 112, height: 34, radius: 17) }
        } else {
            // No readiness today: a quiet tag saying what it waits for, never
            // a number. Tap it for what readiness needs.
            ReadinessTag(recovery: recovery, identifier: "readinessEmpty") { explainsReadiness = true }
        }
    }

    private func heroStat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).bigNumber(26)
            Caps(text: label)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var statDivider: some View {
        Rectangle().fill(Sprint.line).frame(width: 1, height: 30)
    }

    // MARK: Day one and Health off

    private var dayOneReadinessLabel: String {
        if let today = recovery.today { return "Readiness \(today.score), \(today.band.word)" }
        return "No readiness yet. \(recovery.emptyState.detail)"
    }

    /// Day one keeps the same shape as every other day: the readiness chip
    /// on the top line, the first workout under it, Start at the bottom.
    private var dayOneHero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: Space.g2) {
                Caps(text: "Day one", color: Sprint.coral)
                Spacer(minLength: Space.g2)
                if let today = recovery.today {
                    GlassChip(leading: 4) {
                        ReadinessRing(value: today.score, size: 26)
                        Text(today.band.word).font(.footnote.weight(.bold)).lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(dayOneReadinessLabel)
                    .accessibilityIdentifier("dayOneReadiness")
                } else {
                    ReadinessTag(recovery: recovery, identifier: "dayOneReadiness") { explainsReadiness = true }
                }
            }
            .frame(minHeight: 34)

            Text("Your first workout builds everything here").font(.display(32, .black)).textCase(.uppercase)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.g3)
            Text("Log it once. Next time, Bruut picks the weights.").tSub()
                .padding(.top, Space.g1)

            HStack(spacing: Space.g2) {
                Button("Start a workout") {
                    // Outside UI tests the onboarding plan is already
                    // today's plan, saved, so it survives a relaunch.
                    if Motion.uiTesting, !FirstPlan.lifts.isEmpty, !session.isActive { session.lifts = FirstPlan.lifts }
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
            .padding(.top, Space.g5)
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { HeroBackground(glow: Sprint.coral, ghost: .plate) }
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }

    /// Health off is a nudge, not today's plan, so it's one slim row at
    /// the bottom instead of a full card under the hero.
    private var healthOffCard: some View {
        HStack(spacing: Space.g3) {
            Image(systemName: "heart.slash.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Sprint.amber)
                .frame(width: 38, height: 38)
                .background(Sprint.amber.opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text("No readiness yet").tTitle()
                Text("It appears after a few nights of sleep in Apple Health. Until then, workouts run as written.").tSub()
            }
            Spacer(minLength: Space.g2)
            Button(recovery.needsAccess ? "Connect" : "Open Health") {
                if recovery.needsAccess {
                    Task { await recovery.connect() }
                } else if let url = URL(string: "x-apple-health://") {
                    openURL(url)
                }
            }
            .buttonStyle(.sprint(.tint, .small))
            .fixedSize()
            .accessibilityIdentifier("openHealthSettings")
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Sprint.amber.opacity(0.3), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("healthOffCard")
    }
}

// MARK: - Home pieces

/// No readiness today: a small quiet tag on the hero's top line, an icon
/// and what readiness is waiting for ("Readiness after 3 nights"), with an
/// info mark. Informational, not a control: no glass, no fill to press, but
/// it opens the explainer. 44 pt to tap without making the row taller. The
/// same tag on day one and every day after, never a number.
private struct ReadinessTag: View {
    let recovery: Recovery
    let identifier: String
    let action: () -> Void

    var body: some View {
        let text: String = Self.text(recovery)
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: Self.icon(recovery))
                    .font(.system(size: 11, weight: .semibold))
                Text(text)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Image(systemName: "info.circle")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Sprint.faint)
            }
            .foregroundStyle(Sprint.muted)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .frame(minHeight: 24)
            .background(Color.white.opacity(0.05), in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
            .padding(.vertical, -5)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("No readiness yet. \(text)")
        .accessibilityHint("Shows what readiness needs")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }

    /// Nights of sleep readiness needs: last night and a normal before it.
    static var nightsNeeded: Int { Recovery.baselineNeeded + 1 }

    /// Short, from the same states as `Recovery.emptyState`.
    static func text(_ recovery: Recovery) -> String {
        if recovery.needsAccess { return "Connect Health" }
        if recovery.nights.isEmpty { return "Readiness after \(nightsNeeded) nights" }
        if recovery.lastNight == nil { return "Last night not logged" }
        return "Night \(min(recovery.nights.count, nightsNeeded)) of \(nightsNeeded)"
    }

    static func icon(_ recovery: Recovery) -> String {
        recovery.needsAccess ? "heart" : "moon.zzz"
    }
}

/// What readiness needs, from the tag: Recovery's own words for why there's
/// none today, the three things it reads, and the one next step.
private struct ReadinessExplainer: View {
    let recovery: Recovery
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let state = recovery.emptyState
        let needed: Int = ReadinessTag.nightsNeeded
        // Only while learning your normal: last night is in, the rest isn't.
        let learning: Bool = (recovery.lastNight != nil) && (recovery.today == nil)
        let counted: Int = min(recovery.nights.count, needed)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                HStack(spacing: Space.g3) {
                    Image(systemName: ReadinessTag.icon(recovery))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Sprint.muted)
                        .frame(width: 44, height: 44)
                        .background(Sprint.s2, in: .circle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Caps(text: "Readiness")
                        Text(state.title).font(.display(26, .black)).textCase(.uppercase)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

                Text(state.detail).tSub()
                    .fixedSize(horizontal: false, vertical: true)

                if learning {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        HStack(spacing: 4) {
                            ForEach(0..<needed, id: \.self) { (i: Int) in
                                Capsule().fill(i < counted ? Color.white.opacity(0.85) : Sprint.s3).frame(height: 6)
                            }
                        }
                        Text("\(counted) of \(needed) nights").tCap()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(counted) of \(needed) nights of sleep so far")
                }

                VStack(alignment: .leading, spacing: Space.g3) {
                    need("moon.zzz", "Last night's sleep, in Apple Health")
                    need("calendar", "\(Recovery.baselineNeeded) nights before it, to learn your normal")
                    need("heart", "HRV and resting heart rate, when your Apple Watch takes them")
                }
                .padding(Space.g4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))

                Text("Until then, workouts run as written.").tSub()
            }
            .padding(.horizontal, Space.g5)
            .padding(.top, Space.g6)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Group {
                if recovery.needsAccess {
                    Button("Connect Apple Health") {
                        Task {
                            await recovery.connect()
                            dismiss()
                        }
                    }
                    .buttonStyle(.sprint())
                } else {
                    Button("Got it") { dismiss() }
                        .buttonStyle(.sprint(.secondary))
                }
            }
            .padding(.horizontal, Space.g5)
            .padding(.bottom, Space.g3)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("readinessExplainer")
    }

    private func need(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Sprint.muted)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(text).font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}


/// A section's caps label with an optional link at the trailing edge.
private struct SectionLabel<Trailing: View>: View {
    let text: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Caps(text: text)
            Spacer()
            trailing
        }
        .padding(.horizontal, 2)
    }
}

extension SectionLabel where Trailing == EmptyView {
    init(text: String) { self.init(text: text) { EmptyView() } }
}

/// A capsule of Liquid Glass for small status on a card.
private struct GlassChip<Content: View>: View {
    var leading: CGFloat = 10
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 6) { content }
            .padding(.leading, leading)
            .padding(.trailing, 11)
            .frame(height: 34)
            .glassEffect(.regular, in: .capsule)
    }
}



/// This week as a half tile: the streak, a bar a session, and what's left.
private struct WeekTile: View {
    let summary: TrainingLog.Summary

    var body: some View {
        let target = max(1, summary.current?.target ?? 4)
        let done = summary.current?.sessions ?? 0
        let left = max(0, target - done)
        HalfTile(ghost: .symbol("flame")) {
            HStack(spacing: 6) {
                StreakFlame(state: left == 0 ? .lit : .building(Double(done) / Double(target)), size: 14)
                Caps(text: "Streak")
                Spacer(minLength: 0)
                if summary.freezes > 0 {
                    Label("\(summary.freezes)", systemImage: "snowflake")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color(red: 0.55, green: 0.8, blue: 1))
                        .labelStyle(.titleAndIcon)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                RollNumber(summary.streak, font: .numeral(28, .black))
                UnitText("weeks")
            }
            Spacer(minLength: Space.g2)
            HStack(spacing: 4) {
                ForEach(0..<target, id: \.self) { i in
                    Capsule().fill(i < done ? Sprint.coral : Sprint.s3).frame(height: 6)
                }
            }
            .sprintAnimation(Motion.settle, value: done)
            (left == 0 ? Text("Week locked in") : Text("\(left) more by Sunday"))
                .font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(done: done, target: target, left: left))
        .accessibilityIdentifier("weeklyStreak")
    }

    private func spoken(done: Int, target: Int, left: Int) -> String {
        let rest = left == 0 ? "locked in" : "\(left) more by Sunday"
        return "Weekly streak, \(summary.streak) weeks. This week \(done) of \(target), \(rest)."
    }
}

// The muscle half tile (`MusclesTile`) lives with the map in MuscleMap.swift.

/// Four stat cards in section 38's style: icon and caps label, the
/// number big, a thin bar and the target under it. Calories and protein
/// open Eat, Steps opens its own screen, and Water is its own card with
/// the bottle and the quick add where your thumb is. Every number is
/// today's from Apple Health or from you; without one the tile shows a
/// dash and what fills it.
private struct DayTiles: View {
    var openEat: () -> Void
    var openSteps: () -> Void
    var openWater: () -> Void
    @Environment(\.zoomNamespace) private var zoom
    @State private var steps = StepsStore.shared
    @State private var meals = MealImports.shared
    @State private var numbers = BodyNumbers.shared

    var body: some View {
        let target = FoodToday.target
        let eaten = FoodToday.eaten
        let proteinTarget = FoodToday.proteinTarget
        let protein = FoodToday.protein
        let hasFood = FoodToday.hasFood
        let stepGoal = steps.goal.goal
        VStack(spacing: Space.g3) {
            StatCardRow {
                Button(action: openEat) {
                    tile(.symbol("flame"), "Calories",
                         value: target.map { FoodToday.left(target: $0, eaten: eaten).grouped } ?? "–",
                         unit: target == nil ? nil : "left",
                         sub: target.map { hasFood ? "\(eaten.grouped) of \($0.grouped)" : "Nothing counted yet" } ?? "Set a target",
                         fill: target.map { Double(eaten) / Double(max(1, $0)) } ?? 0)
                        .overlay(alignment: .topTrailing) { chevron }
                        .contentShape(.rect)
                }
                .pressFeel()
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("caloriesTile")
            } trailing: {
                Button(action: openEat) {
                    tile(.symbol("fork.knife"), "Protein",
                         value: proteinTarget.map { "\(max(0, $0 - protein))" } ?? "–",
                         unit: proteinTarget == nil ? nil : "g to go",
                         sub: proteinTarget.map { hasFood ? "\(protein) of \($0) g" : "Nothing counted yet" } ?? "Set a target",
                         fill: proteinTarget.map { Double(protein) / Double(max(1, $0)) } ?? 0)
                        .overlay(alignment: .topTrailing) { chevron }
                        .contentShape(.rect)
                }
                .pressFeel()
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("proteinTile")
            }
            StatCardRow {
                Button(action: openSteps) {
                    tile(.symbol("figure.walk"), "Steps",
                         value: steps.loaded ? steps.count.grouped : "–",
                         unit: nil,
                         sub: !steps.loaded ? "From Apple Health"
                            : steps.count == 0 ? "None from Apple Health yet"
                            : stepGoal > 0 ? "Goal \(stepGoal.grouped)" : "Goal paused",
                         fill: stepGoal > 0 ? Double(steps.count) / Double(stepGoal) : 0)
                        .overlay(alignment: .topTrailing) { chevron }
                        .contentShape(.rect)
                        .zoomSource(ZoomID.steps, in: zoom, cornerRadius: 18)
                }
                .pressFeel()
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("stepsTile")
            } trailing: {
                // The bottle, today against the goal and the quick add
                // ("addWater"); Steps stretches to its height.
                WaterCard(open: openWater)
            }
        }
        .task {
            // Reads only: Home never asks for Health access. Each tile shows
            // a dash until its number is in.
            if !steps.loaded { await steps.refresh() }
            if !numbers.loaded { await numbers.refresh() }
            await meals.refresh()
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Sprint.faint)
            .padding(.top, 15).padding(.trailing, 12)
    }

    private func tile(_ icon: StatIcon, _ title: String, value: String, unit: String?, sub: String, fill: Double,
                      tint: Color = Sprint.coral) -> some View {
        StatCard(icon: icon, label: title, value: value, unit: unit, minHeight: 118) {
            VStack(alignment: .leading, spacing: 6) {
                Bar(value: fill, tint: tint, height: 4)
                Text(sub).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}
