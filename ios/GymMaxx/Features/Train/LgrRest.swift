import SwiftUI

// Build 29, part 2: the rest timer (notes §3), without a rest page (the
// owner's call): the docked bar in the logger and its Go state, the folded
// line over the set pad, the round pill beside the nav on other tabs, and
// the per-lift rest page.

// MARK: - What's up next

extension WorkoutSession {
    /// The set the dock and the pill name: the current lift's open set,
    /// else the first lift, in order, that still has one.
    struct UpNext: Equatable {
        let liftIndex: Int
        let lift: Lift
        let set: Int
        let row: SetEntry

        /// "230 × 6", "12 reps".
        var numbers: String { LoggerStyle.result(row, lift) }
    }

    var upNext: UpNext? {
        if let n = openSet, let row = currentSets[safe: n], !row.done, liveDecision == nil {
            return UpNext(liftIndex: liftIndex, lift: lift, set: n, row: row)
        }
        for (i, item) in lifts.enumerated() where canLog(item.id) && !skipped.contains(item.id) {
            let rows = sets[item.id] ?? []
            if let n = rows.firstIndex(where: { !$0.done }) {
                return UpNext(liftIndex: i, lift: item, set: n, row: rows[n])
            }
        }
        return nil
    }
}

/// The rest bar's words and numbers, kept apart so they can be tested.
enum RestFaces {
    /// "Go: set 3".
    static func go(set: Int) -> String { "Go: set \(set + 1)" }
    /// The pill's two lines when rest is over: "Go" over "set 2".
    static func pill(set: Int) -> (top: String, bottom: String) { ("Go", "set \(set + 1)") }
    /// What's left of the rest, 0…1, for the draining line and ring.
    static func left(end: Date, total: Int, now: Date) -> Double {
        max(0, min(1, end.timeIntervalSince(now) / Double(max(1, total))))
    }

    /// One clock for every rest timer: it ticks on whole seconds before the
    /// end, so the digits change with the 3, 2, 1 haptics, not some part of
    /// a second after them.
    static func ticks(_ end: Date) -> PeriodicTimelineSchedule {
        PeriodicTimelineSchedule(from: end.addingTimeInterval(-7200), by: 1)
    }

    /// The seconds a tick shows. A tick that lands a hair early still says
    /// its own second.
    static func seconds(end: Date, at date: Date) -> Int {
        max(0, Int((end.timeIntervalSince(date) - 0.05).rounded(.up)))
    }

    /// Where the line and the ring are heading. Gliding, each tick draws
    /// towards the next second, so they drain without stopping; still, they
    /// step to where the rest is now.
    static func drain(end: Date, total: Int, at date: Date, gliding: Bool) -> Double {
        left(end: end, total: total, now: gliding ? date.addingTimeInterval(1) : date)
    }

    /// "Next: 230 × 6", with the lift's name when it's another lift's set.
    static func next(numbers: String, lift: String?) -> String {
        "Next: " + numbers + (lift.map { " · " + $0 } ?? "")
    }
}

/// A rest's time from the timeline it sits in, so the digits and the line
/// beside them move on the same tick. UI tests read it still.
private struct RestDigits: View {
    let end: Date
    let date: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let left = Motion.uiTesting ? max(0, Int(end.timeIntervalSinceNow.rounded(.up))) : RestFaces.seconds(end: end, at: date)
        Text(TimeInterval(left).clock)
            .monospacedDigit()
            .contentTransition(.numericText(countsDown: true))
            .animation(BruutSpring.pick(BruutSpring.rollFast, reduceMotion: reduceMotion), value: left)
    }
}

// MARK: - The docked bar

