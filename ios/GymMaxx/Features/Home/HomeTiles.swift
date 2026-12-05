import SwiftUI

// Home's two summary tiles, the same size so they read as a pair. Each
// shows the day at a glance; a tap opens its full screen (Steps, the water
// tracker) for the hourly detail.

// MARK: - Kicker

/// The small caps over a block, with a chevron when the block opens
/// something: "STEPS TODAY ›".
struct HomeKicker: View {
    let text: String
    var chevron = false
    var color: Color = Sprint.muted

    var body: some View {
        HStack(spacing: 5) {
            Text(text)
                .font(HomeLook.kicker)
                .tracking(0.8)
                .textCase(.uppercase)
                .lineLimit(1)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(HomeLook.chevron)
                    .opacity(0.8)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(color)
    }
}

// MARK: - Steps

/// Steps on Home: today against the goal, the miles, a track of twenty
/// segments that fill toward the goal, what's left, and how today compares
/// with yesterday at this time. A tap opens Steps.
struct HomeStepsTile: View {
    var open: () -> Void
    @State private var steps = StepsStore.shared

    var body: some View {
        let count = steps.count
        let goal = steps.goal.goal
        let loaded = steps.loaded
        let miles = steps.today.miles
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    HomeKicker(text: "Steps today", chevron: true)
                    Spacer(minLength: Space.g2)
                    HomeKicker(text: "Distance")
                }
                HStack(alignment: .firstTextBaseline) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(loaded ? count.formatted() : "–")
                            .font(HomeLook.tileNumber)
                            .contentTransition(.numericText())
                        if goal > 0 {
                            Text("/ \(goal.formatted())").font(HomeLook.unit).foregroundStyle(Sprint.dim)
                        }
                    }
                    Spacer(minLength: Space.g2)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(loaded ? miles.formatted(.number.precision(.fractionLength(1))) : "–")
                            .font(HomeLook.tileNumber)
                        Text("mi").font(HomeLook.unit).foregroundStyle(Sprint.dim)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, Space.g2)
                Spacer(minLength: Space.g2)
                StepSegments(progress: goal > 0 ? Double(count) / Double(goal) : 0)
                HStack(spacing: Space.g2) {
                    leftText(count: count, goal: goal)
                    Spacer(minLength: Space.g1)
                    if let shown = trend(count: count) { shown }
                }
                .font(HomeLook.note)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 10)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, Space.g5)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, minHeight: HomeLook.tileHeight, alignment: .topLeading)
            .boardCard()
            .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steps today")
        .accessibilityValue(spoken(count: count, goal: goal, miles: miles))
        .accessibilityHint("Opens steps")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("homeSteps")
    }

    @ViewBuilder
    private func leftText(count: Int, goal: Int) -> some View {
        if goal <= 0 {
            Text("Goal paused").foregroundStyle(Sprint.muted)
        } else if count >= goal {
            Text("Goal hit").fontWeight(.bold).foregroundStyle(HomeLook.ahead)
        } else {
            HStack(spacing: 4) {
                Text((goal - count).formatted()).fontWeight(.bold).foregroundStyle(Color.white)
                Text("to go").foregroundStyle(Sprint.muted)
            }
        }
    }

    /// "9% better than yesterday": against yesterday up to this time of day.
    private func trend(count: Int) -> AnyView? {
        guard let y = steps.yesterdaySoFar, y > 0, steps.loaded else { return nil }
        let pct = Int((Double(count - y) / Double(y) * 100).rounded())
        if pct > 0 {
            return AnyView(HStack(spacing: 4) {
                Image(systemName: "arrow.up.right").font(HomeLook.chevron)
                Text("\(pct)%").fontWeight(.bold)
                Text("better than yesterday")
            }
            .foregroundStyle(HomeLook.ahead))
        }
        if pct == 0 { return AnyView(Text("Same as yesterday").foregroundStyle(Sprint.muted)) }
        return AnyView(Text("\(-pct)% behind yesterday").foregroundStyle(Sprint.muted))
    }

    private func spoken(count: Int, goal: Int, miles: Double) -> String {
        var parts = ["\(count.formatted()) steps"]
        if goal > 0 { parts.append(count >= goal ? "goal hit" : "\((goal - count).formatted()) to go") }
        parts.append("\(miles.formatted(.number.precision(.fractionLength(1)))) miles")
        if let y = steps.yesterdaySoFar, y > 0 {
            let pct = Int((Double(count - y) / Double(y) * 100).rounded())
            if pct > 0 { parts.append("\(pct) percent better than yesterday") }
            if pct < 0 { parts.append("\(-pct) percent behind yesterday") }
        }
        return parts.joined(separator: ", ")
    }
}

