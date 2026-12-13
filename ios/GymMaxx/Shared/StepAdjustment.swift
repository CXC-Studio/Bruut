import Foundation
import CoreFoundation

/// Same arithmetic in the app and the extension. Round half a unit up
/// with integers to avoid a floating-point tie falling below its boundary.
nonisolated enum StepAdjustment {
    static let key = "stepAdjustAfterLegsV1"

    /// An old goal or a string/number in defaults cannot grant permission.
    static func enabled(in defaults: UserDefaults?) -> Bool {
        guard let choice = defaults?.object(forKey: key) as? NSNumber,
              CFGetTypeID(choice) == CFBooleanGetTypeID() else { return false }
        return choice.boolValue
    }

    /// Preferences may coalesce numeric 1 with true. Discard an invalid
    /// number only when writing a choice, never when reading consent.
    static func setEnabled(_ enabled: Bool, in defaults: UserDefaults?) {
        guard let defaults else { return }
        if let number = defaults.object(forKey: key) as? NSNumber,
           CFGetTypeID(number) != CFBooleanGetTypeID() {
            defaults.removeObject(forKey: key)
        }
        defaults.set(enabled, forKey: key)
    }

    static func floor(_ value: Int) -> Int { (4_000...20_000).contains(value) ? value : 8_000 }
    static func lowered(_ value: Int) -> Int { ((floor(value) * 7 + 2_500) / 5_000) * 500 }
    /// Never let a one-day reduction increase an already lower goal.
    static func personal(_ requested: Int?, base: Int) -> Int? {
        guard let requested, requested >= 4_000, requested < base,
              requested.isMultiple(of: 500) else { return nil }
        return requested
    }

    static let window: TimeInterval = 36 * 3600
    static func active(finish: Date?, at date: Date) -> Bool {
        guard let finish else { return false }
        let elapsed = date.timeIntervalSince(finish)
        return elapsed >= 0 && elapsed < window
    }
}
