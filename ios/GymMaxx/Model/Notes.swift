import Foundation

/// Notes on a set or a workout: short free text, optional, kept with the
/// set (`SetEntry`, `LoggedSet`) or the workout (`WorkoutLog`). Data saved
/// before notes existed has no note and reads exactly as it did.
nonisolated enum Notes {
    /// Long enough for a sentence or two; a note isn't a diary.
    static let limit = 280

    /// What's kept: trimmed, at most `limit` characters, nil when blank.
    static func clean(_ text: String?) -> String? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return trimmed.count > limit ? String(trimmed.prefix(limit)) : trimmed
    }

    /// A note on one line, for a row: line breaks become spaces.
    static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
