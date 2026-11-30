import SwiftUI

struct HomeView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.stack) {
                    header
                        .padding(.horizontal, Layout.gutter)

                    ScoreHero()
                        .padding(.horizontal, Layout.gutter)

                    StreakStrip()
                        .padding(.horizontal, Layout.gutter)
                        .scrollDepth()

                    CaloriesCard()
                        .padding(.horizontal, Layout.gutter)
                        .scrollDepth()

                    SectionHeader(title: "Today's Workout", action: "All")
                        .padding(.horizontal, Layout.gutter)
                        .padding(.top, Layout.section - Layout.stack)
                    WorkoutCard()
                        .padding(.horizontal, Layout.gutter)
                        .scrollDepth()

                    SectionHeader(title: "Today")
                        .padding(.horizontal, Layout.gutter)
                        .padding(.top, Layout.section - Layout.stack)
                    MetricGrid()
                        .padding(.horizontal, Layout.gutter)
                        .scrollDepth()

                    SectionHeader(title: "Trends")
                        .padding(.horizontal, Layout.gutter)
                        .padding(.top, Layout.section - Layout.stack)
                    TrendCarousel()
                }
                .padding(.bottom, 40)
            }
            .background { AmbientBackground(lead: .cyan) }
            .navigationTitle("Today")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Notifications", systemImage: "bell") {}
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                    } label: {
                        Text(Mock.initials)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 32, height: 32)
                            .background(
                                LinearGradient(colors: [Palette.cyan, Palette.violet], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: .circle
                            )
                    }
                    .accessibilityLabel("Profile")
                }
            }
        }
    }

    /// One line under the title bar, so the score card starts near the top.
    private var header: some View {
        Text("\(Mock.dateLine) · \(Mock.greeting), \(Mock.firstName)")
            .eyebrowStyle()
    }
}

// MARK: - Score hero

private struct ScoreHero: View {
    var body: some View {
        VStack(spacing: 22) {
            ZStack(alignment: .topTrailing) {
                ScoreRing(components: Mock.scoreBreakdown, score: Mock.score)
                    .frame(width: 236, height: 236)
                    .frame(maxWidth: .infinity)
                Chip(text: "+\(Mock.scoreDelta) vs avg", tint: Palette.mint)
            }

            HStack(spacing: 0) {
                ForEach(Mock.scoreBreakdown) { component in
                    VStack(spacing: 6) {
                        Text(component.value, format: .number)
                            .font(.metric(17))
                            .monospacedDigit()
                        Capsule()
                            .fill(component.accent.color.gradient)
                            .frame(width: 18, height: 3)
                        Text(component.name)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.cyan)
                Text(Mock.insight)
                    .font(.subheadline)
                    .foregroundStyle(.primary.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(.white.opacity(0.06), in: .rect(cornerRadius: 18, style: .continuous))
        }
        .padding(20)
        .surface(tint: Palette.cyan)
    }
}

// MARK: - Streaks

private struct StreakStrip: View {
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(Mock.streaks.enumerated()), id: \.element.id) { index, streak in
                if index > 0 {
                    Rectangle().fill(.white.opacity(0.08)).frame(width: 0.75, height: 32)
                }
                HStack(spacing: 10) {
                    IconBadge(systemName: streak.symbol, tint: streak.accent.color, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(streak.days, format: .number)
                                .font(.metric(19))
                                .monospacedDigit()
                            Text("d").font(.footnote).foregroundStyle(.secondary)
                        }
                        Text(streak.name).eyebrowStyle()
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 8)
        .surface(radius: Layout.tileRadius)
    }
}

// MARK: - Calories

private struct CaloriesCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Calories left").eyebrowStyle()
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(Mock.caloriesLeft, format: .number)
                            .font(.metric(40))
                            .monospacedDigit()
                        Text("kcal").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Chip(text: "On track", tint: Palette.cyan)
            }

            CalorieBudgetBar(
                goal: Mock.calorieGoal,
                eaten: Mock.caloriesEaten,
                burned: Mock.caloriesBurned
            )

            HStack(spacing: 16) {
                ForEach(Mock.macros) { macro in
                    MacroColumn(macro: macro)
                }
            }
        }
        .padding(20)
        .surface()
    }
}

/// Eaten vs. budget (goal + burned) in one capsule.
private struct CalorieBudgetBar: View {
    let goal: Int
    let eaten: Int
    let burned: Int

