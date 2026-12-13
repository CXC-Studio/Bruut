import HealthKit
import UIKit

/// Keeps the Steps widgets moving without opening the app: Apple Health
/// wakes Bruut when new steps are saved (background delivery, at most
/// hourly for steps on iPhone), Bruut reads today's steps as it always
/// does, writes the widgets' snapshot and reloads them.
///
/// - Set up as the app launches (`BruutAppDelegate`), as Apple asks, so the
///   observer is there before Health delivers anything; and again once
///   onboarding has asked for Health.
/// - Never asks for access: until Bruut has asked (onboarding's Apple Health
///   step), it does nothing. Denied access just means no deliveries.
/// - Health is encrypted while the phone is locked: a wake-up then reads
///   nothing and changes nothing.
/// - The completion handler is called every time, or Health backs off and
///   after three misses stops waking the app.
@MainActor
enum StepsWake {
    private static let store = HKHealthStore()
    private static var query: HKObserverQuery?
    private static var epoch = UUID()

    // Serialize delivery changes so a late enable cannot undo a mode change.
    private static var deliveryChange: Task<Void, Never>?
    private static func setDelivery(_ enabled: Bool) {
        let previous = deliveryChange
        deliveryChange = Task {
            await previous?.value
            guard HKHealthStore.isHealthDataAvailable(), !Motion.uiTesting else { return }
            let steps = HKQuantityType(.stepCount)
            if enabled && ExternalAccess.adultConfirmed && HealthAccess.shared.asked && query != nil {
                try? await store.enableBackgroundDelivery(for: steps, frequency: .hourly)
            } else {
                try? await store.disableBackgroundDelivery(for: steps)
            }
        }
    }

    static func stop() {
        epoch = UUID()
        if let query { store.stop(query) }
        query = nil
        setDelivery(false)
    }

    static func start() {
        guard ExternalAccess.adultConfirmed, HealthAccess.shared.asked, !GymMaxxApp.hostsUnitTests, !Motion.uiTesting, query == nil, HKHealthStore.isHealthDataAvailable() else { return }
        let steps = HKQuantityType(.stepCount)
        let ticket = epoch
        Task {
            // Only once Bruut has asked for Health: never a prompt from here.
            guard ticket == epoch, HealthAccess.shared.asked, query == nil,
                  (try? await store.statusForAuthorizationRequest(toShare: [], read: [steps])) == .unnecessary, query == nil, ExternalAccess.adultConfirmed,
                  ticket == epoch, HealthAccess.shared.asked else { return }
            let q = makeQuery(steps)
            query = q
            store.execute(q)
            // Steps on iPhone wake the app at most hourly, whatever's asked.
            setDelivery(true)
        }
    }

    /// The observer, built outside the main actor: Health calls it on a
    /// queue of its own.
    private nonisolated static func makeQuery(_ type: HKQuantityType) -> HKObserverQuery {
        HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
            // Health's handler, called once when the read is done.
            nonisolated(unsafe) let done = completion
            guard error == nil else { done(); return }
            Task { @MainActor in
                await StepsWake.update()
                done()
            }
        }
    }

    /// Today's steps as the app reads them, into the widgets' snapshot.
    /// Locked, or Health unreadable: nothing changes.
    static func update() async {
        let ticket = epoch
        guard ExternalAccess.adultConfirmed, HealthAccess.shared.asked, UIApplication.shared.isProtectedDataAvailable else { return }
        await StepsStore.shared.refresh()
        guard ticket == epoch, ExternalAccess.adultConfirmed, HealthAccess.shared.asked, UIApplication.shared.isProtectedDataAvailable else { return }
        HomeWidgets.publishSteps()
    }
}

/// The app's delegate, for what has to happen as the app launches, in the
/// foreground or woken in the background: Health's step observer.
final class BruutAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        StepsWake.start()
        return true
    }
}
