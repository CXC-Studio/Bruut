import SwiftUI

struct ProfileView: View {
    private struct Badge: Identifiable {
        let label: String
        let symbol: String
        let accent: Accent
        var id: String { label }
    }

    private struct LinkRow: Identifiable {
        let label: String
        let detail: String
        let symbol: String
        let accent: Accent
        var id: String { label }
    }

    private let badges: [Badge] = [
        .init(label: "30-Day Streak", symbol: "flame.fill", accent: .amber),
        .init(label: "Bench 245 PR", symbol: "trophy.fill", accent: .cyan),
        .init(label: "Protein Pro", symbol: "leaf.fill", accent: .mint),
        .init(label: "Sleep Master", symbol: "moon.stars.fill", accent: .violet),
    ]

    private let links: [LinkRow] = [
        .init(label: "Goals", detail: "Recomp · 175 lb · 12% BF", symbol: "target", accent: .cyan),
        .init(label: "Calendar", detail: "19 sessions · 4 PRs", symbol: "calendar", accent: .violet),
        .init(label: "Progress Photos", detail: "12 photos · last 14d", symbol: "camera.fill", accent: .amber),
        .init(label: "Community", detail: "GymMaxx Inner Circle", symbol: "person.3.fill", accent: .mint),
        .init(label: "Data Export", detail: "PDF · CSV · FHIR", symbol: "square.and.arrow.up", accent: .rose),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.stack) {
                    identity
                        .padding(.horizontal, Layout.gutter)

                    StreakSummary()
                        .padding(.horizontal, Layout.gutter)

                    SectionHeader(title: "Badges")
                        .padding(.horizontal, Layout.gutter)
                        .padding(.top, Layout.section - Layout.stack)
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(badges) { badge in
                                HStack(spacing: 10) {
                                    IconBadge(systemName: badge.symbol, tint: badge.accent.color, size: 34)
                                    Text(badge.label).font(.subheadline.weight(.medium))
                                }
                                .padding(.leading, 10)
                                .padding(.trailing, 16)
                                .padding(.vertical, 10)
                                .surface(radius: 22)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .contentMargins(.horizontal, Layout.gutter, for: .scrollContent)

                    VStack(spacing: 0) {
                        ForEach(Array(links.enumerated()), id: \.element.id) { index, link in
                            if index > 0 { Divider().overlay(.white.opacity(0.06)).padding(.leading, 62) }
                            HStack(spacing: 12) {
                                IconBadge(systemName: link.symbol, tint: link.accent.color, size: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(link.label).font(.body.weight(.semibold))
                                    Text(link.detail).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(14)
                        }
                    }
                    .surface(radius: Layout.tileRadius)
                    .padding(.horizontal, Layout.gutter)
                    .padding(.top, Layout.section - Layout.stack)
                }
                .padding(.bottom, 40)
            }
            .background { AmbientBackground(lead: .violet) }
            .navigationTitle("Profile")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") {}
                }
            }
        }
    }

    private var identity: some View {
        VStack(spacing: 20) {
            HStack(spacing: 16) {
                Text(Mock.initials)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 72, height: 72)
                    .background(
                        LinearGradient(colors: [Palette.cyan, Palette.violet], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: .rect(cornerRadius: 24, style: .continuous)
                    )
                    .shadow(color: Palette.violet.opacity(0.45), radius: 14, y: 6)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Skyler Maxwell").font(.title3.weight(.semibold))
                    Text("Recomp · Lean Bulk").font(.subheadline).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Chip(text: "Pro", tint: Palette.cyan)
                        Chip(text: "23d streak", tint: Palette.amber)
                    }
                    .padding(.top, 2)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 0) {
                stat("184.2", "lb", "Weight")
                Divider().frame(height: 34).overlay(.white.opacity(0.1))
                stat("142", nil, "Sessions")
                Divider().frame(height: 34).overlay(.white.opacity(0.1))
                stat("12", nil, "PRs this mo")
            }
        }
        .padding(20)
        .surface(tint: Palette.violet)
    }

    private func stat(_ value: String, _ unit: String?, _ label: String) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(.metric(22)).monospacedDigit()
                if let unit { Text(unit).font(.caption).foregroundStyle(.secondary) }
            }
            Text(label).eyebrowStyle()
        }
        .frame(maxWidth: .infinity)
    }
}

private struct StreakSummary: View {
    var body: some View {
        HStack(spacing: 10) {
            ForEach(Mock.streaks) { streak in
                VStack(spacing: 8) {
                    IconBadge(systemName: streak.symbol, tint: streak.accent.color, size: 38)
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text(streak.days, format: .number).font(.metric(22)).monospacedDigit()
                        Text("d").font(.caption).foregroundStyle(.secondary)
                    }
                    Text(streak.name).eyebrowStyle()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .surface(radius: Layout.tileRadius, tint: streak.accent.color)
            }
        }
    }
}

#Preview {
    ProfileView()
}
