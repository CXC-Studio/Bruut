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
        return "Not earned yet"
    }

    /// "PLATES · RUNG 4 OF 4", or "RECORDS · GOLD".
    private var tierCaps: String {
        let family = info.section.title
        if info.spec.family == .record || info.spec.metal == .gold { return "\(family) · Gold" }
        return "\(family) · Rung \(info.spec.rung) of \(info.spec.rungs)"
    }

    /// "**20 lb** to go. Your heaviest is deadlift 385." from the rules'
    /// "Deadlift 385 now. 20 lb to go."; any other line as it is, its first
    /// sentence white.
    static func maths(_ line: String) -> Text {
        let parts = line.components(separatedBy: " now. ")
        if parts.count == 2, parts[1].hasSuffix(" to go.") {
            let gap = String(parts[1].dropLast(" to go.".count))
            let lift = LiftWords.inSentence(parts[0])
            return Text("\(Text(gap).foregroundStyle(Color.white).bold()) to go. Your heaviest is \(lift).")
        }
        guard let dot = line.range(of: ". ") else { return Text(line).foregroundStyle(Color.white) }
        let head = String(line[..<dot.upperBound])
        let rest = String(line[dot.upperBound...])
        return Text("\(Text(head).foregroundStyle(Color.white))\(rest)")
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
                VStack(alignment: .leading, spacing: Space.g3) {
                    Text(info.rule)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.white.opacity(0.85))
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
        .presentationDetents([.fraction(0.64), .large])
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
            Medal(spec: info.spec, size: 96, showsProgress: true)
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
                Self.maths(info.toGo)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.72))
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

    /// The ladder as small medals with their dates in a row, this one on
    /// white 7% with a hairline.
    private var ladderRow: some View {
        HStack(spacing: 6) {
            ForEach(ladder) { b in
                let current = b.id == info.id
                HStack(spacing: 5) {
                    Medal(spec: b.spec, size: 26)
                    Text(b.locked ? (b.progress > 0 ? "\(Int((b.progress * 100).rounded()))%" : "Not yet") : (b.earnedShort ?? "Earned"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(current ? Color.white : Sprint.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(current ? Color.white.opacity(0.07) : Color.clear,
                            in: .rect(cornerRadius: 12, style: .continuous))
                .overlay {
                    if current {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(b.name), \(b.locked ? "not yet earned" : (b.earned ?? "earned"))")
            }
        }
        .padding(6)
        .background(Sprint.s2, in: .rect(cornerRadius: 20, style: .continuous))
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
