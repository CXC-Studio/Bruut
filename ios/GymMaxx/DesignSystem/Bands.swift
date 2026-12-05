import SwiftUI

// How the board language says a state and asks for the action
// (design-system.md §6.3, the owner's pick "Option 1 · Ink"):
//
// - State is never a fill. `StateHeadline` sets the state word in the
//   state's colour at the display size (green trained, done, goal, ready;
//   gold record; steel ink rest, deload, saved; amber hold, back off,
//   caution), its glyph on a 14% disc of that colour, the line in white at
//   78% and numbers in white. A record carries its gold on the plate.
//   Beside the word sits one mark (`MarkView`): a ring that closes for
//   progress you finish (a workout's sets, steps, the week), the glyph on
//   a disc for a state with no progress, or the gold plate for a record.
// - Filled means press it. `ActionButton` is the one primary fill on a
//   screen: rounded and inset, with what it starts shown above it (the
//   owner's pick "D"). Its look is one switch, `ActionLook.current`.
// - `SetTrack` draws a workout's shape: one segment per set, by lift.
//
// The look of every state lives here, so one change restyles every
// screen; no screen draws its own coloured slab.

// MARK: - State tone

/// What a state is. `.open` is a plan with nothing done yet (the word
/// stays white). The look of each lives in `StateTone` and `MarkView`.
enum StateKind { case open, trained, record, rest, deload, neutral, caution }

/// How big a state headline is.
enum StateSize { case hero, foot, compact }

/// The one place a state's colours are decided.
enum StateTone {
    /// The state's colour: the word, the glyph and its disc.
    static func tint(_ k: StateKind) -> Color {
        switch k {
        case .open: Color.white
        case .trained: Sprint.done
        case .record: Sprint.gold
        case .rest, .deload, .neutral: Sprint.steelInk
        case .caution: Sprint.amber
        }
    }

    /// The disc behind a glyph: the state's colour at 14%.
    static func disc(_ k: StateKind) -> Color {
        tint(k).opacity(0.14)
    }

    /// The line under the word: white at 78% on every state.
    static let line = Color.white.opacity(0.78)
}

// MARK: - State wash

/// The one colour wash the app allows: a soft, still radial wash in the
/// state's colour behind Home's Today hero, and nowhere else. It is centred
/// on the mark (top right), never on the words, peaks at 12% (6% for a
/// plan, whose colour is white) and is gone well inside the hero's own
/// frame, so it fades to the board's black before the rows under it. Off
/// under Reduce Transparency. Not a glow: no blur, no animation, no light
/// on the words.
struct StateWash: View {
    let kind: StateKind
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// The wash's strongest point, by state.
    static func strength(_ k: StateKind) -> Double {
        k == .open ? 0.06 : 0.12
    }

