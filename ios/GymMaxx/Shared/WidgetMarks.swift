import SwiftUI

// The Bruut marks and the solid glyph set as shapes: the BRUUT wordmark,
// the icon mark, the stroked check and the 24 pt glyphs. Compiled into the
// app and the widget extension, so the widgets and the app's widget
// gallery (-screen widgets) draw the same marks. Pure paths, no state.

/// The BRUUT wordmark: Splash.swift's letter shapes, slanted 11 degrees.
/// 100 units tall; draw it with an even-odd fill.
nonisolated struct BruutMark: Shape {
    /// Width over height.
    static let aspect: CGFloat = 349.4 / 100

    func path(in rect: CGRect) -> Path {
        let k = rect.height / 100
        let slant: CGFloat = 0.19438   // tan 11°
        var path = Path()
        var x: CGFloat = 0
        for letter in ["b", "r", "u", "u", "t"] {
            let (width, polys) = Self.glyph(letter)
            for poly in polys {
                var first = true
                for i in stride(from: 0, to: poly.count - 1, by: 2) {
                    let px = poly[i], py = poly[i + 1]
                    let point = CGPoint(x: rect.minX + (px + x + 19.4 - slant * py) * k, y: rect.minY + py * k)
                    if first { path.move(to: point); first = false } else { path.addLine(to: point) }
                }
                path.closeSubpath()
            }
            x += width + 9
        }
        return path
    }

    private static func glyph(_ letter: String) -> (CGFloat, [[CGFloat]]) {
        switch letter {
        case "b":
            return (58, [[0, 0, 46, 0, 58, 12, 58, 38, 52, 50, 58, 62, 58, 88, 46, 100, 0, 100],
                         [22, 20, 36, 20, 36, 40, 22, 40], [22, 60, 36, 60, 36, 80, 22, 80]])
        case "r":
            return (60, [[0, 0, 46, 0, 58, 12, 58, 44, 50, 54, 60, 100, 38, 100, 30, 62, 22, 62, 22, 100, 0, 100],
                         [22, 20, 36, 20, 36, 42, 22, 42]])
        case "u":
            return (58, [[0, 0, 22, 0, 22, 80, 36, 80, 36, 0, 58, 0, 58, 88, 46, 100, 12, 100, 0, 88]])
        default:
            return (60, [[0, 0, 60, 0, 60, 20, 41, 20, 41, 100, 19, 100, 19, 20, 0, 20]])
        }
    }
}

