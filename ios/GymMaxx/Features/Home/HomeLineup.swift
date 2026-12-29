import SwiftUI

// Home's workout card, direction F "Lineup" (build 29,
// mockups/home-firstlift/refined/notes.md; build 30, "Refined"): the day's
// lifts in one row of equal circles with their weights under them. A
// circle is quiet grey, a white ring for the next lift, solid emerald when
// done, white while previewed, and wears the medal for a record; up to six
// share the card's width, from
// seven a row that scrolls sideways with a peek and never a "+N". Under a
// hairline, the focus line: the lift in focus, its sets and plate maths,
// and its weight big. A tap on a glyph previews that lift; Start always
// starts at the next.

// MARK: - The model

/// One lift in the lineup.
nonisolated struct HomeLineupLift: Identifiable, Equatable, Sendable {
    enum Mark: Equatable, Sendable {
        /// No state: the quiet circle.
        case plain
        /// Where Start begins, or the lift under way: the white ring.
        case next
        /// Every set done: solid emerald.
        case done
        /// Done with a record in it: emerald and the medal.
        case record
    }

    let id: Int
    let name: String
    let icon: String
    /// Under the glyph: "285", "BW", "−40", "40s", "142.5"; empty for none.
    var value: String
    /// The focus line's big number: "285", "BW", "−40", "40".
    var big: String
    /// After the big number: "lb", "kg", "s"; nil for none.
    var unit: String?
    /// The focus line's words: "1 × 5 · 2×45 + 25 + 5 a side".
    var detail: String
    var mark: Mark = .plain
    /// The lift under way: its sets, done or not, drawn as dots in place
    /// of its weight. Empty otherwise.
    var dots: [Bool] = []
    /// Neighbours with the same number are a superset: a short bar joins them.
    var pair: Int? = nil
    /// A planned lift's sets ("1 × 5"), which start `detail`. The focus
    /// line puts them beside the name; empty for a lift under way or done.
    var scheme = ""

    /// The focus line's name and the line under it: "Deadlift · 1 × 5"
    /// over "2×45 + 25 + 5 a side". The sets hold together when the name
    /// needs a second line. A detail that isn't the plan's own (a lift
    /// under way, day one's "Start light") stays whole under the name.
    var focusWords: (name: String, detail: String) {
        guard !scheme.isEmpty, detail.hasPrefix(scheme) else { return (HomeLiftName.shown(name), detail) }
        let sets = scheme.replacingOccurrences(of: " ", with: "\u{A0}")
        var rest = String(detail.dropFirst(scheme.count))
        if rest.hasPrefix(" · ") { rest = String(rest.dropFirst(3)) }
        return ("\(HomeLiftName.shown(name))\u{A0}· \(sets)", rest)
    }

    var isDone: Bool { mark == .done || mark == .record }

    /// What VoiceOver reads for the glyph.
    var spoken: String {
        var parts = [HomeLiftName.shown(name)]
        if !value.isEmpty { parts.append(value + (unit.map { $0 == "s" ? " seconds" : " " + $0 } ?? "")) }
        switch mark {
        case .plain: break
        case .next: parts.append(dots.isEmpty ? "next" : "under way")
        case .done: parts.append("done")
        case .record: parts.append("done, a new record")
        }
        return parts.joined(separator: ", ")
    }
}

/// The lineup's geometry: circles spread over the card's width up to six, a
/// scrolling row from seven (notes §2 and §8).
nonisolated enum HomeLineupFit {
    /// The most lifts that fit side by side.
    static let columns = 6
    /// Every lift's circle: 50 pt, 44 from six lifts or on the small iPhone.
    static func circle(count: Int, small: Bool) -> CGFloat { small || count >= columns ? 44 : 50 }
    /// The glyph inside it: 26 pt, 24 in the smaller circle.
    static func glyph(circle: CGFloat) -> CGFloat { circle < 50 ? 24 : 26 }
    /// The most space between two circles: none from four lifts, which fill
    /// the width, the first and the last on the card's margins; three or
    /// fewer start on the left, 40 apart.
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
    /// From seven lifts the row scrolls.
    static func scrolls(_ count: Int) -> Bool { count > columns }
    /// From one scrolling circle to the next: the sixth is cut in half at
    /// the edge, so there is obviously more.
    static func column(width: CGFloat, circle: CGFloat) -> CGFloat {
        guard width > 0 else { return 58 }
        return max(circle + 4, (width - circle / 2) / 5)
    }

    /// The weights' type size before Dynamic Type. Six columns are 54 pt
    /// each, five 66: there the numbers stop growing at 1.3 times, where
    /// "140" is 44 pt wide, so neighbours stay apart. The focus line under
    /// them has the weight at its full size.
    static func valueSize(count: Int, _ type: DynamicTypeSize) -> CGFloat {
        let base: CGFloat = 15
        let grown = min(HomeType.factor(type), 1.6)
        guard count >= columns - 1, grown > 1.3 else { return base }
        return base * 1.3 / grown
    }
}

