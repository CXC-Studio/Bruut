import SwiftUI
import UIKit

// The open Home's pieces (mockups/nav-iter/nav-31-spec.md, owner-approved
// 10 Dec 2026): the red B mark, the greeting, the week strip with today's
// white tile, the hero's eyebrow, name and figure, the red Start, the
// Steps and Water rows, the Volume and This week tiles, the Last 5 weeks
// card. The rules behind them are
// in Features/Home/HomeOpenRules.swift; HomeView puts them together.

// MARK: - Tokens

/// The open Home's colours. Greys are only white, #B9B9BF and #9A9AA1.
enum HomeOpen {
    static func hex(_ v: UInt32, _ alpha: Double = 1) -> Color {
        Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
              blue: Double(v & 0xFF) / 255, opacity: alpha)
    }

    /// The page, flat: no wash.
    static let page = hex(0x0C0C0D)
    /// The cards (Volume, This week, Last 5 weeks, the record slot).
    static let card = hex(0x101012)
    static let cardLine = hex(0x2E2E32)
    static let cardRadius: CGFloat = 22
    /// Dates, units and sub-lines.
    static let grey = hex(0xB9B9BF)
    /// The eyebrow, the facts line, card labels, goal labels, letters.
    static let quiet = hex(0x9A9AA1)
    /// Brand red, solid: the B mark, Start, the nav's Home pill, the lit
    /// muscles on a training day.
    static let red = Sprint.red
    static let onRed = Sprint.onRed
    static let green = hex(0x2FD67B)
    static let onGreen = hex(0x05230F)
    static let gold = hex(0xC99A3E)
    /// A square with no workout.
    static let square = hex(0x18181B)
    /// A square still to come, or before the first workout.
    static let empty = hex(0x18181B)
    static let track = hex(0x2A2A2F)
    static let steps = hex(0xE6E6EA)
    static let waterDeep = hex(0x1F6FD1)
    static let water = hex(0x4AA3FF)
    static let chip = hex(0x182A3D)
    static let chipInk = hex(0xCFE6FF)
    /// TRAIN ANYWAY's fill.
    static let anyway = hex(0x1D1D20)
    static let chevron = hex(0x8E8E95)
    /// The Volume line and today's ring.
    static let line = hex(0xF4F4F5)
    /// White 50%: dates before the first workout.
    static let before = Color.white.opacity(0.5)
}

/// Home's text sizes at the reader's Dynamic Type size: the spec's size at
/// Large, scaled as the system scales body text, and capped where the spec
/// caps it (the strip's and the calendar's dates at xxxLarge).
nonisolated enum HomeType {
    /// Body text's size at each Dynamic Type size over its size at Large (17).
    static func factor(_ size: DynamicTypeSize) -> CGFloat {
        let body: CGFloat
        switch size {
        case .xSmall: body = 14
        case .small: body = 15
        case .medium: body = 16
        case .large: body = 17
        case .xLarge: body = 19
        case .xxLarge: body = 21
        case .xxxLarge: body = 23
        case .accessibility1: body = 28
        case .accessibility2: body = 33
        case .accessibility3: body = 40
        case .accessibility4: body = 47
        case .accessibility5: body = 53
        @unknown default: body = 17
        }
        return body / 17
    }

    static func size(_ base: CGFloat, _ type: DynamicTypeSize, cap: DynamicTypeSize? = nil) -> CGFloat {
        let at = cap.map { min(type, $0) } ?? type
        return base * factor(at)
    }

    static func font(_ base: CGFloat, _ weight: Font.Weight, _ type: DynamicTypeSize,
                     cap: DynamicTypeSize? = nil) -> Font {
        .system(size: size(base, type, cap: cap), weight: weight)
    }

    /// Unbounded Bold at a fixed size: names and big numbers.
    static func wide(_ size: CGFloat) -> Font { .custom(TileType.fontName, fixedSize: size) }
}

/// Text widths, for the rules that pick what fits.
enum HomeMeasure {
    static func text(_ text: String, size: CGFloat, weight: UIFont.Weight) -> CGFloat {
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    /// A line of the day's name in Unbounded Bold at `size`: tracking -5%,
    /// or for a long name -4% with each word space opened by 0.14 em.
    static func name(_ text: String, size: CGFloat, long: Bool) -> CGFloat {
        let font = UIFont(name: AheadFont.bold, size: size) ?? .systemFont(ofSize: size, weight: .heavy)
        let kern = HomeNameLine.tracking(long) * size
        let width = (text as NSString).size(withAttributes: [.font: font, .kern: kern]).width
        let spaces = CGFloat(text.filter { $0 == " " }.count)
        return ceil(width + (long ? spaces * HomeNameLine.wordSpace * size : 0))
    }
}

// MARK: - Header

/// The launch mark (the icon's B with its plates, exactly #FF2A14), 26 pt
/// tall, its left edge on the gutter. Its image is 540 x 484 px at 3x with
/// the mark in the top 330 px, so it's drawn from the top and cut there.
struct HomeBMark: View {
    static let height: CGFloat = 26
    private static let imageAspect: CGFloat = 540 / 484
    private static let markShare: CGFloat = 330 / 484

