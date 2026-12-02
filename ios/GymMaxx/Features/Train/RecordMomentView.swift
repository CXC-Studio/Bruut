import SwiftUI

/// What a record set actually beat, said plainly: heavier, more reps at
/// the same weight, a higher estimated max, more reps on a bodyweight
/// lift, or less help on an assisted one. The numbers are always the
/// ones compared, so a lighter set is never "over best".
enum RecordWording {
    /// The rule the set passed, as the record sheet names it.
    enum Kind: Equatable, Sendable {
        case heaviest, moreReps, estimatedMax, mostReps, lessAssist, best

        var title: String {
            switch self {
            case .heaviest: "Heaviest weight"
            case .moreReps: "More reps at this weight"
            case .estimatedMax: "Best estimated max"
            case .mostReps: "Most reps"
            case .lessAssist: "Least assistance"
            case .best: "Best set yet"
            }
        }
    }

    struct Beat {
        /// "+5", "+2", "−10"
        let gain: String
        /// "lb heavier", "reps at 230", "lb est. max", "reps over best", "lb less help"
        let label: String
        /// The whole sentence: "Heaviest yet: 5 lb over your best of 230 × 5 (Nov 18)".
        let line: String
        /// The old number the new one passed, so the moment can roll past it.
        let previous: Int?
        /// Which rule fired.
        let kind: Kind
        /// The best it passed, said the way the app writes a set: "70 × 10",
        /// "12 reps", "40 assist × 8", "est. max 270". Empty when unknown.
        let before: String
        /// The banner's short comparison: "was 70 × 10", "est. max 276, was 270".
        let was: String
    }

    static func describe(set: SetEntry, lift: Lift, over best: LiftBest) -> Beat {
        let reps = lift.unilateral ? min(set.reps, set.repsRight ?? set.reps) : set.reps
        let when = best.when.isEmpty ? "" : " (\(best.when))"
        // The best as a set: "70 × 10", "+20 × 6", or just the weight when
        // history kept no reps with it.
        let w: (Int) -> String = { lift.equipment == .weighted ? "+\($0)" : "\($0)" }
        let bestSet = best.reps > 0 ? "\(w(best.weight)) × \(best.reps)" : w(best.weight)
        switch lift.equipment {
        case .bodyweight:
            let d = reps - best.reps
            return Beat(gain: "+\(d)", label: d == 1 ? "rep over best" : "reps over best",
                        line: "\(reps) reps: \(d) more than your best of \(best.reps)\(when)", previous: best.reps,
                        kind: .mostReps, before: "\(best.reps) reps", was: "was \(best.reps) reps")
        case .assisted:
            let before = best.reps > 0 ? "\(best.weight) assist × \(best.reps)" : "\(best.weight) assist"
            let d = best.weight - set.weight
            if d > 0 {
                return Beat(gain: "−\(d)", label: "lb less help",
                            line: "\(set.weight) lb assist: \(d) lb less help than your best of \(best.weight)\(when)", previous: nil,
                            kind: .lessAssist, before: before, was: "was \(best.weight) assist")
            }
            let r = reps - best.reps
            return Beat(gain: "+\(r)", label: r == 1 ? "rep at this assist" : "reps at this assist",
                        line: "\(r) more \(r == 1 ? "rep" : "reps") at \(set.weight) lb assist than your best of \(best.reps)\(when)", previous: nil,
                        kind: .moreReps, before: before, was: "was \(best.reps) reps")
        default:
            let unit = lift.isPair ? "lb each" : "lb"
            if set.weight > best.weight {
                let d = set.weight - best.weight
                return Beat(gain: "+\(d)", label: "lb heavier",
                            line: "Heaviest yet: \(d) \(unit) over your best of \(best.weight) × \(best.reps)\(when)", previous: best.weight,
                            kind: .heaviest, before: bestSet, was: "was \(bestSet)")
            }
            if set.weight == best.weight, reps > best.reps {
                let d = reps - best.reps
                return Beat(gain: "+\(d)", label: d == 1 ? "rep at \(set.weight)" : "reps at \(set.weight)",
                            line: "\(d) more \(d == 1 ? "rep" : "reps") at \(set.weight) than your best of \(best.weight) × \(best.reps)\(when)",
                            previous: nil, kind: .moreReps, before: bestSet, was: "was \(bestSet)")
            }
            // The same estimate the record check uses: sets of 1 to 10 only.
            let e1 = SmartSets.estimatedMax(weight: set.weight, reps: reps) ?? 0
            let d = e1 - best.e1rm
            if d > 0 {
                return Beat(gain: "+\(d)", label: "lb est. max",
                            line: "Best estimated max: \(e1) lb, up \(d) from \(best.e1rm)\(when)", previous: nil,
                            kind: .estimatedMax, before: "est. max \(best.e1rm)", was: "est. max \(e1), was \(best.e1rm)")
            }
            return Beat(gain: "", label: "", line: "Your best set yet", previous: nil, kind: .best, before: "", was: "")
        }
    }
}

