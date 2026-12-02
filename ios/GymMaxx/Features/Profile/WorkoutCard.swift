import SwiftUI

// A finished workout in the calendar: the card under the month grid (name,
// time, each lift with its sets written compactly, totals) and the full
// detail it opens (every set of every lift). Both read the workout log and
// the saved sets only.

// MARK: - Lift lookups

extension SetStyle {
    /// How a lift's weight reads, from the exercise library. Lifts it
    /// doesn't know read as plain weight.
    static func of(_ lift: String) -> SetStyle {
        guard let e = ExerciseLibrary.named(lift) else { return .load }
        switch e.equipment {
        case .bodyweight: return .bodyweight
        case .weighted: return .weighted
        case .assisted: return .assisted
        case .dumbbell, .kettlebell: return e.hands == 2 && !e.unilateral ? .pair : .load
        case .barbell, .cable, .machine: return .load
        }
    }
}

extension CalendarWorkout {
    /// Each lift summed up, in workout order, with its record from the log.
    var summaries: [LiftSummary] {
        liftSets.map { LiftSummary($0, style: SetStyle.of($0.name), record: isRecord($0.name)) }
    }

    /// "6:30 PM – 7:12 PM", "11:59 PM" for a session under a minute, or
    /// "Finished 6:30 PM" for older logs, which saved the finish time only.
    var timeLine: String {
        let begin = start.formatted(date: .omitted, time: .shortened)
        guard finished != nil else { return "Finished \(begin)" }
        guard let finished, let elapsed, elapsed >= 60 else { return begin }
        return "\(begin) – \(finished.formatted(date: .omitted, time: .shortened))"
    }

    /// "Tue, Dec 1 · 6:30 PM – 7:12 PM".
    var dateLine: String { "\(Day.header(start)) · \(timeLine)" }

    /// The record count shown in the totals: lifts that set one.
    var recordCount: Int {
        let fromSets = Set(liftSets.filter { isRecord($0.name) }.map(\.id))
        return max(records.count, fromSets.count)
    }

    /// What VoiceOver reads for the card: "Push Day, 6:30 PM to 7:12 PM.
    /// Bench Press, 4 sets of 5 at 185 pounds, record. 8 sets, 11,550
    /// pounds, 42 minutes."
    var spoken: String {
        var lines = ["\(title), \(timeLine.replacingOccurrences(of: "–", with: "to"))"]
        let lifts = summaries
        if lifts.isEmpty, let topSet { lines.append("Best set \(topSet)") }
        lines.append(contentsOf: lifts.map(\.spoken))
        var totals: [String] = []
        if sets > 0 { totals.append(countLabel(sets, "set")) }
        if volume > 0 { totals.append("\(volume.grouped) pounds") }
        if let elapsed { totals.append(WorkoutText.spokenDuration(elapsed)) }
        if !totals.isEmpty { lines.append(totals.joined(separator: ", ")) }
        return lines.joined(separator: ". ")
    }
}

/// A lift's thumbnail from its name: its line art, else its kit's icon.
struct LiftNameThumb: View {
    let name: String
    var size: CGFloat = 40

    var body: some View {
        LiftThumb(name: name, glyph: ExerciseLibrary.named(name)?.glyph ?? .barbell, size: size)
    }
}

// MARK: - The card

/// One workout under the month grid. Neutral card, the lifts it held, the
/// totals underneath. Opens `WorkoutDetailView`.
struct WorkoutCard: View {
    let workout: CalendarWorkout
    /// Lifts listed before "+ 2 more lifts".
    var maxLifts = 5

    var body: some View {
        let lifts = workout.summaries
        VStack(alignment: .leading, spacing: 0) {
            header
            if !lifts.isEmpty {
                VStack(alignment: .leading, spacing: Space.g3) {
                    ForEach(lifts.prefix(maxLifts)) { lift in
                        LiftLineRow(lift: lift)
                    }
                    if lifts.count > maxLifts {
                        Text("+ \(countLabel(lifts.count - maxLifts, "more lift"))")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Sprint.muted)
                            .padding(.leading, 40 + Space.g3)
                    }
                }
                .padding(.vertical, Space.g3)
                .overlay(alignment: .top) { Hairline() }
                .padding(.top, Space.g3)
            } else if let top = workout.topSet {
                Text("Best set: \(top)")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .padding(.vertical, Space.g3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .top) { Hairline() }
                    .padding(.top, Space.g3)
            }
            WorkoutTotals(workout: workout)
                .padding(.top, Space.g3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Hairline() }
                .padding(.top, lifts.isEmpty && workout.topSet == nil ? Space.g3 : 0)
        }
        .card()
        .contentShape(.rect)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: Space.g2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.title)
                    .font(.headline)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(workout.timeLine).tSub()
            }
            Spacer(minLength: Space.g2)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Sprint.faint)
                .padding(.top, 3)
        }
    }
}