/// Twenty short segments that fill left to right toward the goal, white on
/// the way and green once the goal is hit.
struct StepSegments: View {
    let progress: Double
    private static let count = 20

    var body: some View {
        let filled = min(1, max(0, progress)) * Double(Self.count)
        let done = progress >= 1
        HStack(spacing: 3) {
            ForEach(0..<Self.count, id: \.self) { i in
                let f = min(1, max(0, filled - Double(i)))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        HomeLook.stepEmpty
                        if done {
                            HomeLook.stepFull
                        } else if f > 0 {
                            HomeLook.stepWarm.frame(width: geo.size.width * CGFloat(f))
                        }
                    }
                }
                .clipShape(.rect(cornerRadius: 3, style: .continuous))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

// MARK: - Water

/// Water on Home: the tile fills like a glass to today's share of the goal,
/// with a slow wave on top. The percentage, what's in and what's left in
/// ounces, Undo, and your drink in one tap. A tap anywhere else opens the tracker.
struct HomeWaterTile: View {
    var open: () -> Void
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pct = Int((water.progress * 100).rounded())
        ZStack(alignment: .topLeading) {
            WaterFill(fraction: water.fillFraction, moving: !reduceMotion)
                .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.1), value: water.fillFraction)
            VStack(alignment: .leading, spacing: 0) {
                HomeKicker(text: "Water", chevron: true, color: water.fillFraction > 0.75 ? HomeLook.onWater : Sprint.muted)
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    Text("\(pct)%")
                        .font(HomeLook.tilePercent)
                        .contentTransition(.numericText())
                    Text(water.reachedGoal ? "goal hit" : "to goal").font(.subheadline.weight(.semibold))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, Space.g1)
                Spacer(minLength: Space.g2)
                HStack(spacing: Space.g2) {
                    Text("\(oz(water.todayMilliliters)) of \(oz(water.goalMilliliters)) oz · \(oz(water.remainingMilliliters)) left")
                        .font(HomeLook.note)
                        .foregroundStyle(HomeLook.onWater)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: Space.g1)
                    roundButton("arrow.uturn.backward", label: "Undo last drink", enabled: water.canUndoLast) {
                        _ = moments.perform { water.undo() }
                    }
                    .accessibilityIdentifier("homeUndoWater")
                    // One tap adds your drink, the same amount everywhere.
                    roundButton("plus", label: "Add \(water.unit.spoken(water.quickAddMilliliters, style: .preset))", enabled: true) {
                        _ = moments.perform { water.addQuick() }
                    }
                    .accessibilityIdentifier("addWater")
                }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, Space.g5)
            .padding(.top, 18)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, minHeight: HomeLook.tileHeight, alignment: .topLeading)
        .boardCard()
        .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .onTapGesture(perform: open)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Water")
        .accessibilityValue("\(pct) percent of your goal, \(oz(water.todayMilliliters)) of \(oz(water.goalMilliliters)) ounces")
        .accessibilityAction(named: "Open water") { open() }
        .accessibilityIdentifier("homeWater")
    }

    private func oz(_ ml: Double) -> String {
        Int((ml / WaterUnit.millilitersPerOunce).rounded()).formatted()
    }

    private func roundButton(_ icon: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(HomeLook.roundButton)
                .foregroundStyle(Color.white)
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.14), in: .circle)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                .frame(width: Space.minHit, height: Space.minHit)
                .contentShape(.circle)
        }
        .pressFeel()
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}

/// The water in the tile: a fill from the bottom to `fraction` of the
/// height, its top a gentle wave that drifts while motion is on.
private struct WaterFill: View {
    let fraction: Double
    let moving: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving || fraction <= 0)) { timeline in
            let phase = moving ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3) / 3 : 0
            WaveShape(fraction: fraction, phase: phase)
                .fill(HomeLook.water)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A fill whose top edge is a sine wave, two crests across the width.
private nonisolated struct WaveShape: Shape {
    var fraction: Double
    var phase: Double

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard fraction > 0 else { return p }
        let top = rect.maxY - rect.height * CGFloat(min(1, fraction))
        let amp: CGFloat = fraction >= 1 ? 0 : 3
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        var x = rect.minX
        while x <= rect.maxX {
            let t = (x - rect.minX) / max(1, rect.width)
            let y = top + amp * sin((t * 2 + CGFloat(phase)) * 2 * .pi)
            p.addLine(to: CGPoint(x: x, y: y))
            x += 4
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: top))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