/// The app icon's mark: three slanted plates and the B (plates B). Used
/// alone, never with letters beside it, where the name can't fit: the
/// Dynamic Island and the Lock Screen.
nonisolated struct IconMark: Shape {
    static let aspect: CGFloat = 798.7 / 484.7

    func path(in rect: CGRect) -> Path {
        let k = rect.height / 484.7
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x - 96.8) * k, y: rect.minY + (y - 258) * k)
        }
        var p = Path()
        p.move(to: P(409.16, 268.46))
        p.addQuadCurve(to: P(421.86, 258), control: P(411.2, 258))
        p.addLine(to: P(492.63, 258))
        p.addQuadCurve(to: P(501.26, 268.46), control: P(503.29, 258))
        p.addLine(to: P(411.11, 732.26))
        p.addQuadCurve(to: P(398.41, 742.72), control: P(409.07, 742.72))
        p.addLine(to: P(327.64, 742.72))
        p.addQuadCurve(to: P(319.01, 732.26), control: P(316.97, 742.72))
        p.closeSubpath()
        p.move(to: P(278.09, 319.36))
        p.addQuadCurve(to: P(290.79, 308.89), control: P(280.12, 308.89))
        p.addLine(to: P(351.86, 308.89))
        p.addQuadCurve(to: P(360.49, 319.36), control: P(362.52, 308.89))
        p.addLine(to: P(290.12, 681.36))
        p.addQuadCurve(to: P(277.43, 691.83), control: P(288.09, 691.83))
        p.addLine(to: P(216.35, 691.83))
        p.addQuadCurve(to: P(207.72, 681.36), control: P(205.69, 691.83))
        p.closeSubpath()
        p.move(to: P(149.43, 370.26))
        p.addQuadCurve(to: P(162.13, 359.79), control: P(151.47, 359.79))
        p.addLine(to: P(220.79, 359.79))
        p.addQuadCurve(to: P(229.41, 370.26), control: P(231.45, 359.79))
        p.addLine(to: P(178.84, 630.46))
        p.addQuadCurve(to: P(166.14, 640.93), control: P(176.8, 640.93))
        p.addLine(to: P(107.48, 640.93))
        p.addQuadCurve(to: P(98.86, 630.46), control: P(96.82, 640.93))
        p.closeSubpath()
        p.move(to: P(540.41, 266.56))
        p.addQuadCurve(to: P(550.8, 258), control: P(542.07, 258))
        p.addLine(to: P(803.83, 258))
        p.addQuadCurve(to: P(813.34, 262.48), control: P(809.64, 258))
        p.addLine(to: P(891.84, 357.72))
        p.addQuadCurve(to: P(894.43, 367.92), control: P(895.54, 362.21))
        p.addLine(to: P(882.61, 428.73))
        p.addQuadCurve(to: P(876.75, 437.79), control: P(881.5, 434.44))
        p.addLine(to: P(809.88, 484.89))
        p.addQuadCurve(to: P(809, 492.58), control: P(805.12, 488.24))
        p.addLine(to: P(855.39, 544.5))
        p.addQuadCurve(to: P(858.16, 554.54), control: P(859.27, 548.83))
        p.addLine(to: P(840.02, 647.82))
        p.addQuadCurve(to: P(834.65, 657.49), control: P(838.91, 653.53))
        p.addLine(to: P(746.83, 738.77))
        p.addQuadCurve(to: P(736.75, 742.72), control: P(742.57, 742.72))
        p.addLine(to: P(456.58, 742.72))
        p.addQuadCurve(to: P(449.52, 734.16), control: P(447.85, 742.72))
        p.addLine(to: P(471.72, 619.93))
        p.addQuadCurve(to: P(482.11, 611.36), control: P(473.39, 611.36))
        p.addLine(to: P(697.33, 611.36))
        p.addQuadCurve(to: P(714.65, 597.09), control: P(711.87, 611.36))
        p.addLine(to: P(722.48, 556.81))
        p.addQuadCurve(to: P(710.71, 542.53), control: P(725.25, 542.53))
        p.addLine(to: P(495.49, 542.53))
        p.addQuadCurve(to: P(488.43, 533.97), control: P(486.76, 542.53))
        p.addLine(to: P(506.77, 439.61))
        p.addQuadCurve(to: P(517.16, 431.04), control: P(508.44, 431.04))
        p.addLine(to: P(727.05, 431.04))
        p.addQuadCurve(to: P(744.36, 416.77), control: P(741.59, 431.04))
        p.addLine(to: P(751.06, 382.3))
        p.addQuadCurve(to: P(739.3, 368.03), control: P(753.84, 368.03))
        p.addLine(to: P(529.41, 368.03))
        p.addQuadCurve(to: P(522.35, 359.46), control: P(520.68, 368.03))
        p.closeSubpath()
        return p
    }
}

/// The app's stroked check on a 24 grid: M5 12.5 l4.5 4.5 L19 7.5.
nonisolated struct CheckStroke: Shape {
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        let ox = rect.midX - 12 * k, oy = rect.midY - 12 * k
        var p = Path()
        p.move(to: CGPoint(x: ox + 5 * k, y: oy + 12.5 * k))
        p.addLine(to: CGPoint(x: ox + 9.5 * k, y: oy + 17 * k))
        p.addLine(to: CGPoint(x: ox + 19 * k, y: oy + 7.5 * k))
        return p
    }
}

