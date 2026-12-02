import AppIntents
import ActivityKit
import SwiftUI
import WidgetKit

@main
struct GymMaxxWidgets: WidgetBundle {
    var body: some Widget {
        WorkoutActivityWidget()
        TodayWidget()
        StateBandWidget()
        ReadinessWidget()
        StreakWidget()
        StepsWidget()
        HeatmapWidget()
        WaterWidget()
        StartWorkoutControl()
        LogWaterControl()
    }
}

private typealias Context = ActivityViewContext<WorkoutActivityAttributes>
private typealias LiveState = WorkoutActivityAttributes.ContentState

// The whole workout on the Lock Screen and in the Dynamic Island, one look
// per moment (LiveLook): the set to log, rest, GO, a record, the last set,
// the next lift, "Still training?", and the finished card. Every look shares
// one header (BRUUT, the workout's tag, its clock, a hairline); the body is
// black when there's something to read and one full-bleed band when
// something happened: steel resting, coral GO, gold record, green done.
// The buttons run in the app, on the same workout as the logger.

/// The rest window, only when it makes a range a timer can count.
private func restRange(_ s: LiveState) -> ClosedRange<Date>? {
    guard let start = s.restStarts, let end = s.restEnds, start < end else { return nil }
    return start...end
}

/// "SET 2 OF 4"
private func setOf(_ s: LiveState) -> String { "Set \(s.set) of \(s.of)" }

/// The lift's sets ticked: the state's count, or what "set n" implies.
private func liftDone(_ s: LiveState) -> Int { s.liftDone ?? max(0, s.set - 1) }

/// The workout clock, counting up from the start.
private struct Elapsed: View {
    let start: Date
    var body: some View {
        Text(start, style: .timer)
            .font(.system(size: 13, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(WS.muted)
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .frame(width: 56, alignment: .trailing)
    }
}

/// A rest countdown in display type.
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
            .frame(width: width, alignment: alignment)
    }
}

/// The white line along a band's bottom that drains as rest runs out.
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
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

/// A rest ring that empties as rest runs out.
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
            .contentMargins(.leading, 12, for: .expanded)
            .contentMargins(.trailing, 12, for: .expanded)
            .contentMargins(.bottom, 12, for: .expanded)
            .keylineTint(keyline(look))
        }
    }

    private func keyline(_ look: LiveLook) -> Color {
        switch look {
        case .go, .setReady, .lastSet, .allIn: WS.coral
        case .record: WS.gold
        case .complete: WS.green
        case .resting, .nextLift, .stillTraining: WS.muted
        }
    }
}

// MARK: - Lock Screen banner, 160 pt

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
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: WS.liveHeight)
        .background { CardBackground() }
    }

    /// BRUUT, the tag and the clock. A band starts right under it, so
    /// those looks have no hairline.
    private func header(_ look: LiveLook) -> some View {
        let banded = ([.resting, .nextLift, .go, .record, .complete] as [LiveLook]).contains(look)
        let tag = look == .lastSet ? "Last set" : WidgetText.tag(context.attributes.workoutName)
        return CardHeader(size: .live, line: !banded) {
            HStack(spacing: 10) {
                TagText(text: tag, size: 15)
                if look != .complete {
                    Elapsed(start: context.attributes.workoutStart)
                }
            }
        }
    }
}

/// 1 · SET READY and 5 · LAST SET: the lift, the set, LOG SET, and the
/// whole workout as dots.
private struct SetBody: View {
    let state: LiveState
    let last: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 10) {
                        LiftTile(symbol: LiftGlyph.symbol(for: state.lift), size: 30)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(state.lift)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if last {
                                LiftDots(done: liftDone(state), of: state.of, size: 9)
                            } else {
                                LabelText(setOf(state))
                            }
                        }
                    }
                    DisplayText(state.load, size: 44)
                }
                Spacer(minLength: 8)
                LogButton(width: 92, height: 66)
            }
            .padding(.horizontal, WS.gutter)
            .frame(maxHeight: .infinity)
            HStack(spacing: 8) {
                SetDots(done: state.done, total: state.total, width: 220)
                Spacer(minLength: 4)
                LabelText("\(state.done) / \(state.total) sets", size: 9.5)
            }
            .padding(.horizontal, WS.gutter)
            .padding(.bottom, 13)
        }
        .accessibilityElement(children: .contain)
    }
}

