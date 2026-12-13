import SwiftUI

/// Progress groups the saved awards by kind and opens each ladder.
struct BadgesView: View {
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
        let ladders = Self.ladders(liftBadges, stepList)
        let closest = lifts.filter(\.locked).max { $0.progress < $1.progress }
        ProgressDetailPage(title: "Badges", eyebrow: "Progress", facts: "\(tile.earned) of \(tile.total) earned") {
            if let next = closest {
                Button { open = next } label: {
                    VStack(spacing: 10) {
                        ProgressHeading(text: "Up next")
                        HStack(spacing: 16) {
                            MedalRing(fraction: next.progress, size: 72, line: 3) {
                                Medal(spec: next.spec, size: 54, showsProgress: false)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(next.name).font(.headline)
                                Text(next.toGo).progressCaption()
                            }
                            Spacer(minLength: 0)
                            TileChevron()
                        }
                    }.progressCard()
                }
            }
            VStack(spacing: 0) {
                ProgressHeading(text: "By kind").padding(.top, 8)
                ForEach(BadgeSection.allCases, id: \.self) { section in
                    let items = all.filter { $0.section == section }
                    if let example = items.last(where: { !$0.locked }) ?? items.first {
                        let earned = items.filter { !$0.locked }.count
                        let next = items.first(where: \.locked)
                        NavigationLink {
                            ProgressDetailPage(title: section.title, eyebrow: "Badges", facts: "\(earned) of \(items.count) earned") {
                                VStack(spacing: 0) {
                                    ForEach(items) { badge in
                                        if badge.id != items.first?.id { TileRule() }
                                        Button { open = badge } label: {
                                            HStack(spacing: 12) {
                                                Medal(spec: badge.spec, size: 44)
                                                VStack(alignment: .leading, spacing: 4) {
                                                    Text(badge.name).font(.headline)
                                                    Text(badge.earned ?? badge.toGo).progressCaption()
                                                }
                                                Spacer(minLength: 0)
                                                TileChevron()
                                            }.frame(minHeight: 64).contentShape(.rect)
                                        }.accessibilityIdentifier("allBadge-\(badge.id)")
                                    }
                                }.progressCard(vertical: 8)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Medal(spec: example.spec, size: 40)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(section.title).font(ProgressLook.sentence)
                                    Text("\(earned) of \(items.count) · " + (next.map { "Next · \($0.name)" } ?? "All earned")).progressCaption()
                                }
                                Spacer(minLength: 0)
                                TileChevron()
                            }.frame(minHeight: 64).contentShape(.rect)
                        }
                        .accessibilityIdentifier("badgeKind-" + section.rawValue)
                        TileRule()
                    }
                }
            }.progressCard(vertical: 8)
        }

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
