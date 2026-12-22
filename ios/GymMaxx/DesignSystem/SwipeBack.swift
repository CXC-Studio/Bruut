import SwiftUI
import UIKit

// A screen that draws its own back button (`navigationBarBackButtonHidden`)
// loses UIKit's edge swipe back. `.keepsSwipeBack()` turns it on again for
// that screen only: while it's showing, the stack's pop gesture runs
// whenever there is a screen to go back to, and the gesture's own delegate
// is put back when it leaves. A page with unsaved changes blocks it, and
// its back key asks first (`.asksToDiscard`).

extension View {
    /// Keeps the edge swipe back on a pushed screen with its own back button.
    /// `blocked` holds every swipe back while the page has unsaved changes.
    func keepsSwipeBack(blocked: Bool = false) -> some View {
        background(SwipeBackKeeper(blocked: blocked).frame(width: 0, height: 0).accessibilityHidden(true))
    }

    /// "Discard changes?", what Back asks on a page with unsaved changes.
    func asksToDiscard(isPresented: Binding<Bool>, discard: @escaping () -> Void) -> some View {
        confirmationDialog("Discard changes?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { discard() }
                .accessibilityIdentifier("discardChanges")
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("What you changed on this page won’t be saved.")
        }
    }
}

private struct SwipeBackKeeper: UIViewControllerRepresentable {
    let blocked: Bool

    func makeUIViewController(context: Context) -> SwipeBackController {
        let controller = SwipeBackController()
        controller.blocked = blocked
        return controller
    }

    func updateUIViewController(_ controller: SwipeBackController, context: Context) {
        controller.blocked = blocked
    }
}

final class SwipeBackController: UIViewController, UIGestureRecognizerDelegate {
    /// The gesture's delegate before this screen took it, put back on leave.
    private weak var previous: (any UIGestureRecognizerDelegate)?
    private weak var stack: UINavigationController?
    /// True while the page has unsaved changes: no swipe leaves it.
    var blocked = false {
        didSet { if blocked != oldValue { holdContentSwipe(blocked) } }
    }
    /// iOS 26's swipe from anywhere on the page, as it was before the hold.
    private var contentSwipeWas: Bool?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard let nav = navigationController, let pop = nav.interactivePopGestureRecognizer else { return }
        if pop.delegate !== self { previous = pop.delegate }
        stack = nav
        pop.delegate = self
        pop.isEnabled = true
        holdContentSwipe(blocked)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        holdContentSwipe(false)
        if let pop = stack?.interactivePopGestureRecognizer, pop.delegate === self {
            pop.delegate = previous
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        !blocked && (stack?.viewControllers.count ?? 0) > 1
    }

    /// Turns the content swipe off while held, and back to what it was.
    private func holdContentSwipe(_ hold: Bool) {
        guard let swipe = stack?.interactiveContentPopGestureRecognizer else { return }
        if hold {
            if contentSwipeWas == nil { contentSwipeWas = swipe.isEnabled }
            swipe.isEnabled = false
        } else if let was = contentSwipeWas {
            swipe.isEnabled = was
            contentSwipeWas = nil
        }
    }
}
