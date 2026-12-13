import SwiftUI
import UIKit

// A screen that draws its own back button (`navigationBarBackButtonHidden`)
// loses UIKit's edge swipe back. `.keepsSwipeBack()` turns it on again for
// that screen only: while it's showing, the stack's pop gesture runs
// whenever there is a screen to go back to, and the gesture's own delegate
// is put back when it leaves.

extension View {
    /// Keeps the edge swipe back on a pushed screen with its own back button.
    func keepsSwipeBack() -> some View {
        background(SwipeBackKeeper().frame(width: 0, height: 0).accessibilityHidden(true))
    }
}

private struct SwipeBackKeeper: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> SwipeBackController { SwipeBackController() }
    func updateUIViewController(_ controller: SwipeBackController, context: Context) {}
}

final class SwipeBackController: UIViewController, UIGestureRecognizerDelegate {
    /// The gesture's delegate before this screen took it, put back on leave.
    private weak var previous: (any UIGestureRecognizerDelegate)?
    private weak var stack: UINavigationController?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard let nav = navigationController, let pop = nav.interactivePopGestureRecognizer else { return }
        if pop.delegate !== self { previous = pop.delegate }
        stack = nav
        pop.delegate = self
        pop.isEnabled = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let pop = stack?.interactivePopGestureRecognizer, pop.delegate === self {
            pop.delegate = previous
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        (stack?.viewControllers.count ?? 0) > 1
    }
}
