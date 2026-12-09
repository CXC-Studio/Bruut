import AppIntents
import SwiftUI
import WidgetKit

// The Steps and Water widgets' faces on the Home Screen, as plain SwiftUI
// views (DESIGN.md "Widgets"; steps-widget.html trackW3, skyW3, strW3,
// skyM; water-widget.html bottleW, loopW, glassW; widgets.html stepsL,
// waterM). The widget extension puts them in its widgets; the app's
// screenshot gallery (-screen widgets…, UI tests only) draws the very same
// views at the widgets' sizes, which is how they are reviewed without a
// Home Screen. Every place is the mockup's, in points from the widget's
// top left; what sits on the floor or the right edge is measured from it,
// so a bigger widget on a bigger phone keeps its margins. The words and
// numbers come from WidgetFaceRules.swift and HomeTileRules.swift.

// MARK: - Kit

/// The widgets' colours (widgets.html `.full`).
nonisolated enum FaceInk {
    /// #0C0C0D, and its 1 pt inner line, white 7.5%.
    static let surface = TileInk.widget
    static let line = Color.white.opacity(0.075)
    /// #FF2A14: the BRUUT wordmark, nothing else.
    static let red = WidgetStyle.red
    static let green = TileInk.done
    /// #B9B9BF, #8D8D94: the greys.
    static let second = TileInk.second
    static let quiet = TileInk.quiet
    /// #F4F4F5 with #0A0A0B ink: the one button.
    static let button = WidgetStyle.primary
    static let buttonInk = WidgetStyle.onPrimary
    /// #222226: the medium Water widget's "−" key.
    static let key = Color(red: 0.133, green: 0.133, blue: 0.149)
}

/// The red BRUUT wordmark at the mockups' type size (`.wm`, 15.5 pt): the
/// letters about 0.7 of it tall.
struct FaceWordmark: View {
    var size: CGFloat = 15.5
    var color: Color = FaceInk.red

    var body: some View {
        let h = size * 0.7
        BruutMark()
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: h * BruutMark.aspect, height: h)
            .widgetAccentable()
            .accessibilityLabel("Bruut")
    }
}

/// A grey caps label (`.lab`): Bold 10.5, tracking 8%.
struct FaceLabel: View {
    let text: String
    var color: Color = FaceInk.quiet
    var size: CGFloat = 10.5

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: size, weight: .bold))
            .tracking(size * 0.08)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// The header at top 15: BRUUT left; a caps label or the white shoe or
/// drop right. The label sits on the wordmark's baseline.
struct FaceHeader: View {
    enum Trailing {
        case label(String, Color)
        case shoe
        case drop
    }

    let trailing: Trailing
    let width: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            FaceWordmark().offset(x: 16, y: 18)
            switch trailing {
            case let .label(text, color):
                FaceLabel(text: text, color: color)
                    .frame(width: max(0, width - 16), alignment: .trailing)
                    .offset(y: 19)
            case .shoe:
                TileShoe(size: 17, surface: FaceInk.surface).offset(x: width - 33, y: 14)
            case .drop:
                TileDrop(size: 16, surface: FaceInk.surface).offset(x: width - 32, y: 15)
            }
        }
    }
}

/// An Unbounded number that shrinks to fit `fit`, never under `minimum`,
/// placed by the top of its CSS line box (line-height 1).
struct FaceNumber: View {
    let text: Text
    let size: CGFloat
    let fit: CGFloat
    let minimum: CGFloat
    var alignment: Alignment = .leading

    var body: some View {
        text
            .lineLimit(1)
            .minimumScaleFactor(min(1, minimum / max(size, 1)))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: max(1, fit), alignment: alignment)
            .frame(height: size)
    }
}

/// A row of square-ended segments (Home's bar): `lit` of `count` on.
struct FaceSegments: View {
    let lit: Int
    var count = WidgetSegments.count
    let height: CGFloat
    var on: Color = .white
    var off: Color = TileInk.widgetOff
    var radius: CGFloat = 2
    var gap: CGFloat = 2

