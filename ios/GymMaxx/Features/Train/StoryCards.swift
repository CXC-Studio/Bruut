import SwiftUI

// The Stories cards: 9:16 pictures of a finished workout, drawn at 360 × 640
// points and rendered at 3× (1080 × 1920). Flat black, the app's heavy
// condensed type and its rendered 3D equipment: no gradient, blur or glow.
// Instagram lays its own controls over the top 14% and the bottom 20% of a
// story, so everything that matters sits between them. Colour follows the
// app: gold only for records, green for "done", the muscle figure's own
// ramp; no coral, which is for the primary button.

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

    /// Where key content may start and must end, in points.
    static var contentTop: CGFloat { size.height * topBand + 8 }
    static var contentBottom: CGFloat { size.height * (1 - bottomBand) - 8 }

    static var pixels: CGSize { CGSize(width: size.width * scale, height: size.height * scale) }
}

/// The display face at fixed sizes. A card is a picture, so it doesn't
/// follow Dynamic Type: the same workout always makes the same card.
enum StoryType {
    static func display(_ size: CGFloat, _ weight: Font.Weight = .black) -> Font {
        Font.system(size: size, weight: weight).width(.condensed).italic()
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
                StoryPage { StorySummary(workout: workout, showsWeights: showsWeights, sticker: false) }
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
        .background(Sprint.bg)
    }
}

/// The small wordmark: quiet, never a sell.
struct StoryMark: View {
    var size: CGFloat = 14
    var opacity: Double = 0.6

    var body: some View {
        Text("BRUUT")
            .font(StoryType.display(size, .black))
            .tracking(size * 0.12)
            .foregroundStyle(Color.white.opacity(opacity))
            .lineLimit(1)
            .fixedSize()
    }
}

/// The small caps line over a card's title, with the wordmark on the right.
private struct StoryHeader: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text)
                .font(StoryType.text(11, .bold))
                .tracking(1.1)
                .textCase(.uppercase)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            StoryMark()
        }
    }
}

// MARK: - Summary

/// Name, date, time, volume and sets, the top set on its real equipment,
/// then the lifts. The sticker is the same with no background and room
/// for every lift.
private struct StorySummary: View {
    let workout: StoryWorkout
    let showsWeights: Bool
    let sticker: Bool

    /// Secondary text: grey on black, near-white over someone's photo.
    private var soft: Color { sticker ? Color.white.opacity(0.85) : Sprint.muted }

    /// Fewer rows under a two-line name, so nothing reaches Instagram's band.
    private var maxLifts: Int {
        if sticker { return 8 }
        return workout.title.count > 12 ? 3 : 4
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StoryHeader(text: "Workout complete · \(Day.header(workout.date))", color: sticker ? Color.white : Sprint.green)
            Text(workout.title)
                .font(StoryType.display(46))
                .textCase(.uppercase)
                .lineLimit(2)
                .minimumScaleFactor(0.55)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    if let time = workout.durationText {
                        stat("Time", time.uppercased())
                    }
                    if workout.volume > 0 {
                        stat("Volume", "\(workout.volume.grouped) LB")
                    }
                    stat(workout.sets == 1 ? "Set" : "Sets", "\(workout.sets)")
                }
                Spacer(minLength: 0)
                if showsWeights, let f = workout.feature {
                    VStack(alignment: .trailing, spacing: 4) {
                        StoryGearArt(gear: f.gear)
                            .frame(maxWidth: 160, maxHeight: 118)
                        Text("Top set")
                            .font(StoryType.text(9, .bold))
                            .tracking(0.8)
                            .textCase(.uppercase)
                            .foregroundStyle(soft)
                        Text(f.lift)
                            .font(StoryType.text(11, .semibold))
                            .foregroundStyle(soft)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(f.set)
                            .font(StoryType.display(16, .heavy))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: 170, alignment: .trailing)
                }
            }
            lifts
            Spacer(minLength: 0)
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(StoryType.text(10, .bold))
                .tracking(0.9)
                .textCase(.uppercase)
                .foregroundStyle(soft)
            Text(value)
                .font(StoryType.display(28, .heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    @ViewBuilder private var lifts: some View {
        let shown = Array(workout.lifts.prefix(maxLifts))
        let more = workout.lifts.count - shown.count
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.offset) { pair in
                    row(pair.element)
                        .overlay(alignment: .bottom) {
                            if pair.offset < shown.count - 1 || more > 0 {
                                Rectangle().fill(sticker ? Color.white.opacity(0.25) : Sprint.line).frame(height: 1)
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
            if l.record {
                GoldPlateView(compact: true).frame(width: 14)
            }
            Text(l.name)
                .font(StoryType.text(13, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Text(showsWeights ? l.detail : countLabel(l.sets, "set"))
                .font(StoryType.display(16, .heavy))
                .monospacedDigit()
                .foregroundStyle(l.record ? Sprint.gold : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
        }
        .padding(.vertical, 6)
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
            StoryHeader(text: Day.header(workout.date), color: Sprint.muted)
            Text(workout.records.count > 1 ? "New records" : "New record")
                .font(StoryType.display(46))
                .textCase(.uppercase)
                .foregroundStyle(Sprint.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let r {
                GoldPlateView(title: r.lift, detail: showsWeights ? r.set : nil)
                    .frame(width: 228)
                    .frame(maxWidth: .infinity)
                if showsWeights, let was = r.was {
                    Text(was)
                        .font(StoryType.text(14, .semibold))
                        .foregroundStyle(Sprint.muted)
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
                    .foregroundStyle(Sprint.gold)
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
            StoryHeader(text: "Muscles trained · \(Day.header(workout.date))", color: Sprint.muted)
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
                        Text("\(MuscleShade.setsText(pair.element.sets)) \(pair.element.sets == 1 ? "set" : "sets")")
                            .font(StoryType.display(17, .heavy))
                            .monospacedDigit()
                    }
                    .padding(.vertical, 5)
                    .overlay(alignment: .bottom) {
                        if pair.offset < top.count - 1 {
                            Rectangle().fill(Sprint.line).frame(height: 1)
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
                .font(StoryType.display(112))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            Text(h.unit)
                .font(StoryType.text(14, .bold))
                .tracking(1.6)
                .textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
            Text(line)
                .font(StoryType.text(13, .semibold))
                .foregroundStyle(Color.white.opacity(0.85))
                .lineLimit(2)
                .padding(.top, 6)
            Spacer(minLength: 0)
            StoryMark(size: 22, opacity: 0.9)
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

// MARK: - Equipment

/// The rendered 3D bar or dumbbells, loaded with the real top set. Still:
/// a card is a picture.
struct StoryGearArt: View {
    let gear: StoryWorkout.Gear

    var body: some View {
        switch gear {
        case .barbell(let perSide, let bar):
            BarbellLoadView(perSide: perSide, barWeight: bar, animated: false)
        case .dumbbells(let weight, let pair):
            DumbbellArtView(weight: weight, pair: pair)
        }
    }
}
