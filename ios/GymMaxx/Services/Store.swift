import Foundation
import Observation
import StoreKit
import UserNotifications

/// Bruut Plus (called Pro until build 19; the code names `isPro`, `offersPro`
/// and the `.pro.` product ids keep the old name) through StoreKit 2. Runs against the local StoreKit config in
/// StoreKit/Bruut.storekit until real products exist in App Store Connect.
///
/// Existing subscriptions can be managed or restored in adult Settings.
/// No sale or feature gate is active. Purchase state never selects a mode.
@Observable
final class Store {
    static let shared = Store()

    /// Whether Bruut offers Pro anywhere. Off until a paid tier unlocks
    /// something real; someone who already has Pro still sees it in
    /// Settings, to manage or restore. The screenshot walk's staged sheet
    /// (-proSheet) still shows.
    static let offersPro = false

    enum Plan: String, CaseIterable, Identifiable {
        case yearly = "com.skyhuddle.bruut.pro.yearly"
        case monthly = "com.skyhuddle.bruut.pro.monthly"
        var id: String { rawValue }
    }

    enum Outcome: Equatable { case bought, cancelled, pending, failed }

    static let trialDays = 7

    private(set) var products: [Plan: Product] = [:]
    // A cached preference is not proof of a current StoreKit entitlement.
    private(set) var isPro = false
    private(set) var trialEligible = true
    private(set) var busy = false
    private var updates: Task<Void, Never>?

    init() {
        guard !Motion.uiTesting else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                guard ExternalAccess.featuresOn else { continue }
                if case .verified(let t) = result, Plan(rawValue: t.productID) != nil { await t.finish() }
                await self?.refresh()
            }
        }
    }

    func load() async {
        guard ExternalAccess.featuresOn, !Motion.uiTesting, products.isEmpty else { return }
        let found = (try? await Product.products(for: Plan.allCases.map(\.rawValue))) ?? []
        for p in found { if let plan = Plan(rawValue: p.id) { products[plan] = p } }
        if let sub = products[.yearly]?.subscription { trialEligible = await sub.isEligibleForIntroOffer }
        await refresh()
    }

    func refresh() async {
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { return }
        var pro = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.revocationDate == nil, !t.isUpgraded, Plan(rawValue: t.productID) != nil { pro = true }
        }
        guard ExternalAccess.featuresOn, !Task.isCancelled else { return }
        isPro = pro
    }

    func buy(_ plan: Plan) async -> Outcome {
        #if DEBUG
        if ExternalAccess.featuresOn, Motion.uiTesting { isPro = true; return .bought }
        #endif
        guard Self.offersPro, ExternalAccess.featuresOn else { return .failed }
        guard let product = products[plan] else { return .failed }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let t) = result else { return .failed }
                await t.finish()
                isPro = true
                if plan == .yearly, trialEligible { await remindBeforeTrialEnds(from: t.purchaseDate) }
                return .bought
            case .pending: return .pending
            case .userCancelled: return .cancelled
            @unknown default: return .cancelled
            }
        } catch {
            return .failed
        }
    }

    enum RestoreResult: Equatable {
        case verified, noVerifiedPurchase, unavailable

        var message: String {
            switch self {
            case .verified: "The App Store confirmed a Bruut Plus subscription."
            case .noVerifiedPurchase: "No active Bruut Plus purchase was verified. Check subscriptions in your Apple Account."
            case .unavailable: "Couldn’t check purchases. Check your connection and try again."
            }
        }
    }

    func restore() async -> RestoreResult {
        guard ExternalAccess.featuresOn, !Motion.uiTesting, !busy else { return .unavailable }
        busy = true
        defer { busy = false }
        do { try await AppStore.sync() } catch { return .unavailable }
        guard ExternalAccess.featuresOn, !Task.isCancelled else { return .unavailable }
        await refresh()
        guard ExternalAccess.featuresOn, !Task.isCancelled else { return .unavailable }
        return isPro ? .verified : .noVerifiedPurchase
    }

    // MARK: Prices

    /// The store's own price string, or the planned price before it loads.
    func price(_ plan: Plan) -> String {
        if let p = products[plan] { return p.displayPrice }
        return plan == .yearly ? "$49.99" : "$9.99"
    }

    /// The yearly price spread over twelve months.
    var yearlyPerMonth: String {
        if let p = products[.yearly] { return (p.price / 12).formatted(p.priceFormatStyle) }
        return "$4.17"
    }

    var savePercent: Int {
        guard let y = products[.yearly]?.price, let m = products[.monthly]?.price, m > 0 else { return 58 }
        let ratio = NSDecimalNumber(decimal: y / (m * 12)).doubleValue
        return Int(((1 - ratio) * 100).rounded())
    }

    /// Whether iOS will show the reminder. Someone who has never been asked
    /// about notifications is asked now, right after buying.
    private func mayRemind() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        case .denied:
            return false
        default:
            return true
        }
    }

    /// The reminder the paywall promises: two days before the trial ends.
    private func remindBeforeTrialEnds(from start: Date) async {
        guard await mayRemind() else { return }
        let content = UNMutableNotificationContent()
        content.title = "Your free week ends in 2 days"
        content.body = "Then \(price(.yearly)) a year. Cancel in Settings if it's not for you."
        let fire = start.addingTimeInterval(Double(Self.trialDays - 2) * 86_400)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, fire.timeIntervalSinceNow), repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "trialEnds", content: content, trigger: trigger))
    }
}
