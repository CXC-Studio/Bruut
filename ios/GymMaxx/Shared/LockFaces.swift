import SwiftUI
import WidgetKit

// Steps and Water on the Lock Screen (DESIGN.md "Lock Screen";
// widgets.html cSteps, cStepsMet, cWater, rSteps, rWater, the inline
// row). Accessories are vibrant: white and white at 26% only, on the
// system's round background; no brand. Plain views, so the app's widget
// gallery draws them too (`systemBackground` off: a 16% white disc stands
// in for AccessoryWidgetBackground, which only a widget can draw).

/// The round accessory's background.
struct LockDisc: View {
    var system = true

    var body: some View {
        if system {
            AccessoryWidgetBackground()
        } else {
            Circle().fill(Color.white.opacity(0.16))
        }
    }
}

/// `n` segments bent into a ring, 4.5 degree gaps, from 12 o'clock.
struct LockSegmentRing: View {
    let lit: Int
    var count = WidgetSegments.count
    var stroke: CGFloat = 5
    var gap: Double = 4.5

    var body: some View {
        Canvas { ctx, size in
            let d = min(size.width, size.height)
            let r = d / 2 - stroke / 2
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let step = 360 / Double(max(1, count))
            for i in 0..<count {
                var p = Path()
                p.addArc(center: c, radius: r, startAngle: .degrees(Double(i) * step + gap / 2 - 90),
                         endAngle: .degrees(Double(i + 1) * step - gap / 2 - 90), clockwise: false)
                ctx.stroke(p, with: .color(i < lit ? Color.white : Color.white.opacity(0.26)), lineWidth: stroke)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The rounded tick (`CHECK`): M2.6 7.4 l2.9 2.9 5.9-6.4 on a 14 grid.
nonisolated struct FaceCheck: Shape {
    func path(in r: CGRect) -> Path {
        let k = min(r.width, r.height) / 14
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 2.6 * k, y: r.minY + 7.4 * k))
        p.addLine(to: CGPoint(x: r.minX + 5.5 * k, y: r.minY + 10.3 * k))
        p.addLine(to: CGPoint(x: r.minX + 11.4 * k, y: r.minY + 3.9 * k))
        return p
    }
}

/// Lock Screen type: Unbounded numbers, white; small caps at 72%.
private enum LockType {
    static func number(_ text: String, _ size: CGFloat) -> some View {
        Text(text)
            .font(TileType.number(size))
            .tracking(-0.045 * size)
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: size)
    }

    static func caps(_ text: String, _ size: CGFloat, opacity: Double = 0.72) -> some View {
        Text(text.uppercased())
            .font(.system(size: size, weight: .bold))
            .tracking(size * 0.07)
            .foregroundStyle(Color.white.opacity(opacity))
            .lineLimit(1)
    }
}

// MARK: - Steps

/// Circular: the 20 segments as a ring, "7.4K" and "74%"; at the goal
/// every segment lit with a tick over "12.4K".
struct StepsCircularFace: View {
    let face: StepsFace
    var systemBackground = true

    var body: some View {
        let short = StepsTileWords.short(face.steps)
        let text = face.loaded ? short.number + short.suffix : "–"
        ZStack(alignment: .top) {
            LockDisc(system: systemBackground)
            LockSegmentRing(lit: face.loaded ? WidgetSegments.lit(face.progress) : 0)
            if face.met {
                FaceCheck()
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 16, height: 16)
                    .offset(y: 18)
                LockType.number(text, 13).frame(maxWidth: 50).offset(y: 37)
            } else {
                LockType.number(text, 16).frame(maxWidth: 52).offset(y: 24)
                LockType.caps(face.saved ? "Saved" : face.loaded && face.goal > 0 ? "\(StepsWidgetWords.percent(steps: face.steps, goal: face.goal))%" : "Steps", 9)
                    .offset(y: 43)
            }
        }
        .frame(width: 72, height: 72)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StepsWidgetSpeech.line(face))
    }
}

/// Rectangular: STEPS and the percent, the number, 20 segments 9 tall,
/// evenly spaced down the widget's height (`LockRows`).
struct StepsRectangularFace: View {
    let face: StepsFace
    /// The gallery's "before": the number's old fixed top (20). Nil is the
    /// even spacing every widget draws.
    var numberTop: CGFloat? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                HStack {
                    LockType.caps("Steps", 11)
                    Spacer(minLength: 4)
                    LockType.caps(!face.loaded ? "–" : face.saved ? "Saved" : face.goal == 0 ? "Paused" : face.met ? "Goal met"
                                  : "\(StepsWidgetWords.percent(steps: face.steps, goal: face.goal))%", 11)
                }
                .frame(width: geo.size.width)
                .offset(y: LockRows.capsTop)
                LockType.number(face.loaded ? face.steps.formatted() : "–", LockRows.number)
                    .offset(y: numberTop ?? LockRows.numberTop(height: geo.size.height))
                FaceSegments(lit: face.loaded ? WidgetSegments.lit(face.progress) : 0, height: LockRows.bar,
                             on: .white, off: Color.white.opacity(0.26))
                    .frame(width: geo.size.width)
                    .offset(y: LockRows.barTop(height: geo.size.height))
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StepsWidgetSpeech.line(face))
    }
}

