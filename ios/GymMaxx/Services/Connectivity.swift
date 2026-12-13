import Foundation
import Network
import Observation

/// Network path status. Local workout logging does not depend on it.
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
