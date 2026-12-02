import AppIntents
import ActivityKit
import SwiftUI
import WidgetKit

@main
struct GymMaxxWidgets: WidgetBundle {
    var body: some Widget {
        WorkoutActivityWidget()
        ReadinessWidget()
        StreakWidget()
        TodayWidget()
        StepsWidget()
        HeatmapWidget()
        WaterWidget()
        StartWorkoutControl()
        LogWaterControl()
    }
}

private let coral = Color(red: 1.0, green: 0.42, blue: 0.29)
private let coralInk = Color(red: 0.12, green: 0.027, blue: 0.0)
private let gold = Color(red: 1.0, green: 0.79, blue: 0.30)
private let muted = Color(white: 0.6)

private func display(_ size: CGFloat) -> Font {
    .system(size: size, weight: .heavy).width(.condensed).italic()
}

private typealias Context = ActivityViewContext<WorkoutActivityAttributes>

/// Rest is running: the phase says so and its end hasn't passed. The
/// activity goes stale at the end of rest, so a stale rest reads as the
/// set being ready, with no app update needed.
private func resting(_ context: Context) -> Bool {
    guard context.state.phase == .resting, !context.isStale,
          let start = context.state.restStarts, let end = context.state.restEnds else { return false }
    return end > start
}

/// The whole workout on the Lock Screen and in the Dynamic Island: the lift
/// you're on, the set about to be logged and LOG SET; during rest the
/// countdown with −15, +15 and Skip; the workout's time; a gold Record
/// after a record set; and "Saved" when it's finished. The buttons run in
/// the app, on the same workout as the logger.
struct WorkoutActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let rest = resting(context)
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.lift).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if state.record != nil {
                            Text("RECORD").font(.caption2.weight(.heavy)).foregroundStyle(gold)
                        } else {
                            Text(setLine(state)).font(.caption2.weight(.semibold)).foregroundStyle(muted).lineLimit(1)
                        }
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Group {
                        if rest, let start = state.restStarts, let end = state.restEnds {
                            Text(timerInterval: start...end, countsDown: true)
                                .foregroundStyle(coral)
                        } else if state.phase == .finished {
                            Text("Saved")
                        } else {
                            Text(state.load)
                        }
                    }
                    .font(display(26))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120, alignment: .trailing)
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if state.phase == .ready || state.phase == .resting {
                        HStack(spacing: 8) {
                            if rest {
                                RestButtons(compact: true)
                            } else {
                                Text("Next: \(state.load)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(muted)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            LogButton(compact: true)
                        }
                        .padding(.horizontal, 4)
                    }
                }
            } compactLeading: {
                Image(systemName: state.record != nil ? "medal.fill" : rest ? "timer" : "dumbbell.fill")
                    .foregroundStyle(state.record != nil ? gold : coral)
            } compactTrailing: {
                Group {
                    if rest, let start = state.restStarts, let end = state.restEnds {
                        Text(timerInterval: start...end, countsDown: true)
                            .foregroundStyle(coral)
                    } else if state.phase == .finished || state.phase == .allIn {
                        Image(systemName: "checkmark")
                    } else {
                        Text("\(state.set)/\(state.of)")
                    }
                }
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
            } minimal: {
                if rest, let start = state.restStarts, let end = state.restEnds {
                    // A coral ring that empties as rest runs out.
                    ProgressView(timerInterval: start...end, countsDown: true) {
                        EmptyView()
                    } currentValueLabel: { EmptyView() }
                        .progressViewStyle(.circular)
                        .tint(coral)
                } else {
                    Image(systemName: state.record != nil ? "medal.fill" : "dumbbell.fill")
                        .foregroundStyle(state.record != nil ? gold : coral)
                }
            }
            .keylineTint(coral)
        }
    }
}

/// "Set 2 of 4", or what's left to do once every set is in.
private func setLine(_ state: WorkoutActivityAttributes.ContentState) -> String {
    switch state.phase {
    case .allIn: return "All \(state.total) sets in"
    case .finished: return "\(state.done) sets saved"
    case .ready, .resting: return "Set \(state.set) of \(state.of)"
    }
}

