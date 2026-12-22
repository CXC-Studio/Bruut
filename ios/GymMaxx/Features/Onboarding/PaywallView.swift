import SwiftUI

/// Bruut Plus (named Pro until build 19). Closable, and logging stays free either way. Yearly is
/// picked by default and is the only plan with the free week. The billed
/// price is always the biggest price on screen.
///
/// Drawn in the onboarding's style (DESIGN.md "Bruut Pro"): black
/// #0B0B0C, grey Restore left and a 36 pt #1D1D20 × right, a caps lead
/// over "Try it free for *7 days*" in Unbounded 30 with "7 days" in brand
/// red, the free week on a tile (a white disc for today, steel discs for
/// the days to come), the plans as answer rows with the ring in brand red,
/// then the white primary, the small print and the legal links. Only the
/// staged Debug walk currently presents this sheet.
struct PaywallView: View {
    /// The caps line above the headline, like "Sam, your plan is ready".
    var lead: String? = nil
    var onClose: () -> Void
    var onBought: () -> Void = {}

    @State private var store = Store.shared
    @State private var plan: Store.Plan = .yearly
    @State private var failed = false
    @State private var showsPrivacy = false
    @Environment(\.openURL) private var openURL

    private var trial: Bool { plan == .yearly && store.trialEligible }
    private let tone = ObTone.red

    var body: some View {
        VStack(spacing: 0) {
            topRow
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    heading
                    if store.trialEligible { timeline.padding(.top, 14) } else { perks.padding(.top, 14) }
                    plans.padding(.top, 12)
                }
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            footer
        }
        .background(ObInk.sheet.ignoresSafeArea())
        .sprintAnimation(Motion.glide, value: plan)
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

    // MARK: Top

