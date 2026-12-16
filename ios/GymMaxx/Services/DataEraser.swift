import Foundation
import UserNotifications
import WidgetKit

/// Used from adult Settings and from the restricted build after an upgrade.
/// The restricted path must not construct a workout session or connect Health.
enum DataEraser {
    @discardableResult
    static func eraseAll(session: WorkoutSession? = nil) -> Bool {
        guard let id = Bundle.main.bundleIdentifier, TrainingMode.store != nil else { return false }
        let fm = FileManager.default
        do {
            try ManualJournal.local.erase()
            // The previous export flow wrote here even when no file was shared.
            do { try fm.removeItem(at: fm.temporaryDirectory.appendingPathComponent("Bruut workouts.csv")) }
            catch let error as CocoaError where error.code == .fileNoSuchFile { }
        } catch { return false }
        guard LegacyHealthArchive().eraseAll() else { return false }
        session?.discard()
        SavedWorkout.eraseAll()
        ProfilePhotoStore.shared.eraseAll()
        BodyPhotoStore.shared.eraseAll()
        do {
            let files = try fm.contentsOfDirectory(at: URL.applicationSupportDirectory, includingPropertiesForKeys: nil)
            guard !files.contains(where: { file in
                let name = file.lastPathComponent
                if name == ProfilePhotoStore.folder.lastPathComponent || name == BodyPhotoStore.folderName
                    || name == "workout-in-progress.json" { return true }
                let prefix = "workout-in-progress-unreadable-"
                return name.hasPrefix(prefix) && file.pathExtension == "json"
                    && Int(file.deletingPathExtension().lastPathComponent.dropFirst(prefix.count)) != nil
            }) else { return false }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile { }
        catch { return false }

        // The trial reminder remains because local erasure does not cancel a trial.
        NotificationQueue.removeAllDeliveredSoon()
        if TrainingMode.plansAvailable {
            LiftHistory.erase()
            WaterStore.shared.eraseAll()
            BodyStore.shared.eraseAll()
        }
        HealthAccess.shared.forgetHealthRequest()
        ExternalAccess.reset()
        UserDefaults.standard.removePersistentDomain(forName: id)
        if TrainingMode.plansAvailable { SupplementStore.shared.reload() }
        WidgetSnapshot.erase()
        WidgetCenter.shared.reloadAllTimelines()
        URLCache.shared.removeAllCachedResponses()
        return true
    }
}
