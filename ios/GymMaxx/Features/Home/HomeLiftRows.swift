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
    /// Under the weight: last time's best set, "last 160 × 5"; "same" when
    /// today's is that set again, weight and reps both; "beat 225 × 5" for a
    /// record; "first time" for a lift with nothing earlier. Nil with nothing
    /// to compare: body weight, a band, a machine's help.
    static func second(_ row: HomeLiftLine) -> String? {
        if row.best, !row.beat.isEmpty { return "beat " + row.beat }
        switch row.change {
        case .first: return "first time"
        case .same: return "same"
        default: return last(row).map { "last " + $0 }
        }
    }

    /// Last time's best set: "160 × 5".
    private static func last(_ row: HomeLiftLine) -> String? {
        guard row.change.compares, let weight = row.last else { return nil }
        return weight + (row.lastReps.map { " × " + $0 } ?? "")
    }

    /// The chip beside the weight: gold for a record, green for a lift that
    /// went up ("+5", "+1 rep"), none for one that held or came down.
    static func chip(_ row: HomeLiftLine) -> HomeRowChip.Kind? {
        if row.best { return .best }
        guard row.change.wentUp, let up = row.up else { return nil }
        return .up("+" + up)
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
            // Its own words, not the chip's and the second line's: "up 5
            // from 160", "up 1 rep from 8".
            switch row.change {
            case .up: parts.append("up \(row.up ?? "")" + (row.last.map { " from " + $0 } ?? ""))
            case .reps: parts.append("up \(row.up ?? "")" + (row.lastReps.map { " from " + $0 } ?? ""))
            case .same: parts.append("same as last time")
            case .sameWeight: parts.append("same weight" + (last(row).map { ", last time " + $0 } ?? ""))
            case .down: if let last = last(row) { parts.append("last time " + last) }
            case .first: parts.append("first time")
            case .none: break
            }
        }
        if row.done { parts.append("done") }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// The coach's line over a day to do. It says why the day is what it is and
/// leaves the weights to the rows, so it never names one.
enum HomeCoachWords {
    struct Line: Equatable {
        let words: String
        /// The engine's caution, which may take two lines.
        var warns = false
    }

    static let lighterWeek = "Lighter week. Keep sets easy."
    static let sameWeights = "Same weights as last time."
    /// The first workout of all. Its first row says how to pick a weight
    /// (`firstPick`), and there is no Why.
    static let firstWorkout = "Your first workout. Start light."
    static let firstPick = "Pick a weight you could lift 15 times"
    /// The longest of the coach's own lines that fits one line beside Why.
    static let longest = lighterWeek.count
    /// The longest caution that fits two.
    static let longestWarning = 52

    /// `warning` is the engine's first caution of the day and always wins.
    /// Then a lighter week, then what goes up, then a day where every lift
    /// that can be compared held. Nil when none of them is true: a day where
    /// something only came down, or nothing can be compared.
    static func line(_ lifts: [HomeLiftLine], warning: String?, lighterWeek: Bool) -> Line? {
        if let warning, !warning.isEmpty { return Line(words: brief(warning), warns: true) }
        if lighterWeek { return Line(words: Self.lighterWeek) }
        let up = lifts.filter(\.change.wentUp)
        if let only = up.first, up.count == 1 {
            return Line(words: goesUp(only.name, among: lifts.map(\.name)))
        }
        if up.count > 1 { return Line(words: "\(up.count) lifts go up today.") }
        let known = lifts.filter { $0.change.compares || $0.change == .first }
        guard !known.isEmpty, known.allSatisfy(\.change.held) else { return nil }
        return Line(words: sameWeights)
    }

    /// "Bench goes up today.": the first of its names that fits the line and
    /// can't be taken for another lift of the day, or "1 lift goes up today."
    static func goesUp(_ name: String, among names: [String]) -> String {
        let others = names.filter { $0 != name }.map { HomeLiftName.shown($0).lowercased() }
        for form in forms(name) where !others.contains(where: { $0.contains(form.lowercased()) }) {
            // "Dips go up", "Bench Press goes up".
            let plural = form.hasSuffix("s") && !form.hasSuffix("ss")
            let words = "\(form) \(plural ? "go" : "goes") up today."
            if words.count <= longest { return words }
        }
        return "1 lift goes up today."
    }

