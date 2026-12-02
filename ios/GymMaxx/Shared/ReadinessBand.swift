import Foundation

/// The one readiness vocabulary and the one set of thresholds, shared by the
/// app and the widgets. Home, Train, the program day, the logger, Health,
/// onboarding and the readiness widget all turn a score into a band here.
///
/// - 70 and up: Ready. The plan runs as written.
/// - 50 to 69: Hold. Same weights, less volume, no all-out set.
/// - Under 50: Back off. About 10% lighter, or a rest day.
///
/// Readiness is guidance from sleep, HRV and resting heart rate against
/// your own normal. It is not a diagnosis.
nonisolated enum ReadinessBand: String, CaseIterable, Sendable {
    case ready, hold, backOff = "back-off"

    /// The lowest score that is Ready.
    static let readyFrom = 70
    /// The lowest score that is Hold. Anything under it is Back off.
    static let holdFrom = 50

    init(score: Int) {
        if score >= Self.readyFrom {
            self = .ready
        } else if score >= Self.holdFrom {
            self = .hold
        } else {
            self = .backOff
        }
    }

    var word: String {
        switch self {
        case .ready: "Ready"
        case .hold: "Hold"
        case .backOff: "Back off"
        }
    }

    /// An SF Symbol beside the word, so Back off reads as a caution and
    /// never as a button.
    var symbol: String {
        switch self {
        case .ready: "checkmark.circle.fill"
        case .hold: "minus.circle.fill"
        case .backOff: "exclamationmark.triangle.fill"
        }
    }

    /// What the band does to programmed work, in one line.
    var plan: String {
        switch self {
        case .ready: "Train as planned."
        case .hold: "Keep the weights, trim the volume."
        case .backOff: "Go about 10% lighter, or rest today."
        }
    }
}
