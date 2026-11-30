import SwiftUI

struct HealthView: View {
    enum Section: String, CaseIterable, Identifiable {
        case today = "Today", body = "Body", supps = "Supps", labs = "Labs"
        var id: String { rawValue }
    }

    @State private var section: Section = .today
    @State private var slots = Mock.supplementSlots
    @State private var water = Mock.waterOz

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.stack) {
                    Picker("Section", selection: $section.animation(Motion.smooth)) {
                        ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.large)
                    .padding(.bottom, 4)

                    Group {
                        switch section {
                        case .today: todayContent
                        case .body: bodyContent
                        case .supps: suppsContent
                        case .labs: labsContent
                        }
                    }
                    .transition(.opacity.combined(with: .offset(y: 8)))
                }
                .padding(.horizontal, Layout.gutter)
                .padding(.bottom, 40)
            }
            .background { AmbientBackground(lead: .mint) }
            .navigationTitle("Health")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add entry", systemImage: "plus") {}
                }
            }
        }
    }

    // MARK: Today

    @ViewBuilder private var todayContent: some View {
        ActivityCard()
        HydrationCard(water: $water)
        ConsistencyCard()
        HStack(spacing: 12) {
            IconBadge(systemName: "heart.fill", tint: Palette.rose, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Apple Health").font(.body.weight(.semibold))
                Text("Synced 2 min ago").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Chip(text: "Connected", tint: Palette.mint)
        }
        .padding(16)
        .surface(radius: Layout.tileRadius)
    }

    // MARK: Body

    @ViewBuilder private var bodyContent: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(Mock.measurements) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.name).eyebrowStyle()
                    Text(item.value).font(.metric(22)).monospacedDigit()
                    Text("\(item.delta) this week")
                        .font(.caption)
                        .foregroundStyle(item.isGood ? Palette.mint : Palette.rose)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surface(radius: Layout.tileRadius)
            }
        }

        SectionHeader(title: "Active Protocols").padding(.top, Layout.section - Layout.stack)
        VStack(spacing: 10) {
            ForEach(Mock.protocols) { item in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.body.weight(.semibold))
                            Text("\(item.dose) · \(item.schedule)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("Wk \(item.week)/\(item.totalWeeks)")
                            .font(.metric(14))
                            .monospacedDigit()
                            .foregroundStyle(item.accent.color)
                    }
                    ProgressView(value: Double(item.week), total: Double(item.totalWeeks))
                        .tint(item.accent.color)
                }
                .padding(16)
                .surface(radius: Layout.tileRadius)
            }
        }
    }

    // MARK: Supplements

    @ViewBuilder private var suppsContent: some View {
        let all = slots.flatMap(\.items)
        let taken = all.filter(\.taken).count
        HStack(spacing: 18) {
            ZStack {
                Circle().stroke(Palette.violet.opacity(0.15), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: CGFloat(taken) / CGFloat(max(all.count, 1)))
                    .stroke(Palette.violet.gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: Palette.violet.opacity(0.5), radius: 6)
                Text("\(taken)/\(all.count)")
                    .font(.metric(20))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(taken)))
            }
            .frame(width: 88, height: 88)
            VStack(alignment: .leading, spacing: 4) {
                Text("Today's stack").eyebrowStyle()
                Text(taken == all.count ? "All taken" : "\(all.count - taken) left tonight")
                    .font(.title3.weight(.semibold))
                Chip(text: "18-day streak", tint: Palette.violet)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .surface(tint: Palette.violet)
        .animation(Motion.snappy, value: taken)
        .sensoryFeedback(.success, trigger: taken)

        ForEach($slots) { $slot in
            VStack(alignment: .leading, spacing: 4) {
                Label(slot.time, systemImage: slot.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)
                ForEach($slot.items) { $item in
                    Button {
                        withAnimation(Motion.snappy) { item.taken.toggle() }
                    } label: {
                        HStack {
                            Image(systemName: item.taken ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(item.taken ? Palette.violet : .secondary)
                                .contentTransition(.symbolEffect(.replace))
                            Text(item.name)
                                .foregroundStyle(item.taken ? .secondary : .primary)
                            Spacer()
                            Text(item.dose).font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .surface(radius: Layout.tileRadius)
        }
    }

    // MARK: Labs

    @ViewBuilder private var labsContent: some View {
        let optimal = Mock.biomarkers.filter { $0.status == .optimal }.count
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Latest panel · Mar 18").eyebrowStyle()
                Text("\(optimal) of \(Mock.biomarkers.count) optimal")
                    .font(.title3.weight(.semibold))
            }
            Spacer()
            Button("Upload", systemImage: "arrow.up.doc") {}
                .buttonStyle(.glass)
        }
        .padding(20)
        .surface(tint: Palette.mint)

        VStack(spacing: 0) {
            ForEach(Array(Mock.biomarkers.enumerated()), id: \.element.id) { index, marker in
                if index > 0 { Divider().overlay(.white.opacity(0.06)) }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(marker.name).font(.body.weight(.medium))
                        Text("Range \(marker.range)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(marker.value).font(.metric(17)).monospacedDigit()
                        Text(marker.unit).font(.caption2).foregroundStyle(.secondary)
                    }
                    Circle()
                        .fill(color(for: marker.status))
                        .frame(width: 8, height: 8)
                        .padding(.leading, 6)
                }
                .padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 16)
        .surface(radius: Layout.tileRadius)
    }

    private func color(for status: Biomarker.Status) -> Color {
        switch status {
        case .optimal: Palette.mint
        case .high: Palette.rose
        case .low: Palette.amber
        }
    }
}

// MARK: - Cards

private struct ActivityCard: View {
    var body: some View {
        HStack(spacing: 20) {
            ZStack {
                ring(progress: Double(Mock.steps) / Double(Mock.stepGoal), color: Palette.mint, size: 132)
                ring(progress: Double(Mock.activeCalories) / 650, color: Palette.amber, size: 100)
                ring(progress: Mock.sleepHours / 8, color: Palette.violet, size: 68)
            }
            .frame(width: 132, height: 132)

            VStack(alignment: .leading, spacing: 10) {
                stat("figure.walk", Palette.mint, "\(Mock.steps.formatted())", "steps")
                stat("flame.fill", Palette.amber, "\(Mock.activeCalories)", "active cal")
                stat("moon.fill", Palette.violet, String(format: "%.1f", Mock.sleepHours), "h sleep")
                stat("heart.fill", Palette.rose, "\(Mock.restingHeartRate)", "bpm resting")
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .surface(tint: Palette.mint)
    }

    private func ring(progress: Double, color: Color, size: CGFloat) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: 11)
            Circle()
                .trim(from: 0, to: min(progress, 1))
                .stroke(color.gradient, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.5), radius: 5)
        }
        .frame(width: size - 11, height: size - 11)
    }

    private func stat(_ symbol: String, _ color: Color, _ value: String, _ unit: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 16)
            Text(value).font(.metric(16)).monospacedDigit()
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct HydrationCard: View {
    @Binding var water: Int
    private let goal = Mock.waterGoalOz

    var body: some View {
        HStack(spacing: 16) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Palette.cyan.opacity(0.10))
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.cyan, Palette.cyan.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                    .frame(height: 96 * min(Double(water) / Double(goal), 1))
                    .shadow(color: Palette.cyan.opacity(0.5), radius: 8)
            }
            .frame(width: 54, height: 96)
            .clipShape(.rect(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text("Hydration").eyebrowStyle()
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(water, format: .number)
                        .font(.metric(30))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(water)))
                    Text("/ \(goal) oz").font(.subheadline).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    ForEach([8, 16], id: \.self) { amount in
                        Button("+\(amount) oz") {
                            withAnimation(Motion.smooth) { water = min(water + amount, 160) }
                        }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.glass)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .surface(tint: Palette.cyan)
        .sensoryFeedback(.increase, trigger: water)
    }
}

private struct ConsistencyCard: View {
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Last 5 weeks").eyebrowStyle()
                    Text("19 sessions · 4 PRs").font(.headline)
                }
                Spacer()
                Chip(text: "88% adherence", tint: Palette.cyan)
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(Mock.calendarDays.enumerated()), id: \.offset) { item in
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(fill(for: item.element))
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            if item.element == 3 {
                                Image(systemName: "trophy.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Palette.ink)
                            }
                        }
                }
            }
        }
        .padding(20)
        .surface()
    }

    private func fill(for value: Int) -> AnyShapeStyle {
        switch value {
        case 3: AnyShapeStyle(Palette.amber.gradient)
        case 2: AnyShapeStyle(Palette.cyan.opacity(0.75))
        case 1: AnyShapeStyle(Palette.cyan.opacity(0.3))
        default: AnyShapeStyle(.white.opacity(0.06))
        }
    }
}

#Preview {
    HealthView()
}
