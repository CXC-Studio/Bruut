import Foundation

/// V1 "manual" is a legacy journal preference. "local" and "coached" (written by
/// builds up to 17, when an adult declaration split them) both mean training
/// with every feature available. Each Apple Health connection keeps its own request.
enum TrainingMode: String {
    case choose, manual, coached, local

    nonisolated static var key: String { "trainingModeV1" }
    nonisolated(unsafe) static let store = UserDefaults(suiteName: WidgetSnapshot.group)
    nonisolated static var stepsRequestKey: String { "stepsRequestedV1" }
    nonisolated static var stepsRequested: Bool {
        featuresOn && store?.bool(forKey: stepsRequestKey) == true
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

    /// Whether this saved preference trains. Features are available whenever it does.
    nonisolated static func permissions(saved: String?, plans: Bool) -> Bool {
        plans && (saved == "local" || saved == "coached")
    }

    nonisolated private static var current: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTesting"),
           !ProcessInfo.processInfo.arguments.contains("-testAccess") {
            return permissions(saved: "coached", plans: plansAvailable)
        }
        #endif
        return permissions(saved: store?.string(forKey: key), plans: plansAvailable)
    }

    nonisolated static var canTrain: Bool { current }
    /// Coach, Health, widgets and shortcuts. Same as `canTrain` since the adult declaration was removed.
    nonisolated static var featuresOn: Bool { current }
}
