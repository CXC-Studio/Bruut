import SwiftUI

// What is left of Home's "Lineup" card (build 29) now that its lifts are
// rows (build 32, HomeLiftRows.swift): the card's quiet line, the set a
// workout under way is on, the set dots, and the row of circles that Done's
// first receipt draws.

/// The geometry of a row of lifts as circles: spread over the width from
/// four, kept together on the left below that.
nonisolated enum HomeLineupFit {
    /// The most lifts that fit side by side.
    static let columns = 6
    /// The most space between two circles: none from four lifts, which fill
    /// the width, the first and the last on the margins; three or fewer
    /// start on the left, 40 apart.
    static func mostGap(count: Int) -> CGFloat { count >= 4 ? .infinity : 40 }
    /// The space between two circles in a row `width` wide (0 while it isn't
    /// measured yet).
    static func gap(count: Int, width: CGFloat, circle: CGFloat) -> CGFloat {
        guard width > 0, count > 1 else { return 16 }
        return min(mostGap(count: count), max(0, (width - CGFloat(count) * circle) / CGFloat(count - 1)))
    }
    /// The grey bar between a superset's two circles: 3 clear of each, up to
    /// 12 long.
    static func bar(gap: CGFloat) -> CGFloat { min(12, max(4, gap - 6)) }
    /// The middle of the space after circle `i`, from the row's left edge.
    static func between(_ i: Int, circle: CGFloat, gap: CGFloat) -> CGFloat {
        CGFloat(i + 1) * (circle + gap) - gap / 2
    }
}

/// The card's words, worked out once (pure, so the rules can be tested).
enum HomeLineupWords {
    /// U+2212, the app's minus, as it logs help.
    static let minus = "\u{2212}"

    /// The scheme for a timed hold: "3 × 40 s".
    static func holdScheme(sets: Int, seconds: Int) -> String { "\(sets) × \(seconds) s" }

    /// "Pull tomorrow · 29 min", "Push Thursday · 33 min".
    static func restMeta(name: String, when: String, minutes: Int?) -> String {
        "\(name) \(when)" + (minutes.map { " · \($0) min" } ?? "")
    }

    /// A rest day's sentence: "Next: Pull tomorrow, 29 min."
    static func restNote(name: String, when: String, minutes: Int?) -> String {
        "Next: \(name) \(when)" + (minutes.map { ", \($0) min" } ?? "") + "."
    }

    /// "5 lifts · 29 min".
    static func planMeta(lifts: Int, minutes: Int?) -> String {
        guard lifts > 0 else { return "" }
        return "\(lifts) \(lifts == 1 ? "lift" : "lifts")" + (minutes.map { " · \($0) min" } ?? "")
    }
}

/// Both setup and Home describe one actual row. A ramp can start well
/// below the heaviest weight in the exercise.
struct HomeWorkingSet {
    let name: String
    let icon: String
    /// The big number: "285", "BW", "−40", "40"; empty for a band, whose
    /// level is in the instructions.
    let big: String
    /// After it: "lb", "kg", "s"; nil for none.
    let unit: String?
    let instructions: String
    let bar: String?
    let plates: String?

    init(lift item: Lift, weight: Int, reps: Int, ordinal: Int, count: Int,
         uniformPlan: Bool = false, allOut: Bool = false) {
        let timed = item.isTimedHold
        let setText = "Set \(ordinal) of \(count)"
        let dose = timed ? "hold" : "\(reps)\(allOut ? "+" : "") \(reps == 1 && !allOut ? "rep" : "reps")"
        var text = uniformPlan && count > 1
            ? (timed ? "\(count) holds" : "\(count) sets of \(reps)")
            : "\(setText) · \(dose)"
        if item.isPair { text += " · each hand" }
        if item.equipment == .band { text += " · " + BandLevel.text(weight) }
        instructions = text
        name = item.name
        icon = BruutIcons.key(lift: item.name)
        (big, unit) = Self.load(item, weight: weight, reps: reps)
        if item.equipment == .barbell, weight > 0 {
            let load = PadLoadLine.load(lift: item, weight: weight)
            bar = "\(Units.trim(load.bar)) \(Units.current.symbol) bar"
            plates = load.exact && !load.perSide.isEmpty
                ? Plates.line(load.perSide) + " per side" : PadLoadLine.words(load)
        } else {
            bar = nil
            plates = nil
        }
    }

