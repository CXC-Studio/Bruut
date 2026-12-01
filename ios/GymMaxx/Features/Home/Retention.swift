import SwiftUI

// What keeps lifters coming back (retention-research.md): a weekly streak
// that treats rest as training, one goal for month one, a Monday recap that
// ties sleep to lifting, and one gentle nudge after a missed week.

// MARK: - Weekly streak

struct WeeklyStreakCard: View {
    let summary: TrainingLog.Summary

    private var current: TrainingWeek? { summary.current }
    private var left: Int { max(0, (current?.target ?? 0) - (current?.sessions ?? 0)) }

    private var note: String {
        let snow = summary.freezes == 0 ? "No snowflakes yet. Four weeks on target earns one."
            : summary.freezes == 1 ? "One snowflake saved for a sick week."
            : "Two snowflakes saved for sick weeks."
        if left == 0 { return "Week locked in. Anything more is a bonus. \(snow)" }
        let more = left == 1 ? "One more" : "\(spelled(left).capitalized) more"
        return "\(more) by Sunday. \(snow)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Weekly streak").tCap()
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        RollNumber(summary.streak, font: .display(40, .black))
                        Text(summary.streak == 1 ? "WEEK" : "WEEKS").font(.display(40, .black))
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer()
                StreakFlame(state: left == 0 ? .lit : .building(Double(current?.sessions ?? 0) / Double(max(1, current?.target ?? 1))), size: 34)
                    .animation(Motion.brisk, value: current?.sessions)
            }
            WeekColumns(weeks: summary.weeks)
            if let current {
                VStack(alignment: .leading, spacing: Space.g2) {
                    HStack {
                        Text("This week").tTitle()
                        Spacer()
                        Text("\(current.sessions) of \(current.target)").tTitle().monospacedDigit()
                    }
                    Bar(value: Double(min(current.sessions, current.target)) / Double(max(1, current.target)), height: 6)
                }
            }
            Text(note).tSub()
        }
        .panel()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Weekly streak, \(summary.streak) weeks. This week \(current?.sessions ?? 0) of \(current?.target ?? 0). \(note)")
        .accessibilityIdentifier("weeklyStreak")
    }

    private func spelled(_ n: Int) -> String {
        ["zero", "one", "two", "three", "four", "five", "six"][min(6, max(0, n))]
    }
}

/// One column a week, one notch a session, a snowflake for a frozen week.
struct WeekColumns: View {
    let weeks: [TrainingWeek]

    var body: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(weeks) { week in
                VStack(spacing: 3) {
                    if week.state == .frozen {
                        Image(systemName: "snowflake")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(red: 0.55, green: 0.8, blue: 1))
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(Color(red: 0.55, green: 0.8, blue: 1).opacity(0.14), in: .rect(cornerRadius: 5, style: .continuous))
                    } else {
                        ForEach((0..<week.target).reversed(), id: \.self) { i in
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .fill(fill(week, notch: i))
                                .frame(height: max(4, 40 / CGFloat(week.target) - 3))
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(2)
                .overlay {
                    if week.state == .current {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Sprint.coral.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    }
                }
            }
        }
        .frame(height: 48)
        .accessibilityHidden(true)
    }

    private func fill(_ w: TrainingWeek, notch: Int) -> Color {
        guard notch < w.sessions else { return Sprint.s2 }
        return w.state == .missed ? Sprint.muted.opacity(0.5) : Sprint.coral
    }
}

/// When readiness says rest, say plainly that the streak is safe.
struct RestDayCard: View {
    let readiness: Int
    let sleep: Double

