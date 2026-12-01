import Foundation
import Network
import Observation

/// Whether the phone can reach the internet. Logging never needs it; food
/// lookups and photo estimates do, so the app says so instead of failing quietly.
@Observable
final class Connectivity {
    static let shared = Connectivity()

    private(set) var online = true
    private let monitor = NWPathMonitor()

    init() {
        if Motion.uiTesting {
            online = !ProcessInfo.processInfo.arguments.contains("-forceOffline")
            return
        }
        monitor.pathUpdateHandler = { @Sendable [weak self] path in
            let up = path.status == .satisfied
            Task { @MainActor in self?.online = up }
        }
        monitor.start(queue: DispatchQueue(label: "bruut.connectivity"))
    }
}
