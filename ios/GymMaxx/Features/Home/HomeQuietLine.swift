import SwiftUI

/// Under today's card, the day's three numbers on the page itself, no card
/// (build 30, "Refined"): steps with a white meter, water with its eight
/// blue segments, supplements with an emerald one each. Three equal columns
/// from margin to margin, each a label, a number and a bar, over a hairline.
/// The whole of it opens Health, where the full tiles and +12 oz live.
struct HomeQuietLine: View {
    let grid: HomeGrid
    let open: () -> Void
    @State private var steps = StepsStore.shared
    @State private var water = WaterStore.shared
    @State private var supplements = SupplementStore.shared
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Between the columns.
    static let gap: CGFloat = 16

    var body: some View {
        let reading = Reading(steps: steps, water: water, supplements: supplements)
        // At the accessibility sizes the three stand one under another.
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Self.gap))
        Button {
            Feel.selection()
            open()
        } label: {
            layout {
                stepsColumn(reading)
                waterColumn(reading)
                supplementsColumn(reading)
            }
            .padding(.bottom, grid.rule + 1)
            .overlay(alignment: .bottom) { BruutColor.hair.frame(height: 1) }
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today")
        .accessibilityValue(reading.spoken)
        .accessibilityHint("Opens Health")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("homeQuietLine")
    }

    /// One column: what it is, the number with its unit, the bar.
    private func column(_ label: String, _ value: Int, shown: String, word: String = "",
                        @ViewBuilder bar: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey2)
                .frame(minHeight: 16)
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
            BruutMeter(fraction: r.stepGoal > 0 ? Double(r.steps) / Double(r.stepGoal) : 0, height: 4)
                .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: r.steps)
        }
    }

    private func waterColumn(_ r: Reading) -> some View {
        column("Water", r.water, shown: r.water.formatted(), word: r.waterUnit) {
            BruutSegments(count: 8, filled: r.waterFilled, color: r.waterMet ? BruutColor.green : BruutColor.blue,
                          height: 4, gap: 4)
                .animation(BruutSpring.pick(BruutSpring.fill, reduceMotion: reduceMotion), value: r.waterFilled)
        }
    }

    private func supplementsColumn(_ r: Reading) -> some View {
        column("Supplements", r.taken, shown: r.supplementTotal == 0 ? "–" : "\(r.taken)",
               word: r.supplementTotal == 0 ? "" : "of \(r.supplementTotal)") {
            BruutSegments(count: max(1, min(r.supplementTotal, 8)), filled: min(r.taken, 8),
                          color: BruutColor.green, height: 4, gap: 4)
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

        @MainActor
        init(steps s: StepsStore, water w: WaterStore, supplements p: SupplementStore) {
            hasSteps = s.hasTodayReading
            steps = s.hasTodayReading ? s.count : 0
            stepGoal = s.goal.goal
            water = Int(w.unit.rounded(w.todayMilliliters))
            waterUnit = w.unit.label
            waterFilled = w.hasGoal ? min(8, Int((w.progress * 8).rounded(.down))) : 0
            waterMet = w.reachedGoal
            let items = p.items
            supplementTotal = items.count
            taken = items.filter { p.isTaken($0) }.count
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

    var body: some View {
        let unit = Units.current.symbol
        VStack(alignment: .leading, spacing: grid.week) {
            BruutSectionHeader(title: "This week", link: "Progress", linkIdentifier: "homeProgress") {
                Feel.selection()
                open()
            }
            .frame(minHeight: 24)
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