    var body: some View {
        HStack(alignment: .top, spacing: Space.g3) {
            Image(systemName: "moon.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color(red: 0.62, green: 0.6, blue: 1))
                .frame(width: 34, height: 34)
                .background(Color(red: 0.37, green: 0.36, blue: 0.9).opacity(0.18), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text("Rest today. Your streak is safe.").tTitle()
                Text(String(format: "Readiness %d after %.1f h of sleep. Recommended rest never counts against you.", readiness, sleep)).tSub()
            }
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("restDayCard")
    }
}

// MARK: - First 12 sessions

struct FirstSessionsCard: View {
    let done: Int
    private let goal = TrainingLog.firstGoal
    private let milestones: [(Int, String)] = [(1, "First session"), (3, "Three in"), (7, "A week's habit"), (12, "Month one, done")]

    var body: some View {
        VStack(spacing: Space.g4) {
            HStack(spacing: Space.g4) {
                ZStack {
                    Circle().stroke(Sprint.s2, lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: Double(done) / Double(goal))
                        .stroke(Sprint.coral, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: -2) {
                        Text("\(done)").font(.display(36, .black)).monospacedDigit().contentTransition(.numericText())
                        Text("of \(goal)").tCap()
                    }
                }
                .frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Your first 12 sessions").tTitle()
                    Text("Lifters who stick train most weeks in month one. Short sessions count.").tSub()
                }
            }
            VStack(spacing: 0) {
                ForEach(Array(milestones.enumerated()), id: \.offset) { i, m in
                    let hit = done >= m.0
                    HStack(spacing: Space.g3) {
                        Text("\(m.0)").font(.display(18, .heavy)).monospacedDigit()
                            .foregroundStyle(hit ? Sprint.coralInk : Sprint.muted)
                            .frame(width: 30, height: 30)
                            .background(hit ? Sprint.coral : Sprint.s2, in: .circle)
                        Text(m.1).tTitle().foregroundStyle(hit ? .white : Sprint.muted)
                        Spacer()
                        if hit { Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(Sprint.coral) }
                    }
                    .padding(.vertical, Space.g2)
                    if i < milestones.count - 1 { Divider().overlay(Sprint.line) }
                }
            }
        }
        .panel()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Your first 12 sessions: \(done) done")
        .accessibilityIdentifier("firstSessions")
    }
}

// MARK: - Comeback

struct ComebackCard: View {
    @Environment(WorkoutSession.self) private var session
    private let lifts = Lift.comeback

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            Text("Welcome back").tCap().foregroundStyle(Sprint.coral)
            Text("25-minute comeback").font(.display(30, .black)).textCase(.uppercase)
            Text("A busy week happens. Three lifts at 90% of your weights to get the rhythm back.").tSub()
            VStack(spacing: 0) {
                ForEach(Array(lifts.enumerated()), id: \.element.id) { i, lift in
                    HStack {
                        Text(lift.name).tTitle()
                        Spacer()
                        Text(lift.target).tSub().monospacedDigit()
                        Text("\(lift.today)").font(.display(20, .heavy)).monospacedDigit().frame(width: 52, alignment: .trailing)
                    }
                    .padding(.vertical, Space.g2)
                    if i < lifts.count - 1 { Divider().overlay(Sprint.line) }
                }
            }
            Button("Start the comeback") {
                if !session.isActive { session.lifts = lifts }
                session.start()
            }
            .buttonStyle(.sprint())
            .accessibilityIdentifier("startComeback")
            Text("One reminder per missed week. Then Bruut goes quiet.").tCap().frame(maxWidth: .infinity)
        }
        .panel()
        .accessibilityIdentifier("comebackCard")
    }
}

extension Lift {
    /// A lighter copy for the comeback: 3 sets at 90%, same reps.
    func lighter(_ fraction: Double, sets: Int) -> Lift {
        let step = equipment == .barbell ? 5.0 : 2.5
        let w = Int((Double(today) * fraction / step).rounded() * step)
        return Lift(id: "\(id)-comeback", name: name, kit: kit, sets: sets, reps: reps, today: w,
                    best: best, bestReps: bestReps, bestWhen: bestWhen, e1rm: e1rm, gain: gain,
                    trend: trend, history: history, repBests: repBests, volume: volume,
                    primary: primary, secondary: secondary, steps: steps, cue: cue, mistake: mistake,
                    restSeconds: min(restSeconds, 120), hands: hands, unilateral: unilateral)
    }

    static var comeback: [Lift] {
        ["bench", "ohp", "incline"].compactMap { id in Mock.lifts.first { $0.id == id }?.lighter(0.9, sets: 3) }
    }
}

// MARK: - Monday recap

struct RecapCard: View {
    let recap: TrainingLog.Recap
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Week \(recap.weekNumber) recap").tCap().foregroundStyle(Sprint.coral)
                    Text("\(recap.sessions) of \(recap.target) · \(recap.records.count) \(recap.records.count == 1 ? "record" : "records")").tTitle()
                    Text("How sleep lined up with your best sets, and next week's weights.").tSub().multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(Sprint.muted)
            }
            .padding(Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).stroke(Sprint.coral.opacity(0.3), lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("recapCard")
    }
}

