import AlarmKit
import SwiftUI

nonisolated struct RestAlarmMetadata: AlarmMetadata {
    var next: String = ""
}

/// The rest-over alarm for when the app is in the background or the phone
/// is locked. AlarmKit alarms sound through the ring switch and Focus,
/// which a notification can't. It's only set while the app is away; when
/// the app is open the beep in RestAlerts does the job.
@MainActor
final class RestAlarm {
    static let shared = RestAlarm()
    private static let idKey = "restAlarmID"

    /// The alarm that's set, kept on disk: if iOS ends the app while rest
    /// runs, the next launch can still cancel it instead of a second one
    /// ringing beside it.
    private var currentID: UUID? {
        get { UserDefaults.standard.string(forKey: Self.idKey).flatMap { UUID(uuidString: $0) } }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue.uuidString, forKey: Self.idKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.idKey)
            }
        }
    }

    var isAuthorized: Bool { AlarmManager.shared.authorizationState == .authorized }

    /// Asks once, at the start of the first workout.
    func prepare() {
        guard AlarmManager.shared.authorizationState == .notDetermined else { return }
        Task { _ = try? await AlarmManager.shared.requestAuthorization() }
    }

    private func alert() -> AlarmPresentation.Alert {
        let title: LocalizedStringResource = "Rest timer ended"
        if #available(iOS 26.1, *) {
            return AlarmPresentation.Alert(title: title)
        } else {
            return AlarmPresentation.Alert(
                title: title,
                stopButton: AlarmButton(text: "Done", textColor: .white, systemImageName: "checkmark"))
        }
    }

    /// Returns false if AlarmKit isn't allowed, so the caller can fall back.
    func schedule(at date: Date, next: String) async -> Bool {
        cancel()
        guard isAuthorized, date > .now else { return false }
        let attributes = AlarmAttributes<RestAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert()),
            metadata: RestAlarmMetadata(),
            tintColor: Sprint.red)
        let configuration = AlarmManager.AlarmConfiguration<RestAlarmMetadata>(
            schedule: .fixed(date),
            attributes: attributes)
        let id = UUID()
        scheduling = id
        // Persist before yielding so a kill during scheduling can still
        // be followed by cancellation on relaunch.
        currentID = id
        do {
            _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration)
            // Cancelled while it was being set (the app came straight back):
            // take it off again, and don't fall back to a notification.
            guard scheduling == id else {
                try? AlarmManager.shared.cancel(id: id)
                return true
            }
            scheduling = nil
            currentID = id
            return true
        } catch {
            if scheduling == id {
                scheduling = nil
                if currentID == id { currentID = nil }
            }
            return false
        }
    }

    /// The alarm being set right now, before AlarmKit has confirmed it.
    private var scheduling: UUID?

    func cancel() {
        scheduling = nil
        if let id = currentID { try? AlarmManager.shared.cancel(id: id) }
        currentID = nil
    }
}
