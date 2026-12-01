import SwiftUI

/// Soft paywall. Closable, and logging stays free either way. Yearly is
/// picked by default and is the only plan with the free week. The billed
/// price is always the biggest price on screen.
struct PaywallView: View {
    /// The line above the headline, like "Skyler, your bench plan is ready".
    var lead: String? = nil
    var onClose: () -> Void
    var onBought: () -> Void = {}

    @State private var store = Store.shared
    @State private var plan: Store.Plan = .yearly
    @State private var failed = false
    @State private var showsPrivacy = false
    @Environment(\.openURL) private var openURL

    private var trial: Bool { plan == .yearly && store.trialEligible }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Sprint.muted)
                        .frame(width: 36, height: 36)
                        .background(Sprint.s2, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("paywallClose")
                Spacer()
                Button("Restore") { Task { await store.restore(); if store.isPro { onBought() } } }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("paywallRestore")
            }

            VStack(alignment: .leading, spacing: Space.g1) {
                if let lead { Text(lead).tCap().foregroundStyle(Sprint.coral) }
                Text(store.trialEligible ? "Try it free for \(Store.trialDays) days" : "Get Bruut Pro")
                    .font(.display(36)).textCase(.uppercase)
                    .accessibilityAddTraits(.isHeader)
            }

            if store.trialEligible { timeline } else { perks }

            VStack(spacing: Space.g2) {
                planCard(.yearly, title: "Yearly",
                         sub: store.trialEligible ? "\(Store.trialDays) days free, \(store.yearlyPerMonth)/mo" : "\(store.yearlyPerMonth)/mo",
                         price: store.price(.yearly), per: "/yr", badge: "Save \(store.savePercent)%")
                planCard(.monthly, title: "Monthly", sub: "No trial", price: store.price(.monthly), per: "/mo", badge: nil)
            }

            Spacer(minLength: 0)

            VStack(spacing: Space.g2) {
                Button {
                    Task {
                        switch await store.buy(plan) {
                        case .bought: onBought()
                        case .failed: failed = true
                        case .cancelled, .pending: break
                        }
                    }
                } label: {
                    if store.busy { ProgressView().tint(Sprint.coralInk) } else {
                        Text(trial ? "Start free trial" : "Subscribe for \(store.price(plan))\(plan == .monthly ? "/mo" : "/yr")")
                            .contentTransition(.opacity)
                    }
                }
                .buttonStyle(.sprint())
                .disabled(store.busy)
                .accessibilityIdentifier("paywallBuy")

                Text(fine)
                    .tCap()
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .contentTransition(.opacity)

                legalLinks
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.bottom, Space.g2)
        .background(Sprint.bg)
        .animation(Motion.calm, value: plan)
        .sensoryFeedback(.selection, trigger: plan)
        .task { await store.load() }
        .sheet(isPresented: $showsPrivacy) {
            PrivacyPolicyView(onClose: { showsPrivacy = false })
        }
        .alert("That didn't go through", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Nothing was charged. Try again in a moment.")
        }
    }

    private var fine: String {
        if trial {
            return "Free for \(Store.trialDays) days, then \(store.price(.yearly)) a year. Renews yearly until you cancel in Settings. Logging stays free."
        }
        return plan == .yearly
            ? "\(store.price(.yearly)) a year, starting today. Renews yearly until you cancel in Settings. Logging stays free."
            : "\(store.price(.monthly)) a month, starting today. Renews monthly until you cancel in Settings. Logging stays free."
    }

    /// Apple asks for both on a subscription screen. Terms open Apple's
    /// standard EULA; the policy shows in the app until it has a page.
    private var legalLinks: some View {
        HStack(spacing: Space.g5) {
            if let terms = Legal.termsURL {
                Button("Terms of Use") { openURL(terms) }
                    .accessibilityIdentifier("paywallTerms")
            }
            Button("Privacy Policy") {
                if let url = Legal.privacyURL { openURL(url) } else { showsPrivacy = true }
            }
            .accessibilityIdentifier("paywallPrivacy")
        }
        .buttonStyle(.plain)
        .font(.caption.weight(.semibold))
        .foregroundStyle(Sprint.muted)
        .frame(maxWidth: .infinity, minHeight: 32)
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 0) {
            step("lock.open.fill", "Today", "Adapt, every program, full history", on: true, line: true)
            step("bell.fill", "Day \(Store.trialDays - 2)", "We remind you it ends soon", on: false, line: true)
            step("checkmark", "Day \(Store.trialDays)", "Billed \(store.price(.yearly)) unless you cancel", on: false, line: false)
        }
    }

    private var perks: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            ForEach(["Adapt picks today's weight from your recovery", "Every program, with waves and deloads", "Full history and records for every lift"], id: \.self) { p in
                Label { Text(p).tTitle() } icon: { Image(systemName: "checkmark").foregroundStyle(Sprint.coral) }
            }
        }
    }

    private func step(_ icon: String, _ title: String, _ sub: String, on: Bool, line: Bool) -> some View {
        HStack(alignment: .top, spacing: Space.g3) {
            VStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(on ? Sprint.coralInk : .white)
                    .frame(width: 32, height: 32)
                    .background(on ? Sprint.coral : Sprint.s3, in: .circle)
                if line {
                    Rectangle()
                        .fill(LinearGradient(colors: [on ? Sprint.coral : Sprint.s3, Sprint.s3], startPoint: .top, endPoint: .bottom))
                        .frame(width: 3, height: 22)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).tTitle()
                Text(sub).tSub()
            }
            .padding(.top, 6)
        }
        .accessibilityElement(children: .combine)
    }

    private func planCard(_ p: Store.Plan, title: String, sub: String, price: String, per: String, badge: String?) -> some View {
        let on = plan == p
        return Button { plan = p } label: {
            HStack(spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).tTitle()
                    Text(sub).tSub()
                }
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(price).font(.display(26, .heavy)).monospacedDigit()
                    Text(per).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
            }
            .padding(Space.g4)
            .frame(maxWidth: .infinity)
            .background(on ? Sprint.coralSoft : Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(on ? Sprint.coral : Sprint.line, lineWidth: on ? 2 : 1))
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Sprint.coralInk)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Sprint.coral, in: .capsule)
                        .offset(x: -12, y: -9)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("plan-\(p == .yearly ? "yearly" : "monthly")")
    }
}
