import AppIntents
import Foundation

/// The +30s and Skip buttons on the Lock Screen and in the Dynamic Island.
/// Live Activity intents run in the app's process, so the app sets the
/// handler at launch and the buttons drive the same rest timer as the logger.
@MainActor
enum RestControl {
    enum Action: Sendable { case add30, skip }
    static var handler: ((Action) -> Void)?
    static func run(_ action: Action) { handler?(action) }
}

nonisolated struct AddRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Add 30 seconds of rest" }
    static var isDiscoverable: Bool { false }
    init() {}
    func perform() async throws -> some IntentResult {
        await RestControl.run(.add30)
        return .result()
    }
}

nonisolated struct SkipRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Skip rest" }
    static var isDiscoverable: Bool { false }
    init() {}
    func perform() async throws -> some IntentResult {
        await RestControl.run(.skip)
        return .result()
    }
}
