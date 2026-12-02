import SwiftUI

/// What a record set actually beat, said plainly: heavier, more reps at
/// the same weight, a higher estimated max, more reps on a bodyweight
/// lift, or less help on an assisted one. The numbers are always the
/// ones compared, so a lighter set is never "over best".
enum RecordWording {
    struct Beat {
        /// "+5", "+2", "−10"
        let gain: String
        /// "lb heavier", "reps at 230", "lb est. max", "reps over best", "lb less help"
        let label: String
        /// The whole sentence: "Heaviest yet: 5 lb over your best of 230 × 5 (Nov 18)".
        let line: String
        /// The old number the new one passed, so the moment can roll past it.
        let previous: Int?
    }

    static func describe(set: SetEntry, lift: Lift, over best: LiftBest) -> Beat {
        let reps = lift.unilateral ? min(set.reps, set.repsRight ?? set.reps) : set.reps
        let when = best.when.isEmpty ? "" : " (\(best.when))"
        switch lift.equipment {
        case .bodyweight:
            let d = reps - best.reps
            return Beat(gain: "+\(d)", label: d == 1 ? "rep over best" : "reps over best",
                        line: "\(reps) reps: \(d) more than your best of \(best.reps)\(when)", previous: best.reps)
        case .assisted:
            let d = best.weight - set.weight
            if d > 0 {
                return Beat(gain: "−\(d)", label: "lb less help",
                            line: "\(set.weight) lb assist: \(d) lb less help than your best of \(best.weight)\(when)", previous: nil)
            }
            let r = reps - best.reps
            return Beat(gain: "+\(r)", label: r == 1 ? "rep at this assist" : "reps at this assist",
                        line: "\(r) more \(r == 1 ? "rep" : "reps") at \(set.weight) lb assist than your best of \(best.reps)\(when)", previous: nil)
        default:
            let unit = lift.isPair ? "lb each" : "lb"
            if set.weight > best.weight {
                let d = set.weight - best.weight
                return Beat(gain: "+\(d)", label: "lb heavier",
                            line: "Heaviest yet: \(d) \(unit) over your best of \(best.weight) × \(best.reps)\(when)", previous: best.weight)
            }
            if set.weight == best.weight, reps > best.reps {
                let d = reps - best.reps
                return Beat(gain: "+\(d)", label: d == 1 ? "rep at \(set.weight)" : "reps at \(set.weight)",
                            line: "\(d) more \(d == 1 ? "rep" : "reps") at \(set.weight) than your best of \(best.weight) × \(best.reps)\(when)",
                            previous: nil)
            }
            // The same estimate the record check uses: sets of 1 to 10 only.
            let e1 = SmartSets.estimatedMax(weight: set.weight, reps: reps) ?? 0
            let d = e1 - best.e1rm
            if d > 0 {
                return Beat(gain: "+\(d)", label: "lb est. max",
                            line: "Best estimated max: \(e1) lb, up \(d) from \(best.e1rm)\(when)", previous: nil)
            }
            return Beat(gain: "", label: "", line: "Your best set yet", previous: nil)
        }
    }
}

/// A set that beat a best, with what the gold moment says about it.
struct RecordMoment: Identifiable, Equatable {
    let id = UUID()
    let liftName: String
    let headline: String
    let unit: String
    let over: String
    let estMax: Int?
    let gain: String
    /// What the gain counts: "lb heavier", "lb est. max", "reps over best".
    let gainLabel: String
    let setLabel: String
    let monthCount: Int
    /// The best this number had to beat, so the hero can roll past it.
    /// Nil when it isn't the same kind of number, which shows without a roll.
    let previous: Int?

