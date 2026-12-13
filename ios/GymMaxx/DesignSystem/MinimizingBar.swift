import SwiftUI

extension View {
    /// On long scrolling screens the navigation bar slides away as you scroll
    /// down and comes back when you scroll up, giving the space back while
    /// reading. iOS 27's `toolbarMinimizationBehavior(_:for:)`; nothing on
    /// iOS 26. Never on the logger, which stays fixed.
    ///
    /// It only shows where the screen has a navigation bar. Screens whose
    /// title is a custom header in the scroll content (the stack roots,
    /// whose bar RootView hides) look the same either way.
    ///
    /// The check asks for 27.0.1, not 27.0: the API was renamed late in
    /// the 27.0 cycle (toolbarMinimizeBehavior became
    /// toolbarMinimizationBehavior), and a developer forum report (Apple
    /// Developer Forums thread 849900, FB25095054) has some 27.0.0 devices
    /// crashing because they lack the new symbol. On 27.0.0 the bar just
    /// stays put.
    @ViewBuilder func minimizingTopBar() -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27.0.1, *) {
            toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar)
        } else {
            self
        }
        #else
        self
        #endif
    }
}