private struct LockScreenView: View {
    let context: Context

    var body: some View {
        let state = context.state
        let rest = resting(context)
        VStack(alignment: .leading, spacing: 10) {
            header(state)
            if state.phase == .finished {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Workout saved").font(display(30))
                    Text("\(state.done) sets · open Bruut for the summary")
                        .font(.subheadline).foregroundStyle(muted).lineLimit(1)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.lift).font(.headline).lineLimit(1)
                        Text(state.phase == .allIn ? "All sets in · finish in Bruut" : setLine(state))
                            .font(.subheadline).foregroundStyle(muted).lineLimit(1)
                        if !state.load.isEmpty {
                            Text(state.load)
                                .font(display(32))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                    }
                    Spacer(minLength: 0)
                    if state.phase != .allIn {
                        LogButton(compact: false)
                    }
                }
                if rest, let start = state.restStarts, let end = state.restEnds {
                    HStack(spacing: 10) {
                        Text("REST").font(.caption.weight(.bold)).foregroundStyle(muted)
                        Text(timerInterval: start...end, countsDown: true)
                            .font(display(26))
                            .monospacedDigit()
                            .foregroundStyle(coral)
                            .frame(maxWidth: 76, alignment: .leading)
                        Spacer(minLength: 0)
                        RestButtons(compact: false)
                    }
                }
            }
        }
        .padding(16)
    }

    /// The workout's name and time, or a gold Record after a record set.
    /// A workout left alone for hours asks whether it's still going.
    private func header(_ state: WorkoutActivityAttributes.ContentState) -> some View {
        HStack(spacing: 6) {
            if let record = state.record, state.phase != .finished {
                Image(systemName: "medal.fill").foregroundStyle(gold)
                Text("RECORD · \(record)")
                    .foregroundStyle(gold)
                    .lineLimit(1)
            } else if context.isStale, state.phase != .resting, state.phase != .finished {
                Text("STILL TRAINING?").foregroundStyle(muted)
            } else {
                Text(context.attributes.workoutName.uppercased())
                    .foregroundStyle(muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if state.phase != .finished {
                Text(context.attributes.workoutStart, style: .timer)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(muted)
                    .frame(maxWidth: 70, alignment: .trailing)
            }
        }
        .font(.caption.weight(.bold))
    }
}

/// LOG SET: the coral button, big enough to hit without looking. It logs
/// the set shown, in the app, with the logger's own double-tap lockout.
private struct LogButton: View {
    var compact: Bool

    var body: some View {
        Button(intent: LogSetIntent()) {
            Label("Log", systemImage: "checkmark")
                .font(compact ? .subheadline.weight(.heavy) : .headline.weight(.heavy))
                .labelStyle(.titleAndIcon)
                .textCase(.uppercase)
                .frame(minWidth: compact ? 64 : 88, minHeight: compact ? 36 : 52)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: compact ? 12 : 14))
        .tint(coral)
        .foregroundStyle(coralInk)
        .accessibilityLabel("Log set")
    }
}

/// −15, +15 and Skip, on the same rest timer as the logger.
private struct RestButtons: View {
    var compact: Bool

    var body: some View {
        HStack(spacing: 6) {
            Button(intent: LessRestIntent()) {
                Text("−15").frame(minWidth: compact ? 34 : 40, minHeight: compact ? 32 : 36)
            }
            .accessibilityLabel("15 seconds less rest")
            Button(intent: MoreRestIntent()) {
                Text("+15").frame(minWidth: compact ? 34 : 40, minHeight: compact ? 32 : 36)
            }
            .accessibilityLabel("15 seconds more rest")
            Button(intent: SkipWorkoutRestIntent()) {
                Text("Skip").frame(minWidth: compact ? 34 : 40, minHeight: compact ? 32 : 36)
            }
            .accessibilityLabel("Skip rest")
        }
        .font(.subheadline.weight(.semibold))
        .monospacedDigit()
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 10))
        .tint(.white)
    }
}
