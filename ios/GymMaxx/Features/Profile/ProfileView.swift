import SwiftUI

/// You: streak, calendar, what you're working toward, badges, settings.
/// Opens from the avatar on every tab.
struct ProfileView: View {
    @State private var badge: Mock.Badge?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                HStack(spacing: Space.g4) {
                    Avatar(size: 64)
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Text("Skyler").tL()
                        Text("Recomp · lean bulk").tSub()
                    }
                }

                VStack(alignment: .leading, spacing: Space.g2) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                        Text("\(Mock.streak)").nXL().foregroundStyle(Sprint.coral)
                        Text("day streak").tTitle()
                    }
                    Label {
                        Text("Longest is 31. One rest-day shield left this week, so a missed day won't reset it.")
                    } icon: {
                        Image(systemName: "shield.fill").foregroundStyle(Sprint.coral)
                    }
                    .tSub()
                }

                calendar

                VStack(alignment: .leading, spacing: Space.g1) {
                    SectionHead(title: "Working toward")
                    goal("100 workouts", "86 of 100", 0.86, divider: true)
                    goal("1,000 lb total", "Squat, bench, deadlift: 965 lb", 0.965, divider: false)
                }

                VStack(alignment: .leading, spacing: Space.g3) {
                    SectionHead(title: "Earned")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.g3), count: 3), spacing: Space.g4) {
                        ForEach(Mock.badges) { b in
                            Button { badge = b } label: {
                                VStack(spacing: Space.g1) {
                                    Medal(badge: b, size: 64)
                                    Text(b.name).font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                                    Text(b.note).tCap().lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("badge-\(b.name)")
                        }
                    }
                }

                VStack(spacing: 0) {
                    setting("Units", "lb, oz")
                    setting("Apple Health", "Connected")
                    setting("Notifications", "Rest alarm, streak", divider: false)
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape") {}
            }
        }
        .sheet(item: $badge) { BadgeSheet(badge: $0) }
    }

    private var calendar: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack {
                Text("Last 5 weeks").tTitle()
                Spacer()
                Text("19 workouts · 4 records").tCap()
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(Array(Mock.calendar.enumerated()), id: \.offset) { _, c in
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill([Sprint.s1, Sprint.coral.opacity(0.45), Sprint.coral, Sprint.gold][c])
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Workout calendar, last 5 weeks: 19 workouts, 4 records")
            HStack(spacing: Space.g3) {
                legend(Sprint.coral, "Trained"); legend(Sprint.gold, "Record"); legend(Sprint.s1, "Rest")
            }
        }
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 9, height: 9); Text(t) }.tCap()
    }

    private func goal(_ t: String, _ s: String, _ p: Double, divider: Bool) -> some View {
        VStack(spacing: Space.g2) {
            HStack { TitleSub(title: t, sub: s); Spacer(); Text("\(Int((p * 100).rounded()))%").tCap() }
            Bar(value: p, height: 4)
        }
        .padding(.vertical, Space.g3)
        .overlay(alignment: .bottom) { if divider { Rectangle().fill(Sprint.line).frame(height: 1) } }
        .accessibilityElement(children: .combine)
    }

    private func setting(_ t: String, _ v: String, divider: Bool = true) -> some View {
        Button {} label: {
            Row(divider: divider) {
                Text(t).tTitle()
            } trailing: {
                HStack(spacing: Space.g2) {
                    Text(v).tSub()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Hexagon badge. Gold only for records.
struct Medal: View {
    let badge: Mock.Badge
    var size: CGFloat = 64
    private var tone: Color { badge.locked ? Sprint.faint : badge.gold ? Sprint.gold : Sprint.coral }

    var body: some View {
        ZStack {
            Hexagon().fill(badge.locked ? Color.clear : tone.opacity(0.18))
            Hexagon().stroke(tone, style: StrokeStyle(lineWidth: 2.5, dash: badge.locked ? [4, 4] : []))
            Text(badge.mark).font(.display(size * 0.32, .black)).foregroundStyle(tone)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct Hexagon: Shape {
    nonisolated func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        return Path { p in
            p.move(to: CGPoint(x: w * 0.5, y: h * 0.05))
            p.addLine(to: CGPoint(x: w * 0.89, y: h * 0.27))
            p.addLine(to: CGPoint(x: w * 0.89, y: h * 0.73))
            p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.95))
            p.addLine(to: CGPoint(x: w * 0.11, y: h * 0.73))
            p.addLine(to: CGPoint(x: w * 0.11, y: h * 0.27))
            p.closeSubpath()
        }
    }
}

struct BadgeSheet: View {
    let badge: Mock.Badge
    @Environment(\.dismiss) private var dismiss
    @State private var appeared = Motion.uiTesting

    var body: some View {
        VStack(spacing: Space.g3) {
            Medal(badge: badge, size: 96)
                .scaleEffect(appeared ? 1 : 0.6)
                .opacity(appeared ? 1 : 0)
                .padding(.vertical, Space.g4)
            Text(badge.name).tL()
            Text(badge.note).tSub()
            Text(badge.detail).font(.subheadline).multilineTextAlignment(.center).frame(maxWidth: 280)
            Spacer(minLength: 0)
            HStack(spacing: Space.g3) {
                Button("Close") { dismiss() }.buttonStyle(.sprint(.secondary, .medium)).frame(maxWidth: .infinity)
                ShareLink(item: "\(badge.name) on Bruut") {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.sprint(.primary, .medium))
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g6)
        .padding(.bottom, Space.g2)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear { withAnimation(Motion.celebrate) { appeared = true } }
    }
}
