import SwiftUI

// Home's two tiles, Steps and Water, side by side (DESIGN.md, "Push day
// Home" item 6 as the widget rounds refined it: steps-final.jpg,
// water-styles-1.jpg, water-styles-2.jpg). Each is drawn in the style
// picked for it, the same three as the small widgets: Steps in Track (the
// default, walker A riding the lane), Hourly or Stride; Water in Bottle
// (the default), Loop or Glasses. The tile says "Steps" with the white
// shoe or "Water" with the white drop, never BRUUT, and no percentage.
// Health shows the same pair. A tap opens the full page; touch and hold
// picks the style.
//
// The mockup's tile is 150 x 132 on a 340 pt screen; here it is that tile
// scaled to half the row (`k`), lanes, type and all.

/// The mockup's tile.
private enum TileBox {
    static let width: CGFloat = 150
    static let height: CGFloat = 132
    static let radius: CGFloat = 26
}

/// The two tiles, 8 apart, the same size.
struct HomeTilePair: View {
    /// "homeSteps" on Home; Health's is "stepsCard", which the UI tests use.
    var stepsID = "homeSteps"
    let openSteps: () -> Void
    let openWater: () -> Void
    /// Says what a one-tap add logged, for the screen's Undo.
    var added: (String) -> Void = { _ in }
    /// Home's pair: each tile arrives as the launch splash ends.
    var splash = false

    var body: some View {
        HStack(alignment: .top, spacing: Space.g2) {
            HomeStepsTile(identifier: stepsID, open: openSteps)
                .splashArrival(splash ? .steps : nil)
            HomeWaterTile(added: added, open: openWater)
                .splashArrival(splash ? .water : nil)
        }
    }
}

/// The pair's room, drawn as nothing: two tiles of the pair's shape side
/// by side, 8 apart. Onboarding's payoff lays out Home's first screen with
/// it, so the card there is exactly as tall as on the first Home.
struct HomeTilePairSpace: View {
    var body: some View {
        HStack(alignment: .top, spacing: Space.g2) {
            Color.clear.aspectRatio(TileBox.width / TileBox.height, contentMode: .fit)
            Color.clear.aspectRatio(TileBox.width / TileBox.height, contentMode: .fit)
        }
        .accessibilityHidden(true)
    }
}

/// The tile's surface: #151517 at r26 (scaled) with the 6% inner line.
private struct TileSurface: ViewModifier {
    let k: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: TileBox.radius * k, style: .circular)
        content
            .background(Sprint.s1, in: shape)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }
}

/// A tile laid out at the mockup's points times `k`.
private struct ScaledTile<Content: View>: View {
    @ViewBuilder let content: (_ k: CGFloat, _ size: CGSize) -> Content

    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / TileBox.width
            content(k, geo.size)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .modifier(TileSurface(k: k))
        }
        .aspectRatio(TileBox.width / TileBox.height, contentMode: .fit)
    }
}

/// An Unbounded number that shrinks to fit `width`, never under `minimum`,
/// placed by the top of its CSS line box (line-height 1).
private struct TileNumber: View {
    let text: Text
    let size: CGFloat
    let width: CGFloat
    let minimum: CGFloat
    var alignment: Alignment = .leading

    var body: some View {
        text
            .lineLimit(1)
            .minimumScaleFactor(min(1, minimum / max(size, 1)))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: width, alignment: alignment)
            .frame(height: size)
    }
}

// MARK: - Steps

/// Steps on Home and Health in the picked style. The walker walks to
/// today's count when the tile appears, cheers at the goal, then stands.
struct HomeStepsTile: View {
    var identifier = "homeSteps"
    let open: () -> Void

    @State private var steps = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var styles = HomeTileStyles.shared
    /// When the walk began; nil once he stands.
    @State private var walkStart: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var goal: Int { steps.goal.goal }
    private var count: Int { steps.loaded ? steps.count : 0 }
    private var met: Bool { goal > 0 && count >= goal }
    private var target: Double { goal > 0 ? Double(count) / Double(goal) : 0 }
    private var milesText: String { StepsTileWords.miles(steps.loaded ? steps.today.miles : 0) }
    private var countText: String { steps.loaded ? count.formatted() : "–" }