/// Three story cards every Monday: what you did, how sleep lined up with
/// your best sets, and next week's weights. Tap the right side or Next to
/// go on, the left side to go back.
struct RecapView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recap: TrainingLog.Recap
    @State private var page = 0
    private let pages = 3

    private var shareText: String {
        "Week \(recap.weekNumber): \(recap.sessions) of \(recap.target) sessions, \(recap.records.count) records, \(recap.streak)-week streak. Logged with Bruut."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            HStack(spacing: 4) {
                ForEach(0..<pages, id: \.self) { i in
                    Capsule().fill(i <= page ? Color.white : Sprint.s3).frame(height: 3)
                }
            }
            .padding(.top, Space.g3)
            .accessibilityHidden(true)

            HStack {
                Spacer()
                IconButton(systemName: "xmark", label: "Close recap") { dismiss() }
                    .accessibilityIdentifier("closeRecap")
            }

            ZStack(alignment: .topLeading) {
                switch page {
                case 0: whatYouDid
                case 1: sleepAndLifting
                default: nextWeek
                }
            }
            .id(page)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                              removal: .move(edge: .leading).combined(with: .opacity)))
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { e in
                if e.location.x < 110 { go(-1) } else { go(1) }
            })

            Spacer(minLength: 0)

            HStack(spacing: Space.g3) {
                ShareLink(item: shareText) { Label("Share", systemImage: "square.and.arrow.up") }
                    .buttonStyle(.sprint(.secondary, .large))
                Button(page == pages - 1 ? "Done" : "Next") {
                    if page == pages - 1 { dismiss() } else { go(1) }
                }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("recapNext")
            }
            .padding(.bottom, Space.g3)
        }
        .padding(.horizontal, Space.g5)
        .background(Sprint.bg.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: page)
    }

    private func go(_ delta: Int) {
        let next = page + delta
        guard next >= 0, next < pages else { if next >= pages { dismiss() }; return }
        withAnimation(Motion.calm) { page = next }
    }

    private func headline(_ cap: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(cap).tCap().foregroundStyle(Sprint.coral)
            Text(title).font(.display(52, .black)).textCase(.uppercase).lineSpacing(-8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var whatYouDid: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            headline("Week \(recap.weekNumber) recap", "\(recap.sessions) of \(recap.target).\nStreak: \(recap.streak) weeks")
            HStack(spacing: Space.g2) {
                stat("\(recap.sessions)", "sessions")
                stat(recap.volumeChange >= 0 ? "+\(recap.volumeChange)%" : "\(recap.volumeChange)%", "volume")
                stat("\(recap.records.count)", recap.records.count == 1 ? "record" : "records", gold: !recap.records.isEmpty)
            }
            Text(recap.records.isEmpty ? "No records this week. Consistency is what makes the next one."
                 : "New bests: \(recap.records.joined(separator: " and ")).").tSub()
            if let badge = LiftBadge.all.first(where: { $0.id == "three-plates" }), !recap.records.isEmpty {
                HStack(spacing: Space.g3) {
                    PlateBadge(badge: badge, size: 52, showsProgress: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("New badge").font(.caption.weight(.bold)).foregroundStyle(Sprint.gold)
                        Text(badge.name).tTitle()
                        Text(badge.earned ?? "").tSub()
                    }
                    Spacer(minLength: 0)
                }
                .padding(Space.g3)
                .background(Sprint.goldSoft, in: .rect(cornerRadius: 18, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("recapBadge")
            }
        }
        .accessibilityIdentifier("recapPage0")
    }

    private var sleepAndLifting: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            headline("Recovery and lifting", "You lift best\nafter 7 hours")
            HStack(alignment: .bottom, spacing: Space.g4) {
                ForEach(Array(recap.nights.enumerated()), id: \.offset) { _, n in
                    VStack(spacing: Space.g1) {
                        if n.record {
                            RecordMark(size: 16)
                        }
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(n.sleep >= 7 ? Sprint.coral : Sprint.amber.opacity(0.7))
                            .frame(width: 34, height: max(8, CGFloat(n.sleep) * 14))
                        Text(n.day).tCap()
                        Text(String(format: "%.1f h", n.sleep)).font(.caption2.weight(.semibold)).foregroundStyle(Sprint.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(recap.nights.map { String(format: "%@, %.1f hours", $0.day, $0.sleep) }.joined(separator: ". "))
            Text(recap.sleepLine).tSub()
        }
        .accessibilityIdentifier("recapPage1")
    }

    private var nextWeek: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            headline("Next week", "Push, Legs, Pull\nat these weights")
            VStack(spacing: 0) {
                ForEach(Array(Mock.lifts.prefix(3).enumerated()), id: \.element.id) { i, lift in
                    HStack {
                        Text(lift.name).tTitle()
                        Spacer()
                        Text(lift.target).tSub().monospacedDigit()
                        Text("\(Loading.nudge(lift.today, up: true, lift.equipment))")
                            .font(.display(24, .heavy)).monospacedDigit()
                            .frame(width: 60, alignment: .trailing)
                    }
                    .padding(.vertical, Space.g3)
                    if i < 2 { Divider().overlay(Sprint.line) }
                }
            }
            Text("Adapt adjusts each one on the day from your readiness.").tSub()
        }
        .accessibilityIdentifier("recapPage2")
    }

    private func stat(_ value: String, _ label: String, gold: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.display(36, .black)).monospacedDigit().foregroundStyle(gold ? Sprint.gold : .white)
            Text(label).tCap()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.g3)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
}
