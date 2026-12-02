import AppIntents
import ActivityKit
import SwiftUI
import WidgetKit

// A widget bundle's builder takes ten at a time, so the set is grouped.
// The order is the gallery's: the best first, the kept older kinds last
// (Readiness and Streak are what the State widget now shows, but people
// may have them placed, so they stay, restyled).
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
        StateBandWidget()
        WaterWidget()
        StepsWidget()
        HeatmapWidget()
        WeekGlanceWidget()
        NextRecordWidget()
        RecordBoardWidget()
        BattleWidget()
        WeekRingsWidget()
    }
}

struct MoreWidgets: WidgetBundle {
    var body: some Widget {
        WorkoutTrackWidget()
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

// The whole workout on the Lock Screen and in the Dynamic Island, round 2:
// 14 pt margins, a 36 pt header (coral BRUUT, the tag, the clock), one
// layout per moment shared by the banner and the Island, LOG SET kept in
// one place, and the workout track under the hero: one segment per set,
// grouped by lift. Coral is only ever the action. Always-On turns bands
// into keylines. The banner is only as tall as what it says.

private func restRange(_ s: LiveState) -> ClosedRange<Date>? {
    guard let start = s.restStarts, let end = s.restEnds, start < end else { return nil }
    return start...end
}

private func setOf(_ s: LiveState) -> String { "Set \(s.set) of \(s.of)" }
private func liftDone(_ s: LiveState) -> Int { s.liftDone ?? max(0, s.set - 1) }
private func glyph(_ s: LiveState) -> String { s.glyph ?? LiftGlyph.key(for: s.lift) }
private func firstWord(_ name: String) -> String {
    name.split(separator: " ").first.map { String($0) } ?? name
}
private func shortLift(_ s: LiveState) -> String { firstWord(s.lift) }

/// "Lift 2 of 6", from the track.
private func liftOf(_ s: LiveState) -> String? {
    guard let t = s.track, let p = WorkoutTrack.position(t) else { return nil }
    return "Lift \(p.lift + 1) of \(p.of)"
}

private struct Elapsed: View {
    let start: Date
    var body: some View {
        Text(start, style: .timer)
            .font(.system(size: WS.t13, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(WS.muted)
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .frame(width: 58, alignment: .trailing)
    }
}

private struct Countdown: View {
    let range: ClosedRange<Date>
    var size: CGFloat
    var width: CGFloat
    var color: Color = .white
    var alignment: Alignment = .leading

    var body: some View {
        Text(timerInterval: range, countsDown: true)
            .font(WS.display(size))
            .monospacedDigit()
            .foregroundStyle(color)
            .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
            .lineLimit(1)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: width, height: size >= WS.d44 ? size * 0.8 : nil, alignment: alignment)
    }
}

/// The 4 pt line at a band's foot that drains as rest runs out.
private struct Drain: View {
    let range: ClosedRange<Date>
    var body: some View {
        ProgressView(timerInterval: range, countsDown: true) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.linear)
        .tint(.white)
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

private struct RestRing: View {
    let range: ClosedRange<Date>
    var size: CGFloat
    var body: some View {
        ProgressView(timerInterval: range, countsDown: true) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.circular)
        .tint(.white)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The rest label: "REST", or on Always-On "REST · ENDS 9:43", which can't
/// go stale while the countdown waits for the next refresh.
private struct RestLabel: View {
    @Environment(\.isLuminanceReduced) private var dimmed
    let state: LiveState
    var title = "Rest"

    var body: some View {
        Group {
            if dimmed, let end = state.restEnds {
                Text("\(title.uppercased()) · ENDS \(Text(end, style: .time))")
            } else {
                Text(title.uppercased())
            }
        }
        .font(WS.label())
        .tracking(WS.labelTracking())
        .foregroundStyle(.white.opacity(0.75))
        .lineLimit(1)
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
                CompactLeading(state: context.state, look: look)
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
        case .go: WS.coral
        case .record: WS.gold
        case .complete: WS.green
        default: WS.muted
        }
    }
}

// MARK: - Lock Screen banner

private struct LockScreenView: View {
    let context: Context

    var body: some View {
        let state = context.state
        let look = LiveLook.pick(state, isStale: context.isStale)
        VStack(spacing: 0) {
            header(look)
            switch look {
            case .setReady, .lastSet: SetBody(state: state, last: look == .lastSet)
            case .resting: RestBody(state: state)
            case .nextLift: NextLiftBody(state: state)
            case .go: GoBody(state: state)
            case .record: RecordBody(state: state)
            case .allIn: AllInBody(state: state)
            case .stillTraining: StillBody(state: state)
            case .complete: DoneBody(state: state)
            case .empty: EmptyBody()
            }
        }
        .frame(maxWidth: .infinity)
        // Only as tall as what it says: "Still training?" needs less.
        .frame(height: look == .stillTraining || look == .empty ? 128 : WS.liveHeight)
        .background { CardBackground() }
    }

    private func header(_ look: LiveLook) -> some View {
        let banded = ([.resting, .go, .record, .complete] as [LiveLook]).contains(look)
        let tag = look == .lastSet ? "Last set" : WidgetText.tag(context.attributes.workoutName)
        return CardHeader(size: .live, line: !banded) {
            HStack(spacing: 9) {
                TagText(text: tag, size: WS.tagLive)
                if look != .complete {
                    Elapsed(start: context.attributes.workoutStart)
                }
            }
        }
    }
}

/// 1 · SET READY and 5 · LAST SET: the set to log is the hero, LOG SET top
/// right, the workout track along the foot.
private struct SetBody: View {
    let state: LiveState
    let last: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Glyph(glyph(state), size: 18)
                        BodyText(state.lift, size: WS.t15, weight: .semibold, color: .white)
                        // The name truncates first; the set never does.
                        if last {
                            LiftDots(done: liftDone(state), of: state.of, size: 8).layoutPriority(1)
                        } else {
                            LabelText(setOf(state)).fixedSize().layoutPriority(1)
                        }
                    }
                    .frame(height: 18)
                    DisplayText(state.load, size: WS.d44)
                }
                Spacer(minLength: 8)
                LogButton(width: 96, height: 62)
            }
            Spacer(minLength: 0)
            WorkoutFoot(state: state)
        }
        .padding(.horizontal, WS.marginLive)
        .padding(.top, 12)
        .padding(.bottom, 14)
    }
}

