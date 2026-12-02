import AppIntents
import ActivityKit
import SwiftUI
import WidgetKit

@main
struct GymMaxxWidgets: WidgetBundle {
    var body: some Widget {
        RestLiveActivity()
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
private let muted = Color(white: 0.6)

private func display(_ size: CGFloat) -> Font {
    .system(size: size, weight: .heavy).width(.condensed).italic()
}

/// The workout on the lock screen and in the Dynamic Island. During rest it
/// counts down to the next set; between sets it shows workout time.
struct RestLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.resting ? "REST" : "WORKOUT").font(.caption2.weight(.bold)).foregroundStyle(muted)
                        Text(context.state.lift).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Clock(context: context)
                        .font(display(32))
                        .foregroundStyle(context.state.resting ? coral : .white)
                        .frame(maxWidth: 96, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.state.resting {
                        VStack(alignment: .leading, spacing: 6) {
                            ProgressView(timerInterval: context.state.restStarts...context.state.restEnds, countsDown: true) {
                                EmptyView()
                            } currentValueLabel: { EmptyView() }
                                .tint(coral)
                            HStack {
                                Text("Next: \(context.state.next)").font(.caption.weight(.semibold)).foregroundStyle(muted).lineLimit(1)
                                Spacer(minLength: 4)
                                RestButtons(compact: true)
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.resting ? "timer" : "dumbbell.fill")
                    .foregroundStyle(coral)
            } compactTrailing: {
                Clock(context: context)
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(context.state.resting ? coral : .white)
                    .frame(width: 44, alignment: .trailing)
            } minimal: {
                if context.state.resting, context.state.restEnds > context.state.restStarts {
                    // A coral ring that empties as rest runs out.
                    ProgressView(timerInterval: context.state.restStarts...context.state.restEnds, countsDown: true) {
                        EmptyView()
                    } currentValueLabel: { EmptyView() }
                        .progressViewStyle(.circular)
                        .tint(coral)
                } else {
                    Image(systemName: "dumbbell.fill").foregroundStyle(coral)
                }
            }
            .keylineTint(coral)
        }
    }
}

/// Rest countdown, or workout time between sets.
private struct Clock: View {
    let context: ActivityViewContext<RestActivityAttributes>
    var body: some View {
        if context.state.resting, context.state.restEnds > context.state.restStarts {
            Text(timerInterval: context.state.restStarts...context.state.restEnds, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        } else {
            Text(context.attributes.workoutStart, style: .timer)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<RestActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.resting ? "REST" : context.attributes.workoutName.uppercased())
                        .font(.caption.weight(.bold))
                        .foregroundStyle(context.state.resting ? coral : muted)
                    Text(context.state.lift).font(.headline).lineLimit(1)
                    if context.state.resting {
                        Text("Next: \(context.state.next)").font(.subheadline).foregroundStyle(muted).lineLimit(1)
                    }
                }
                Spacer()
                Clock(context: context)
                    .font(display(44))
                    .foregroundStyle(context.state.resting ? coral : .white)
                    .frame(maxWidth: 140, alignment: .trailing)
            }
            if context.state.resting, context.state.restEnds > context.state.restStarts {
                ProgressView(timerInterval: context.state.restStarts...context.state.restEnds, countsDown: true) {
                    EmptyView()
                } currentValueLabel: { EmptyView() }
                    .tint(coral)
                RestButtons(compact: false)
            }
        }
        .padding(16)
    }
}

/// +30s and Skip rest. They run in the app, on the same timer as the logger.
private struct RestButtons: View {
    var compact: Bool
    var body: some View {
        HStack(spacing: 8) {
            Button(intent: AddRestIntent()) {
                Text("+30s")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 30 : 40)
                    .padding(.horizontal, compact ? 10 : 0)
            }
            .tint(Color.white.opacity(0.18))
            Button(intent: SkipRestIntent()) {
                Label("Skip rest", systemImage: "forward.end.fill")
                    .font(.subheadline.weight(.semibold))
                    .labelStyle(.titleAndIcon)
                    .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 30 : 40)
                    .padding(.horizontal, compact ? 10 : 0)
            }
            .tint(coral)
            .foregroundStyle(.black)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 12))
    }
}
