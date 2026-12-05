import SwiftUI
import UIKit

/// One badge, lift or step (design/bruut-ahead/DESIGN.md, "Badges", the
/// detail sheet): the medal at 92 beside its rung and metal in caps, the
/// name wide and when it was earned; then exactly how far there is to go
/// on a 20-segment bar, the ladder as small medals with their dates (this
/// one on white 7%), what it is and how it's counted. Share appears only
/// once earned; there's no white button before.
struct BadgeDetailSheet: View {
    let info: BadgeInfo
    /// The badge's whole ladder, bottom rung first; empty hides it.
    var ladder: [BadgeInfo] = []
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = Motion.uiTesting
    @State private var share: Image?

    private var percent: Int { Int((info.progress * 100).rounded()) }

    private var status: String {
        if let short = info.earnedShort, !info.locked { return "Earned \(short)" }
        if !info.locked { return "Earned" }
        return info.progress > 0 ? "In progress" : "Not earned yet"
    }

    /// "PLATES · RUNG 4 OF 4 · PLATINUM", or "RECORDS · GOLD".
    private var tierCaps: String {
        let family = info.section.title
        if info.spec.family == .record || info.spec.metal == .gold { return "\(family) · Gold" }
        return "\(family) · Rung \(info.spec.rung) of \(info.spec.rungs) · \(info.spec.metal.name)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                head
                if info.locked { toGo } else if let earned = info.earned {
                    Text(earned)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if ladder.count > 1 { ladderRow }
                VStack(alignment: .leading, spacing: Space.g2) {
                    if info.spec.rung == info.spec.rungs, info.spec.metal == .platinum {
                        Text("It turns platinum: the top of every ladder. Gold stays for records.")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.white)
                    }
                    Text(info.rule)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.white.opacity(0.9))
                    Text(info.source)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.faint)
                    if let next = info.next {
                        Text("Next rung: \(next)")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Sprint.faint)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                if !info.locked, let share {
                    ShareLink(item: share, preview: SharePreview(info.name, image: share)) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .accessibilityIdentifier("badgeShare")
                }
            }
            .padding(.horizontal, Space.g5)
            .padding(.top, Space.g5)
            .padding(.bottom, Space.g5)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .topTrailing) {
            CloseButton { dismiss() }
                .padding(.top, Space.g3)
                .padding(.trailing, Space.g3)
        }
        .background(Sprint.s1)
        .presentationBackground(Sprint.s1)
        .presentationCornerRadius(34)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("badgeSheet")
        .onAppear {
            if !info.locked { share = BadgeShareCard.render(info) }
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) { appeared = true }
        }
    }

    /// The medal at 92, then the tier in caps, the name and the state.
    private var head: some View {
        HStack(alignment: .center, spacing: Space.g4) {
            Medal(spec: info.spec, size: 92, showsProgress: true)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.86)
                .opacity(appeared ? 1 : 0)
            VStack(alignment: .leading, spacing: 4) {
                Caps(text: tierCaps)
                    .minimumScaleFactor(0.7)
                Text(info.name)
                    .wide(.rest)
                    .foregroundStyle(Color.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                Text(status)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(info.locked ? Sprint.muted : Sprint.green)
            }
            .padding(.trailing, 36)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// "20 lb to go. …", a 20-segment white bar and the percent.
    private var toGo: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            if !info.toGo.isEmpty {
                Text(info.toGo)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Space.g3) {
                HStack(spacing: 3) {
                    ForEach(0..<20, id: \.self) { i in
                        Capsule()
                            .fill(Double(i) < info.progress * 20 ? Color.white : Color.white.opacity(0.12))
                            .frame(height: 8)
                    }
                }
                Text("\(percent)%")
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .fixedSize()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Progress")
            .accessibilityValue("\(percent) percent")
        }
    }

    /// The ladder as small medals with their dates, this one on white 7%.
    private var ladderRow: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: "The ladder")
            HStack(spacing: 4) {
                ForEach(ladder) { b in
                    let current = b.id == info.id
                    VStack(spacing: 4) {
                        Medal(spec: b.spec, size: 40)
                        Text(b.name)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(b.locked ? (b.progress > 0 ? "\(Int((b.progress * 100).rounded()))%" : "Not yet") : (b.earnedShort ?? "Earned"))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(Sprint.muted)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity)
                    .background(current ? Color.white.opacity(0.07) : Color.clear,
                                in: .rect(cornerRadius: 14, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
        }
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
                    .wide(.sheet)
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
            BrandWordmark(height: 13)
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
