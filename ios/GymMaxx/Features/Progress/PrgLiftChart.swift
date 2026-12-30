import SwiftUI

/// The lift page's chart (mockups/app-v1 src/c-pages2.js LIFTCHART): one
/// point per session on a time axis, joined by a white line; a session that
/// saved a record wears the gold medal; the newest point is larger;
/// the scale is labelled on the right; a goal is a dashed line with its
/// number. Drag or tap to hold a session.
struct PrgLiftChart: View {
    let points: [LiftSeries.Point]
    /// The held point's index; nil when nothing is held.
    let held: Int?
    var goal: Double? = nil
    /// The point under the finger (nil keeps the held one), and whether the
    /// finger is still down.
    let pick: (Int?, Bool) -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        GeometryReader { g in
            let factor = HomeType.factor(type)
            let labelWidth = PrgLiftScale.gutter(points.map(\.value), goal: goal, factor: factor)
            let top: CGFloat = goal == nil ? 10 : 20
            let plot = CGRect(x: 6, y: top, width: max(1, g.size.width - labelWidth - 12), height: max(1, g.size.height - top - 8))
            let scale = PrgLiftScale.make(points.map(\.value), goal: goal)
            let xs = PrgLiftScale.xs(points.map(\.date), in: plot)
            let ys = points.map { scale.y($0.value, in: plot) }
            let named = PrgLiftScale.named(scale.guides.map { scale.y($0, in: plot) },
                                           goal: goal.map { scale.y($0, in: plot) }, factor: factor)
            ZStack(alignment: .topLeading) {
                canvas(scale: scale, plot: plot, xs: xs, ys: ys)
                ForEach(Array(scale.guides.enumerated()), id: \.element) { i, v in
                    if named.contains(i) {
                        Text(PrgLiftScale.label(v))
                            .font(BruutFont.text(11, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .monospacedDigit()
                            .fixedSize()
                            .position(x: g.size.width - labelWidth / 2 + 2, y: scale.y(v, in: plot))
                    }
                }
                if let goal {
                    Text(PrgLiftScale.label(goal))
                        .font(BruutFont.text(11, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .monospacedDigit()
                        .fixedSize()
                        .position(x: g.size.width - labelWidth / 2 + 2, y: scale.y(goal, in: plot))
                    Text("goal")
                        .font(BruutFont.text(11, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                        .fixedSize()
                        .position(x: plot.minX + 14, y: scale.y(goal, in: plot) - 9)
                }
                ForEach(points.indices, id: \.self) { i in
                    if points[i].session.record {
                        BruutMedal(size: i == held || i == points.count - 1 ? 14 : 11, ring: BruutColor.surface)
                            .position(x: xs[i], y: ys[i])
                    }
                }
            }
            .contentShape(.rect)
            // A tap holds the session under it; a sideways drag runs along
            // the sessions (an up or down drag scrolls the page), as on the
            // training heatmap.
            .onTapGesture(coordinateSpace: .local) { point in pick(PrgLiftScale.nearest(point.x, xs), false) }
            .simultaneousGesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { v in
                        guard abs(v.translation.width) > abs(v.translation.height) else { return }
                        pick(PrgLiftScale.nearest(v.location.x, xs), true)
                    }
                    .onEnded { _ in pick(nil, false) }
            )
        }
    }

    private func canvas(scale: PrgLiftScale, plot: CGRect, xs: [CGFloat], ys: [CGFloat]) -> some View {
        let points = points
        let held = held
        let goal = goal
        let hair = BruutColor.hair
        let ink = BruutColor.text
        let quiet = BruutColor.grey2
        return Canvas { c, size in
            for v in scale.guides {
                let y = scale.y(v, in: plot)
                var line = Path()
                line.move(to: CGPoint(x: plot.minX - 6, y: y))
                line.addLine(to: CGPoint(x: plot.maxX + 6, y: y))
                c.stroke(line, with: .color(v == scale.guides.first ? hair : hair.opacity(0.5)), lineWidth: 1)
            }
            if let goal {
                let y = scale.y(goal, in: plot)
                var line = Path()
                line.move(to: CGPoint(x: plot.minX - 6, y: y))
                line.addLine(to: CGPoint(x: plot.maxX + 6, y: y))
                c.stroke(line, with: .color(ink.opacity(0.42)), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            }
            if let h = held, xs.indices.contains(h) {
                var line = Path()
                line.move(to: CGPoint(x: xs[h], y: plot.minY - 4))
                line.addLine(to: CGPoint(x: xs[h], y: plot.maxY))
                c.stroke(line, with: .color(quiet), lineWidth: 1)
            }
            if points.count > 1 {
                var path = Path()
                for i in points.indices {
                    let p = CGPoint(x: xs[i], y: ys[i])
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                c.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
            // A new high that saved no record is a larger dot, never a medal.
            for i in points.indices where !points[i].session.record {
                let last = i == points.count - 1
                let r: CGFloat = last || i == held || points[i].best ? 3.4 : 2.2
                c.fill(Path(ellipseIn: CGRect(x: xs[i] - r, y: ys[i] - r, width: 2 * r, height: 2 * r)), with: .color(ink))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The lift chart's scale: round guides on the right, the goal inside it.
struct PrgLiftScale {
    let lo: Double
    let hi: Double
    let guides: [Double]

    static func make(_ values: [Double], goal: Double?) -> PrgLiftScale {
        let all = values + (goal.map { [$0] } ?? [])
        guard let minV = all.min(), let maxV = all.max() else { return PrgLiftScale(lo: 0, hi: 1, guides: []) }
        let span = max(maxV - minV, max(1, maxV * 0.05))
        let steps: [Double] = [1, 2, 5, 10, 20, 25, 50, 100, 200, 250, 500, 1_000, 2_000, 5_000, 10_000, 20_000, 50_000]
        var step = steps.last ?? 1
        for s in steps where span / s <= 4 {
            step = s
            break
        }
        let lo = max(0, ((minV - step * 0.3) / step).rounded(.down) * step)
        var hi = (maxV / step).rounded(.up) * step
        if hi <= lo { hi = lo + step }
        var guides: [Double] = []
        var v = lo
        while v <= hi + 0.0001, guides.count < 8 {
            guides.append(v)
            v += step
        }
        return PrgLiftScale(lo: lo, hi: hi, guides: guides)
    }

    func y(_ v: Double, in plot: CGRect) -> CGFloat {
        let t = (v - lo) / max(0.0001, hi - lo)
        return plot.maxY - plot.height * CGFloat(t)
    }

    /// Time positions; a single session sits in the middle.
    static func xs(_ dates: [Date], in plot: CGRect) -> [CGFloat] {
        guard let a = dates.first, let b = dates.last, b > a else { return dates.map { _ in plot.midX } }
        let span = b.timeIntervalSince(a)
        return dates.map { plot.minX + plot.width * CGFloat($0.timeIntervalSince(a) / span) }
    }

    static func nearest(_ x: CGFloat, _ xs: [CGFloat]) -> Int? {
        xs.indices.min { abs(xs[$0] - x) < abs(xs[$1] - x) }
    }

    /// The room the scale's labels take at the right: 32, or more when the
    /// text or a label is larger.
    static func gutter(_ values: [Double], goal: Double?, factor: CGFloat) -> CGFloat {
        let names = make(values, goal: goal).guides.map(label) + (goal.map { [label($0)] } ?? [])
        let longest = names.map(\.count).max() ?? 0
        return max(32, CGFloat(longest) * 7 * factor + 6)
    }

    /// The guides that print their number, by index: none within a line of
    /// the goal's own number, nor of the one printed under it.
    static func named(_ ys: [CGFloat], goal: CGFloat?, factor: CGFloat) -> Set<Int> {
        let line = 14 * factor
        var kept: [CGFloat] = goal.map { [$0] } ?? []
        var out: Set<Int> = []
        for i in ys.indices where !kept.contains(where: { abs($0 - ys[i]) < line }) {
            kept.append(ys[i])
            out.insert(i)
        }
        return out
    }

    /// "240", "1.2k", "102.5".
    static func label(_ v: Double) -> String {
        if v >= 10_000 { return "\(Int((v / 1_000).rounded()))k" }
        if abs(v - v.rounded()) >= 0.05 { return Units.trim(v) }
        return "\(Int(v.rounded()))"
    }
}
