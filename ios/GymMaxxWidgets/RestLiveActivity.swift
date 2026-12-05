import AppIntents
import ActivityKit
import SwiftUI
import WidgetKit

// A widget bundle's builder takes ten at a time, so the set is grouped.
// The order is the gallery's: the best first, the Lock Screen-only kinds
// last. Round 3 retired Week rings (Week carries its ring) and the small
// Readiness and Streak (State shows them); their Lock Screen kinds stay.
@main
struct GymMaxxWidgets: WidgetBundle {
    var body: some Widget {
        WorkoutActivityWidget()
        FirstWidgets().body
        MoreWidgets().body
        BruutControls().body
    }
}

struct FirstWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        StateWidget()
        WaterWidget()
        StepsWidget()
        HeatmapWidget()
        WeekGlanceWidget()
        NextRecordWidget()
        RecordBoardWidget()
        BattleWidget()
        WorkoutTrackWidget()
    }
}

struct MoreWidgets: WidgetBundle {
    var body: some Widget {
        SessionSmallWidget()
        MonthWidget()
        NextUpWidget()
        WeekLockWidget()
        ReadinessWidget()
        StreakWidget()
    }
}

struct BruutControls: WidgetBundle {
    var body: some Widget {
        StartWorkoutControl()
        LogWaterControl()
        RemoveWaterControl()
    }
}

private typealias Context = ActivityViewContext<WorkoutActivityAttributes>
private typealias LiveState = WorkoutActivityAttributes.ContentState

/// The Live Activity's one switch: GO as the inset button's word (the
/// owner's pick, off = this) or the round-2 full primary band.
enum LiveConfig {
    static let goBand = false
}

// The whole workout on the Lock Screen and in the Dynamic Island, in the
// app's state language (round 3). LOG SET never moves: the inset primary
// button at the banner's foot, 12 in, with this lift's ring inside it. The
// 60 pt section above it changes per state: the set and the track, rest as
// a plain section (steel-ink REST, white digits, the drain line), GO as a
// white word, a record as the gold plate and gold words, TRAINED in green
// with the closed ring. FINISH takes LOG SET's place once every set is in.

private func restRange(_ s: LiveState) -> ClosedRange<Date>? {
    guard let start = s.restStarts, let end = s.restEnds, start < end else { return nil }
    return start...end
}

private func setOf(_ s: LiveState) -> String { "Set \(s.set) of \(s.of)" }
private func liftDone(_ s: LiveState) -> Int { s.liftDone ?? max(0, s.set - 1) }
/// This lift's sets done, as the ring inside LOG SET.
private func liftRing(_ s: LiveState) -> Double { LiveLook.liftProgress(s) }
private func glyph(_ s: LiveState) -> String { s.glyph ?? LiftGlyph.key(for: s.lift) }
private func firstWord(_ name: String) -> String { name.split(separator: " ").first.map { String($0) } ?? name }
private func sets(_ s: LiveState) -> String { "\(s.done) of \(s.total) sets" }

/// "Lift 2 of 6", from the track.
private func liftOf(_ s: LiveState) -> String? {
    guard let t = s.track, let p = WorkoutTrack.position(t) else { return nil }
    return "Lift \(p.lift + 1) of \(p.of)"
}

/// The full track once every set is in (an older state has none: plain).
private func fullTrack(_ s: LiveState) -> String {
    if let t = s.track, !t.isEmpty { return t }
    return String(repeating: "d", count: min(max(s.done, 1), 60))
}

private struct Elapsed: View {
    let start: Date
    var body: some View {
        Text(start, style: .timer)
            .font(WS.numeral(WS.t13, .semibold))
            .foregroundStyle(WS.muted)
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .frame(width: 58, alignment: .trailing)
    }
}

/// A rest countdown in white upright numerals, on the system's timer.
private struct Countdown: View {
    let range: ClosedRange<Date>
    var size: CGFloat
    var width: CGFloat
    var color: Color = .white
    var alignment: Alignment = .leading

    var body: some View {
        Text(timerInterval: range, countsDown: true)
            .font(WS.numeral(size))
            .foregroundStyle(color)
            .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
            .lineLimit(1)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: width, height: size >= WS.d44 ? size * 0.8 : nil, alignment: alignment)
    }
}

/// The clock glyph and REST in steel ink; on Always-On "ENDS 9:43", which
/// can't go stale while the countdown waits for the next refresh.
private struct RestLabel: View {
    @Environment(\.isLuminanceReduced) private var dimmed
    let state: LiveState