/// "WORKOUT · 1 of 18 sets" over the track.
private struct WorkoutFoot: View {
    let state: LiveState

    var body: some View {
        VStack(spacing: 7) {
            HStack {
                LabelText("Workout")
                Spacer(minLength: 4)
                BodyText("\(state.done) of \(state.total) sets")
            }
            if let track = state.track {
                TrackView(track: track)
            } else {
                SimpleTrack(done: state.done, total: state.total)
            }
        }
    }
}

/// A plain track for a state from an older build: done, then to go.
private struct SimpleTrack: View {
    let done: Int
    let total: Int
    var body: some View {
        let t = String(repeating: "d", count: min(done, max(total, 0))) + String(repeating: "o", count: max(0, total - done))
        TrackView(track: t.isEmpty ? "o" : t)
    }
}

/// 2 · RESTING: steel, the countdown as the hero, −15 +15 Skip.
private struct RestBody: View {
    @Environment(\.isLuminanceReduced) private var dimmed
    let state: LiveState

    var body: some View {
        ZStack(alignment: .bottom) {
            BandFill(color: WS.steel, outlined: true)
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 12) {
                    RestLabel(state: state)
                    if let range = restRange(state) {
                        Countdown(range: range, size: WS.d64, width: 150)
                    }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 14) {
                    RestButtons()
                    BodyText("Next · \(setOf(state).lowercased()) · \(state.load)", color: .white.opacity(0.8))
                }
            }
            .padding(.horizontal, WS.marginLive)
            .padding(.top, 14)
            .padding(.bottom, 16)
            .frame(maxHeight: .infinity, alignment: .bottom)
            if let range = restRange(state), !dimmed { Drain(range: range) }
        }
    }
}