    private var topRow: some View {
        HStack {
            Button {
                Task { if await store.restore() == .verified { onBought() } }
            } label: {
                Text("Restore")
                    .font(ObType.restore)
                    .foregroundStyle(ObInk.grey)
                    .hitSlop44()
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityIdentifier("paywallRestore")
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 36, height: 36)
                    .background(Sprint.s2, in: .circle)
                    .frame(width: Space.minHit, height: Space.minHit)
                    .contentShape(.rect)
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityLabel("Close")
            .accessibilityIdentifier("paywallClose")
        }
        // The × is a 36 circle in a 44 tap area: its edge lands on the gutter.
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.top, 12)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 10) {
            ObCaps(text: lead ?? "Bruut Plus")
                .padding(.horizontal, 20)
            Group {
                if store.trialEligible {
                    ObQuestion(lines: [("Try it free", ""), ("for ", "\(Store.trialDays) days")], tone: tone)
                } else {
                    ObQuestion(lines: [("Get Bruut Plus", "")], tone: tone)
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 4)
    }

    // MARK: Tiles

    /// The free week, step by step: today on a white disc, the reminder
    /// and the bill on steel ones, a steel line between them.
    private var timeline: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                ObCaps(text: "Your free week", colour: ObInk.label)
                Spacer()
                ObCaps(text: "\(Store.trialDays) days")
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)
            TimelineStep(icon: "lock.open.fill", title: "Today", detail: "Bruut Plus turns on", now: true, line: true)
            TimelineStep(icon: "bell.fill", title: "Day \(Store.trialDays - 2)", detail: "We remind you it ends soon", now: false, line: true)
            TimelineStep(icon: "checkmark", title: "Day \(Store.trialDays)", detail: "Billed \(store.price(.yearly)) unless you cancel", now: false, line: false)
                .padding(.bottom, 14)
        }
        .aheadTile()
        .padding(.horizontal, 20)
    }

    private var perks: some View {
        VStack(alignment: .leading, spacing: 0) {
            ObCaps(text: "What you get", colour: ObInk.label)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            PerkRow(icon: "gauge.with.dots.needle.67percent", text: "Review your planned sets and weights", divider: true)
            PerkRow(icon: "chart.bar.fill", text: "Every program, with waves and deloads", divider: true)
            PerkRow(icon: "trophy.fill", text: "Full history and records for every lift", divider: false)
        }
        .aheadTile()
        .padding(.horizontal, 20)
    }

    private var plans: some View {
        VStack(spacing: 8) {
            planRow(.yearly, title: "Yearly",
                    sub: store.trialEligible ? "\(Store.trialDays) days free, \(store.yearlyPerMonth)/mo" : "\(store.yearlyPerMonth)/mo",
                    price: store.price(.yearly), per: "/yr", badge: "Save \(store.savePercent)%", height: 64)
            planRow(.monthly, title: "Monthly", sub: "No trial", price: store.price(.monthly), per: "/mo", badge: nil, height: 56)
        }
        .padding(.horizontal, 20)
    }

    /// A plan as an answer row: the check on the left, the ring when picked.
    private func planRow(_ p: Store.Plan, title: String, sub: String, price: String, per: String, badge: String?,
                         height: CGFloat) -> some View {
        let on = plan == p
        return Button {
            guard plan != p else { return }
            Feel.selection()
            plan = p
        } label: {
            HStack(spacing: 12) {
                ObTick(on: on, size: 24)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(title).font(ObType.planName).foregroundStyle(Color.white)
                        if let badge {
                            Text(badge.uppercased())
                                .font(ObType.planTag)
                                .tracking(0.57)
                                .foregroundStyle(Sprint.green)
                                .padding(.horizontal, 6)
                                .frame(height: 18)
                                .background(Sprint.green.opacity(0.16), in: .rect(cornerRadius: 6, style: .continuous))
                        }
                    }
                    Text(sub).font(ObType.planSub).foregroundStyle(ObInk.grey).lineLimit(1)
                }
                Spacer(minLength: 8)
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(price).font(ObType.wide(17)).tracking(-0.5).foregroundStyle(Color.white)
                    Text(per).font(ObType.planPer).foregroundStyle(ObInk.grey)
                }
                .lineLimit(1)
                .fixedSize()
            }
            .padding(.leading, 14)
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            // Build 29: the picked plan is a white ring, never a glow or a tint.
            .background(BruutColor.surface, in: .rect(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(BruutColor.text, lineWidth: 1.5)
                    .opacity(on ? 1 : 0)
            }
            .contentShape(.rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("plan-\(p == .yearly ? "yearly" : "monthly")")
    }

    // MARK: Foot

    private var buyTitle: String {
        if store.busy { return "Talking to the App Store" }
        if trial { return Store.trialDays == 7 ? "Start free week" : "Start free trial" }
        return "Subscribe for \(store.price(plan))\(plan == .monthly ? "/mo" : "/yr")"
    }

    /// The screen's one primary action, the small print and the legal links.
    private var footer: some View {
        VStack(spacing: 8) {
            ObGo(buyTitle, enabled: !store.busy, action: buy)
            .accessibilityIdentifier("paywallBuy")
            .padding(.horizontal, 20)

            Text(fine)
                .font(ObType.fine)
                .foregroundStyle(ObInk.quiet)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .contentTransition(.opacity)

            legalLinks
        }
        .padding(.bottom, 4)
    }

    private func buy() {
        Task {
            switch await store.buy(plan) {
            case .bought: onBought()
            case .failed: failed = true
            case .cancelled, .pending: break
            }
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
        HStack(spacing: 22) {
            if let terms = Legal.termsURL {
                Button { openURL(terms) } label: { Text("Terms of Use").hitSlop44() }
                    .accessibilityIdentifier("paywallTerms")
            }
            Button {
                if let url = Legal.privacyURL { openURL(url) } else { showsPrivacy = true }
            } label: {
                Text("Privacy Policy").hitSlop44()
            }
            .accessibilityIdentifier("paywallPrivacy")
        }
        .buttonStyle(BruutPressStyle())
        .font(ObType.legal)
        .foregroundStyle(ObInk.grey)
        .frame(maxWidth: .infinity, minHeight: 32)
    }
}

// MARK: - Pieces

/// One thing Pro adds: a white glyph on a 30 pt tile, the words, and a
/// green check (on, included).
private struct PerkRow: View {
    let icon: String
    let text: String
    var divider = true

    var body: some View {
        HStack(spacing: Space.g3) {
            Image(systemName: icon)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(width: 30, height: 30)
                .background(Sprint.s2, in: .circle)
                .accessibilityHidden(true)
            Text(text)
                .font(ObType.stepTitle)
                .foregroundStyle(Color.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.g2)
            Image(systemName: "checkmark")
                .font(.footnote.weight(.heavy))
                .foregroundStyle(Sprint.done)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, Space.g2)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .overlay(alignment: .bottom) {
            if divider { TileRule().padding(.leading, 16) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One step of the free week. Today is a white disc with a black glyph;
/// the days to come are steel (#2C2E33) with a white glyph. A steel line
/// runs down to the next step.
private struct TimelineStep: View {
    let icon: String
    let title: String
    let detail: String
    let now: Bool
    let line: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(now ? ObInk.black : Color.white)
                    .frame(width: 30, height: 30)
                    .background(now ? Sprint.primary : ObInk.steel, in: .circle)
                if line {
                    Rectangle()
                        .fill(ObInk.steel)
                        .frame(width: 2, height: 16)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(ObType.stepTitle).foregroundStyle(Color.white)
                Text(detail).font(ObType.stepLine).foregroundStyle(ObInk.grey)
            }
            .padding(.top, 2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }
}
