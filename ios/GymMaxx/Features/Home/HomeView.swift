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

    @State private var showsWhy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                ScreenHeader(small: Day.today, title: firstDone ? "Today" : (name.isEmpty ? "Hey" : "Hey, \(name)")).rise(0, $shown)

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
                    DayTiles { path.append(Route.steps) }
                }
                .rise(3, $shown)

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

                if healthOff { healthOffCard.rise(4, $shown) }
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

    private static let restTint = Color(red: 0.62, green: 0.6, blue: 1)

    /// The one thing Home is for: what you're lifting today, with Start
    /// under your thumb. Readiness shrank from a full row with a divider
    /// to a glass chip on the plan's top line; tap it for the why.
    private var todayHero: some View {
        let rest = restRecommended
        let resting = rest != nil && !session.isActive
        let names = Mock.lifts.map(\.name)
        let liftLine = names.prefix(3).joined(separator: " · ") + (names.count > 3 ? "  +\(names.count - 3)" : "")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: Space.g2) {
                Caps(text: "Push · Week 4", color: resting ? Sprint.muted : Sprint.coral)
                Spacer(minLength: Space.g2)
                readinessChip(rest: rest)
            }
            .frame(minHeight: 34)

            if showsWhy, !resting, !healthOff {
                Text(recovery.hasData ? recovery.why : "Sleep and HRV are above your normal. Water is lowest.")
                    .tSub()
                    .padding(.top, Space.g2)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Text(Mock.workoutName).font(.display(56, .black)).textCase(.uppercase)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, Space.g3)

            Text(liftLine).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                .lineLimit(1).minimumScaleFactor(0.85)

            if let rest {
                HStack(alignment: .top, spacing: Space.g2) {
                    Image(systemName: "moon.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Self.restTint)
                        .padding(.top, 2)
                    Text(String(format: "Readiness %d after %.1f h of sleep. Rest today and your streak is safe.", rest.readiness, rest.sleep))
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
                heroStat("58", "Min")
                statDivider
                heroStat("230", "Top set, lb")
            }
            .padding(.vertical, Space.g3)
            .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))
            .padding(.top, Space.g4)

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
        } else if healthOff {
            EmptyView()
        } else if !recovery.loaded {
            SkeletonGate { SkeletonBlock(width: 112, height: 34, radius: 17) }
        } else {
            let score = recovery.hasData ? recovery.readiness : 84
            let verdict = recovery.hasData ? recovery.verdict : "Go heavy"
            Button {
                withAnimation(Motion.brisk) { showsWhy.toggle() }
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
        }
    }

    private func heroStat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.display(26, .heavy)).monospacedDigit()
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
        recovery.hasData ? "Readiness \(recovery.readiness), \(recovery.verdict)" : "Readiness shows up tomorrow. Wear your Watch to bed."
    }

    /// Day one keeps the same shape as every other day: the readiness chip
    /// on the top line, the first workout under it, Start at the bottom.
    private var dayOneHero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: Space.g2) {
                Caps(text: "Day one", color: Sprint.coral)
                Spacer(minLength: Space.g2)
                Group {
                    if recovery.hasData {
                        GlassChip(leading: 4) {
                            ReadinessRing(value: recovery.readiness, size: 26)
                            Text(recovery.verdict).font(.footnote.weight(.bold)).lineLimit(1)
                        }
                    } else if !healthOff {
                        GlassChip(leading: 4) {
                            Circle()
                                .stroke(Sprint.s3, style: StrokeStyle(lineWidth: 2.5, dash: [2.5, 3.5]))
                                .frame(width: 22, height: 22)
                                .padding(2)
                            Text("Readiness tomorrow").font(.footnote.weight(.bold)).foregroundStyle(Sprint.muted)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(dayOneReadinessLabel)
                .accessibilityIdentifier("dayOneReadiness")
            }
            .frame(minHeight: 34)

            Text("Your first workout builds everything here").font(.display(32, .black)).textCase(.uppercase)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.g3)
            Text("Log it once. Next time, Bruut picks the weights.").tSub()
                .padding(.top, Space.g1)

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
                Text("Readiness is off").tTitle()
                Text("Weights still come from your logs.").tSub()
            }
            Spacer(minLength: Space.g2)
            Button("Turn on") {
                if let url = URL(string: "x-apple-health://") { openURL(url) }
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

/// The small caps label section 38 uses on every card.
private struct Caps: View {
    let text: String
    var color: Color = Sprint.muted

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .tracking(0.6)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .lineLimit(1)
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

/// The hero's surface: the card, a soft glow from the top left in the
/// day's colour, and the day's gear drawn big and faint behind the name.
private struct HeroBackground: View {
    let glow: Color
    let ghost: EquipmentGlyph.Kind

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Sprint.s1
            RadialGradient(colors: [glow.opacity(0.2), glow.opacity(0)], center: .topLeading, startRadius: 0, endRadius: 280)
            EquipmentIcon(kind: ghost, size: 150, weight: .light)
                .foregroundStyle(Color.white)
                .opacity(0.05)
                .rotationEffect(.degrees(-11))
                .offset(x: 34, y: 46)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A stat card's surface without its number layout, for Home's two
/// half-width tiles.
private struct HalfTile<Content: View>: View {
    let ghost: StatIcon
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(alignment: .leading, spacing: Space.g1) { content }
            .padding(.vertical, Space.g3)
            .padding(.leading, 11)
            .padding(.trailing, 10)
            .frame(maxWidth: .infinity, minHeight: 132, maxHeight: .infinity, alignment: .topLeading)
            .background(alignment: .bottomTrailing) {
                ZStack(alignment: .bottomTrailing) {
                    shape.fill(Sprint.s1)
                    CardGhost(icon: ghost)
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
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
                RollNumber(summary.streak, font: .display(28, .black))
                UnitText("weeks")
            }
            Spacer(minLength: Space.g2)
            HStack(spacing: 4) {
                ForEach(0..<target, id: \.self) { i in
                    Capsule().fill(i < done ? Sprint.coral : Sprint.s3).frame(height: 6)
                }
            }
            .animation(Motion.brisk, value: done)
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

/// The muscle map as a half tile: both figures small and the one muscle
/// that's short this week. Tap for the full map.
private struct MusclesTile: View {
    var open: () -> Void
    private let week = MuscleWeek.demo

    private var line: String {
        let big: [Muscle] = [.hamstrings, .quads, .chest, .lats, .upperback, .glutes]
        if let short = big.first(where: { week.setsOf($0) < 5 }) {
            return "\(short.name) short, \(MuscleShade.setsText(week.setsOf(short))) of 10 sets"
        }
        return "Every big muscle in range"
    }

    var body: some View {
        Button(action: open) {
            HalfTile(ghost: .symbol("figure.strengthtraining.traditional")) {
                HStack(spacing: 6) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Sprint.coral)
                        .frame(width: 14, height: 14)
                    Caps(text: "Muscles")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Sprint.faint)
                }
                MuscleMapView(mode: .sets, week: week, selected: .constant(nil), interactive: false)
                    .frame(height: 66)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Text(line).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Muscles this week. \(line).")
        .accessibilityHint("Opens the muscle map")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("musclesCard")
    }
}

/// Four stat cards in section 38's style: icon and caps label, the
/// number big, a thin bar and the target under it. Water keeps its plus
/// where your thumb is, and Steps opens its own screen.
private struct DayTiles: View {
    var openSteps: () -> Void
    @AppStorage("waterOz") private var oz = 58

    private var target: Int { BodyNumbers.shared.savedTarget ?? Mock.calorieGoal }
    private static let water = Color(red: 0.4, green: 0.72, blue: 1)

    var body: some View {
        VStack(spacing: Space.g3) {
            StatCardRow {
                tile(.symbol("flame"), "Calories", value: max(0, target - Mock.eaten).grouped, unit: "left",
                     sub: "\(Mock.eaten.grouped) of \(target.grouped)", fill: Double(Mock.eaten) / Double(target))
            } trailing: {
                tile(.symbol("fork.knife"), "Protein", value: "52", unit: "g to go", sub: "148 of 200 g", fill: 148.0 / 200)
            }
            StatCardRow {
                Button(action: openSteps) {
                    tile(.symbol("figure.walk"), "Steps", value: "8,421", unit: nil, sub: "Goal 10,000", fill: 0.84)
                        .overlay(alignment: .topTrailing) {
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Sprint.faint)
                                .padding(.top, 15).padding(.trailing, 12)
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("stepsTile")
            } trailing: {
                tile(.symbol("drop"), "Water", value: "\(oz)", unit: "oz", sub: "of 96 oz", fill: Double(oz) / 96, tint: Self.water)
                    .overlay(alignment: .topTrailing) {
                        Button {
                            withAnimation(Motion.brisk) { oz = min(oz + 8, 160) }
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundStyle(Sprint.coral)
                                .frame(width: 32, height: 32)
                                .background(Sprint.coralSoft, in: .circle)
                                .contentShape(.circle)
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.increase, trigger: oz)
                        .padding(.top, 8).padding(.trailing, 8)
                        .accessibilityLabel("Add 8 ounces of water")
                        .accessibilityIdentifier("addWater")
                    }
            }
        }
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
