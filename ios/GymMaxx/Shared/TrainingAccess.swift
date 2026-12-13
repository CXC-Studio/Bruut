import Foundation

/// V1 "manual" is a legacy journal preference. "local" grants no permission
/// to contact Health, expose widgets, buy products or infer adult eligibility.
enum TrainingMode: String {
    case choose, manual, coached, local

    nonisolated static var key: String { "trainingModeV1" }
    nonisolated(unsafe) static let store = UserDefaults(suiteName: WidgetSnapshot.group)
    nonisolated static var stepsRequestKey: String { "stepsRequestedV1" }
    nonisolated static var stepsRequested: Bool {
        adultConfirmed && store?.bool(forKey: stepsRequestKey) == true
    }
    nonisolated static var plansAvailable: Bool {
        #if BRUUT_LOG_ONLY
        return false
        #else
        return true
        #endif
    }

    enum Route: Equatable { case wait, journal, reviewExisting, initializeLocal, training }

    /// Pure, idempotent migration decision. Never rewrite a journal, plan or receipt.
    nonisolated static func launch(saved: String?, protectedData: Bool, plans: Bool,
                                   existing: Bool) -> Route {
        guard protectedData else { return .wait }
        guard plans else { return .journal }
        switch saved {
        case "coached", "local": return .training
        case nil, "manual", "choose": return existing ? .reviewExisting : .initializeLocal
        default: return .wait // An unknown future preference must not be overwritten.
        }
    }

    nonisolated static func permissions(saved: String?, plans: Bool) -> (train: Bool, adult: Bool) {
        (plans && (saved == "local" || saved == "coached"), plans && saved == "coached")
    }

    nonisolated private static var current: (train: Bool, adult: Bool) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTesting"),
           !ProcessInfo.processInfo.arguments.contains("-testAccess") {
            return permissions(saved: "coached", plans: plansAvailable)
        }
        #endif
        return permissions(saved: store?.string(forKey: key), plans: plansAvailable)
    }

    nonisolated static var canTrain: Bool { current.train }
    nonisolated static var adultConfirmed: Bool { current.adult }
}
