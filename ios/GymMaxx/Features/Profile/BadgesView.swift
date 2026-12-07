import SwiftUI

/// Every badge, lifts then steps (design/bruut-ahead/DESIGN.md, "Badges"):
/// on black, "14 badges / of 32 earned", the four metals, then a board per
/// family with its earned count, the medals four to a row, each with its
/// name on two lines and the date or the progress under it. Opens from the
/// Progress tab's Badges door and the Awards row on Steps. Every state is
/// from this phone's data.
struct BadgesView: View {
    @Environment(WorkoutSession.self) private var session
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("firstWorkoutDone") private var firstDone = true
    @State private var steps = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var inbox = BadgeInbox.shared
    @State private var open: BadgeInfo?

    var body: some View {
        let now = HomeDemo.now
        let liftBadges = LiftBadge.all
        let stepList = StepAwards.all(store: steps, history: history, remembered: inbox.remembered)
        let lifts = liftBadges.map(\.info)
        let stepAwards = stepList.map(\.info)
        let all = lifts + stepAwards
        let tile = ProgressTileRules.badges(all, now: now)
        let medal = tile.medal.flatMap { id in all.first { $0.id == id } }
        let ladders = Self.ladders(liftBadges, stepList)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ProgressPageHeader(title: "Badges")
                HStack(alignment: .top, spacing: Space.g2) {
                    ProgressHero(number: "\(tile.earned)", noun: "of \(tile.total)", state: "badges earned")
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 4)
                    MedalRing(fraction: tile.fraction, size: 86, line: 5) {
                        if let medal { Medal(spec: medal.spec, size: 62, showsProgress: false) }
                    }
                    .padding(.top, -4)
                    .accessibilityHidden(true)
                }
                .padding(.top, 6)
                let words = sentence(liftBadges, all: all, now: now)
                if !words.isEmpty {
                    ProgressSentence(words: words)
                        .padding(.top, 22)
                }
                ProgressStats(stats: stats(all, now: now))
                    .padding(.top, 18)
                group(lifts)
                    .padding(.top, 18)
                if !stepAwards.isEmpty {
                    TrainCaps(text: "Steps", color: ProgressLook.washWord)
                        .padding(.top, 8)
                        .padding(.bottom, 10)
                        .accessibilityAddTraits(.isHeader)
                    group(stepAwards)
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        .progressPage()
        .accessibilityIdentifier("allBadgesView")
        .sheet(item: $open) { info in
            BadgeDetailSheet(info: info, ladder: ladders[info.id] ?? [])
        }
        .task(id: steps.loaded) {
            if steps.loaded { await history.load() }
        }
        .onAppear {
            // The screenshot walk opens one badge's sheet: the closest
            // locked top rung, so the ladder below it shows the climb.
            guard Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-badgeDetail"), open == nil else { return }
            let tops = lifts.filter { $0.locked && $0.spec.rung == $0.spec.rungs && $0.spec.rungs > 2 && $0.progress > 0 }
            open = tops.max { $0.progress < $1.progress } ?? lifts.first
        }
    }

    /// "**Pull today** earns 12 weeks on target." when today's workout
    /// closes a week that reaches the next weeks rung; then the locked
    /// badge nearest to done: "**95%** of the way to Four plates."
    private func sentence(_ lifts: [LiftBadge], all: [BadgeInfo], now: Date) -> ProgressWords {
        var runs: [ProgressWords.Run] = []
        let summary = TrainingLog.summary(now: now)
        if let week = summary.current, week.sessions + 1 >= week.target, week.sessions < week.target {
            let train = TrainBoardState.make(now: now, session: session, program: program, firstDone: firstDone,
                                             restRecommended: DayKind.isRest)
            if train.today == .toDo,
               let rung = lifts.first(where: { $0.section == .weeks && $0.locked && Int($0.numeral) == summary.streak + 1 }) {
                runs += [.bold("\(train.todayName(session: session)) today"), .plain(" earns \(rung.name.lowercased()) on target.")]
            }
        }
        if let near = all.filter({ $0.locked && $0.progress > 0 && $0.progress < 1 }).max(by: { $0.progress < $1.progress }) {
            if !runs.isEmpty { runs.append(.plain("\n")) }
            runs += [.bold("\(Int((near.progress * 100).rounded()))%"), .plain(" of the way to \(near.name).")]
        }
        return ProgressWords(runs)
    }

