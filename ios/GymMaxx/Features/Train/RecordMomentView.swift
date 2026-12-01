import SwiftUI

/// A set that beat a best, with what the gold moment says about it.
struct RecordMoment: Identifiable, Equatable {
    let id = UUID()
    let liftName: String
    let headline: String
    let unit: String
    let over: String
    let estMax: Int?
    let gain: String
    let setLabel: String
    let monthCount: Int
    /// The best this number had to beat, so the hero can roll past it.
    /// Nil when lower is better (assistance), which shows without a roll.
    let previous: Int?

    init(lift: Lift, set: SetEntry, number: Int, ofSets: Int, monthCount: Int) {
        liftName = lift.name
        setLabel = "\(lift.name) · Set \(number + 1) of \(ofSets)"
        self.monthCount = monthCount
        let reps = lift.unilateral ? min(set.reps, set.repsRight ?? set.reps) : set.reps
        switch lift.equipment {
        case .bodyweight:
            headline = "\(reps)"
            unit = "reps"
            gain = "+\(max(1, reps - lift.bestReps))"
            over = "\(max(1, reps - lift.bestReps)) more than your best, from \(lift.bestWhen)"
            estMax = nil
            previous = lift.bestReps
        case .assisted:
            headline = "\(set.weight)"
            unit = "lb assist × \(reps)"
            gain = "−\(max(0, lift.best - set.weight))"
            over = "\(max(0, lift.best - set.weight)) lb less help than your best, from \(lift.bestWhen)"
            estMax = nil
            previous = nil
        default:
            headline = "\(set.weight)"
            unit = "\(lift.isPair ? "lb each" : "lb") × \(reps)"
            let diff = set.weight - lift.best
            let e1 = Int((Double(set.weight) * (1 + Double(reps) / 30)).rounded())
            estMax = e1
            previous = diff > 0 ? lift.best : nil
            if diff > 0 {
                gain = "+\(diff)"
                over = "\(diff) lb over your best, from \(lift.bestWhen)"
            } else {
                gain = "+\(max(1, e1 - lift.e1rm))"
                over = "Your strongest set yet: est. max up \(max(1, e1 - lift.e1rm)) lb"
            }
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
                        .shadow(color: Sprint.gold.opacity(gold ? 0.45 : 0), radius: 24)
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
                tile(moment.gain, moment.unit.hasPrefix("reps") ? "reps over best" : "lb over best")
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
                RadialGradient(colors: [Sprint.gold.opacity(gold ? 0.28 : 0), .clear],
                               center: .init(x: 0.3, y: 0.45), startRadius: 10, endRadius: 420)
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
            .shadow(color: Sprint.gold.opacity(plate ? 0.4 : 0), radius: 16)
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

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.display(30, .heavy)).monospacedDigit()
                .foregroundStyle(label.contains("best") ? Sprint.gold : .white)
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