/// The lineup's words, worked out once (pure, so the rules can be tested).
enum HomeLineupWords {
    /// U+2212, the app's minus, as it logs help.
    static let minus = "\u{2212}"

    /// "Single-Arm DB Row": per arm; other pairs per hand.
    static func each(_ name: String) -> String {
        name.lowercased().hasPrefix("single") ? "each arm" : "each hand"
    }

    /// The plates on each side, equal ones counted: "2×45 + 25 + 5 a side",
    /// or "just the bar". "a side" never wraps away from the last plate.
    static func plates(_ perSide: [Double]) -> String {
        guard !perSide.isEmpty else { return "just the bar" }
        var runs: [(plate: Double, count: Int)] = []
        for plate in perSide {
            if let last = runs.last, last.plate == plate {
                runs[runs.count - 1].count += 1
            } else {
                runs.append((plate: plate, count: 1))
            }
        }
        let words = runs.map { run in (run.count > 1 ? "\(run.count)×" : "") + Units.trim(run.plate) }
        return words.joined(separator: " + ") + "\u{A0}a\u{A0}side"
    }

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

/// Builds the lineup from a workout's items, a workout under way or a day
/// done.
enum HomeLineupBuild {
    /// One planned lift: its weight under the glyph and its focus line.
    static func lift(_ id: Int, lift: Lift, sets: Int, reps: Int, top: Int, scheme: String) -> HomeLineupLift {
        var out = planned(id, lift: lift, sets: sets, reps: reps, top: top, scheme: scheme)
        out.scheme = lift.isTimedHold
            ? HomeLineupWords.holdScheme(sets: sets, seconds: max(reps, 1)) : scheme
        return out
    }

    private static func planned(_ id: Int, lift: Lift, sets: Int, reps: Int, top: Int, scheme: String) -> HomeLineupLift {
        let icon = BruutIcons.key(lift: lift.name)
        let timed = lift.isTimedHold
        if timed {
            let seconds = max(reps, 1)
            return HomeLineupLift(id: id, name: lift.name, icon: icon, value: "\(seconds)s", big: "\(seconds)", unit: "s",
                                  detail: HomeLineupWords.holdScheme(sets: sets, seconds: seconds) + " · hold")
        }
        let unit = Units.current.symbol
        switch lift.equipment {
        case .bodyweight:
            return HomeLineupLift(id: id, name: lift.name, icon: icon, value: "BW", big: "BW", unit: nil,
                                  detail: scheme + " · bodyweight")
        case .band:
            // A band is a level, never a weight: "Band" under the glyph.
            return HomeLineupLift(id: id, name: lift.name, icon: icon, value: "Band", big: "", unit: nil,
                                  detail: scheme + " · " + BandLevel.text(top))
        case .assisted:
            guard top > 0 else {
                return HomeLineupLift(id: id, name: lift.name, icon: icon, value: "BW", big: "BW", unit: nil,
                                      detail: scheme + " · bodyweight")
            }
            let n = Units.number(top)
            return HomeLineupLift(id: id, name: lift.name, icon: icon, value: HomeLineupWords.minus + n,
                                  big: HomeLineupWords.minus + n, unit: unit, detail: "\(scheme) · \(n) \(unit) of help")
        case .weighted:
            guard top > 0 else {
                return HomeLineupLift(id: id, name: lift.name, icon: icon, value: "BW", big: "BW", unit: nil,
                                      detail: scheme + " · bodyweight")
            }
            let n = Units.number(top)
            return HomeLineupLift(id: id, name: lift.name, icon: icon, value: "+" + n, big: "+" + n, unit: unit,
                                  detail: scheme + " · added weight")
        default:
            guard top > 0 else {
                return HomeLineupLift(id: id, name: lift.name, icon: icon, value: "–", big: "–", unit: nil, detail: scheme)
            }
            let n = Units.number(top)
            var detail = scheme
            if lift.equipment == .barbell {
                let bar = LiftBars.bar(for: lift)
                let load = PlateLoad(target: Units.value(top), bar: bar.weight, plates: Loading.plates)
                detail += " · " + HomeLineupWords.plates(load.perSide)
            } else if lift.equipment == .dumbbell || lift.equipment == .kettlebell {
                detail += " · " + HomeLineupWords.each(lift.name)
            }
            return HomeLineupLift(id: id, name: lift.name, icon: icon, value: n, big: n, unit: unit, detail: detail)
        }
    }

