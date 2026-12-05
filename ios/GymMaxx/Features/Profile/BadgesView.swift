import SwiftUI

/// Every badge, lifts then steps (design/bruut-ahead/DESIGN.md, "Badges"):
/// on black, "14 badges / of 32 earned", the four metals, then a board per
/// family with its earned count, the medals four to a row, each with its
/// name on two lines and the date or the progress under it. Opens from the
/// Progress tab's Badges door and the Awards row on Steps. Every state is
/// from this phone's data.
struct BadgesView: View {
    @State private var steps = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var inbox = BadgeInbox.shared
    @State private var open: BadgeInfo?

    var body: some View {
        let liftBadges = LiftBadge.all
        let stepList = StepAwards.all(store: steps, history: history, remembered: inbox.remembered)
        let lifts = liftBadges.map(\.info)
        let stepAwards = stepList.map(\.info)
        let all = lifts + stepAwards
        let earned = all.filter { !$0.locked }.count
        let ladders = Self.ladders(liftBadges, stepList)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Badges")
                    .padding(.bottom, Space.g4)
                BigCount(number: "\(earned)", noun: earned == 1 ? "badge" : "badges",
                         state: "of \(all.count) earned", stateColor: Sprint.muted)
                    .padding(.bottom, Space.g4)
                MetalKey()
                    .padding(.bottom, Space.g5)
                group(lifts)
                if !stepAwards.isEmpty {
                    Text("Steps")
                        .wide(.tile)
                        .foregroundStyle(Color.white)
                        .padding(.top, Space.g4)
                        .padding(.bottom, Space.g3)
                        .accessibilityAddTraits(.isHeader)
                    group(stepAwards)
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 2)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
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
        ForEach(BadgeSection.allCases, id: \.self) { section in
            let mine = items.filter { $0.section == section }
            if !mine.isEmpty {
                board(section, mine)
                    .padding(.bottom, Space.g5)
            }
        }
    }

    private func board(_ section: BadgeSection, _ items: [BadgeInfo]) -> some View {
        let earned = items.filter { !$0.locked }.count
        return VStack(alignment: .leading, spacing: Space.g3) {
            ProgressCaps(text: section.title, trailing: "\(earned) of \(items.count)")
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: 4),
                      alignment: .center, spacing: Space.g3) {
                ForEach(items) { b in
                    BadgeCell(info: b, medal: 52, identifier: "allBadge-\(b.id)") { open = $0 }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// The four metals in a line, and the rule that keeps gold for records.
private struct MetalKey: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Space.g3) {
                ForEach(MedalMetal.ladderMetals, id: \.self) { m in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(LinearGradient(colors: [MetalRamp.of(m).high.color(), MetalRamp.of(m).mid.color()],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 10, height: 10)
                        Text(m.name).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            Text("Platinum is the top rung. Gold is records only.")
                .font(.caption.weight(.medium))
                .foregroundStyle(Sprint.faint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Each ladder climbs steel, bronze, silver, then platinum at the top. Gold is only for records.")
    }
}

// MARK: - The cell

/// One badge in a row or grid: the medal, its name on two lines (always
/// two, so every cell is the same height), and a status line: the date
/// earned, the percent so far, or "Not yet". Tap for its sheet.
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
                    .foregroundStyle(info.locked ? Sprint.muted : Color.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
                Text(status)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(info.locked ? Sprint.faint : Sprint.muted)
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
