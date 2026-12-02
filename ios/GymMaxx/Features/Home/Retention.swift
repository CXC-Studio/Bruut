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

    /// One line, not a chart: the streak, this week's sessions as dots,
    /// and what's left. The 12-week chart lives in the weekly recap.
    var body: some View {
        HStack(spacing: Space.g3) {
            StreakFlame(state: left == 0 ? .lit : .building(Double(current?.sessions ?? 0) / Double(max(1, current?.target ?? 1))), size: 30)
                .animation(Motion.brisk, value: current?.sessions)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    RollNumber(summary.streak, font: .display(26, .black))
                    Text("WEEK STREAK").font(.display(26, .black))
                }
                Text(shortNote).tSub()
            }
            Spacer(minLength: 0)
            if let current {
                HStack(spacing: 5) {
                    ForEach(0..<current.target, id: \.self) { i in
                        Circle()
                            .fill(i < current.sessions ? Sprint.coral : Sprint.s3)
                            .frame(width: 10, height: 10)
                    }
                }
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.vertical, Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Weekly streak, \(summary.streak) weeks. This week \(current?.sessions ?? 0) of \(current?.target ?? 0). \(note)")
        .accessibilityIdentifier("weeklyStreak")
    }

    private var shortNote: String {
        let snow = summary.freezes == 0 ? "" : summary.freezes == 1 ? " · 1 snowflake" : " · 2 snowflakes"
        if left == 0 { return "Week locked in" + snow }
        return (left == 1 ? "One more" : "\(spelled(left).capitalized) more") + " by Sunday" + snow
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

// MARK: - First 12 sessions

struct FirstSessionsCard: View {
    let done: Int
    private let goal = TrainingLog.firstGoal
    private let milestones: [(Int, String)] = [(1, "First"), (3, "Three in"), (7, "Habit"), (12, "Month one")]

    /// How far along the track the fill reaches: each gap between
    /// milestones is an equal step, whatever its session count.
    private var progress: Double {
        let stops = milestones.map(\.0)
        guard done > stops[0] else { return 0 }
        for i in 0..<(stops.count - 1) where done <= stops[i + 1] {
            let part = Double(done - stops[i]) / Double(stops[i + 1] - stops[i])
            return (Double(i) + part) / Double(stops.count - 1)
        }
        return 1
    }

    /// One row and one track instead of a ring and a four-row list: the
    /// count, the line, and four stops you can see coming.
    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("First 12 sessions")
                        .font(.caption2.weight(.bold)).tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Sprint.coral)
                    Text("Short sessions count.").tSub()
                }
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(done)").font(.display(30, .black)).monospacedDigit().contentTransition(.numericText())
                    UnitText("of \(goal)")
                }
            }

            VStack(spacing: Space.g2) {
                HStack(spacing: 0) {
                    ForEach(milestones.indices, id: \.self) { i in
                        let m = milestones[i]
                        let hit = done >= m.0
                        Text("\(m.0)")
                            .font(.display(15, .heavy)).monospacedDigit()
                            .foregroundStyle(hit ? Sprint.coralInk : Sprint.muted)
                            .frame(width: 30, height: 30)
                            .background(hit ? Sprint.coral : Sprint.s2, in: .circle)
                            .overlay { Circle().strokeBorder(hit ? Color.clear : Sprint.s3, lineWidth: 1.5) }
                            .frame(maxWidth: .infinity)
                    }
                }
                .background {
                    GeometryReader { g in
                        let inset = g.size.width / CGFloat(milestones.count * 2)
                        let span = g.size.width - inset * 2
                        ZStack(alignment: .leading) {
                            Capsule().fill(Sprint.s3).frame(height: 3)
                            Capsule().fill(Sprint.coral).frame(width: span * progress, height: 3)
                        }
                        .frame(width: span)
                        .offset(x: inset)
                        .frame(maxHeight: .infinity)
                    }
                }
                HStack(spacing: 0) {
                    ForEach(milestones.indices, id: \.self) { i in
                        let m = milestones[i]
                        Text(m.1).font(.caption2.weight(.semibold))
                            .foregroundStyle(done >= m.0 ? .white : Sprint.muted)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .panel()
        .accessibilityElement(children: .ignore)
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
            Text(lifts.isEmpty ? "A busy week happens. Start light and get the rhythm back."
                 : "A busy week happens. \(lifts.count == 1 ? "One lift" : "\(lifts.count) lifts") at 90% of last time's weights to get the rhythm back.").tSub()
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
                if !session.isActive, !lifts.isEmpty { session.lifts = lifts }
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

    /// The last three lifts you logged, at 90% of last time's top set. The
    /// screenshot walk uses the demo lifts.
    static var comeback: [Lift] {
        if Motion.uiTesting {
            return ["bench", "ohp", "incline"].compactMap { id in Mock.lifts.first { $0.id == id }?.lighter(0.9, sets: 3) }
        }
        var names: [String] = []
        for s in LiftHistory.all.sorted(by: { $0.date > $1.date }) {
            if names.contains(where: { $0.lowercased() == s.lift.lowercased() }) { continue }
            names.append(s.lift)
            if names.count == 3 { break }
        }
        return names.compactMap { name -> Lift? in
            guard let e = ExerciseLibrary.named(name),
                  let top = LiftHistory.lastWorkout(for: name).max(by: { $0.weight < $1.weight }) else { return nil }
            let base = Lift.planned(e, scheme: "3 × \(top.reps)", weight: top.weight)
            return LiftHistory.apply(base).lighter(0.9, sets: 3)
        }
    }
}

// MARK: - Monday recap

struct RecapCard: View {
    let recap: TrainingLog.Recap
    let open: () -> Void

    /// One slim row: a coral tile, the week in a line, and a way in.
    var body: some View {
        Button(action: open) {
            HStack(spacing: Space.g3) {
                Image(systemName: "calendar")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Sprint.coral)
                    .frame(width: 40, height: 40)
                    .background(Sprint.coralSoft, in: .rect(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Week \(recap.weekNumber) recap")
                        .font(.caption2.weight(.bold)).tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(Sprint.coral)
                    Text("\(recap.sessions) of \(recap.target) sessions · \(recap.records.count) \(recap.records.count == 1 ? "record" : "records")").tTitle()
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Sprint.muted)
            }
            .padding(.horizontal, Space.g3)
            .padding(.vertical, Space.g3)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Sprint.coral.opacity(0.25), lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens your week: sessions, sleep and next week's weights")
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
    @State private var card: Image?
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
                Group {
                    if let card {
                        ShareLink(item: card, subject: Text("Week \(recap.weekNumber) on Bruut"), message: Text(shareText),
                                  preview: SharePreview("Week \(recap.weekNumber) recap", image: card)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    } else {
                        ShareLink(item: shareText) { Label("Share", systemImage: "square.and.arrow.up") }
                    }
                }
                .buttonStyle(.sprint(.secondary, .large))
                .accessibilityIdentifier("shareRecap")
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
        .task { renderCard() }
    }

    /// The week as a story-size card (1080 by 1920), so a share lands as
    /// a picture and not a line of text.
    private func renderCard() {
        let renderer = ImageRenderer(content: RecapShareCard(recap: recap).frame(width: 360, height: 640))
        renderer.scale = 3
        if let ui = renderer.uiImage { card = Image(uiImage: ui) }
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
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("Last 12 weeks").tCap()
                WeekColumns(weeks: TrainingLog.summary().weeks)
            }
            Text(recap.records.isEmpty ? "No records this week. Consistency is what makes the next one."
                 : "New bests: \(recap.records.joined(separator: " and ")).").tSub()
            if let badge = weekBadge {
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

    /// Monday to Sunday of the week the recap covers.
    private var weekRange: Range<Date>? {
        let cal = TrainingLog.calendar
        guard let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start,
              let lastWeek = cal.date(byAdding: .day, value: -7, to: thisWeek) else { return nil }
        return lastWeek..<thisWeek
    }

    /// A badge earned during the recap's week, if one was.
    private var weekBadge: LiftBadge? {
        if Motion.uiTesting {
            return recap.records.isEmpty ? nil : LiftBadge.all.first { $0.id == "three-plates" }
        }
        guard let range = weekRange else { return nil }
        return LiftBadge.all.first { b in b.earnedOn.map { range.contains($0) } ?? false }
    }

    /// The heaviest set of each lift logged that week, heaviest first.
    private var weekTopSets: [LoggedSet] {
        guard let range = weekRange else { return [] }
        let byLift = Dictionary(grouping: LiftHistory.all.filter { range.contains($0.date) }, by: { $0.lift.lowercased() })
        let tops = byLift.values.compactMap { list in
            list.max { a, b in a.weight == b.weight ? a.reps < b.reps : a.weight < b.weight }
        }
        return Array(tops.sorted { $0.weight > $1.weight }.prefix(3))
    }

    private func hours(_ h: Double) -> String { h > 0 ? String(format: "%.1f h", h) : "–" }

    private var sleepAndLifting: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            headline("Recovery and lifting", "Sleep before\nyour sessions")
            HStack(alignment: .bottom, spacing: Space.g4) {
                ForEach(Array(recap.nights.enumerated()), id: \.offset) { _, n in
                    VStack(spacing: Space.g1) {
                        if n.record {
                            RecordMark(size: 16)
                        }
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(n.sleep <= 0 ? Sprint.s3 : n.sleep >= 7 ? Sprint.coral : Sprint.amber.opacity(0.7))
                            .frame(width: 34, height: max(8, CGFloat(n.sleep) * 14))
                        Text(n.day).tCap()
                        Text(hours(n.sleep)).font(.caption2.weight(.semibold)).foregroundStyle(Sprint.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(recap.nights.map { $0.sleep > 0 ? String(format: "%@, %.1f hours", $0.day, $0.sleep) : "\($0.day), no sleep data" }.joined(separator: ". "))
            Text(recap.sleepLine).tSub()
        }
        .accessibilityIdentifier("recapPage1")
    }

    @ViewBuilder private var nextWeek: some View {
        if Motion.uiTesting { sampleNextWeek } else { topSetsPage }
    }

    /// Real accounts: last week's heaviest set of each lift, from the log.
    private var topSetsPage: some View {
        let tops = weekTopSets
        return VStack(alignment: .leading, spacing: Space.g5) {
            headline("Week \(recap.weekNumber)", "Your top sets")
            if tops.isEmpty {
                Text("No sets were logged that week, so there's nothing to beat yet.").tSub()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(tops.enumerated()), id: \.offset) { i, s in
                        HStack {
                            Text(s.lift).tTitle()
                            Spacer()
                            Text("\(s.weight) × \(s.reps)")
                                .font(.display(24, .heavy)).monospacedDigit()
                        }
                        .padding(.vertical, Space.g3)
                        .accessibilityElement(children: .combine)
                        if i < tops.count - 1 { Divider().overlay(Sprint.line) }
                    }
                }
                Text("The heaviest set of each lift you logged that week.").tSub()
            }
        }
        .accessibilityIdentifier("recapPage2")
    }

    /// The screenshot walk's mockup page.
    private var sampleNextWeek: some View {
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

/// The shareable week: the count huge, the streak flame, the records in
/// gold and twelve weeks of bars. Drawn for a story, 9 by 16.
struct RecapShareCard: View {
    let recap: TrainingLog.Recap

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            HStack {
                Text("Week \(recap.weekNumber)").tCap().foregroundStyle(Sprint.coral)
                Spacer()
                Text("BRUUT").font(.display(18, .black)).foregroundStyle(.white)
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(recap.sessions) of \(recap.target)")
                    .font(.display(96, .black)).textCase(.uppercase)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(recap.sessions >= recap.target ? "Sessions. Week done." : "Sessions this week").tTitle()
            }
            HStack(spacing: Space.g3) {
                StreakFlame(state: .lit, size: 28)
                Text("\(recap.streak)-week streak").font(.display(26, .black)).textCase(.uppercase)
            }
            if !recap.records.isEmpty {
                VStack(alignment: .leading, spacing: Space.g2) {
                    ForEach(recap.records.prefix(3), id: \.self) { r in
                        HStack(spacing: Space.g2) {
                            RecordMark(size: 18)
                            Text(r).tTitle().foregroundStyle(Sprint.gold).lineLimit(1)
                        }
                    }
                }
            }
            Text(recap.volumeChange >= 0 ? "Volume up \(recap.volumeChange)% on last week" : "Volume down \(-recap.volumeChange)% on last week")
                .tSub()
            Spacer(minLength: 0)
            WeekColumns(weeks: TrainingLog.summary().weeks)
                .frame(height: 64)
        }
        .padding(Space.g6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Sprint.bg)
        .environment(\.colorScheme, .dark)
    }
}