/// 2 · RESTING: the steel band, the countdown, what's next, −15 +15 Skip.
private struct RestBody: View {
    let state: LiveState

    var body: some View {
        ZStack(alignment: .bottom) {
            BandFill(color: WS.steel)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    LabelText("Rest", color: .white.opacity(0.7))
                    if let range = restRange(state) {
                        Countdown(range: range, size: 58, width: 150)
                    }
                    Text("Next · \(setOf(state)) · \(state.load)")
                        .font(WS.sub(12.5))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                RestButtons()
            }
            .padding(.horizontal, WS.gutter)
            .frame(maxHeight: .infinity)
            if let range = restRange(state) { Drain(range: range) }
        }
    }
}

/// 6 · NEXT LIFT UP: rest between lifts, and the next lift's first set.
private struct NextLiftBody: View {
    let state: LiveState

    var body: some View {
        ZStack(alignment: .bottom) {
            BandFill(color: WS.steel)
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    LabelText("Rest", color: .white.opacity(0.7))
                    if let range = restRange(state) {
                        Countdown(range: range, size: 54, width: 118)
                    }
                }
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 0.5).padding(.vertical, 22)
                VStack(alignment: .leading, spacing: 6) {
                    LabelText("Up next", color: .white.opacity(0.7))
                    HStack(spacing: 9) {
                        LiftTile(symbol: LiftGlyph.symbol(for: state.lift), size: 34, fill: .white.opacity(0.12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(state.lift)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            DisplayText(state.load, size: 24, weight: .heavy)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, WS.gutter)
            .frame(maxHeight: .infinity)
            if let range = restRange(state) { Drain(range: range) }
        }
    }
}

/// 3 · REST OVER: the whole coral band is LOG SET.
private struct GoBody: View {
    let state: LiveState

    var body: some View {
        Button(intent: LogSetIntent()) {
            ZStack {
                BandFill(color: WS.coral)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        DisplayText("Go", size: 72, color: WS.coralInk)
                        Text("\(setOf(state)) · \(state.lift) \(state.load)")
                            .font(WS.sub(13, .semibold))
                            .foregroundStyle(WS.coralInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 8)
                    VStack(spacing: 4) {
                        CheckGlyph(size: 40, color: WS.coralInk)
                        DisplayText("Log set", size: 18, color: WS.coralInk)
                    }
                    .fixedSize()
                }
                .padding(.horizontal, 18)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Rest over. Log \(state.lift), \(state.load)")
    }
}

/// 4 · NEW RECORD: the gold band for the moment, the next set and LOG SET
/// one tap away under it.
private struct RecordBody: View {
    let state: LiveState

    private var recordLine: String {
        [state.recordLift, state.record].compactMap { $0 }.joined(separator: " · ")
    }

    private var nextLabel: String {
        let other = state.recordLift.map { $0 != state.lift } ?? false
        return other ? "Next · \(state.lift)" : "Next · \(setOf(state))"
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                BandFill(color: WS.gold)
                    .overlay(alignment: .trailing) {
                        PlateRings(diameter: 170, color: Color(red: 0.24, green: 0.16, blue: 0).opacity(0.13))
                            .offset(x: 30, y: 5)
                    }
                    .clipped()
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        DisplayText("New record", size: 36, color: WS.goldInk)
                        Text(recordLine)
                            .font(WS.sub(13, .semibold))
                            .foregroundStyle(WS.goldInk)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    PlateGlyph(size: 38, color: WS.goldInk)
                }
                .padding(.horizontal, WS.gutter)
            }
            .frame(height: 76)
            .clipped()
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        LabelText(nextLabel)
                        if let range = restRange(state) {
                            LabelText("· Rest")
                            Countdown(range: range, size: 13, width: 40)
                        }
                    }
                    DisplayText(state.load, size: 24, weight: .heavy)
                }
                Spacer(minLength: 8)
                LogButton(width: 72, height: 40, small: true)
            }
            .padding(.leading, WS.gutter)
            .padding(.trailing, 12)
            .frame(maxHeight: .infinity)
        }
    }
}

/// Every set ticked: FINISH is the one thing left.
private struct AllInBody: View {
    let state: LiveState

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                DisplayText("All sets in", size: 40)
                Text(allInLine)
                    .font(WS.sub())
                    .foregroundStyle(WS.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            FinishButton(width: 92, height: 66)
        }
        .padding(.horizontal, WS.gutter)
        .frame(maxHeight: .infinity)
    }

    private var allInLine: String {
        var parts = ["\(state.done) of \(state.total) sets"]
        if let v = state.volume, v > 0 { parts.append("\(WidgetText.number(v)) lb") }
        return parts.joined(separator: " · ")
    }
}