/// 6 · NEXT LIFT UP: rest left, the next lift's first set right.
private struct NextLiftBody: View {
    @Environment(\.isLuminanceReduced) private var dimmed
    let state: LiveState

    var body: some View {
        ZStack(alignment: .bottom) {
            BandFill(color: WS.steel, outlined: true)
            HStack(spacing: 0) {
                VStack(alignment: .leading) {
                    RestLabel(state: state)
                    Spacer(minLength: 0)
                    if let range = restRange(state) { Countdown(range: range, size: WS.d64, width: 122) }
                }
                .padding(.horizontal, WS.marginLive)
                .frame(width: 150, alignment: .leading)
                Rectangle().fill(Color.white.opacity(0.18)).frame(width: 0.5)
                VStack(alignment: .leading) {
                    HStack {
                        LabelText(["Up next", liftOf(state)].compactMap { $0 }.joined(separator: " · "),
                                  color: .white.opacity(0.75))
                        Spacer(minLength: 4)
                        Glyph(glyph(state), size: 18)
                    }
                    Spacer(minLength: 0)
                    BodyText(state.lift, size: WS.t15, weight: .semibold, color: .white)
                    DisplayText(state.load, size: WS.d32).padding(.top, 9)
                }
                .padding(.horizontal, WS.marginLive)
            }
            .padding(.top, 14)
            .padding(.bottom, 16)
            if let range = restRange(state), !dimmed { Drain(range: range) }
        }
    }
}

/// 3 · REST OVER: the coral band is LOG SET. Always-On: a coral keyline.
private struct GoBody: View {
    @Environment(\.isLuminanceReduced) private var dimmed
    let state: LiveState

    var body: some View {
        let ink = dimmed ? WS.coral : WS.coralInk
        Button(intent: LogSetIntent()) {
            ZStack {
                BandFill(color: WS.coral, outlined: true)
                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 10) {
                        DisplayText("Go", size: WS.d64, color: ink)
                        BodyText("\(setOf(state)) · \(shortLift(state)) \(state.load)", size: WS.t15, weight: .semibold,
                                 color: ink.opacity(0.85))
                    }
                    Spacer(minLength: 8)
                    VStack(spacing: 7) {
                        Glyph("check", size: 34, color: ink)
                        DisplayText("Log set", size: 20, weight: .black, color: ink)
                    }
                    .fixedSize()
                    .padding(.bottom, 2)
                }
                .padding(WS.marginLive)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Rest over. Log \(state.lift), \(state.load)")
    }
}

/// 4 · NEW RECORD: gold for the moment, the next set and LOG SET under it.
private struct RecordBody: View {
    @Environment(\.isLuminanceReduced) private var dimmed
    let state: LiveState

    private var recordLine: String { [state.recordLift, state.record].compactMap { $0 }.joined(separator: " · ") }

    private var nextLabel: String {
        let other = state.recordLift.map { $0 != state.lift } ?? false
        return other ? "Next · \(state.lift)" : "Next · \(setOf(state))"
    }