    /// What lifters call it in a word, before the forms every screen uses.
    private static let spoken = ["Bench Press": "Bench"]

    /// A lift's names, best first. The volume sets of a lift have none of
    /// their own, and OHP is written out on Home (`HomeLiftName.shown`).
    private static func forms(_ name: String) -> [String] {
        guard !name.hasSuffix(HomeLiftName.volumeSuffix) else { return [] }
        return [spoken[name]].compactMap { $0 }
            + HomeLiftName.forms(HomeLiftName.shown(name)).filter { !$0.contains("OHP") }
    }

    /// The engine's caution as the card has room for it: its sentences in
    /// order while they fit two lines, without any that names a weight. The
    /// whole of it is in Why.
    static func brief(_ warning: String) -> String {
        var out = ""
        for part in warning.components(separatedBy: ". ") {
            var sentence = part.hasSuffix(".") ? part : part + "."
            if sentence.range(of: #"[0-9]\s?(lb|kg)\b"#, options: .regularExpression) != nil { continue }
            // "Last miss · set 1 was 4 of 5, set 2 was …": its first words.
            if sentence.count > longestWarning, let head = sentence.components(separatedBy: " · ").first {
                sentence = head.hasSuffix(".") ? head : head + "."
            }
            let next = out.isEmpty ? sentence : out + " " + sentence
            guard next.count <= longestWarning else { break }
            out = next
        }
        return out.isEmpty ? "Check today’s load before you start." : out
    }
}

/// What Home's card draws round its rows.
enum HomeCardRules {
    /// The title is red only when the card's red key opens the workout it
    /// names: Start and Resume. Start empty doesn't start "Free day", and a
    /// day done, missed, to come or at rest has no red key.
    static func titleIsRed(_ card: HomeCardModel) -> Bool {
        switch card.key {
        case .start, .resume: true
        case .none, .anyway, .see, .empty, .trainNow, .program: false
        }
    }