/// 7 · STILL TRAINING?: nothing has happened, so no band.
private struct StillBody: View {
    let state: LiveState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    DisplayText("Still training?", size: 40, color: .white.opacity(0.92))
                    QuietLine(state: state)
                }
                Spacer(minLength: 8)
                SymbolGlyph(name: "questionmark", size: 34, color: WS.muted)
            }
            StillButtons(state: state, size: 16, height: 34)
        }
        .padding(.horizontal, WS.gutter)
        .frame(maxHeight: .infinity)
    }
}

/// "Last set 9:12 PM · Bench next".
private struct QuietLine: View {
    let state: LiveState
    var size: CGFloat = 13

    var body: some View {
        let next = state.phase == .allIn ? "All sets in" : "\(state.lift.split(separator: " ").first.map { String($0) } ?? state.lift) next"
        Group {
            if let at = state.lastLogged {
                Text("Last set \(Text(at, style: .time)) · \(next)")
            } else {
                Text("No change for a while · \(next)")
            }
        }
        .font(WS.sub(size))
        .foregroundStyle(WS.muted)
        .lineLimit(1)
    }
}

/// Keep going and Finish. Finish finishes here only with every set
/// ticked; with sets left it opens Bruut, which asks first.
private struct StillButtons: View {
    let state: LiveState
    var size: CGFloat
    var height: CGFloat

