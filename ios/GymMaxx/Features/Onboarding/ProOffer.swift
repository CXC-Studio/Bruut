import SwiftUI

/// Bruut Pro, once, right after onboarding (DESIGN.md "Bruut Pro"): either
/// payoff button lands on the first Home and the paywall rises over it as
/// a dismissible sheet. Closing it (or buying) leaves you on Home; if you
/// tapped Start on the payoff, it goes on to the logger. It never shows
/// again; Profile keeps "Bruut Pro, 7 days free".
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
    static var pending: Bool { UserDefaults.standard.bool(forKey: pendingKey) || staged }

    static var staged: Bool { Motion.uiTesting && UserDefaults.standard.bool(forKey: "proSheet") }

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
