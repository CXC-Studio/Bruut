import SwiftUI

// A finished workout in the calendar, in the widget language: a board with
// the workout's name and time as the header, one hairline row per lift
// (tile, name, sets, the top weight as the number, a gold plate on the
// record lift), the battle strip against last time when the same named
// workout was done before, and the totals underneath. Tapping it opens the
// full detail (every set of every lift). Both read the workout log and the
// saved sets only.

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

    /// The header's time tag: "6:30 PM · 48 min", "11:59 PM · Under 1 min",
    /// "Finished 6:30 PM".
    var timeTag: String {
        let begin = start.formatted(date: .omitted, time: .shortened)
        guard finished != nil else { return "Finished \(begin)" }
        guard let time = durationText else { return begin }
        return "\(begin) · \(time)"
    }

    /// "Wed 16 Dec", the date as a tag.
    var tagDate: String { start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }

    /// "Tue, Dec 1 · 6:30 PM – 7:12 PM".
    var dateLine: String { "\(Day.header(start)) · \(timeLine)" }

    /// The record count shown in the totals: lifts that set one.
    var recordCount: Int { recordLifts.count }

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

    /// The battle strip, read aloud: "Volume 21,300 pounds, up 2,900 on
    /// Push Day, Thursday, December 3".
    func spokenBattle(vs then: CalendarWorkout) -> String {
        let delta = volume - then.volume
        let change = delta == 0 ? "the same as" : delta > 0 ? "up \(WorkoutText.number(delta)) on" : "down \(WorkoutText.number(-delta)) on"
        let when = then.start.formatted(.dateTime.weekday(.wide).month(.wide).day())
        return "Volume \(WorkoutText.number(volume)) pounds, \(change) \(then.title), \(when)"
    }
}

/// A lift's thumbnail from its name: its demonstration's poster, else its kit's icon.
struct LiftNameThumb: View {
    let name: String
    var size: CGFloat = 40

    var body: some View {
        LiftThumb(name: name, glyph: ExerciseLibrary.named(name)?.glyph ?? .barbell, size: size)
    }
}

/// A 1 pt rule across a card.
struct Hairline: View {
    var body: some View {
        Rectangle().fill(Sprint.line).frame(height: 1).accessibilityHidden(true)
    }
}

// MARK: - The board

/// One workout under the day's band: name and time header, a row per lift,
/// the battle strip when there's a last time, the totals. Opens
/// `WorkoutDetailView`.
struct WorkoutCard: View {
    let workout: CalendarWorkout
    /// The last earlier workout of the same name, for the battle strip.
    var lastTime: CalendarWorkout? = nil
    /// Lifts listed before "+ 2 more lifts".
    var maxLifts = 6
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let lifts = workout.summaries
        VStack(spacing: 0) {
            BoardHeader {
                Text(workout.title)
                    .boardTag(19)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.75)
            } trailing: {
                HStack(spacing: 6) {
                    Text(workout.timeTag).boardTag(14).foregroundStyle(Sprint.muted)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Sprint.faint)
                }
                .fixedSize()
            }
            if lifts.isEmpty {
                Text(workout.topSet.map { "Best set: \($0)" } ?? "Sets weren't kept for this workout.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, Space.g3)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(lifts.prefix(maxLifts).enumerated()), id: \.element.id) { i, lift in
                        LiftBoardRow(lift: lift)
                            .overlay(alignment: .top) {
                                if i > 0 { BoardRule().padding(.horizontal, 14) }
                            }
                    }
                    if lifts.count > maxLifts {
                        Text("+ \(countLabel(lifts.count - maxLifts, "more lift"))")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Sprint.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 14 + 32 + 12)
                            .padding(.bottom, Space.g2)
                    }
                }
                .padding(.vertical, 2)
            }
            if let lastTime {
                BattleStrip(now: workout, then: lastTime)
            }
            BoardTotals(workout: workout)
        }
        .boardCard()
        .contentShape(.rect)
    }
}

/// One lift as a board row: tile, name, sets, the top weight as the
/// number, a gold plate when it set a record. Name above the numbers at
/// the largest text sizes.
struct LiftBoardRow: View {
    let lift: LiftSummary
    var thumb: CGFloat = 32
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let line = lift.board
        HStack(spacing: Space.g3) {
            LiftNameThumb(name: lift.name, size: thumb)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    name
                    HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                        sets(line)
                        number(line)
                    }
                }
                Spacer(minLength: 0)
            } else {
                name.frame(maxWidth: .infinity, alignment: .leading)
                sets(line).frame(minWidth: 58, alignment: .leading)
                number(line).frame(minWidth: 46, alignment: .trailing)
            }
            Group {
                if lift.record { BoardPlate(size: 15) } else { Color.clear.frame(width: 15, height: 15) }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(minHeight: 46)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lift.spoken)
    }

    private var name: some View {
        Text(lift.name)
            .font(.subheadline.weight(.medium))
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
    }

    private func sets(_ line: BoardLine) -> some View {
        Text(line.sets)
            .font(.footnote.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(Sprint.muted)
            .lineLimit(1)
    }

    private func number(_ line: BoardLine) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(line.number)
                .font(.numeral(24))
                .foregroundStyle(lift.record ? Sprint.gold : Color.white)
                .lineLimit(1)
            if let unit = line.unit {
                Text(unit)
                    .font(.system(size: 8.5, weight: .semibold))
                    .tracking(0.5)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.muted)
            }
        }
        .fixedSize()
    }
}