/// One lift in a card: thumbnail, name with its record tag, its sets.
struct LiftLineRow: View {
    let lift: LiftSummary
    var thumb: CGFloat = 40

    var body: some View {
        HStack(spacing: Space.g3) {
            LiftNameThumb(name: lift.name, size: thumb)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Space.g2) {
                    Text(lift.name)
                        .tTitle()
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if lift.record { RecordTag().fixedSize() }
                }
                Text(lift.compact)
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lift.spoken)
    }
}

/// The totals under a workout: sets, volume, time and records, each a
/// value over a small label. Wraps under each other at the largest text.
struct WorkoutTotals: View {
    let workout: CalendarWorkout

    private var items: [(value: String, label: String, gold: Bool)] {
        var out: [(value: String, label: String, gold: Bool)] = []
        if workout.sets > 0 { out.append((value: "\(workout.sets)", label: workout.sets == 1 ? "Set" : "Sets", gold: false)) }
        if workout.volume > 0 { out.append((value: "\(workout.volume.grouped) lb", label: "Volume", gold: false)) }
        if let time = workout.durationText { out.append((value: time, label: "Time", gold: false)) }
        let records = workout.recordCount
        if records > 0 { out.append((value: "\(records)", label: records == 1 ? "Record" : "Records", gold: true)) }
        return out
    }

    var body: some View {
        let list = items
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Space.g6) {
                ForEach(list.indices, id: \.self) { i in stat(list[i]) }
            }
            VStack(alignment: .leading, spacing: Space.g2) {
                ForEach(list.indices, id: \.self) { i in stat(list[i]) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func stat(_ s: (value: String, label: String, gold: Bool)) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(s.value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(s.gold ? Sprint.gold : Color.white)
                .lineLimit(1)
            Caps(text: s.label)
        }
        .fixedSize()
    }
}

/// A 1 pt rule across a card.
struct Hairline: View {
    var body: some View {
        Rectangle().fill(Sprint.line).frame(height: 1).accessibilityHidden(true)
    }
}

// MARK: - Detail

/// Everything one workout held: its totals, then every lift with every set,
/// the top set and record sets marked. Pushed from a calendar card. Share
/// opens the story cards for it, drawn from the log.
struct WorkoutDetailView: View {
    let workout: CalendarWorkout
    @State private var sharing = false

    var body: some View {
        let lifts = workout.summaries
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text(workout.dateLine).tCap()
                    Text(workout.title)
                        .font(.displayM)
                        .textCase(.uppercase)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

                WorkoutTotals(workout: workout)
                    .card()

                if lifts.isEmpty {
                    EmptyState(systemImage: "list.bullet.rectangle",
                               title: "No sets saved",
                               message: workout.topSet.map { "Best set: \($0). Sets weren't kept for this workout." }
                                   ?? "Sets weren't kept for this workout.")
                        .card()
                } else {
                    ForEach(lifts) { lift in liftCard(lift) }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .navigationTitle("Workout")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { sharing = true } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share workout")
                .accessibilityIdentifier("sharePastWorkout")
            }
        }
        .fullScreenCover(isPresented: $sharing) {
            ShareCardView(workout: StoryWorkout.past(workout))
        }
    }

    private func liftCard(_ lift: LiftSummary) -> some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            LiftLineRow(lift: lift, thumb: 44)
            VStack(spacing: 0) {
                ForEach(lift.rows) { row in setRow(row) }
            }
        }
        .card()
    }

    private func setRow(_ row: WorkoutSetRow) -> some View {
        HStack(spacing: Space.g3) {
            Text("\(row.number)")
                .font(.footnote.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Sprint.faint)
                .frame(minWidth: 22, alignment: .leading)
            Text(row.text)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            if let rpe = row.rpe {
                Text("RPE \(rpe)").tCap()
            }
            Spacer(minLength: Space.g2)
            if row.record {
                RecordTag().fixedSize()
            } else if row.isTop {
                Caps(text: "Top set")
            }
        }
        .frame(minHeight: 40)
        .overlay(alignment: .top) {
            if row.number > 1 { Hairline() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }
}
