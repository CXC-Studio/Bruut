import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// A widget bundle's builder takes ten at a time, so the set is grouped.
// The order is the gallery's: the best first, the Lock Screen-only kinds
// last. Round 3 retired Week rings (Week carries its ring) and the small
// Steps shortcut and Streak (State shows them); their Lock Screen kinds stay.
// Steps and Water are two widgets each: the small one with its Style in
// Edit Widget, and the medium, large and Lock Screen sizes, which have no
// style to pick.
@main
struct GymMaxxWidgets: WidgetBundle {
    var body: some Widget {
        #if BRUUT_LOG_ONLY
        ManualLogWidget()
        #else
        WorkoutActivityWidget()
        FirstWidgets().body
        MoreWidgets().body
        BruutControls().body
        #endif
    }
}

#if BRUUT_LOG_ONLY
/// No plan, reading or suggested weight, even in the widget gallery.
private struct ManualLogWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "bruutManualLog", provider: SnapshotProvider()) { _ in
            Label("Workout log", systemImage: "list.bullet.clipboard")
                .font(.headline)
                .containerBackground(for: .widget) { Color.black }
        }
        .configurationDisplayName("Workout log")
        .description("Open Bruut to record a completed set.")
        .supportedFamilies([.systemSmall])
    }
}
#endif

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
        WaterMoreWidget()
        StepsMoreWidget()
        SessionSmallWidget()
        MonthWidget()
        NextUpWidget()
        WeekLockWidget()
        StepShortcutWidget()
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

// The whole workout on the Lock Screen and in the Dynamic Island, in the
// AHEAD style (DESIGN.md "Live Activity and Dynamic Island"). The faces
// are Shared/LiveFaces.swift, so the app's screenshot gallery draws them
// too; here they are put in the activity's places. Log set never moves.

struct WorkoutActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LiveBannerFace(face: Self.face(context))
                .activityBackgroundTint(LiveInk.banner)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "bruut://resume"))
        } dynamicIsland: { context in
            let face = Self.face(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandLeadingFace(face: face)
                        .padding(.leading, 10)
                        .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandTrailingFace(face: face)
                        .padding(.trailing, 10)
                        .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandBottomFace(face: face)
                        .padding(.top, 8)
                }
            } compactLeading: {
                IslandCompactLeadingFace(face: face)
            } compactTrailing: {
                IslandCompactTrailingFace(face: face)
            } minimal: {
                IslandMinimalFace(face: face)
            }
            .contentMargins(.leading, 12, for: .expanded)
            .contentMargins(.trailing, 12, for: .expanded)
            .contentMargins(.bottom, 0, for: .expanded)
            .keylineTint(IslandBottomFace.keyline(face.look) ?? LiveInk.quiet)
        }
    }

    private static func face(_ context: ActivityViewContext<WorkoutActivityAttributes>) -> LiveFace {
        var state = context.state
        let reopen = state.phase != .finished && state.total > 0 &&
            (state.controlToken == nil || (state.controlExpiry ?? .distantPast) <= .now)
        if reopen { state.controlToken = nil }
        return LiveFace(name: context.attributes.workoutName, start: context.attributes.workoutStart, state: state,
                        look: reopen ? .stillTraining : LiveLook.pick(state, isStale: context.isStale))
    }
}