    var body: some View {
        let ink = dimmed ? WS.gold : WS.goldInk
        VStack(spacing: 0) {
            ZStack {
                BandFill(color: WS.gold, outlined: true)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 6) {
                        DisplayText("New record", size: WS.d32, weight: .black, color: ink)
                        BodyText(recordLine, weight: .semibold, color: ink.opacity(0.85))
                    }
                    Spacer(minLength: 8)
                    PlateGlyph(size: 32, color: ink)
                }
                .padding(.horizontal, WS.marginLive)
            }
            .frame(height: 64)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        LabelText(nextLabel)
                        if let range = restRange(state) {
                            LabelText("· Rest")
                            Countdown(range: range, size: WS.t13, width: 40)
                        }
                    }
                    DisplayText(state.load, size: WS.code)
                }
                Spacer(minLength: 8)
                LogButton(width: 104, height: 40, row: true)
            }
            .padding(.horizontal, WS.marginLive)
            .frame(maxHeight: .infinity)
        }
    }
}

/// Every set ticked: FINISH where LOG SET was.
private struct AllInBody: View {
    let state: LiveState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 12) {
                    LabelText("Every set in")
                    DisplayText("All sets in", size: WS.d44)
                }
                Spacer(minLength: 8)
                FinishButton(width: 96, height: 62)
            }
            Spacer(minLength: 0)
            WorkoutFoot(state: state)
        }
        .padding(.horizontal, WS.marginLive)
        .padding(.top, 12)
        .padding(.bottom, 14)
    }
}

/// 7 · STILL TRAINING?: no band, nothing is happening; 128 pt.
private struct StillBody: View {
    let state: LiveState

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 9) {
                DisplayText("Still training?", size: WS.d32, weight: .black)
                QuietLine(state: state)
            }
            Spacer(minLength: 6)
            StillButtons(state: state, size: 17, radius: 12)
        }
        .padding(WS.marginLive)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

/// A workout with no lift yet: calm, no band, no LOG SET, no track.
private struct EmptyBody: View {
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 9) {
                DisplayText("Add your first lift", size: WS.d32, weight: .black)
                BodyText("Pick a lift in Bruut to start logging")
            }
            Spacer(minLength: 6)
            OpenBruutChip()
        }
        .padding(WS.marginLive)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