    /// `best` is what the set had to beat: today's best so far.
    init(lift: Lift, set: SetEntry, best: LiftBest, number: Int, ofSets: Int, monthCount: Int) {
        liftName = lift.name
        setLabel = "\(lift.name) · Set \(number + 1) of \(ofSets)"
        self.monthCount = monthCount
        let reps = lift.unilateral ? min(set.reps, set.repsRight ?? set.reps) : set.reps
        let beat = RecordWording.describe(set: set, lift: lift, over: best)
        gain = beat.gain
        gainLabel = beat.label
        over = beat.line
        previous = beat.previous
        switch lift.equipment {
        case .bodyweight:
            headline = "\(reps)"
            unit = "reps"
            estMax = nil
        case .assisted:
            headline = "\(set.weight)"
            unit = "lb assist × \(reps)"
            estMax = nil
        default:
            headline = "\(set.weight)"
            unit = "\(lift.isPair ? "lb each" : "lb") × \(reps)"
            estMax = SmartSets.estimatedMax(weight: set.weight, reps: reps)
        }
    }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

/// The biggest moment in Bruut: three building ticks, a swell, then the
/// number turns gold on the hit (pattern A peaks at 0.48 s). Reduce Motion
/// swaps the burst for a fade but keeps the haptic and sound.
struct RecordMomentView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let moment: RecordMoment
    @State private var gold = Motion.uiTesting
    @State private var burst = false
    @State private var rise = Motion.uiTesting
    /// The hero while it rolls up to the new number.
    @State private var rolled: Int?
    /// The gold plate badge: hidden until the hit, then it slams in from
    /// 1.4x with a small wiggle and one shimmer sweeps across it.
    @State private var plate = Motion.uiTesting
    @State private var plateScale: CGFloat = 1
    @State private var plateTilt: Double = 0
    @State private var shine: CGFloat = -1.2
    /// Bumped by Replay so the headline builds again.
    @State private var plays = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            HStack {
                Text(moment.setLabel).tCap()
                Spacer()
                Button { replay() } label: {
                    Label("Replay", systemImage: "play.fill").labelStyle(.titleAndIcon)
                }
                .buttonStyle(.sprint(.secondary, .small))
                .accessibilityIdentifier("recordReplay")
            }
            .padding(.top, Space.g4)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: Space.g2) {
                badge
                    .padding(.bottom, Space.g2)
                HStack(spacing: Space.g2) {
                    LetterReveal("New record", stagger: 0.03, trigger: plays)
                        .font(.subheadline.weight(.heavy)).textCase(.uppercase).tracking(1.2)
                        .foregroundStyle(gold ? Sprint.gold : Sprint.muted)
                    // The PR tag slides in on the hit.
                    RecordTag()
                        .opacity(gold ? 1 : 0)
                        .offset(x: gold || reduceMotion ? 0 : -10)
                        .accessibilityHidden(true)
                }
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    RollNumber(rolled.map(String.init) ?? moment.headline, font: .display(120, .black),
                               color: gold ? Sprint.gold : .white,
                               animation: .spring(duration: 0.16, bounce: 0))
                        .scaleEffect(gold && !reduceMotion ? 1 : 0.94, anchor: .bottomLeading)
                    Text(moment.unit).font(.display(28, .heavy)).foregroundStyle(Sprint.muted)
                }
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                Text(moment.over).tSub()
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("New record. \(moment.headline) \(moment.unit). \(moment.over)")
            .accessibilityIdentifier("recordHero")

            HStack(spacing: Space.g2) {
                if let e = moment.estMax { tile("\(e)", "Est. max") }
                if !moment.gain.isEmpty { tile(moment.gain, moment.gainLabel, gold: true) }
                tile(ordinal(moment.monthCount), "record this month")
            }
            .opacity(rise ? 1 : 0)
            .offset(y: rise || reduceMotion ? 0 : 12)

            Spacer(minLength: 0)

            HStack(spacing: Space.g3) {
                ShareLink(item: "New record on \(moment.liftName): \(moment.headline) \(moment.unit). Logged with Bruut.") {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.sprint(.secondary, .large))
                Button(nextLabel) { session.dismissRecord() }
                    .buttonStyle(.sprint())
                    .accessibilityIdentifier("recordNext")
            }
            .padding(.bottom, Space.g4)
        }
        .padding(.horizontal, Space.g5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                Sprint.bg
                if !reduceMotion {
                    Circle()
                        .stroke(Sprint.gold.opacity(burst ? 0 : 0.7), lineWidth: burst ? 2 : 10)
                        .frame(width: 180, height: 180)
                        .scaleEffect(burst ? 3.2 : 0.4)
                        .position(x: 120, y: 360)
                }
            }
            .ignoresSafeArea()
        }
        .contentShape(.rect)
        .task { if !Motion.uiTesting { animateIn() } }
        .accessibilityAddTraits(.isModal)
    }

    /// The gold plate, with one sheen band that crosses it after the slam.
    private var badge: some View {
        let size: CGFloat = 64
        return RecordMark(size: size)
            .overlay {
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, Color.white.opacity(0.7), .clear],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: size * 0.5, height: size * 1.4)
                    .rotationEffect(.degrees(18))
                    .offset(x: shine * size)
                    .frame(width: size, height: size)
                    .mask { RecordMark(size: size) }
            }
            .scaleEffect(plateScale)
            .rotationEffect(.degrees(plateTilt))
            .opacity(plate ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var nextLabel: String {
        if let end = session.restEndsAt, end > .now { return "Next set" }
        return session.isLiftDone(session.lift.id) ? "Next lift" : "Next set"
    }

    private func tile(_ value: String, _ label: String, gold: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.display(30, .heavy)).monospacedDigit()
                .foregroundStyle(gold ? Sprint.gold : .white)
            Text(label).tCap().lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.g3)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }

    private func ordinal(_ n: Int) -> String {
        let suffix = (11...13).contains(n % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][n % 10] ?? "th"
        return "\(n)\(suffix)"
    }

    /// Timed to pattern A: the number ticks up through 0.48 s and turns gold
    /// the instant it passes the old best, on the hit. Weight records roll
    /// from a little under the old best; assistance shows without a roll.
    private func animateIn() {
        gold = false; burst = false; rise = false
        plate = false; plateScale = reduceMotion ? 1 : 1.4; plateTilt = 0; shine = -1.2
        Task {
            if let best = moment.previous, let end = Int(moment.headline), end > best, !reduceMotion {
                let start = max(0, best - max(6, min(18, (end - best) * 3)))
                rolled = start
                try? await Task.sleep(for: .milliseconds(40))
                await rollSteps(from: start, to: end, best: best, over: .milliseconds(480),
                                set: { rolled = $0 }, passed: hit)
                rolled = nil
            } else {
                try? await Task.sleep(for: .milliseconds(480))
                hit()
            }
            try? await Task.sleep(for: .milliseconds(220))
            withAnimation(Motion.calm) { rise = true }
        }
    }

    private func hit() {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.25)) { gold = true }
            withAnimation(.easeOut(duration: 0.2)) { plate = true }
        } else {
            withAnimation(.spring(duration: 0.32, bounce: 0.45)) { gold = true }
            withAnimation(.easeOut(duration: 0.7)) { burst = true }
            slam()
        }
    }

    /// The plate lands from 1.4x: scale 1.4, 0.92, 1.0 on springs, with a
    /// +6, -6, 0 degree wiggle at 125 ms a step, then one shimmer. About
    /// 0.75 s after the hit, so the whole moment is about 1.2 s. Nothing
    /// here blocks a tap.
    private func slam() {
        withAnimation(.easeOut(duration: 0.06)) { plate = true }
        withAnimation(.spring(duration: 0.18, bounce: 0.2)) { plateScale = 0.92 }
        withAnimation(.easeInOut(duration: 0.125)) { plateTilt = 6 }
        Task {
            try? await Task.sleep(for: .milliseconds(125))
            withAnimation(.easeInOut(duration: 0.125)) { plateTilt = -6 }
            try? await Task.sleep(for: .milliseconds(55))
            withAnimation(.spring(duration: 0.35, bounce: 0.5)) { plateScale = 1 }
            try? await Task.sleep(for: .milliseconds(70))
            withAnimation(.easeInOut(duration: 0.125)) { plateTilt = 0 }
            try? await Task.sleep(for: .milliseconds(100))
            withAnimation(.easeInOut(duration: 0.45)) { shine = 1.2 }
        }
    }

    private func replay() {
        Feel.record()
        plays += 1
        animateIn()
    }
}