    /// Track and Stride carry the walker.
    private var walks: Bool { styles.walker && styles.steps != .hourly }

    var body: some View {
        Button(action: open) {
            ScaledTile { k, size in
                TimelineView(.animation(minimumInterval: 1.0 / 60, paused: walkStart == nil)) { timeline in
                    let frame = walkerFrame(at: timeline.date)
                    switch styles.steps {
                    case .track: track(k: k, size: size, frame: frame)
                    case .hourly: hourly(k: k, size: size)
                    case .stride: strideTile(k: k, size: size, frame: frame)
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pressFeel()
        .contextMenu { stylePicker }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steps")
        .accessibilityValue(spoken)
        .accessibilityHint("Opens steps. Touch and hold to change the tile's style.")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
        .task(id: walkKey) { await walk() }
        .task(id: styles.steps) {
            // Hourly's ghost bars are your usual day: four weeks of hours.
            if styles.steps == .hourly { await history.load() }
        }
    }

    // MARK: The walker's clock

    private var walkKey: String { "\(styles.steps.rawValue)-\(walks)-\(steps.loaded)-\(count)-\(goal)" }

    /// The screenshot walk draws the mockup's still (mid-stride); Reduce
    /// Motion and a finished walk, standing at today's count.
    private func walkerFrame(at date: Date) -> WalkerAnimation.Frame {
        if Motion.uiTesting { return WalkerAnimation.Frame(value: target, phase: .pi / 2, pose: .walk, finished: true) }
        guard let start = walkStart else { return WalkerAnimation.Frame(value: target, phase: 0, pose: .stand, finished: true) }
        return WalkerAnimation.frame(target: target, elapsed: date.timeIntervalSince(start))
    }

    private func walk() async {
        guard walks, steps.loaded, !Motion.uiTesting, !reduceMotion, goal > 0 else {
            walkStart = nil
            return
        }
        walkStart = .now
        try? await Task.sleep(for: .seconds(WalkerAnimation.duration(target: target)))
        if !Task.isCancelled { walkStart = nil }
    }

    // MARK: Track

    private func track(k: CGFloat, size: CGSize, frame: WalkerAnimation.Frame) -> some View {
        let m = TrackMetrics.tile.scaled(k)
        let safe = m.safeInsets(scale: k)
        let width = max(0, size.width - 2 * safe.x)
        return ZStack(alignment: .topLeading) {
            StepsTrackArt(progress: TrackProgress(value: frame.value), metrics: m, k: k, walker: styles.walker,
                          phase: frame.phase, pose: frame.pose, turning: !frame.finished)
            VStack(spacing: 0) {
                TileNameRow(icon: .shoe, title: "Steps", k: k, textSize: 12.5, gap: 5)
                    .frame(height: 13 * k)
                    .padding(.bottom, 4 * k)
                TileNumber(text: Text(countText).font(TileType.number(m.number)).tracking(-0.045 * m.number)
                               .foregroundStyle(met ? Sprint.done : Color.white),
                           size: m.number, width: width - 10 * k, minimum: m.numberMin, alignment: .center)
                TileType.text(StepsTileWords.track(steps: count, goal: goal), size: m.sentence)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: width - 6 * k)
                    .padding(.top, 4 * k)
                Text(milesText)
                    .font(TileType.words(m.miles))
                    .foregroundStyle(TileInk.quiet)
                    .lineLimit(1)
                    .padding(.top, 3 * k)
            }
            .frame(width: width, height: max(0, size.height - 2 * safe.y))
            .offset(x: safe.x, y: safe.y)
        }
    }

    // MARK: Hourly

    private func hourly(k: CGFloat, size: CGSize) -> some View {
        let cal = Calendar.current
        let now = Date.now
        let hours = steps.loaded ? steps.today.hours : Array(repeating: 0, count: 24)
        let bars = HourlyBars(hours: hours, usual: Self.usualDay(history.recentHours, now: now, calendar: cal),
                              hourNow: cal.component(.hour, from: now), goal: goal)
        let at = met ? HourlyBars.metAt(hours: hours, goal: goal, calendar: cal, day: now)?
            .formatted(date: .omitted, time: .shortened) : nil
        let barHeight = 22 * k
        return ZStack(alignment: .topLeading) {
            TileNameRow(icon: .shoe, title: "Steps", k: k)
                .offset(x: 16 * k, y: 16 * k)
            TileNumber(text: Text(countText).font(TileType.number(26 * k)).tracking(-0.04 * 26 * k)
                           .foregroundStyle(met ? Sprint.done : Color.white),
                       size: 26 * k, width: 118 * k, minimum: 16 * k)
                .offset(x: 16 * k, y: 42 * k)
            TileType.text(StepsTileWords.hourly(steps: count, goal: goal, miles: milesText, metAt: at), size: 11 * k)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: 118 * k, alignment: .leading)
                .offset(x: 16 * k, y: 74 * k)
            HourlyBarsArt(bars: bars, met: met, height: barHeight, k: k)
                .frame(width: 118 * k)
                .offset(x: 16 * k, y: size.height - 10 * k - barHeight - 7 * k)
        }
    }

    /// Your usual day, hour by hour: each hour's mean over the days before
    /// today that have steps. Nil with fewer than seven such days.
    static func usualDay(_ samples: [StepHourSample], now: Date, calendar cal: Calendar) -> [Int]? {
        let today = cal.startOfDay(for: now)
        var byDay: [Date: [Int]] = [:]
        for s in samples {
            let day = cal.startOfDay(for: s.start)
            guard day < today else { continue }
            let h = cal.component(.hour, from: s.start)
            guard (0..<24).contains(h) else { continue }
            byDay[day, default: Array(repeating: 0, count: 24)][h] += s.steps
        }
        let active = byDay.values.filter { $0.reduce(0, +) > 0 }
        guard active.count >= 7 else { return nil }
        return (0..<24).map { h in active.map { $0[h] }.reduce(0, +) / active.count }
    }

    // MARK: Stride

    private func strideTile(k: CGFloat, size: CGSize, frame: WalkerAnimation.Frame) -> some View {
        let short = steps.loaded ? StepsTileWords.short(count) : (number: "–", suffix: "")
        let width = 118 * k
        let horizon = StrideHorizon(value: frame.value, width: width)
        return ZStack(alignment: .topLeading) {
            TileNameRow(icon: .shoe, title: "Steps", k: k)
                .offset(x: 16 * k, y: 16 * k)
            TileNumber(text: TileType.short(short.number, suffix: short.suffix, size: 31 * k,
                                            color: met ? Sprint.done : Color.white),
                       size: 31 * k, width: width, minimum: 16 * k)
                .offset(x: 15 * k, y: 41 * k)
            StrideArt(horizon: horizon, width: width, walkerHeight: 11 * k, k: k, walker: styles.walker,
                      phase: frame.phase, pose: frame.pose)
                .offset(x: 16 * k, y: 76 * k)
            TileType.text(StepsTileWords.stride(steps: count, goal: goal, miles: milesText), size: 11 * k)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: width, alignment: .leading)
                .frame(height: 13 * k, alignment: .bottomLeading)
                .offset(x: 16 * k, y: size.height - 13 * k - 13 * k)
        }
    }

    // MARK: Style and words

    @ViewBuilder private var stylePicker: some View {
        Picker("Steps tile", selection: Binding(get: { styles.steps }, set: { styles.setSteps($0) })) {
            ForEach(StepsTileStyle.allCases) { s in
                Text(s.title).tag(s)
            }
        }
        Toggle("Walker", isOn: Binding(get: { styles.walker }, set: { styles.setWalker($0) }))
    }

    private var spoken: String {
        guard steps.loaded else { return "From Apple Health" }
        var parts = ["\(count.formatted()) steps"]
        if goal > 0 { parts.append(StepsTileWords.track(steps: count, goal: goal).string) }
        parts.append(milesText.replacingOccurrences(of: " mi", with: " miles"))
        return parts.joined(separator: ", ")
    }
}

// MARK: - Water

/// Water on Home and Health in the picked style. The chip (Bottle and
/// Loop) or the next glass (Glasses) adds your drink, the one size every
/// one-tap add uses; anywhere else opens Water.
struct HomeWaterTile: View {
    var added: (String) -> Void = { _ in }
    let open: () -> Void

    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @State private var styles = HomeTileStyles.shared