/// A set that beat a best: what the dock's banner and the record sheet say
/// about it. Made once, when the set is ticked; never saved, so a restored
/// workout has none to replay.
struct RecordMoment: Identifiable, Equatable {
    let id = UUID()
    /// The lift and the set it belongs to, so unticking the set takes it away.
    let liftID: String
    let setID: UUID
    let liftName: String
    /// "Bench Press · Set 2 of 4"
    let setLabel: String
    let kind: RecordWording.Kind
    /// The set: "75 lb each × 10", "12 reps", "40 lb assist × 8".
    let setText: String
    /// The banner's line: "75 lb each × 10 · was 70 × 10".
    let bannerLine: String
    /// "Previous best: 70 × 10 · Nov 18", or nil when history kept none.
    let previousLine: String?
    /// The whole sentence from RecordWording.
    let over: String

    /// `best` is what the set had to beat: today's best so far.
    init(lift: Lift, set: SetEntry, best: LiftBest, number: Int, ofSets: Int) {
        liftID = lift.id
        setID = set.id
        liftName = lift.name
        setLabel = "\(lift.name) · Set \(number + 1) of \(ofSets)"
        let beat = RecordWording.describe(set: set, lift: lift, over: best)
        kind = beat.kind
        over = beat.line
        let reps = lift.unilateral ? "\(set.reps)/\(set.repsRight ?? set.reps)" : "\(set.reps)"
        let text: String
        switch lift.equipment {
        case .bodyweight: text = "\(reps) reps"
        case .assisted: text = "\(set.weight) lb assist × \(reps)"
        case .weighted: text = "+\(set.weight) lb × \(reps)"
        default: text = "\(set.weight) \(lift.isPair ? "lb each" : "lb") × \(reps)"
        }
        setText = text
        bannerLine = beat.was.isEmpty ? text : "\(text) · \(beat.was)"
        if beat.before.isEmpty {
            previousLine = nil
        } else {
            previousLine = best.when.isEmpty ? "Previous best: \(beat.before)" : "Previous best: \(beat.before) · \(best.when)"
        }
    }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

// MARK: - The drop

/// The gold award falling into place: from above the top of the screen it
/// drops with gravity's ease-in (about half a second), squashes a touch on
/// contact, hops once a few points and settles. `onImpact` runs once, at
/// contact. It never takes touches, so whatever it passes over stays
/// usable. With `falls` off (Reduce Motion, UI tests) it fades in and
/// `onImpact` runs straight away.
///
/// Size it with a frame: it fills what it's given.
struct PlateDrop<Content: View>: View {
    let falls: Bool
    /// Wait before the fall, e.g. while a sheet is still sliding up.
    var delay: Duration = .zero
    /// How high the one rebound goes, in points.
    var rebound: CGFloat = 7
    let onImpact: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var shown = false
    @State private var down = false
    @State private var squashed = false
    @State private var hop: CGFloat = 0

    /// Ease-in quad: still at the top, fastest at contact, like a drop.
    private var fall: Animation { Animation.timingCurve(0.11, 0, 0.5, 0, duration: 0.5) }

    var body: some View {
        GeometryReader { geo in
            // Far enough up to start just above the top of the screen.
            let rise = geo.frame(in: .global).maxY + 16
            content()
                .frame(width: geo.size.width, height: geo.size.height)
                .scaleEffect(x: squashed ? 1.04 : 1, y: squashed ? 0.94 : 1, anchor: .bottom)
                .offset(y: (falls && !down) ? -rise : -hop)
                .opacity(shown ? 1 : 0)
        }
        .allowsHitTesting(false)
        .task { await run() }
    }

