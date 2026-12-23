import SwiftUI

// Profile's own cards, all in the board kit (Board.swift, BoardRows.swift):
// estimated maxes, the Plate Wall entry, the badge row and the monthly
// recap. The tools list is `BoardRow`s in ProfileView. Every number comes
// from this phone's log; nothing here is sample data outside UI test runs.

// MARK: - Strength trend (pure)

/// A lift's best estimated max, and how far it moved, from saved sets.
enum StrengthTrend {
    struct Best: Equatable {
        let e1rm: Int
        let weight: Int
        let reps: Int
        let date: Date
    }

    /// The best Epley estimate among `sets` up to and including `date`,
    /// the way `MainLift.known` works it out (sets of 1 to 10 reps).
    static func best(_ sets: [LoggedSet], through date: Date) -> Best? {
        var out: Best?
        for s in sets where s.date <= date {
            guard let e = SmartSets.estimatedMax(weight: s.weight, reps: s.reps) else { continue }
            if let current = out, current.e1rm >= e { continue }
            out = Best(e1rm: e, weight: s.weight, reps: s.reps, date: s.date)
        }
        return out
    }

    /// Pounds gained in the last `days`: today's best against the best as
    /// it stood then. nil when nothing was logged before then, so a new
    /// lift never shows its whole max as a gain.
    static func gain(_ sets: [LoggedSet], days: Int = 30, now: Date, calendar: Calendar) -> Int? {
        guard let then = calendar.date(byAdding: .day, value: -days, to: now),
              let old = best(sets, through: then),
              let new = best(sets, through: now) else { return nil }
        return new.e1rm - old.e1rm
    }
}

// MARK: - Estimated maxes

/// One lift's tile: the max, and one line on where it came from or how it
/// moved.
struct MaxTileModel: Identifiable {
    enum Tone { case plain, faint, green }
    let lift: MainLift
    let value: Int?
    let line: String
    let tone: Tone
    var id: String { lift.rawValue }

    /// The four tiles from this phone's sets (the demo's under -uiTesting).
    /// The bench line shows the goal you set in Your max, if any.
    static func current(now: Date = .now) -> [MaxTileModel] {
        let goal = UserDefaults.standard.integer(forKey: BodyKeys.maxGoal)
        let demo = Motion.uiTesting ? PlateWall.currentSets(now: now) : []
        return MainLift.allCases.map { (lift: MainLift) -> MaxTileModel in
            // Use the same eligibility, clock and representative workout for
            // both the estimate and its source. Demo rows never enter history.
            let sets = demo.filter { $0.lift.lowercased() == lift.exercise.lowercased() }
            let best: StrengthTrend.Best?
            if Motion.uiTesting {
                best = StrengthTrend.best(sets, through: now)
            } else {
                best = ProgramEngine.representativeSet(lift.exercise, now: now).map {
                    StrengthTrend.Best(e1rm: $0.value, weight: $0.row.weight,
                                       reps: $0.row.reps, date: $0.row.date)
                }
            }
            let known: (value: Int, fromLog: Bool)? = best.map { ($0.e1rm, true) }
                ?? (Motion.uiTesting ? nil : lift.setupEstimate.map { ($0, false) })
            guard let known else {
                return MaxTileModel(lift: lift, value: nil, line: "Log a set to see it", tone: .faint)
            }
            guard known.fromLog else {
                return MaxTileModel(lift: lift, value: known.value, line: "From your setup answer", tone: .faint)
            }
            if lift == .bench, goal > 0 {
                if known.value >= goal {
                    return MaxTileModel(lift: lift, value: known.value, line: "Goal \(Units.number(goal)) met", tone: .green)
                }
                return MaxTileModel(lift: lift, value: known.value, line: "Goal \(Units.number(goal)) · \(Units.gap(goal, known.value)) to go", tone: .plain)
            }
            let calendar = TrainingLog.calendar
            let gain: Int?
            if Motion.uiTesting {
                gain = StrengthTrend.gain(sets, now: now, calendar: calendar)
            } else if let then = calendar.date(byAdding: .day, value: -30, to: now),
                      let prior = ProgramEngine.representativeSet(lift.exercise, now: then) {
                gain = known.value - prior.value
            } else {
                gain = nil
            }
            if let gain, gain > 0 {
                return MaxTileModel(lift: lift, value: known.value, line: "▲ \(Units.current == .kg ? Units.trim(Units.kgPerLb * Double(gain)) : "\(gain)") in 30 days", tone: .green)
            }
            if let best {
                return MaxTileModel(lift: lift, value: known.value, line: "From \(Units.number(best.weight)) × \(best.reps)", tone: .plain)
            }
            return MaxTileModel(lift: lift, value: known.value, line: "From your logged sets", tone: .plain)
        }
    }