    var body: some View {
        HStack(spacing: gap) {
            ForEach(0..<count, id: \.self) { i in
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(i < lit ? on : off)
                    .frame(height: height)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The one button: white, fully rounded, the drop and your drink
/// ("+12 oz"), as wide as its words, the label shrinking to fit
/// `maxWidth` (`WBTN`).
struct FaceAddPill: View {
    let text: String
    let height: CGFloat
    let size: CGFloat
    let maxWidth: CGFloat
    var alignment: Alignment = .leading

    var body: some View {
        let lead = (height * 0.28).rounded()
        let trail = (height * 0.36).rounded()
        let icon = size.rounded()
        HStack(spacing: 5) {
            TileDrop(size: icon, color: FaceInk.buttonInk, surface: FaceInk.button)
            Text(text)
                .font(.system(size: size, weight: .bold))
                .tracking(-0.01 * size)
                .foregroundStyle(FaceInk.buttonInk)
                .lineLimit(1)
                .minimumScaleFactor(10 / size)
        }
        .padding(.leading, lead)
        .padding(.trailing, trail)
        .frame(height: height)
        .background(FaceInk.button, in: .capsule)
        .widgetAccentable()
        .frame(maxWidth: maxWidth, alignment: alignment)
    }
}

/// The surface the gallery draws a widget on: the widget's own black, its
/// inner line, and the system's corner. On a Home Screen the system draws
/// the container; the widget sets the same colour as its background. The
/// corner is also the container shape, so the lanes drawn as the
/// container's shape inset (`ContainerRelativeShape`) follow it here as
/// they follow the system's on a phone.
struct FaceSurface: ViewModifier {
    var radius: CGFloat = 22

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .environment(\.faceCornerRadius, radius)
            .containerShape(shape)
            .background(FaceInk.surface)
            .clipShape(shape)
            .overlay { shape.strokeBorder(FaceInk.line, lineWidth: 1) }
    }
}

// MARK: - Steps, small

/// The small Steps widget in its style: Track (walker A on the lane),
/// Hourly or Stride. Red BRUUT and the white shoe on the top row.
struct StepsSmallFace: View {
    let face: StepsFace
    let style: StepsTileStyle
    var walker = true
    /// The walker's step and pose: each refresh moves him on a pose
    /// (StepsWidgetTimeline); the gallery shows the mockup's mid-stride.
    var phase: Double = .pi / 2
    var pose: WalkerPose = .walk

    private var countText: String { face.loaded ? face.steps.formatted() : "–" }
    private var milesText: String { StepsTileWords.miles(face.miles) }
    private var numberColor: Color { face.met ? FaceInk.green : .white }

    private func words(_ w: TileWords) -> TileWords {
        face.loaded ? w : TileWords([.plain("Open Bruut for steps")])
    }

    var body: some View {
        GeometryReader { geo in
            switch style {
            case .track: track(geo.size)
            case .hourly: hourly(geo.size)
            case .stride: strideFace(geo.size)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StepsWidgetSpeech.line(face))
    }

    private func number(_ size: CGFloat) -> Text {
        Text(countText).font(TileType.number(size)).tracking(-0.045 * size).foregroundStyle(numberColor)
    }

    // Track (`trackW3`): the centred column inside the inner lane.
    private func track(_ size: CGSize) -> some View {
        let m = TrackMetrics.widget
        let safe = m.safeInsets()
        let w = max(0, size.width - 2 * safe.x)
        let h = max(0, size.height - 2 * safe.y)
        return ZStack(alignment: .topLeading) {
            StepsTrackArt(progress: TrackProgress(value: face.loaded ? face.progress : 0), metrics: m, k: 1,
                          walker: walker, phase: phase, pose: pose, surface: FaceInk.surface, lane: TileInk.widgetLane)
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    FaceWordmark()
                    TileShoe(size: 17, surface: FaceInk.surface)
                }
                .frame(height: 15)
                .padding(.bottom, 7)
                FaceNumber(text: number(m.number), size: m.number, fit: w - 12, minimum: m.numberMin, alignment: .center)
                TileType.text(words(StepsTileWords.track(steps: face.steps, goal: face.goal)), size: m.sentence)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: w - 6)
                    .padding(.top, 7)
                Text(milesText)
                    .font(TileType.words(m.miles))
                    .foregroundStyle(FaceInk.quiet)
                    .lineLimit(1)
                    .frame(height: m.miles)
                    .padding(.top, 5)
            }
            .frame(width: w, height: h)
            .offset(x: safe.x, y: safe.y)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // Hourly (`skyW3`): the number, the words with the miles, the bars
    // on the floor with your usual day behind them.
    private func hourly(_ size: CGSize) -> some View {
        let bars = HourlyBars(hours: face.hours, usual: face.usual, hourNow: face.hourNow, goal: face.goal)
        let w = size.width - 32
        return ZStack(alignment: .topLeading) {
            FaceHeader(trailing: .shoe, width: size.width)
            FaceNumber(text: number(34), size: 34, fit: w, minimum: 18)
                .offset(x: 16, y: 40)
            TileType.text(words(StepsTileWords.hourly(steps: face.steps, goal: face.goal, miles: milesText,
                                                      metAt: StepsFace.time(face.metAt))), size: 12)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: w, alignment: .leading)
                .offset(x: 16, y: 80)
            HourlyBarsArt(bars: bars, met: face.met, height: 37, k: 1, gap: 2.2,
                          ghost: TileInk.widgetGhost, off: TileInk.widgetOff)
                .frame(width: w)
                .offset(x: 16, y: size.height - 11 - 44)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // Stride (`strW3`): "7.4K" as big as it fits, the walker on the
    // horizon to the flag, the count and miles on the floor.
    private func strideFace(_ size: CGSize) -> some View {
        let short = face.loaded ? StepsTileWords.short(face.steps) : (number: "–", suffix: "")
        let w = size.width - 32
        let horizon = StrideHorizon(value: face.loaded ? face.progress : 0, width: w)
        return ZStack(alignment: .topLeading) {
            FaceHeader(trailing: .shoe, width: size.width)
            FaceNumber(text: TileType.short(short.number, suffix: short.suffix, size: 54, color: numberColor,
                                            tracking: -0.055, suffixScale: 0.4),
                       size: 54, fit: w, minimum: 18)
                .offset(x: 15, y: 35)
            StrideArt(horizon: horizon, width: w, walkerHeight: 13, k: 1, walker: walker, phase: phase, pose: pose,
                      surface: FaceInk.surface, off: TileInk.widgetOff)
                .offset(x: 16, y: 94)
            TileType.text(words(StepsTileWords.stride(steps: face.steps, goal: face.goal, miles: milesText)), size: 12)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: w, alignment: .leading)
                .offset(x: 16, y: size.height - 16 - 14.4)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// What VoiceOver reads for a Steps widget.
nonisolated enum StepsWidgetSpeech {
    static func line(_ face: StepsFace) -> String {
        guard face.loaded else { return "Steps. Open Bruut to read Apple Health." }
        var parts = ["\(face.steps.formatted()) steps"]
        if face.goal > 0 { parts.append(StepsTileWords.track(steps: face.steps, goal: face.goal).string) }
        parts.append(StepsTileWords.miles(face.miles).replacingOccurrences(of: " mi", with: " miles"))
        return parts.joined(separator: ", ")
    }
}

// MARK: - Steps, medium

/// The medium Steps widget is Hourly (`skyM`): the number 44, the words
/// right, the day's 306 pt chart with 6 AM, Noon, 6 PM and 11 PM.
struct StepsMediumFace: View {
    let face: StepsFace

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let w = size.width - 32
            let bars = HourlyBars(hours: face.hours, usual: face.usual, hourNow: face.hourNow, goal: face.goal)
            ZStack(alignment: .topLeading) {
                FaceHeader(trailing: .label("Steps", face.met ? FaceInk.green : FaceInk.quiet), width: size.width)
                FaceNumber(text: Text(face.loaded ? face.steps.formatted() : "–").font(TileType.number(44))
                    .tracking(-0.045 * 44).foregroundStyle(face.met ? FaceInk.green : .white),
                           size: 44, fit: w * 0.58, minimum: 24)
                    .offset(x: 16, y: 38)
                VStack(alignment: .trailing, spacing: 6) {
                    TileType.text(face.loaded
                                  ? StepsWidgetWords.medium(steps: face.steps, goal: face.goal, metAt: StepsFace.time(face.metAt))
                                  : TileWords([.plain("Open Bruut")]), size: 13)
                        .lineLimit(1)
                    Text(StepsWidgetWords.mediumLine(miles: StepsTileWords.miles(face.miles), steps: face.steps, goal: face.goal))
                        .font(TileType.words(12))
                        .foregroundStyle(FaceInk.quiet)
                        .lineLimit(1)
                }
                .frame(width: max(0, size.width - 16), alignment: .trailing)
                .offset(y: 44)
                HourlyBarsArt(bars: bars, met: face.met, height: 34, k: 1, gap: 3,
                              ghost: TileInk.widgetGhost, off: TileInk.widgetOff)
                    .frame(width: w)
                    .offset(x: 16, y: 94)
                HourAxis(width: w)
                    .offset(x: 16, y: 94 + 34 + 6)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StepsWidgetSpeech.line(face))
    }
}

/// 6 AM, Noon, 6 PM and 11 PM under Hourly's bars (5 AM to 11 PM, 3 apart).
private struct HourAxis: View {
    let width: CGFloat

    var body: some View {
        let n = 24 - HourlyBars.firstHour
        let g: CGFloat = 3
        let bw = (width - CGFloat(n - 1) * g) / CGFloat(n)
        let marks: [(Int, String)] = [(6, "6 AM"), (12, "Noon"), (18, "6 PM")]
        let lastX = CGFloat(23 - HourlyBars.firstHour) * (bw + g) + bw / 2
        ZStack(alignment: .topLeading) {
            ForEach(marks.indices, id: \.self) { i in
                label(marks[i].1)
                    .position(x: CGFloat(marks[i].0 - HourlyBars.firstHour) * (bw + g) + bw / 2, y: 5.5)
            }
            label("11 PM")
                .frame(width: lastX, alignment: .trailing)
        }
        .frame(width: width, height: 11, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private func label(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(FaceInk.quiet)
            .lineLimit(1)
            .fixedSize()
    }
}

// MARK: - Steps, large

/// The large Steps widget (`stepsL`): the number 60, the maths, the 20
/// segments, today by hour and this week side by side, three insights.
struct StepsLargeFace: View {
    let face: StepsFace

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let w = size.width - 32
            let half = (w - 28) / 2
            let ink: Color = face.met ? FaceInk.green : .white
            ZStack(alignment: .topLeading) {
                FaceHeader(trailing: .label("Steps", face.met ? FaceInk.green : FaceInk.quiet), width: size.width)
                FaceNumber(text: Text(face.loaded ? face.steps.formatted() : "–").font(TileType.number(60))
                    .tracking(-0.045 * 60).foregroundStyle(ink), size: 60, fit: w, minimum: 30)
                    .offset(x: 16, y: 40)
                TileType.text(face.loaded ? StepsWidgetWords.large(steps: face.steps, goal: face.goal)
                                          : TileWords([.plain("Open Bruut to read Apple Health.")]),
                              size: 15, plain: FaceInk.second, plainWeight: .semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: w, alignment: .leading)
                    .offset(x: 16, y: 110)
                FaceSegments(lit: face.loaded ? WidgetSegments.lit(face.progress) : 0, height: 14, on: ink)
                    .frame(width: w)
                    .offset(x: 16, y: 142)
                HStack {
                    FaceLabel(text: "Today by hour")
                    Spacer(minLength: 4)
                    FaceLabel(text: "This week")
                }
                .frame(width: w)
                .offset(x: 16, y: 176)
                LargeHourBars(hours: face.hours, now: face.hourNow)
                    .frame(width: half + 6, height: 74)
                    .offset(x: 16, y: 198)
                LargeWeekBars(week: face.week, goal: face.goal)
                    .frame(width: half + 8, height: 74)
                    .offset(x: size.width - 16 - half - 8, y: 198)
                insights(w)
                    .offset(x: 16, y: size.height - 16 - 47)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StepsWidgetSpeech.line(face))
    }

    private func insights(_ w: CGFloat) -> some View {
        let best = face.bestHour
        let days = face.daysAtGoal
        let day = face.bestDay
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            HStack(alignment: .top, spacing: 8) {
                insight(best.map { $0.steps.formatted() } ?? "–", "best hour" + (best.map { " · \($0.label)" } ?? ""))
                insight("\(days.met) of \(days.of)", "days at \(face.goal.formatted())")
                insight(day.map { $0.steps.formatted() } ?? "–", "best day" + (day.map { " · \($0.name)" } ?? ""))
            }
            .padding(.top, 12)
        }
        .frame(width: w)
    }

    private func insight(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value)
                .font(TileType.number(16))
                .tracking(-0.045 * 16)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: 16)
            Text(label)
                .font(TileType.words(11))
                .foregroundStyle(FaceInk.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Today's 24 hours (`hourBars`): white from 250 an hour, grey under, the
/// hour now dashed, the rest stubs.
private struct LargeHourBars: View {
    let hours: [Int]
    let now: Int

    var body: some View {
        Canvas { ctx, size in
            let n = 24
            let g: CGFloat = 2
            let bw = (size.width - CGFloat(n - 1) * g) / CGFloat(n)
            let h = size.height
            let mx = CGFloat(max(1_400, hours.max() ?? 0))
            for i in 0..<n {
                let v = hours.indices.contains(i) ? max(0, hours[i]) : 0
                let x = CGFloat(i) * (bw + g)
                let bh = max(2, CGFloat(v) / mx * h)
                if i > now {
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: h - 2, width: bw, height: 2), cornerRadius: 1),
                             with: .color(TileInk.widgetOff))
                } else if i == now {
                    let r = CGRect(x: x + 0.5, y: h - bh + 0.5, width: max(0.5, bw - 1), height: max(1, bh - 1))
                    ctx.stroke(Path(roundedRect: r, cornerRadius: 1.5), with: .color(.white),
                               style: StrokeStyle(lineWidth: 1, dash: [2, 1.6]))
                } else {
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: h - bh, width: bw, height: bh), cornerRadius: 1.5),
                             with: .color(v >= HourlyBars.busyHour ? .white : TileInk.widgetOff))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// This week (`stepsL` bars): green on a day at the goal, white short of
/// it, today an outline, days to come a stub, the goal a dashed line.
private struct LargeWeekBars: View {
    let week: [StepsWeekColumn]
    let goal: Int

    var body: some View {
        let base: CGFloat = 56
        let top = Double(max(1, max(Int(Double(goal) * 1.29), week.map(\.steps).max() ?? 0)))
        ZStack(alignment: .topLeading) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(week.indices, id: \.self) { i in
                    let d = week[i]
                    VStack(spacing: 6) {
                        bar(d, height: d.state == .future ? 6 : max(6, base * CGFloat(Double(d.steps) / top)))
                            .frame(height: base, alignment: .bottom)
                        Text(d.letter)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(d.state == .today ? Color.white : FaceInk.quiet)
                            .frame(height: 12)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            if goal > 0 {
                Rectangle()
                    .stroke(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .frame(height: 0.01)
                    .offset(y: base - base * CGFloat(Double(goal) / top))
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func bar(_ d: StepsWeekColumn, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        switch d.state {
        case .met: shape.fill(FaceInk.green).frame(height: height)
        case .short: shape.fill(Color.white).frame(height: height)
        case .future: shape.fill(Color.white.opacity(0.055)).frame(height: height)
        case .today:
            shape.strokeBorder(Color.white, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                .frame(height: height)
        }
    }
}

// MARK: - Water, small

/// The small Water widget in its style: Bottle (the default), Loop or
/// Glasses. The white "+12 oz" (or, on Glasses, the next glass) adds your
/// drink: `AddGlassIntent`, when `interactive`.
struct WaterSmallFace: View {
    let face: WaterFace
    let style: WaterTileStyle
    /// Buttons run their App Intents (the widget); the gallery draws them still.
    var interactive = false

    private var numberColor: Color { face.met ? FaceInk.green : .white }

    private func amountText(_ size: CGFloat) -> Text {
        TileType.amount(face.loaded ? face.amount.formatted() : "–", unit: face.unit, size: size, color: numberColor)
    }

    private func words(laps: Bool = false) -> TileWords {
        face.loaded ? WaterTileWords.sentence(amount: face.amount, goal: face.goal, unit: face.unit, laps: laps)
                    : TileWords([.plain("Open Bruut to set up")])
    }

    var body: some View {
        GeometryReader { geo in
            switch style {
            case .bottle: bottle(geo.size)
            case .loop: loop(geo.size)
            case .glasses: glasses(geo.size)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(WaterWidgetSpeech.line(face))
    }

    @ViewBuilder private func addButton(height: CGFloat, size: CGFloat, maxWidth: CGFloat,
                                       alignment: Alignment = .leading) -> some View {
        let pill = FaceAddPill(text: face.addText, height: height, size: size, maxWidth: maxWidth, alignment: alignment)
        if interactive && face.loaded {
            Button(intent: AddGlassIntent()) { pill }
                .buttonStyle(.plain)
                .accessibilityLabel("Add \(face.drinkText)")
        } else {
            pill
        }
    }

    // Bottle (`bottleW`): the bottle on the floor at the right, the
    // number, the words, the white "+12 oz".
    private func bottle(_ size: CGSize) -> some View {
        let bw: CGFloat = 43
        let bh = bw * WidgetBottle.aspect
        return ZStack(alignment: .topLeading) {
            WidgetBottle(fill: face.progress, over: face.met)
                .frame(width: bw, height: bh)
                .offset(x: size.width - 11 - bw, y: size.height - 10 - bh)
            FaceHeader(trailing: .drop, width: size.width)
            FaceNumber(text: amountText(36), size: 36, fit: 82, minimum: 18)
                .offset(x: 16, y: 41)
            TileType.text(words(), size: 12)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: 84, alignment: .leading)
                .offset(x: 16, y: 84)
            addButton(height: 33, size: 13, maxWidth: 90)
                .offset(x: 12, y: size.height - 12 - 33)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // Loop (`loopW`): Track's lanes in water blue, the drop riding the
    // tip, the centred column with the button under the words.
    private func loop(_ size: CGSize) -> some View {
        let m = TrackMetrics.widget
        let b = m.innerEdge + m.drop * 0.15 + 6 + 3
        let w = max(0, size.width - 2 * b)
        let h = max(0, size.height - 2 * b)
        return ZStack(alignment: .topLeading) {
            WaterLoopArt(progress: TrackProgress(value: face.loaded ? face.progress : 0), metrics: m, k: 1,
                         surface: FaceInk.surface, lane: TileInk.widgetWaterLane)
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    FaceWordmark()
                    TileDrop(size: 16, surface: FaceInk.surface)
                }
                .frame(height: 15)
                .padding(.bottom, 6)
                FaceNumber(text: amountText(30), size: 30, fit: w - 12, minimum: 18, alignment: .center)
                TileType.text(words(laps: true), size: 12)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: w - 4)
                    .padding(.top, 6)
                addButton(height: 25, size: 11.5, maxWidth: w - 6, alignment: .center)
                    .padding(.top, 7)
            }
            .frame(width: w, height: h)
            .offset(x: b, y: b)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // Glasses (`glassW`): one glass per drink on the floor; the next one
    // white with a "+" is the add.
    private func glasses(_ size: CGSize) -> some View {
        let plan = GlassPlan(goal: Double(max(1, face.goal)), drink: face.drink)
        let two = plan.rows > 1
        let row: CGFloat = two ? 15 : 21
        let total = CGFloat(plan.rows) * row + CGFloat(plan.rows - 1) * 4
        let w = size.width - 32
        let canAdd = interactive && face.loaded && plan.next(amount: Double(face.amount), goal: Double(face.goal)) != nil
        let art = GlassesArt(plan: plan, amount: Double(face.amount), goal: Double(face.goal), rowHeight: row, k: 1,
                             empty: TileInk.widgetGlass)
            .frame(width: w)
        return ZStack(alignment: .topLeading) {
            FaceHeader(trailing: .drop, width: size.width)
            FaceNumber(text: amountText(two ? 32 : 36), size: two ? 32 : 36, fit: w, minimum: 18)
                .offset(x: 16, y: 40)
            TileType.text(words(), size: 12)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: w, alignment: .leading)
                .offset(x: 16, y: two ? 78 : 83)
            Group {
                if canAdd {
                    Button(intent: AddGlassIntent()) { art }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add \(face.drinkText)")
                } else {
                    art
                }
            }
            .offset(x: 16, y: size.height - 16 - total)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// What VoiceOver reads for a Water widget.
nonisolated enum WaterWidgetSpeech {
    static func line(_ face: WaterFace) -> String {
        guard face.loaded else { return "Water. Open Bruut to set it up." }
        return "Water. \(face.amount.formatted()) of \(face.goal.formatted()) \(face.unit) today. "
            + WaterTileWords.sentence(amount: face.amount, goal: face.goal, unit: face.unit).string
    }
}

// MARK: - Water, medium

/// The medium Water widget (`waterM`): the bottle on the left, the number
/// over "of 100 oz", the words, then "−" and "Add 12 oz". At the goal,
/// "Goal reached" in green and the bottle brims; from 110% a low flood,
/// 34 pt, so the words stay on black.
struct WaterMediumFace: View {
    let face: WaterFace
    var interactive = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let reached = face.met
            let bw: CGFloat = 58
            let bh = bw * WidgetBottle.aspect
            let numberSize: CGFloat = reached ? 40 : 48
            ZStack(alignment: .topLeading) {
                if face.progress >= 1.1 {
                    WaterFlood()
                        .frame(width: size.width, height: 34)
                        .offset(y: size.height - 34)
                }
                FaceHeader(trailing: .label("Water", reached ? FaceInk.green : FaceInk.quiet), width: size.width)
                WidgetBottle(fill: face.progress, over: reached)
                    .frame(width: bw, height: bh)
                    .offset(x: 12, y: size.height - 10 - bh)
                if reached {
                    Text("Goal reached")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(FaceInk.green)
                        .offset(x: 88, y: 36)
                }
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(face.loaded ? face.amount.formatted() : "–")
                        .font(TileType.number(numberSize))
                        .tracking(-0.045 * numberSize)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("of \(face.goal.formatted()) \(face.unit)")
                        .font(TileType.words(14))
                        .foregroundStyle(FaceInk.quiet)
                        .lineLimit(1)
                        .fixedSize()
                }
                .frame(height: numberSize)
                .offset(x: 88, y: reached ? 58 : 38)
                TileType.text(face.loaded ? WaterFace.mediumWords(amount: face.amount, goal: face.goal, unit: face.unit)
                                          : TileWords([.plain("Open Bruut to set up water.")]),
                              size: 14, plain: FaceInk.second, plainWeight: .semibold)
                    .lineLimit(1)
                    .offset(x: 88, y: reached ? 104 : 94)
                if face.loaded {
                    buttons
                        .frame(width: size.width - 12, height: size.height - 12, alignment: .bottomTrailing)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(WaterWidgetSpeech.line(face))
    }

    private var buttons: some View {
        let minus = Text("−")
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(Color.white)
            .frame(width: 38, height: 38)
            .background(FaceInk.key, in: .circle)
        let add = HStack(spacing: 7) {
            TileDrop(size: 13, color: FaceInk.buttonInk, surface: FaceInk.button)
            Text("Add \(face.drinkText)")
                .font(.system(size: 14, weight: .bold))
                .tracking(-0.14)
                .foregroundStyle(FaceInk.buttonInk)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .frame(height: 38)
        .background(FaceInk.button, in: .capsule)
        .widgetAccentable()
        return HStack(spacing: 8) {
            if interactive {
                Button(intent: RemoveGlassIntent()) { minus }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Take off \(face.drinkText)")
                Button(intent: AddGlassIntent()) { add }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add \(face.drinkText)")
            } else {
                minus
                add
            }
        }
    }
}

/// The low flood past the goal: a wave across the floor, 34 pt.
private struct WaterFlood: View {
    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 338
            var top = Path()
            top.move(to: CGPoint(x: 0, y: 6))
            top.addCurve(to: CGPoint(x: 180 * k, y: 5), control1: CGPoint(x: 60 * k, y: 2), control2: CGPoint(x: 120 * k, y: 9))
            top.addCurve(to: CGPoint(x: size.width, y: 7), control1: CGPoint(x: 240 * k, y: 1), control2: CGPoint(x: 300 * k, y: 3))
            var fill = top
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()
            ctx.fill(fill, with: .linearGradient(
                Gradient(colors: [Color(red: 0.231, green: 0.561, blue: 0.941), Color(red: 0.067, green: 0.220, blue: 0.498)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(top, with: .color(Color(red: 0.706, green: 0.863, blue: 1.0).opacity(0.9)), lineWidth: 1.4)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - The bottle

/// The Water page's glass bottle as the widgets draw it (widgets.html
/// `bottle()`): an open glass bottle, 100 x 202 units, heavy body, rounded
/// shoulder, short neck, rolled lip, the water filling by volume. At the
/// goal it brims; past it the water runs down the outside. A still: the
/// app's bottle moves, a widget never does.
struct WidgetBottle: View {
    /// Height over width.
    static let aspect: CGFloat = 2.02

    /// Share of the goal; anything at or over 1 is brim full.
    let fill: Double
    var over = false

    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 100
            var c = ctx
            c.scaleBy(x: s, y: s)
            c.translateBy(x: 0, y: -36)
            BottleArt.draw(in: c, fill: fill.isFinite ? min(1, max(0, fill)) : 0, over: over)
        }
        .widgetAccentable(false)
        .accessibilityHidden(true)
    }
}

/// The bottle's drawing in its 100 x 240 box (shown from y 36), path for
/// path the mockup's SVG.
nonisolated enum BottleArt {
    private static func rgb(_ hex: UInt32, _ a: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255, opacity: a)
    }

    /// The surface's height for a share of the bottle, by volume: the body,
    /// the shoulder, the neck (`SURF`).
    static func surface(_ f: Double) -> CGFloat {
        let body = 126.0 * 85 * 85, shoulder = 27.0 * 66 * 66, neck = 19.0 * 58 * 58
        let v = min(1, max(0, f)) * (body + shoulder + neck)
        if v <= body { return CGFloat(222 - v / (85 * 85)) }
        if v <= body + shoulder { return CGFloat(96 - (v - body) / (66 * 66)) }
        return CGFloat(69 - (v - body - shoulder) / (58 * 58))
    }

    /// The water's half-width at a height (`RX`).
    static func halfWidth(_ y: CGFloat) -> CGFloat {
        y >= 96 ? 42.5 : y >= 69 ? 29 + (y - 69) / 27 * 13.5 : 29
    }

    /// An elliptical arc from `a0` to `a1` degrees (y down: 90 is the
    /// bottom), from the path's current point.
    private static func arc(_ p: inout Path, _ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat,
                            _ a0: Double, _ a1: Double) {
        let n = 24
        for i in 1...n {
            let a = (a0 + (a1 - a0) * Double(i) / Double(n)) * .pi / 180
            p.addLine(to: CGPoint(x: cx + rx * CGFloat(cos(a)), y: cy + ry * CGFloat(sin(a))))
        }
    }

    /// The outside of the glass (`OUT`).
    static var outside: Path {
        var p = Path()
        p.move(to: CGPoint(x: 18.5, y: 57))
        p.addLine(to: CGPoint(x: 18.5, y: 68))
        p.addCurve(to: CGPoint(x: 4, y: 95), control1: CGPoint(x: 18.5, y: 77), control2: CGPoint(x: 4, y: 81))
        p.addLine(to: CGPoint(x: 4, y: 224))
        arc(&p, 50, 224, 46, 9, 180, 0)
        p.addLine(to: CGPoint(x: 96, y: 95))
        p.addCurve(to: CGPoint(x: 81.5, y: 68), control1: CGPoint(x: 96, y: 81), control2: CGPoint(x: 81.5, y: 77))
        p.addLine(to: CGPoint(x: 81.5, y: 57))
        p.closeSubpath()
        return p
    }

    /// The inside, where the water is (`CAV`).
    static var cavity: Path {
        var p = Path()
        p.move(to: CGPoint(x: 21, y: 26))
        p.addLine(to: CGPoint(x: 79, y: 26))
        p.addLine(to: CGPoint(x: 79, y: 69))
        p.addCurve(to: CGPoint(x: 92.5, y: 96), control1: CGPoint(x: 79, y: 78), control2: CGPoint(x: 92.5, y: 84))
        p.addLine(to: CGPoint(x: 92.5, y: 219))
        arc(&p, 50, 219, 42.5, 7, 0, 180)
        p.addLine(to: CGPoint(x: 7.5, y: 96))
        p.addCurve(to: CGPoint(x: 21, y: 69), control1: CGPoint(x: 7.5, y: 84), control2: CGPoint(x: 21, y: 78))
        p.closeSubpath()
        return p
    }

    /// The front half of an ellipse, left to right through the bottom.
    private static func front(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: cx - rx, y: cy))
        arc(&p, cx, cy, rx, ry, 180, 0)
        return p
    }

    /// The back half, left to right over the top.
    private static func back(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: cx - rx, y: cy))
        arc(&p, cx, cy, rx, ry, 180, 360)
        return p
    }

    private static func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }

    static func draw(in ctx: GraphicsContext, fill: Double, over: Bool) {
        let white = Color.white
        let out = outside
        // The shadow on the floor.
        do {
            var shadow = ctx
            shadow.addFilter(.blur(radius: 1.2))
            shadow.fill(ellipse(50, 234, 47, 5.5), with: .color(Color.black.opacity(0.7)))
        }
        // Back: the far wall, the far lip, the open mouth.
        ctx.fill(out, with: .color(white.opacity(0.04)))
        ctx.fill(ellipse(50, 48, 30.5, 3.6), with: .color(Color.black.opacity(0.18)))
        var neck = Path()
        neck.move(to: CGPoint(x: 19.5, y: 48))
        neck.addLine(to: CGPoint(x: 19.5, y: 62))
        arc(&neck, 50, 62, 30.5, 3.6, 180, 0)
        neck.addLine(to: CGPoint(x: 80.5, y: 48))
        arc(&neck, 50, 48, 30.5, 3.6, 0, -180)
        neck.closeSubpath()
        ctx.fill(neck, with: .linearGradient(Gradient(colors: [white.opacity(0.1), white.opacity(0)]),
                                             startPoint: CGPoint(x: 0, y: 48), endPoint: CGPoint(x: 0, y: 65.6)))
        ctx.stroke(back(50, 48, 35.5, 4.3), with: .color(white.opacity(0.42)), lineWidth: 0.9)
        ctx.stroke(back(50, 48, 31, 3.7), with: .color(white.opacity(0.22)), lineWidth: 0.6)

        // The water.
        let ys = over ? 49.5 : surface(fill)
        let rx = halfWidth(ys), ry = rx * 0.13
        if fill > 0.001 || over {
            var water = ctx
            water.clip(to: cavity)
            let body = Path(CGRect(x: -60, y: ys, width: 220, height: 260))
            water.fill(body, with: .linearGradient(Gradient(stops: [
                .init(color: rgb(0x4EA3F7), location: 0),
                .init(color: rgb(0x2B78D8), location: 0.16),
                .init(color: rgb(0x174FA6), location: 0.5),
                .init(color: rgb(0x2670D2), location: 0.84),
                .init(color: rgb(0x58AAF7), location: 1),
            ]), startPoint: CGPoint(x: -60, y: 0), endPoint: CGPoint(x: 160, y: 0)))
            water.fill(Path(CGRect(x: -60, y: ys, width: 220, height: max(1, 226 - ys))),
                       with: .linearGradient(Gradient(colors: [rgb(0x061A45, 0), rgb(0x061A45, 0.5)]),
                                             startPoint: CGPoint(x: 0, y: ys), endPoint: CGPoint(x: 0, y: 226)))
            water.fill(ellipse(50, ys, rx, ry), with: .radialGradient(
                Gradient(colors: [rgb(0xBFE3FF, 0.75), rgb(0x6FB8FF, 0.45)]),
                center: CGPoint(x: 50, y: ys), startRadius: 0, endRadius: rx))
            water.stroke(front(50, ys, rx, ry), with: .color(rgb(0xE8F6FF, 0.95)), lineWidth: 0.9)
            water.stroke(back(50, ys, rx, ry), with: .color(rgb(0xCFEAFF, 0.5)), lineWidth: 0.6)
            water.fill(Path(CGRect(x: 9.5, y: ys + 6, width: 3.2, height: max(0, 212 - ys))),
                       with: .color(rgb(0xA8D8FF, 0.22)))
            if fill > 0.05 {
                water.fill(ellipse(50, 220, 30, 3.6), with: .color(rgb(0x8FD0FF, 0.22)))
            }
            for b in [(30.0, 200.0, 1.1), (36, 176, 0.8), (61, 190, 1), (66, 158, 0.7), (44, 212, 0.7), (57, 140, 0.6)]
            where CGFloat(b.1) > ys + 6 {
                water.stroke(ellipse(CGFloat(b.0), CGFloat(b.1), CGFloat(b.2), CGFloat(b.2)),
                             with: .color(rgb(0xCFEAFF, 0.55)), lineWidth: 0.45)
            }
        }
        if over {
            ctx.fill(ellipse(50, 47.4, 30.5, 3.6), with: .radialGradient(
                Gradient(colors: [rgb(0xBFE3FF, 0.75), rgb(0x6FB8FF, 0.45)]),
                center: CGPoint(x: 50, y: 47.4), startRadius: 0, endRadius: 30.5))
            ctx.stroke(front(50, 47.4, 30.5, 3.6), with: .color(rgb(0xE8F6FF, 0.95)), lineWidth: 0.8)
            var glint = Path()
            glint.move(to: CGPoint(x: 26, y: 46.2))
            glint.addCurve(to: CGPoint(x: 62, y: 45.6), control1: CGPoint(x: 36, y: 44.9), control2: CGPoint(x: 52, y: 44.8))
            ctx.stroke(glint, with: .color(white.opacity(0.7)), style: StrokeStyle(lineWidth: 0.6, lineCap: .round))
        }

        // Front glass.
        ctx.fill(out, with: .linearGradient(Gradient(stops: [
            .init(color: white.opacity(0.26), location: 0),
            .init(color: white.opacity(0.07), location: 0.07),
            .init(color: white.opacity(0.015), location: 0.5),
            .init(color: white.opacity(0.06), location: 0.93),
            .init(color: white.opacity(0.2), location: 1),
        ]), startPoint: CGPoint(x: 4, y: 0), endPoint: CGPoint(x: 96, y: 0)))
        var walls = Path()
        walls.move(to: CGPoint(x: 7.5, y: 99))
        walls.addLine(to: CGPoint(x: 7.5, y: 218))
        walls.move(to: CGPoint(x: 92.5, y: 99))
        walls.addLine(to: CGPoint(x: 92.5, y: 218))
        ctx.stroke(walls, with: .color(white.opacity(0.13)), lineWidth: 0.8)
        let shine = Gradient(stops: [
            .init(color: white.opacity(0), location: 0),
            .init(color: white.opacity(0.62), location: 0.12),
            .init(color: white.opacity(0.22), location: 0.6),
            .init(color: white.opacity(0), location: 1),
        ])
        for (r, a) in [(CGRect(x: 10.5, y: 100, width: 4.4, height: 116), 1.0),
                       (CGRect(x: 18.6, y: 104, width: 1.3, height: 104), 0.5),
                       (CGRect(x: 85.2, y: 102, width: 2.4, height: 110), 0.65)] {
            var layer = ctx
            layer.opacity = a
            layer.fill(Path(roundedRect: r, cornerRadius: r.width / 2), with: .linearGradient(
                shine, startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.maxY)))
        }
        var shoulderL = Path()
        shoulderL.move(to: CGPoint(x: 8.6, y: 93))
        shoulderL.addCurve(to: CGPoint(x: 20.6, y: 76), control1: CGPoint(x: 9.6, y: 85), control2: CGPoint(x: 15.6, y: 80))
        ctx.stroke(shoulderL, with: .color(white.opacity(0.6)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        var shoulderR = Path()
        shoulderR.move(to: CGPoint(x: 91.6, y: 93))
        shoulderR.addCurve(to: CGPoint(x: 81.8, y: 78.5), control1: CGPoint(x: 90.8, y: 86), control2: CGPoint(x: 86, y: 81.5))
        ctx.stroke(shoulderR, with: .color(white.opacity(0.3)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        ctx.stroke(front(50, 68, 31.5, 3.8), with: .color(white.opacity(0.28)), lineWidth: 0.7)
        ctx.stroke(front(50, 219, 42.4, 7), with: .color(white.opacity(0.3)), lineWidth: 0.8)
        ctx.stroke(front(50, 229.5, 38, 6.2), with: .color(white.opacity(0.55)), lineWidth: 1.1)
        ctx.fill(Path(roundedRect: CGRect(x: 24, y: 226.4, width: 12, height: 1.4), cornerRadius: 0.7),
                 with: .color(white.opacity(0.6)))
        for (i, y) in [108.0, 126, 144, 162, 180, 198].enumerated() {
            var tick = Path()
            tick.move(to: CGPoint(x: i % 2 == 1 ? 73 : 69, y: CGFloat(y) + 2))
            tick.addLine(to: CGPoint(x: 78, y: CGFloat(y) + 1.6))
            ctx.stroke(tick, with: .color(white.opacity(0.55)), style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
        }
        ctx.stroke(out, with: .color(white.opacity(0.62)), lineWidth: 1)

        // The lip, rolled, in front.
        var lip = Path()
        lip.move(to: CGPoint(x: 14.5, y: 48))
        lip.addLine(to: CGPoint(x: 14.5, y: 55))
        arc(&lip, 50, 55, 35.5, 4.3, 180, 0)
        lip.addLine(to: CGPoint(x: 85.5, y: 48))
        arc(&lip, 50, 48, 35.5, 4.3, 0, 180)
        lip.closeSubpath()
        ctx.fill(lip, with: .color(over ? rgb(0x4AA3FF, 0.42) : white.opacity(0.12)))
        var ring = ellipse(50, 48, 35.5, 4.3)
        ring.addPath(ellipse(50, 48, 30.5, 3.6))
        ctx.fill(ring, with: .color(white.opacity(0.2)), style: FillStyle(eoFill: true))
        ctx.stroke(front(50, 48, 35.5, 4.3), with: .color(white.opacity(0.95)), lineWidth: 1.1)
        ctx.stroke(front(50, 48, 30.5, 3.6), with: .color(white.opacity(0.7)), lineWidth: 0.7)
        var lipEdge = Path()
        lipEdge.move(to: CGPoint(x: 14.5, y: 48))
        lipEdge.addLine(to: CGPoint(x: 14.5, y: 55))
        arc(&lipEdge, 50, 55, 35.5, 4.3, 180, 0)
        lipEdge.addLine(to: CGPoint(x: 85.5, y: 48))
        ctx.stroke(lipEdge, with: .color(white.opacity(0.6)), lineWidth: 0.9)
        var lipShine = Path()
        lipShine.move(to: CGPoint(x: 17, y: 52.6))
        lipShine.addQuadCurve(to: CGPoint(x: 30, y: 56.4), control: CGPoint(x: 20.5, y: 55.8))
        ctx.stroke(lipShine, with: .color(white.opacity(0.75)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))

        // Past the goal: the runs down the outside.
        if over {
            let blue = rgb(0x5FB0FF)
            var r1 = Path()
            r1.move(to: CGPoint(x: 16, y: 54))
            r1.addCurve(to: CGPoint(x: 17.6, y: 70), control1: CGPoint(x: 14.6, y: 59), control2: CGPoint(x: 18.2, y: 63))
            r1.addCurve(to: CGPoint(x: 5, y: 96), control1: CGPoint(x: 16.6, y: 79), control2: CGPoint(x: 5.6, y: 83))
            r1.addLine(to: CGPoint(x: 5, y: 204))
            var r2 = Path()
            r2.move(to: CGPoint(x: 70, y: 58.6))
            r2.addCurve(to: CGPoint(x: 71.4, y: 70), control1: CGPoint(x: 70.4, y: 63), control2: CGPoint(x: 71.6, y: 66))
            r2.addCurve(to: CGPoint(x: 71.4, y: 80), control1: CGPoint(x: 71.2, y: 74), control2: CGPoint(x: 71.4, y: 77))
            var r3 = Path()
            r3.move(to: CGPoint(x: 83.6, y: 56))
            r3.addCurve(to: CGPoint(x: 83.4, y: 72), control1: CGPoint(x: 85.4, y: 62), control2: CGPoint(x: 82.8, y: 67))
            r3.addCurve(to: CGPoint(x: 95, y: 98), control1: CGPoint(x: 85.6, y: 80), control2: CGPoint(x: 94.8, y: 84))
            r3.addLine(to: CGPoint(x: 95, y: 170))
            for (run, drop) in [(r1, (5.0, 205.0, 1.5)), (r2, (71.4, 82, 1.7)), (r3, (95, 172, 1.6))] {
                ctx.stroke(run, with: .color(blue.opacity(0.9)), style: StrokeStyle(lineWidth: 1.9, lineCap: .round))
                var edge = ctx
                edge.translateBy(x: -0.45, y: 0)
                edge.stroke(run, with: .color(rgb(0xE4F4FF, 0.7)), lineWidth: 0.5)
                let (cx, cy, r) = (CGFloat(drop.0), CGFloat(drop.1), CGFloat(drop.2))
                ctx.fill(ellipse(cx, cy, r, r * 1.25), with: .color(blue))
                ctx.fill(ellipse(cx - 0.5, cy - 0.6, 0.55, 0.55), with: .color(white.opacity(0.8)))
            }
        }
    }
}
