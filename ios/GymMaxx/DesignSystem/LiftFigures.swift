import SwiftUI

extension LiftFigures {
    /// One drawing op on the 24 grid.
    nonisolated enum Op: Equatable {
        case head(CGPoint)
        case limb([CGPoint])
        case gear([CGPoint])
        case plate(CGRect)
        case disc(CGPoint, CGFloat)
    }

    /// The figure's key for a lift: the map, then the name's words, then the
    /// lift's movement, then the arms-out figure.
    static func key(for name: String) -> String {
        let shown = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let key = byName[shown] { return key }
        if let key = byName.first(where: { $0.key.caseInsensitiveCompare(shown) == .orderedSame })?.value { return key }
        let n = shown.lowercased()
        let words: [(String, String)] = [
            ("bench", "@bench"), ("incline", "incdb"), ("fly", "dbfly"), ("push-up", "@push"), ("pushup", "@push"),
            ("overhead", "@press"), ("ohp", "@press"), ("shoulder press", "machshoulder"), ("press", "@press"),
            ("pulldown", "pulldown"), ("pull-up", "@pull"), ("chin", "@pull"), ("row", "row"), ("face pull", "facepull"),
            ("deadlift", "@deadlift"), ("rdl", "@lower"), ("squat", "@squat"), ("leg press", "legpress"),
            ("lunge", "@legs"), ("step", "@legs"), ("leg", "legpress"), ("calf", "@lower"), ("thrust", "@lower"),
            ("hammer", "hammer"), ("curl", "bbcurl"), ("pushdown", "pushdown"), ("tricep", "pushdown"),
            ("extension", "ohtri"), ("skull", "skull"), ("dip", "@upper"), ("raise", "@generic"),
            ("crunch", "@core"), ("plank", "@core"), ("core", "@core"), ("carry", "@generic"),
        ]
        if let hit = words.first(where: { n.contains($0.0) }) { return hit.1 }
        return "@generic"
    }

    /// A workout's figure (icons.js `typeOf`): the earliest keyword in its
    /// short name (before " · "), then in the whole name, else arms out.
    static func dayKey(for name: String) -> String {
        let words: [(String, String)] = [("push", "@push"), ("pull", "@pull"), ("leg", "@legs"), ("squat", "@squat"),
                                         ("bench", "@bench"), ("deadlift", "@deadlift"), ("press", "@press"),
                                         ("upper", "@upper"), ("lower", "@lower"), ("full", "@full"), ("arm", "@arms"),
                                         ("core", "@core"), ("abs", "@core")]
        func earliest(_ text: String) -> String? {
            let t = text.lowercased()
            return words.compactMap { w in t.range(of: w.0).map { (t.distance(from: t.startIndex, to: $0.lowerBound), w.1) } }
                .min { $0.0 < $1.0 }?.1
        }
        let short = name.components(separatedBy: " · ").first ?? name
        return earliest(short) ?? earliest(name) ?? "@generic"
    }

    /// The parsed ops for a key, unknown keys as the arms-out figure.
    static func ops(_ key: String) -> [Op] {
        if let cached = cache.value(key) { return cached }
        let parsed = parse(source[key] ?? source["@generic"] ?? "")
        cache.store(key, parsed)
        return parsed
    }

    static func ops(forLift name: String) -> [Op] { ops(key(for: name)) }

    static func parse(_ text: String) -> [Op] {
        text.split(separator: ";").compactMap { item -> Op? in
            let parts = item.split(separator: " ")
            guard let kind = parts.first else { return nil }
            let n = parts.dropFirst().compactMap { Double($0) }.map { CGFloat($0) }
            func points() -> [CGPoint] {
                stride(from: 0, to: n.count - 1, by: 2).map { CGPoint(x: n[$0], y: n[$0 + 1]) }
            }
            switch kind {
            case "h" where n.count >= 2: return .head(CGPoint(x: n[0], y: n[1]))
            case "l": return .limb(points())
            case "g": return .gear(points())
            case "p" where n.count >= 4:
                return .plate(CGRect(x: n[0] - n[2] / 2, y: n[1] - n[3] / 2, width: n[2], height: n[3]))
            case "c" where n.count >= 3: return .disc(CGPoint(x: n[0], y: n[1]), n[2])
            default: return nil
            }
        }
    }

    /// Parsed figures, read from the main thread and widgets alike.
    nonisolated private final class Cache: @unchecked Sendable {
        private var items: [String: [Op]] = [:]
        private let lock = NSLock()
        func value(_ key: String) -> [Op]? { lock.lock(); defer { lock.unlock() }; return items[key] }
        func store(_ key: String, _ ops: [Op]) { lock.lock(); items[key] = ops; lock.unlock() }
    }
    private static let cache = Cache()
}

/// A lift's figure, drawn in the current foreground colour on a 24 grid
/// scaled to the frame.
struct LiftFigureView: View {
    let name: String
    var color: Color = .white
    /// A figure by key instead of by lift (a workout's figure).
    var key: String? = nil

    var body: some View {
        let ops = key.map { LiftFigures.ops($0) } ?? LiftFigures.ops(forLift: name)
        Canvas { context, size in
            let s = min(size.width, size.height) / 24
            let dx = (size.width - 24 * s) / 2
            let dy = (size.height - 24 * s) / 2
            func p(_ point: CGPoint) -> CGPoint { CGPoint(x: dx + point.x * s, y: dy + point.y * s) }
            func line(_ pts: [CGPoint], _ width: CGFloat) {
                guard let first = pts.first else { return }
                var path = Path()
                path.move(to: p(first))
                for point in pts.dropFirst() { path.addLine(to: p(point)) }
                context.stroke(path, with: .color(color),
                               style: StrokeStyle(lineWidth: width * s, lineCap: .round, lineJoin: .round))
            }
            for op in ops {
                switch op {
                case .head(let c):
                    let r = 2.9 * s
                    context.fill(Path(ellipseIn: CGRect(x: p(c).x - r, y: p(c).y - r, width: 2 * r, height: 2 * r)), with: .color(color))
                case .disc(let c, let radius):
                    let r = radius * s
                    context.fill(Path(ellipseIn: CGRect(x: p(c).x - r, y: p(c).y - r, width: 2 * r, height: 2 * r)), with: .color(color))
                case .limb(let pts): line(pts, 3.4)
                case .gear(let pts): line(pts, 2.2)
                case .plate(let rect):
                    let frame = CGRect(x: dx + rect.minX * s, y: dy + rect.minY * s, width: rect.width * s, height: rect.height * s)
                    context.fill(Path(roundedRect: frame, cornerRadius: 1.1 * s), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