    /// "3 in November · 2 within reach · 26 to go".
    private func stats(_ all: [BadgeInfo], now: Date) -> [ProgressStat] {
        let cal = TrainingLog.calendar
        var out: [ProgressStat] = []
        if let thisMonth = cal.dateInterval(of: .month, for: now)?.start,
           let last = cal.date(byAdding: .month, value: -1, to: thisMonth) {
            let n = all.filter { b in b.earnedOn.map { $0 >= last && $0 < thisMonth } ?? false }.count
            if n > 0 { out.append(ProgressStat(value: "\(n)", word: "in \(last.formatted(.dateTime.month(.wide)))")) }
        }
        let near = all.filter { $0.locked && $0.progress >= 0.8 }.count
        if near > 0 { out.append(ProgressStat(value: "\(near)", word: "within reach")) }
        let left = all.filter(\.locked).count
        if left > 0 { out.append(ProgressStat(value: "\(left)", word: "to go")) }
        return out
    }

    /// Each badge's whole ladder, bottom rung first, by badge id.
    static func ladders(_ lifts: [LiftBadge], _ steps: [StepAward]) -> [String: [BadgeInfo]] {
        var out: [String: [BadgeInfo]] = [:]
        for (_, group) in Dictionary(grouping: lifts, by: \.ladder) {
            let infos = group.sorted { $0.rung < $1.rung }.map(\.info)
            for b in infos { out[b.id] = infos }
        }
        for (_, group) in Dictionary(grouping: steps, by: \.ladder) {
            let infos = group.sorted { $0.rung < $1.rung }.map(\.info)
            for b in infos { out[b.id] = infos }
        }
        return out
    }

    @ViewBuilder
    private func group(_ items: [BadgeInfo]) -> some View {
        VStack(spacing: ProgressLook.gap) {
            ForEach(BadgeSection.allCases, id: \.self) { section in
                let mine = items.filter { $0.section == section }
                if !mine.isEmpty {
                    board(section, mine)
                }
            }
        }
    }

    /// A family's tile: its caps and "3 of 8", the medals four to a row.
    private func board(_ section: BadgeSection, _ items: [BadgeInfo]) -> some View {
        let earned = items.filter { !$0.locked }.count
        return VStack(alignment: .leading, spacing: 12) {
            ProgressTileHead(caps: section.title, trailing: "\(earned) of \(items.count)")
                .padding(.horizontal, 16)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: 4),
                      alignment: .center, spacing: 12) {
                ForEach(items) { b in
                    BadgeCell(info: b, medal: 48, identifier: "allBadge-\(b.id)") { open = $0 }
                }
            }
            .padding(.horizontal, 6)
        }
        .padding(.top, 16)
        .padding(.bottom, 14)
        .aheadTile()
        .accessibilityElement(children: .contain)
    }
}

// MARK: - The cell

/// One badge in a row or grid: the medal, its name (up to two lines) with
/// a status line right under it: the date earned, the percent so far, or
/// "Not yet". Tap for its sheet.
struct BadgeCell: View {
    let info: BadgeInfo
    var medal: CGFloat = 52
    /// The UI test id; Profile's and Steps' rows keep `badge-…` and `stepAward-…`.
    var identifier: String? = nil
    let open: (BadgeInfo) -> Void
    @ScaledMetric(relativeTo: .caption2) private var statusHeight: CGFloat = 14

    private var status: String {
        if !info.locked { return info.earnedShort ?? "Earned" }
        if info.progress > 0 { return "\(Int((info.progress * 100).rounded()))%" }
        return "Not yet"
    }

    var body: some View {
        Button { open(info) } label: {
            VStack(spacing: 6) {
                Medal(spec: info.spec, size: medal)
                Text(info.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
                Text(status)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(height: statusHeight)
            }
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, minHeight: Space.minHit)
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(info.locked ? "\(info.name), not yet earned" : "\(info.name), earned")
        .accessibilityValue(info.locked ? info.toGo : (info.earned ?? ""))
        .accessibilityHint("Shows what it is")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier ?? info.cellID)
    }
}
