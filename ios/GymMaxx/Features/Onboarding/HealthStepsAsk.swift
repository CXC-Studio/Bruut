import SwiftUI

/// "Steps from Apple Health" (build 29): what Bruut reads, before Apple's
/// own sheet asks. Exactly `HealthAsk.read` (steps, distance, flights);
/// `HealthAsk.save` is empty, so it says it writes nothing. The optional
/// sixth onboarding step, and the same page from Health › Steps › Connect.
struct HealthStepsAsk: View {
    var compact = false
    /// The rows tick, one after another, once access is given.
    var ticked = 0
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The three things, in `HealthAsk.read`'s order.
    static let rows: [(ask: HealthAsk, title: String, symbol: String)] = HealthAsk.read.map { a in
        switch a {
        case .steps: (a, "Steps", "figure.walk")
        case .distance: (a, "Distance", "point.bottomleft.forward.to.point.topright.scurvepath")
        case .flights: (a, "Flights climbed", "figure.stairs")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ObQuestion(lines: [("Steps from", ""), ("Apple Health", "")], tone: .plain(.white), size: compact ? 25 : ObType.question)
                .padding(.top, compact ? 16 : 22)
            Text(HealthAsk.save.isEmpty ? "Bruut reads three things. It writes nothing." : "Bruut reads three things.")
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.grey2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            VStack(spacing: 0) {
                ForEach(Array(Self.rows.enumerated()), id: \.offset) { i, r in
                    HStack(spacing: 14) {
                        Image(systemName: r.symbol)
                            .font(BruutFont.text(16, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                            .frame(width: 36, height: 36)
                            .background(BruutColor.raised, in: .rect(cornerRadius: 11, style: .continuous))
                        Text(r.title)
                            .font(BruutFont.text(16, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                        Spacer(minLength: 8)
                        // No empty ring before access: it read as a box
                        // to tap. The tick arrives once it is given.
                        if i < ticked {
                            ObTick(on: true, size: 22)
                                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.6).combined(with: .opacity))
                        }
                    }
                    .frame(minHeight: 60)
                    .animation(BruutSpring.pick(BruutSpring.confirm, reduceMotion: reduceMotion), value: ticked)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(BruutColor.hair).frame(height: 1)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("healthRead-\(r.ask.rawValue)")
                }
            }
            .padding(.top, compact ? 14 : 20)
            Text("Apple asks next. Change it any time in Settings.")
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("healthStepsAsk")
    }

    /// Connect Apple Health, white like Continue (with the heart), and Not
    /// now, the tertiary. Red stays for Start, Resume and Finish.
    struct Buttons: View {
        let connect: () -> Void
        let notNow: () -> Void

        var body: some View {
            VStack(spacing: 8) {
                ObGo("Connect Apple Health", action: connect) {
                    Image(systemName: "heart.fill")
                        .accessibilityHidden(true)
                }
                .accessibilityIdentifier("obConnectHealth")
                Button("Not now", action: notNow)
                    .buttonStyle(BruutTertiaryStyle(chevron: false))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("obHealthNotNow")
            }
        }
    }

    /// Asks Apple and reads once. If steps came back it ticks the rows 0.12
    /// apart (at once under Reduce Motion) with one success, and holds 0.6 so
    /// they are seen before the page moves on. Apple never says that reading
    /// was refused, so without a step nothing is ticked: Health's Steps card
    /// and the Steps page then say that none came back.
    static func connect(ticked: Binding<Int>, reduceMotion: Bool) async {
        await StepsStore.shared.connect()
        guard HealthAccess.shared.asked, StepsStore.shared.hasSteps else { return }
        if reduceMotion {
            ticked.wrappedValue = rows.count
        } else {
            for i in 1...rows.count {
                ticked.wrappedValue = i
                if i < rows.count { try? await Task.sleep(for: .milliseconds(120)) }
            }
        }
        Feel.success()
        try? await Task.sleep(for: .milliseconds(600))
    }
}

/// The same ask as a full page with back, from Health › Steps.
struct HealthStepsAskPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.navRoom) private var navRoom
    @State private var ticked = 0
    @State private var compact = false

    /// Under the keys: over the nav when there is one, else 8.
    nonisolated static func footRoom(navRoom: CGFloat) -> CGFloat { navRoom > 0 ? navRoom - 8 : 8 }

    var body: some View {
        let gutter = (compact ? BruutMetrics.compact : BruutMetrics.phone).gutter
        VStack(spacing: 0) {
            HStack {
                PrgBackKey { dismiss() }
                    .accessibilityIdentifier("back")
                Spacer(minLength: 0)
            }
            .frame(height: 44)
            // The key is a 40 circle in a 44 tap area: its edge lands on
            // the gutter.
            .padding(.leading, gutter - 2)
            ScrollView {
                HealthStepsAsk(compact: compact, ticked: ticked)
                    .padding(.horizontal, gutter)
                    .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            HealthStepsAsk.Buttons(connect: {
                Task {
                    await HealthStepsAsk.connect(ticked: $ticked, reduceMotion: reduceMotion)
                    if HealthAccess.shared.asked { dismiss() }
                }
            }, notNow: { dismiss() })
            .padding(.horizontal, gutter)
            // Docked above the floating nav, 12 pt clear of it, as a training
            // page's foot is (`TrnPage`).
            .padding(.bottom, Self.footRoom(navRoom: navRoom))
            .docksKey()
        }
        .onGeometryChange(for: Bool.self) { $0.size.height < 640 } action: { compact = $0 }
        .background(BruutColor.page.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .keepsSwipeBack()
        .accessibilityIdentifier("healthStepsPage")
    }
}