    /// A workout to do: the first lift ringed (`next`), or none ringed for
    /// a day that isn't today.
    static func plan(_ w: TodayWorkout, ringFirst: Bool) -> [HomeLineupLift] {
        var out = w.items.enumerated().map { i, item in
            let reps = item.topRow?.reps ?? item.lift.reps
            return lift(i, lift: item.lift, sets: item.sets.count, reps: reps, top: item.top, scheme: item.scheme)
        }
        markPairs(&out, ids: w.items.map(\.lift.id), pairs: w.pairs)
        if ringFirst, !out.isEmpty { out[0].mark = .next }
        return out
    }

    /// Supersets: each pair's two lifts share a number when they sit side
    /// by side.
    static func markPairs(_ lifts: inout [HomeLineupLift], ids: [String], pairs: [String: String]) {
        guard !pairs.isEmpty, ids.count == lifts.count else { return }
        var group = 0
        for (i, id) in ids.enumerated() where i + 1 < ids.count {
            if pairs[id] == ids[i + 1] {
                group += 1
                lifts[i].pair = group
                lifts[i + 1].pair = group
            }
        }
    }

    /// The workout under way: done lifts emerald, the current one ringed
    /// with its set dots and "Set 2 of 3 · 8 reps".
    static func live(_ session: WorkoutSession) -> (lifts: [HomeLineupLift], focus: Int?) {
        let next = session.upNext
        var focus: Int?
        var out: [HomeLineupLift] = session.lifts.enumerated().map { i, lift in
            let entries = session.sets[lift.id] ?? []
            let done = !entries.isEmpty && entries.allSatisfy(\.done)
            let open = next?.liftIndex == i ? (next?.set ?? 0)
                : entries.firstIndex { !$0.done } ?? max(0, entries.count - 1)
            let reps = entries.indices.contains(open) ? entries[open].reps : lift.reps
            let weight = entries.indices.contains(open) ? entries[open].weight : (entries.map(\.weight).max() ?? lift.today)
            var l = Self.lift(i, lift: lift, sets: max(entries.count, lift.sets), reps: reps, top: weight,
                              scheme: "\(max(entries.count, lift.sets)) × \(reps)")
            if done { l.mark = .done }
            if next?.liftIndex == i, !done {
                l.mark = .next
                l.dots = entries.map(\.done)
                if !entries.isEmpty {
                    let timed = lift.isTimedHold
                    l.detail = "Set \(min(open + 1, entries.count)) of \(entries.count) · \(reps) \(timed ? "s" : (reps == 1 ? "rep" : "reps"))"
                }
                focus = i
            }
            return l
        }
        markPairs(&out, ids: session.lifts.map(\.id), pairs: session.pairs)
        return (out, focus)
    }

