import SwiftUI

/// Soft paywall. Closable, and logging stays free either way. Yearly is
/// picked by default and is the only plan with the free week. The billed
/// price is always the biggest price on screen.
///
/// Drawn in the board language: Restore and × in the top row, a muted lead
/// over one display title, the free week (or what you get) on a board,
/// the plans as boards (picked: a white 2 pt outline and a white radio),
/// and one primary action at the foot. No other primary.
struct PaywallView: View {
    /// The line above the headline, like "Sam, your bench plan is ready".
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
        VStack(spacing: 0) {
            topRow
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g4) {
                    heading
                    if store.trialEligible { timeline } else { perks }
                    plans
                }
                .padding(.horizontal, Space.g4)
                .padding(.top, Space.g1)
                .padding(.bottom, Space.g4)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            footer
        }
        .bruutBackground()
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
            Button("Restore") { Task { await store.restore(); if store.isPro { onBought() } } }
                .buttonStyle(.plain)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .frame(minHeight: Space.minHit)
                .contentShape(.rect)
                .accessibilityIdentifier("paywallRestore")
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 36, height: 36)
                    .background(Sprint.s2, in: .circle)
                    .frame(width: Space.minHit, height: Space.minHit)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("paywallClose")
        }
        .padding(.horizontal, Space.g4)
        .frame(height: Space.minHit)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            Text(lead ?? "Bruut Pro")
                .font(.caption.weight(.bold))
                .tracking(0.5)
                .textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
            Text(store.trialEligible ? "Try it free for \(Store.trialDays) days" : "Get Bruut Pro")
                .font(.displayHero)
                .textCase(.uppercase)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Boards

    /// The free week, step by step: today in white, the reminder and the
    /// bill in steel. One straight steel line joins them.
    private var timeline: some View {
        Board("Your free week") {
            Text("\(Store.trialDays) days").boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                TimelineStep(icon: "lock.open.fill", title: "Today", detail: "Adapt, every program, full history", now: true, line: true)
                TimelineStep(icon: "bell.fill", title: "Day \(Store.trialDays - 2)", detail: "We remind you it ends soon", now: false, line: true)
                TimelineStep(icon: "checkmark", title: "Day \(Store.trialDays)", detail: "Billed \(store.price(.yearly)) unless you cancel", now: false, line: false)
            }
            .padding(.vertical, Space.g2)
        }
    }

    private var perks: some View {
        Board("What you get") {
            EmptyView()
        } content: {
            VStack(spacing: 0) {
                PerkRow(icon: "gauge.with.dots.needle.67percent", text: "Adapt picks today's weight from your recovery", divider: true)
                PerkRow(icon: "chart.bar.fill", text: "Every program, with waves and deloads", divider: true)
                PerkRow(icon: "trophy.fill", text: "Full history and records for every lift", divider: false)
            }
        }
    }

    private var plans: some View {
        VStack(spacing: Space.g2) {
            planCard(.yearly, title: "Yearly",
                     sub: store.trialEligible ? "\(Store.trialDays) days free, \(store.yearlyPerMonth)/mo" : "\(store.yearlyPerMonth)/mo",
                     price: store.price(.yearly), per: "/yr", badge: "Save \(store.savePercent)%")
            planCard(.monthly, title: "Monthly", sub: "No trial", price: store.price(.monthly), per: "/mo", badge: nil)
        }
    }

    private func planCard(_ p: Store.Plan, title: String, sub: String, price: String, per: String, badge: String?) -> some View {
        let on = plan == p
        return Button {
            guard plan != p else { return }
            Feel.selection()
            plan = p
        } label: {
            HStack(spacing: Space.g3) {
                PlanRadio(on: on)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Space.g2) {
                        Text(title)
                            .font(.displaySection)
                            .textCase(.uppercase)
                            .foregroundStyle(Color.white)
                        if let badge { StateTag(text: badge) }
                    }
                    Text(sub).tSub()
                }
                Spacer(minLength: Space.g2)
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(price).font(.numeralRow).foregroundStyle(Color.white)
                    Text(per).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .boardCard(radius: Radius.board)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.board, style: .continuous)
                    .strokeBorder(Color.white, lineWidth: 2)
                    .opacity(on ? 1 : 0)
            }
            .contentShape(.rect(cornerRadius: Radius.board, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("plan-\(p == .yearly ? "yearly" : "monthly")")
    }

    // MARK: Foot

    private var buyTitle: String {
        if trial { return Store.trialDays == 7 ? "Start free week" : "Start free trial" }
        return "Subscribe for \(store.price(plan))\(plan == .monthly ? "/mo" : "/yr")"
    }

    /// The screen's one primary action, the small print and the legal links.
    private var footer: some View {
        VStack(spacing: 0) {
            Button {
                Task {
                    switch await store.buy(plan) {
                    case .bought: onBought()
                    case .failed: failed = true
                    case .cancelled, .pending: break
                    }
                }
            } label: {
                ActionButtonLabel(title: buyTitle,
                                  detail: store.busy ? "Talking to the App Store" : nil)
                    .contentTransition(.opacity)
            }
            .pressFeel()
            .disabled(store.busy)
            .accessibilityIdentifier("paywallBuy")
            // The kit's inset puts the button 12 in; the screen wants 16.
            .padding(.horizontal, Space.g4 - Space.g3)

            Text(fine)
                .tCap()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Space.g4)
                .contentTransition(.opacity)

            legalLinks
        }
        .padding(.bottom, Space.g1)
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
                .background(Sprint.s2, in: .rect(cornerRadius: Radius.key, style: .continuous))
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.g2)
            Image(systemName: "checkmark")
                .font(.footnote.weight(.heavy))
                .foregroundStyle(Sprint.done)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g2)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One step of the free week. Today is a white disc with a black glyph;
/// the days to come are steel with a white glyph. A steel line runs down
/// to the next step: straight, one colour, no gradient.
private struct TimelineStep: View {
    let icon: String
    let title: String
    let detail: String
    let now: Bool
    let line: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Space.g3) {
            VStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(now ? Color.black : Color.white)
                    .frame(width: 30, height: 30)
                    .background(now ? Color.white : BoardPalette.steel, in: .circle)
                if line {
                    Rectangle()
                        .fill(BoardPalette.steel)
                        .frame(width: 2, height: 18)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).tTitle().foregroundStyle(Color.white)
                Text(detail).tSub()
            }
            .padding(.top, 5)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .accessibilityElement(children: .combine)
    }
}

/// The plan's radio: a white disc with a black check when picked, a
/// white-30% ring when not.
private struct PlanRadio: View {
    let on: Bool

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Color.white.opacity(0.3), lineWidth: 2)
                .opacity(on ? 0 : 1)
            Circle()
                .fill(Color.white)
                .opacity(on ? 1 : 0)
            Image(systemName: "checkmark")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(Color.black)
                .opacity(on ? 1 : 0)
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }
}