    var body: some View {
        let h = Self.height / Self.markShare
        Image("LaunchMark")
            .renderingMode(.original)
            .resizable()
            .interpolation(.high)
            .frame(width: h * Self.imageAspect, height: h)
            .frame(height: Self.height, alignment: .top)
            .clipped()
            .accessibilityLabel("Bruut")
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Week strip

/// What today's tile holds.
enum HomeTodayMark {
    /// A training day: the dumbbell.
    case train
    /// A rest day: the moon.
    case rest
    /// Today's workout is saved: the green check.
    case done
}

/// This week, Monday first: seven columns with equal gaps, letters over
/// 38 pt squares (green trained, grey none, nothing before the first
/// workout) and today as a taller white tile (44 x 66) whose right edge is
/// on the right margin. One button: it opens the calendar.
struct HomeOpenStrip: View {
    let days: [HomeStripDay]
    let mark: HomeTodayMark
    let names: [Int: String]
    /// Read aloud: "3 training days. Monday trained, ...".
    let summary: String
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(days) { d in
                    VStack(spacing: 4) {
                        column(d)
                        Text(names[d.index] ?? "")
                            .font(HomeType.font(12, .semibold, type, cap: .xxxLarge))
                            .foregroundStyle(d.isToday ? Color.white : HomeOpen.quiet)
                            .lineLimit(1)
                            .minimumScaleFactor(0.9)
                            .frame(height: 15)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, -8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week")
        .accessibilityValue(summary)
        .accessibilityHint("Opens your calendar")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("homeWeek")
    }

    private var letterFont: Font { HomeType.font(11, .bold, type, cap: .xxxLarge) }
    private var dateFont: Font { HomeType.font(15, .semibold, type, cap: .xxxLarge) }

    @ViewBuilder private func column(_ d: HomeStripDay) -> some View {
        if d.isToday {
            today(d)
        } else {
            VStack(spacing: 0) {
                Text(d.letter)
                    .font(letterFont)
                    .foregroundStyle(HomeOpen.grey)
                    .frame(height: 16)
                    .padding(.top, 6)
                square(d)
            }
            .frame(width: 38, height: 66, alignment: .top)
        }
    }

    private func square(_ d: HomeStripDay) -> some View {
        let fill: Color
        let ink: Color
        switch d.kind {
        case .trained:
            fill = HomeOpen.green
            ink = HomeOpen.onGreen
        case .none:
            fill = HomeOpen.square
            ink = HomeOpen.quiet
        case .before:
            fill = .clear
            ink = HomeOpen.before
        }
        return Text("\(d.day)")
            .font(dateFont)
            .monospacedDigit()
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: 38, height: 38)
            .background(fill, in: .rect(cornerRadius: 10, style: .continuous))
    }

    private func today(_ d: HomeStripDay) -> some View {
        VStack(spacing: 0) {
            Text(d.letter).font(letterFont).frame(height: 16).padding(.top, 6)
            glyph.frame(height: 38)
            Spacer(minLength: 0)
        }
        .foregroundStyle(HomeOpen.onRed)
        .frame(width: 44, height: 66)
        .background(.white, in: .rect(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder private var glyph: some View {
        switch mark {
        case .train:
            let name = names[days.first(where: { $0.isToday })?.index ?? -1]?.lowercased() ?? ""
            HomeWorkoutMark(name: name, color: HomeOpen.onRed)
        case .rest:
            Image(systemName: "moon.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(HomeOpen.onRed)
                .frame(width: 15, height: 15)
        case .done:
            GreenTick(size: 20)
        }
    }
}

// MARK: - Hero

/// The eyebrow over the name: 11 Bold caps +9%, grey; green with the check
/// once today is done.
struct HomeEyebrow: View {
    let text: String
    var done = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let size = HomeType.size(11, type)
        HStack(spacing: 7) {
            if done { GreenTick(size: 13) }
            Text(text)
                .font(.system(size: size, weight: .bold))
                .tracking(size * 0.09)
                .textCase(.uppercase)
                .foregroundStyle(done ? HomeOpen.green : HomeOpen.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A line of the day's name as set: tracking, and a long name's opened
/// word space.
nonisolated enum HomeNameLine {
    static func tracking(_ long: Bool) -> CGFloat { long ? -0.04 : -0.05 }
    static let wordSpace: CGFloat = 0.14
}

/// The day's name, big and stacked: Unbounded Bold on its fitted lines
/// (`HomeNameFit`), each line box `lineHeight` em with the glyphs centred
/// in it, 2 pt left of the gutter. Never grows with Dynamic Type.
struct HomeHeroName: View {
    let fit: HomeNameFit.Fit

    var body: some View {
        let height = fit.size * HomeNameFit.lineHeight(fit)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(fit.lines.enumerated()), id: \.offset) { _, line in
                lineView(line)
                    .fixedSize()
                    .frame(height: height)
            }
        }
        .padding(.leading, -2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fit.lines.joined(separator: " "))
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func lineView(_ line: String) -> some View {
        let tracking = HomeNameLine.tracking(fit.long) * fit.size
        if fit.long, line.contains(" ") {
            let space = HomeMeasure.name(" ", size: fit.size, long: false) + HomeNameLine.wordSpace * fit.size
            HStack(spacing: space) {
                ForEach(Array(line.split(separator: " ").enumerated()), id: \.offset) { _, word in
                    Text(String(word)).tracking(tracking)
                }
            }
            .font(HomeType.wide(fit.size))
            .foregroundStyle(Color.white)
            .lineLimit(1)
        } else {
            Text(line)
                .font(HomeType.wide(fit.size))
                .tracking(tracking)
                .foregroundStyle(Color.white)
                .lineLimit(1)
        }
    }
}

/// The dot body behind the hero's words: today's muscles lit in `ink`,
/// its foot fading out over the last 20%. Never a glow.
struct HomeHeroFigure: View {
    let side: MuscleSide
    let lit: Set<Muscle>
    let region: HalftoneRegion
    let ink: Color
    var spacing: CGFloat = 3.5

    var body: some View {
        HalftoneBody(side: side, lit: lit, region: region, spacing: spacing, litColor: ink)
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.8),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Start: solid brand red, radius 14, the label black, heavy and in caps,
/// at least 52 tall. It grows with Dynamic Type and may wrap to two
/// centred lines, never truncated.
struct HomeStartStyle: ButtonStyle {
    @Environment(\.dynamicTypeSize) private var type

    func makeBody(configuration: Configuration) -> some View {
        let size = HomeType.size(15, type)
        configuration.label
            .font(.system(size: size, weight: .heavy))
            .tracking(size * 0.07)
            .textCase(.uppercase)
            .foregroundStyle(HomeOpen.onRed)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .padding(.horizontal, 20)
            .padding(.vertical, type.isAccessibilitySize ? 16 : 0)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(HomeOpen.red, in: .rect(cornerRadius: 14, style: .continuous))
            .contentShape(.rect(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.86 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// TRAIN ANYWAY on a rest day: as wide as its label with 24 a side, dark
/// with a faint ring, the label white.
struct HomeAnywayStyle: ButtonStyle {
    @Environment(\.dynamicTypeSize) private var type

    func makeBody(configuration: Configuration) -> some View {
        let size = HomeType.size(15, type)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        configuration.label
            .font(.system(size: size, weight: .heavy))
            .tracking(size * 0.07)
            .textCase(.uppercase)
            .foregroundStyle(Color.white)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .padding(.horizontal, 24)
            .padding(.vertical, type.isAccessibilitySize ? 16 : 0)
            .frame(minHeight: 52)
            .background(HomeOpen.anyway, in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The record slot once today set one: "New record · Bench Press" and
/// "165 × 5" in gold on a card with a faint gold ring.
struct HomeRecordSlot: View {
    let record: HomeRecordSet
    var extra = 0
    var fullText: String? = nil
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        HStack(spacing: 12) {
            Text(extra > 0 ? "\(record.lift) · \(extra) more" : "New record · \(record.lift)")
                .font(HomeType.font(15, .semibold, type))
                .lineLimit(type.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(fullText ?? "\(record.weightText) \(record.repsText)")
                .font(HomeType.wide(16))
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .foregroundStyle(HomeOpen.gold)
        .padding(.horizontal, 20)
        .padding(.vertical, type.isAccessibilitySize ? 16 : 0)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(HomeOpen.card, in: shape)
        .overlay { shape.strokeBorder(HomeOpen.gold.opacity(0.24), lineWidth: 1) }
    }
}

// MARK: - Steps and Water

/// The track on a Steps or Water row: the badge (walker or jar) at the
/// true progress, the fill from the start to the badge's centre, and the
/// goal label at the end in the first form that fits (`HomeTrack`).
struct HomeTrackPill<Badge: View>: View {
    let progress: Double
    let fill: AnyShapeStyle
    let ring: Color
    /// The goal label's forms, longest first ("100 oz", "100").
    let goal: [String]
    @ViewBuilder var badge: Badge

    var body: some View {
        GeometryReader { g in
            let length = g.size.width
            let centre = HomeTrack.badgeCentre(progress: progress, length: length)
            let filled = HomeTrack.fillWidth(progress: progress, length: length)
            let label = HomeTrack.goalLabel(goal.map { $0.uppercased() }, progress: progress, length: length) {
                HomeMeasure.text($0, size: 11, weight: .bold)
            }
            ZStack(alignment: .leading) {
                Capsule().fill(HomeOpen.track)
                if filled > 0 {
                    Capsule().fill(fill).frame(width: max(22, filled))
                }
                if let label {
                    Text(label)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(HomeOpen.quiet)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, HomeTrack.labelEnd)
                }
                Circle()
                    .fill(HomeOpen.card)
                    .overlay { Circle().strokeBorder(ring, lineWidth: 2.5) }
                    .overlay { badge }
                    .frame(width: HomeTrack.badge, height: HomeTrack.badge)
                    .position(x: centre, y: g.size.height / 2)
            }
        }
        .frame(height: 22)
        .accessibilityHidden(true)
    }
}

/// Walker A, still, in the steps badge; cheering at the goal.
struct HomeWalkerGlyph: View {
    var met: Bool

    var body: some View {
        Canvas { ctx, size in
            let s: CGFloat = 17 / WalkerFigure.height
            let t = CGAffineTransform(translationX: size.width / 2 - WalkerFigure.centre.x * s,
                                      y: size.height / 2 - WalkerFigure.centre.y * s).scaledBy(x: s, y: s)
            WalkerDraw.draw(in: ctx, transform: t, phase: .pi / 2, pose: met ? .cheer : .walk,
                            color: met ? HomeOpen.green : HomeOpen.steps, surface: nil)
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

/// The water jar in the water badge, filled to today's share.
struct HomeJarGlyph: View {
    var fill: Double

    var body: some View {
        WidgetBottle(fill: fill)
            .frame(width: 9.5, height: 9.5 * WidgetBottle.aspect)
            .accessibilityHidden(true)
    }
}

/// One of the two rows: the number and its unit over the sub-line, the
/// track, and the trailing piece ("1.1 mi" or the +12 oz chip). At the
/// accessibility sizes it stacks: the number line with the trailing piece
/// at its right, the sub-line, then the track at the full width.
struct HomeMeasureRow<Track: View, Trailing: View>: View {
    let number: String
    let unit: String
    let sub: Text
    @ViewBuilder var track: Track
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    numberLine
                    Spacer(minLength: 8)
                    trailing
                }
                sub.fixedSize(horizontal: false, vertical: true)
                track.padding(.vertical, 4)
            }
            .padding(.vertical, 14)
        } else {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    numberLine
                    // No scale factor: a scaled, mixed-colour line lost its
                    // first glyph's left half in build 17 ("588 to go").
                    sub.lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.leading, 0.5)
                }
                .frame(width: 126, alignment: .leading)
                track
                trailing.frame(width: 72, alignment: .trailing)
            }
            .frame(height: 57)
        }
    }

    private var numberLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(number)
                .font(HomeType.wide(22))
                .tracking(-0.045 * 22)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(unit)
                .font(HomeType.font(12, .semibold, type))
                .foregroundStyle(HomeOpen.grey)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// A sub-line with its amount in white: "**7,690** to go".
enum HomeSubLine {
    static func make(amount: String, rest: String, size: CGFloat) -> Text {
        let font = Font.system(size: size, weight: .semibold)
        guard !amount.isEmpty else { return Text(rest).font(font).foregroundStyle(HomeOpen.grey) }
        return Text("\(Text(amount).foregroundStyle(Color.white))\(Text(rest).foregroundStyle(HomeOpen.grey))").font(font)
    }

    static func reached(size: CGFloat) -> Text {
        Text("Goal reached").font(.system(size: size, weight: .semibold)).foregroundStyle(HomeOpen.green)
    }
}

/// The hairline above, between and under the two rows: white 8%.
struct HomeRule: View {
    var body: some View {
        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1).accessibilityHidden(true)
    }
}

/// Steps: today's count from Apple Health, the walker on the track, the
/// miles at the right. The row opens Steps.
struct HomeStepsRow: View {
    let open: () -> Void
    /// Health shows the same row under its own name.
    var identifier = "homeSteps"
    @State private var steps = StepsStore.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let goal = steps.goal.goal
        let count = steps.hasTodayReading ? steps.count : 0
        let met = !NotificationPlanner.isSuppressed && steps.kind != .save && goal > 0 && count >= goal
        let progress = goal > 0 ? Double(count) / Double(goal) : 0
        let miles = StepsTileWords.miles(steps.hasTodayReading ? steps.today.miles : nil)
        let sub = subLine(count: count, goal: goal, size: HomeType.size(12, type))
        Button(action: open) {
            HomeMeasureRow(number: steps.hasTodayReading ? count.formatted() : "–", unit: "steps", sub: sub) {
                HomeTrackPill(progress: progress, fill: AnyShapeStyle(met ? HomeOpen.green : HomeOpen.steps),
                              ring: met ? HomeOpen.green : HomeOpen.steps,
                              goal: goal > 0 ? [HomeTrack.stepsGoal(goal)] : []) {
                    if HomeTileStyles.shared.walker { HomeWalkerGlyph(met: met) }
                    else { Image(systemName: "shoeprints.fill").foregroundStyle(Color.white) }
                }
            } trailing: {
                Text(miles)
                    .font(HomeType.font(15, .semibold, type))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .fixedSize()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steps")
        .accessibilityValue(spoken(count: count, goal: goal, miles: miles))
        .accessibilityHint("Opens steps")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
        .task {
            // Reads only: Home never asks for Health access.
            if !steps.hasTodayReading { await steps.refresh() }
        }
    }

    private func subLine(count: Int, goal: Int, size: CGFloat) -> Text {
        if !steps.hasTodayReading { return HomeSubLine.make(amount: "", rest: "No reading today", size: size) }
        if steps.kind == .save { return HomeSubLine.make(amount: "", rest: "Day saved", size: size) }
        if goal <= 0 { return HomeSubLine.make(amount: "", rest: "Goal paused", size: size) }
        if NotificationPlanner.isSuppressed { return HomeSubLine.make(amount: "", rest: "Recorded today", size: size) }
        if count >= goal { return HomeSubLine.reached(size: size) }
        return HomeSubLine.make(amount: (goal - count).formatted(), rest: " to go", size: size)
    }

    private func spoken(count: Int, goal: Int, miles: String) -> String {
        guard steps.hasTodayReading else { return "No step reading available today." }
        var parts = ["\(count.formatted()) steps"]
        if steps.kind == .save { parts.append("Day saved") }
        else if goal > 0 {
            parts.append("goal \(goal.formatted())")
            if !NotificationPlanner.isSuppressed { parts.append(count >= goal ? "goal reached" : "\((goal - count).formatted()) to go") }
        } else { parts.append("Goal paused") }
        if steps.today.miles != nil { parts.append(miles.replacingOccurrences(of: " mi", with: " miles")) }
        return parts.joined(separator: ", ")
    }
}

/// Water: today's amount, the jar on the track, and the chip that adds
/// your drink (with Undo, `added`). The rest of the row opens Water.
struct HomeWaterRow: View {
    let open: () -> Void
    var added: (String) -> Void = { _ in }
    /// Health shows the same row under its own name.
    var identifier = "homeWater"
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let amount = Int(water.unit.rounded(water.todayMilliliters))
        let goal = Int(water.unit.rounded(water.goalMilliliters))
        let unit = water.unit.label
        let met = water.reachedGoal
        let sub = subLine(amount: amount, goal: goal, unit: unit, met: met, size: HomeType.size(12, type))
        HomeMeasureRow(number: amount.formatted(), unit: unit, sub: sub) {
            if !water.hasGoal {
                Image(systemName: "drop").foregroundStyle(HomeOpen.water)
            } else {
                HomeTrackPill(progress: water.progress,
                          fill: AnyShapeStyle(LinearGradient(colors: [HomeOpen.waterDeep, HomeOpen.water],
                                                             startPoint: .leading, endPoint: .trailing)),
                          ring: HomeOpen.water,
                          goal: goal > 0 ? ["\(goal) \(unit)", "\(goal)"] : []) {
                    HomeJarGlyph(fill: water.progress)
                }
            }
        } trailing: {
            chip
        }
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Water")
        .accessibilityValue(water.accessibilitySummary)
        .accessibilityAction(named: "Open water") { open() }
        .accessibilityIdentifier(identifier)
    }

    private func subLine(amount: Int, goal: Int, unit: String, met: Bool, size: CGFloat) -> Text {
        if goal <= 0 { return HomeSubLine.make(amount: "", rest: "No goal set", size: size) }
        if met { return HomeSubLine.reached(size: size) }
        return HomeSubLine.make(amount: "\(max(0, goal - amount).formatted()) \(unit)", rest: " to go", size: size)
    }

    private var chip: some View {
        Button {
            let entry: WaterEntry? = moments.perform { water.addQuick() }
            if let entry { added("Added " + water.unit.drinkLabel(entry.milliliters)) }
        } label: {
            Text(water.quickAddText)
                .font(HomeType.font(15, .semibold, type))
                .foregroundStyle(HomeOpen.chipInk)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 8)
                .frame(minWidth: 72, minHeight: 34)
                .background(HomeOpen.chip, in: .capsule)
                .frame(minHeight: Space.minHit)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(water.unit.spoken(water.quickAddMilliliters, style: .preset))")
        .accessibilityIdentifier("addWater")
    }
}

// MARK: - The glance's cards

extension View {
    /// A glance card: #101012 with a 1 pt #2E2E32 inner line, radius 22.
    func homeOpenSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: HomeOpen.cardRadius, style: .continuous)
        return background(HomeOpen.card, in: shape)
            .overlay { shape.strokeBorder(HomeOpen.cardLine, lineWidth: 1) }
    }
}

/// A card's label: 11 Bold caps +9%.
struct HomeCapsLabel: View {
    let text: String
    var color: Color = HomeOpen.quiet
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let size = HomeType.size(11, type)
        Text(text)
            .font(.system(size: size, weight: .bold))
            .tracking(size * 0.09)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .lineLimit(type.isAccessibilitySize ? 2 : 1)
            .progressLine()
    }
}

/// A big number and its unit: Unbounded and 12 Semibold grey.
struct HomeNumberLine: View {
    let number: String
    let unit: String
    var size: CGFloat = 22
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(number)
                .font(HomeType.wide(size))
                .tracking(-0.045 * size)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(unit)
                .font(HomeType.font(12, .semibold, type))
                .foregroundStyle(HomeOpen.grey)
                .lineLimit(1)
        }
    }
}

/// Volume · 8 weeks: the weeks' total and its line, scaled to its own
/// zero baseline, with an open ring for this week. Day one: "No volume yet" over a dashed line.
struct HomeVolumeTile: View {
    /// Each week's volume in the display unit, oldest first.
    let weeks: [Int]
    let unit: String
    let tier: HomeTier
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let total = weeks.reduce(0, +)
        VStack(alignment: .leading, spacing: 0) {
            HomeCapsLabel(text: "Volume · 8 weeks").homeLine()
            if total > 0 {
                HomeNumberLine(number: HomeGlance.shortVolume(total), unit: unit).homeLine()
                    .padding(.top, 5)
                HomeSubLine.make(amount: HomeGlance.shortVolume(weeks.last ?? 0), rest: " this week so far",
                                 size: HomeType.size(12, type)).homeLine()
                    .padding(.top, 1)
                Spacer(minLength: 8)
                chart(dashed: false)
            } else {
                Text("No volume yet").homeLine()
                    .font(HomeType.font(16, .semibold, type))
                    .foregroundStyle(Color.white)
                    .padding(.top, 7)
                Text("A weighted lift starts the line.").homeLine()
                    .font(HomeType.font(12, .semibold, type))
                    .foregroundStyle(HomeOpen.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
                Spacer(minLength: 8)
                chart(dashed: true)
            }
        }
        .padding(.top, 15)
        .padding(.horizontal, 16)
        .padding(.bottom, 136 - tier.chartBaseline)
        .frame(maxWidth: .infinity, minHeight: tier.tileHeight, alignment: .topLeading)
        .homeOpenSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Volume, 8 weeks")
        .accessibilityValue(total > 0 ? "\(total.formatted()) \(unit)" : "No volume yet")
    }

    /// The line over its baseline; the baseline is the frame's foot.
    private func chart(dashed: Bool) -> some View {
        let height = tier.chartSpan - 10
        return Canvas { ctx, size in
            let base = size.height
            var rule = Path()
            rule.move(to: CGPoint(x: 0, y: base - 0.5))
            rule.addLine(to: CGPoint(x: size.width, y: base - 0.5))
            if dashed {
                ctx.stroke(rule, with: .color(Color.white.opacity(0.18)),
                           style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 5]))
                return
            }
            ctx.stroke(rule, with: .color(Color.white.opacity(0.09)), lineWidth: 1)
            let ys = HomeGlance.chart(weeks, baseline: base, span: height - 6)
            guard ys.count > 1 else { return }
            let step = (size.width - 6) / CGFloat(ys.count - 1)
            let points = ys.enumerated().map { CGPoint(x: 3 + CGFloat($0.offset) * step, y: $0.element) }
            var line = Path()
            line.addLines(Array(points.dropLast()))
            ctx.stroke(line, with: .color(HomeOpen.line), style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
            if let current = points.last, weeks.last != 0 {
                ctx.stroke(Path(ellipseIn: CGRect(x: current.x - 3, y: current.y - 3, width: 6, height: 6)),
                           with: .color(HomeOpen.line), lineWidth: 1.5)
            }
            if let last = points.dropLast().last {
                ctx.fill(Path(ellipseIn: CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)), with: .color(HomeOpen.line))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// One day's bar on This week.
nonisolated struct HomeWeekBar: Equatable, Sendable, Identifiable {
    nonisolated enum Kind: Equatable, Sendable {
        /// Sets saved that day: green.
        case trained
        /// No workout: a small dark square.
        case none
        /// Today, planned and not done yet: outlined at its planned sets.
        case planned
        /// Today, a rest day: the small square, ringed.
        case rest
    }
    let index: Int
    let letter: String
    let sets: Int
    let kind: Kind
    let isToday: Bool
    var id: Int { index }
}

/// This week: the sets so far, how that compares with last week, and a
/// bar a day (gap 6) with its letter under it.
struct HomeSetsTile: View {
    let bars: [HomeWeekBar]
    /// "6" and " more than last week".
    let line: (amount: String, rest: String)
    let tier: HomeTier
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let total = bars.filter { $0.kind == .trained }.reduce(0) { $0 + $1.sets }
        VStack(alignment: .leading, spacing: 0) {
            HomeCapsLabel(text: "This week").homeLine()
            HomeNumberLine(number: "\(total)", unit: total == 1 ? "set" : "sets").homeLine()
                .padding(.top, 5)
            HomeSubLine.make(amount: line.amount, rest: line.rest, size: HomeType.size(12, type)).homeLine()
                .lineLimit(type.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.8)
                .padding(.top, 1)
            Spacer(minLength: 8)
            chart
        }
        .padding(.top, 15)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, minHeight: tier.tileHeight, alignment: .topLeading)
        .homeOpenSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week")
        .accessibilityValue("\(total) \(total == 1 ? "set" : "sets"). \(line.amount)\(line.rest)")
    }

    private var chart: some View {
        GeometryReader { g in
            let width = max(4, (g.size.width - 36) / 7)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(bars) { bar in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        barShape(bar, width: width)
                        Text(HomeGlance.letters[bar.index % 7])
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(bar.isToday ? Color.white : HomeOpen.quiet)
                            .frame(height: 13).homeLine()
                            .padding(.top, 9 - 2)
                    }
                    .frame(width: width)
                }
            }
        }
        .frame(height: 34 + 9 + 11)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func barShape(_ bar: HomeWeekBar, width: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(6, width / 2), style: .continuous)
        let ring = bar.isToday ? HomeOpen.line : Color.clear
        switch bar.kind {
        case .trained:
            shape.fill(HomeOpen.green)
                .overlay { shape.strokeBorder(ring, lineWidth: 1.5) }
                .frame(width: width, height: HomeGlance.barHeight(sets: bar.sets, width: width))
        case .planned:
            shape.strokeBorder(HomeOpen.line, lineWidth: 2)
                .frame(width: width, height: HomeGlance.barHeight(sets: bar.sets, width: width))
        case .rest, .none:
            shape.fill(HomeOpen.square)
                .overlay { shape.strokeBorder(ring, lineWidth: 1.5) }
                .frame(width: width, height: width)
        }
    }
}

/// Last 5 weeks: the count, how it compares with the five weeks before,
/// and the five weeks as a grid of squares. The whole card is one button;
/// the chevron is its cue.
struct HomeMonthCard: View {
    let month: HomeMonth
    /// No workout yet: the card says what it will show.
    let empty: Bool
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 10) {
                    HomeCapsLabel(text: "Last 5 weeks").homeLine()
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(HomeOpen.chevron)
                        .frame(width: 8, height: 13)
                }
                if empty {
                    Text("Your first workout fills this in.").homeLine()
                        .font(HomeType.font(16, .semibold, type))
                        .foregroundStyle(Color.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                    Text("Each day you train turns green.").homeLine()
                        .font(HomeType.font(12, .semibold, type))
                        .foregroundStyle(HomeOpen.grey)
                        .padding(.top, 5)
                        .padding(.bottom, 16)
                } else {
                    HomeNumberLine(number: "\(month.count)", unit: month.count == 1 ? "workout" : "workouts", size: 28).homeLine()
                        .padding(.top, 8)
                    let words = HomeGlance.monthLine(month)
                    HomeSubLine.make(amount: words.amount, rest: words.rest, size: HomeType.size(12, type)).homeLine()
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                        .padding(.bottom, 16)
                }
                letters.homeLine()
                grid.padding(.top, 6)
            }
            .padding(.top, 15)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeOpenSurface()
            .contentShape(.rect(cornerRadius: HomeOpen.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last 5 weeks")
        .accessibilityValue(spoken)
        .accessibilityHint("Opens your calendar")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("homeMonth")
    }

    private var spoken: String {
        if empty { return "Your first workout fills this in." }
        let words = HomeGlance.monthLine(month)
        let out = "\(month.count) \(month.count == 1 ? "workout" : "workouts"). \(words.amount)\(words.rest)."
        return out
    }

    private var letters: some View {
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { i in
                Text(HomeGlance.letters[i])
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(HomeOpen.quiet)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var grid: some View {
        VStack(spacing: 4) {
            ForEach(Array(month.weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 4) {
                    ForEach(week) { cell in
                        HomeMonthSquare(cell: cell)
                    }
                }
            }
        }
    }
}

/// One day of the last five weeks.
struct HomeMonthSquare: View {
    let cell: HomeMonthCell
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let fill: Color
        let ink: Color
        switch cell.kind {
        case .trained:
            fill = HomeOpen.green
            ink = HomeOpen.onGreen
        case .none, .missed:
            fill = HomeOpen.square
            ink = HomeOpen.quiet
        case .empty:
            fill = HomeOpen.empty
            ink = HomeOpen.before
        }
        return shape.fill(fill)
            .overlay {
                if cell.kind == .missed { shape.strokeBorder(Color.white.opacity(0.36), lineWidth: 1.5) }
            }
            .overlay {
                if cell.isToday { shape.strokeBorder(HomeOpen.line, lineWidth: 2) }
            }
            .overlay {
                VStack(spacing: 0) {
                    if let month = cell.month {
                        Text(month)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(ink)
                    }
                    Text("\(cell.day)")
                        .font(HomeType.font(15, .semibold, type, cap: .xxxLarge))
                        .monospacedDigit()
                        .foregroundStyle(ink)
                }
                .homeLine()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
            .overlay(alignment: .topTrailing) {
                if cell.record {
                    Circle().fill(HomeOpen.gold).frame(width: 6, height: 6).padding(5)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: .infinity)
    }
}

struct HomeLineBounds: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] { [] }

    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value += nextValue()
    }
}

private extension View {
    func homeLine() -> some View {
        anchorPreference(key: HomeLineBounds.self, value: .bounds) { [$0] }
    }
}

struct HomeSessionCard: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let flags = session.lifts.map { lift in
            let rows = session.sets[lift.id] ?? []
            return !rows.isEmpty && rows.allSatisfy(\.done)
        }
        let done = flags.filter { $0 }.count
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button {
            guard session.isActive else { return }
            Feel.selection()
            session.showsLogger = true
        } label: {
            HStack(spacing: 12) {
                Text(flags.isEmpty ? "Open workout" : "\(done) of \(flags.count) lifts done")
                    .font(HomeType.font(15, .semibold, type))
                    .foregroundStyle(.white)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                if !type.isAccessibilitySize, flags.count <= 12 {
                    HStack(spacing: 4) {
                        ForEach(flags.indices, id: \.self) { index in
                            Capsule()
                                .fill(flags[index] ? HomeOpen.green : HomeOpen.track)
                                .overlay {
                                    if !flags[index], session.lifts[index].id == session.lift.id {
                                        Capsule().strokeBorder(HomeOpen.line, lineWidth: 1.5)
                                    }
                                }
                                .frame(maxWidth: 20, maxHeight: 8)
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(HomeOpen.card, in: shape)
            .overlay { shape.strokeBorder(HomeOpen.cardLine) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .pressFeel()
        .accessibilityIdentifier("homeSessionCard")
    }
}

/// Shared 18-point workout mark on the week strip and the live bar.
struct HomeWorkoutMark: View {
    let name: String
    let color: Color

    var body: some View {
        Group {
            if name.localizedCaseInsensitiveContains("push") {
                Canvas { context, _ in
                    context.fill(Path(ellipseIn: CGRect(x: 1, y: 2, width: 4.5, height: 4.5)), with: .color(color))
                    var path = Path()
                    path.move(to: CGPoint(x: 6.5, y: 12))
                    path.addLine(to: CGPoint(x: 6.5, y: 6.5))
                    path.addLine(to: CGPoint(x: 15.8, y: 12.2))
                    context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2.7, lineCap: .round, lineJoin: .round))
                    var ground = Path()
                    ground.move(to: CGPoint(x: 1.6, y: 15))
                    ground.addLine(to: CGPoint(x: 16.2, y: 15))
                    context.stroke(ground, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                }
            } else {
                Image(systemName: name.localizedCaseInsensitiveContains("leg") ? "figure.strengthtraining.traditional" : "dumbbell.fill")
                    .resizable().scaledToFit().foregroundStyle(color)
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}
