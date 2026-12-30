import SwiftUI

// The Stories cards: 9:16 pictures of a finished workout, drawn at 360 × 640
// points and rendered at 3× (1080 × 1920), plus a 1080 × 1080 square. They
// speak the widget language: the BRUUT wordmark over a hairline, the state
// as a word in its colour (TRAINED in green with the closed ring, never a
// fill), one hero numeral, lift rows in upright numerals, and records as
// gold words beside the plate. Flat black: no gradient, blur or glow.
// Instagram lays its own controls over the top 14% and the bottom 20% of a
// story, so everything that matters sits between them. Colour follows the
// app: gold only for records, green for "done", the muscle figure's own
// ramp; no primary fill, which is for the primary button.

// MARK: - Canvas

/// The card's size and the bands Instagram covers.
enum StoryCanvas {
    /// Points; `scale` times this is the exported image.
    static let size = CGSize(width: 360, height: 640)
    /// 1080 × 1920 pixels.
    static let scale: CGFloat = 3
    /// Instagram's top bar (progress, name) covers about this much.
    static let topBand: CGFloat = 0.14
    /// Its reply field and buttons cover about this much.
    static let bottomBand: CGFloat = 0.20
    /// Side margin.
    static let side: CGFloat = 28
    /// The square card's side in points: 1080 pixels at `scale`.
    static let square: CGFloat = 360

    /// Where key content may start and must end, in points.
    static var contentTop: CGFloat { size.height * topBand + 8 }
    static var contentBottom: CGFloat { size.height * (1 - bottomBand) - 8 }

    static var pixels: CGSize { CGSize(width: size.width * scale, height: size.height * scale) }
}

/// The card faces at fixed sizes. A card is a picture, so it doesn't
/// follow Dynamic Type: the same workout always makes the same card.
/// Words slant (`display`); numbers stand (`numeral`), as in the app.
enum StoryType {
    /// The condensed display face, for words: TRAINED, NEW RECORD, a name.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .black) -> Font {
        Font.system(size: size, weight: weight).width(.condensed).italic()
    }

    /// Compressed, upright, fixed-width figures: the app's numeral face.
    static func numeral(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        Font.system(size: size, weight: weight).width(.compressed).monospacedDigit()
    }

    static func text(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        Font.system(size: size, weight: weight)
    }
}

// MARK: - Card

/// One card, the same on screen and in the exported image.
struct StoryCard: View {
    let style: StoryStyle
    let workout: StoryWorkout
    let showsWeights: Bool

    var body: some View {
        Group {
            switch style {
            case .summary:
                // Build 29: the receipt's card, with the bar the set was
                // lifted on.
                StoryPage { StoryReceipt(workout: workout, showsWeights: showsWeights) }
            case .record:
                StoryPage { StoryRecord(workout: workout, showsWeights: showsWeights) }
            case .muscles:
                StoryPage { StoryMuscles(workout: workout) }
            case .minimal:
                StoryPage { StoryMinimal(workout: workout) }
            case .sticker:
                StorySummary(workout: workout, showsWeights: showsWeights, sticker: true)
                    .padding(20)
                    .frame(width: StoryCanvas.size.width)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(Color.white)
        .environment(\.colorScheme, .dark)
    }
}

/// The square card (1080 × 1080 at 3×): the summary in a square, for a post
/// or a chat.
struct StorySquareCard: View {
    let workout: StoryWorkout
    let showsWeights: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StoryBoardHeader(tag: workout.title)
            StoryState(workout: workout, soft: BruutColor.grey2, titleSize: 32, ring: .row)
            StoryHero(workout: workout, size: 52, soft: BruutColor.grey2)
            StoryLiftRows(lifts: workout.lifts, limit: 3, showsWeights: showsWeights,
                          soft: BruutColor.grey2, rule: BruutColor.hair, rowHeight: 24)
            Spacer(minLength: 0)
            StoryRecordsLine(count: workout.records.count, size: 20)
        }
        .padding(24)
        .frame(width: StoryCanvas.square, height: StoryCanvas.square, alignment: .topLeading)
        .background(BruutColor.pictureGround)
        .foregroundStyle(Color.white)
        .environment(\.colorScheme, .dark)
    }
}

/// A full 9:16 card: black, with its content kept clear of Instagram's
/// top and bottom bands.
private struct StoryPage<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.horizontal, StoryCanvas.side)
        .padding(.top, StoryCanvas.contentTop)
        .padding(.bottom, StoryCanvas.size.height - StoryCanvas.contentBottom)
        .frame(width: StoryCanvas.size.width, height: StoryCanvas.size.height, alignment: .topLeading)
        .background(BruutColor.pictureGround)
    }
}

// MARK: - Parts

/// The small wordmark: the brand's own drawing, all red; white only
/// over a photo or a coloured surface (`ink`).
struct StoryMark: View {
    var size: CGFloat = 14
    var ink: Color? = nil

