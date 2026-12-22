import SwiftUI

/// A Health page that pulls to refresh: `PrgPage`'s header, margins and
/// collapsing title, so nothing shifts between it and the pages beside it.
/// It keeps its own scroll view because the pulley reads the scroll view
/// itself, under the header (`bruutRefresh`).
struct HltRefreshPage<Content: View, Action: View>: View {
    let title: String
    var identifier = ""
    let refresh: () async -> Void
    @ViewBuilder var action: Action
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @State private var titleShown = false
    @State private var scrolled = false
    @State private var m = BruutMetrics.phone

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.top, 12)
            .clearsNav(else: 28)
            .onPreferenceChange(PrgTitleGone.self) { gone in
                if gone != titleShown {
                    withAnimation(.easeOut(duration: 0.18)) { titleShown = gone }
                }
            }
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, now in
            if scrolled != now { scrolled = now }
        }
        // On the scroll view, before the header: the header's keys keep
        // their own ids.
        .accessibilityIdentifier(identifier)
        .bruutRefresh(on: .black) { await refresh() }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .background(BruutColor.page.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .keepsSwipeBack()
        .prgMetrics($m)
    }

    private var header: some View {
        ZStack {
            Text(title)
                .font(BruutFont.text(17, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .padding(.horizontal, 56)
                .opacity(titleShown ? 1 : 0)
                .accessibilityHidden(!titleShown)
            HStack {
                PrgBackKey { dismiss() }
                Spacer(minLength: 8)
                action
            }
        }
        .frame(height: 44)
        // The back circle sits 2 pt inside its 44 pt target.
        .padding(.horizontal, m.gutter - 2)
        .padding(.bottom, 6)
        .background {
            BruutColor.page
                .opacity(scrolled ? 1 : 0)
                .ignoresSafeArea(edges: .top)
                .animation(.easeOut(duration: 0.18), value: scrolled)
        }
    }
}