    var body: some View {
        HStack(spacing: 5) {
            Glyph("clock", size: 12, color: WS.steelInk)
            Group {
                if dimmed, let end = state.restEnds {
                    Text("ENDS \(Text(end, style: .time))")
                } else {
                    Text("REST")
                }
            }
            .font(WS.label())
            .tracking(WS.labelTracking())
            .foregroundStyle(WS.steelInk)
            .lineLimit(1)
        }
    }
}

// MARK: - Widget

struct WorkoutActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(WS.card)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(BruutScreen.workout.url)
        } dynamicIsland: { context in
            let look = LiveLook.pick(context.state, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandLeading(context: context, look: look)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandTrailing(context: context, look: look)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandBottom(context: context, look: look)
                }
            } compactLeading: {
                CompactLeading(context: context, look: look)
            } compactTrailing: {
                CompactTrailing(context: context, look: look)
            } minimal: {
                Minimal(state: context.state, look: look)
            }
            .contentMargins(.leading, WS.islandInset, for: .expanded)
            .contentMargins(.trailing, WS.islandInset, for: .expanded)
            .contentMargins(.bottom, WS.islandInset, for: .expanded)
            .keylineTint(keyline(look))
        }
    }

    private func keyline(_ look: LiveLook) -> Color {
        switch look {
        case .go: WS.primary
        case .record: WS.gold
        case .complete: WS.green
        default: WS.muted
        }
    }
}

// MARK: - Buttons

/// LOG SET: the one primary button, always in the same place, with this
/// lift's ring and the set's load.
private struct LogSetButton: View {
    let state: LiveState
    var island = false

    var body: some View {
        Button(intent: LogSetIntent()) {
            ActionButtonFace(title: "Log set \(state.set)", load: state.load.isEmpty ? nil : state.load,
                             ring: liftRing(state), trailing: .check, size: island ? .island : .live)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log set \(state.set), \(state.lift), \(state.load)")
    }
}

/// FINISH in LOG SET's place: every set is ticked, so it saves without asking.
private struct FinishButton: View {
    let state: LiveState
    var island = false

    var body: some View {
        Button(intent: FinishWorkoutIntent()) {
            ActionButtonFace(title: "Finish", note: island ? nil : "saves to Health",
                             load: island ? "\(state.done) of \(state.total)" : nil,
                             trailing: .flag, size: island ? .island : .live)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Finish workout")
    }
}

/// −15, +15 and Skip, on the same rest timer as the logger.
private struct RestButtons: View {
    var body: some View {
        HStack(spacing: 6) {
            Button(intent: LessRestIntent()) { QuietKey(text: "−15", height: 34) }
                .accessibilityLabel("15 seconds less rest")
            Button(intent: MoreRestIntent()) { QuietKey(text: "+15", height: 34) }
                .accessibilityLabel("15 seconds more rest")
            Button(intent: SkipWorkoutRestIntent()) { QuietKey(text: "Skip", height: 34) }
                .accessibilityLabel("Skip rest")
        }
        .buttonStyle(.plain)
    }
}

/// Keep going and Finish, quiet. Finish saves here only with every set
/// ticked; with sets left it opens Bruut, which asks first.
private struct StillButtons: View {
    let state: LiveState

    var body: some View {
        HStack(spacing: 6) {
            Button(intent: KeepGoingIntent()) { QuietKey(text: "Keep going", display: true) }
                .buttonStyle(.plain)
            if state.phase == .allIn {
                Button(intent: FinishWorkoutIntent()) { QuietKey(text: "Finish", display: true) }
                    .buttonStyle(.plain)
            } else if let url = BruutScreen.workout.url {
                Link(destination: url) { QuietKey(text: "Finish", display: true) }
            }
        }
    }
}

/// A quiet Open Bruut: never the primary.
private struct OpenBruutKey: View {
    var body: some View {
        if let url = BruutScreen.workout.url {
            Link(destination: url) { QuietKey(text: "Open Bruut", display: true) }
        }
    }
}

/// "No set logged since 9:12 PM".
private struct QuietLine: View {
    let state: LiveState
    var short = false

    var body: some View {
        Group {
            if let at = state.lastLogged {
                Text("\(short ? "No set since" : "No set logged since") \(Text(at, style: .time))")
            } else {
                Text("No change for a while")
            }
        }
        .font(WS.text(WS.t13))
        .foregroundStyle(WS.muted)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }
}

// MARK: - Lock Screen banner

private struct LockScreenView: View {
    let context: Context