    var body: some View {
        if !reduceTransparency {
            let tint = StateTone.tint(kind)
            EllipticalGradient(
                gradient: Gradient(stops: [
                    .init(color: tint.opacity(Self.strength(kind)), location: 0),
                    .init(color: tint.opacity(Self.strength(kind) * 0.35), location: 0.45),
                    .init(color: tint.opacity(0), location: 1),
                ]),
                center: UnitPoint(x: 0.86, y: 0.42),
                startRadiusFraction: 0,
                endRadiusFraction: 0.62
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - State headline

/// A state, said in words: TRAINED in green, NEW RECORD in gold, REST DAY
/// in steel ink, HOLD in amber, a plan in white. The word at the display
/// size, one line under it, and one mark on the right (`MarkView`: a ring,
/// a disc or the plate). No fill: it sits on the board like any headline.
///
/// - `.hero`: a 44 pt word, at least 100 tall, a 60 pt mark. Home's day,
///   the calendar's picked day.
/// - `.foot`: a 30 pt word, at least 60 tall, a 32 pt mark: the state at
///   the foot of a board (Train's).
/// - `.compact`: a 24 pt word, at least 52 tall, a 32 pt mark: a note over
///   a board's content, like Home's deload week.
struct StateHeadline<Mark: View>: View {
    let kind: StateKind
    let title: String
    var line: String?
    var size: StateSize
    let mark: Mark

    init(kind: StateKind, title: String, line: String? = nil, size: StateSize = .hero,
         @ViewBuilder mark: () -> Mark) {
        self.kind = kind
        self.title = title
        self.line = line
        self.size = size
        self.mark = mark()
    }

    var body: some View {
        Group {
            if size == .foot {
                HStack(alignment: .center, spacing: Space.g3) {
                    words
                    Spacer(minLength: Space.g2)
                    mark
                }
                .padding(.horizontal, Space.g4)
                .padding(.vertical, Space.g3)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            } else {
                HStack(alignment: .center, spacing: Space.g3) {
                    words
                    Spacer(minLength: 0)
                    mark
                }
                .padding(.horizontal, Space.g4)
                .padding(.top, size == .compact ? Space.g2 : Space.g4)
                .padding(.bottom, size == .compact ? Space.g2 : 15)
                .frame(maxWidth: .infinity, minHeight: size == .compact ? 52 : 100, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.map { "\(title). \($0)" } ?? title)
    }

    private var titleSize: CGFloat {
        switch size {
        case .hero: 44
        case .foot: 30
        case .compact: 24
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: size == .hero ? 6 : size == .foot ? 4 : 2) {
            Text(title)
                .font(.display(titleSize, .black))
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(StateTone.tint(kind))
            if let line {
                Text(line)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(StateTone.line)
                    .lineLimit(size == .foot ? 2 : nil)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension StateHeadline where Mark == MarkView {
    /// The headline with the state's own mark: the plate for a record, the
    /// glyph on its disc for everything else.
    init(kind: StateKind, title: String, line: String? = nil, size: StateSize = .hero) {
        self.init(kind: kind, title: title, line: line, size: size, mark: StateMark.standard(kind))
    }

    /// The headline with a given mark, like a ring for progress.
    init(kind: StateKind, title: String, line: String? = nil, size: StateSize = .hero, mark: StateMark) {
        let slot: MarkSize = size == .hero ? .hero : .row
        self.init(kind: kind, title: title, line: line, size: size) {
            MarkView(mark: mark, size: slot)
        }
    }
}

// MARK: - The mark slot

/// The one circle beside a state: 60 pt on a hero, 32 in a row or at a
/// board's foot, 18 beside a line of text.
enum MarkSize {
    case hero, row, inline

    var diameter: CGFloat {
        switch self {
        case .hero: 60
        case .row: 32
        case .inline: 18
        }
    }
}

/// What the slot holds: a ring for progress that closes, a glyph on a
/// disc for a state with no progress, or the gold plate for a record
/// (which outranks done).
enum StateMark {
    /// `progress` from 0 to 1; at 1 the ring closes on a check. `value` and
    /// `unit` are the numeral and its caps word inside the open ring.
    case ring(progress: Double, value: String? = nil, unit: String? = nil)
    case disc(StateKind)
    case plate
    /// Readiness: a score is not progress, so never a ring. A gauge on a
    /// disc: up in green (ready), pause in amber (hold), down in amber on
    /// a hatched disc (back off).
    case gauge(ReadinessGauge)

    /// A state's own mark when it has no progress to show.
    static func standard(_ k: StateKind) -> StateMark {
        k == .record ? .plate : .disc(k)
    }
}

/// Draws a `StateMark` at a slot size.
struct MarkView: View {
    let mark: StateMark
    var size: MarkSize = .hero

    var body: some View {
        switch mark {
        case .ring(let progress, let value, let unit):
            ProgressRing(progress: progress, value: value, unit: unit, size: size)
        case .disc(let kind):
            DiscGlyph(kind: kind, size: size)
        case .plate:
            plate
        case .gauge(let gauge):
            GaugeDisc(gauge: gauge, size: size)
        }
    }

    @ViewBuilder private var plate: some View {
        switch size {
        case .hero:
            GoldPlateView(compact: true)
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
        case .row:
            GoldPlateView(compact: true)
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
        case .inline:
            BoardPlate(size: 18, color: Sprint.gold)
        }
    }
}

/// Progress you close: a flat ring with square ends, 12 o'clock and
/// clockwise, a white-10% track and the green arc for what's done. Open, a
/// white numeral in the middle; at 100% a green check instead. Fixed size
/// (it doesn't follow Dynamic Type), drawn without animation, so Reduce
/// Motion needs nothing extra.
struct ProgressRing: View {
    let progress: Double
    var value: String? = nil
    var unit: String? = nil
    var size: MarkSize = .hero

    private var closed: Bool { progress >= 0.999 }

    var body: some View {
        let d = size.diameter
        let line = d * 0.11
        let fraction = min(1, max(0, progress.isFinite ? progress : 0))
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.10), lineWidth: line)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Sprint.done, style: StrokeStyle(lineWidth: line, lineCap: .butt))
                .rotationEffect(.degrees(-90))
            if closed {
                CheckGlyph()
                    .stroke(Sprint.done, style: StrokeStyle(lineWidth: max(2, d * 0.07), lineCap: .square, lineJoin: .miter))
                    .frame(width: d * 0.44, height: d * 0.44)
            } else if size != .inline, let value {
                VStack(spacing: 0) {
                    Text(value)
                        .font(.numeral(size == .hero ? (value.count > 2 ? 18 : 22) : 13))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if size == .hero, let unit {
                        Text(unit)
                            .font(.system(size: 8.5, weight: .semibold))
                            .tracking(0.4)
                            .textCase(.uppercase)
                            .foregroundStyle(Sprint.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .padding(line * 1.4)
            }
        }
        .padding(line / 2)
        .frame(width: d, height: d)
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }
}

/// A state with no progress: its glyph on a disc of its colour at 14%.
struct DiscGlyph: View {
    let kind: StateKind
    var size: MarkSize = .hero

    var body: some View {
        let d = size.diameter
        ZStack {
            Circle().fill(StateTone.disc(kind))
            symbol(d * 0.46)
                .foregroundStyle(StateTone.tint(kind))
        }
        .frame(width: d, height: d)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func symbol(_ g: CGFloat) -> some View {
        switch kind {
        case .open, .trained:
            Image(systemName: "checkmark").font(.system(size: g, weight: .black))
        case .record:
            BoardPlate(size: g, color: StateTone.tint(kind))
        case .rest:
            Image(systemName: "moon.fill").font(.system(size: g, weight: .bold))
        case .deload:
            Image(systemName: "chart.bar.fill").font(.system(size: g * 0.9, weight: .bold))
        case .neutral:
            Image(systemName: "clock").font(.system(size: g, weight: .bold))
        case .caution:
            Image(systemName: "pause.fill").font(.system(size: g * 0.9, weight: .black))
        }
    }
}

/// The three readiness calls, as a mark.
enum ReadinessGauge {
    case ready, hold, backOff

    /// The word's kind: green for ready, amber for hold and back off.
    var kind: StateKind { self == .ready ? .trained : .caution }
}

/// Readiness's mark: the call's glyph on a 14% disc of its colour; back
/// off lays 3 pt stripes at 135° over the disc, so it never relies on
/// colour alone.
struct GaugeDisc: View {
    let gauge: ReadinessGauge
    var size: MarkSize = .hero

    var body: some View {
        let d = size.diameter
        let tint = StateTone.tint(gauge.kind)
        ZStack {
            Circle().fill(StateTone.disc(gauge.kind))
            if gauge == .backOff {
                HatchStripes()
                    .stroke(tint.opacity(0.16), lineWidth: 3)
                    .clipShape(Circle())
            }
            glyph(d * 0.46)
                .foregroundStyle(tint)
        }
        .frame(width: d, height: d)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func glyph(_ g: CGFloat) -> some View {
        switch gauge {
        case .ready:
            Image(systemName: "gauge.with.dots.needle.67percent").font(.system(size: g, weight: .bold))
        case .hold:
            Image(systemName: "pause.fill").font(.system(size: g * 0.9, weight: .black))
        case .backOff:
            Image(systemName: "gauge.with.dots.needle.33percent").font(.system(size: g, weight: .bold))
        }
    }
}

/// Diagonal stripes at 135°, 6 pt apart, for the back-off disc.
nonisolated struct HatchStripes: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let h = rect.height
        var x = rect.minX - h
        while x < rect.maxX {
            p.move(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + h, y: rect.minY))
            x += 6
        }
        return p
    }
}

// MARK: - Set track

/// A workout's shape: one 5 pt segment per set, grouped by lift (2 pt
/// apart within a lift, 6 between lifts). Green done, white the set you're
/// on, gold a record set, white 12% to come.
struct SetTrack: View {
    enum Segment { case todo, current, done, record }

    /// A list of segments per lift, in the workout's order.
    let lifts: [[Segment]]

    var body: some View {
        // Every segment takes the same width, so a lift's share of the
        // track is its share of the sets; a wider gap marks a new lift.
        HStack(spacing: 2) {
            ForEach(lifts.indices, id: \.self) { i in
                // 2 + 2 + 2: 6 pt between lifts.
                if i > 0 { Color.clear.frame(width: 2) }
                ForEach(lifts[i].indices, id: \.self) { j in
                    Rectangle()
                        .fill(Self.color(lifts[i][j]))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    static func color(_ s: Segment) -> Color {
        switch s {
        case .todo: Color.white.opacity(0.12)
        case .current: Color.white
        case .done: Sprint.done
        case .record: Sprint.gold
        }
    }

    /// A plan's empty track: `sets` segments for each lift.
    static func empty(_ sets: [Int]) -> SetTrack {
        SetTrack(lifts: sets.map { Array(repeating: Segment.todo, count: max(0, $0)) })
    }
}

/// The track with its line under it in small muted text: what's left on
/// the left ("19 sets in 6 lifts"), something on the right ("about 48 min").
struct SetTrackLine: View {
    let track: SetTrack
    let leading: String
    var trailing: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            track
            HStack {
                Text(leading)
                Spacer(minLength: Space.g2)
                if let trailing { Text(trailing) }
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Sprint.muted)
            .monospacedDigit()
            .lineLimit(1)
        }
        .padding(.horizontal, Space.g4)
        .padding(.vertical, Space.g2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trailing.map { "\(leading), \($0)" } ?? leading)
    }
}

// MARK: - Action

/// How the one primary action looks, everywhere at once. The owner picked
/// `.inset` with its progress ("D"): what it starts is shown above it.
enum ActionLook {
    /// Full width, edge to edge at a board's foot, 60 tall, square.
    case band
    /// A rounded button inset from the board: 56 tall, r14, 12 from the
    /// sides and bottom, 4 on top. In the logger's dock 50 tall, 6 in.
    case inset
    /// A smaller rounded button: 48 tall, r14, a 22 pt word, the same inset.
    case compact

    /// The look the app uses.
    static let current: ActionLook = .inset
}

/// The one action on a screen, in white. Filled means press it, so
/// nothing else on the screen is filled. `ActionButton` is the button;
/// `ActionButtonLabel` is the same face for a button or link the screen
/// builds itself. Its look comes from `ActionLook.current`.
struct ActionButton: View {
    let title: String
    var detail: String? = nil
    var note: String? = nil
    var trailing: ActionButtonLabel.Trailing = .play
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ActionButtonLabel(title: title, detail: detail, note: note, trailing: trailing)
        }
        .pressFeel()
    }
}

/// The primary action's face (white #F4F4F5, black ink): the verb in the display face, one optional
/// line under it, an optional note on the right ("Bench Press first"), an
/// optional ring for the lift under way, and a play mark, the workout
/// clock and a bolt, a check, or a plus. In the logger's dock the verb is
/// 30 pt (`.displayScreen`) and the note is the set in `.numeralRow`.
struct ActionButtonLabel: View {
    enum Trailing { case play, resume, check, plus }

    let title: String
    var detail: String? = nil
    var note: String? = nil
    var trailing: Trailing = .play
    /// The lift under way's progress, drawn as a small ring on the left in
    /// the button's ink (the logger's LOG SET).
    var ring: Double? = nil
    /// The logger's dock: 50 tall and 6 in, so the dock keeps its height.
    var dock = false
    var look: ActionLook = ActionLook.current

    var body: some View {
        switch look {
        case .band:
            face(titleSize: 30)
                .frame(maxWidth: .infinity, minHeight: dock ? 62 : 60)
                .background(Sprint.primary)
                .contentShape(.rect)
        case .inset:
            face(titleSize: dock ? 30 : 28)
                .frame(maxWidth: .infinity, minHeight: dock ? 50 : 56)
                .background(Sprint.primary, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
                .padding(dock ? EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
                              : EdgeInsets(top: 4, leading: 12, bottom: 12, trailing: 12))
        case .compact:
            face(titleSize: 22)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Sprint.primary, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
                .padding(dock ? EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
                              : EdgeInsets(top: 4, leading: 12, bottom: 12, trailing: 12))
        }
    }

    private func face(titleSize: CGFloat) -> some View {
        HStack(spacing: Space.g3) {
            if let ring {
                ZStack {
                    Circle().stroke(Sprint.onPrimary.opacity(0.22), lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: min(1, max(0, ring)))
                        .stroke(Sprint.onPrimary, style: StrokeStyle(lineWidth: 3, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.display(titleSize, .black))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let detail {
                    Text(detail).font(.footnote.weight(.semibold)).opacity(0.8).lineLimit(1)
                }
            }
            Spacer(minLength: Space.g2)
            if let note {
                if dock {
                    // The set it logs: "230 × 6", upright figures.
                    Text(note)
                        .font(.numeralRow)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .fixedSize()
                } else {
                    Text(note)
                        .font(.footnote.weight(.semibold))
                        .opacity(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            switch trailing {
            case .play:
                Image(systemName: "play.fill").font(.system(size: 20, weight: .black))
            case .resume:
                HStack(spacing: Space.g2) {
                    WorkoutClock().font(.numeralRow)
                    Image(systemName: "bolt.fill").font(.system(size: 20, weight: .black))
                }
            case .check:
                Image(systemName: "checkmark").font(.system(size: 20, weight: .black))
            case .plus:
                Image(systemName: "plus").font(.system(size: 22, weight: .black))
            }
        }
        .foregroundStyle(Sprint.onPrimary)
        .padding(.horizontal, Space.g4)
    }
}

// MARK: - Rest

/// Rest while it runs, as a plain section of the logger's dock: no fill.
/// Rest is waiting, so its words are steel ink: the clock icon and REST on
/// top (with the Undo capsule beside them for a few seconds after a tick),
/// the countdown in `.numeralBig` with white digits to the end, what comes
/// next in white at 70%, −15, +15 and Skip as quiet keys on the right, and
/// a 3 pt steel-ink drain line with a hairline under it. At least 74 tall.
///
/// It ticks once a second from the start of rest inside its own
/// `TimelineView`, so nothing around it redraws with it. UI tests get a
/// still frame so the app goes idle between queries. The digits roll.
struct RestBand<Lead: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// When rest is over.
    let end: Date
    /// The whole rest, in seconds, for the drain line.
    let total: Int
    /// What comes next: "next · set 3 · 230 × 6".
    var next: String?
    /// −15 or +15 seconds.
    let adjust: (Int) -> Void
    let skip: () -> Void
    /// Beside REST: the Undo capsule for a few seconds after a tick.
    let lead: Lead

    init(end: Date, total: Int, next: String? = nil,
         adjust: @escaping (Int) -> Void, skip: @escaping () -> Void,
         @ViewBuilder lead: () -> Lead) {
        self.end = end
        self.total = total
        self.next = next
        self.adjust = adjust
        self.skip = skip
        self.lead = lead()
    }

    private var still: Bool { reduceMotion || Motion.uiTesting }

    var body: some View {
        let start = end.addingTimeInterval(-TimeInterval(max(1, total)))
        Group {
            if Motion.uiTesting {
                face(left: Self.left(end, Date.now))
            } else {
                TimelineView(.periodic(from: start, by: 1)) { context in
                    face(left: Self.left(end, context.date))
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// Whole seconds left, never below zero.
    nonisolated private static func left(_ end: Date, _ now: Date) -> Int {
        max(0, Int(end.timeIntervalSince(now).rounded(.up)))
    }

    private func face(left: Int) -> some View {
        let fraction: Double = total > 0 ? min(1, max(0, Double(left) / Double(total))) : 0
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Space.g2) {
                    HStack(spacing: 5) {
                        Image(systemName: "timer").font(.system(size: 11, weight: .bold))
                        Text("Rest")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.8)
                            .textCase(.uppercase)
                    }
                    .foregroundStyle(Sprint.steelInk)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Rest")
                    lead
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 22)
                HStack(alignment: .center, spacing: Space.g2) {
                    HStack(alignment: .lastTextBaseline, spacing: Space.g2) {
                        Text(TimeInterval(left).clock)
                            .font(.numeralBig)
                            .foregroundStyle(Color.white)
                            .contentTransition(.numericText(value: Double(left)))
                            // ±15 springs the digits; the inner one wins when both
                            // change. The countdown's roll keeps its own tuned
                            // timings, not motion tokens.
                            .animation(still ? nil : EquipmentMotion.select, value: end)
                            .animation(still ? nil : .snappy(duration: 0.28), value: left)
                            .lineLimit(1)
                            .fixedSize()
                        if let next {
                            Text(next)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.white.opacity(0.7))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    Spacer(minLength: Space.g1)
                    keys
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 3)
            .padding(.bottom, 3)
            .frame(maxWidth: .infinity, minHeight: 70.5, alignment: .leading)
            // The drain: what's left of the rest, in steel ink.
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.white.opacity(0.10))
                Rectangle()
                    .fill(Sprint.steelInk)
                    .scaleEffect(x: fraction, anchor: .leading)
            }
            .frame(height: 3)
            .accessibilityHidden(true)
            BoardRule()
        }
    }

    /// −15, +15 and Skip: quiet keys, 34 drawn and 44 to tap.
    private var keys: some View {
        HStack(spacing: 6) {
            key("−15", spoken: "15 seconds less") { adjust(-15) }
            key("+15", spoken: "15 seconds more") { adjust(15) }
            key("Skip", spoken: nil, action: skip)
                .accessibilityIdentifier("skipRest")
        }
        .fixedSize()
    }

    private func key(_ title: String, spoken: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(minWidth: 44, minHeight: 34)
                .background(Color.white.opacity(0.10), in: .capsule)
                .contentShape(MinHitShape())
        }
        .pressFeel()
        .accessibilityLabel(spoken ?? title)
    }
}
