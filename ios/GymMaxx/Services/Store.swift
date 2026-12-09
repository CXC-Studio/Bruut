import Foundation
import Observation
import StoreKit
import UserNotifications

/// Bruut Pro through StoreKit 2. Runs against the local StoreKit config in
/// StoreKit/Bruut.storekit until real products exist in App Store Connect.
///
/// Pro gates nothing yet: everything it claimed (Adapt, every program,
/// full history) is free for everyone. So it isn't offered (`offersPro`):
/// no sheet after onboarding, no "Try Pro" row. The tiers replace it.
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
    private(set) var isPro = UserDefaults.standard.bool(forKey: "isPro")
    private(set) var trialEligible = true
    private(set) var busy = false
    private var updates: Task<Void, Never>?

    init() {
        guard !Motion.uiTesting else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
    }

    func load() async {
        guard !Motion.uiTesting, products.isEmpty else { return }
        let found = (try? await Product.products(for: Plan.allCases.map(\.rawValue))) ?? []
        for p in found { if let plan = Plan(rawValue: p.id) { products[plan] = p } }
        if let sub = products[.yearly]?.subscription { trialEligible = await sub.isEligibleForIntroOffer }
        await refresh()
    }

    func refresh() async {
        guard !Motion.uiTesting else { return }
        var pro = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.revocationDate == nil, Plan(rawValue: t.productID) != nil { pro = true }
        }
        setPro(pro)
    }

    func buy(_ plan: Plan) async -> Outcome {
        if Motion.uiTesting { setPro(true); return .bought }
        guard let product = products[plan] else { return .failed }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let t) = result else { return .failed }
                await t.finish()
                setPro(true)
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

    func restore() async {
        guard !Motion.uiTesting else { return }
        busy = true
        try? await AppStore.sync()
        await refresh()
        busy = false
    }

    private func setPro(_ on: Bool) {
        isPro = on
        UserDefaults.standard.set(on, forKey: "isPro")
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

    /// The reminder the paywall promises: two days before the trial ends.
    private func remindBeforeTrialEnds(from start: Date) async {
        let content = UNMutableNotificationContent()
        content.title = "Your free week ends in 2 days"
        content.body = "Then \(price(.yearly)) a year. Cancel in Settings if it's not for you."
        let fire = start.addingTimeInterval(Double(Self.trialDays - 2) * 86_400)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, fire.timeIntervalSinceNow), repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "trialEnds", content: content, trigger: trigger))
    }
}