    var body: some View {
        let budget = Double(goal + burned)
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.08))
                    Capsule()
                        .fill(Palette.amber)
                        .frame(width: proxy.size.width * min(Double(eaten) / budget, 1))
                }
            }
            .frame(height: 8)
            HStack {
                Label("\(eaten.formatted()) eaten", systemImage: "fork.knife")
                Spacer()
                Label("\(burned.formatted()) burned", systemImage: "flame")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
        }
    }
}

private struct MacroColumn: View {
    let macro: Macro

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(macro.value, format: .number)
                    .font(.metric(17))
                    .monospacedDigit()
                Text("/\(macro.goal)g")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(macro.accent.color.opacity(0.16))
                    Capsule()
                        .fill(macro.accent.color.gradient)
                        .frame(width: proxy.size.width * macro.progress)
                }
            }
            .frame(height: 5)
            Text(macro.name).eyebrowStyle()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Workout

private struct WorkoutCard: View {
    private let workout = Mock.workout
    @State private var exercises = Mock.exercises
    @State private var showSession = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(workout.block).eyebrowStyle()
                    Text(workout.name)
                        .font(.title2.weight(.semibold))
                }
                Spacer()
                IconBadge(systemName: "dumbbell.fill", tint: Palette.cyan, size: 44)
            }

            HStack(spacing: 6) {
                ForEach(workout.muscles, id: \.self) { Chip(text: $0) }
            }

            HStack(spacing: 18) {
                stat("\(workout.minutes)", "min", "clock")
                stat("≈\(workout.calories)", "cal", "flame")
                stat("\(workout.lifts)", "lifts", "list.bullet")
            }

            Button {
                showSession = true
            } label: {
                Label("Start Workout", systemImage: "play.fill")
                    .font(.headline)
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(Palette.cyan)
            .controlSize(.large)
        }
        .padding(20)
        .surface()
        .fullScreenCover(isPresented: $showSession) {
            WorkoutSessionView(exercises: $exercises)
        }
    }

    private func stat(_ value: String, _ unit: String, _ symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.caption).foregroundStyle(.tertiary)
            Text(value).font(.metric(15)).monospacedDigit()
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Metrics

private struct MetricGrid: View {
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Mock.metrics) { MetricTile(metric: $0) }
        }
    }
}

private struct MetricTile: View {
    let metric: Metric

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                IconBadge(systemName: metric.symbol, tint: metric.accent.color, size: 32)
                Spacer()
                Text(metric.name).eyebrowStyle()
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(metric.value)
                    .font(.metric(26))
                    .monospacedDigit()
                if let unit = metric.unit {
                    Text(unit).font(.footnote).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 7) {
                if let progress = metric.progress {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(metric.accent.color.opacity(0.16))
                            Capsule()
                                .fill(metric.accent.color.gradient)
                                .frame(width: proxy.size.width * progress)
                        }
                    }
                    .frame(height: 4)
                }
                Text(metric.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(radius: Layout.tileRadius)
    }
}

// MARK: - Trends

private struct TrendCarousel: View {
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(Mock.trends) { TrendCard(trend: $0) }
                CoachCard()
            }
            .fixedSize(horizontal: false, vertical: true)
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .contentMargins(.horizontal, Layout.gutter, for: .scrollContent)
    }
}

private struct TrendCard: View {
    let trend: Trend

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(trend.name).eyebrowStyle()
            Text(trend.value)
                .font(.metric(20))
                .monospacedDigit()
                .padding(.top, 4)
            Text(trend.detail)
                .font(.caption)
                .foregroundStyle(trend.accent.color)
            Sparkline(points: trend.points, color: trend.accent.color)
                .frame(height: 52)
                .padding(.top, 10)
        }
        .padding(16)
        .frame(width: 176, alignment: .leading)
        .surface(radius: Layout.tileRadius)
    }
}

private struct CoachCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 28, height: 28)
                    .background(
                        LinearGradient(colors: [Palette.cyan, Palette.violet], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: .circle
                    )
                Text("AI Coach").font(.subheadline.weight(.semibold))
            }
            Text("Add 30 g protein after your push session and you'll hit target.")
                .font(.footnote)
                .foregroundStyle(.primary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Open chat", systemImage: "chevron.right") {}
                .font(.footnote.weight(.medium))
                .buttonStyle(.glass)
        }
        .padding(16)
        .frame(width: 210, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .surface(radius: Layout.tileRadius, tint: Palette.violet)
    }
}

#Preview {
    HomeView()
}