    private func run() async {
        guard falls else {
            withAnimation(EquipmentMotion.animation(EquipmentMotion.fade, reduceMotion: true)) { shown = true }
            onImpact()
            return
        }
        shown = true
        // One frame up top before it lets go.
        try? await Task.sleep(for: delay + .milliseconds(20))
        guard !Task.isCancelled else { return }
        withAnimation(fall) { down = true }
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        onImpact()
        withAnimation(.linear(duration: 0.04)) { squashed = true }
        try? await Task.sleep(for: .milliseconds(60))
        withAnimation(.easeOut(duration: 0.12)) {
            squashed = false
            hop = rebound
        }
        try? await Task.sleep(for: .milliseconds(120))
        withAnimation(.easeIn(duration: 0.1)) { hop = 0 }
    }
}

// MARK: - The banner

/// The record in the dock, above rest: the small gold award drops in and
/// lands, then NEW RECORD and one line of what it beat. It sits in its own
/// row, so it never covers Log set or the rest controls, and the session
/// takes it away after about 5 seconds. Tap it for the full record.
struct RecordBanner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let moment: RecordMoment
    let onOpen: () -> Void
    /// The award has landed: the words come in.
    @State private var landed = false
    /// The banner gives under the award's weight for a moment.
    @State private var nudge: CGFloat = 0

    private var falls: Bool { !reduceMotion && !Motion.uiTesting }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Space.g3) {
                PlateDrop(falls: falls, rebound: 7, onImpact: impact) {
                    GoldPlateView(compact: true)
                }
                .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text("New record")
                        .font(.caption.weight(.heavy)).textCase(.uppercase).tracking(1)
                        .foregroundStyle(Sprint.gold)
                    Text(moment.bannerLine)
                        .font(.footnote.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .opacity(landed ? 1 : 0)
                .offset(x: (landed || !falls) ? 0 : -8)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Sprint.muted)
                    .opacity(landed ? 1 : 0)
            }
            .padding(.leading, Space.g1)
            .padding(.trailing, Space.g3)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Sprint.gold.opacity(0.35), lineWidth: 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .offset(y: nudge)
        .accessibilityLabel("New record, \(moment.liftName): \(moment.bannerLine)")
        .accessibilityHint("Opens the record")
        .accessibilityIdentifier("recordBanner")
    }

    /// Contact: one firm hit (with the short clank when sounds are on), the
    /// banner gives 3 pt and comes back, and the words slide in.
    private func impact() {
        Feel.plateOn(45)
        guard falls else {
            withAnimation(EquipmentMotion.animation(EquipmentMotion.fade, reduceMotion: true)) { landed = true }
            return
        }
        withAnimation(.easeOut(duration: 0.2)) { landed = true }
        withAnimation(.easeOut(duration: 0.05)) { nudge = 3 }
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            withAnimation(.spring(duration: 0.28, bounce: 0.15)) { nudge = 0 }
        }
    }
}

// MARK: - The full record

/// The whole record, from the banner, as a sheet: the large gold award with
/// the lift round the top and the set round the bottom, which rule it
/// passed, and the best it beat with its date. Swipe down or Done.
struct RecordMomentView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let moment: RecordMoment
    /// The award has landed: the words come in.
    @State private var landed = Motion.uiTesting

    var body: some View {
        ScrollView {
            VStack(spacing: Space.g4) {
                Text(moment.setLabel)
                    .tCap()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Space.g4)

                // Falls from the top of the sheet once it's up.
                PlateDrop(falls: !reduceMotion && !Motion.uiTesting, delay: .milliseconds(300), rebound: 12,
                          onImpact: impact) {
                    GoldPlateView(title: moment.liftName, detail: moment.setText)
                        .accessibilityIdentifier("recordHero")
                }
                .frame(width: 240, height: 240)
                .padding(.top, Space.g2)

                VStack(spacing: Space.g2) {
                    Text("New record")
                        .font(.subheadline.weight(.heavy)).textCase(.uppercase).tracking(1.2)
                        .foregroundStyle(Sprint.gold)
                    Text(moment.kind.title)
                        .font(.display(26, .black)).textCase(.uppercase)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(moment.setText)
                        .font(.display(34, .heavy)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if let previous = moment.previousLine {
                        Text(previous).tSub()
                    }
                    Text(moment.over)
                        .font(.footnote)
                        .foregroundStyle(Sprint.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.white)
                .opacity(landed ? 1 : 0)
                .offset(y: (landed || reduceMotion) ? 0 : 8)
                .accessibilityElement(children: .combine)

                HStack(spacing: Space.g3) {
                    ShareLink(item: "New record on \(moment.liftName): \(moment.setText). Logged with Bruut.") {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.sprint(.secondary, .large))
                    Button("Done") { dismiss() }
                        .buttonStyle(.sprint())
                        .accessibilityIdentifier("recordNext")
                }
                .padding(.top, Space.g4)
                .padding(.bottom, Space.g4)
            }
            .padding(.horizontal, Space.g5)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { Sprint.bg.ignoresSafeArea() }
    }

    private func impact() {
        EquipmentMotion.clunk(45)
        withAnimation(EquipmentMotion.animation(Motion.calm, reduceMotion: reduceMotion)) { landed = true }
    }
}