    var body: some View {
        HStack(spacing: 8) {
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
        DisplayText(text, size: size, weight: .heavy)
            .padding(.horizontal, 14)
            .frame(height: height)
            .background(WS.ghost, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// 8 · WORKOUT COMPLETE: the green band and the numbers.
private struct DoneBody: View {
    let state: LiveState

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                BandFill(color: WS.green)
                HStack {
                    DisplayText("Workout done", size: 38, color: WS.greenInk)
                    Spacer(minLength: 8)
                    CheckGlyph(size: 34, color: WS.greenInk)
                }
                .padding(.horizontal, WS.gutter)
            }
            .frame(height: 62)
            HStack(alignment: .top, spacing: 8) {
                if let d = state.duration { stat(WidgetText.duration(d), "Time") }
                stat("\(state.done)", state.done == 1 ? "Set" : "Sets")
                if let v = state.volume, v > 0 { stat(WidgetText.number(v), "lb moved") }
                if let r = state.records, r > 0 {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            PlateGlyph(size: 16, color: WS.gold)
                            DisplayText("\(r)", size: 26, color: WS.gold)
                        }
                        LabelText(r == 1 ? "Record" : "Records", size: 9.5)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, WS.gutter)
            .frame(maxHeight: .infinity)
        }
        .accessibilityElement(children: .combine)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            DisplayText(value, size: 26)
            LabelText(label, size: 9.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Dynamic Island, expanded

/// Beside the camera on the left: the lift and one line about it.
private struct IslandLeading: View {
    let context: Context
    let look: LiveLook

    var body: some View {
        let s = context.state
        Group {
            switch look {
            case .stillTraining:
                MarkView(height: 11, color: .white.opacity(0.6))
            case .complete:
                HStack(spacing: 9) {
                    MarkView(height: 11)
                    TagText(text: WidgetText.tag(context.attributes.workoutName), size: 15)
                }
            default:
                VStack(alignment: .leading, spacing: 3) {
                    Text(look == .record ? (s.recordLift ?? s.lift) : s.lift)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    LabelText(sub(s), size: 9.5)
                }
            }
        }
        .frame(maxWidth: 120, alignment: .leading)
        .padding(.leading, 12)
        .padding(.top, 6)
    }

    private func sub(_ s: LiveState) -> String {
        switch look {
        case .lastSet: "Last set"
        case .resting: "Next · set \(s.set)/\(s.of)"
        case .nextLift: "Up next"
        case .allIn: "All sets in"
        default: setOf(s)
        }
    }
}

/// Beside the camera on the right: the clock, the countdown, or the
/// lift's dots.
private struct IslandTrailing: View {
    let context: Context
    let look: LiveLook

    var body: some View {
        let s = context.state
        Group {
            switch look {
            case .resting, .nextLift:
                if let range = restRange(s) {
                    Countdown(range: range, size: 30, width: 86, alignment: .trailing)
                }
            case .lastSet:
                LiftDots(done: liftDone(s), of: s.of, size: 8)
            case .complete:
                Text("Saved").font(.system(size: 13, weight: .semibold)).foregroundStyle(WS.muted)
            default:
                Elapsed(start: context.attributes.workoutStart)
            }
        }
        .frame(maxWidth: 120, alignment: .trailing)
        .padding(.trailing, 14)
        .padding(.top, 6)
    }
}

/// Under the camera: the set and LOG SET, or the moment's band.
private struct IslandBottom: View {
    let context: Context
    let look: LiveLook

    var body: some View {
        let s = context.state
        switch look {
        case .setReady, .lastSet:
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    DisplayText(s.load, size: 46)
                    Spacer(minLength: 8)
                    LogButton(width: 104, height: 52)
                }
                SetDots(done: s.done, total: s.total, size: 5, gap: 3, width: 200)
            }
            .padding(.horizontal, 12)
        case .resting:
            islandBand(WS.steel) {
                VStack(alignment: .leading, spacing: 4) {
                    LabelText("Rest", color: .white.opacity(0.7))
                    Text("\(s.load) up next")
                        .font(WS.sub())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                RestButtons()
            } drain: { restRange(s) }
        case .nextLift:
            islandBand(WS.steel) {
                VStack(alignment: .leading, spacing: 3) {
                    LabelText("First set", color: .white.opacity(0.7))
                    DisplayText(s.load, size: 30, weight: .heavy)
                }
                Spacer(minLength: 6)
                RestButtons()
            } drain: { restRange(s) }
        case .go:
            Button(intent: LogSetIntent()) {
                islandBand(WS.coral) {
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        DisplayText("Go", size: 54, color: WS.coralInk)
                        DisplayText(s.load, size: 26, weight: .heavy, color: WS.coralInk)
                    }
                    Spacer(minLength: 6)
                    CheckGlyph(size: 34, color: WS.coralInk)
                } drain: { nil }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rest over. Log \(s.lift), \(s.load)")
        case .record:
            islandBand(WS.gold) {
                VStack(alignment: .leading, spacing: 4) {
                    DisplayText("New record", size: 34, color: WS.goldInk)
                    DisplayText(s.record ?? "", size: 24, weight: .heavy, color: WS.goldInk)
                }
                Spacer(minLength: 6)
                PlateGlyph(size: 40, color: WS.goldInk)
            } drain: { nil }
        case .allIn:
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    DisplayText("All in", size: 40)
                    Text("\(s.done) of \(s.total) sets").font(WS.sub(12.5)).foregroundStyle(WS.muted)
                }
                Spacer(minLength: 8)
                FinishButton(width: 104, height: 52)
            }
            .padding(.horizontal, 12)
        case .stillTraining:
            VStack(alignment: .leading, spacing: 10) {
                DisplayText("Still training?", size: 34, color: .white.opacity(0.92))
                HStack(spacing: 6) {
                    QuietLine(state: s, size: 12.5)
                    Spacer(minLength: 4)
                    StillButtons(state: s, size: 15, height: 32)
                }
            }
            .padding(.horizontal, 12)
        case .complete:
            islandBand(WS.green) {
                VStack(alignment: .leading, spacing: 4) {
                    DisplayText("Done", size: 34, color: WS.greenInk)
                    Text(doneLine(s))
                        .font(WS.sub(13, .semibold))
                        .foregroundStyle(WS.greenInk)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                CheckGlyph(size: 36, color: WS.greenInk)
            } drain: { nil }
        }
    }

    /// A band under the camera: 88 tall, round ends, an optional drain line.
    private func islandBand<Content: View>(_ color: Color, @ViewBuilder content: () -> Content,
                                           drain: () -> ClosedRange<Date>?) -> some View {
        let range = drain()
        return ZStack(alignment: .bottom) {
            color
            HStack(spacing: 8) { content() }
                .padding(.leading, 22)
                .padding(.trailing, 16)
                .frame(maxHeight: .infinity)
            if let range { Drain(range: range) }
        }
        .frame(height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    private func doneLine(_ s: LiveState) -> String {
        var parts: [String] = []
        if let d = s.duration { parts.append(WidgetText.duration(d)) }
        parts.append("\(s.done) \(s.done == 1 ? "set" : "sets")")
        if let v = s.volume, v > 0 { parts.append("\(WidgetText.number(v)) lb") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Dynamic Island, compact and minimal

private struct CompactLeading: View {
    let state: LiveState
    let look: LiveLook

    var body: some View {
        switch look {
        case .resting:
            if let range = restRange(state) { RestRing(range: range, size: 20) }
        case .nextLift:
            SymbolGlyph(name: LiftGlyph.symbol(for: state.lift), size: 22, color: WS.muted)
        case .go:
            DisplayText("Go", size: 20, color: WS.coral)
        case .record:
            PlateGlyph(size: 20, color: WS.gold)
        case .stillTraining:
            SymbolGlyph(name: "questionmark", size: 18, color: WS.muted)
        case .complete, .allIn:
            CheckGlyph(size: 18, color: WS.green)
        case .setReady, .lastSet:
            SymbolGlyph(name: LiftGlyph.symbol(for: state.lift), size: 22, color: .white)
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
                if let range = restRange(s) {
                    Countdown(range: range, size: 19, width: 46, alignment: .trailing)
                }
            case .record:
                DisplayText((s.record ?? "").replacingOccurrences(of: " ", with: ""), size: 18, color: WS.gold)
            case .lastSet:
                DisplayText("Last", size: 19)
            case .stillTraining:
                if let at = s.lastLogged {
                    Text(at, style: .timer)
                        .font(WS.display(16))
                        .monospacedDigit()
                        .foregroundStyle(WS.muted)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(1)
                } else {
                    DisplayText("\(s.done)/\(s.total)", size: 18, color: WS.muted)
                }
            case .complete:
                if let d = s.duration {
                    DisplayText(WidgetText.duration(d), size: 18, color: WS.green)
                } else {
                    DisplayText("Saved", size: 18, color: WS.green)
                }
            case .allIn:
                DisplayText("\(s.done)/\(s.total)", size: 19)
            case .setReady, .go:
                DisplayText("\(s.set)/\(s.of)", size: 19)
            }
        }
        .frame(maxWidth: 64, alignment: .trailing)
    }
}

private struct Minimal: View {
    let state: LiveState
    let look: LiveLook

    var body: some View {
        switch look {
        case .resting, .nextLift:
            if let range = restRange(state) { RestRing(range: range, size: 22) }
        case .go:
            DisplayText("Go", size: 12, color: WS.coralInk)
                .frame(width: 24, height: 24)
                .background(WS.coral, in: Circle())
        case .record:
            PlateGlyph(size: 20, color: WS.gold)
        case .stillTraining:
            SymbolGlyph(name: "questionmark", size: 16, color: WS.muted)
        case .complete, .allIn:
            CheckGlyph(size: 16, color: WS.green)
        case .setReady, .lastSet:
            SymbolGlyph(name: LiftGlyph.symbol(for: state.lift), size: 20, color: .white)
        }
    }
}

// MARK: - Buttons

/// LOG SET: the coral button, big enough to hit without looking. It logs
/// the set shown, in the app, with the logger's own double-tap lockout.
private struct LogButton: View {
    var width: CGFloat
    var height: CGFloat
    var small = false

    var body: some View {
        Button(intent: LogSetIntent()) {
            VStack(spacing: small ? 0 : 2) {
                CheckGlyph(size: small ? 14 : (height > 50 ? 24 : 18), color: WS.coralInk)
                DisplayText("Log set", size: small ? 14 : (height > 50 ? 19 : 15), color: WS.coralInk)
            }
            .frame(width: width, height: height)
            .background(WS.coral, in: RoundedRectangle(cornerRadius: small ? 12 : 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log set")
    }
}

/// FINISH: every set is ticked, so it saves without asking.
private struct FinishButton: View {
    var width: CGFloat
    var height: CGFloat

    var body: some View {
        Button(intent: FinishWorkoutIntent()) {
            VStack(spacing: 2) {
                SymbolGlyph(name: "flag.checkered", size: height > 50 ? 24 : 18, color: WS.coralInk)
                DisplayText("Finish", size: height > 50 ? 19 : 15, color: WS.coralInk)
            }
            .frame(width: width, height: height)
            .background(WS.coral, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
            .font(.system(size: 14, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .frame(minWidth: 44, minHeight: 36)
            .background(WS.ghost, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}
