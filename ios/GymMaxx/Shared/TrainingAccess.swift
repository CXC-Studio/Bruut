import Foundation

/// A routing preference on a single-user device, not a verified age or a purchase.
/// No birth date, birth year or reason for choosing a manual log is stored.
enum TrainingMode: String {
    case choose, manual, coached

    nonisolated static var key: String { "trainingModeV1" }
    nonisolated(unsafe) static let store = UserDefaults(suiteName: WidgetSnapshot.group)
    /// Set by the containing app after the Health request. Never an OS grant.
    nonisolated static var stepsRequestKey: String { "stepsRequestedV1" }
    nonisolated static var stepsRequested: Bool {
        adultConfirmed && store?.bool(forKey: stepsRequestKey) == true
    }
    // Set BRUUT_LOG_ONLY on both app and extension to exercise a log-only build.
    nonisolated static var plansAvailable: Bool {
        #if BRUUT_LOG_ONLY
        return false
        #else
        return true
        #endif
    }

    nonisolated static var adultConfirmed: Bool {
        guard plansAvailable else { return false }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTesting"),
           !ProcessInfo.processInfo.arguments.contains("-testAccess") { return true }
        #endif
        return store?.string(forKey: key) == "coached"
    }
}
