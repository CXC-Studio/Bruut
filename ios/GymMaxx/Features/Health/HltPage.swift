import SwiftUI

/// A Health page that pulls to refresh: the shared header
/// (`BruutPageHeader`) with `PrgPage`'s margins and collapsing title, so
/// nothing shifts between it and the pages beside it. It keeps its own
/// scroll view because the pulley reads the scroll view itself, under the
/// header (`bruutRefresh`).
struct HltRefreshPage<Content: View, Action: View>: View {
    let title: String
    var identifier = ""
    let refresh: () async -> Void
    @ViewBuilder var action: Action
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @State private var titleShown = false
    @State private var m = BruutMetrics.phone

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.top, BruutPageLayout.contentTop)
            .clearsNav(else: 28)
            .onPreferenceChange(PrgTitleGone.self) { gone in
                if gone != titleShown {
                    withAnimation(Motion.fade) { titleShown = gone }
                }
            }
        }
        .scrollIndicators(.hidden)
        // On the scroll view, before the header: the header's keys keep
        // their own ids.
        .accessibilityIdentifier(identifier)
        .bruutRefresh(on: .black) { await refresh() }
        .safeAreaInset(edge: .top, spacing: 0) {
            BruutPageHeader(title: title, titleShown: titleShown, gutter: m.gutter, back: { dismiss() }, action: { action })
        }
        .background(BruutColor.page.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .keepsSwipeBack()
        .prgMetrics($m)
    }
}