    /// The quiet line at the title's right, or `under` it where a longer name
    /// leaves no room: Home's own words, or for a day with no lifts the old
    /// eyebrow's. A lighter week is said there only where the coach's line
    /// doesn't say it.
    static func quiet(_ card: HomeCardModel, small: Bool, under: Bool = false, large: Bool = false) -> String {
        var words = card.lifts.isEmpty ? card.eyebrow : ""
        if !card.meta.isEmpty { words = card.meta }
        if let home = card.homeMeta, !home.isEmpty { words = home }
        guard card.lighterWeek, !(showsCoach(card, small: small, under: under, large: large) && card.coachLead == HomeCoachWords.lighterWeek) else { return words }
        return ["Lighter week", words].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The coach's own lines are one; a caution may wrap to two. A day with
    /// no lifts has the room, and larger type needs it.
    static func coachLines(_ card: HomeCardModel, _ type: DynamicTypeSize) -> Int {
        if type.isAccessibilitySize { return 6 }
        if card.lifts.isEmpty { return 3 }
        return card.coachWarns || type > .large ? 2 : 1
    }

    /// At the accessibility sizes a day's lifts are far longer than the
    /// screen, so Start stands over them, under the title.
    static func startsFirst(_ card: HomeCardModel, large: Bool) -> Bool {
        guard case .start = card.key else { return false }
        return large && !card.lifts.isEmpty
    }

    /// The key is the card's last part, so it can stand at the foot of a
    /// card the pager makes taller or shorter. Not where Start stands over
    /// the lifts, nor under way, where Exercises comes after Resume.
    static func keyAtFoot(_ card: HomeCardModel, large: Bool) -> Bool {
        if case .resume = card.key { return false }
        return !startsFirst(card, large: large)
    }

    /// The coach's line (and Why) stands over the lifts of a day that Start
    /// opens. The small iPhone has no room for it, nor has a card whose quiet
    /// line went `under` the title, nor the accessibility sizes (`large`). A
    /// day to come, done or under way has its own words.
    static func showsCoach(_ card: HomeCardModel, small: Bool, under: Bool = false, large: Bool = false) -> Bool {
        guard case .start = card.key else { return false }
        return card.hasCoach && !card.lifts.isEmpty && !small && !under && !large
    }

    /// Another day's card with its key: Train now on the next program day
    /// once today is settled, View program on a later one, and neither while
    /// a workout is under way. Today's card, and a day trained or
    /// gone, keeps its own.
    static func keyed(_ card: HomeCardModel, day: HomeRowDay, active: Bool) -> HomeCardModel {
        guard !day.isToday, !card.done, !active, let ahead = day.ahead else { return card }
        var out = card
        out.key = ahead == 0 ? .trainNow : .program
        return out
    }

    /// The space between what stands over the lifts and the first of them.
    /// None where Start or the set under way comes between, or with no lifts.
    static func overLifts(_ card: HomeCardModel, _ grid: HomeGrid, coached: Bool, large: Bool) -> CGFloat {
        if case .resume = card.key { return 0 }
        guard !card.lifts.isEmpty, !startsFirst(card, large: large) else { return 0 }
        return coached ? grid.list : grid.lead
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
    let grid: HomeGrid
    /// Every lift, however many: the list inside Exercises, which is folded
    /// already.
    var all = false
    /// The card is the one in the middle: a list opened on it folds again
    /// when it leaves.
    var front = true
    @Environment(\.dynamicTypeSize) private var type
    /// A long day's other lifts, opened in place.
    @State private var open = false

    var body: some View {
        let fold = HomeLiftFold.fold(count: rows.count, open: all || open)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.prefix(fold.shown))) { row in
                HomeLiftFace(row: row, height: grid.row)
                    .overlay(alignment: .top) { if row.id > 0 { hairline } }
            }
            if fold.hidden > 0 {
                turn(HomeLiftFold.words(hidden: fold.hidden), opens: true, hint: "Shows them here", id: "homeLiftsMore")
            } else if open, HomeLiftFold.folds(count: rows.count) {
                turn(HomeLiftFold.fewer, opens: false, hint: "Folds the list", id: "homeLiftsFewer")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: front) { _, front in if !front { open = false } }
    }

