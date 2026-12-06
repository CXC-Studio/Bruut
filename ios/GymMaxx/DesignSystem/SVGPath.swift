import SwiftUI

/// SVG path data ("M2 4L6 4C…Z") as a SwiftUI `Path`, so the drawings in
/// the design files (design/bruut-ahead/*.html) are used as they are,
/// not retraced. Handles M, L, H, V, C, Q, A and Z, absolute and relative.
/// Arcs become cubic curves of at most a quarter turn each.
nonisolated enum SVGPath {
    private enum Token { case command(Character), number(Double) }

    private static func tokens(_ d: String) -> [Token] {
        var out: [Token] = []
        var buffer = ""
        func flush() {
            if !buffer.isEmpty, let v = Double(buffer) { out.append(.number(v)) }
            buffer = ""
        }
        for ch in d {
            if ch.isLetter && ch != "e" && ch != "E" {
                flush()
                out.append(.command(ch))
            } else if ch == "-" {
                if !buffer.isEmpty, buffer.last != "e", buffer.last != "E" { flush() }
                buffer.append(ch)
            } else if ch == "." {
                if buffer.contains(".") { flush() }
                buffer.append(ch)
            } else if ch.isNumber || ch == "e" || ch == "E" {
                buffer.append(ch)
            } else {
                flush()
            }
        }
        flush()
        return out
    }

    /// The path, in the drawing's own units.
    static func parse(_ d: String) -> Path {
        let t = tokens(d)
        var path = Path()
        var i = 0
        var command: Character = "M"
        var current = CGPoint.zero
        var start = CGPoint.zero

        func number() -> Double? {
            guard i < t.count, case .number(let v) = t[i] else { return nil }
            i += 1
            return v
        }
        func point(_ relative: Bool) -> CGPoint? {
            guard let x = number(), let y = number() else { return nil }
            return relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
        }

        while i < t.count {
            if case .command(let c) = t[i] {
                command = c
                i += 1
                if c == "Z" || c == "z" {
                    path.closeSubpath()
                    current = start
                    continue
                }
            }
            let relative = command.isLowercase
            let before = i
            switch command {
            case "M", "m":
                if let p = point(relative) {
                    path.move(to: p)
                    current = p
                    start = p
                    // Pairs after a move are lines.
                    command = relative ? "l" : "L"
                }
            case "L", "l":
                if let p = point(relative) {
                    path.addLine(to: p)
                    current = p
                }
            case "H", "h":
                if let x = number() {
                    let p = CGPoint(x: relative ? current.x + x : x, y: current.y)
                    path.addLine(to: p)
                    current = p
                }
            case "V", "v":
                if let y = number() {
                    let p = CGPoint(x: current.x, y: relative ? current.y + y : y)
                    path.addLine(to: p)
                    current = p
                }
            case "C", "c":
                if let c1 = point(relative), let c2 = point(relative), let p = point(relative) {
                    path.addCurve(to: p, control1: c1, control2: c2)
                    current = p
                }
            case "Q", "q":
                if let c = point(relative), let p = point(relative) {
                    path.addQuadCurve(to: p, control: c)
                    current = p
                }
            case "A", "a":
                if let rx = number(), let ry = number(), let _ = number(), let large = number(), let sweep = number(),
                   let p = point(relative) {
                    arc(&path, from: current, to: p, rx: rx, ry: ry, large: large != 0, sweep: sweep != 0)
                    current = p
                }
            default:
                break
            }
            // Never stall on data this reader doesn't know.
            if i == before { i += 1 }
        }
        return path
    }

    /// An SVG arc with no rotation, as cubic curves.
    private static func arc(_ path: inout Path, from p0: CGPoint, to p1: CGPoint, rx rx0: Double, ry ry0: Double,
                            large: Bool, sweep: Bool) {
        var rx = abs(rx0), ry = abs(ry0)
        guard rx > 0, ry > 0, p0 != p1 else { path.addLine(to: p1); return }
        let x1 = (p0.x - p1.x) / 2, y1 = (p0.y - p1.y) / 2
        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 { rx *= lambda.squareRoot(); ry *= lambda.squareRoot() }
        let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var coef = den > 0 ? max(0, num / den).squareRoot() : 0
        if large == sweep { coef = -coef }
        let cxp = coef * rx * y1 / ry
        let cyp = -coef * ry * x1 / rx
        let cx = cxp + (p0.x + p1.x) / 2, cy = cyp + (p0.y + p1.y) / 2
        let a1 = atan2((y1 - cyp) / ry, (x1 - cxp) / rx)
        let a2 = atan2((-y1 - cyp) / ry, (-x1 - cxp) / rx)
        var delta = a2 - a1
        if !sweep, delta > 0 { delta -= 2 * .pi }
        if sweep, delta < 0 { delta += 2 * .pi }
        let n = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / Double(n)
        let k = 4.0 / 3.0 * tan(step / 4)
        for s in 0..<n {
            let a = a1 + Double(s) * step, b = a + step
            let start = CGPoint(x: cx + rx * cos(a), y: cy + ry * sin(a))
            let end = CGPoint(x: cx + rx * cos(b), y: cy + ry * sin(b))
            let c1 = CGPoint(x: start.x - k * rx * sin(a), y: start.y + k * ry * cos(a))
            let c2 = CGPoint(x: end.x + k * rx * sin(b), y: end.y - k * ry * cos(b))
            path.addCurve(to: s == n - 1 ? p1 : end, control1: c1, control2: c2)
        }
    }
}