/// The logger's rest bar (notes §3.1), docked full width at the foot: a
/// 3 pt line draining from the right along its top, then the countdown in
/// Unbounded 34 over the set that's next, −15, +15 and Skip. Tapping the
/// bar itself opens nothing.
struct LgrRestBar: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let end: Date

    var body: some View {
        TimelineView(RestFaces.ticks(end)) { context in
            let remaining = RestFaces.seconds(end: end, at: context.date)
            let fraction = RestFaces.drain(end: end, total: session.restTotal, at: context.date, gliding: gliding)
            VStack(spacing: 0) {
                RestLine(fraction: fraction, height: 3, end: end)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text.tight(TimeInterval(Motion.uiTesting ? max(0, Int(end.timeIntervalSinceNow.rounded(.up))) : remaining).clock, -1.2)
                            .font(BruutFont.wide(34, type))
                            .monospacedDigit()
                            .contentTransition(.numericText(countsDown: true))
                            .animation(remaining <= 3 ? BruutSpring.pick(BruutSpring.rollFast, reduceMotion: reduceMotion) : nil,
                                       value: remaining)
                            .lineLimit(1).minimumScaleFactor(0.65)
                            // Without the font's own space over and under the
                            // digits the two lines stand clear of the bar's foot.
                            .homeInk(HomeInk.value, size: 34, type)
                            .accessibilityLabel("Rest, \(remaining) seconds left")
                            .accessibilityIdentifier("restTime")
                        if let next = session.upNext {
                            Text(RestFaces.next(numbers: next.numbers,
                                                lift: next.liftIndex == session.liftIndex ? nil : next.lift.name))
                                .font(BruutFont.text(13, .semibold, type)).monospacedDigit()
                                .foregroundStyle(BruutColor.grey1)
                                .lineLimit(1).minimumScaleFactor(0.85)
                                .accessibilityLabel("Next: \(HomeLiftName.shown(next.lift.name)), set \(next.set + 1), \(next.numbers)")
                                .accessibilityIdentifier("restNext")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    key("−15", width: 56) { session.adjustRest(-15) }
                        .accessibilityLabel("15 seconds less")
                        .accessibilityIdentifier("restLess")
                    key("+15", width: 56) { session.adjustRest(15) }
                        .accessibilityLabel("15 seconds more")
                        .accessibilityIdentifier("restMore")
                    key("Skip", width: 70) { session.skipRest() }
                        .accessibilityLabel("Skip rest")
                        .accessibilityIdentifier("skipRest")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .frame(minHeight: 68)
            }
        }
        .foregroundStyle(BruutColor.text)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(BruutColor.surface.ignoresSafeArea(edges: .bottom))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("restStrip")
    }

    /// The line drains smoothly; Reduce Motion and UI tests step it.
    private var gliding: Bool { !reduceMotion && !Motion.uiTesting }

    /// Three keys alike, Skip too: a slip on a bright one would end the rest.
    private func key(_ title: String, width: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(BruutFont.text(15, .semibold, type)).monospacedDigit()
                .foregroundStyle(BruutColor.text)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .frame(minWidth: width).frame(height: 44)
                .background(Capsule().fill(BruutColor.key))
                .contentShape(.capsule)
        }
        .buttonStyle(LgrPress())
    }
}

/// Rest is over (notes §3.3): a 56 pt white pill, "▶ Go: set 3 · 230 × 6",
/// over a full line. White, not red: red stays for Start and Finish. A tap
/// goes to that set with the pad open on it.
struct LgrGoBar: View {
    @Environment(\.dynamicTypeSize) private var type
    let next: WorkoutSession.UpNext
    let go: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            RestLine(fraction: 1, height: 3)
            Button(action: go) {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill").font(BruutFont.text(13, .bold, type))
                    Text(RestFaces.go(set: next.set)).font(BruutFont.text(16, .bold, type))
                    Text(next.numbers).font(BruutFont.text(15, .medium, type)).monospacedDigit()
                        .foregroundStyle(BruutColor.ink.opacity(0.55))
                }
                .foregroundStyle(BruutColor.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity).frame(height: 56)
                .background(Capsule().fill(BruutColor.text))
                .contentShape(.capsule)
            }
            .buttonStyle(LgrPress())
            .padding(.horizontal, 16).padding(.vertical, 6)
            .accessibilityLabel("Go. \(HomeLiftName.shown(next.lift.name)), set \(next.set + 1), \(next.numbers)")
            .accessibilityHint("Opens that set")
            .accessibilityIdentifier("restGo")
        }
        .background(BruutColor.surface.ignoresSafeArea(edges: .bottom))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// Rest doesn't start on a tick (Settings › Auto-start after a set is off):
