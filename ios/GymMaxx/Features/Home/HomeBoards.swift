import SwiftUI

// Home's boards, in the widget language the calendar and Profile use
// (BoardKit): a near-black board with a tag header over a hairline, the
// day's plan as hairline rows, and one full-bleed band at the bottom when
// there's a state or an action. Coral is only ever the START band; green
// is trained, gold a record, steel rest and deload.

// MARK: - Plan rows

/// One lift of today's plan: an equipment glyph tile, the name, sets × reps
/// and the top weight as the number. A dumbbell pair says "each".
struct PlanRow: View {
    let lift: Lift
    var divider = true

    var body: some View {
        HStack(spacing: Space.g3) {
            EquipmentIcon(kind: lift.equipment.glyph, filled: true, size: 17, weight: .semibold)
                .foregroundStyle(Color.white.opacity(0.9))
                .frame(width: 32, height: 32)
                .background(Sprint.s2, in: .rect(cornerRadius: 9, style: .continuous))
            Text(lift.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: Space.g2)
            Text(lift.target)
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Sprint.muted)
                .fixedSize()
            VStack(alignment: .trailing, spacing: -2) {
                Text(Self.top(lift))
                    .font(.numeral(22))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                if lift.isPair, lift.today > 0 {
                    Text("each").font(.system(size: 9, weight: .semibold)).foregroundStyle(Sprint.muted)
                }
            }
            .frame(minWidth: 46, alignment: .trailing)
        }
        .padding(.horizontal, Space.g4)
        .frame(minHeight: 46)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, Space.g4 + 32 + Space.g3) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(lift.name), \(lift.sets) sets of \(lift.reps)\(Self.spokenTop(lift))")
    }

    /// "230", "BW", "+25"; a dash before a weight is known.
    static func top(_ lift: Lift) -> String {
        switch lift.equipment {
        case .bodyweight: return "BW"
        case .weighted: return lift.today > 0 ? "+\(lift.today)" : "BW"
        default: return lift.today > 0 ? "\(lift.today)" : "–"
        }
    }

    private static func spokenTop(_ lift: Lift) -> String {
        switch lift.equipment {
        case .bodyweight: return ", body weight"
        default: return lift.today > 0 ? ", \(lift.weightText(lift.today))" : ""
        }
    }
}

// MARK: - Bands

/// The one action band: coral, full width, the verb in the display face
/// and a play mark. Only ever one on a screen.
struct StartBand: View {
    let title: String
    var detail: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.display(30, .black))
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let detail {
                        Text(detail).font(.footnote.weight(.semibold)).opacity(0.8).lineLimit(1)
                    }
                }
                Spacer(minLength: Space.g2)
                Image(systemName: "play.fill").font(.system(size: 20, weight: .black))
            }
            .foregroundStyle(Sprint.coralInk)
            .padding(.horizontal, Space.g4)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(Sprint.coral)
            .contentShape(.rect)
        }
        .pressFeel()
    }
}

/// A state band: green TRAINED, gold NEW RECORD, steel REST DAY or DELOAD.
/// The title says the state, one line says what it means, one pictogram.
struct StateBand: View {
    enum Kind { case trained, record, rest, deload }
    let kind: Kind
    let title: String
    let line: String
    var compact = false

    var body: some View {
        let ink = Self.ink(kind)
        HStack(alignment: .bottom, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: compact ? 2 : 6) {
                Text(title)
                    .font(.display(compact ? 24 : 42, .black))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(line)
                    .font(.footnote.weight(.semibold))
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            pictogram(ink)
                .padding(.bottom, compact ? 2 : 6)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, Space.g4)
        .padding(.top, compact ? Space.g2 : Space.g4)
        .padding(.bottom, compact ? Space.g2 : 15)
        .frame(maxWidth: .infinity, minHeight: compact ? 52 : 100, alignment: .bottomLeading)
        .background {
            ZStack(alignment: .topTrailing) {
                Self.fill(kind)
                if kind == .record { BoardPlateRings(color: ink.opacity(0.12)) }
            }
            .clipped()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(line)")
    }

    @ViewBuilder private func pictogram(_ ink: Color) -> some View {
        switch kind {
        case .trained: Image(systemName: "checkmark").font(.system(size: compact ? 22 : 34, weight: .black))
        case .record: BoardPlate(size: compact ? 26 : 40, color: ink)
        case .rest: Image(systemName: "moon.fill").font(.system(size: compact ? 20 : 30, weight: .bold)).opacity(0.9)
        case .deload: Image(systemName: "chart.bar.fill").font(.system(size: compact ? 18 : 26, weight: .bold)).opacity(0.9)
        }
    }

    static func fill(_ k: Kind) -> Color {
        switch k {
        case .trained: Sprint.done
        case .record: Sprint.gold
        case .rest, .deload: BoardPalette.steel
        }
    }

    static func ink(_ k: Kind) -> Color {
        switch k {
        case .trained: BoardPalette.greenInk
        case .record: BoardPalette.goldInk
        case .rest, .deload: Color.white
        }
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
                            Text(summary.streak == 1 ? "1 week streak" : "\(summary.streak) week streak").boardTag(14)
                            if summary.freezes > 0 {
                                Label("\(summary.freezes)", systemImage: "snowflake")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Sprint.info)
                                    .labelStyle(.titleAndIcon)
                            }
                        }
                    }
                    HStack(spacing: 6) {
                        ForEach(days) { d in cell(d) }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, Space.g3)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(done) of \(target)").font(.numeral(20))
                        Text(left == 0 ? "Week locked in" : (left == 1 ? "1 more by Sunday" : "\(left) more by Sunday"))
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

    private func cell(_ d: HomeWeekDay) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return VStack(spacing: 4) {
            Text(d.letter)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(d.isToday ? Color.white : Sprint.muted)
            ZStack {
                shape.fill(cellFill(d.kind))
                switch d.kind {
                case .trained:
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .black)).foregroundStyle(BoardPalette.greenInk)
                case .record:
                    BoardPlate(size: 16, color: BoardPalette.goldInk)
                case .rest:
                    Image(systemName: "moon.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.white.opacity(0.8))
                case .open, .today, .future:
                    EmptyView()
                }
            }
            .frame(height: 34)
            .overlay {
                if d.isToday { shape.strokeBorder(Color.white, lineWidth: 1.5) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func cellFill(_ k: HomeWeekDay.Kind) -> Color {
        switch k {
        case .trained: Sprint.done
        case .record: Sprint.gold
        case .rest: BoardPalette.steel
        case .open: BoardPalette.restCell
        case .today: Sprint.s2
        case .future: Color.white.opacity(0.035)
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
                Text("\(done) of \(goal)").font(.numeral(16)).fixedSize()
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 40)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your first \(goal) sessions: \(done) done")
        .accessibilityIdentifier("firstSessions")
    }

    private func spoken(done: Int, target: Int, left: Int) -> String {
        let rest = left == 0 ? "locked in" : "\(left) more by Sunday"
        return "This week, \(done) of \(target), \(rest). Weekly streak, \(summary.streak) weeks."
    }
}