    /// Today, the goal and your drink in the display unit, as they're shown.
    private var amount: Int { Int(water.unit.rounded(water.todayMilliliters)) }
    private var goalAmount: Int { Int(water.unit.rounded(water.goalMilliliters)) }
    private var drink: Double { max(1, water.unit.rounded(water.quickAddMilliliters, style: .preset)) }
    private var unit: String { water.unit.label }
    private var met: Bool { water.reachedGoal }

    var body: some View {
        ScaledTile { k, size in
            switch styles.water {
            case .bottle: bottle(k: k, size: size)
            case .loop: loop(k: k, size: size)
            case .glasses: glasses(k: k, size: size)
            }
        }
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .contextMenu { stylePicker }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Water")
        .accessibilityValue("\(water.unit.spoken(water.todayMilliliters)) of \(water.unit.spoken(water.goalMilliliters)). "
                            + WaterTileWords.sentence(amount: amount, goal: goalAmount, unit: unit).string)
        .accessibilityAction(named: "Open water") { open() }
        .accessibilityIdentifier("homeWater")
    }

    private func amountText(_ size: CGFloat) -> Text {
        TileType.amount(amount.formatted(), unit: unit, size: size, color: met ? Sprint.done : Color.white)
    }

    private func addDrink() {
        let entry: WaterEntry? = moments.perform { water.addQuick() }
        if let entry { added("Added " + water.unit.drinkLabel(entry.milliliters)) }
    }