    var body: some View {
        BrandWordmark(height: size * 0.72, ink: ink)
            .fixedSize()
    }
}

/// A card's header, like a widget's: the wordmark on the left, a tag on the
/// right, a hairline under them.
private struct StoryBoardHeader: View {
    let tag: String
    var soft: Color = BruutColor.grey2
    var rule: Color = BruutColor.hair
    /// Over a photo (the sticker): the wordmark in white.
    var onPhoto = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                StoryMark(size: 14, ink: onPhoto ? .white : nil)
                Spacer(minLength: 8)
                Text(tag)
                    .font(StoryType.display(14, .heavy))
                    .tracking(0.5)
                    .textCase(.uppercase)
                    .foregroundStyle(soft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Rectangle().fill(rule).frame(height: 1)
        }
    }
}

/// The state as a word in its colour: TRAINED in green with the closed
/// ring, or SAVED in steel for a session of one or two sets. No fill.
private struct StoryState: View {
    let workout: StoryWorkout
    let soft: Color
    var titleSize: CGFloat = 44
    var ring: MarkSize = .hero

    private var short: Bool { workout.sets <= 2 }

    /// "Wed, Dec 2 · 54 min · 18 sets"
    private var line: String {
        var parts = [Day.header(workout.date)]
        if let t = workout.durationText { parts.append(t) }
        parts.append(countLabel(workout.sets, "set"))
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(short ? "Saved" : "Trained")
                    .font(StoryType.display(titleSize))
                    .textCase(.uppercase)
                    .foregroundStyle(short ? BruutColor.grey1 : BruutColor.green)
                    .lineLimit(1)
                Text(line)
                    .font(StoryType.text(12, .semibold))
                    .foregroundStyle(soft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 8)
            if !short {
                ProgressRing(progress: 1, size: ring)
            }
        }
    }
}

/// The card's one big number: the volume, or the sets with no weight.
private struct StoryHero: View {
    let workout: StoryWorkout
    let size: CGFloat
    let soft: Color

    var body: some View {
        let h = workout.headline
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(h.value)
                .font(StoryType.numeral(size))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(h.unit)
                .font(StoryType.text(12, .bold))
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(soft)
                .lineLimit(1)
        }
    }
}

/// The lifts as rows: the name, then its sets and weight in numerals, gold
/// with the plate for a record.
private struct StoryLiftRows: View {
    let lifts: [StoryWorkout.LiftLine]
    let limit: Int
    let showsWeights: Bool
    let soft: Color
    let rule: Color
    var rowHeight: CGFloat = 30

    var body: some View {
        let shown = Array(lifts.prefix(limit))
        let more = lifts.count - shown.count
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.offset) { pair in
                    row(pair.element)
                        .overlay(alignment: .bottom) {
                            if pair.offset < shown.count - 1 || more > 0 {
                                Rectangle().fill(rule).frame(height: 1)
                            }
                        }
                }
                if more > 0 {
                    Text("+ \(countLabel(more, "more lift"))")
                        .font(StoryType.text(11, .semibold))
                        .foregroundStyle(soft)
                        .padding(.top, 6)
                }
            }
        }
    }

    private func row(_ l: StoryWorkout.LiftLine) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(HomeLiftName.shown(l.name))
                .font(StoryType.text(13, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            if l.record {
                BoardPlate(size: 12, color: BruutColor.gold)
            }
            Text(showsWeights ? l.detail : countLabel(l.sets, "set"))
                .font(StoryType.numeral(17))
                .foregroundStyle(l.record ? BruutColor.gold : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
        }
        .frame(minHeight: rowHeight)
    }
}

/// "2 new records" as gold words with the plate. Nothing without a record.
private struct StoryRecordsLine: View {
    let count: Int
    var size: CGFloat = 22

    var body: some View {
        if count > 0 {
            HStack(alignment: .center, spacing: 8) {
                Text(count == 1 ? "New record" : "\(count) new records")
                    .font(StoryType.display(size))
                    .textCase(.uppercase)
                    .foregroundStyle(BruutColor.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                BoardPlate(size: size, color: BruutColor.gold)
            }
        }
    }
}

// MARK: - Summary

/// The header, TRAINED with the closed ring, the hero number, the lifts,
/// and the records. The sticker is the same with no background and room
/// for every lift.
private struct StorySummary: View {
    let workout: StoryWorkout
    let showsWeights: Bool
    let sticker: Bool

