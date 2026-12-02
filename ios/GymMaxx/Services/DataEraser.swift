import Foundation
import UserNotifications
import WidgetKit

/// Erase all data: everything Bruut keeps on the phone. Apple Health
/// is left alone; workouts saved there stay until you delete them in Health.
/// The watch app keeps no store of its own yet, so there's nothing to reach there.
enum DataEraser {
    static func eraseAll() {
        // Rest timer: Live Activities on the Lock Screen, the alarm and the pending alert.
        RestAlerts.shared.endAllActivities()

        // Notifications. The trial reminder stays: deleting data doesn't
        // cancel a trial, and the paywall promises that reminder.
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["rest-end", "comeback", "recap", "reminder"])
        center.removeAllDeliveredNotifications()

        // Lab results, in memory and on disk.
        LabStore.shared.eraseAll()

        // The workout in progress on disk, and every logged set.
        SavedWorkout.delete()
        LiftHistory.erase()

        // Water entries and settings, in memory and on disk. Samples saved
        // to Apple Health stay there, like workouts.
        WaterStore.shared.eraseAll()

        // Weigh-ins, measurements and the Body settings. What Bruut saved to
        // Apple Health stays there, like workouts.
        BodyStore.shared.eraseAll()

        // The profile photo in Application Support; avatars go back to the monogram.
        ProfilePhotoStore.shared.eraseAll()

        // Settings, the workout log, the program and everything else in UserDefaults.
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        SupplementStore.shared.reload()

        // What the widgets read through the App Group. They fall back to empty dashes.
        WidgetSnapshot.erase()
        WidgetCenter.shared.reloadAllTimelines()

        // Files left in tmp, like the CSV export, and any cached responses.
        let fm = FileManager.default
        if let leftovers = try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil) {
            for url in leftovers { try? fm.removeItem(at: url) }
        }
        URLCache.shared.removeAllCachedResponses()
    }
}
