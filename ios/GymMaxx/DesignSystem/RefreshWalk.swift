import CoreGraphics
import Foundation

/// Pull to refresh, the pulley (build 27, mockups/brainstorm-b27/round3b):
/// a lat machine's top pulley seen from the seat, centred under the
/// Dynamic Island, its cable straight down to a straight lat bar whose
/// grips rest on the page's top edge: the page is the handle. As plain
/// numbers, so the tests hold the curves and the screenshot walk can stage
/// exact frames; `BruutRefresh` draws what this says.
///
/// The clock is the walker's, kept: ready at 100 pt of content travel with
/// 8 pt of slack and one soft haptic, held at 76 pt while loading, 0.45 s
/// of done, then a 0.38 s critically damped close; the art fades in over
/// 36 to 48 pt of gap.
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
    /// The done tick holds this long before the gap closes.
    static let confirm: Double = 0.45

    /// What VoiceOver hears when a refresh ends, after "Refreshing".
    static func outcome(read: Bool) -> String { read ? "Updated" : "Nothing to update" }
    /// The release settles onto the hold with this spring (response, damping).
    static let settleResponse: Double = 0.32
    static let settleDamping: Double = 0.86
    /// The gap closes on a critically damped spring of this response.
    static let closeResponse: Double = 0.38
    /// The rubber band iOS's scroll view applies (its constant).
    static let rubber: CGFloat = 0.55

    // MARK: The art (round 3b's measures)

    /// The art fades in over this much gap.
    static let fadeFrom: CGFloat = 36
    static let fadeTo: CGFloat = 48
    /// The pulley: rendered at 0.3 pt per mm, its frame 76 × 222 mm with
    /// the axle 150 mm under the top; the axle sits 22 pt into the gap.
    static let axle: CGFloat = 22
    static let pulleySize = CGSize(width: 22.8, height: 66.6)
    static let pulleyTop: CGFloat = axle - 45
    /// Where the cable runs on the wheel: (55 − 3.4) mm, so the wheel turns
    /// by exactly the cable's travel.
    static let wheelRadius: CGFloat = 51.6 * 0.3
    /// The 12 rendered frames are 1° apart over one notch (12°).
    static let wheelFrames = 12
    /// The lat bar at 0.29 pt per mm: 1260 × 195 mm, hung 4 mm under its
    /// top, the grips' lowest point 181 mm under that.
    static let barSize = CGSize(width: 1260 * 0.29, height: 195 * 0.29)
    static let barHang: CGFloat = 4 * 0.29
    static let barDrop: CGFloat = 181 * 0.29
    /// The braided cable: 2 pt wide, its texture repeating every 10.9 pt.
    static let cableWidth: CGFloat = 2
    static let cableTile: CGFloat = 36 / 6.6 * 2
    /// The done tick over the hub.
    static let tickRadius: CGFloat = 8.5
    /// Nothing is drawn more than this under the page's edge.
    static let overlap: CGFloat = 1

    // MARK: The motion

    /// Ready: the wheel clicks about half a notch (6°) with a small
    /// overshoot, the bar jolts 1.8 pt, the cable brightens for 0.18 s.
    static let click: Double = 0.105
    static let jolt: CGFloat = 1.8
    static let brighten: Double = 0.18
    /// A rep while loading: 0.7 s down, a beat, 0.8 s up, 9 pt of cable.
    /// The wheel and cable do the rep; the page holds still (build 28).
    static let repDown: Double = 0.7
    static let repBeat: Double = 0.25
    static let repUp: Double = 0.8
    static var repLength: Double { repDown + repBeat + repUp }
    static let repDepth: CGFloat = 9
    /// The bar swings as a damped pendulum (1.05 Hz, damping 0.085), kicked
    /// at ready, at each turn of a rep and at done; never past 0.04 rad (2.3°).
    static let swingHz: Double = 1.05
    static let swingDamping: Double = 0.085
    static let swingLimit: Double = 0.04
    static let readyKick: Double = 0.24
    static let repBottomKick: Double = 0.13
    static let repTopKick: Double = -0.09
    static let doneKick: Double = -0.1
    /// Reduce Motion's loading: an opacity pulse this long.
    static let pulsePeriod: Double = 1.2
    /// On a phone with the Dynamic Island nothing is drawn above this (the
    /// island ends at 48).
    static let edge: CGFloat = 50

    // MARK: Phases

    enum Phase: Equatable, Sendable {
        /// The finger is pulling (or the content is settling back without a
        /// refresh). `armedFor`: seconds since the pull armed, nil when not armed.
        case pulling(gap: CGFloat, armedFor: Double?)
        /// Loading, `age` seconds after letting go; `armedFor` carries the
        /// ready click's swing on.
        case loading(age: Double, armedFor: Double?)
        /// Done, `age` seconds after the reload returned (and the minimum
        /// ran), after `loaded` seconds of loading.
        case done(age: Double, loaded: Double)
    }

    /// One frame of the art.
    struct Frame: Equatable, Sendable {
        var opacity: Double
        /// The page's top edge, from the gap's top: always the gap.
        var page: CGFloat
        /// The bar's hanging point, from the gap's top: its grips on the
        /// page's edge, lifted only by the ready jolt.
        var hang: CGFloat
        /// The bar's swing, radians.
        var swing: Double
        /// The wheel's turn, radians: the cable's travel plus the click.
        var wheel: Double
        /// The cable texture's travel.
        var cable: CGFloat
        /// The ready flash, 0 to 1.
        var bright: Double
        /// The done tick, 0 to 1 (its fade and growth).
        var tick: Double

        /// Which rendered frame of the wheel shows.
        var wheelFrame: Int {
            let degrees = wheel * 180 / .pi
            let d = (degrees.truncatingRemainder(dividingBy: 12) + 12).truncatingRemainder(dividingBy: 12)
            return min(RefreshWalk.wheelFrames - 1, max(0, Int(d.rounded(.down))))
        }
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

    /// The art's opacity for a gap.
    static func fade(_ gap: CGFloat) -> Double {
        Double(min(1, max(0, (gap - fadeFrom) / (fadeTo - fadeFrom))))
    }

    /// The gap while done: held, then closed by the critically damped spring.
    static func doneGap(age: Double) -> CGFloat {
        guard age > confirm else { return hold }
        return hold * CGFloat(1 - spring(age - confirm, response: closeResponse, damping: 1))
    }

    /// One slow rep, 0 at the top to 1 at the bottom, `t` seconds in.
    static func rep(_ t: Double) -> Double {
        let u = (t.truncatingRemainder(dividingBy: repLength) + repLength).truncatingRemainder(dividingBy: repLength)
        if u < repDown { return easeInOut(u / repDown) }
        if u < repDown + repBeat { return 1 }
        return 1 - easeInOut((u - repDown - repBeat) / repUp)
    }

    /// How far a rep runs the cable on past the gap (build 28): the reps
    /// while loading, the last rep easing out when done. Art only: the wheel
    /// turns and the cable runs, the page never moves. None while pulling,
    /// none with Reduce Motion.
    static func bob(_ phase: Phase, reduceMotion rm: Bool) -> CGFloat {
        guard !rm else { return 0 }
        switch phase {
        case .pulling:
            return 0
        case .loading(let age, _):
            return repDepth * CGFloat(rep(age) * min(1, max(0, age / 0.2)))
        case .done(let age, let loaded):
            return repDepth * CGFloat(rep(loaded) * (1 - easeOut(min(1, max(0, age / 0.25)))))
        }
    }

    /// How far the ready jolt lifts the bar off the page's edge, a ring
    /// under `jolt` (build 28: the bar jolts, the page doesn't). None with
    /// Reduce Motion.
    static func lift(_ phase: Phase, reduceMotion rm: Bool) -> CGFloat {
        guard !rm, case .pulling(_, let armedFor) = phase, let a = armedFor else { return 0 }
        return jolt * CGFloat(max(0, clunk(a)))
    }

    /// The bar's swing: each kick (rad/s) rings down as a damped pendulum.
    static func swing(_ phase: Phase, reduceMotion rm: Bool) -> Double {
        guard !rm else { return 0 }
        var kicks: [(at: Double, by: Double)] = []
        let now: Double
        func reps(upTo t: Double) {
            var n = 0.0
            while n * repLength < t {
                let start = n * repLength
                if n > 0 { kicks.append((start, repTopKick)) }
                if start + repDown < t { kicks.append((start + repDown, repBottomKick)) }
                n += 1
            }
        }
        switch phase {
        case .pulling(_, let armedFor):
            guard let a = armedFor else { return 0 }
            now = a
            kicks.append((0, readyKick))
        case .loading(let age, let armedFor):
            now = age
            if let a = armedFor { kicks.append((age - a, readyKick)) }
            reps(upTo: age)
        case .done(let age, let loaded):
            now = loaded + age
            reps(upTo: loaded)
            kicks.append((loaded, doneKick))
        }
        let w = 2 * Double.pi * swingHz
        let wd = w * (1 - swingDamping * swingDamping).squareRoot()
        var s = 0.0
        for k in kicks where now >= k.at {
            let t = now - k.at
            s += k.by / wd * exp(-swingDamping * w * t) * sin(wd * t)
        }
        return min(swingLimit, max(-swingLimit, s))
    }

    /// The frame for `phase` in a gap `gap` tall.
    static func frame(_ phase: Phase, gap rawGap: CGFloat, reduceMotion rm: Bool) -> Frame {
        let gap = max(0, rawGap)
        // The page is where the scroll view has it: nothing here moves it.
        let travel = gap + bob(phase, reduceMotion: rm)
        var f = Frame(opacity: fade(gap), page: gap, hang: gap - barDrop + overlap - lift(phase, reduceMotion: rm),
                      swing: swing(phase, reduceMotion: rm),
                      wheel: Double(travel / wheelRadius), cable: travel, bright: 0, tick: 0)
        switch phase {
        case .pulling(_, let armedFor):
            if let a = armedFor, !rm {
                f.wheel += click * easeOut(min(1, a / 0.05)) + click / 3 * clunk(a)
                f.bright = max(0, 1 - a / brighten)
            } else if armedFor != nil {
                f.wheel += click
            }
        case .loading(let age, _):
            // Armed and let go: the click stays in the wheel.
            f.wheel += click
            if rm { f.opacity *= pulse(age) }
        case .done(let age, _):
            f.wheel += click
            f.tick = min(1, max(0, (age - (rm ? 0 : 0.1)) / 0.3))
        }
        return f
    }

    /// The tick's size, 0.6 to 1 on a springy grow (Reduce Motion: full size,
    /// fading in only).
    static func tickScale(_ k: Double, reduceMotion rm: Bool) -> Double {
        rm ? 1 : 0.6 + 0.4 * spring(k * 0.4, response: 0.3, damping: 0.62)
    }

    /// The lowest point drawn: the page's edge and the 1 pt overlap the
    /// grips rest on.
    static func bottom(_ f: Frame) -> CGFloat { f.hang + barDrop }

    /// The staged frames the screenshot walk captures (`-refreshStage`,
    /// UI tests only): the phase and the gap. `pull` and `age` override the
    /// stage's own (seconds for `age`).
    static func staged(_ name: String, pull: CGFloat? = nil, age: Double? = nil) -> (phase: Phase, gap: CGFloat)? {
        switch name {
        case "rest": return (.pulling(gap: 0, armedFor: nil), 0)
        case "pull":
            let g = pull ?? 70
            return (.pulling(gap: g, armedFor: nil), g)
        case "threshold":
            // The board's "Ready at 100" frame: 30 ms after arming, 104 pt down.
            let g = pull ?? 104
            return (.pulling(gap: g, armedFor: age ?? 0.03), g)
        case "loading": return (.loading(age: age ?? 0.8, armedFor: nil), hold)
        case "done":
            let a = age ?? 0.42
            return (.done(age: a, loaded: 3.5), doneGap(age: a))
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

    /// The ready click's ring: 3.4 Hz, settling over 0.12 s.
    static func clunk(_ t: Double) -> Double {
        guard t >= 0 else { return 0 }
        return exp(-t / 0.12) * sin(2 * Double.pi * 3.4 * t)
    }

    static func pulse(_ t: Double) -> Double {
        0.6 + 0.4 * (0.5 + 0.5 * cos(t / pulsePeriod * 2 * Double.pi))
    }

    static func easeInOut(_ t: Double) -> Double {
        let t = min(1, max(0, t))
        return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }
    static func easeOut(_ t: Double) -> Double { 1 - pow(1 - min(1, max(0, t)), 3) }
}
