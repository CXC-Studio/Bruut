import CoreGraphics
import Foundation

// The launch splash, S-AE · Split (DESIGN.md "Splash",
// design/bruut-ahead/splash-final.png), as plain numbers: which picture
// plays for Home's state, and where every piece is at a time. SplashView
// draws what these say, so the tests hold the curves and the screenshot
// walk can render exact frames (-splashAt).
//
// Frame 0 is the app icon's mark (also the static launch image). Then the
// mark splits: the B rises and becomes the BRUUT wordmark, which travels up
// and left to its place at the left of Home's top row; the three plates
// fall like a drop and squash on impact into the week squares on Home's
// workout card; Home arrives round them. With nothing honest to land on, the mark plays
// S-A2 · Stamp instead: the plates slide in behind the B, the B becomes the
// word, the red rises, the word travels to its place.

/// What Home tells the splash: its state, its week and its wash.
nonisolated struct SplashHome: Equatable, Sendable {
    var day: HomeDay
    var week: HomeWeek
    /// A rest day, planned or asked for by readiness: the wash (and the
    /// splash's plane) is violet.
    var rest: Bool
}

/// Where the plates go (S-E2's landing rule, which S-AE shares).
nonisolated enum SplashLanding: Equatable, Sendable {
    /// One day a plate lands on: green with a tick (trained) or dark (planned).
    nonisolated struct Day: Equatable, Sendable {
        let index: Int
        let trained: Bool
    }

    /// S-AE: the three plates drop into these days, in week order; today's
    /// square, the B's residue, arrives last, as Home draws it.
    case split(days: [Day], today: Int)
    /// S-A2: nothing honest to land on.
    case stamp

    /// The first three days of this week, today left out, that are trained
    /// or still planned. The standard card only: day one, a workout under
    /// way and the comeback have no week to land on, and a week with fewer
    /// than three such days (a new user with no program) gets the stamp.
    static func pick(_ home: SplashHome?) -> SplashLanding {
        guard let home else { return .stamp }
        switch home.day {
        case .dayOne, .underWay, .comeback: return .stamp
        case .trained, .rest, .plan: break
        }
        let days: [Day] = home.week.days
            .filter { !$0.isToday && ($0.kind == .trained || $0.kind == .planned) }
            .prefix(3)
            .map { Day(index: $0.index, trained: $0.kind == .trained) }
        guard days.count == 3 else { return .stamp }
        return .split(days: days, today: home.week.today)
    }

    var isSplit: Bool {
        if case .split = self { return true }
        return false
    }

    /// The days the plates land on.
    var days: [Day] {
        if case .split(let days, _) = self { return days }
        return []
    }
}

/// One of Home's pieces that arrives as the splash ends.
nonisolated enum SplashPart: Hashable, Sendable {
    case wordmark, avatar, greeting, card, day(Int), steps, water, slot, nav
}

