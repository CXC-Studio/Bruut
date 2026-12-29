import SwiftUI

// The lifts on Home's card (build 32): a named row each, today's weight
// against the last time the lift was done. The same rows read a day to do,
// a workout under way, a day done and a rest day's next workout. What a row
// says and how many show are worked out here, apart from the drawing, so
// the rules can be tested.

// MARK: - The rules

/// How many of a day's lifts the card lists. It has six places: up to six
/// lifts take one each, and from seven the last place is a row that opens
/// the rest, so Start stands in one place however long the day is.
nonisolated enum HomeLiftFold {
    static let places = 6
    /// A rest day lists this many of the next workout's lifts.
    static let restRows = 3

    /// How many lifts are listed, and how many wait behind the last row.
    static func fold(count: Int, open: Bool) -> (shown: Int, hidden: Int) {
        guard folds(count: count), !open else { return (count, 0) }
        return (places - 1, count - (places - 1))
    }

    /// Whether the day is too long to list (and so, open, can be folded).
    static func folds(count: Int) -> Bool { count > places }

    /// "2 more lifts". Never one: a seventh lift hides two.
    static func words(hidden: Int) -> String { "\(hidden) more lifts" }

    static let fewer = "Fewer lifts"
}

/// What a row says beside the lift's name.
enum HomeRowWords {
    /// Under the weight: "last 160" for a weight that changed, "same" for
    /// one that held, "beat 225 × 5" for a record. Nil the first time a lift
    /// is done, or with nothing to compare.
    static func second(_ row: HomeLiftLine) -> String? {
        if row.best, !row.beat.isEmpty { return "beat " + row.beat }
        switch row.change {
        case .up, .down: return row.last.map { "last " + $0 }
        case .same: return "same"
        case .first, .none: return nil
        }
    }

    /// The chip beside the weight: gold for a record, green for a weight
    /// that went up, none for one that held or came down.
    static func chip(_ row: HomeLiftLine) -> BruutChip.Kind? {
        if row.best { return .best }
        guard row.change == .up, let up = row.up else { return nil }
        return .up(up)
    }

    /// The row as VoiceOver reads it: "Bench Press, 3 × 5, 165 lb, up 5
    /// from 160".
    static func spoken(_ row: HomeLiftLine) -> String {
        var parts = [HomeLiftName.shown(row.name), row.detail]
        if !row.value.isEmpty, row.value != "–" {
            parts.append(row.value + (row.unit.map { " " + $0 } ?? ""))
        }
        if row.best {
            parts.append("a new record" + (row.beat.isEmpty ? "" : ", beat " + row.beat))
        } else {
            switch row.change {
            case .up: parts.append("up \(row.up ?? "")" + (row.last.map { " from " + $0 } ?? ""))
            case .same: parts.append("same as last time")
            case .down: if let last = row.last { parts.append("last time " + last) }
            case .first, .none: break
            }
        }
        if row.done { parts.append("done") }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// What Home's card draws round its rows.
enum HomeCardRules {
    /// The coach's line (and Why) stands over the lifts of a day that Start
    /// opens. The small iPhone has no room for it, and a day to come, done
    /// or under way has its own words.
    static func showsCoach(_ card: HomeCardModel, small: Bool) -> Bool {
        guard case .start = card.key else { return false }
        return card.hasCoach && !card.lifts.isEmpty && !small
    }

    /// Another day's card with Train's key for it: Train now on the next
    /// program day once today is settled, View program on a later one, and
    /// neither while a workout is under way or stopped. Today's card, and a
    /// day trained or gone, keeps its own.
    static func keyed(_ card: HomeCardModel, day: HomeRowDay, quiet: Bool, active: Bool) -> HomeCardModel {
        guard !day.isToday else { return card }
        var out = card
        switch TrnTabRules.key(day: day, card: card, quiet: quiet, active: active, waves: false) {
        case .trainNow: out.key = .trainNow
        case .program: out.key = .program
        case .none, .start, .resume, .anyway, .view, .review: break
        }
        return out
    }

    /// The space over the card's key.
    static func overKey(_ card: HomeCardModel, _ grid: HomeGrid) -> CGFloat {
        // The rows of a day with no program keep half that space themselves.
        if card.free { return grid.block / 2 }
        if case .resume = card.key { return grid.block }
        return card.lifts.isEmpty ? grid.block : grid.foot
    }
}

// MARK: - The list

/// The day's lifts, a row each with a hairline between.
struct HomeLiftRows: View {
    let rows: [HomeLiftLine]
    let m: BruutMetrics
    let grid: HomeGrid
    /// Every lift, however many: the list inside Exercises, which is folded
    /// already.
    var all = false
    @Environment(\.dynamicTypeSize) private var type
    /// A long day's other lifts, opened in place.
    @State private var open = false

    var body: some View {
        let fold = HomeLiftFold.fold(count: rows.count, open: all || open)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.prefix(fold.shown))) { row in
                HomeLiftFace(row: row, m: m, height: grid.row)
                    .overlay(alignment: .top) { if row.id > 0 { hairline } }
            }
            if fold.hidden > 0 {
                turn(HomeLiftFold.words(hidden: fold.hidden), opens: true, hint: "Shows them here", id: "homeLiftsMore")
            } else if open, HomeLiftFold.folds(count: rows.count) {
                turn(HomeLiftFold.fewer, opens: false, hint: "Folds the list", id: "homeLiftsFewer")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The row that opens the rest in place, or folds them again.
    private func turn(_ words: String, opens: Bool, hint: String, id: String) -> some View {
        Button {
            Feel.selection()
            open = opens
        } label: {
            HStack(spacing: 0) {
                Color.clear.frame(width: m.textColumn, height: 1)
                Text(words)
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.grey1)
                Spacer(minLength: 4)
                BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey2)
                    .rotationEffect(.degrees(opens ? 90 : -90))
            }
            .frame(minHeight: grid.row)
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .overlay(alignment: .top) { hairline }
        .accessibilityLabel(words)
        .accessibilityHint(hint)
        .accessibilityIdentifier(id)
    }

    private var hairline: some View {
        Rectangle()
            .fill(BruutColor.hair)
            .frame(height: 1)
            .padding(.leading, m.textColumn)
            .accessibilityHidden(true)
    }
}

/// One lift: its figure, its name over its sets, and at the right today's
/// weight over what it was last time. At the accessibility sizes the weight
/// and its line go under the sets.
struct HomeLiftFace: View {
    let row: HomeLiftLine
    let m: BruutMetrics
    let height: CGFloat
    @Environment(\.dynamicTypeSize) private var type