/// the bar offers it instead.
struct LgrRestPending: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "timer").font(BruutFont.text(15, .semibold, type)).foregroundStyle(BruutColor.grey1)
            Text("Rest \(TimeInterval(session.restTotal).clock)")
                .font(BruutFont.text(15, .semibold, type)).monospacedDigit()
            Spacer(minLength: 0)
            Button("Start") { session.startPendingRest() }
                .buttonStyle(BruutChipStyle())
                .accessibilityLabel("Start rest, \(TimeInterval(session.restTotal).clock)")
                .accessibilityIdentifier("startRest")
        }
        .foregroundStyle(BruutColor.text)
        .padding(.horizontal, 16)
        .frame(height: 56)
        .background(BruutColor.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { BruutColor.hair.frame(height: 1) }
    }
}

/// The 3 pt line across the top of the bar: white on #222224, draining
/// from the right without stopping: each tick is a second-long glide to the
/// next. −15 and +15 (a new end) move it on a spring instead.
struct RestLine: View {
    let fraction: Double
    var height: CGFloat = 3
    /// The rest's end, for a line that belongs to one.
    var end: Date? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let track = Color(red: 0x22 / 255, green: 0x22 / 255, blue: 0x24 / 255)

    var body: some View {
        Rectangle().fill(Self.track).frame(height: height)
            .overlay(alignment: .leading) {
                Rectangle().fill(BruutColor.text)
                    .scaleEffect(x: CGFloat(fraction), anchor: .leading)
                    .modifier(RestDrain(fraction: fraction, end: end, still: reduceMotion || Motion.uiTesting))
            }
            .accessibilityHidden(true)
    }
}

/// A rest's line or ring in motion: a second of linear drain a tick, and a
/// spring when the end itself moved. The spring is the inner of the two, so
/// it wins when both change at once.
private struct RestDrain: ViewModifier {
    let fraction: Double
    let end: Date?
    let still: Bool

    func body(content: Content) -> some View {
        content
            .animation(still ? nil : BruutSpring.settle, value: end)
            .animation(still ? nil : Motion.drain, value: fraction)
    }
}