/// You against last time, on volume: the last session's number on the
/// left, this one's on the right, the gap in the middle, green when up.
struct BattleStrip: View {
    let now: CalendarWorkout
    let then: CalendarWorkout

    var body: some View {
        let delta = now.volume - then.volume
        HStack(alignment: .bottom, spacing: Space.g2) {
            side(then.tagDate, WorkoutText.number(then.volume), alignment: .leading)
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                tiny("Volume vs last time")
                Text(delta == 0 ? "Same" : "\(WorkoutText.signed(delta)) lb")
                    .font(.numeral(30, .black, slanted: true))
                    .textCase(.uppercase)
                    .foregroundStyle(delta > 0 ? Sprint.done : Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            side("This time", WorkoutText.number(now.volume), alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { BoardRule() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(now.spokenBattle(vs: then))
    }

    private func side(_ label: String, _ value: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 3) {
            tiny(label)
            Text(value).font(.numeral(22)).lineLimit(1)
        }
        .fixedSize()
    }

    private func tiny(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .tracking(0.6)
            .textCase(.uppercase)
            .foregroundStyle(Sprint.muted)
            .lineLimit(1)
    }
}

/// The totals under a board: sets, pounds, time and records as icon
/// stats. Tighter, then stacked, when they don't fit on one line.
struct BoardTotals: View {
    let workout: CalendarWorkout
    var ruled = true

    private var stats: [BoardStat] {
        var out: [BoardStat] = []
        if workout.sets > 0 {
            out.append(BoardStat(mark: .symbol("list.bullet"), value: "\(workout.sets)", label: workout.sets == 1 ? "set" : "sets", size: 19))
        }
        if workout.volume > 0 {
            out.append(BoardStat(mark: .symbol("chart.bar.fill"), value: workout.volume.grouped, label: "lb", size: 19))
        }
        if let elapsed = workout.elapsed {
            let minutes = Int((elapsed / 60).rounded())
            out.append(elapsed < 60
                       ? BoardStat(mark: .symbol("clock"), value: "<1", label: "min", size: 19)
                       : BoardStat(mark: .symbol("clock"), value: "\(minutes)", label: "min", size: 19))
        }
        let records = workout.recordCount
        if records > 0 {
            out.append(BoardStat(mark: .plate, value: "\(records)", label: records == 1 ? "record" : "records", gold: true, size: 19))
        }
        return out
    }

    var body: some View {
        let list = stats
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { ForEach(list.indices, id: \.self) { list[$0] } }
            HStack(spacing: 10) { ForEach(list.indices, id: \.self) { list[$0] } }
            VStack(alignment: .leading, spacing: Space.g2) { ForEach(list.indices, id: \.self) { list[$0] } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color.white.opacity(0.025))
        .overlay(alignment: .top) { if ruled { BoardRule() } }
    }
}

// MARK: - Detail

/// Everything one workout held: a board header with its date and time, the
/// name, the totals, then every lift with every set, the top set and record
/// sets marked. Pushed from a calendar board. Share opens the story cards
/// for it, drawn from the log.
struct WorkoutDetailView: View {
    let workout: CalendarWorkout
    @State private var sharing = false

    var body: some View {
        let lifts = workout.summaries
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    BoardHeader {
                        Text(workout.tagDate).boardTag()
                    } trailing: {
                        Text(workout.timeTag).boardTag(14).foregroundStyle(Sprint.muted)
                    }
                    Text(workout.title)
                        .font(.display(34, .black))
                        .textCase(.uppercase)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.top, 14)
                        .padding(.bottom, Space.g3)
                        .accessibilityAddTraits(.isHeader)
                    BoardTotals(workout: workout)
                }
                .boardCard()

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
        .bruutBackground()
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
        VStack(spacing: 0) {
            LiftBoardRow(lift: lift, thumb: 36)
                .padding(.vertical, 4)
                .overlay(alignment: .bottom) { BoardRule() }
            ForEach(lift.rows) { row in
                setRow(row)
                    .overlay(alignment: .top) {
                        if row.number > 1 { BoardRule().padding(.horizontal, 14) }
                    }
            }
        }
        .boardCard()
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
                .foregroundStyle(row.record ? Sprint.gold : Color.white)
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
        .padding(.horizontal, 14)
        .frame(minHeight: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }
}
