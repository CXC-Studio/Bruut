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

    /// Records compare original marks. A difference between rounded display
    /// values is not the difference between mixed-unit loads.
    static func markedWeight(_ set: SetEntry, lift: Lift) -> String {
        let mark = set.recordMark
        let text = mark.map { "\($0.token) \($0.unit.symbol)" } ?? Units.text(set.weight)
        if lift.equipment == .weighted { return "+\(text)" }
        if lift.equipment == .assisted { return "\(text) assist" }
        return lift.isPair ? "\(text) each hand" : text
    }

    private static func originalComparison(set: SetEntry, lift: Lift, reps: Int, best: LiftBest) -> Beat? {
        guard lift.equipment != .bodyweight, !best.isEmpty else { return nil }
        let assist = lift.equipment == .assisted
        let top = RepPoint(weight: best.weight, reps: best.reps, mark: best.mark)
        let stronger = assist ? set.recordLoad < best.load : set.recordLoad > best.load
        let previous: RepPoint
        if stronger || set.recordLoad == best.load {
            previous = top
        } else {
            guard let point = LiftHistory.repReference(best, at: set.weight,
                                                       rule: assist ? .assist : .load, mark: set.recordMark) else { return nil }
            previous = point
        }
        func needsSource(_ point: RepPoint) -> Bool {
            guard let mark = point.mark else { return Units.current != .lb }
            return mark.unit != Units.current || !mark.matchesTarget(pounds: point.weight, displayUnit: Units.current.rawValue)
        }
        let current = RepPoint(weight: set.weight, reps: reps, mark: set.recordMark)
        guard needsSource(current) || needsSource(previous) || needsSource(top) else { return nil }
        let old = previous.mark.map { "\($0.token) \($0.unit.symbol)" } ?? "stored \(previous.weight) lb"
        let load = assist ? "\(old) assist" : lift.isPair ? "\(old) each hand" : old
        let before = "\(lift.equipment == .weighted ? "+" : "")\(load) × \(previous.reps)"
        let date = previous == top && !best.when.isEmpty ? " (\(best.when))" : ""
        let now = markedWeight(set, lift: lift)
        if stronger {
            let title = assist ? "Less help" : "Heaviest yet"
            return Beat(gain: "", label: title, line: "\(title) at \(now), previously \(before)\(date)",
                        previous: nil, kind: assist ? .lessAssist : .heaviest, before: before, was: "was \(before)")
        }
        let gain = reps - previous.reps
        guard gain > 0 else { return nil }
        return Beat(gain: "+\(gain)", label: gain == 1 ? "rep" : "reps",
                    line: "\(reps) reps at \(now), up from \(before)\(date)",
                    previous: nil, kind: .moreReps, before: before, was: "was \(before)")
    }

    static func describe(set: SetEntry, lift: Lift, over best: LiftBest) -> Beat {
        let reps = lift.unilateral ? min(set.reps, set.repsRight ?? set.reps) : set.reps
        if let exact = originalComparison(set: set, lift: lift, reps: reps, best: best) { return exact }
        let when = best.when.isEmpty ? "" : " (\(best.when))"
        // The best as a set: "70 × 10", "+20 × 6", or just the weight when
        // history kept no reps with it.
        let n: (Int) -> String = { Units.number($0) }
        let u = Units.current.symbol
        let w: (Int) -> String = { lift.equipment == .weighted ? "+\(n($0))" : n($0) }
        let bestSet = best.reps > 0 ? "\(w(best.weight)) × \(best.reps)" : w(best.weight)
        switch lift.equipment {
        case .bodyweight:
            let d = reps - best.reps
            if lift.isTimedHold {
                return Beat(gain: "+\(d)", label: "sec over best",
                            line: "\(reps) sec, up from \(best.reps) sec\(when)", previous: best.reps,
                            kind: .mostReps, before: "\(best.reps) sec", was: "was \(best.reps) sec")
            }
            return Beat(gain: "+\(d)", label: d == 1 ? "rep over best" : "reps over best",
                        line: "\(reps) reps: \(d) more than your best of \(best.reps)\(when)", previous: best.reps,
                        kind: .mostReps, before: "\(best.reps) reps", was: "was \(best.reps) reps")
        case .assisted:
            let before = best.reps > 0 ? "\(n(best.weight)) assist × \(best.reps)" : "\(n(best.weight)) assist"
            let d = best.load - set.recordLoad
            if d > 0 {
                let gap = Units.gap(best.weight, set.weight)
                return Beat(gain: "−\(gap)", label: "\(u) less help",
                            line: "\(n(set.weight)) \(u) assist: \(gap) \(u) less help than your best of \(n(best.weight))\(when)", previous: nil,
                            kind: .lessAssist, before: before, was: "was \(n(best.weight)) assist")
            }
            // The most reps done before with this much help or less.
            guard let prior = LiftHistory.repReference(best, at: set.weight, rule: .assist, mark: set.recordMark) else {
                return Beat(gain: "", label: "", line: "Your best set yet", previous: nil, kind: .best, before: "", was: "")
            }
            let r = reps - prior.reps
            let reference = "\(n(prior.weight)) assist × \(prior.reps)"
            let date = prior.load == best.load && prior.reps == best.reps ? when : ""
            return Beat(gain: "+\(r)", label: r == 1 ? "rep at this assist" : "reps at this assist",
                        line: "\(reps) reps at \(n(set.weight)) \(u) assist, up from \(prior.reps) with \(n(prior.weight)) \(u) assist\(date)", previous: nil,
                        kind: .moreReps, before: reference, was: "was \(reference)")
        default:
            let unit = lift.isPair ? "\(u) each hand" : u
            let kilos = Units.current == .kg
            if set.recordLoad > best.load {
                let d = Units.gap(set.weight, best.weight)
                // The roll counts whole pounds up to the new weight; kilograms
                // just show it.
                return Beat(gain: "+\(d)", label: "\(u) heavier",
                            line: "Heaviest yet: \(d) \(unit) over your best of \(n(best.weight)) × \(best.reps)\(when)",
                            previous: kilos ? nil : best.weight,
                            kind: .heaviest, before: bestSet, was: "was \(bestSet)")
            }
            if set.recordLoad == best.load, reps > best.reps {
                let d = reps - best.reps
                return Beat(gain: "+\(d)", label: d == 1 ? "rep at \(n(set.weight))" : "reps at \(n(set.weight))",
                            line: "\(d) more \(d == 1 ? "rep" : "reps") at \(n(set.weight)) than your best of \(n(best.weight)) × \(best.reps)\(when)",
                            previous: nil, kind: .moreReps, before: bestSet, was: "was \(bestSet)")
            }
            // The same estimate the record check uses: sets of 1 to 10 only.
            let e1 = SmartSets.estimatedMax(weight: set.weight, reps: reps) ?? 0
            let d = e1 - best.e1rm
            if d > 0, best.e1rm > 0 {
                let gap = kilos ? Units.gap(e1, best.e1rm) : "\(d)"
                return Beat(gain: "+\(gap)", label: "\(u) est. max",
                            line: "Best estimated max: \(n(e1)) \(u), up \(gap) from \(n(best.e1rm))", previous: nil,
                            kind: .estimatedMax, before: "est. max \(n(best.e1rm))", was: "est. max \(n(e1)), was \(n(best.e1rm))")
            }
            // More reps than ever at this weight or heavier, below the
            // heaviest weight: 135 × 12 when the most at 135 and up was 10.
            if let prior = LiftHistory.repReference(best, at: set.weight, rule: .load, mark: set.recordMark), reps > prior.reps {
                let r = reps - prior.reps
                let was = "\(w(prior.weight)) × \(prior.reps)"
                return Beat(gain: "+\(r)", label: r == 1 ? "rep at \(n(set.weight))" : "reps at \(n(set.weight))",
                            line: "\(reps) reps at \(n(set.weight)): \(r) more than you’ve done at that weight or heavier (\(was))",
                            previous: nil, kind: .moreReps, before: was, was: "was \(was)")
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
        setLabel = "\(HomeLiftName.shown(lift.name)) · Set \(number + 1) of \(ofSets)"
        let beat = RecordWording.describe(set: set, lift: lift, over: best)
        kind = beat.kind
        over = beat.line
        let reps = lift.unilateral ? "\(set.reps)/\(set.repsRight ?? set.reps)" : "\(set.reps)"
        let text = lift.isTimedHold ? "\(reps) sec" : lift.equipment == .bodyweight ? "\(reps) reps" :
            "\(RecordWording.markedWeight(set, lift: lift)) × \(reps)"
        setText = text
        bannerLine = beat.was.isEmpty ? text : "\(text) · \(beat.was)"
        if beat.before.isEmpty {
            previousLine = nil
        } else {
            let dated = beat.kind != .estimatedMax && (beat.kind != .moreReps || set.recordLoad == best.load)
            previousLine = !dated || best.when.isEmpty ? "Previous best: \(beat.before)" : "Previous best: \(beat.before) · \(best.when)"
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
    /// The fall, squash and hop below are the record's own choreography,
    /// tuned with the clunk, so they keep their timings, not motion tokens.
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
        guard !Task.isCancelled else { return }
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

// MARK: - The drop over the logger

/// A record set, the moment it's logged: the gold award, big enough to
/// read, falls from just above the top of the screen with gravity's
/// ease-in, lands about a third of the way down with one heavy hit (and
/// the clank when sounds are on), squashes and hops once, then holds with
/// what it beat under it before shrinking away toward the banner in the
/// dock. It never takes touches, so the next set can be logged straight
/// through it. Reduce Motion: it fades in where it lands, with the same
/// hit, and fades out. Keyed by the record, so each record drops once.
///
/// Before this, the only drop was a 44 pt award inside the dock's banner
/// row, fading in with the row while it fell: on a phone it read as the
/// banner simply appearing.
struct RecordDropLayer: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let moment: RecordMoment

    @State private var shown = false
    @State private var down = false
    @State private var squashed = false
    @State private var hop: CGFloat = 0
    @State private var landed = false
    @State private var leaving = false

    private var falls: Bool { !reduceMotion && !Motion.uiTesting }

    /// Ease-in quad: still at the top, fastest at contact, like a drop.
    /// The fall, squash, hop and leave below are the record's own
    /// choreography, tuned with the hit, so they keep their timings.
    private var fall: Animation { Animation.timingCurve(0.11, 0, 0.5, 0, duration: 0.6) }

    /// The screenshot walk's record stop holds the moment instead of leaving.
    private var holds: Bool { Motion.uiTesting && UserDefaults.standard.string(forKey: "screen") == "record" }

    /// "140" and "LB × 8" from "140 lb × 8": the number on the plate, the rest under it.
    private var plateWords: (number: String, rest: String) {
        let parts = moment.setText.split(separator: " ", maxSplits: 1).map(String.init)
        return (parts.first ?? "", parts.count > 1 ? parts[1].uppercased() : "")
    }

    var body: some View {
        GeometryReader { geo in
            let side: CGFloat = min(geo.size.width * 0.44, 170)
            // Where the award's centre comes to rest.
            let restY: CGFloat = geo.size.height * 0.30
            // Far enough up that its bottom edge starts just above the screen.
            let rise: CGFloat = restY + side / 2 + 8
            let words = plateWords
            ZStack(alignment: .top) {
                // Black 90% over the page, easing off over the dock so the
                // next set still reads (and logs) through it.
                LinearGradient(stops: [.init(color: Color.black.opacity(0.9), location: 0),
                                       .init(color: Color.black.opacity(0.9), location: 0.58),
                                       .init(color: Color.black.opacity(0.35), location: 0.74),
                                       .init(color: Color.black.opacity(0), location: 0.86)],
                               startPoint: .top, endPoint: .bottom)
                    .padding(.top, geo.safeAreaInsets.top + 52)
                .opacity((shown && !leaving) ? 1 : 0)
                VStack(spacing: Space.g4) {
                    ZStack {
                        // The short gold flash behind the plate: the only glow in the app.
                        RadialGradient(colors: [Sprint.gold.opacity(landed ? 0.42 : 0), Sprint.gold.opacity(0)],
                                       center: .center, startRadius: side * 0.3, endRadius: side * 1.05)
                            .frame(width: side * 2.1, height: side * 2.1)
                        GoldPlateView()
                            .frame(width: side, height: side)
                        VStack(spacing: 0) {
                            Text(words.number)
                                .wide(.screen)
                                .foregroundStyle(Sprint.gold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                            Text(words.rest)
                                .font(.caption2.weight(.heavy))
                                .tracking(0.6)
                                .foregroundStyle(Sprint.gold.opacity(0.85))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .frame(width: side * 0.58)
                    }
                    .frame(width: side, height: side)
                    .scaleEffect(x: squashed ? 1.05 : 1, y: squashed ? 0.93 : 1, anchor: .bottom)
                    .offset(y: (falls && !down) ? -rise : -hop)
                    DropWords(moment: moment)
                        .padding(.horizontal, Space.g6)
                        .opacity(landed ? 1 : 0)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, max(0, restY - side / 2))
                .opacity(shown ? 1 : 0)
                // Away toward the dock's banner, which stays for the tap.
                .scaleEffect(leaving ? 0.3 : 1)
                .offset(y: leaving ? geo.size.height * 0.4 : 0)
                .opacity(leaving ? 0 : 1)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task { await run() }
    }

    private func run() async {
        guard !Task.isCancelled, session.recordBanner?.id == moment.id else { return }
        guard falls else {
            withAnimation(EquipmentMotion.animation(EquipmentMotion.fade, reduceMotion: true)) {
                shown = true
                landed = true
            }
            Feel.plateOn(45)
            announce()
            try? await Task.sleep(for: .milliseconds(Motion.uiTesting ? 2500 : 1800))
            guard !Task.isCancelled, !holds else { return }
            withAnimation(EquipmentMotion.animation(EquipmentMotion.fade, reduceMotion: true)) { leaving = true }
            return
        }
        // The page dims while the award is still above the screen.
        withAnimation(Motion.fade) { shown = true }
        // One frame up top before it lets go.
        try? await Task.sleep(for: .milliseconds(30))
        guard !Task.isCancelled else { return }
        withAnimation(fall) { down = true }
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled else { return }
        guard session.recordBanner?.id == moment.id else { return }
        // Contact: one heavy hit, a squash, one small hop, and the words.
        Feel.plateOn(45)
        announce()
        withAnimation(.linear(duration: 0.05)) { squashed = true }
        try? await Task.sleep(for: .milliseconds(70))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.14)) {
            squashed = false
            hop = 14
        }
        withAnimation(.easeOut(duration: 0.3)) { landed = true }
        try? await Task.sleep(for: .milliseconds(140))
        guard !Task.isCancelled else { return }
        withAnimation(.easeIn(duration: 0.12)) { hop = 0 }
        try? await Task.sleep(for: .milliseconds(1700))
        guard !Task.isCancelled else { return }
        withAnimation(.easeIn(duration: 0.32)) { leaving = true }
    }

    /// VoiceOver hears the record as it lands; the banner stays to open it.
    private func announce() {
        let words: String = "New record. \(HomeLiftName.shown(moment.liftName)), \(moment.bannerLine)"
        AccessibilityNotification.Announcement(words).post()
    }
}

// MARK: - The words under the drop

/// What the record beat, under the falling award: the rule in gold caps
/// ("HEAVIEST WEIGHT"), the lift in the wide face and the sentence, on a
/// black-90% card with a gold 20% hairline so it reads over the set table.
private struct DropWords: View {
    let moment: RecordMoment

    var body: some View {
        VStack(spacing: 6) {
            Text(moment.kind.title)
                .font(.caption.weight(.heavy)).textCase(.uppercase).tracking(1.2)
                .foregroundStyle(Sprint.gold)
            Text(HomeLiftName.shown(moment.liftName))
                .wide(.row)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(moment.previousLine.map { "\(moment.setText) · \($0.replacingOccurrences(of: "Previous best: ", with: "was "))" } ?? moment.over)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.8))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Space.g4)
        .padding(.vertical, Space.g4)
        .background(Color.black.opacity(0.9), in: .rect(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Sprint.gold.opacity(0.2), lineWidth: 1)
        }
    }
}

// MARK: - The banner

/// The record in the dock, above rest (app-v1): the gold medal, NEW RECORD
/// in gold caps and one line of what it beat, on the dock's grey. Gold is
/// for the medal and the word only; nothing glows. It sits in its own row,
/// so it never covers the rest controls, and the session takes it away
/// after about 5 seconds. Tap it for the full record.
struct RecordBanner: View {
    let moment: RecordMoment
    let onOpen: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                BruutMedal(size: 24)
                VStack(alignment: .leading, spacing: 2) {
                    BruutEyebrow(text: "New record", color: BruutColor.gold)
                    Text(moment.bannerLine)
                        .font(BruutFont.text(14, .semibold, type))
                        .monospacedDigit()
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 8)
                BruutEndChevron(size: 10, color: BruutColor.grey2)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityLabel("New record, \(HomeLiftName.shown(moment.liftName)): \(moment.bannerLine)")
        .accessibilityHint("Opens the record")
        .accessibilityIdentifier("recordBanner")
    }
}

// MARK: - The full record

/// The whole record, from the banner, as a sheet: the large gold award with
/// the lift round the top and the set round the bottom, which rule it
/// passed, and the best it beat with its date. The award leans with the
/// phone and spins once on a shake (`TiltPlate`). Swipe down or Done.
struct RecordMomentView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let moment: RecordMoment
    /// The award has landed: the words come in.
    @State private var landed = Motion.uiTesting
    /// "See all records" pushed the Plate Wall.
    @State private var showsWall = false

    var body: some View {
        // A stack only so the Plate Wall can be pushed the way it is from
        // You; its bar stays hidden, as it was.
        NavigationStack {
            record
                .toolbarVisibility(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: $showsWall) { PlateWallView() }
        }
    }

    private var record: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 10) {
                    LgrBackKey(label: "Back to the logger") { dismiss() }
                        .padding(.leading, -2)
                    VStack(alignment: .leading, spacing: 2) {
                        BruutEyebrow(text: "New record", color: BruutColor.gold)
                            .accessibilityAddTraits(.isHeader)
                        Text(moment.setLabel)
                            .lgrSub()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 8)
                    StopControl(liftID: moment.liftID) { dismiss() }
                }
                .padding(.top, 8)

                // The hanging medal (motion spec S5): it falls onto its
                // ribbon once the page is up and swings still; a tap swings
                // it again. The catch plays Medal (and the clink if it's on).
                BruutHangingMedal(size: 132, id: "record-page-\(moment.liftID)-\(moment.setText)", drop: 48)
                    .frame(width: 200, height: 200)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Medal: \(HomeLiftName.shown(moment.liftName)), \(moment.setText)")
                    .accessibilityIdentifier("recordHero")

                VStack(spacing: 8) {
                    Text(moment.kind.title)
                        .font(BruutFont.wide(22, typeSize))
                        .foregroundStyle(BruutColor.gold)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(HomeLiftName.shown(moment.liftName))
                        .lgrTitle()
                    Text(moment.setText)
                        .font(BruutFont.wide(34, typeSize))
                        .foregroundStyle(BruutColor.text)
                        .monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if let previous = moment.previousLine {
                        Text(previous).lgrSub()
                    }
                    Text(moment.over)
                        .font(BruutFont.text(13, .medium, typeSize))
                        .foregroundStyle(BruutColor.grey3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .opacity(landed ? 1 : 0)
                .offset(y: (landed || reduceMotion) ? 0 : 8)
                .accessibilityElement(children: .combine)

                HStack(spacing: 10) {
                    ShareLink(item: "New record on \(HomeLiftName.shown(moment.liftName)): \(moment.setText). Logged with Bruut.") {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(LgrKey.plain(BruutButton.primaryHeight))
                    Button("Done") { dismiss() }
                        .buttonStyle(LgrKey.primary(BruutButton.primaryHeight))
                        .accessibilityIdentifier("recordNext")
                }
                .padding(.top, 16)

                Button("See all records") { showsWall = true }
                    .font(BruutFont.text(14, .semibold, typeSize))
                    .foregroundStyle(BruutColor.grey1)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the Plate Wall")
                    .accessibilityIdentifier("recordSeeAll")
                    .padding(.bottom, 16)
            }
            .padding(.horizontal, LgrLook.gutter)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .bruutBackground(BruutColor.page)
        .task { await catchMedal() }
    }

    /// The medal is caught 230 ms after the page is up (when its fall
    /// ends): Medal, and the words come in.
    private func catchMedal() async {
        guard !landed else { return }
        try? await Task.sleep(for: .milliseconds(230))
        if session.canLog(moment.liftID) { Feel.lgrMedalCatch(ownTap: false) }
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { landed = true }
    }

    private func impact() {
        guard session.canLog(moment.liftID) else { return }
        EquipmentMotion.clunk(45)
        withAnimation(EquipmentMotion.animation(Motion.glide, reduceMotion: reduceMotion)) { landed = true }
    }
}