/// One glyph of the solid set on a 24 pt grid. Rectilinear glyphs lean 11°
/// like the type; round ones stay upright.
nonisolated struct GlyphShape: Shape {
    let name: String

    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        var p = Path()
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
            p.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h), cornerSize: CGSize(width: r, height: r))
        }
        func poly(_ xy: [CGFloat]) {
            guard xy.count >= 4 else { return }
            p.move(to: CGPoint(x: xy[0], y: xy[1]))
            for i in stride(from: 2, to: xy.count - 1, by: 2) { p.addLine(to: CGPoint(x: xy[i], y: xy[i + 1])) }
            p.closeSubpath()
        }
        var leans = true
        switch name {
        case "barbell":
            box(8, 10.3, 8, 3.4, 0.5); box(0.8, 3, 4.4, 18, 1); box(5.6, 6.2, 3, 11.6, 0.8)
            box(18.8, 3, 4.4, 18, 1); box(15.4, 6.2, 3, 11.6, 0.8)
        case "dumbbell":
            box(7, 10.2, 10, 3.6, 0.5)
            poly([1, 7.6, 3.4, 4.8, 7.8, 4.8, 7.8, 19.2, 3.4, 19.2, 1, 16.4])
            poly([23, 7.6, 20.6, 4.8, 16.2, 4.8, 16.2, 19.2, 20.6, 19.2, 23, 16.4])
        case "stack":
            box(3, 3, 11, 4, 0.7); box(3, 8.6, 11, 4, 0.7); box(3, 14.2, 11, 4, 0.7); box(3, 19.8, 11, 2.4, 0.6)
            box(17, 1.5, 3, 21, 0.6)
        case "check":
            poly([2.6, 12.6, 5.7, 9.5, 9.7, 13.5, 18.3, 4.9, 21.4, 8, 9.7, 19.7])
        case "chev":
            poly([2, 2, 8, 2, 15, 12, 8, 22, 2, 22, 9, 12]); poly([11, 2, 17, 2, 24, 12, 17, 22, 11, 22, 18, 12])
        case "flag":
            box(3, 1.5, 2.8, 21, 0.6)
            for (x, y) in [(6.8, 2.6), (15.6, 2.6), (11.2, 7.0), (6.8, 11.4), (15.6, 11.4)] { box(x, y, 4.4, 4.4, 0) }
        case "body":
            leans = false
            p.addEllipse(in: CGRect(x: 8.8, y: 1.2, width: 6.4, height: 6.4))
            poly([6.2, 9.2, 17.8, 9.2, 16.2, 16.2, 14.4, 16.2, 13.6, 22.5, 10.4, 22.5, 9.6, 16.2, 7.8, 16.2])
        case "bolt":
            leans = false
            poly([14.2, 1, 4, 13.6, 10.6, 13.6, 9.2, 23, 20, 10.2, 13.2, 10.2])
        case "play":
            leans = false
            poly([6, 3.2, 20.6, 12, 6, 20.8])
        case "bar3":
            leans = false
            box(16.4, 3, 4.6, 18, 0)
        case "pause":
            leans = false
            box(5, 4, 4.6, 16, 1); box(14.4, 4, 4.6, 16, 1)
        case "bars":
            leans = false
            box(3, 13, 4.6, 8, 0); box(9.7, 8, 4.6, 13, 0)
        case "plus":
            leans = false
            box(10.2, 4, 3.6, 16, 0); box(4, 10.2, 16, 3.6, 0)
        default:
            leans = false
        }
        var t = CGAffineTransform.identity
        if leans {
            // skewX(−11°) about the centre, as the mark leans.
            t = CGAffineTransform(a: 1, b: 0, c: -0.19438, d: 1, tx: 0.19438 * 12, ty: 0)
        }
        t = t.concatenating(CGAffineTransform(scaleX: k, y: k))
            .concatenating(CGAffineTransform(translationX: rect.minX + (rect.width - 24 * k) / 2,
                                             y: rect.minY + (rect.height - 24 * k) / 2))
        return p.applying(t)
    }
}
