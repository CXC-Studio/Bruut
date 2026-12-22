import SwiftUI

/// Keeps the screen on while a workout is open in the logger, so the phone
/// on the bench isn't locked at the end of every rest. On by default; one
/// switch in Settings › Workout turns it off.
enum ScreenAwake {
    static let key = "keepScreenOn"

    /// Whether the screen should stay on: the switch is on, the logger is on
    /// screen in front, and there is a workout under way in it.
    nonisolated static func holds(setting: Bool, live: Bool, shown: Bool, background: Bool) -> Bool {
        setting && live && shown && !background
    }
}

/// On the logger. The phone's own auto-lock comes back when the logger goes,
/// the workout ends or the app leaves the front.
struct KeepsScreenAwake: ViewModifier {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(ScreenAwake.key) private var setting = true
    @State private var shown = false

    /// Stopped for safety there is nothing left to log, so it may lock.
    private var live: Bool { session.isActive && session.finishedAt == nil && !session.stoppedHere }

    func body(content: Content) -> some View {
        content
            .onAppear { shown = true }
            .onDisappear {
                shown = false
                // Said here too: a view that has gone may not see the change.
                UIApplication.shared.isIdleTimerDisabled = false
            }
            .onChange(of: ScreenAwake.holds(setting: setting, live: live, shown: shown,
                                            background: scenePhase == .background)) { _, on in
                UIApplication.shared.isIdleTimerDisabled = on
            }
    }
}
