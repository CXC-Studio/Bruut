import SwiftUI

/// Full-screen workout logger. Every set arrives pre-filled with today's
/// target (the AI suggestion, falling back to last time), so the checkmark is
/// the only required tap. Ticking a set starts that exercise's rest timer,
/// moves the highlight to the next set and scrolls it into view.
struct WorkoutSessionView: View {
    @Binding var exercises: [Exercise]
    @Environment(\.dismiss) private var dismiss

    @State private var startedAt = Date()
    @State private var restEndsAt: Date?
    @State private var restTotal: TimeInterval = 90
    @State private var checkCount = 0

    private var setsDone: Int { exercises.map(\.completedSets).reduce(0, +) }
    private var setsTotal: Int { exercises.map(\.sets.count).reduce(0, +) }

    /// The first set not yet logged, as (exercise index, set index).
    private var next: (exercise: Int, set: Int)? {
        for (e, exercise) in exercises.enumerated() {
            if let s = exercise.sets.firstIndex(where: { !$0.done }) { return (e, s) }
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(exercises.indices, id: \.self) { e in
                            ExerciseLogCard(
                                exercise: $exercises[e],
                                exerciseIndex: e,
                                nextSetIndex: next?.exercise == e ? next?.set : nil,
                                onCheck: { s in check(exercise: e, set: s) }
                            )
                        }
                    }
                    .padding(.horizontal, Layout.gutter)
                    .padding(.top, 4)
                    .padding(.bottom, 40)
                }
                .onChange(of: checkCount) {
                    guard let target = next else { return }
                    withAnimation(Motion.smooth) {
                        proxy.scrollTo("\(target.exercise)-\(target.set)", anchor: .center)
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { topBand }
            .background(Palette.ink.ignoresSafeArea())
            .navigationTitle(Mock.workout.name)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Finish") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.mint)
                        .foregroundStyle(Palette.ink)
                }
            }
            .sensoryFeedback(.success, trigger: checkCount)
        }
    }

    // MARK: Top band

    private var topBand: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            VStack(spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    stat("Elapsed", clock(now.timeIntervalSince(startedAt)))
                    Spacer()
                    stat("Sets", "\(setsDone)/\(setsTotal)", alignment: .trailing)
                }
                if let restEndsAt, restEndsAt > now {
                    restBar(remaining: restEndsAt.timeIntervalSince(now))
                }
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.vertical, 10)
            .background(Palette.ink)
        }
    }

    private func stat(_ label: String, _ value: String, alignment: HorizontalAlignment = .leading) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label).eyebrowStyle()
            Text(value)
                .font(.system(size: 22, weight: .semibold, design: .monospaced))
        }
    }

    private func restBar(remaining: TimeInterval) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "timer")
                    .foregroundStyle(Palette.cyan)
                Text("Rest")
                    .font(.subheadline.weight(.semibold))
                Text(clock(remaining))
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                Spacer()
                Button("+15s") {
                    restEndsAt = restEndsAt?.addingTimeInterval(15)
                    restTotal += 15
                }
                Button("Skip") { restEndsAt = nil }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            ProgressView(value: max(0, min(1, 1 - remaining / restTotal)))
                .tint(Palette.cyan)
        }
        .padding(12)
        .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 16, style: .continuous))
    }

    // MARK: Actions

    private func check(exercise e: Int, set s: Int) {
        let wasDone = exercises[e].sets[s].done
        withAnimation(Motion.snappy) { exercises[e].sets[s].done.toggle() }
        guard !wasDone else { return }
        restTotal = restDuration(for: exercises[e])
        restEndsAt = Date().addingTimeInterval(restTotal)
        checkCount += 1
    }

    /// Heavier, low-rep work rests longer.
    private func restDuration(for exercise: Exercise) -> TimeInterval {
        (exercise.sets.first?.previousReps ?? 10) <= 8 ? 150 : 90
    }

    private func clock(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval.rounded(.up)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

// MARK: - Exercise

private struct ExerciseLogCard: View {
    @Binding var exercise: Exercise
    let exerciseIndex: Int
    let nextSetIndex: Int?
    let onCheck: (Int) -> Void

    @State private var showFinished = false

    private var isComplete: Bool { exercise.completedSets == exercise.sets.count }
    private var showRows: Bool { !isComplete || showFinished }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            if showRows {
                HStack(spacing: 10) {
                    Text("Set").frame(width: 28)
                    Text("Weight").frame(maxWidth: .infinity)
                    Color.clear.frame(width: 10, height: 1)
                    Text("Reps").frame(maxWidth: .infinity)
                    Color.clear.frame(width: 44, height: 1)
                }
                .eyebrowStyle()
                .padding(.horizontal, 8)

                ForEach(exercise.sets.indices, id: \.self) { i in
                    let entry = exercise.sets[i]
                    SessionSetRow(
                        number: i + 1,
                        entry: entry,
                        isNext: nextSetIndex == i,
                        isPR: entry.done && entry.weight > exercise.personalBest,
                        onCheck: { onCheck(i) }
                    )
                    .id("\(exerciseIndex)-\(i)")
                }

                Button {
                    withAnimation(Motion.snappy) { addSet() }
                } label: {
                    Label("Add Set", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                .tint(.gray)
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: .rect(cornerRadius: Layout.tileRadius, style: .continuous))
        .animation(Motion.smooth, value: isComplete)
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(exercise.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(isComplete ? summary : "\(exercise.target) · last \(exercise.lastWeight) lb")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
            if isComplete {
                Button {
                    withAnimation(Motion.smooth) { showFinished.toggle() }
                } label: {
                    Image(systemName: showFinished ? "chevron.up" : "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(showFinished ? Color.secondary : Palette.mint)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showFinished ? "Hide sets" : "Show sets")
            } else {
                Menu {
                    Button("Swap exercise", systemImage: "arrow.triangle.2.circlepath") {}
                    Button("Add note", systemImage: "note.text") {}
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("\(exercise.name) options")
            }
        }
    }

    private var summary: String {
        let top = exercise.sets.map(\.weight).max() ?? 0
        return "\(exercise.sets.count) sets · top \(top) lb"
    }

    private func addSet() {
        guard let last = exercise.sets.last else { return }
        exercise.sets.append(
            WorkoutSet(
                reps: last.reps,
                weight: last.weight,
                done: false,
                previousReps: last.previousReps,
                previousWeight: last.previousWeight
            )
        )
    }
}

// MARK: - Set row

private struct SessionSetRow: View {
    let number: Int
    let entry: WorkoutSet
    let isNext: Bool
    let isPR: Bool
    let onCheck: () -> Void

    private var rowFill: Color {
        if entry.done { return Palette.mint.opacity(0.12) }
        return isNext ? Color.white.opacity(0.07) : Color.white.opacity(0.03)
    }

    private var checkFill: Color {
        guard entry.done else { return Color.white.opacity(0.08) }
        return isPR ? Palette.amber : Palette.mint
    }

    var body: some View {
        HStack(spacing: 10) {
            Text("\(number)")
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 28)
            valueCell(entry.weight, unit: "lb", last: entry.previousWeight)
            Text("×")
                .foregroundStyle(.tertiary)
                .frame(width: 10)
            valueCell(entry.reps, unit: nil, last: entry.previousReps)
            Button(action: onCheck) {
                Image(systemName: isPR ? "trophy.fill" : "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(entry.done ? Palette.ink : Color.secondary)
                    .frame(width: 44, height: 44)
                    .background(checkFill, in: .rect(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.done ? "Undo set \(number)" : "Log set \(number)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(rowFill, in: .rect(cornerRadius: 14, style: .continuous))
        .overlay {
            if isNext {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Palette.cyan.opacity(0.6), lineWidth: 1)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: entry.done)
    }

    private func valueCell(_ value: Int, unit: String?, last: Int) -> some View {
        VStack(spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(value)")
                    .font(.system(size: 20, weight: .semibold, design: .monospaced))
                if let unit {
                    Text(unit)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text("last \(last)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }
}

#Preview {
    @Previewable @State var exercises = Mock.exercises
    WorkoutSessionView(exercises: $exercises)
}
