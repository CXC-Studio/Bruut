/// Compatibility tokens for older pure function signatures and
/// invariance tests only. There is no score decoder or display.
nonisolated enum ReadinessBand: String, CaseIterable, Sendable {
    case ready, hold, backOff = "back-off"
}
