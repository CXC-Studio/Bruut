import CoreGraphics
import Foundation

/// Pull to refresh, W1 · Walker (design/bruut-ahead/pull-to-refresh.png,
/// DESIGN.md "Pull to refresh"), as plain numbers: where the Steps tile's
/// walker and his lane are, and how they look, for a pull or a moment of
/// loading. `BruutRefresh` draws what this says, so the tests hold the
/// curves and the screenshot walk can stage exact frames.
///
/// Every length is in points from the top of the gap the pull opens (where
/// the content rests) and from the screen's horizontal centre.
nonisolated enum RefreshWalk {
    // MARK: The pull

    /// Content travel that arms a refresh (about 206 pt of finger through
    /// iOS's rubber band).
    static let threshold: CGFloat = 100
    /// Armed stays armed until the pull drops this far back under the threshold.
    static let slack: CGFloat = 8
    /// The gap held open while loading.
    static let hold: CGFloat = 76
    /// The page's Start slot (`refreshSlot()`) fades out over this much gap,
    /// so pushed down beside the nav it never shows as white bars.
    static let slotFade: CGFloat = 24
    /// Milliseconds into the close when the gap is under `slotFade`, and
    /// the slot starts back (`doneGap` 0.15 s after `confirm`: about 22 pt).
    static let slotBackAfter = 150

    /// How much of the Start slot shows: all of it at rest, none from 24 pt
    /// of gap, none while the gap is held for loading.
    static func slotOpacity(gap: CGFloat, holding: Bool) -> Double {
        guard !holding else { return 0 }
        return Double(1 - min(1, max(0, gap / slotFade)))
    }
    /// Shortest time from letting go to done, so a fast reload still reads.
    static let minimum: Double = 0.9
    /// The done pose and green lane hold this long before the gap closes.
    static let confirm: Double = 0.45
    /// The release settles onto the hold with this spring (response, damping).
    static let settleResponse: Double = 0.32
    static let settleDamping: Double = 0.86
    /// The gap closes on a critically damped spring of this response.
    static let closeResponse: Double = 0.38
    /// The rubber band iOS's scroll view applies (its constant).
    static let rubber: CGFloat = 0.55

    // MARK: The drawing

    /// The indicator fades in over this much gap; from `fadeTo` all of it
    /// fits inside the gap, so it never reaches the content under it.
    static let fadeFrom: CGFloat = 36
    static let fadeTo: CGFloat = 48
    /// The lane: 112 pt wide, centred, 16 pt under the gap's middle.
    static let laneHalf: CGFloat = 56
    static let laneDrop: CGFloat = 16
    static let laneWidth: CGFloat = 4
    /// The lane thickens this much at the threshold.
    static let flash: CGFloat = 1.5
    /// The finish tick at the lane's right end: 2.6 × 15, r 1.3.
    static let tickWidth: CGFloat = 2.6
    static let tickHeight: CGFloat = 15
    /// The treadmill's dashes while loading (with round caps).
    static let dash: [CGFloat] = [8, 7]
    /// The walker: 30 pt tall, feet 3 pt over the lane's line, walking
    /// from 8 pt inside the lane's start to 8 pt inside its end.
    static let walkerHeight: CGFloat = 30
    static let feetOver: CGFloat = 3
    static let walkInset: CGFloat = 8
    /// Ground per radian of stride, so his feet stay planted on the lane.
    static let strideGround: CGFloat = 3.8
    /// Strides a second while he walks in place.
    static let strideRate: Double = 1.4
    /// Back to the lane's middle when loading starts.
    static let backToCentre: Double = 0.32
    /// The hop at the threshold, then he stands.
    static let hop: CGFloat = 5
    static let hopTime: Double = 0.3
    static let standAfter: Double = 0.26
    /// The cheer: he stands a moment, then a small springy hop.
    static let cheerAfter: Double = 0.08
    static let cheerHop: CGFloat = 3
    /// The lane turns green over this long when done.
    static let greenTime: Double = 0.2
    /// Reduce Motion's loading: an opacity pulse this long.
    static let pulsePeriod: Double = 1.1
    /// On a phone with the Dynamic Island nothing is drawn above this (the
    /// island ends at 48).
    static let edge: CGFloat = 50

    /// The grid point (WalkerFigure's 24 pt grid) put on the walker's
    /// spot, between his feet, and the grid's height for his 30 pt.
    static let gridFeet = CGPoint(x: 12.2, y: 23.6)
    static let gridHeight: CGFloat = 22.6

    // MARK: Phases

    enum Phase: Equatable, Sendable {
        /// The finger is pulling (or the content is settling back without a
        /// refresh). `armedFor`: seconds since the pull armed, nil when not armed.
        case pulling(gap: CGFloat, armedFor: Double?)
        /// Loading, `age` seconds after letting go; `armedFor` carries the
        /// threshold's hop on if he let go mid-hop.
        case loading(age: Double, armedFor: Double?)
        /// Done, `age` seconds after the reload returned (and the minimum ran).
        case done(age: Double)
    }

    /// One frame of the indicator.
    struct Frame: Equatable, Sendable {
        var opacity: Double
        /// The lane's line, from the gap's top.
        var laneY: CGFloat
        /// Lane filled white from the start, 0 to 1.
        var fill: CGFloat
        var laneStroke: CGFloat
        /// The treadmill's dash phase while loading; nil draws the fill.
        var dashPhase: CGFloat?
        /// White to emerald, 0 to 1, for the fill and the tick.
        var green: Double
        /// The finish tick in the lane's ink (else its grey).
        var tickLit: Bool
        /// The walker's spot, from the centre.
        var walkerX: CGFloat
        /// His feet, from the gap's top, any hop applied.
        var feetY: CGFloat
        /// WalkerFigure's stride phase.
        var stride: Double
        var pose: WalkerPose
    }

    // MARK: Rules

    /// Whether a pull is armed, from whether it was: arms at the threshold,
    /// disarms only `slack` under it.
    static func armed(pull: CGFloat, was: Bool) -> Bool {
        was ? pull >= threshold - slack : pull >= threshold
    }

    /// iOS's rubber band: content travel for `finger` points of drag on a
    /// scroll view `dimension` tall. The scroll view does this itself; it's
    /// here so the tests can say how far the finger goes.
    static func rubberBand(finger: CGFloat, dimension: CGFloat = 852) -> CGFloat {
        let f = max(0, finger)
        return (1 - 1 / (f * rubber / dimension + 1)) * dimension
    }

    /// The indicator's opacity for a gap.
    static func fade(_ gap: CGFloat) -> Double {
        Double(min(1, max(0, (gap - fadeFrom) / (fadeTo - fadeFrom))))
    }

    /// The gap while done: held, then closed by the critically damped spring.
    static func doneGap(age: Double) -> CGFloat {
        guard age > confirm else { return hold }
        return hold * CGFloat(1 - spring(age - confirm, response: closeResponse, damping: 1))
    }

    /// Where the walker's grid goes: feet on (`x`, `feet`), 30 pt tall,
    /// facing right (the lane is straight: he always walks right).
    static func walkerTransform(x: CGFloat, feet: CGFloat) -> CGAffineTransform {
        let k = walkerHeight / gridHeight
        return CGAffineTransform(translationX: x, y: feet)
            .scaledBy(x: k, y: k)
            .translatedBy(x: -gridFeet.x, y: -gridFeet.y)
    }

    /// His highest point over his feet: the head's top with its stroke (or
    /// the hands up in the cheer), with a point to spare.
    static var headroom: CGFloat { walkerHeight * (gridFeet.y - 0.4) / gridHeight + 1 }

    /// The lowest point drawn under the lane's line: the finish tick.
    static var footroom: CGFloat { tickHeight / 2 }

    /// The frame for `phase` in a gap `gap` tall.
    static func frame(_ phase: Phase, gap rawGap: CGFloat, reduceMotion rm: Bool) -> Frame {
        let gap = max(0, rawGap)
        let laneY = gap / 2 + laneDrop
        let start = -laneHalf + walkInset
        let end = laneHalf - walkInset
        var f = Frame(opacity: fade(gap), laneY: laneY, fill: 0, laneStroke: laneWidth, dashPhase: nil, green: 0,
                      tickLit: false, walkerX: start, feetY: laneY - feetOver, stride: 0, pose: .walk)
        switch phase {
        case .pulling(let pulled, let armedFor):
            let p: CGFloat = armedFor != nil ? 1 : min(1, max(0, pulled / threshold))
            f.fill = p
            f.tickLit = p >= 1
            f.walkerX = start + (end - start) * p
            if rm {
                f.pose = .stand
            } else {
                f.stride = Double((f.walkerX - start) / strideGround)
                if let a = armedFor {
                    let b = CGFloat(bump(a, hopTime))
                    f.laneStroke += flash * b
                    f.feetY -= hop * b
                    if a > standAfter { f.pose = .stand }
                }
            }
        case .loading(let age, let armedFor):
            f.fill = 1
            f.tickLit = true
            if rm {
                f.pose = .stand
                f.walkerX = 0
                f.opacity *= pulse(age)
            } else {
                let u = easeInOut(min(1, max(0, age / backToCentre)))
                f.walkerX = end * CGFloat(1 - u)
                let omega = 2 * Double.pi * strideRate
                f.stride = Double((end - start) / strideGround) + max(0, age) * omega
                f.dashPhase = CGFloat(max(0, age) * omega) * strideGround
                if let a = armedFor { f.feetY -= hop * CGFloat(bump(a, hopTime)) }
            }
        case .done(let age):
            f.fill = 1
            f.tickLit = true
            f.walkerX = 0
            f.green = easeOut(min(1, max(0, age / greenTime)))
            if rm {
                f.pose = .cheer
            } else if age < cheerAfter {
                f.pose = .stand
            } else {
                f.pose = .cheer
                f.feetY -= cheerHop * CGFloat(max(0, clunk(age - cheerAfter)))
            }
        }
        return f
    }

    /// The staged frames the screenshot walk captures (`-refreshStage`,
    /// UI tests only): the phase and the gap. `pull` and `age` override the
    /// stage's own (seconds for `age`).
    static func staged(_ name: String, pull: CGFloat? = nil, age: Double? = nil) -> (phase: Phase, gap: CGFloat)? {
        switch name {
        case "rest": return (.pulling(gap: 0, armedFor: nil), 0)
        case "pull":
            let g = pull ?? 50
            return (.pulling(gap: g, armedFor: nil), g)
        case "threshold":
            // The mockup strip's frame: 60 ms after arming, 107 pt down.
            let g = pull ?? 107
            return (.pulling(gap: g, armedFor: age ?? 0.06), g)
        case "loading": return (.loading(age: age ?? 0.7, armedFor: nil), hold)
        case "done":
            let a = age ?? 0.33
            return (.done(age: a), doneGap(age: a))
        default: return nil
        }
    }

    // MARK: Curves (the mockups' own)

    /// An iOS-style spring's progress, 0 to 1, `t` seconds in.
    static func spring(_ t: Double, response: Double, damping z: Double) -> Double {
        let s = max(0, t)
        let w = 2 * Double.pi / response
        if z >= 1 { return 1 - (1 + w * s) * exp(-w * s) }
        let wd = w * (1 - z * z).squareRoot()
        return 1 - exp(-z * w * s) * (cos(wd * s) + z * w / wd * sin(wd * s))
    }

    /// A one-shot kick: 0 at the start, peaks early, back to 0 by `length`.
    static func bump(_ t: Double, _ length: Double) -> Double {
        guard t >= 0, t <= length else { return 0 }
        return sin(Double.pi * t / length) * pow(1 - t / length, 0.6)
    }

    /// A damped spring hop: 3.2 Hz, settling over 0.14 s.
    static func clunk(_ t: Double) -> Double {
        guard t >= 0 else { return 0 }
        return exp(-t / 0.14) * sin(2 * Double.pi * 3.2 * t)
    }

    static func pulse(_ t: Double) -> Double {
        0.58 + 0.42 * (0.5 + 0.5 * cos(t / pulsePeriod * 2 * Double.pi))
    }

    static func easeInOut(_ t: Double) -> Double { t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
    static func easeOut(_ t: Double) -> Double { 1 - pow(1 - t, 3) }
}