    /// The weight's size, before Dynamic Type.
    private static let number: CGFloat = 20

    private var large: Bool { type.isAccessibilitySize }
    /// A weight that held is quieter than one that changed.
    private var held: Bool { row.change == .same && !row.best }

    var body: some View {
        HStack(alignment: large ? .top : .center, spacing: 0) {
            BruutLiftIcon(key: row.icon, size: m.rowIcon, color: row.quiet || held ? BruutColor.grey2 : BruutColor.text)
                .frame(width: m.textColumn, alignment: .leading)
                .accessibilityHidden(true)
            if large {
                VStack(alignment: .leading, spacing: 4) {
                    name
                    detail
                    weight
                    second
                }
                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        name
                        Spacer(minLength: 8)
                        weight
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        detail
                        Spacer(minLength: 8)
                        second
                    }
                }
            }
        }
        .padding(.vertical, large ? 8 : 3)
        .frame(minHeight: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeRowWords.spoken(row))
        .accessibilityIdentifier("homeLift-\(row.id)")
    }

    /// Lines for a name or its sets: more at the accessibility sizes, and a
    /// second where larger type no longer fits one.
    private var lines: Int { large ? 3 : (type > .large ? 2 : 1) }

    private var name: some View {
        LiftNameText(row.name)
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(row.quiet ? BruutColor.grey1 : BruutColor.text)
            .lineLimit(lines)
            .minimumScaleFactor(0.8)
    }

    private var detail: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if row.done {
                BruutGlyphView(glyph: .check, size: 10, color: BruutColor.green)
                    .alignmentGuide(.firstTextBaseline) { d in d[.bottom] }
            }
            Text(row.detail)
                .font(BruutFont.text(13, row.bright ? .semibold : .medium, type))
                .foregroundStyle(row.bright ? BruutColor.text : BruutColor.grey2)
                .monospacedDigit()
                .lineLimit(lines)
                .minimumScaleFactor(0.8)
        }
    }

    @ViewBuilder
    private var weight: some View {
        let chip = HomeRowWords.chip(row)
        if chip != nil || !row.value.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let chip {
                    // Its middle on the middle of the digits.
                    BruutChip(kind: chip)
                        .alignmentGuide(.firstTextBaseline) { d in
                            d[VerticalAlignment.center] + BruutFont.wideSize(Self.number, type) * 0.35
                        }
                }
                if !row.value.isEmpty {
                    BruutNumber(value: row.value, unit: row.unit, size: Self.number, color: ink)
                        .homeInk(HomeInk.value, size: Self.number, type)
                }
            }
            .layoutPriority(1)
        }
    }

    private var ink: Color {
        if row.best { return BruutColor.gold }
        return row.quiet || held ? BruutColor.grey1 : BruutColor.text
    }

    /// Under the weight: the last time, or the set dots of the lift under
    /// way.
    @ViewBuilder
    private var second: some View {
        if !row.dots.isEmpty {
            HomeSetDots(done: row.dots)
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] + 2 }
        } else if let words = HomeRowWords.second(row) {
            Text(words)
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(row.best ? BruutColor.grey1 : BruutColor.grey2)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
        }
    }
}