    /// The number a set is about: a hold's seconds, body weight, the help of
    /// an assisted lift with a minus, added weight with a plus, else the
    /// weight.
    static func load(_ lift: Lift, weight: Int, reps: Int) -> (big: String, unit: String?) {
        if lift.isTimedHold { return ("\(max(reps, 1))", "s") }
        let shown = Units.number(weight)
        let unit = Units.current.symbol
        switch lift.equipment {
        case .bodyweight: return ("BW", nil)
        case .band: return ("", nil)
        case .assisted: return weight > 0 ? (HomeLineupWords.minus + shown, unit) : ("BW", nil)
        case .weighted: return weight > 0 ? ("+" + shown, unit) : ("BW", nil)
        default: return weight > 0 ? (shown, unit) : ("–", nil)
        }
    }
}

struct HomeWorkingSetRow: View {
    let set: HomeWorkingSet
    /// Home's card: where its names start, so the figure, the words and the
    /// bar's line keep the rows' columns. Nil lays it out on its own.
    var names: CGFloat? = nil
    @Environment(\.dynamicTypeSize) private var type

    private static let icon = HomeGrid.icon

    var body: some View {
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: names.map { $0 - Self.icon } ?? 12) {
                BruutLiftIcon(key: set.icon, size: Self.icon, color: BruutColor.text)
                    .accessibilityHidden(true)
                layout {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(HomeLiftName.shown(set.name))
                            .font(BruutFont.text(17, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                        Text(set.instructions)
                            .font(BruutFont.text(14, .medium, type))
                            .foregroundStyle(BruutColor.grey1)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !type.isAccessibilitySize { Spacer(minLength: 0) }
                    if !set.big.isEmpty, set.big != "–" {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text.tight(set.big, -0.8)
                                .font(BruutFont.wide(27, type))
                                .foregroundStyle(BruutColor.text)
                            if let unit = set.unit {
                                Text(unit == "s" ? "sec" : unit)
                                    .font(BruutFont.capped(14, .medium, type))
                                    .foregroundStyle(BruutColor.grey1)
                            }
                        }
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .layoutPriority(1)
                    }
                }
            }
            if let bar = set.bar, let plates = set.plates {
                layout {
                    Text(bar)
                    if !type.isAccessibilitySize { Spacer(minLength: 4) }
                    Text(plates)
                        .multilineTextAlignment(type.isAccessibilitySize ? .leading : .trailing)
                }
                .font(BruutFont.text(14, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, names ?? 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("homeFocus")
    }
}

// MARK: - The row of circles

/// A superset's bar in the row: the circle it comes after.
nonisolated struct HomeLineupJoin: LayoutValueKey {
    static let defaultValue: Int? = nil
}

/// Up to six lifts side by side (`HomeLineupFit`) and the bars that join a
/// superset, all placed from the row's own width in one pass, so a bar is
/// always in the middle of the gap it's drawn in.
nonisolated struct HomeLineupColumns: Layout {
    var circle: CGFloat

    private func cells(_ subviews: Subviews) -> [LayoutSubview] { subviews.filter { $0[HomeLineupJoin.self] == nil } }

    private func gap(_ count: Int, width: CGFloat) -> CGFloat {
        HomeLineupFit.gap(count: count, width: width, circle: circle)
    }

    /// A lift's column: a wide weight may run a little past its circle.
    private func column(gap: CGFloat) -> CGFloat { circle + max(0, gap - 4) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let cells = cells(subviews)
        let ideal = CGFloat(cells.count) * circle + 16 * CGFloat(max(0, cells.count - 1))
        let asked = proposal.width ?? ideal
        let width = asked.isFinite ? asked : ideal
        let each = ProposedViewSize(width: column(gap: gap(cells.count, width: width)), height: nil)
        return CGSize(width: width, height: cells.map { $0.sizeThatFits(each).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let cells = cells(subviews)
        let gap = gap(cells.count, width: bounds.width)
        let each = ProposedViewSize(width: column(gap: gap), height: nil)
        for (i, cell) in cells.enumerated() {
            cell.place(at: CGPoint(x: bounds.minX + circle / 2 + CGFloat(i) * (circle + gap), y: bounds.minY),
                       anchor: .top, proposal: each)
        }
        for bar in subviews {
            guard let i = bar[HomeLineupJoin.self] else { continue }
            bar.place(at: CGPoint(x: bounds.minX + HomeLineupFit.between(i, circle: circle, gap: gap),
                                  y: bounds.minY + circle / 2),
                      anchor: .center, proposal: ProposedViewSize(width: HomeLineupFit.bar(gap: gap), height: 3))
        }
    }
}

/// The lift under way, a dot a set, on Home's card: emerald done, white the next one, grey the rest.
struct HomeSetDots: View {
    let done: [Bool]

    var body: some View {
        let next = done.firstIndex(of: false)
        HStack(spacing: 4) {
            ForEach(done.indices, id: \.self) { i in
                Circle()
                    .fill(done[i] ? BruutColor.green : (i == next ? BruutColor.text : BruutColor.grey3))
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}