    var body: some View {
        let state = context.state
        let look = LiveLook.pick(state, isStale: context.isStale)
        let quiet = look == .stillTraining || look == .empty
        VStack(spacing: 0) {
            header(look)
            if look == .go && LiveConfig.goBand {
                GoBand(state: state)
            } else {
                section(look, state)
                    .padding(.horizontal, WS.marginLive)
                    .padding(.top, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: quiet ? .bottomLeading : .topLeading)
                    .padding(.bottom, quiet ? 14 : 0)
                button(look, state)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: quiet ? 128 : WS.liveHeight)
        .background { CardBackground() }
    }

    private func header(_ look: LiveLook) -> some View {
        let tag = look == .lastSet ? "Last set" : (look == .empty ? "Workout" : WidgetText.tag(context.attributes.workoutName))
        return CardHeader(size: .live, line: true) {
            HStack(spacing: 9) {
                TagText(text: tag, size: WS.tagLive)
                if look == .complete {
                    BodyText("Saved", weight: .semibold)
                } else {
                    Elapsed(start: context.attributes.workoutStart)
                }
            }
        }
    }

    /// The button pinned at the foot: LOG SET, FINISH, or nothing.
    @ViewBuilder
    private func button(_ look: LiveLook, _ s: LiveState) -> some View {
        switch look {
        case .setReady, .lastSet, .resting, .nextLift, .go, .record:
            LogSetButton(state: s).padding([.horizontal, .bottom], WS.buttonInset)
        case .allIn:
            FinishButton(state: s).padding([.horizontal, .bottom], WS.buttonInset)
        case .stillTraining, .complete, .empty:
            EmptyView()
        }
    }

    @ViewBuilder
    private func section(_ look: LiveLook, _ s: LiveState) -> some View {
        switch look {
        case .setReady, .lastSet:
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Glyph(glyph(s), size: 16)
                    BodyText(s.lift, size: WS.t15, weight: .semibold, color: .white)
                    LabelText(setOf(s)).fixedSize().layoutPriority(1)
                    Spacer(minLength: 6)
                    BodyText(sets(s)).fixedSize()
                }
                if let t = s.track { SetTrackView(track: t) }
            }
        case .resting:
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    RestLabel(state: s)
                    if let range = restRange(s) { Countdown(range: range, size: WS.d44, width: 104) }
                    Spacer(minLength: 4)
                    RestButtons()
                }
                if let range = restRange(s) { RestDrain(range: range) }
            }
        case .nextLift:
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    RestLabel(state: s)
                    if let range = restRange(s) { Countdown(range: range, size: WS.d44, width: 104) }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 4) {
                        LabelText(["Up next", liftOf(s)].compactMap { $0 }.joined(separator: " · "))
                        BodyText(s.lift, size: WS.t15, weight: .semibold, color: .white)
                    }
                }
                if let range = restRange(s) { RestDrain(range: range) }
            }
        case .go:
            HStack(alignment: .lastTextBaseline, spacing: 10) {
                DisplayText("Go", size: WS.d44)
                StateLineText(text: "Rest over · \(setOf(s).lowercased())")
                Spacer(minLength: 4)
                BodyText(sets(s)).fixedSize()
            }
        case .record:
            HStack(spacing: 10) {
                PlateMark(diameter: 40)
                VStack(alignment: .leading, spacing: 4) {
                    StateWord(text: "New record", kind: .record, size: 30)
                    StateLineText(text: [s.recordLift, s.record].compactMap { $0 }.joined(separator: " · "))
                }
                Spacer(minLength: 4)
                if let range = restRange(s) {
                    VStack(alignment: .trailing, spacing: 3) {
                        RestLabel(state: s)
                        Countdown(range: range, size: WS.d22, width: 56, alignment: .trailing)
                    }
                }
            }
        case .allIn:
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .lastTextBaseline) {
                    DisplayText("All sets in", size: WS.d32)
                    Spacer(minLength: 4)
                    BodyText(sets(s)).fixedSize()
                }
                SetTrackView(track: fullTrack(s))
            }
        case .stillTraining:
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 9) {
                    DisplayText("Still training?", size: WS.d32)
                    QuietLine(state: s)
                }
                Spacer(minLength: 6)
                StillButtons(state: s)
            }
        case .complete:
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 8) {
                        StateWord(text: "Trained", kind: .trained, size: WS.d44)
                        HStack(spacing: 14) {
                            if let d = s.duration { InlineStat(glyph: "clock", value: WidgetText.duration(d), unit: "") }
                            InlineStat(glyph: "stack", value: "\(s.done)", unit: "sets")
                            if let v = s.volume, v > 0 { InlineStat(glyph: "barbell", value: WidgetText.number(v), unit: "lb") }
                        }
                    }
                    Spacer(minLength: 4)
                    ProgressRingMark(progress: 1, diameter: WS.slotHero)
                }
                SetTrackView(track: fullTrack(s))
                SetTrackFoot(leading: "\(WidgetText.tag(context.attributes.workoutName).capitalized) · \(s.done) of \(s.total) sets",
                             trailing: (s.records ?? 0) > 0 ? "\(s.records ?? 0) \((s.records ?? 0) == 1 ? "record" : "records")" : nil,
                             trailingColor: WS.gold)
            }
        case .empty:
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 9) {
                    DisplayText("Add your first lift", size: WS.d32)
                    BodyText("Pick a lift in Bruut to start logging")
                }
                Spacer(minLength: 6)
                OpenBruutKey()
            }
        }
    }
}

