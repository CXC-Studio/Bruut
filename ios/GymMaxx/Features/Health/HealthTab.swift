import SwiftUI

/// A read-only glance at the same stores used by the three existing detail pages.
/// Opening this tab never starts a connection or changes a goal.
struct HealthTab: View {
    @Binding var path: NavigationPath
    @State private var steps = StepsStore.shared
    @State private var water = WaterStore.shared
    @State private var bodyStore = BodyStore.shared
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BruutTabHeader(title: "Health", date: HomeDemo.now)
                if !ExternalAccess.adultConfirmed {
                    OptionalTrainingAccess()
                }
                row(.steps, id: "healthSteps", title: "Steps", icon: "figure.walk",
                    value: steps.hasTodayReading ? steps.count.formatted() : "No reading today",
                    sub: steps.goal.goal > 0 ? "Goal · \(steps.goal.goal.formatted())" : "Goal paused",
                    progress: steps.hasTodayReading && steps.goal.goal > 0
                        ? Double(steps.count) / Double(steps.goal.goal) : nil, ink: HomeOpen.steps)
                    .zoomSource(ZoomID.steps, in: zoom, cornerRadius: HomeOpen.cardRadius)
                row(.water, id: "healthWater", title: "Water", icon: "drop.fill",
                    value: water.format(water.todayMilliliters),
                    sub: water.hasGoal ? "Goal · \(water.goalText)" : "Goal off",
                    progress: water.hasGoal && water.goalMilliliters > 0
                        ? water.todayMilliliters / water.goalMilliliters : nil, ink: HomeOpen.water)
                    .zoomSource(ZoomID.water, in: zoom, cornerRadius: HomeOpen.cardRadius)
                let last = bodyStore.readings.last
                row(.body, id: "healthBody", title: "Body weight", icon: "scalemass",
                    value: last.map { BodyFormat.one(bodyStore.units.mass($0.value)) + " " + bodyStore.units.massSymbol }
                        ?? "No weigh-ins yet",
                    sub: last.map { "Last entry · " + HomeDate.line($0.date) } ?? "Weight and measurements",
                    progress: nil, ink: .white)
            }
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .statusFade()
        .bruutBackground(HomeOpen.page)
    }

    private func row(_ route: Route, id: String, title: String, icon: String, value: String,
                     sub: String, progress: Double?, ink: Color) -> some View {
        Button { path.append(route) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: icon).foregroundStyle(ink).accessibilityHidden(true)
                    HomeCapsLabel(text: title)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(HomeOpen.grey).accessibilityHidden(true)
                }
                Text(value)
                    .font(HomeType.wide(HomeType.size(22, type)))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                Text(sub).font(HomeType.font(15, .medium, type)).foregroundStyle(HomeOpen.grey)
                if let progress {
                    Capsule().fill(HomeOpen.track)
                        .overlay(alignment: .leading) {
                            GeometryReader { g in
                                Capsule().fill(ink).frame(width: g.size.width * CGFloat(min(1, max(0, progress))))
                            }
                        }
                        .frame(height: 8)
                        .accessibilityHidden(true)
                }
            }
            .padding(16)
            .homeOpenSurface()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pressFeel()
        .accessibilityIdentifier(id)
    }
}
