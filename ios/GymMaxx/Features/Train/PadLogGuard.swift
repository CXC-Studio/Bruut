import SwiftUI

/// The row the set pad just logged, and when. The pad's wide key logs the
/// set (build 30); a hand that still goes on to the row's tick out of habit
/// would take the set straight back. For a moment that tap does nothing.
/// Any later tap on the tick undoes the set as always.
nonisolated struct PadLog: Equatable, Sendable {
    /// Long enough for the habit, short of a second thought.
    static let window: TimeInterval = 0.8

    /// The row's place in the logger (`LoggerID`).
    let row: String
    /// Seconds since the phone started, which no change of the clock moves.
    let at: TimeInterval

    init(row: String, at: TimeInterval = PadLog.now) {
        self.row = row
        self.at = at
    }

    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Whether a tap that would untick `row` is only the habit.
    func ignoresUntick(of row: String, now: TimeInterval = PadLog.now) -> Bool {
        row == self.row && now >= at && now - at < Self.window
    }
}

extension EnvironmentValues {
    /// The row the pad logged last, for the rows' ticks.
    @Entry var padLog: PadLog? = nil
}