    private func chip(k: CGFloat, height: CGFloat = 26, size: CGFloat = 12, padding: CGFloat = 8,
                      maxWidth: CGFloat = 62, alignment: Alignment = .trailing) -> some View {
        Button(action: addDrink) {
            TileDrinkChip(text: water.quickAddText, k: k, height: height, size: size, padding: padding,
                          maxWidth: maxWidth, alignment: alignment)
                .frame(minHeight: Space.minHit)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(water.unit.spoken(water.quickAddMilliliters, style: .preset))")
        .accessibilityIdentifier("addWater")
    }

    // MARK: Bottle

    private func bottle(k: CGFloat, size: CGSize) -> some View {
        let bottleWidth = 30 * k
        let bottleHeight = bottleWidth / WaterBottleGeometry.aspect
        return ZStack(alignment: .topLeading) {
            WaterBottleView(fill: water.progress, style: .compact, disturbance: water.changeCount,
                            celebrate: moments.celebrations, tiltEnabled: false)
                .frame(width: bottleWidth, height: bottleHeight)
                .offset(x: size.width - 14 * k - bottleWidth, y: size.height - 10.4 * k - bottleHeight)
            TileNameRow(icon: .drop, title: "Water", k: k)
                .offset(x: 16 * k, y: 16 * k)
            // The number and "42 oz to go." (it says the goal, so no "of
            // 100 oz" under it), centred between the name row's foot (30)
            // and the tile's 16 pt foot margin.
            TileNumber(text: amountText(26 * k), size: 26 * k, width: 84 * k, minimum: 15 * k)
                .offset(x: 16 * k, y: 51 * k)
            TileType.text(WaterTileWords.sentence(amount: amount, goal: goalAmount, unit: unit), size: 11.5 * k)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: 86 * k, alignment: .leading)
                .offset(x: 16 * k, y: 83 * k)
            chip(k: k)
                .frame(width: size.width - 12 * k, alignment: .trailing)
                .offset(y: 12 * k - (Space.minHit - 26 * k) / 2)
        }
    }