/// One clock above the keypad, plate panel or correction. The timer is a
/// separate button so adjusting the duration never dismisses the editor.
struct LgrRestLine: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let end: Date
    let total: Int
    var gutter: CGFloat = BruutMetrics.phone.gutter
    var hint = "Closes the number pad"
    let close: () -> Void

    var body: some View {
        TimelineView(RestFaces.ticks(end)) { context in
            let remaining = RestFaces.seconds(end: end, at: context.date)
            HStack(spacing: 6) {
                Button(action: close) {
                    HStack(spacing: 6) {
                        Text("Rest").font(BruutFont.text(13, .semibold, type)).foregroundStyle(BruutColor.grey2)
                        RestDigits(end: end, date: context.date)
                            .font(BruutFont.wide(18, type))
                            .foregroundStyle(BruutColor.text)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityLabel("Rest")
                .accessibilityValue("\(remaining) seconds left")
                .accessibilityHint(hint)
                .accessibilityIdentifier("padRestLine")
                control("−15", "15 seconds less", "padRestLess") { session.adjustRest(-15) }
                control("+15", "15 seconds more", "padRestMore") { session.adjustRest(15) }
                control("Skip", "Skip rest", "padSkipRest") { session.skipRest() }
            }
            .padding(.horizontal, gutter)
            .padding(.vertical, 3)
            .overlay(alignment: .bottom) {
                RestLine(fraction: RestFaces.drain(end: end, total: total, at: context.date,
                                                   gliding: !reduceMotion && !Motion.uiTesting),
                         height: 2, end: end)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(BruutColor.surface)
    }

    private func control(_ title: String, _ label: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(BruutFont.text(14, .semibold, type)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(width: 52, height: 38)
                .background(BruutColor.key, in: Capsule())
                .frame(height: 44).contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .foregroundStyle(BruutColor.text)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

// MARK: - The pad's lines

/// The plate line under the weight (notes §2): one side of the bar drawn
/// small, the plates in words, worked out by the app's own calculator
/// (`PlateLoad`) for the bar this lift uses, and "Plates ⌃". For dumbbells,
/// the size a hand and the rack around it.
struct PadLoadLine: View {
    @Environment(\.dynamicTypeSize) private var type
    let lift: Lift
    let weight: Int
    /// Bumped when the kit changes, so the line is worked out again.
    let revision: Int

    var body: some View {
        HStack(spacing: 10) {
            if lift.equipment == .dumbbell {
                DumbbellArtView(pounds: weight, unit: Loading.unit, pair: lift.isPair)
                    .frame(width: 44, height: 30)
                    .accessibilityHidden(true)
                Text(Self.rackWords(weight: weight, rack: Loading.dumbbellRack))
                    .font(BruutFont.text(15, .semibold, type)).monospacedDigit()
            } else {
                let load = Self.load(lift: lift, weight: weight)
                BarbellLoadView(perSide: load.perSide, barWeight: Int(load.bar), bar: LiftBars.bar(for: lift).type ?? .standard,
                                animated: false)
                    .frame(width: 44, height: 34)
                    .accessibilityHidden(true)
                Text(Self.words(load))
                    .font(BruutFont.text(15, .semibold, type)).monospacedDigit()
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Text(lift.equipment == .dumbbell ? "Rack" : "Plates")
                BruutGlyphView(glyph: .chevron, size: 9, color: BruutColor.grey1).rotationEffect(.degrees(-90))
            }
            .font(BruutFont.text(13, .semibold, type))
            .foregroundStyle(BruutColor.grey1)
        }
        .foregroundStyle(BruutColor.text)
        .lineLimit(1).minimumScaleFactor(0.75)
        .accessibilityElement(children: .combine)
    }

    /// The bar's load for a stored weight, from the plates you have.
    static func load(lift: Lift, weight: Int, plates: [Double] = Loading.plates) -> PlateLoad {
        PlateLoad(target: Units.value(weight), bar: LiftBars.bar(for: lift).weight, plates: plates)
    }

    /// "45 + 45 + 2.5 a side", "Less than the bar", "… · loads as 232.5".
    static func words(_ load: PlateLoad) -> String {
        if load.target + 0.001 < load.bar { return "Less than the bar" }
        return load.exact ? load.line : "\(load.line) · loads as \(Plates.text(load.made))"
    }

    /// The plates chip: "45 + 45 + 2.5", "Bar only".
    static func chip(_ load: PlateLoad) -> String {
        if load.target + 0.001 < load.bar { return "Under the bar" }
        return load.perSide.isEmpty ? "Bar only" : Plates.line(load.perSide)
    }

    /// "55 a hand · rack 50, 55, 60".
    static func rackWords(weight: Int, rack: DumbbellRack) -> String {
        let picked = DumbbellSelector.start(for: weight, in: rack)
        let owned = rack.owned.map { Double($0) / 10 }
        let i = rack.owned.firstIndex(of: rack.tenths(forPounds: picked)) ?? max(0, owned.count - 1)
        let around = owned.isEmpty ? [] : Array(owned[max(0, i - 1)...min(owned.count - 1, i + 1)])
        let rackText = around.map(Plates.text).joined(separator: ", ")
        return "\(Units.number(picked)) each hand" + (rackText.isEmpty ? "" : " · rack \(rackText)")
    }
}

/// Effort on the reps field, only with Settings › Log effort on: Easy,
/// About right, Hard, saved with the set.
struct PadEffortLine: View {
    @Environment(\.dynamicTypeSize) private var type
    let rpe: Double?
    let pick: (Double) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text("Effort").font(BruutFont.text(13, .semibold, type)).foregroundStyle(BruutColor.grey2)
            chip("Easy", 6)
            chip("About right", 8)
            chip("Hard", 9)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("padEffort")
    }

    private func chip(_ title: String, _ value: Double) -> some View {
        Button(title) { pick(value) }
            .buttonStyle(BruutChipStyle(tone: rpe == value ? .picked : .plain))
            .accessibilityAddTraits(rpe == value ? .isSelected : [])
    }
}

/// A lift's setup chip (notes §1): 30 tall, radius 15, the quiet fill,
/// 13/600 words after a small glyph. The rest chip wears a 1.5 pt white
/// ring: it's the one changed most.
struct LgrChip: View {
    @Environment(\.dynamicTypeSize) private var type
    let text: String
    let symbol: String?
    var ringed = false
    let action: (() -> Void)?

    var body: some View {
        let face = HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol).font(BruutFont.text(12, .semibold, type))
            }
            Text(text).font(BruutFont.text(13, .semibold, type)).monospacedDigit()
        }
        .foregroundStyle(BruutColor.text)
        .lineLimit(1)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .frame(minHeight: 30)
        .background(Capsule().fill(BruutColor.chip))
        .overlay {
            if ringed { Capsule().strokeBorder(BruutColor.text, lineWidth: 1.5) }
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
        if let action {
            Button(action: action) { face }
                .buttonStyle(LgrPress())
        } else {
            face.accessibilityElement(children: .combine)
        }
    }
}

// MARK: - The pill beside the nav

/// Other tabs while a workout is under way (notes §3.4): a round glass
/// pill in the nav's own row, left of the tabs. Resting, a draining ring
/// with the time; rest over, white with "Go / set 2"; working, the lift's
/// glyph in a thin ring of the sets done. A tap opens the logger.
struct RestPill: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat = 58
    /// The nav's own glass beside it (`ShellGround`).
    var tint: Color = BottomNav.tint

    var body: some View {
        if let end = session.restEndsAt {
            TimelineView(RestFaces.ticks(end)) { context in
                pill.accessibilityValue("\(RestFaces.seconds(end: end, at: context.date)) seconds left")
            }
        } else {
            pill.accessibilityValue(state)
        }
    }

    private var pill: some View {
        Button(action: open) {
            face
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .buttonStyle(BruutPressStyle(scale: 0.92))
        .glassEffect(session.restOver ? .regular.tint(BruutColor.text) : .regular.tint(tint), in: .circle)
        .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1).allowsHitTesting(false) }
        .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel(spoken)
        .accessibilityHint("Opens the workout")
        .accessibilityIdentifier("restPill")
    }

    /// For UI tests: "resting", "go" or "working".
    private var state: String {
        if session.restEndsAt != nil { return "resting" }
        if session.restOver, session.upNext != nil { return "go" }
        return "working"
    }

    @ViewBuilder private var face: some View {
        if let end = session.restEndsAt {
            let still = reduceMotion || Motion.uiTesting
            TimelineView(RestFaces.ticks(end)) { context in
                let fraction = RestFaces.drain(end: end, total: session.restTotal, at: context.date, gliding: !still)
                ZStack {
                    Circle().stroke(RestLine.track, lineWidth: 3.5)
                    Circle()
                        .trim(from: 0, to: fraction)
                        .stroke(BruutColor.text, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .modifier(RestDrain(fraction: fraction, end: end, still: still))
                    RestDigits(end: end, date: context.date)
                        .font(BruutFont.wide(size < 58 ? 11 : 13, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        // Clear of the ring, "10:00" too.
                        .padding(.horizontal, 5)
                }
                .padding(5)
            }
        } else if session.restOver, let next = session.upNext {
            let words = RestFaces.pill(set: next.set)
            VStack(spacing: 0) {
                Text(words.top).font(BruutFont.wide(15, type))
                Text(words.bottom).font(BruutFont.text(11, .semibold, type))
            }
            .foregroundStyle(BruutColor.ink)
            .lineLimit(1).minimumScaleFactor(0.7)
        } else {
            let done = session.setsTotal > 0 ? Double(session.setsDone) / Double(session.setsTotal) : 0
            ZStack {
                Circle().stroke(RestLine.track, lineWidth: 2)
                Circle().trim(from: 0, to: done)
                    .stroke(BruutColor.text.opacity(0.7), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                BruutLiftIcon(key: BruutIcons.key(lift: (session.upNext?.lift ?? session.lift).name),
                              size: 22, color: BruutColor.text, centred: true)
            }
            .padding(6)
        }
    }

    private var spoken: String {
        if session.restEndsAt != nil { return "Resting" }
        if session.restOver, let next = session.upNext { return "Rest over. Go, set \(next.set + 1)" }
        return session.title
    }

    private func open() {
        Feel.selection()
        if session.restOver, let next = session.upNext, next.liftIndex != session.liftIndex {
            session.makeCurrent(next.liftIndex)
        }
        session.showsLogger = true
    }
}

// MARK: - Per-lift rest

/// A lift's rest (notes §3.6), a full page from its rest chip or its "···"
/// menu: the time in Unbounded 72 between − and + in 15 s steps, the
/// presets, then whether rest starts on a tick, whether it's for every
/// workout from now on (off: today only), and the default for new lifts.
struct LiftRestPage: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    let lift: Lift
    @State private var seconds: Int
    @State private var always = true
    @State private var keepFailed = false
    @AppStorage(WorkoutSession.autoRestKey) private var autoRest = true
    @AppStorage("restMain") private var restMain = 150

    static let presets = [60, 90, 120, 150, 180, 240]

    init(lift: Lift, seconds: Int) {
        self.lift = lift
        _seconds = State(initialValue: seconds)
    }

    /// A superset rests after the round: its time isn't set per lift.
    private var paired: Bool { session.partner(of: lift.id) != nil }
    private var canKeep: Bool {
        guard !session.isProgramSession else { return false }
        if case .program = RepStyleRoute(lift, in: session).target { return false }
        if case .unsaved = RepStyleRoute(lift, in: session).target { return false }
        return true
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        BruutLiftIcon(key: BruutIcons.key(lift: lift.name), size: 22, color: BruutColor.text, centred: true)
                            .frame(width: 36, height: 36)
                            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(BruutColor.text.opacity(0.16)) }
                        Text.tight(HomeLiftName.shown(lift.name), -0.7)
                            .font(BruutFont.wide(20, type))
                            .lineLimit(2).minimumScaleFactor(0.8)
                    }
                    .padding(.top, BruutPageLayout.contentTop)
                    time.padding(.top, 28)
                    presets.padding(.top, 22)
                    card.padding(.top, 24)
                    Text(paired ? "In a superset, rest starts after the last lift of the round. Set it from the round’s last lift."
                         : "Steps of 15 s. In a superset, rest starts after the last lift of the round.")
                        .font(BruutFont.text(13, .regular, type))
                        .foregroundStyle(BruutColor.grey2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                }
                .padding(.horizontal, LgrLook.gutter)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .top, spacing: 0) {
                BruutPageHeader(title: "Rest", titleShown: true, gutter: LgrLook.gutter, back: { close() }) { EmptyView() }
            }
            .foregroundStyle(BruutColor.text)
            .bruutBackground(BruutColor.page)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { _ in RestDefaultPage() }
        }
        .accessibilityIdentifier("liftRestPage")
    }

    private var time: some View {
        HStack(spacing: 0) {
            round("minus", label: "15 seconds less", enabled: !paired && seconds > 15) { seconds = max(15, seconds - 15) }
            Spacer(minLength: 4)
            VStack(spacing: 4) {
                Text.tight(TimeInterval(seconds).clock, -2.5)
                    .font(BruutFont.wide(72, type))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .sprintAnimation(Motion.roll, value: seconds)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .accessibilityIdentifier("liftRestTime")
                Text("between sets").font(BruutFont.text(15, .regular, type)).foregroundStyle(BruutColor.grey2)
            }
            Spacer(minLength: 4)
            round("plus", label: "15 seconds more", enabled: !paired && seconds < 600) { seconds = min(600, seconds + 15) }
        }
    }

    private func round(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Feel.selection()
            action()
        } label: {
            Image(systemName: symbol)
                .font(BruutFont.text(20, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .frame(width: 56, height: 56)
                .background(Circle().fill(BruutColor.key))
                .contentShape(.circle)
        }
        .buttonStyle(LgrPress())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    private var presets: some View {
        HStack(spacing: 6) {
            ForEach(Self.presets, id: \.self) { value in
                let on = value == seconds
                Button(TimeInterval(value).clock) {
                    Feel.selection()
                    seconds = value
                }
                .buttonStyle(BruutChipStyle(tone: on ? .picked : .plain))
                .disabled(paired)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("restPreset-\(value)")
            }
        }
        .lineLimit(1).minimumScaleFactor(0.8)
    }

    private var card: some View {
        VStack(spacing: 0) {
            Toggle("Start when I tick a set", isOn: $autoRest)
                .toggleStyle(.bruutSwitch)
                .frame(minHeight: 52)
                .accessibilityIdentifier("restAuto")
            BruutColor.hair.frame(height: 1)
            Toggle("Every \(HomeLiftName.shown(lift.name)) from now on", isOn: $always)
                .toggleStyle(.bruutSwitch)
                .frame(minHeight: 52)
                .disabled(!canKeep || paired)
                .accessibilityHint(canKeep ? "Off keeps this time for today only" : "This workout has no saved plan to keep it in")
                .accessibilityIdentifier("restAlways")
            BruutColor.hair.frame(height: 1)
            NavigationLink(value: "default") {
                HStack {
                    Text("Default for new lifts")
                    Spacer(minLength: 8)
                    Text(TimeInterval(restMain).clock).monospacedDigit().foregroundStyle(BruutColor.grey2)
                    BruutEndChevron(size: 10, color: BruutColor.grey2)
                }
                .frame(minHeight: 52)
                .contentShape(.rect)
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityIdentifier("restDefault")
            if keepFailed {
                Text("Couldn’t keep it for next time. Today’s rest is set.")
                    .font(BruutFont.text(13, .regular, type)).foregroundStyle(BruutColor.grey1)
                    .padding(.bottom, 10)
            }
        }
        .font(BruutFont.text(16, .medium, type))
        .padding(.horizontal, 16)
        .background(BruutColor.surface, in: .rect(cornerRadius: 18, style: .continuous))
    }

    /// Back applies it: today's rest at once, and the plan's when it is
    /// for every workout from now on.
    private func close() {
        if !paired, seconds != session.restAfter(lift.id) {
            session.chooseRestToday(seconds, for: lift.id)
        }
        if !paired, always, canKeep, seconds != lift.restSeconds {
            let route = RepStyleRoute(lift, in: session)
            var change = route.lift
            change.restSeconds = seconds
            change.restOrigin = .plan
            if !route.save(change, in: session) {
                keepFailed = true
                Feel.error()
                return
            }
        }
        dismiss()
    }
}

/// The rest a new lift starts with: the same setting as Settings › Workout.
private struct RestDefaultPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @AppStorage("restMain") private var restMain = 150

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            PrfStepper(value: PrfTime.minSec(restMain), label: "Rest timer", canDown: restMain > 60, canUp: restMain < 300,
                       id: "restDefaultStepper", down: { restMain = max(60, restMain - 15) }, up: { restMain = min(300, restMain + 15) })
            Text("New lifts start with this. A lift you set keeps its own.")
                .font(BruutFont.text(13, .regular, type)).foregroundStyle(BruutColor.grey2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, LgrLook.gutter)
        .padding(.top, BruutPageLayout.contentTop)
        .safeAreaInset(edge: .top, spacing: 0) {
            BruutPageHeader(title: "Default rest", titleShown: true, gutter: LgrLook.gutter, back: { dismiss() }) { EmptyView() }
        }
        .foregroundStyle(BruutColor.text)
        .bruutBackground(BruutColor.page)
        .toolbar(.hidden, for: .navigationBar)
    }
}
