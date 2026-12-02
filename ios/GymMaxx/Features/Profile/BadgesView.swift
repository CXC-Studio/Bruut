import SwiftUI

/// All badges, lifts then steps, one board per family with its earned count,
/// the medals in a grid. Opens from the Badges row on Profile and the
/// Awards row on Steps. Every state is from this phone's data.
struct BadgesView: View {
    @State private var steps = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var inbox = BadgeInbox.shared
    @State private var open: BadgeInfo?
    @ScaledMetric(relativeTo: .footnote) private var cellWidth: CGFloat = 84

    var body: some View {
        let lifts = LiftBadge.all.map(\.info)
        let stepAwards = StepAwards.all(store: steps, history: history, remembered: inbox.remembered).map(\.info)
        let all = lifts + stepAwards
        let earned = all.filter { !$0.locked }.count
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: "\(earned) of \(all.count) earned", color: earned > 0 ? Sprint.done : Sprint.muted)
                    Text("All badges").tXL()
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                MetalKey()
                group("Lifting", lifts)
                group("Steps", stepAwards)
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("allBadgesView")
        .sheet(item: $open) { BadgeDetailSheet(info: $0) }
        .task(id: steps.loaded) {
            if steps.loaded { await history.load() }
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [BadgeInfo]) -> some View {
        Text(title).tM()
            .padding(.top, Space.g2)
            .accessibilityAddTraits(.isHeader)
        ForEach(BadgeSection.allCases, id: \.self) { section in
            let mine = items.filter { $0.section == section }
            if !mine.isEmpty { board(section, mine) }
        }
    }

    private func board(_ section: BadgeSection, _ items: [BadgeInfo]) -> some View {
        let earned = items.filter { !$0.locked }.count
        return VStack(spacing: 0) {
            BoardHeader {
                Text(section.title).boardTag()
                    .accessibilityAddTraits(.isHeader)
            } trailing: {
                Text("\(earned) of \(items.count)")
                    .boardTag(14)
                    .monospacedDigit()
                    .foregroundStyle(Sprint.muted)
                    .accessibilityLabel("\(earned) of \(items.count) earned")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: min(cellWidth, 160)), spacing: Space.g1, alignment: .top)],
                      alignment: .center, spacing: Space.g2) {
                ForEach(items) { b in
                    BadgeCell(info: b, identifier: "allBadge-\(b.id)") { open = $0 }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, Space.g3)
        }
        .boardCard()
        .accessibilityElement(children: .contain)
    }
}

/// The four metals in a line, with the one rule that keeps gold special.
private struct MetalKey: View {
    var body: some View {
        HStack(spacing: Space.g3) {
            ForEach(MedalMetal.allCases, id: \.self) { m in
                HStack(spacing: 5) {
                    Circle().fill(MedalPalette.swatch(m)).frame(width: 10, height: 10)
                    Text(m.name).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Each ladder climbs steel, bronze, silver, then gold at the top. Records are always gold.")
        .padding(.horizontal, Space.g1)
    }
}

// MARK: - The cell

/// One badge in a row or grid: the medal, its name on two lines (always
/// two, so every cell is the same height), and a status line: the date
/// earned, the percent so far, or "Not started". Tap for its sheet.
struct BadgeCell: View {
    let info: BadgeInfo
    var medal: CGFloat = 64
    /// The UI test id; Profile's and Steps' rows keep `badge-…` and `stepAward-…`.
    var identifier: String? = nil
    let open: (BadgeInfo) -> Void
    @ScaledMetric(relativeTo: .caption2) private var statusHeight: CGFloat = 14

    private var status: String {
        if !info.locked { return info.earnedShort ?? "Earned" }
        if info.progress > 0 { return "\(Int((info.progress * 100).rounded()))%" }
        return "Not started"
    }

    var body: some View {
        Button { open(info) } label: {
            VStack(spacing: Space.g2) {
                Medal(spec: info.spec, size: medal)
                Text(info.name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(info.locked ? Sprint.muted : Color.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
                Text(status)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(info.locked ? Sprint.faint : Sprint.muted)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(height: statusHeight)
            }
            .padding(.vertical, Space.g1)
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
