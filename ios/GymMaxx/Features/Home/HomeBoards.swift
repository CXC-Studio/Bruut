import SwiftUI

// Home's boards, built from the shared kit (DesignSystem/Board.swift,
// Bands.swift, BoardRows.swift): the day's plan as lift rows, and this
// week on one board. The primary is only ever the START band; green is trained,
// gold a record, steel rest and deload.

// MARK: - Today hero

/// The top of Home's Today board: the day's state as one word in the
/// biggest face (`displayState`, 58 pt, up to two lines) in the state's
/// colour, its one mark beside it (the ring, a disc or the plate), and one
/// sentence under it that does the maths. The state wash sits behind it,
/// faint, centred on the mark.
struct TodayHero: View {
    let kind: StateKind
    let word: String
    let line: String?
    var mark: StateMark?

    var body: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 4) {
                Text(word)
                    .font(.displayState)
                    .textCase(.uppercase)
                    .foregroundStyle(StateTone.tint(kind))
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
                if let line {
                    Text(line)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(StateTone.line)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let mark { MarkView(mark: mark, size: .hero) }
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g2)
        .padding(.bottom, Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { StateWash(kind: kind) }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Plan rows

extension LiftRow {
    /// One lift of today's plan, as Home lists it: sets × reps and the top
    /// weight, "each" for a dumbbell pair.
    init(lift: Lift, divider: Bool = true) {
        self.init(name: lift.name, glyph: lift.equipment.glyph, scheme: lift.target, weight: Self.top(lift),
                  unit: lift.isPair && lift.today > 0 ? "each" : nil, divider: divider,
                  spoken: "\(HomeLiftName.shown(lift.name)), \(lift.sets) sets of \(lift.reps)\(Self.spokenTop(lift))")
    }

    /// "230", "BW", "+25"; a dash before a weight is known.
    static func top(_ lift: Lift) -> String {
        switch lift.equipment {
        case .bodyweight: return "BW"
        case .weighted: return lift.today > 0 ? "+\(Units.number(lift.today))" : "BW"
        default: return lift.today > 0 ? Units.number(lift.today) : "–"
        }
    }

    private static func spokenTop(_ lift: Lift) -> String {
        switch lift.equipment {
        case .bodyweight: return ", body weight"
        default: return lift.today > 0 ? ", \(lift.weightText(lift.today))" : ""
        }
    }
}

// MARK: - The workout's track

extension SetTrack {
    /// The workout under way: done in green, a record in gold, the set the
    /// logger is on in white, the rest to come. A skipped lift keeps only
    /// the sets it got done; one with none drops out of the track.
    static func workout(_ session: WorkoutSession) -> SetTrack {
        let groups = session.lifts.enumerated().map { (pair) -> [SetTrack.Segment] in
            let list = session.sets[pair.element.id] ?? []
            let skipped = session.skipped.contains(pair.element.id)
            return list.enumerated().compactMap { (entry) -> SetTrack.Segment? in
                if entry.element.done { return entry.element.isRecord ? .record : .done }
                if skipped { return nil }
                let current = (pair.offset == session.liftIndex) && (entry.offset == session.activeSet)
                return current ? .current : .todo
            }
        }
        return SetTrack(lifts: groups.filter { !$0.isEmpty })
    }
}

// MARK: - This week

/// This week on one board: the streak in the header, a square a day (green
/// trained, gold record, steel rest, today outlined), and how the week
/// stands against its target. In the first 12 sessions a footer counts them
/// down. The whole board opens the calendar.
struct WeekBoard: View {
    let summary: TrainingLog.Summary
    let days: [HomeWeekDay]
    let sessions: Int
    let open: () -> Void

    var body: some View {
        let target = max(1, summary.current?.target ?? TrainingLog.target)
        let done = summary.current?.sessions ?? 0
        let left = max(0, target - done)
        VStack(spacing: 0) {
            Button(action: open) {
                VStack(spacing: 0) {
                    BoardHeader {
                        Text("This week").boardTag()
                    } trailing: {
                        HStack(spacing: 6) {
                            StreakFlame(state: left == 0 ? .lit : .building(Double(done) / Double(target)), size: 14)
                            Text(Voice.streak(summary.streak)).boardTag(14)
                            if summary.freezes > 0 {
                                Label("\(summary.freezes)", systemImage: "snowflake")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Sprint.info)
                                    .labelStyle(.titleAndIcon)
                            }
                        }
                    }
                    WeekSquares(days: squares)
                        .padding(.horizontal, 14)
                        .padding(.top, Space.g3)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(done) of \(target)").font(.numeralStat)
                        Text(Voice.bySunday(left: left))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(left == 0 ? Sprint.done : Sprint.muted)
                        Spacer(minLength: Space.g2)
                        HStack(spacing: 3) {
                            Text("Calendar")
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.muted)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, Space.g3)
                    .padding(.bottom, sessions < TrainingLog.firstGoal ? Space.g3 : 14)
                }
                .contentShape(.rect)
            }
            .pressFeel()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken(done: done, target: target, left: left))
            .accessibilityHint("Opens the calendar")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("weeklyStreak")
            if sessions < TrainingLog.firstGoal { firstSessions }
        }
        .boardCard()
    }

    private var squares: [WeekSquare] {
        days.enumerated().map { pair in
            WeekSquare(id: pair.offset, letter: pair.element.letter, kind: Self.square(pair.element.kind),
                       isToday: pair.element.isToday)
        }
    }

    private static func square(_ k: HomeWeekDay.Kind) -> WeekSquare.Kind {
        switch k {
        case .trained: .trained
        case .record: .record
        case .rest: .rest
        case .open: .open
        case .today: .today
        case .future: .future
        }
    }

    /// The first 12 sessions, folded into the week: one tick a session.
    private var firstSessions: some View {
        let goal = TrainingLog.firstGoal
        let done = min(sessions, goal)
        return VStack(spacing: 0) {
            BoardRule()
            HStack(spacing: Space.g3) {
                Caps(text: "First \(goal)")
                HStack(spacing: 3) {
                    ForEach(0..<goal, id: \.self) { (i: Int) in
                        Capsule().fill(i < done ? Sprint.done : Sprint.s3).frame(height: 5)
                    }
                }
                Text("\(done) of \(goal)").font(.numeralMicro).fixedSize()
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 40)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your first \(goal) sessions: \(done) done")
        .accessibilityIdentifier("firstSessions")
    }

    private func spoken(done: Int, target: Int, left: Int) -> String {
        return "This week, \(done) of \(target). \(Voice.bySunday(left: left)) \(Voice.streak(summary.streak))."
    }
}
