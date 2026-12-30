import SwiftUI

/// Under today's card, the day's three numbers on the page itself, no card.
/// Under a day's lifts they are one line, "2,310 steps", "24 oz water",
/// "3 of 5 supplements" (build 32); on a day without, and a rest day, three
/// equal columns from margin to margin, each a label, a number and a bar,
/// over a hairline: steps with a white meter, water with its eight blue
/// segments, supplements with an emerald one each. Either way the whole of
/// it opens Health, where the full tiles and +12 oz live.
struct HomeQuietLine: View {
    let grid: HomeGrid
    /// `HomeSections.oneLine`.
    var oneLine = false
    let open: () -> Void
    @State private var steps = StepsStore.shared
    @State private var water = WaterStore.shared
    @State private var supplements = SupplementStore.shared
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Between the columns.
    static let gap: CGFloat = 16
    /// Between them where they stand one under another.
    static let stacked: CGFloat = 20
    /// A column at the standard type size: its label, its number and its bar.
    static let label: CGFloat = 16
    static let number: CGFloat = HomeInk.stat * 17
    static let bar: CGFloat = 4
    /// The one line at the standard type size, and between its three where
    /// they stand one under another.
    static let line: CGFloat = 18
    static let lines: CGFloat = 8

    /// How far the line's 44 pt target runs past its words, above and below.
    /// The line is laid out by its words, so the page's spaces are measured
    /// from them.
    static func reach(factor: CGFloat, stacked: Bool) -> CGFloat {
        stacked ? 0 : max(0, (Space.minHit - line * factor) / 2)
    }

    var body: some View {
        let reading = Reading(steps: steps, water: water, supplements: supplements)
        Button {
            Feel.selection()
            open()
        } label: {
            if oneLine { words(reading) } else { columns(reading) }
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today")
        .accessibilityValue(reading.spoken)
        .accessibilityHint("Opens Health")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("homeQuietLine")
        .padding(.vertical, oneLine ? -Self.reach(factor: HomeType.factor(type), stacked: type.isAccessibilitySize) : 0)
    }

    // MARK: One line

    /// The three from margin to margin, or one under another at the
    /// accessibility sizes.
    private func words(_ r: Reading) -> some View {
        let large = type.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Self.lines))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 0))
        let parts = r.words
        return layout {
            ForEach(parts) { p in
                if !large, p.id > 0 { Spacer(minLength: 8) }
                Text("\(Text(p.shown).foregroundStyle(BruutColor.text).fontWeight(.semibold)) \(p.word)")
                    .foregroundStyle(BruutColor.grey2)
                    .contentTransition(.numericText(value: Double(p.value)))
                    .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: p.value)
            }
        }
        .font(BruutFont.text(15, .medium, type))
        .monospacedDigit()
        .lineLimit(1)
        // "12 of 12 supplements" beside a five figure count on the narrowest
        // iPhone, or larger type.
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: Space.minHit, alignment: .leading)
        .contentShape(.rect)
    }

    // MARK: Three columns

    private func columns(_ reading: Reading) -> some View {
        // At the accessibility sizes the three stand one under another.
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Self.stacked))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Self.gap))
        return layout {
            stepsColumn(reading)
            waterColumn(reading)
            supplementsColumn(reading)
        }
        .padding(.bottom, grid.rule + 1)
        .overlay(alignment: .bottom) { BruutColor.hair.frame(height: 1) }
        .contentShape(.rect)
    }

    /// One column: what it is, the number with its unit, the bar.
    private func column(_ label: String, _ value: Int, shown: String, word: String = "",
                        @ViewBuilder bar: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey2)
                .frame(minHeight: Self.label)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(shown)
                    .font(BruutFont.wide(17, type))
                    .tracking(-0.03 * 17)
                    .foregroundStyle(BruutColor.text)
                    .contentTransition(.numericText(value: Double(value)))
                    .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: value)
                    .homeInk(HomeInk.stat, size: 17, type, from: shown)
                // A column with no word keeps its line: the three rows are
                // one height at every text size, so the bars share a line.
                Text(word.isEmpty ? " " : word)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
            }
            .padding(.top, grid.label)
            bar()
                .padding(.top, grid.bar)
        }
        .lineLimit(1)
        // One size at the usual text sizes; larger ones may shrink to fit.
        .minimumScaleFactor(type > .large ? 0.7 : 1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stepsColumn(_ r: Reading) -> some View {
        column("Steps", r.steps, shown: r.hasSteps ? r.steps.formatted() : "–") {
            BruutMeter(fraction: r.stepGoal > 0 ? Double(r.steps) / Double(r.stepGoal) : 0, height: Self.bar,
                       track: BruutColor.homeTrack)
                .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: r.steps)
        }
    }

    private func waterColumn(_ r: Reading) -> some View {
        column("Water", r.water, shown: r.water.formatted(), word: r.waterUnit) {
            BruutSegments(count: 8, filled: r.waterFilled, color: r.waterMet ? BruutColor.green : BruutColor.blue,
                          height: Self.bar, gap: 4, track: BruutColor.homeTrack)
                .animation(BruutSpring.pick(BruutSpring.fill, reduceMotion: reduceMotion), value: r.waterFilled)
        }
    }

    private func supplementsColumn(_ r: Reading) -> some View {
        column("Supplements", r.taken, shown: r.supplementTotal == 0 ? "–" : "\(r.taken)",
               word: r.supplementTotal == 0 ? "" : "of \(r.supplementTotal)") {
            BruutSegments(count: max(1, min(r.supplementTotal, 8)), filled: min(r.taken, 8),
                          color: BruutColor.green, height: Self.bar, gap: 4, track: BruutColor.homeTrack)
                .animation(BruutSpring.pick(BruutSpring.fill, reduceMotion: reduceMotion), value: r.taken)
        }
    }

    /// The line's numbers, read once per body.
    struct Reading {
        let hasSteps: Bool
        let steps: Int
        let stepGoal: Int
        let water: Int
        let waterUnit: String
        let waterFilled: Int
        let waterMet: Bool
        let taken: Int
        let supplementTotal: Int

        /// One of the line's three: "2,310" and "steps".
        struct Part: Identifiable, Equatable {
            let id: Int
            let shown: String
            let word: String
            let value: Int
        }

        /// The one line's words. A dash for steps with no reading, and for
        /// supplements with none added.
        var words: [Part] {
            [Part(id: 0, shown: hasSteps ? steps.formatted() : "–", word: "steps", value: steps),
             Part(id: 1, shown: water.formatted(), word: waterUnit + " water", value: water),
             Part(id: 2, shown: supplementTotal == 0 ? "–" : "\(taken) of \(supplementTotal)", word: "supplements",
                  value: taken)]
        }

        /// "7,412 steps, 58 oz of water, 3 of 5 supplements".
        var spoken: String {
            var parts = [hasSteps ? "\(steps.formatted()) steps" : "No steps reading today",
                         "\(water) \(waterUnit) of water"]
            parts.append(supplementTotal == 0 ? "No supplements added" : "\(taken) of \(supplementTotal) supplements")
            return parts.joined(separator: ", ")
        }
    }
}

