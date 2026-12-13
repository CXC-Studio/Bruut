import SwiftUI

/// Start on the payoff continues to the logger. Only a staged debug
/// screenshot can show the legacy offer while offersPro is false.
enum ProOffer {
    static let pendingKey = "proOfferPending"
    static let startKey = "proOfferStart"

    /// Called by the payoff as onboarding ends. With Pro not offered
    /// (`Store.offersPro`), there's no sheet: Start goes on to the logger
    /// once Home has landed (RootView).
    static func arm(startAfter: Bool) {
        if Store.offersPro { UserDefaults.standard.set(true, forKey: pendingKey) }
        UserDefaults.standard.set(startAfter, forKey: startKey)
    }

    /// Due on this Home. Screenshots (-uiTesting): `-proSheet YES`.
    static var pending: Bool { (Store.offersPro && UserDefaults.standard.bool(forKey: pendingKey)) || staged }

    static var staged: Bool {
        #if DEBUG
        return Motion.uiTesting && UserDefaults.standard.bool(forKey: "proSheet")
        #else
        return false
        #endif
    }

    /// Start was tapped on the payoff: the logger after the sheet.
    static var startAfter: Bool { UserDefaults.standard.bool(forKey: startKey) }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: pendingKey)
        UserDefaults.standard.removeObject(forKey: startKey)
    }
}

/// The paywall as the sheet over the first Home: black #0B0B0C, the
/// grabber, Home dimmed behind.
struct ProOfferSheet: View {
    let close: () -> Void

    private var lead: String {
        let name = (UserDefaults.standard.string(forKey: "userName") ?? "").trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Your plan is ready" : "\(name), your plan is ready"
    }

    var body: some View {
        PaywallView(lead: lead, onClose: close, onBought: close)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(34)
            .presentationBackground(ObInk.sheet)
    }
}