    // MARK: Loop

    private func loop(k: CGFloat, size: CGSize) -> some View {
        let m = TrackMetrics.tile.scaled(k)
        let b = m.inset + m.lane + m.laneStroke / 2 + m.drop * 0.15 + 7 * k
        let width = max(0, size.width - 2 * b)
        return ZStack(alignment: .topLeading) {
            WaterLoopArt(progress: TrackProgress(value: water.progress), metrics: m, k: k)
            VStack(spacing: 0) {
                TileNameRow(icon: .drop, title: "Water", k: k, iconSize: 14, textSize: 12.5, gap: 5)
                    .frame(height: 13 * k)
                    .padding(.bottom, 4 * k)
                TileNumber(text: amountText(m.number), size: m.number, width: width - 10 * k,
                           minimum: m.numberMin, alignment: .center)
                TileType.text(WaterTileWords.sentence(amount: amount, goal: goalAmount, unit: unit, laps: true),
                              size: m.sentence)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: width - 4 * k)
                    .padding(.top, 4 * k)
                chip(k: k, height: 20, size: 11, padding: 9, maxWidth: (width - 10 * k) / k, alignment: .center)
                    .padding(.top, 5 * k - (Space.minHit - 20 * k) / 2)
                    .padding(.bottom, -(Space.minHit - 20 * k) / 2)
            }
            .frame(width: width, height: max(0, size.height - 2 * b))
            .offset(x: b, y: b)
        }
    }

    // MARK: Glasses

    private func glasses(k: CGFloat, size: CGSize) -> some View {
        let plan = GlassPlan(goal: Double(goalAmount), drink: drink)
        let two = plan.rows > 1
        let row = (two ? 12.5 : 19) * k
        let artHeight = CGFloat(plan.rows) * row + CGFloat(plan.rows - 1) * 4 * k
        let canAdd = plan.next(amount: Double(amount), goal: Double(goalAmount)) != nil
        let numberSize = (two ? 23 : 26) * k
        let art = GlassesArt(plan: plan, amount: Double(amount), goal: Double(goalAmount), rowHeight: row, k: k)
            .frame(width: 118 * k)
        let pad = max(0, (Space.minHit - artHeight) / 2)
        return ZStack(alignment: .topLeading) {
            TileNameRow(icon: .drop, title: "Water", k: k)
                .offset(x: 16 * k, y: 16 * k)
            TileNumber(text: amountText(numberSize), size: numberSize, width: 118 * k, minimum: 15 * k)
                .offset(x: 16 * k, y: (two ? 38 : 41) * k)
            TileType.text(WaterTileWords.sentence(amount: amount, goal: goalAmount, unit: unit), size: 11.5 * k)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: 118 * k, alignment: .leading)
                .offset(x: 16 * k, y: (two ? 66 : 73) * k)
            Group {
                if canAdd {
                    // The next glass is the add: the row is one target.
                    Button(action: addDrink) {
                        art
                            .padding(.vertical, pad)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add \(water.unit.spoken(water.quickAddMilliliters, style: .preset))")
                    .accessibilityIdentifier("addWater")
                } else {
                    art.padding(.vertical, pad)
                }
            }
            .offset(x: 16 * k, y: size.height - 14 * k - artHeight - pad)
        }
    }

    // MARK: Style

    @ViewBuilder private var stylePicker: some View {
        Picker("Water tile", selection: Binding(get: { styles.water }, set: { styles.setWater($0) })) {
            ForEach(WaterTileStyle.allCases) { s in
                Text(s.title).tag(s)
            }
        }
    }
}
