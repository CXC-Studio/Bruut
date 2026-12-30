import SwiftUI

// The one top of a pushed page. Progress (`PrgPage`), Profile (`PrfPage`)
// and Train (`TrnHeaderBar`) draw their headers and title blocks through
// these, so the back key, the words on the right and the title are at one
// place on every page of the app. Before build 30's review the back key sat
// at five heights and the facts were over the title on some pages, under it
// on others.
//
// The facts go under the title. A page without any then has its title at
// the same height as a page with them, and VoiceOver reads the name first.

// MARK: - Measures

nonisolated enum BruutPageLayout {
    /// The back circle, and the target round it.
    static let circle: CGFloat = 40
    static let target: CGFloat = 44
    /// From the header's row to its foot, and from there to the title.
    static let foot: CGFloat = 6
    static let contentTop: CGFloat = 12

    /// The circle's inset in its target: how far under the status bar the
    /// circle starts, and how far each end of the row runs past the margin
    /// so that a circle's edge lands on it.
    static var inset: CGFloat { (target - circle) / 2 }
    /// The whole header, under the status bar.
    static var height: CGFloat { target + foot }
    /// Where a page's title starts, from the status bar's foot.
    static var titleTop: CGFloat { height + contentTop }

    static func side(gutter: CGFloat) -> CGFloat { gutter - inset }

    /// How far a page scrolls before its title is under the header.
    static func titleGone(small: Bool) -> CGFloat { small ? 40 : 46 }

    /// What a page says about itself, in one line: the parts that have
    /// something to say, a dot between them.
    static func facts(_ parts: String?...) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// MARK: - The back key

/// The back circle: 40 pt on the raised fill, the arrow's ink in the
/// middle of it.
struct BruutBackCircle: View {
    var body: some View {
        // 4.5 of the 14 units wide, centred on 7.
        BruutGlyphShape(d: "M9.25 2.5L4.75 7l4.5 4.5")
            .stroke(BruutColor.text, style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round))
            .frame(width: 15, height: 15)
            .frame(width: BruutPageLayout.circle, height: BruutPageLayout.circle)
            .background(Circle().fill(BruutColor.raised))
            .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
            .accessibilityHidden(true)
    }
}

/// The round back key, in its 44 pt target.
struct BruutBackKey: View {
    var label = "Back"
    var identifier = "back"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            BruutBackCircle()
                .frame(width: BruutPageLayout.target, height: BruutPageLayout.target)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

/// A word on the right of a page's header ("Edit", "Save"): its last letter
/// is on the page's margin, its target runs to the left. The header's row
/// is one height at every text size, so the word stops growing where the
/// row does.
struct BruutHeaderAction: View {
    let title: String
    var enabled = true
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(HomeType.font(17, .semibold, type, cap: .accessibility1))
                .foregroundStyle(enabled ? BruutColor.text : BruutColor.grey3)
                .lineLimit(1)
                .frame(minWidth: BruutPageLayout.target, minHeight: BruutPageLayout.target, alignment: .trailing)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .disabled(!enabled)
        .padding(.trailing, BruutPageLayout.inset)
    }
}

/// A round key on the right of a page's header (share, add): the back
/// circle's twin, its edge on the page's margin.
struct BruutHeaderKey: View {
    let systemName: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.subheadline.weight(.bold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(BruutColor.text)
                .frame(width: BruutPageLayout.circle, height: BruutPageLayout.circle)
                .background(Circle().fill(BruutColor.raised))
                .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                .frame(width: BruutPageLayout.target, height: BruutPageLayout.target)
                .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel(label)
    }
}

// MARK: - The header

/// A pushed page's header: the back key on the margin, the page's name in
/// the middle once its title has scrolled away, and anything on the right.
/// It goes in the page's top safe area inset; the page's own colour is
/// behind it, up under the status bar.
struct BruutPageHeader<Action: View>: View {
    let title: String
    let titleShown: Bool
    let gutter: CGFloat
    var backLabel = "Back"
    var backID = "back"
    let back: () -> Void
    @ViewBuilder var action: Action
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ZStack {
            Text(title)
                .font(HomeType.font(17, .semibold, type, cap: .accessibility1))
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 96)
                .opacity(titleShown ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(!titleShown)
            HStack(spacing: 0) {
                BruutBackKey(label: backLabel, identifier: backID, action: back)
                Spacer(minLength: 8)
                action
            }
        }
        .frame(height: BruutPageLayout.target)
        .padding(.horizontal, BruutPageLayout.side(gutter: gutter))
        .padding(.bottom, BruutPageLayout.foot)
        .background(BruutColor.page.ignoresSafeArea(edges: .top))
    }
}

// MARK: - The title

/// A page's name in Unbounded, then one line of facts under it. A name
/// wraps between words and keeps its size; one long word shrinks to its
/// line instead of breaking in the middle.
struct BruutPageTitle<After: View>: View {
    let title: String
    var facts = ""
    var factsColor: Color = BruutColor.grey1
    let size: CGFloat
    /// Beside the name: a medal, a tag.
    @ViewBuilder var after: After
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let oneWord = !title.contains(where: \.isWhitespace)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Text.tight(title, -0.04 * size)
                    .font(BruutFont.wide(size, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(oneWord ? 1 : nil)
                    .minimumScaleFactor(oneWord ? 0.6 : 1)
                    .fixedSize(horizontal: false, vertical: !oneWord)
                    .accessibilityAddTraits(.isHeader)
                after
            }
            .frame(minHeight: size + 2, alignment: .leading)
            if !facts.isEmpty {
                Text(facts)
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(factsColor)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension BruutPageTitle where After == EmptyView {
    init(title: String, facts: String = "", factsColor: Color = BruutColor.grey1, size: CGFloat) {
        self.init(title: title, facts: facts, factsColor: factsColor, size: size) { EmptyView() }
    }
}
