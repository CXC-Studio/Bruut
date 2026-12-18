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
                        Text("Read")
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                        ObTick(on: i < ticked, size: 22)
                            .animation(Motion.settle, value: ticked)
                    }
                    .frame(minHeight: 60)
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

    /// Connect Apple Health and Not now: the quiet secondary (with the
    /// heart) and the tertiary. Red stays for Start, Resume and Finish.
    struct Buttons: View {
        let connect: () -> Void
        let notNow: () -> Void

        var body: some View {
            VStack(spacing: 4) {
                Button(action: connect) {
                    Label("Connect Apple Health", systemImage: "heart.fill")
                }
                .buttonStyle(BruutSecondaryStyle(height: 56, strong: true))
                .accessibilityIdentifier("obConnectHealth")
                Button("Not now", action: notNow)
                    .buttonStyle(BruutTertiaryStyle(chevron: false))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("obHealthNotNow")
            }
        }
    }

    /// Asks Apple, then ticks the rows 0.055 apart with one success.
    static func connect(ticked: Binding<Int>) async {
        await StepsStore.shared.connect()
        guard HealthAccess.shared.asked else { return }
        for i in 1...rows.count {
            ticked.wrappedValue = i
            try? await Task.sleep(for: .milliseconds(55))
        }
        Feel.success()
    }
}

/// The same ask as a full page with back, from Health › Steps.
struct HealthStepsAskPage: View {
    @Environment(\.dismiss) private var dismiss
    @State private var ticked = 0
    @State private var compact = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                PrgBackKey { dismiss() }
                    .accessibilityIdentifier("back")
                Spacer(minLength: 0)
            }
            .frame(height: 44)
            .padding(.horizontal, 16)
            ScrollView {
                HealthStepsAsk(compact: compact, ticked: ticked)
                    .padding(.horizontal, Space.gutter)
            }
            .scrollIndicators(.hidden)
            HealthStepsAsk.Buttons(connect: {
                Task {
                    await HealthStepsAsk.connect(ticked: $ticked)
                    if HealthAccess.shared.asked { dismiss() }
                }
            }, notNow: { dismiss() })
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, 8)
        }
        .onGeometryChange(for: Bool.self) { $0.size.height < 640 } action: { compact = $0 }
        .background(BruutColor.page.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .keepsSwipeBack()
        .accessibilityIdentifier("healthStepsPage")
    }
}