/// Inline: the shoe and "7,412 steps".
struct StepsInlineFace: View {
    let face: StepsFace

    var body: some View {
        Label(face.loaded ? "\(face.steps.formatted()) steps" : "Steps · open Bruut", systemImage: "shoe.fill")
    }
}

// MARK: - Water

/// Circular: the bottle's silhouette filled to its level, "58" over "OZ".
/// On the Lock Screen the whole disc adds your drink (WaterWidget).
struct WaterCircularFace: View {
    let face: WaterFace
    var systemBackground = true

    var body: some View {
        ZStack(alignment: .topLeading) {
            LockDisc(system: systemBackground)
            MiniBottle(level: face.loaded ? min(1, face.progress) : 0)
                .frame(width: 21, height: 42)
                .offset(x: 16, y: 14)
            VStack(alignment: .leading, spacing: 3) {
                LockType.number(face.loaded ? face.amount.formatted() : "–", 17)
                    .frame(maxWidth: 28, alignment: .leading)
                LockType.caps(face.unit, 9.5, opacity: 0.7)
            }
            .offset(x: 40, y: 20)
        }
        .frame(width: 72, height: 72)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WaterWidgetSpeech.line(face))
    }
}

/// Rectangular: WATER and the goal, "58 oz", 20 segments by the level,
/// spaced as Steps' is, so the pair match.
struct WaterRectangularFace: View {
    let face: WaterFace

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                HStack {
                    LockType.caps("Water", 11)
                    Spacer(minLength: 4)
                    LockType.caps(!face.loaded ? "–" : face.goal == 0 ? "Paused" : face.met ? "Goal met" : "of \(face.goal.formatted()) \(face.unit)", 11)
                }
                .frame(width: geo.size.width)
                .offset(y: LockRows.capsTop)
                LockType.number(face.loaded ? "\(face.amount.formatted()) \(face.unit)" : "–", LockRows.number)
                    .offset(y: LockRows.numberTop(height: geo.size.height))
                FaceSegments(lit: face.loaded ? WidgetSegments.lit(face.progress) : 0, height: LockRows.bar,
                             on: .white, off: Color.white.opacity(0.26))
                    .frame(width: geo.size.width)
                    .offset(y: LockRows.barTop(height: geo.size.height))
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WaterWidgetSpeech.line(face))
    }
}

/// Inline: the drop and "58 of 100 oz".
struct WaterInlineFace: View {
    let face: WaterFace

    var body: some View {
        Label(!face.loaded ? "Water · open Bruut" : face.goal > 0 ? "\(face.amount.formatted()) of \(face.goal.formatted()) \(face.unit)" : "\(face.amount.formatted()) \(face.unit) logged",
              systemImage: "drop.fill")
    }
}

/// The Lock Screen's bottle (`miniBottle`): its outline, filled white to
/// the level.
struct MiniBottle: View {
    let level: Double

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            var p = Path()
            p.move(to: CGPoint(x: w * 0.32, y: 1.5))
            p.addLine(to: CGPoint(x: w * 0.68, y: 1.5))
            p.addLine(to: CGPoint(x: w * 0.68, y: h * 0.17))
            p.addCurve(to: CGPoint(x: w - 1.5, y: h * 0.33), control1: CGPoint(x: w * 0.68, y: h * 0.22),
                       control2: CGPoint(x: w - 1.5, y: h * 0.24))
            p.addLine(to: CGPoint(x: w - 1.5, y: h - 4))
            p.addQuadCurve(to: CGPoint(x: w - 4, y: h - 1.5), control: CGPoint(x: w - 1.5, y: h - 1.5))
            p.addLine(to: CGPoint(x: 4, y: h - 1.5))
            p.addQuadCurve(to: CGPoint(x: 1.5, y: h - 4), control: CGPoint(x: 1.5, y: h - 1.5))
            p.addLine(to: CGPoint(x: 1.5, y: h * 0.33))
            p.addCurve(to: CGPoint(x: w * 0.32, y: h * 0.17), control1: CGPoint(x: 1.5, y: h * 0.24),
                       control2: CGPoint(x: w * 0.32, y: h * 0.22))
            p.closeSubpath()
            let y0 = h * 0.22
            let f = CGFloat(level.isFinite ? min(1, max(0, level)) : 0)
            let top = y0 + (h - y0 - 2) * (1 - f)
            var water = ctx
            water.clip(to: p)
            water.fill(Path(CGRect(x: 0, y: top, width: w, height: h)), with: .color(.white))
            ctx.stroke(p, with: .color(.white), lineWidth: 1.6)
        }
        .accessibilityHidden(true)
    }
}
