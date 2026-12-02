import SwiftUI
import UIKit

/// One badge, lift or step: the medal big, when it was earned or exactly
/// how far there is to go, what it is, how it's counted, the tier and the
/// rung above, and Share once earned. The one sheet for both families.
struct BadgeDetailSheet: View {
    let info: BadgeInfo
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = Motion.uiTesting
    @State private var share: Image?

    private var percent: Int { Int((info.progress * 100).rounded()) }

    private var status: String {
        if let short = info.earnedShort, !info.locked { return "Earned · \(short)" }
        if !info.locked { return "Earned" }
        return info.progress > 0 ? "In progress" : "Not yet"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Space.g4) {
                HStack {
                    Spacer()
                    CloseButton { dismiss() }
                }
                Medal(spec: info.spec, size: 160, showsProgress: true)
                    .scaleEffect(appeared || reduceMotion ? 1 : 0.86)
                    .opacity(appeared ? 1 : 0)
                VStack(spacing: Space.g1) {
                    // Green is done; the medal carries the metal.
                    Caps(text: status, color: info.locked ? Sprint.muted : Sprint.done)
                    Text(info.name)
                        .font(.display(32, .heavy))
                        .textCase(.uppercase)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                if let earned = info.earned {
                    Text(earned)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(spacing: Space.g2) {
                        HStack(spacing: Space.g3) {
                            Bar(value: info.progress, tint: Color.white.opacity(0.85), height: 8)
                            Text("\(percent)%")
                                .font(.subheadline.weight(.bold)).monospacedDigit()
                                .foregroundStyle(Sprint.muted)
                                .fixedSize()
                        }
                        .frame(maxWidth: 280)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Progress")
                        .accessibilityValue("\(percent) percent")
                        if !info.toGo.isEmpty {
                            Text(info.toGo)
                                .font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Space.g3) {
                    fact("What it is", info.rule, plain: true)
                    fact("How it's counted", info.source)
                    fact("Tier", info.tierLine)
                    if let next = info.next { fact("Next rung", next) }
                }
                .card()
                if !info.locked, let share {
                    ShareLink(item: share, preview: SharePreview(info.name, image: share)) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .accessibilityIdentifier("badgeShare")
                }
            }
            .padding(.horizontal, Space.g4)
            .padding(.top, Space.g3)
            .padding(.bottom, Space.g4)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("badgeSheet")
        .onAppear {
            if !info.locked { share = BadgeShareCard.render(info) }
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) { appeared = true }
        }
    }

    private func fact(_ title: String, _ text: String, plain: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            Caps(text: title)
            if plain {
                Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(text).tSub().fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Share card

/// What Share sends: the medal on black with its name, how it was earned
/// and the tier. Rendered to an image on the phone; nothing else leaves it.
struct BadgeShareCard: View {
    let info: BadgeInfo

    var body: some View {
        VStack(spacing: 18) {
            Medal(spec: info.spec, size: 200)
            VStack(spacing: 6) {
                Text(info.name)
                    .font(.system(size: 34, weight: .black).width(.condensed).italic())
                    .textCase(.uppercase)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.white)
                if let earned = info.earned {
                    Text(earned)
                        .font(.system(size: 15, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color.white.opacity(0.85))
                }
                Text(info.tierLine.uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(Sprint.muted)
            }
            Text("BRUUT")
                .font(.system(size: 18, weight: .black).width(.condensed).italic())
                .tracking(2)
                .foregroundStyle(Color.white.opacity(0.7))
                .padding(.top, 6)
        }
        .padding(32)
        .frame(width: 360, height: 480)
        .background(Color.black)
        .dynamicTypeSize(.large)
    }

    /// The card as an image, at three times its size.
    static func render(_ info: BadgeInfo) -> Image? {
        let renderer = ImageRenderer(content: BadgeShareCard(info: info))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}