/// The splash's timelines, its geometry and Home's arrival.
nonisolated enum SplashScript {
    // MARK: The mark

    /// The mark is 180 pt wide, its middle 26 pt over the screen's middle:
    /// where the launch image (Scripts/launch-mark.py) puts it.
    static let markWidth: CGFloat = 180
    static let markLift: CGFloat = 26
    /// The mark's middle, in tile units (LoadedMark's bounds).
    static let markMiddle = CGPoint(x: 496.18, y: 500.36)
    /// The B's bounds in tile units.
    static let bBox = CGRect(x: 447.85, y: 258.0, width: 447.69, height: 484.72)
    /// The plates as rounded parallelograms fitted to the icon's paths (11°
    /// lean, r 10.66 units): far, middle, near. Centre x, width, height.
    static let plates: [(cx: CGFloat, w: CGFloat, h: CGFloat)] = [
        (164.14, 79.98, 281.14), (284.11, 82.40, 382.94), (410.13, 92.09, 484.72),
    ]
    static let plateRadius: CGFloat = 10.66
    static let lean: CGFloat = tan(11 * CGFloat.pi / 180)

    /// Points per tile unit.
    static var k: CGFloat { markWidth / 798.72 }

    static func markCentre(_ size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2, y: size.height / 2 - markLift)
    }

    /// A tile-unit point on the screen.
    static func point(_ u: CGPoint, mark: CGPoint) -> CGPoint {
        CGPoint(x: mark.x + (u.x - markMiddle.x) * k, y: mark.y + (u.y - markMiddle.y) * k)
    }

    /// Plate `i` (0 the far one) as it sits in the mark: its middle and size.
    static func plate(_ i: Int, mark: CGPoint) -> CGRect {
        let p = plates[max(0, min(2, i))]
        let c = point(CGPoint(x: p.cx, y: markMiddle.y), mark: mark)
        return CGRect(x: c.x - p.w * k / 2, y: c.y - p.h * k / 2, width: p.w * k, height: p.h * k)
    }

    // MARK: Timings

    /// One picture's times, in seconds.
    nonisolated struct Times: Equatable, Sendable {
        /// Ends here: the last frame is Home.
        let total: Double
        /// The B shrinks onto the big word's B.
        let bFrom: Double
        let bTo: Double
        /// The word fades in over the B (70 ms) and RUUT wipes out from it.
        let wordIn: Double
        /// The plane rises, bottom to top, with an 11° edge.
        let planeFrom: Double
        let planeTo: Double
        /// The plane's colour thins onto Home's wash.
        let thinFrom: Double
        let thinTo: Double
        /// The word travels to its place, 2.75 times to full size.
        let flyFrom: Double
        let flyTo: Double
        /// The big word's middle, from the mark's middle (negative is up).
        let wordDrop: CGFloat
    }

    /// S-AE · Split.
    static let split = Times(total: 1.05, bFrom: 0.14, bTo: 0.38, wordIn: 0.34, planeFrom: 0.44, planeTo: 0.68,
                             thinFrom: 0.78, thinTo: 1.01, flyFrom: 0.56, flyTo: 0.84, wordDrop: -82)
    /// S-A2 · Stamp, the fallback.
    static let stamp = Times(total: 1.00, bFrom: 0.18, bTo: 0.38, wordIn: 0.33, planeFrom: 0.40, planeTo: 0.66,
                             thinFrom: 0.76, thinTo: 1.00, flyFrom: 0.54, flyTo: 0.86, wordDrop: 30)

    static func times(_ landing: SplashLanding) -> Times { landing.isSplit ? split : stamp }

    /// Reduce Motion: the mark holds, then cross-fades into Home.
    static let fadeHold = 0.25
    static let fadeEnd = 0.55

    /// The plates' fall (S-AE): plate i leaves at `fallStart + i × fallGap`,
    /// falls `fall` seconds accelerating (progress to the power 1.8), then
    /// squashes into its square in `squash`; the drawn squares give way to
    /// Home's own at `swap`.
    static let fallStart = 0.06
    static let fallGap = 0.04
    static let fall = 0.34
    static let fallPower = 1.8
    static let squash = 0.13
    static let swap = 0.99
    /// The stamp's plates slide in behind the B: the near one first, 30 ms apart, 0.15 s each.
    static let slideStart = 0.05
    static let slideGap = 0.03
    static let slide = 0.15

    /// The word starts 2.75 times its size on Home.
    static let bigWord: CGFloat = 2.75
    /// BrandWordmark's shear (11°) and its B's share of the word, with half
    /// the gap after it (58 + 4.5 of 330 per 100 of height).
    static let shear: CGFloat = 0.194
    static let bShare: CGFloat = 62.5 / 330

    // MARK: Plates (S-AE)

    /// A plate's state at a moment.
    nonisolated struct Plate: Equatable, Sendable {
        enum Stage: Equatable, Sendable { case held, falling, squashing, landed }
        let stage: Stage
        /// Its middle and size (the square's once landed).
        let centre: CGPoint
        let size: CGSize
        /// The lean, 1 is the mark's 11°, 0 upright.
        let lean: CGFloat
        let radius: CGFloat
        /// Red to the square's colour, 0 to 1.
        let tint: Double
        /// The landed square's sideways pulse and its tick's opacity.
        let pulse: CGFloat
        let tick: Double
    }

    /// When plate i lands.
    static func landing(_ i: Int) -> Double { fallStart + Double(i) * fallGap + fall }

    /// Plate `i` at `t`, falling from `from` (its place in the mark) onto `to` (its square).
    static func plate(_ i: Int, t: Double, from: CGRect, to: CGRect) -> Plate {
        let start = fallStart + Double(i) * fallGap
        let land = start + fall
        if t < land {
            let u = pow(seg(t, start, land), fallPower)
            let c = CGPoint(x: lerp(from.midX, to.midX, u), y: lerp(from.midY, to.maxY - from.height / 2, u))
            return Plate(stage: t <= start ? .held : .falling, centre: c, size: from.size, lean: 1,
                         radius: plateRadius * k, tint: 0, pulse: 1, tick: 0)
        }
        let a = t - land
        let q = easeOut(min(1, a / squash))
        if q < 1 {
            let h = lerp(from.height, to.height, q)
            let w = lerp(from.width, to.width, q) * CGFloat(1 + 0.12 * sin(Double.pi * q))
            return Plate(stage: .squashing, centre: CGPoint(x: to.midX, y: to.maxY - h / 2), size: CGSize(width: w, height: h),
                         lean: CGFloat(1 - q), radius: lerp(plateRadius * k, 10, q), tint: q, pulse: 1, tick: 0)
        }
        return Plate(stage: .landed, centre: CGPoint(x: to.midX, y: to.midY), size: to.size, lean: 0, radius: 10, tint: 1,
                     pulse: 1 + 0.06 * CGFloat(bump(a - squash, 0.2)), tick: min(1, max(0, (a - 0.12) / 0.08)))
    }

    /// The stamp's plate `i` sliding right toward the B's edge: how far, 0 to 1.
    static func slid(_ i: Int, t: Double) -> Double {
        let start = slideStart + Double(2 - i) * slideGap
        let u = seg(t, start, start + slide)
        return u * u * u
    }

    // MARK: The B, the word and the plane

    /// The B, the word and the plane at a moment.
    nonisolated struct Word: Equatable, Sendable {
        /// The B's top-left (its bounds' corner) and points per tile unit.
        let bOrigin: CGPoint
        let bScale: CGFloat
        let bOpacity: Double
        /// The word's top-left (its unsheared box) and its scale over Home's.
        let origin: CGPoint
        let scale: CGFloat
        let opacity: Double
        /// How much of the word shows from the left, 0 to 1 (the B alone is `bShare`).
        let shown: CGFloat
        /// The plane's edge where it crosses the screen's middle, and its colour's strength.
        let edge: CGFloat
        let plane: Double
    }

    /// The big word sits `bigNudge` right of the mark's middle: its heavy
    /// B reads left of centre.
    static let bigNudge: CGFloat = 1.5

    /// Where the word starts: 2.75 times `target`, centred over the mark
    /// (`bigNudge` right of it), wherever Home's wordmark is. From there it
    /// travels to `target`: up and to the left, to Home's top-left corner.
    static func bigBox(target: CGRect, mark: CGPoint, times: Times) -> CGRect {
        let w = target.width * bigWord, h = target.height * bigWord
        return CGRect(x: mark.x + bigNudge - w / 2, y: mark.y + times.wordDrop - h / 2, width: w, height: h)
    }

    static func word(t: Double, times: Times, mark: CGPoint, target: CGRect, screen: CGSize) -> Word {
        let big = bigBox(target: target, mark: mark, times: times)
        // The mark's B lands on the big word's B: same height, same left edge, same top.
        let ub = easeInOut(seg(t, times.bFrom, times.bTo))
        let bHeight = big.height
        let bTarget = CGPoint(x: big.minX - shear / 2 * bHeight, y: big.minY)
        let bSource = point(bBox.origin, mark: mark)
        let bScale = glerp(k, bHeight / bBox.height, ub)
        let bOrigin = CGPoint(x: lerp(bSource.x, bTarget.x, ub), y: lerp(bSource.y, bTarget.y, ub))
        let fadeIn = seg(t, times.wordIn, times.wordIn + 0.07)
        let wipe = easeOut(seg(t, times.wordIn + 0.02, times.wordIn + 0.19))
        let uf = easeInOut(seg(t, times.flyFrom, times.flyTo))
        let scale = glerp(bigWord, 1, uf)
        let origin = CGPoint(x: lerp(big.minX, target.minX, uf), y: lerp(big.minY, target.minY, uf))
        let edge = lerp(screen.height + 90, -90, easeInOut(seg(t, times.planeFrom, times.planeTo)))
        let plane = 1 - easeOut(seg(t, times.thinFrom, times.thinTo))
        return Word(bOrigin: bOrigin, bScale: bScale, bOpacity: 1 - fadeIn, origin: origin, scale: scale,
                    opacity: fadeIn, shown: bShare + (1 - bShare) * CGFloat(wipe), edge: edge, plane: plane)
    }

    // MARK: Home arriving

    nonisolated struct Look: Equatable, Sendable {
        let opacity: Double
        let lift: CGFloat
        static let shown = Look(opacity: 1, lift: 0)
        static let hidden = Look(opacity: 0, lift: 0)
    }

    /// Fades up over `length` from `start`, rising `lift` points into place.
    static func arrive(_ t: Double, _ start: Double, _ length: Double, lift: CGFloat) -> Look {
        let e = easeOut(seg(t, start, start + length))
        return Look(opacity: e, lift: lift * CGFloat(1 - e))
    }

    /// How a piece of Home looks at `t` under the splash. Reduce Motion
    /// and a finished splash show everything; the wordmark is the splash's
    /// own word until the last frame. `handoff`: the splash after
    /// onboarding's payoff, which showed the day-one card in this very
    /// frame, so the card fades up without moving (the Stamp otherwise
    /// raises it 14 pt).
    static func look(_ part: SplashPart, t: Double, fading: Bool, landing: SplashLanding, handoff: Bool = false) -> Look {
        if fading { return .shown }
        if t >= Self.times(landing).total { return .shown }
        if landing.isSplit {
            switch part {
            case .wordmark: return .hidden
            case .card: return arrive(t, 0.78, 0.2, lift: 0)
            case .steps: return arrive(t, 0.82, 0.15, lift: 14)
            case .water: return arrive(t, 0.84, 0.15, lift: 14)
            case .slot: return arrive(t, 0.86, 0.15, lift: 14)
            case .nav: return arrive(t, 0.88, 0.15, lift: 14)
            case .avatar: return arrive(t, 0.89, 0.15, lift: 14)
            case .greeting: return arrive(t, 0.90, 0.15, lift: 14)
            case .day(let i):
                let dest = landing.days.map(\.index)
                if dest.contains(i) { return t >= swap ? .shown : .hidden }
                if case .split(_, let today) = landing, today == i {
                    // The B's residue: today's square arrives last.
                    return Look(opacity: seg(t, 0.88, 0.99), lift: 0)
                }
                let others = (0..<7).filter { !dest.contains($0) && $0 != todayIndex(landing) }
                let j = others.firstIndex(of: i) ?? 0
                return arrive(t, 0.84 + Double(j) * 0.025, 0.16, lift: 0)
            }
        }
        switch part {
        case .wordmark: return .hidden
        case .card: return arrive(t, 0.76, 0.13, lift: handoff ? 0 : 14)
        case .day: return .shown
        case .steps: return arrive(t, 0.79, 0.13, lift: 14)
        case .water: return arrive(t, 0.81, 0.13, lift: 14)
        case .slot: return arrive(t, 0.83, 0.13, lift: 14)
        case .nav: return arrive(t, 0.85, 0.13, lift: 14)
        case .avatar: return arrive(t, 0.86, 0.13, lift: 14)
        case .greeting: return arrive(t, 0.87, 0.13, lift: 14)
        }
    }

    private static func todayIndex(_ landing: SplashLanding) -> Int {
        if case .split(_, let today) = landing { return today }
        return -1
    }

    /// Reduce Motion: the mark's opacity (and the ground's) at `t`.
    static func fade(_ t: Double) -> Double {
        1 - easeInOut(seg(t, fadeHold, fadeEnd))
    }

    // MARK: Curves (the mockups' own)

    static func seg(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
    static func lerp(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat { a + (b - a) * CGFloat(p) }
    /// Geometric, for scales: even speed to the eye.
    static func glerp(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat { a * pow(b / a, CGFloat(p)) }
    static func easeInOut(_ t: Double) -> Double { t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
    static func easeOut(_ t: Double) -> Double { 1 - pow(1 - t, 3) }
    static func bump(_ t: Double, _ length: Double) -> Double {
        guard t >= 0, t <= length else { return 0 }
        return sin(Double.pi * t / length) * pow(1 - t / length, 0.6)
    }
}