    /// A day done: every lift emerald, the medal on a record.
    static func done(_ lifts: [TrainDoneLift]) -> [HomeLineupLift] {
        lifts.enumerated().map { i, l in
            let special = l.equipment == Equipment.assisted.rawValue || l.equipment == Equipment.weighted.rawValue
            let assisted = l.equipment == Equipment.assisted.rawValue
            let n = Units.number(l.weight)
            let value: String
            let unit: String?
            if l.weight > 0 {
                value = assisted ? HomeLineupWords.minus + n : (special ? "+" + n : n)
                unit = Units.current.symbol
            } else {
                value = "BW"
                unit = nil
            }
            let reps = FullBodyRules.timedLifts.contains(l.name) ? "\(l.reps) sec" : l.reps == 1 ? "1 rep" : "\(l.reps) reps"
            return HomeLineupLift(id: i, name: l.name, icon: BruutIcons.key(lift: l.name), value: value, big: value,
                                  unit: unit, detail: l.weight > 0 ? l.scheme : "\(l.scheme) · \(reps)",
                                  mark: l.record ? .record : .done)
        }
    }
}

/// Both setup and Home describe one actual row. A ramp can start well
/// below the heaviest weight in the exercise.
struct HomeWorkingSet {
    let lift: HomeLineupLift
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
        lift = HomeLineupBuild.lift(0, lift: item, sets: count, reps: reps, top: weight, scheme: text)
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
}

struct HomeWorkingSetRow: View {
    let set: HomeWorkingSet
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let lift = set.lift
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                BruutLiftIcon(key: lift.icon, size: 26, color: BruutColor.text)
                    .accessibilityHidden(true)
                layout {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(HomeLiftName.shown(lift.name))
                            .font(BruutFont.text(17, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                        Text(set.instructions)
                            .font(BruutFont.text(14, .medium, type))
                            .foregroundStyle(BruutColor.grey1)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !type.isAccessibilitySize { Spacer(minLength: 0) }
                    if !lift.big.isEmpty, lift.big != "–" {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text.tight(lift.big, -0.8)
                                .font(BruutFont.wide(27, type))
                                .foregroundStyle(BruutColor.text)
                            if let unit = lift.unit {
                                Text(unit == "s" ? "sec" : unit)
                                    .font(BruutFont.text(14, .medium, type))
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
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("homeFocus")
    }
}

// MARK: - The lineup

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

/// The row of glyphs.
struct HomeLineup: View {
    let lifts: [HomeLineupLift]
    /// The lift being read in the focus line by a tap, if any.
    let preview: Int?
    let small: Bool
    /// From a circle to its weight.
    var value: CGFloat = HomeGrid.tall.value
    var tap: (Int) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    /// The scrolling row's width.
    @State private var width: CGFloat = 0

    var body: some View {
        let scrolls = HomeLineupFit.scrolls(lifts.count)
        let circle = HomeLineupFit.circle(count: lifts.count, small: small)
        Group {
            if scrolls {
                let gap = HomeLineupFit.column(width: width, circle: circle) - circle
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: gap) {
                            ForEach(lifts) { lift in
                                cell(lift, circle: circle, column: circle + max(0, gap - 4))
                                    // A superset: a short grey bar to its partner.
                                    .overlay(alignment: .topTrailing) {
                                        if joined(lift) {
                                            let bar = HomeLineupFit.bar(gap: gap)
                                            joinBar.frame(width: bar)
                                                .offset(x: (gap + bar) / 2, y: (circle - 3) / 2)
                                        }
                                    }
                                    .id(lift.id)
                            }
                        }
                        .scrollTargetLayout()
                        .padding(.top, Self.overhang)
                    }
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.viewAligned)
                    .contentMargins(.leading, Self.overhang, for: .scrollContent)
                    // The first circle stands on the margin, and the row
                    // still has room for a medal or a wide weight past it.
                    .padding(.leading, -Self.overhang)
                    .padding(.top, -Self.overhang)
                    .onAppear { follow(proxy, animated: false) }
                    .onChange(of: activeIndex) { _, _ in follow(proxy, animated: true) }
                    .onChange(of: preview) { _, new in
                        guard let new else { return }
                        // A cut-off glyph scrolls fully in before it fills.
                        withAnimation(BruutSpring.pick(BruutSpring.page, reduceMotion: reduceMotion)) {
                            proxy.scrollTo(new)
                        }
                    }
                }
            } else {
                HomeLineupColumns(circle: circle) {
                    ForEach(lifts) { lift in cell(lift, circle: circle, column: nil) }
                    ForEach(Array(lifts.enumerated()).filter { joined($0.element) }, id: \.element.id) { i, _ in
                        joinBar.layoutValue(key: HomeLineupJoin.self, value: i)
                    }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("homeLineup")
    }

    /// How far a scrolling row draws past its left and top edges.
    private static let overhang: CGFloat = 8

    /// The lift under way, or the next one.
    private var activeIndex: Int? { lifts.firstIndex { $0.mark == .next } }

    /// Long days keep the active lift in view, about a third in.
    private func follow(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let i = activeIndex, i > 0 else { return }
        let move = { proxy.scrollTo(lifts[i].id, anchor: UnitPoint(x: 0.3, y: 0.5)) }
        if animated, let a = BruutSpring.pick(BruutSpring.page, reduceMotion: reduceMotion) {
            withAnimation(a, move)
        } else {
            move()
        }
    }

    /// The lift after this one is its superset partner.
    private func joined(_ lift: HomeLineupLift) -> Bool {
        guard lift.pair != nil, let i = lifts.firstIndex(where: { $0.id == lift.id }), i + 1 < lifts.count else { return false }
        return lifts[i + 1].pair == lift.pair
    }

    private var joinBar: some View {
        Capsule().fill(BruutColor.grey3)
            .frame(height: 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// `column` is the room a weight has in the scrolling row; nil takes
    /// all that `HomeLineupColumns` gives it.
    private func cell(_ lift: HomeLineupLift, circle: CGFloat, column: CGFloat?) -> some View {
        Button { tap(lift.id) } label: {
            // No weights to show (day one, a rest day): no blank row.
            let valued = lifts.contains { !$0.value.isEmpty || !$0.dots.isEmpty }
            VStack(spacing: value) {
                HomeLineupGlyph(lift: lift, previewed: preview == lift.id, circle: circle,
                                glyph: HomeLineupFit.glyph(circle: circle))
                    .frame(width: circle, height: circle)
                if valued {
                    // A wide weight may run a little past its circle.
                    under(lift)
                        .frame(width: column)
                        .frame(minHeight: 12)
                }
            }
            .frame(width: column == nil ? nil : circle)
            .frame(maxWidth: column == nil ? .infinity : nil)
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lift.spoken)
        .accessibilityHint(preview == lift.id ? "Shows the next lift again" : "Shows this lift")
        .accessibilityAddTraits(preview == lift.id ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("homeLift-\(lift.id)")
    }

    /// The weight under the glyph, or the set dots for the lift under way.
    @ViewBuilder
    private func under(_ lift: HomeLineupLift) -> some View {
        if !lift.dots.isEmpty {
            HomeSetDots(done: lift.dots)
        } else {
            let size = HomeLineupFit.valueSize(count: lifts.count, type)
            Text(lift.value)
                .font(BruutFont.wide(size, type))
                .tracking(-0.02 * 15)
                .foregroundStyle(lift.mark == .plain ? BruutColor.grey1 : BruutColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: lift.value)
                .homeInk(HomeInk.value, size: size, type)
        }
    }
}

/// The lift under way, a dot a set, on Home's and Train's cards: emerald
/// done, white the next one, grey the rest.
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

/// One glyph and its circle, every circle the same size: quiet grey to do,
/// a ring that draws in for the next, emerald with a beat when the lift is
/// done, white while it's previewed, and the medal on a record.
struct HomeLineupGlyph: View {
    let lift: HomeLineupLift
    let previewed: Bool
    let circle: CGFloat
    let glyph: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The 0.88 → 1 beat as the emerald lands.
    @State private var beat: CGFloat = 1

    private var fill: Color {
        if previewed { return BruutColor.text }
        if lift.isDone { return BruutColor.green }
        return lift.mark == .next ? .clear : BruutColor.heroKey
    }

    private var ink: Color {
        if previewed { return BruutColor.ink }
        if lift.isDone { return BruutColor.onGreen }
        return lift.mark == .next ? BruutColor.text : BruutColor.grey1
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(fill)
                .scaleEffect(beat)
                .animation(BruutSpring.pick(BruutSpring.confirm, reduceMotion: reduceMotion), value: lift.mark)
                .animation(BruutSpring.pick(BruutSpring.press, reduceMotion: reduceMotion), value: previewed)
            // The next lift's ring draws in from the top.
            Circle()
                .trim(from: 0, to: lift.mark == .next ? 1 : 0)
                .stroke(BruutColor.text, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(1)
                .animation(BruutSpring.pick(BruutSpring.settle.delay(0.12), reduceMotion: reduceMotion),
                           value: lift.mark == .next)
            BruutLiftIcon(key: lift.icon, size: glyph, color: ink, centred: true)
                .frame(width: glyph, height: glyph)
                .animation(BruutSpring.pick(BruutSpring.confirm, reduceMotion: reduceMotion), value: ink)
        }
        .overlay(alignment: .topTrailing) {
            if lift.mark == .record {
                BruutHangingMedal(size: 18, id: "lineup-\(lift.id)")
                    .offset(x: 2, y: -6)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: lift.isDone) { _, done in
            guard done, !reduceMotion, !Motion.uiTesting else { return }
            beat = 0.88
            withAnimation(BruutSpring.confirm) { beat = 1 }
        }
    }
}

// MARK: - The focus line

/// The lift in focus under the hairline: its name (two lines at most), its
/// sets and plate maths, and its weight big, rolling to a new number. A
/// superset reads both lifts. At the accessibility sizes the weight takes
/// its own line.
struct HomeFocusLine: View {
    let lift: HomeLineupLift
    /// A superset partner, read with it.
    var partner: HomeLineupLift? = nil
    /// The medal and "New record" under the name (a day done).
    var record = false
    /// The done card's name reads "Deadlift × 5".
    var title: String? = nil
    let small: Bool
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var name: String {
        if let title { return title }
        let first = HomeLiftName.shown(lift.name)
        if let partner { return "\(first) + \(HomeLiftName.shown(partner.name))" }
        return first
    }

    /// The words as drawn: a planned lift's sets sit beside its name.
    private var shown: (name: String, detail: String) {
        title == nil && partner == nil && !record ? lift.focusWords : (name, detail)
    }

    private var detail: String {
        guard let partner else { return lift.detail }
        let first = lift.detail.split(separator: "·").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? lift.detail
        let reps = partner.detail.split(separator: "×").dropFirst().first?
            .split(separator: "·").first.map { $0.trimmingCharacters(in: .whitespaces) }
        return "Superset · " + first + (reps.map { " + " + $0 } ?? "")
    }

    private var big: String {
        guard let partner else { return lift.big }
        return "\(lift.big) + \(partner.big)"
    }

    private var unit: String? { lift.unit ?? partner?.unit }

    /// The number's size. A superset shows two side by side, so they are
    /// smaller and leave the names their room.
    private var bigSize: CGFloat {
        if partner != nil { return small ? 22 : 26 }
        return small ? 38 : 44
    }

    var body: some View {
        let large = type.isAccessibilitySize
        let words = shown
        // The number stands on the last line of the words beside it.
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 0) {
                nameLine(words.name, large: large)
                    .frame(minHeight: 24)
                if record {
                    HStack(spacing: 4) {
                        BruutMedal(size: 13)
                        Text("New record")
                    }
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.gold)
                    .lineLimit(1)
                    .frame(minHeight: 20)
                } else if !words.detail.isEmpty {
                    Text(words.detail)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                        .lineLimit(large ? 4 : 2)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .frame(minHeight: 20)
                }
            }
            .layoutPriority(1)
            .frame(maxWidth: large ? .infinity : nil, alignment: .leading)
            if !large { Spacer(minLength: 4) }
            if !big.isEmpty, big != "–" {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(big)
                        .font(BruutFont.wide(bigSize, type))
                        .tracking(-0.03 * bigSize)
                        .foregroundStyle(record ? BruutColor.gold : BruutColor.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText(value: Double(lift.big.filter { $0.isNumber || $0 == "." }) ?? 0))
                        .homeInk(HomeInk.big, size: bigSize, type)
                    if let unit {
                        Text(unit)
                            .font(BruutFont.text(15, .medium, type))
                            .foregroundStyle(BruutColor.grey1)
                    }
                }
                // On its own line at the large sizes, it may shrink to fit.
                .fixedSize(horizontal: !large, vertical: true)
                .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: big)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue([record ? "New record" : detail, big.isEmpty || big == "–" ? "" : big + (unit.map { " " + $0 } ?? "")]
            .filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityIdentifier("homeFocus")
    }

    /// The lift's name and sets. A name the app shortens in the library
    /// ("Standing OHP") is written out where one line holds it, and stays
    /// short beside a big weight, so the line under it keeps its place.
    @ViewBuilder
    private func nameLine(_ words: String, large: Bool) -> some View {
        let short = words.replacingOccurrences(of: HomeLiftName.shown(lift.name), with: lift.name)
        if large || partner != nil || short == words {
            nameText(words).lineLimit(large ? 3 : 2)
        } else {
            ViewThatFits(in: .horizontal) {
                nameText(words).lineLimit(1)
                nameText(short).lineLimit(2)
            }
        }
    }

    private func nameText(_ words: String) -> some View {
        Text(words)
            .font(BruutFont.text(17, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.opacity)
    }
}