    /// Secondary text: grey on black, near-white over someone's photo.
    private var soft: Color { sticker ? Color.white.opacity(0.85) : BruutColor.grey2 }
    private var rule: Color { sticker ? Color.white.opacity(0.25) : BruutColor.hair }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StoryBoardHeader(tag: workout.title, soft: soft, rule: rule, onPhoto: sticker)
            StoryState(workout: workout, soft: soft)
            StoryHero(workout: workout, size: 64, soft: soft)
            StoryLiftRows(lifts: workout.lifts, limit: sticker ? 8 : 4, showsWeights: showsWeights,
                          soft: soft, rule: rule)
            Spacer(minLength: 0)
            StoryRecordsLine(count: workout.records.count)
        }
    }
}

// MARK: - Record

/// The gold plate with the record lift engraved, what it beat, and the
/// workout. Only offered when the workout set a real record.
private struct StoryRecord: View {
    let workout: StoryWorkout
    let showsWeights: Bool

    var body: some View {
        let r = workout.record
        VStack(alignment: .center, spacing: 12) {
            StoryBoardHeader(tag: Day.header(workout.date))
            Text(workout.records.count > 1 ? "New records" : "New record")
                .font(StoryType.display(46))
                .textCase(.uppercase)
                .foregroundStyle(BruutColor.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let r {
                GoldPlateView(title: HomeLiftName.shown(r.lift), detail: showsWeights ? r.set : nil)
                    .frame(width: 228)
                    .frame(maxWidth: .infinity)
                if showsWeights, let was = r.was {
                    Text(was)
                        .font(StoryType.text(14, .semibold))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            Text("\(workout.title) · \(Day.header(workout.date))")
                .font(StoryType.text(13, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if workout.records.count > 1 {
                Text("+ \(countLabel(workout.records.count - 1, "more record")) this workout")
                    .font(StoryType.text(12, .semibold))
                    .foregroundStyle(BruutColor.gold)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Muscles

/// The muscle figure, front and back, painted with this workout's hard
/// sets on the map's own scale, and the muscles worked most.
private struct StoryMuscles: View {
    let workout: StoryWorkout

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StoryBoardHeader(tag: "Muscles trained · \(Day.header(workout.date))")
            Text(workout.title)
                .font(StoryType.display(38))
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            HStack(spacing: 18) {
                StoryMuscleFigure(side: .front, sets: workout.muscles)
                StoryMuscleFigure(side: .back, sets: workout.muscles)
            }
            .frame(height: 196)
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 0) {
                let top = Array(workout.trainedMuscles.prefix(3))
                ForEach(Array(top.enumerated()), id: \.offset) { pair in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(MuscleShade.color(MuscleShade.tone(sets: pair.element.sets)))
                            .frame(width: 10, height: 10)
                        Text(pair.element.muscle.name)
                            .font(StoryType.text(14, .semibold))
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(MuscleShade.setsText(pair.element.sets))
                            .font(StoryType.numeral(18))
                        Text(pair.element.sets == 1 ? "set" : "sets")
                            .font(StoryType.text(10, .bold))
                            .tracking(0.8)
                            .textCase(.uppercase)
                            .foregroundStyle(BruutColor.grey2)
                    }
                    .padding(.vertical, 5)
                    .overlay(alignment: .bottom) {
                        if pair.offset < top.count - 1 {
                            Rectangle().fill(BruutColor.hair).frame(height: 1)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// One side of the muscle map's figure, drawn from the same anatomy and
/// paint as Home's, coloured by one workout's sets.
struct StoryMuscleFigure: View {
    let side: MuscleSide
    let sets: [Muscle: Double]

    var body: some View {
        // Built here, outside the Canvas: its closure can't read main-actor state.
        let paint = makePaint()
        Canvas { ctx, size in
            paint.draw(&ctx, size: size)
        }
        .aspectRatio(CGFloat(MuscleArt.aspect), contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func makePaint() -> MusclePaint {
        let shapes = MuscleShapes.shapes(side)
        var colours: [Color] = []
        for p in shapes {
            if let m = p.muscle {
                colours.append(MuscleShade.color(MuscleShade.tone(sets: sets[m] ?? 0)))
            } else {
                colours.append(MuscleShade.neutral)
            }
        }
        return MusclePaint(body: MuscleShapes.body(side), shapes: shapes, fills: colours, markers: [],
                           picked: Array(repeating: false, count: shapes.count),
                           bodyColour: MuscleShade.body, markerColour: MuscleShade.marker)
    }
}

// MARK: - Minimal

/// One big number on black, the workout under it, and the wordmark.
private struct StoryMinimal: View {
    let workout: StoryWorkout

    var body: some View {
        let h = workout.headline
        VStack(alignment: .leading, spacing: 10) {
            Spacer(minLength: 0)
            Text(h.value)
                .font(StoryType.numeral(112))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            Text(h.unit)
                .font(StoryType.text(14, .bold))
                .tracking(1.6)
                .textCase(.uppercase)
                .foregroundStyle(BruutColor.grey2)
            Text(line)
                .font(StoryType.text(13, .semibold))
                .foregroundStyle(Color.white.opacity(0.85))
                .lineLimit(2)
                .padding(.top, 6)
            Spacer(minLength: 0)
            StoryMark(size: 22)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Push Day · Wed, Dec 2 · 52 min"
    private var line: String {
        var parts = [workout.title, Day.header(workout.date)]
        if let t = workout.durationText { parts.append(t) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Receipt (build 29)

/// The finish receipt as a card: the //B mark and "Workout 59", the day,
/// the bar the top set was lifted on (`StoryWorkout.bar(for:)`: an EZ curl
/// on the EZ bar, a trap-bar day on the trap bar), the record in gold with
/// its plates in words, and min · sets · lb. Flat black, no glow.
private struct StoryReceipt: View {
    let workout: StoryWorkout
    let showsWeights: Bool

    var body: some View {
        let record = workout.record
        let feature = workout.feature
        VStack(alignment: .leading, spacing: 0) {
            LoadedMarkShape()
                .fill(BruutColor.red)
                .frame(width: 34, height: 34 * LoadedMark.aspect)
            Text.tight(workout.number.map { "Workout \($0)" } ?? workout.title, -1.4)
                .font(BruutFont.wide(34, .large))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 14)
            Text("\(workout.title) · \(Day.header(workout.date))")
                .font(StoryType.text(13, .medium))
                .foregroundStyle(BruutColor.grey1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 2)
            if showsWeights, let feature {
                StoryGearArt(gear: feature.gear)
                    .frame(maxWidth: .infinity)
                    .frame(height: 190)
                    .padding(.top, 8)
            } else {
                Spacer(minLength: 24)
            }
            if let record {
                Text("New record")
                    .font(StoryType.text(13, .semibold))
                    .foregroundStyle(BruutColor.gold)
                Text(HomeLiftName.shown(record.lift))
                    .font(StoryType.text(15, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 2)
                if showsWeights, let set = record.set {
                    Text(DoneView.bare(set))
                        .font(BruutFont.wide(32, .large))
                        .foregroundStyle(BruutColor.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.top, 2)
                }
            } else if showsWeights, let feature {
                Text(HomeLiftName.shown(feature.lift))
                    .font(StoryType.text(15, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(DoneView.bare(feature.set))
                    .font(BruutFont.wide(28, .large))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.top, 2)
            }
            if showsWeights, let words = Self.under(record: record, feature: feature) {
                Text(words)
                    .font(StoryType.text(12, .medium))
                    .foregroundStyle(BruutColor.grey2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 2)
            }
            Spacer(minLength: 12)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let minutes = workout.duration.map({ Int(($0 / 60).rounded()) }) {
                    number("\(minutes)", "min")
                    Spacer(minLength: 4)
                }
                number("\(workout.sets)", workout.sets == 1 ? "set" : "sets")
                if workout.volume > 0 {
                    Spacer(minLength: 4)
                    number(Units.whole(workout.volume).grouped, Units.current.symbol)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func number(_ value: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(BruutFont.wide(20, .large))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(unit)
                .font(StoryType.text(11, .medium))
                .foregroundStyle(BruutColor.grey2)
        }
    }

    /// "45 + 45 + 10 + 2.5 a side"; nil for dumbbells.
    /// The words under the set shown: its plates, or "each hand".
    private static func under(record: StoryWorkout.Record?, feature: StoryWorkout.Feature?) -> String? {
        if record == nil || record?.lift == feature?.lift, let words = feature.flatMap({ plates($0.gear) }) { return words }
        let set = record != nil ? record?.set : feature?.set
        return set.map(DoneView.eachHand) == true ? "each hand" : nil
    }

    static func plates(_ gear: StoryWorkout.Gear) -> String? {
        guard case .barbell(let perSide, _, _) = gear, !perSide.isEmpty else { return nil }
        return perSide.map { Units.trim($0) }.joined(separator: " + ") + " a side"
    }
}

// MARK: - Equipment

/// The rendered 3D bar or dumbbells, loaded with the real top set. Still:
/// a card is a picture. On the Share page the plates seat one at a time
/// (`storySeated`, heaviest first); the exported image has them all.
struct StoryGearArt: View {
    let gear: StoryWorkout.Gear
    @Environment(\.storySeated) private var seated

    var body: some View {
        switch gear {
        case .barbell(let perSide, let bar, let type):
            BarbellLoadView(perSide: seated.map { Array(perSide.prefix($0)) } ?? perSide, barWeight: bar, bar: type,
                            animated: seated != nil)
        case .dumbbells(let weight, let pair):
            DumbbellArtView(pounds: weight, pair: pair)
        }
    }
}

extension EnvironmentValues {
    /// How many plates a side the Share page's card has seated so far;
    /// nil draws them all (the exported image, every other card).
    @Entry var storySeated: Int? = nil
}