    var spoken: String {
        guard let value else { return "\(lift.rawValue), no estimate yet. \(line)." }
        return "\(lift.rawValue), \(Units.whole(value)) \(Units.current.spoken) estimated max. \(line.replacingOccurrences(of: "▲", with: "Up"))."
    }
}

/// The four big lifts on one board: two by two, split by hairlines. One
/// column at accessibility sizes.
struct MaxesBoard: View {
    let tiles: [MaxTileModel]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            BoardHeader {
                Text("Estimated maxes").boardTag()
            } trailing: {
                Text(Units.current.symbol).boardTag(14).foregroundStyle(Sprint.muted)
            }
            if typeSize.isAccessibilitySize {
                ForEach(tiles.indices, id: \.self) { i in
                    if i > 0 { BoardRule() }
                    tile(tiles[i])
                }
            } else {
                ForEach(Array(stride(from: 0, to: tiles.count, by: 2)), id: \.self) { i in
                    if i > 0 { BoardRule() }
                    HStack(spacing: 0) {
                        tile(tiles[i])
                        if (i + 1) < tiles.count {
                            Rectangle().fill(BoardPalette.rule).frame(width: 0.5).accessibilityHidden(true)
                            tile(tiles[i + 1])
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("maxesBoard")
    }

    /// One max, centred in its cell like every stat grid (`StatCell`).
    private func tile(_ t: MaxTileModel) -> some View {
        StatCell(label: t.lift.rawValue, value: t.value.map { Units.current == .kg ? "\(Units.whole($0))" : "\($0)" } ?? "–", sub: t.line,
                 tint: t.value == nil ? Sprint.faint : Color.white, subTint: color(t.tone))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(t.spoken)
            .accessibilityIdentifier("max-\(t.lift.rawValue.lowercased())")
    }

    private func color(_ tone: MaxTileModel.Tone) -> Color {
        switch tone {
        case .plain: Sprint.muted
        case .faint: Sprint.faint
        case .green: Sprint.done
        }
    }
}

// MARK: - Records

/// Profile's way into the Plate Wall, as a board: the count in gold and
/// the three newest records as rows. The bare peg before the first.
struct ProfileRecordsBoard: View {
    let plates: [RecordPlate]

    var body: some View {
        Board("Plate Wall") {
            HStack(spacing: 6) {
                if !plates.isEmpty {
                    BoardPlate(size: 13)
                    Text(countLabel(plates.count, "record")).boardTag(14).foregroundStyle(Sprint.gold)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
            }
        } content: {
            if plates.isEmpty {
                HStack(spacing: Space.g3) {
                    BoardPlate(size: 30, color: Sprint.s3)
                    Text("Beat a best and it hangs here as a gold plate.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(14)
            } else {
                let newest = Array(plates.prefix(3))
                ForEach(Array(newest.enumerated()), id: \.element.id) { i, plate in
                    ProfileRecordRow(plate: plate, divider: i < newest.count - 1)
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint("Opens your records as gold plates.")
    }

    private var spoken: String {
        guard let newest = plates.first else { return "Plate Wall, no records yet." }
        return "Plate Wall, \(countLabel(plates.count, "record")). Newest: \(HomeLiftName.shown(newest.lift)) \(newest.fullText), \(newest.dateText)."
    }
}

/// One record on Profile's Plate Wall board, in the board row's measures:
/// the gold plate where a row's icon goes, the lift, the set in gold and
/// the date. 48 tall, a hairline under it from the inset.
private struct ProfileRecordRow: View {
    let plate: RecordPlate
    var divider = true

    var body: some View {
        HStack(spacing: Space.g3) {
            BoardPlate(size: 15)
            Text(HomeLiftName.shown(plate.lift))
                .tTitle()
                .lineLimit(1)
            Spacer(minLength: Space.g2)
            Text(plate.setText)
                .font(.numeralStat)
                .foregroundStyle(Sprint.gold)
                .monospacedDigit()
                .lineLimit(1)
            Text(plate.date.formatted(.dateTime.month(.abbreviated).day()))
                .font(.caption.weight(.medium))
                .foregroundStyle(Sprint.faint)
                .lineLimit(1)
                .frame(minWidth: 44, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
    }
}

// MARK: - Badges

/// The badge row: the newest three earned, then the next rung of each
/// ladder, closest first, in the shared medal kit (Medals.swift). The
/// header's count opens All badges. Tap a medal for its sheet.
struct BadgeRow: View {
    let badges: [LiftBadge]
    let open: (LiftBadge) -> Void
    @ScaledMetric(relativeTo: .footnote) private var cellWidth: CGFloat = 82

    var body: some View {
        let earned = badges.filter { !$0.locked }.count
        let shown = LiftBadge.featured(badges)
        VStack(spacing: 0) {
            BoardHeader {
                Text("Badges").boardTag()
                    .accessibilityAddTraits(.isHeader)
            } trailing: {
                NavigationLink {
                    BadgesView()
                } label: {
                    HStack(spacing: 6) {
                        Text("\(earned) of \(badges.count)")
                            .boardTag(14)
                            .monospacedDigit()
                            .foregroundStyle(Sprint.muted)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Sprint.faint)
                    }
                    .hitArea44()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("All badges. \(earned) of \(badges.count) earned.")
                .accessibilityIdentifier("allBadges")
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Space.g1) {
                    ForEach(shown) { b in
                        BadgeCell(info: b.info) { _ in open(b) }
                            .frame(width: min(cellWidth, 150))
                    }
                    NavigationLink {
                        BadgesView()
                    } label: {
                        VStack(spacing: Space.g2) {
                            Image(systemName: "square.grid.2x2.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(Sprint.muted)
                                .frame(width: 64, height: 64)
                                .background(Sprint.s2, in: .circle)
                            Text("All \(badges.count)")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Sprint.muted)
                                .lineLimit(2, reservesSpace: true)
                        }
                        .padding(.vertical, Space.g1)
                        .frame(width: min(cellWidth, 150))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("See all \(badges.count) badges")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, Space.g3)
            }
            .scrollIndicators(.hidden)
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("badgeRow")
    }
}

// MARK: - Monthly recap

/// The latest whole month as a board: its lead number, how it moved
/// against the month before (green when up), and its weekly volume as
/// small bars. Opens the recap.
struct MonthRecapBoard: View {
    let month: MonthRecap

    private var change: Int { month.score == nil ? month.workoutsChange : (month.scoreChange ?? 0) }

    var body: some View {
        let peak = max(1, month.volumeBars.max() ?? 1)
        VStack(spacing: 0) {
            BoardHeader {
                Text("\(month.name) recap").boardTag()
            } trailing: {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
            }
            HStack(alignment: .bottom, spacing: Space.g4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(month.heroValue)")
                        .bigNumber(52, .black)
                        .lineLimit(1)
                    Text(month.heroLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.6)
                        .textCase(.uppercase)
                        .foregroundStyle(Sprint.muted)
                    Text(change > 0 ? "▲ \(month.heroLine)" : month.heroLine)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(change > 0 ? Sprint.done : Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(month.volumeBars.indices, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Color.white.opacity(i == month.volumeBars.count - 1 ? 0.9 : 0.26))
                            .frame(width: 7, height: 8 + 40 * CGFloat(month.volumeBars[i] / peak))
                    }
                }
                .frame(height: 48, alignment: .bottom)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            }
            .padding(14)
        }
        .boardCard()
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Monthly recap, \(month.name). \(month.heroLabel) \(month.heroValue). \(month.heroLine).")
    }
}