/// A neutral "Open Bruut": not the coral action.
private struct OpenBruutChip: View {
    var body: some View {
        if let url = BruutScreen.workout.url {
            Link(destination: url) {
                DisplayText("Open Bruut", size: 17)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(WS.ghost, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }
}

/// "No set logged since 9:12 PM".
private struct QuietLine: View {
    let state: LiveState

    var body: some View {
        Group {
            if let at = state.lastLogged {
                Text("No set logged since \(Text(at, style: .time))")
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

/// Keep going and Finish. Finish saves here only with every set ticked;
/// with sets left it opens Bruut, which asks first.
private struct StillButtons: View {
    let state: LiveState
    var size: CGFloat
    var radius: CGFloat

    var body: some View {
        HStack(spacing: 6) {
            Button(intent: KeepGoingIntent()) { chip("Keep going") }
                .buttonStyle(.plain)
            if state.phase == .allIn {
                Button(intent: FinishWorkoutIntent()) { chip("Finish") }
                    .buttonStyle(.plain)
            } else if let url = BruutScreen.workout.url {
                Link(destination: url) { chip("Finish") }
            }
        }
    }

    private func chip(_ text: String) -> some View {
        DisplayText(text, size: size)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(WS.ghost, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// 8 · WORKOUT COMPLETE: the green band and the numbers.
private struct DoneBody: View {
    @Environment(\.isLuminanceReduced) private var dimmed
    let state: LiveState

    var body: some View {
        let ink = dimmed ? WS.green : WS.greenInk
        VStack(spacing: 0) {
            ZStack {
                BandFill(color: WS.green, outlined: true)
                HStack {
                    DisplayText("Workout done", size: WS.d32, weight: .black, color: ink)
                    Spacer(minLength: 8)
                    Glyph("check", size: 30, color: ink)
                }
                .padding(.horizontal, WS.marginLive)
            }
            .frame(height: 58)
            HStack(alignment: .top, spacing: 8) {
                if let d = state.duration { stat(WidgetText.duration(d), "Time") }
                stat("\(state.done)", state.done == 1 ? "Set" : "Sets")
                if let v = state.volume, v > 0 { stat(WidgetText.number(v), "lb moved").layoutPriority(1) }
                if let r = state.records, r > 0 {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 5) {
                            PlateGlyph(size: 15, color: WS.gold)
                            DisplayText("\(r)", size: WS.code, color: WS.gold)
                        }
                        LabelText(r == 1 ? "Record" : "Records")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, WS.marginLive)
            .frame(maxHeight: .infinity)
        }
        .accessibilityElement(children: .combine)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            DisplayText(value, size: WS.code)
            LabelText(label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                MarkView(height: WS.markLive)
            default:
                VStack(alignment: .leading, spacing: 5) {
                    BodyText(firstWord(look == .record ? (s.recordLift ?? s.lift) : s.lift), size: WS.t15,
                             weight: .semibold, color: .white)
                    LabelText(sub(s))
                }
            }
        }
        .frame(maxWidth: 124, alignment: .leading)
        .padding(.leading, 14)
        .padding(.top, 8)
    }

    private func sub(_ s: LiveState) -> String {
        switch look {
        case .lastSet: "Last set"
        case .resting: "Next · set \(s.set)/\(s.of)"
        case .nextLift: liftOf(s).map { "Up next · \($0.lowercased())" } ?? "Up next"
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
            case .lastSet:
                VStack(alignment: .trailing, spacing: 7) {
                    Elapsed(start: context.attributes.workoutStart)
                    LiftDots(done: liftDone(s), of: s.of, size: 8)
                }
            case .complete:
                BodyText("Saved", weight: .semibold)
            default:
                Elapsed(start: context.attributes.workoutStart)
            }
        }
        .frame(maxWidth: 124, alignment: .trailing)
        .padding(.trailing, 12)
        .padding(.top, 8)
    }
}

private struct IslandBottom: View {
    let context: Context
    let look: LiveLook

    var body: some View {
        let s = context.state
        switch look {
        case .setReady, .lastSet:
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 10) {
                    DisplayText(s.load, size: WS.d44)
                    if let plates = s.plates, !plates.isEmpty {
                        HStack(spacing: 12) {
                            BodyText("\(WidgetText.plates(plates)) a side")
                            PlatesView(plates: plates, scale: 0.55)
                        }
                    } else if let track = s.track {
                        TrackView(track: track).frame(width: 228)
                    }
                }
                Spacer(minLength: 8)
                LogButton(width: 100, height: 64, radius: 22)
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
        case .resting:
            islandBand(WS.steel) {
                VStack(alignment: .leading, spacing: 7) {
                    RestLabel(state: s)
                    BodyText("\(s.load) up next", size: WS.t15, weight: .semibold, color: .white)
                }
                Spacer(minLength: 6)
                RestButtons()
            } drain: { restRange(s) }
        case .nextLift:
            islandBand(WS.steel) {
                VStack(alignment: .leading, spacing: 7) {
                    RestLabel(state: s)
                    BodyText("First set · \(s.load)", size: WS.t15, weight: .semibold, color: .white)
                }
                Spacer(minLength: 6)
                RestButtons()
            } drain: { restRange(s) }
        case .go:
            Button(intent: LogSetIntent()) {
                islandBand(WS.coral, ink: WS.coralInk) {
                    HStack(alignment: .lastTextBaseline, spacing: 14) {
                        DisplayText("Go", size: WS.d44, color: WS.coralInk)
                        DisplayText(s.load, size: WS.code, color: WS.coralInk)
                    }
                    Spacer(minLength: 6)
                    Glyph("check", size: 34, color: WS.coralInk)
                } drain: { nil }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rest over. Log \(s.lift), \(s.load)")
        case .record:
            islandBand(WS.gold, ink: WS.goldInk) {
                VStack(alignment: .leading, spacing: 9) {
                    DisplayText("New record", size: WS.d32, weight: .black, color: WS.goldInk)
                    DisplayText(s.record ?? "", size: WS.d22, color: WS.goldInk)
                }
                Spacer(minLength: 6)
                PlateGlyph(size: 36, color: WS.goldInk)
            } drain: { nil }
        case .allIn:
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 10) {
                    DisplayText("All in", size: WS.d44)
                    BodyText("\(s.done) of \(s.total) sets")
                }
                Spacer(minLength: 8)
                FinishButton(width: 100, height: 64, radius: 22)
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
        case .stillTraining:
            VStack(alignment: .leading, spacing: 14) {
                DisplayText("Still training?", size: WS.d32, weight: .black)
                HStack(spacing: 6) {
                    QuietLine(state: s)
                    Spacer(minLength: 4)
                    StillButtons(state: s, size: 16, radius: 18)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
        case .empty:
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 9) {
                    DisplayText("Add your first lift", size: WS.d32, weight: .black)
                    BodyText("Pick a lift in Bruut")
                }
                Spacer(minLength: 6)
                OpenBruutChip()
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
        case .complete:
            islandBand(WS.green, ink: WS.greenInk) {
                VStack(alignment: .leading, spacing: 9) {
                    DisplayText("Done", size: WS.d44, color: WS.greenInk)
                    BodyText(doneLine(s), weight: .semibold, color: WS.greenInk)
                }
                Spacer(minLength: 6)
                Glyph("check", size: 34, color: WS.greenInk)
            } drain: { nil }
        }
    }

    /// The Island's inset container: 88 tall, radius 30, an optional drain.
    private func islandBand<Content: View>(_ color: Color, ink: Color = .white, @ViewBuilder content: () -> Content,
                                           drain: () -> ClosedRange<Date>?) -> some View {
        let range = drain()
        return ZStack(alignment: .bottom) {
            BandFill(color: color, outlined: true, radius: WS.islandRadius)
            HStack(spacing: 8) { content() }
                .padding(.leading, 20)
                .padding(.trailing, 16)
                .frame(maxHeight: .infinity)
            if let range { Drain(range: range).padding(.horizontal, 18) }
        }
        .frame(height: WS.islandBand)
        .clipShape(RoundedRectangle(cornerRadius: WS.islandRadius, style: .continuous))
    }

    private func doneLine(_ s: LiveState) -> String {
        var parts: [String] = []
        if let d = s.duration { parts.append(WidgetText.duration(d)) }
        parts.append("\(s.done) \(s.done == 1 ? "set" : "sets")")
        if let v = s.volume, v > 0 { parts.append("\(WidgetText.number(v)) lb") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Dynamic Island, compact and minimal: one sentence, one colour

private struct CompactLeading: View {
    let state: LiveState
    let look: LiveLook

    var body: some View {
        switch look {
        case .resting, .nextLift:
            if let range = restRange(state) { RestRing(range: range, size: 20) }
        case .go: Glyph("bolt", size: 19, color: WS.coral)
        case .record: PlateGlyph(size: 18, color: WS.gold)
        case .stillTraining: Glyph("q", size: 18)
        case .complete, .allIn: Glyph("check", size: 18, color: WS.green)
        case .setReady, .lastSet, .empty: IconMarkView(height: WS.iconMark)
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
            case .resting, .nextLift:
                if let range = restRange(s) { Countdown(range: range, size: WS.d22, width: 48, alignment: .trailing) }
            case .go: DisplayText("Go", size: WS.d22, color: WS.coral)
            case .record:
                DisplayText((s.record ?? "").replacingOccurrences(of: " ", with: ""), size: 19, color: WS.gold)
            case .lastSet: DisplayText("Last", size: WS.d22)
            case .stillTraining:
                if let at = s.lastLogged {
                    Text(at, style: .timer)
                        .font(WS.display(18))
                        .monospacedDigit()
                        .foregroundStyle(WS.muted)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(1)
                } else {
                    DisplayText("\(s.done)/\(s.total)", size: WS.d22, color: WS.muted)
                }
            case .complete:
                DisplayText(s.duration.map(WidgetText.duration) ?? "Saved", size: WS.d22, color: WS.green)
            case .allIn: DisplayText("\(s.done)/\(s.total)", size: WS.d22, color: WS.green)
            case .setReady: DisplayText("\(s.set)/\(s.of)", size: WS.d22)
            case .empty:
                Text(context.attributes.workoutStart, style: .timer)
                    .font(WS.display(18))
                    .monospacedDigit()
                    .foregroundStyle(WS.muted)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: 62, alignment: .trailing)
    }
}

private struct Minimal: View {
    let state: LiveState
    let look: LiveLook

    var body: some View {
        switch look {
        case .resting, .nextLift:
            if let range = restRange(state) { RestRing(range: range, size: 24) }
        case .go: Glyph("bolt", size: 18, color: WS.coral)
        case .record: PlateGlyph(size: 20, color: WS.gold)
        case .stillTraining: Glyph("q", size: 18)
        case .complete, .allIn: Glyph("check", size: 18, color: WS.green)
        case .lastSet: LiftDots(done: liftDone(state), of: state.of, size: 4.5)
        case .setReady: DisplayText("\(state.set)/\(state.of)", size: 15)
        case .empty: IconMarkView(height: 11)
        }
    }
}

// MARK: - Buttons

/// LOG SET: the coral button, top right in every state that has it. On
/// Always-On a coral keyline, so it never glows.
private struct LogButton: View {
    @Environment(\.isLuminanceReduced) private var dimmed
    var width: CGFloat
    var height: CGFloat
    var row = false
    var radius: CGFloat = 14

    var body: some View {
        let ink = dimmed ? WS.coral : WS.coralInk
        Button(intent: LogSetIntent()) {
            Group {
                if row {
                    HStack(spacing: 7) {
                        Glyph("check", size: 17, color: ink)
                        DisplayText("Log set", size: 17, weight: .black, color: ink)
                    }
                } else {
                    VStack(spacing: 5) {
                        Glyph("check", size: height > 50 ? 22 : 17, color: ink)
                        DisplayText("Log set", size: height > 50 ? 19 : 16, weight: .black, color: ink)
                    }
                }
            }
            .frame(width: width, height: height)
            .background { BandFill(color: WS.coral, outlined: true, radius: radius) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log set")
    }
}

/// FINISH: every set is ticked, so it saves without asking.
private struct FinishButton: View {
    @Environment(\.isLuminanceReduced) private var dimmed
    var width: CGFloat
    var height: CGFloat
    var radius: CGFloat = 14

    var body: some View {
        let ink = dimmed ? WS.coral : WS.coralInk
        Button(intent: FinishWorkoutIntent()) {
            VStack(spacing: 5) {
                Glyph("flag", size: 22, color: ink)
                DisplayText("Finish", size: 19, weight: .black, color: ink)
            }
            .frame(width: width, height: height)
            .background { BandFill(color: WS.coral, outlined: true, radius: radius) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Finish workout")
    }
}

/// −15, +15 and Skip, on the same rest timer as the logger.
private struct RestButtons: View {
    var body: some View {
        HStack(spacing: 6) {
            Button(intent: LessRestIntent()) { key("−15") }
                .accessibilityLabel("15 seconds less rest")
            Button(intent: MoreRestIntent()) { key("+15") }
                .accessibilityLabel("15 seconds more rest")
            Button(intent: SkipWorkoutRestIntent()) { key("Skip") }
                .accessibilityLabel("Skip rest")
        }
        .buttonStyle(.plain)
    }

    private func key(_ text: String) -> some View {
        Text(text)
            .font(.system(size: WS.t15, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .frame(minWidth: 46, minHeight: 36)
            .background(WS.ghost, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