extension HomeQuietLine.Reading {
    init(steps s: StepsStore, water w: WaterStore, supplements p: SupplementStore) {
        let items = p.items
        self.init(hasSteps: s.hasTodayReading, steps: s.hasTodayReading ? s.count : 0, stepGoal: s.goal.goal,
                  water: Int(w.unit.rounded(w.todayMilliliters)), waterUnit: w.unit.label,
                  waterFilled: w.hasGoal ? min(8, Int((w.progress * 8).rounded(.down))) : 0, waterMet: w.reachedGoal,
                  taken: items.filter { p.isTaken($0) }.count, supplementTotal: items.count)
    }
}

/// Build 29: This week in one row, "55k lb lifted" and "3 of 6 done",
/// with a tertiary "Progress ›". The strip above already shows which days
/// are done; the pounds lifted are the one thing it can't.
struct HomeWeekRow: View {
    let grid: HomeGrid
    let volume: Int
    let done: Int
    let target: Int
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The head and the week's number, at the standard type size.
    static let head: CGFloat = 24
    static let number: CGFloat = HomeInk.week * 28

    var body: some View {
        let unit = Units.current.symbol
        VStack(alignment: .leading, spacing: grid.week) {
            BruutSectionHeader(title: "This week", link: "Progress", linkIdentifier: "homeProgress") {
                Feel.selection()
                open()
            }
            .frame(minHeight: Self.head)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    lifted(unit)
                    Spacer(minLength: 8)
                    count
                }
                VStack(alignment: .leading, spacing: 8) {
                    lifted(unit)
                    count
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("This week")
            .accessibilityValue(Self.spoken(volume: volume, unit: Units.current, count: countText))
            .accessibilityIdentifier("homeWeekRow")
        }
    }

    /// "25,000 kilograms lifted, 3 of 6 done". The volume is already in the
    /// unit on screen, so it's never converted here.
    static func spoken(volume: Int, unit: WeightUnit, count: String) -> String {
        "\(volume.formatted()) \(unit.spoken) lifted, \(count)"
    }

    private var countText: String { target > 0 ? "\(done) of \(target) done" : "\(done) done" }

    private func lifted(_ unit: String) -> some View {
        let shown = HomeGlance.shortVolume(volume)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(shown)
                .font(BruutFont.wide(28, type))
                .tracking(-0.03 * 28)
                .foregroundStyle(BruutColor.text)
                .contentTransition(.numericText(value: Double(volume)))
                .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: volume)
                .homeInk(HomeInk.week, size: 28, type, from: shown)
            Text("\(unit) lifted")
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.grey1)
        }
        .lineLimit(1)
    }

    private var count: some View {
        Text(countText)
            .font(BruutFont.text(15, .medium, type))
            .foregroundStyle(target > 0 && done >= target ? BruutColor.green : BruutColor.grey1)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(done)))
            .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: done)
            .lineLimit(1)
    }
}
