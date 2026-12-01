import SwiftUI

struct HomeView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var shown = Motion.uiTesting
    @State private var loading = !Motion.uiTesting
    @Binding var path: NavigationPath

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                ScreenHeader(small: "Mon, Nov 30", title: "Today").rise(0, $shown)

                VStack(alignment: .leading, spacing: Space.g3) {
                    WeekStrip()
                    Text("\(Text("\(Mock.streak)-day streak.").foregroundStyle(.white).fontWeight(.semibold)) Train today to make it \(Mock.streak + 1). Planned rest days never break it.")
                        .tSub()
                }
                .rise(1, $shown)

                workoutPanel.rise(2, $shown)

                HStack(spacing: Space.g4) {
                    Text("84").nXL().contentTransition(.numericText())
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Text("Ready to train").tTitle()
                        Text("Sleep and HRV are above your normal. Water is lowest.").tSub()
                    }
                }
                .accessibilityElement(children: .combine)
                .rise(3, $shown)

                VStack(alignment: .trailing, spacing: Space.g1) {
                    InsightCard()
                    NavigationLink("All insights") { InsightsListView() }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.coral)
                        .accessibilityIdentifier("allInsights")
                }
                .rise(3, $shown)

                VStack(spacing: 0) {
                    StatRow(title: "Calories", sub: "\(Mock.eaten.grouped) eaten of \(Mock.calorieGoal.grouped)", value: (Mock.calorieGoal - Mock.eaten).grouped, unit: "left")
                    StatRow(title: "Protein", sub: "148 of 200 g", value: "52", unit: "g to go")
                    WaterRow()
                    StatRow(title: "Steps", sub: "Goal 10,000", value: "8,421", divider: false)
                }
                .rise(4, $shown)
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
            .redacted(reason: loading ? .placeholder : [])
        }
        .scrollIndicators(.hidden)
        .refreshable { try? await Task.sleep(for: .seconds(0.6)) }
        .background(Sprint.bg)
        .task {
            guard loading else { return }
            try? await Task.sleep(for: .seconds(0.35))
            loading = false
            shown = true
        }
    }

    private var workoutPanel: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            VStack(alignment: .leading, spacing: Space.g1) {
                Text("Push · Week 4").tCap()
                Text(Mock.workoutName).tL()
                Text("6 lifts · about 58 min · bench 4 × 6 at 230").tSub()
            }
            Button(session.isActive ? "Back to workout" : "Start push day") {
                session.start()
            }
            .buttonStyle(.sprint())
            .sensoryFeedback(.start, trigger: session.isActive)
            .accessibilityIdentifier("startWorkout")

            Button("See the lifts") { path.append(Route.workout) }
                .buttonStyle(.sprint(.secondary, .small))
                .accessibilityIdentifier("seeLifts")
        }
        .panel()
    }
}
