import SwiftUI

struct TrainView: View {
    @State private var exercises = Mock.exercises
    @State private var expanded: Exercise.ID?
    @State private var showSession = false

    private var setsDone: Int { exercises.map(\.completedSets).reduce(0, +) }
    private var setsTotal: Int { exercises.map(\.sets.count).reduce(0, +) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.stack) {
                    SessionHero(done: setsDone, total: setsTotal) { showSession = true }
                        .padding(.horizontal, Layout.gutter)

                    SectionHeader(title: "Lifts")
                        .padding(.horizontal, Layout.gutter)
                        .padding(.top, Layout.section - Layout.stack)

                    VStack(spacing: 10) {
                        ForEach($exercises) { $exercise in
                            ExerciseCard(
                                exercise: $exercise,
                                isExpanded: expanded == exercise.id
                            ) {
                                withAnimation(Motion.smooth) {
                                    expanded = expanded == exercise.id ? nil : exercise.id
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Layout.gutter)

                    SectionHeader(title: "Personal Records", action: "All")
                        .padding(.horizontal, Layout.gutter)
                        .padding(.top, Layout.section - Layout.stack)
                    RecordCarousel()

                    SectionHeader(title: "Routines", action: "All")
                        .padding(.horizontal, Layout.gutter)
                        .padding(.top, Layout.section - Layout.stack)
                    VStack(spacing: 0) {
                        ForEach(Array(Mock.routines.enumerated()), id: \.element.id) { index, routine in
                            if index > 0 { Divider().overlay(.white.opacity(0.06)).padding(.leading, 64) }
                            RoutineRow(routine: routine)
                        }
                    }
                    .surface(radius: Layout.tileRadius)
                    .padding(.horizontal, Layout.gutter)

                    SectionHeader(title: "Recent Sessions")
                        .padding(.horizontal, Layout.gutter)
                        .padding(.top, Layout.section - Layout.stack)
                    VStack(spacing: 0) {
                        ForEach(Array(Mock.sessions.enumerated()), id: \.element.id) { index, session in
                            if index > 0 { Divider().overlay(.white.opacity(0.06)).padding(.leading, 16) }
                            SessionRow(session: session)
                        }
                    }
                    .surface(radius: Layout.tileRadius)
                    .padding(.horizontal, Layout.gutter)
                }
                .padding(.bottom, 40)
            }
            .background { AmbientBackground(lead: .cyan) }
            .navigationTitle("Train")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New workout", systemImage: "plus") {}
                }
            }
            .sensoryFeedback(.success, trigger: setsDone)
            .fullScreenCover(isPresented: $showSession) {
                WorkoutSessionView(exercises: $exercises)
            }
        }
    }
}

// MARK: - Hero

private struct SessionHero: View {
    let done: Int
    let total: Int
    let start: () -> Void
    private let workout = Mock.workout

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    Circle().stroke(Palette.cyan.opacity(0.15), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: total == 0 ? 0 : CGFloat(done) / CGFloat(total))
                        .stroke(Palette.cyan, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(done)")
                            .font(.metric(24))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(done)))
                        Text("of \(total)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 84, height: 84)
                .animation(Motion.snappy, value: done)

                VStack(alignment: .leading, spacing: 6) {
                    Text(workout.block).eyebrowStyle()
                    Text(workout.name).font(.title.weight(.bold))
                    HStack(spacing: 6) {
                        ForEach(workout.muscles, id: \.self) { Chip(text: $0, tint: Palette.cyan) }
                    }
                }
            }

            HStack(spacing: 18) {
                Label("\(workout.minutes) min", systemImage: "clock")
                Label("≈\(workout.calories) cal", systemImage: "flame")
                Label("\(workout.lifts) lifts", systemImage: "list.bullet")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)

            Button(action: start) {
                Label(done > 0 ? "Resume Workout" : "Start Workout", systemImage: "play.fill")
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
        .surface(tint: Palette.cyan)
    }
}

// MARK: - Exercise logging