    /// The row that opens the rest in place, or folds them again.
    private func turn(_ words: String, opens: Bool, hint: String, id: String) -> some View {
        Button {
            Feel.selection()
            open = opens
        } label: {
            HStack(spacing: 0) {
                Color.clear.frame(width: HomeGrid.names, height: 1)
                Text(words)
                    .font(BruutFont.text(15, .medium, type))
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
            .padding(.leading, HomeGrid.names)
            .accessibilityHidden(true)
    }
}

/// The chip beside a weight on Home's card: "+5" or "+1 rep" in green for a
/// lift that went up, "Best" in gold for a record. 18 tall, with its plus
/// where the app's other pages draw an arrow (`BruutChip`).
struct HomeRowChip: View {
    enum Kind: Equatable {
        case up(String)
        case best
    }

    let kind: Kind
    @Environment(\.dynamicTypeSize) private var type

    static let height: CGFloat = 18

    var body: some View {
        HStack(spacing: 3) {
            switch kind {
            case .up(let words):
                Text(words)
            case .best:
                BruutMedal(size: 11)
                Text("Best")
            }
        }
        .font(BruutFont.capped(13, .bold, type))
        .monospacedDigit()
        .foregroundStyle(kind == .best ? BruutColor.gold : BruutColor.green)
        .lineLimit(1)
        .padding(.horizontal, 7)
        .frame(minHeight: Self.height)
        .background(RoundedRectangle(cornerRadius: BruutRadius.chip, style: .continuous)
            .fill(kind == .best ? BruutColor.bestChip : BruutColor.upChip))
        .fixedSize()
    }
}

/// One lift: its figure, its name over its sets, and at the right today's
/// weight over what it was last time. At the accessibility sizes the weight
/// and its line go under the sets.
struct HomeLiftFace: View {
    let row: HomeLiftLine
    let height: CGFloat
    @Environment(\.dynamicTypeSize) private var type

    /// The weight's size, before Dynamic Type.
    private static let number: CGFloat = 20
    /// How far the weight grows where it has a line to itself.
    private static let numberMost: CGFloat = 2

    private var large: Bool { type.isAccessibilitySize }
    /// A weight that held is quieter than one that changed.
    private var held: Bool { row.change.held && !row.best }

    /// How far down the figure stands at the accessibility sizes: its middle
    /// on the middle of the name's first line.
    static func iconDrop(factor: CGFloat) -> CGFloat {
        max(0, (15 * 1.2 * factor - HomeGrid.icon) / 2)
    }

    var body: some View {
        HStack(alignment: large ? .top : .center, spacing: 0) {
            BruutLiftIcon(key: row.icon, size: HomeGrid.icon, color: row.quiet || held ? BruutColor.grey2 : BruutColor.text)
                .frame(width: HomeGrid.names, alignment: .leading)
                .padding(.top, large ? Self.iconDrop(factor: HomeType.factor(type)) : 0)
                .accessibilityHidden(true)
            if large {
                VStack(alignment: .leading, spacing: 4) {
                    name
                    detail
                    largeWeight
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
            if large, row.detail.contains(Self.dot) {
                // A part that goes to the next line leaves its dot behind.
                ViewThatFits(in: .horizontal) {
                    sets(row.detail).lineLimit(1)
                    sets(row.detail.replacingOccurrences(of: Self.dot, with: "\n")).lineLimit(4)
                }
            } else {
                sets(row.detail)
                    .lineLimit(lines)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private static let dot = " · "

    private func sets(_ words: String) -> some View {
        Text(words)
            .font(BruutFont.text(13, row.bright ? .semibold : .medium, type))
            .foregroundStyle(row.bright ? BruutColor.text : BruutColor.grey2)
            .monospacedDigit()
    }

    @ViewBuilder
    private var weight: some View {
        let chip = HomeRowWords.chip(row)
        if chip != nil || !row.value.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let chip { chipFace(chip, most: 1.6) }
                if !row.value.isEmpty {
                    ZStack(alignment: .trailingFirstTextBaseline) {
                        // Three digits' room, so the chips of a 60 and a 165
                        // end in one line.
                        if chip != nil { number("000").hidden() }
                        number(row.value)
                    }
                    .homeInk(HomeInk.value, size: Self.number, type)
                }
            }
            .layoutPriority(1)
        }
    }

    private func number(_ value: String) -> some View {
        BruutNumber(value: value, unit: row.unit, size: Self.number, color: ink)
    }

    /// The weight on a line of its own: it may grow to twice its size, and
    /// what goes with it stops at 1.6 times so the line holds all three.
    @ViewBuilder
    private var largeWeight: some View {
        let chip = HomeRowWords.chip(row)
        if chip != nil || !row.value.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if !row.value.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text.tight(row.value, -0.03 * Self.number)
                            .font(BruutFont.wide(Self.number, type, most: Self.numberMost))
                            .foregroundStyle(ink)
                            .homeInk(HomeInk.value, size: Self.number, type, from: row.value, most: Self.numberMost)
                        if let unit = row.unit, !unit.isEmpty {
                            Text(unit)
                                .font(BruutFont.capped(13, .semibold, type))
                                .foregroundStyle(BruutColor.grey2)
                        }
                    }
                    .lineLimit(1)
                    .fixedSize()
                }
                if let chip {
                    chipFace(chip, most: Self.numberMost)
                }
            }
        }
    }

    /// Its middle on the middle of the digits, which grow to `most`.
    private func chipFace(_ chip: HomeRowChip.Kind, most: CGFloat) -> some View {
        HomeRowChip(kind: chip)
            .alignmentGuide(.firstTextBaseline) { d in
                d[VerticalAlignment.center] + BruutFont.wideSize(Self.number, type, most: most) * 0.35
            }
    }

    private var ink: Color {
        if row.best { return BruutColor.gold }
        if row.quiet { return BruutColor.grey1 }
        return held ? BruutColor.held : BruutColor.text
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
                .lineLimit(large ? 2 : 1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
        }
    }
}