/// The round-2 GO (off): the whole body is the LOG SET button.
private struct GoBand: View {
    let state: LiveState

    var body: some View {
        Button(intent: LogSetIntent()) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    DisplayText("Go", size: WS.d64, color: WS.onPrimary)
                    BodyText("\(setOf(state)) · \(firstWord(state.lift)) \(state.load)", size: WS.t15, weight: .semibold,
                             color: WS.onPrimary)
                }
                Spacer(minLength: 8)
                DisplayText("Log set", size: 20, color: WS.onPrimary)
            }
            .padding(WS.marginLive)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(WS.primary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Dynamic Island, expanded

private struct IslandLeading: View {
    let context: Context
    let look: LiveLook

    var body: some View {
        let s = context.state
        Group {
            switch look {
            case .stillTraining, .complete, .empty:
                IconMarkView(height: 14)
            case .record:
                HStack(spacing: 8) {
                    PlateMark(diameter: 32)
                    VStack(alignment: .leading, spacing: 4) {
                        BodyText(firstWord(s.recordLift ?? s.lift), size: WS.t15, weight: .semibold, color: .white)
                        NumberText(s.record ?? "", size: WS.t13, color: WS.muted)
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 4) {
                    BodyText(firstWord(s.lift), size: WS.t15, weight: .semibold, color: .white)
                    LabelText(sub(s))
                }
            }
        }
        .frame(maxWidth: 120, alignment: .leading)
        .padding(.leading, 14)
        .padding(.top, 8)
    }

    private func sub(_ s: LiveState) -> String {
        switch look {
        case .lastSet: "Last set · \(s.set) of \(s.of)"
        case .resting: "Next · set \(s.set) of \(s.of)"
        case .nextLift: liftOf(s) ?? "Up next"
        case .go: "Rest over"
        case .allIn: "All sets in"
        default: setOf(s)
        }
    }
}

private struct IslandTrailing: View {
    let context: Context
    let look: LiveLook

    var body: some View {
        let s = context.state
        Group {
            switch look {
            case .resting, .nextLift:
                if let range = restRange(s) {
                    Countdown(range: range, size: WS.d32, width: 90, alignment: .trailing)
                }
            case .go: DisplayText("Go", size: WS.d32)
            case .record: StateWord(text: "New record", kind: .record, size: WS.d22)
            case .complete: BodyText("Saved", weight: .semibold)
            default: Elapsed(start: context.attributes.workoutStart)
            }
        }
        .frame(maxWidth: 130, alignment: .trailing)
        .padding(.trailing, 12)
        .padding(.top, 8)
    }
}

private struct IslandBottom: View {
    let context: Context
    let look: LiveLook

    var body: some View {
        let s = context.state
        Group {
            switch look {
            case .setReady, .lastSet, .go, .record:
                VStack(spacing: 12) {
                    if let t = s.track { SetTrackView(track: t).padding(.horizontal, 14) }
                    LogSetButton(state: s, island: true)
                }
            case .resting, .nextLift:
                VStack(spacing: 10) {
                    HStack {
                        if let range = restRange(s) { RestDrain(range: range).frame(width: 150) }
                        Spacer(minLength: 6)
                        RestButtons()
                    }
                    .padding(.leading, 14)
                    LogSetButton(state: s, island: true)
                }
            case .allIn:
                VStack(spacing: 12) {
                    SetTrackView(track: fullTrack(s)).padding(.horizontal, 14)
                    FinishButton(state: s, island: true)
                }
            case .stillTraining:
                VStack(alignment: .leading, spacing: 12) {
                    DisplayText("Still training?", size: WS.d32)
                    HStack(spacing: 6) {
                        QuietLine(state: s, short: true)
                        Spacer(minLength: 4)
                        StillButtons(state: s)
                    }
                }
                .padding(.horizontal, 14)
            case .complete:
                HStack {
                    VStack(alignment: .leading, spacing: 8) {
                        StateWord(text: "Trained", kind: .trained, size: WS.d44)
                        BodyText(doneLine(s), weight: .semibold, color: WS.stateLine)
                    }
                    Spacer(minLength: 6)
                    ProgressRingMark(progress: 1, diameter: WS.slotHero)
                }
                .padding(.horizontal, 14)
            case .empty:
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 9) {
                        DisplayText("Add your first lift", size: WS.d32)
                        BodyText("Pick a lift in Bruut")
                    }
                    Spacer(minLength: 6)
                    OpenBruutKey()
                }
                .padding(.horizontal, 14)
            }
        }
    }

    private func doneLine(_ s: LiveState) -> String {
        var parts: [String] = []
        if let d = s.duration { parts.append(WidgetText.duration(d)) }
        parts.append("\(s.done) \(s.done == 1 ? "set" : "sets")")
        if let v = s.volume, v > 0 { parts.append("\(WidgetText.number(v)) lb") }
        if let r = s.records, r > 0 { parts.append("\(r) \(r == 1 ? "record" : "records")") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Dynamic Island, compact and minimal: one sentence, one colour

private struct CompactLeading: View {
    let context: Context
    let look: LiveLook

    var body: some View {
        let s = context.state
        switch look {
        case .setReady, .lastSet: ProgressRingMark(progress: liftRing(s), diameter: WS.slotCompact)
        case .resting, .nextLift: Glyph("clock", size: 18, color: WS.steelInk)
        case .go: Glyph("bolt", size: 19, color: WS.primary)
        case .record: PlateGlyph(size: 18, color: WS.gold)
        case .allIn, .complete: ProgressRingMark(progress: 1, diameter: WS.slotCompact)
        case .stillTraining: Glyph("q", size: 18)
        case .empty: IconMarkView(height: WS.iconMark)
        }
    }
}

private struct CompactTrailing: View {
    let context: Context
    let look: LiveLook

    var body: some View {
        let s = context.state
        Group {
            switch look {
            case .setReady: NumberText("\(s.set)/\(s.of)", size: 21)
            case .lastSet: DisplayText("Last", size: WS.d22)
            case .resting, .nextLift:
                if let range = restRange(s) { Countdown(range: range, size: 21, width: 48, alignment: .trailing) }
            case .go: DisplayText("Go", size: WS.d22, color: WS.primary)
            case .record: NumberText((s.record ?? "").replacingOccurrences(of: " ", with: ""), size: 19, color: WS.gold)
            case .allIn: NumberText("\(s.done)/\(s.total)", size: 21)
            case .stillTraining:
                if let at = s.lastLogged {
                    Text(at, style: .timer)
                        .font(WS.numeral(18))
                        .foregroundStyle(WS.muted)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(1)
                } else {
                    NumberText("\(s.done)/\(s.total)", size: 18, color: WS.muted)
                }
            case .complete: NumberText(s.duration.map(WidgetText.duration) ?? "Saved", size: 21)
            case .empty:
                Text(context.attributes.workoutStart, style: .timer)
                    .font(WS.numeral(18))
                    .foregroundStyle(WS.muted)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: 56, alignment: .trailing)
    }
}

private struct Minimal: View {
    let state: LiveState
    let look: LiveLook

    var body: some View {
        switch look {
        case .setReady, .lastSet: ProgressRingMark(progress: liftRing(state), diameter: WS.slotMinimal)
        case .resting, .nextLift:
            if let range = restRange(state) { Countdown(range: range, size: 15, width: 34, alignment: .center) }
        case .go: Glyph("bolt", size: 18, color: WS.primary)
        case .record: PlateGlyph(size: 20, color: WS.gold)
        case .allIn, .complete: ProgressRingMark(progress: 1, diameter: WS.slotMinimal)
        case .stillTraining: Glyph("q", size: 16)
        case .empty: IconMarkView(height: 11)
        }
    }
}