private struct ExerciseCard: View {
    @Binding var exercise: Exercise
    let isExpanded: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 12) {
                    CompletionDots(done: exercise.completedSets, total: exercise.sets.count)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(exercise.name)
                                .font(.body.weight(.semibold))
                                .lineLimit(1)
                            if exercise.isPRAttempt {
                                Chip(text: "PR", tint: Palette.amber)
                            }
                        }
                        HStack(spacing: 6) {
                            Text(exercise.target)
                            Text("·").foregroundStyle(.tertiary)
                            Text("Last \(exercise.lastWeight) lb")
                            Text("·").foregroundStyle(.tertiary)
                            Label("\(exercise.suggestion) lb", systemImage: "sparkles")
                                .foregroundStyle(Palette.cyan)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .padding(16)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(spacing: 8) {
                    HStack {
                        Text("Set").frame(width: 28, alignment: .leading)
                        Text("Reps").frame(maxWidth: .infinity)
                        Text("Weight").frame(maxWidth: .infinity)
                        Color.clear.frame(width: 40, height: 1)
                    }
                    .eyebrowStyle()

                    ForEach(exercise.sets.indices, id: \.self) { index in
                        SetRow(number: index + 1, entry: $exercise.sets[index], personalBest: exercise.personalBest)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .surface(radius: Layout.tileRadius, tint: isExpanded ? Palette.cyan : nil)
    }
}

private struct CompletionDots: View {
    let done: Int
    let total: Int

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.1), lineWidth: 3)
            Circle()
                .trim(from: 0, to: total == 0 ? 0 : CGFloat(done) / CGFloat(total))
                .stroke(done == total ? Palette.mint : Palette.cyan, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if done == total {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.mint)
            } else {
                Text("\(done)/\(total)")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 34, height: 34)
        .animation(Motion.snappy, value: done)
    }
}

private struct SetRow: View {
    let number: Int
    @Binding var entry: WorkoutSet
    let personalBest: Int

    private var isPR: Bool { entry.done && entry.weight > personalBest }

    var body: some View {
        HStack(spacing: 8) {
            Text("\(number)")
                .font(.metric(14))
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
            ValueStepper(value: $entry.reps, step: 1, unit: nil, hint: "prev \(entry.previousReps)")
            ValueStepper(value: $entry.weight, step: 5, unit: "lb", hint: "prev \(entry.previousWeight)")
            Button {
                withAnimation(Motion.snappy) { entry.done.toggle() }
            } label: {
                Image(systemName: isPR ? "trophy.fill" : "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 40, height: 40)
                    .foregroundStyle(entry.done ? Palette.ink : .secondary)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(entry.done ? AnyShapeStyle((isPR ? Palette.amber : Palette.cyan).gradient) : AnyShapeStyle(.white.opacity(0.06)))
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.done ? "Mark set \(number) not done" : "Mark set \(number) done")
        }
        .padding(6)
        .background(
            (entry.done ? Palette.cyan.opacity(0.10) : .white.opacity(0.03)),
            in: .rect(cornerRadius: 16, style: .continuous)
        )
    }
}

private struct ValueStepper: View {
    @Binding var value: Int
    let step: Int
    let unit: String?
    let hint: String

    var body: some View {
        HStack(spacing: 0) {
            stepButton("minus") { value = max(0, value - step) }
            VStack(spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(value)")
                        .font(.metric(15))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(value)))
                    if let unit {
                        Text(unit).font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                }
                Text(hint)
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity)
            stepButton("plus") { value += step }
        }
        .frame(maxWidth: .infinity)
        .animation(Motion.snappy, value: value)
        .sensoryFeedback(.increase, trigger: value)
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 28, height: 36)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }
}

// MARK: - Records, routines, sessions

private struct RecordCarousel: View {
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(Mock.personalRecords) { record in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(record.lift).eyebrowStyle()
                            Spacer()
                            Image(systemName: "trophy.fill")
                                .font(.caption)
                                .foregroundStyle(Palette.amber)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(record.weight, format: .number)
                                .font(.metric(28))
                                .monospacedDigit()
                            Text("lb").font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.top, 2)
                        Text(record.when).font(.caption).foregroundStyle(.secondary)
                        Sparkline(points: record.progress, color: Palette.amber)
                            .frame(height: 44)
                            .padding(.top, 8)
                    }
                    .padding(16)
                    .frame(width: 168, alignment: .leading)
                    .surface(radius: Layout.tileRadius)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .contentMargins(.horizontal, Layout.gutter, for: .scrollContent)
    }
}

private struct RoutineRow: View {
    let routine: Routine

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(systemName: "calendar", tint: routine.accent.color, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(routine.name).font(.body.weight(.semibold))
                Text("\(routine.daysPerWeek) days/wk · \(routine.lastDone)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
    }
}

private struct SessionRow: View {
    let session: Session

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(session.name).font(.body.weight(.semibold))
                    if session.prs > 0 {
                        Label("\(session.prs) PR", systemImage: "trophy.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Palette.amber)
                    }
                }
                Text(session.when).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(session.volume)
                .font(.metric(14, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(14)
    }
}

#Preview {
    TrainView()
}
