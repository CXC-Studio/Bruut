import SwiftUI

@main
struct GymMaxxApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
    }
}

enum AppTab: Hashable {
    case home, train, eat, health, profile
}

struct RootView: View {
    @State private var tab: AppTab = .home

    var body: some View {
        TabView(selection: $tab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                HomeView()
            }
            Tab("Train", systemImage: "dumbbell.fill", value: AppTab.train) {
                PlaceholderView(title: "Train", symbol: "dumbbell.fill", accent: .cyan)
            }
            Tab("Eat", systemImage: "fork.knife", value: AppTab.eat) {
                PlaceholderView(title: "Eat", symbol: "fork.knife", accent: .amber)
            }
            Tab("Health", systemImage: "heart.text.square.fill", value: AppTab.health) {
                PlaceholderView(title: "Health", symbol: "heart.text.square.fill", accent: .mint)
            }
            Tab("Profile", systemImage: "person.crop.circle.fill", value: AppTab.profile) {
                PlaceholderView(title: "Profile", symbol: "person.crop.circle.fill", accent: .violet)
            }
        }
        .tint(Palette.cyan)
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            WorkoutAccessory()
        }
        .sensoryFeedback(.selection, trigger: tab)
    }
}

/// Docked above the tab bar; folds inline with it when the bar minimises.
private struct WorkoutAccessory: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "dumbbell.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.cyan)
            VStack(alignment: .leading, spacing: 0) {
                Text(Mock.workout.name)
                    .font(.subheadline.weight(.semibold))
                Text("\(Mock.workout.lifts) lifts · \(Mock.workout.minutes) min")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Start", systemImage: "play.fill") {}
                .labelStyle(.iconOnly)
                .font(.system(size: 15, weight: .semibold))
        }
        .padding(.horizontal, 16)
    }
}
