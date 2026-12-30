import SwiftUI
import UIKit

/// A set row that swipes left to remove the set, the way Mail's rows do:
/// a short swipe opens Remove behind the row (tap it), a long one removes
/// the set when you let go, with a tick as it passes the point of no
/// return. One row is open at a time (`open`), and a tap on an open row
/// closes it instead of acting. With one set left the row only gives a
/// little and comes back: a lift always keeps a set. VoiceOver gets the
/// same thing as a named action. The pan only starts on a sideways move,
/// so scrolling the page is never caught by it.
struct SwipeToRemove<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The set's id.
    let id: UUID
    /// False with one set left.
    let enabled: Bool
    /// The row open to Remove, if any.
    @Binding var open: UUID?
    /// "Remove set 3", for VoiceOver.
    let label: String
    let onRemove: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var drag: CGFloat = 0
    @State private var dragging = false
    @State private var width: CGFloat = 0
    /// Past the point where letting go removes the set.
    @State private var armed = false

    /// How far an open row sits: room for Remove.
    private var reveal: CGFloat { 96 }

    private var isOpen: Bool { open == id }
    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var base: CGFloat { isOpen ? -reveal : 0 }
    private var offset: CGFloat { min(0, base + drag) }
    /// Letting go past this removes the set without the tap.
    private var fullSwipe: CGFloat { max(reveal + 64, width * 0.6) }
    private var settle: Animation? { still ? nil : Motion.snap }

    var body: some View {
        content()
            .overlay {
                // An open row: a tap on it closes it instead of acting.
                if isOpen {
                    Color.clear
                        .contentShape(.rect)
                        .onTapGesture { withAnimation(settle) { open = nil } }
                }
            }
            .offset(x: offset)
            .background(alignment: .trailing) {
                removeButton
                    .frame(width: max(0, -offset))
                    .opacity(offset < -2 ? 1 : 0)
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                width = newWidth
            }
            .gesture(RowPan(changed: { x in changed(x) }, ended: { x, v in ended(x, velocity: v) }))
            .accessibilityAction(named: Text(label)) {
                if enabled { onRemove() }
            }
    }

    /// Behind the row: the trash and the word in red on the raised fill (the
    /// key's once a let-go would remove it), where the red still reads on a
    /// card. Red is for the word only, never a fill that could pass for the
    /// primary.
    private var removeButton: some View {
        Button {
            withAnimation(settle) { open = nil }
            onRemove()
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "trash")
                    .font(.system(size: 15, weight: .bold))
                Text("Remove")
                    .font(.caption.weight(.bold))
            }
            .foregroundStyle(Sprint.destructive)
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .background(armed ? BruutColor.key : BruutColor.raised, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
            .contentShape(.rect)
        }
        .pressFeel()
        .padding(.leading, 6)
        .accessibilityHidden(true)
    }

    private func changed(_ x: CGFloat) {
        if !dragging {
            dragging = true
            // Another row open: it closes as this one moves.
            if let other = open, other != id { withAnimation(settle) { open = nil } }
        }
        // One set left: it gives a quarter as much, then comes back.
        drag = enabled ? x : x / 4
        let past = enabled && (-(base + drag) > fullSwipe)
        if past != armed {
            armed = past
            Feel.selection()
        }
    }

    private func ended(_ x: CGFloat, velocity: CGFloat) {
        dragging = false
        let at = base + (enabled ? x : 0)
        if enabled && (-at > fullSwipe) {
            armed = false
            withAnimation(settle) { drag = -(width + 40) - base }
            Task {
                try? await Task.sleep(for: .milliseconds(still ? 0 : 160))
                // The row goes from where it is, off the edge, as the rows
                // under it close up: it never comes back to be taken away.
                withAnimation(still ? nil : BruutSpring.settle) {
                    if isOpen {
                        drag -= reveal
                        open = nil
                    }
                    onRemove()
                }
                // Only a row that couldn't be removed is still here for this.
                try? await Task.sleep(for: .milliseconds(400))
                withAnimation(settle) { drag = 0 }
            }
            return
        }
        // A flick counts for more than where the finger stopped.
        let flung = at + velocity * 0.12
        withAnimation(settle) {
            drag = 0
            if enabled && (-flung > reveal / 2) {
                open = id
            } else if isOpen {
                open = nil
            }
        }
        armed = false
    }
}

/// A one-finger sideways pan for a row inside a vertical scroll view. It
/// only begins when the finger moves more sideways than up or down, and it
/// runs alongside the page's own scrolling rather than blocking it.
private struct RowPan: UIGestureRecognizerRepresentable {
    let changed: (CGFloat) -> Void
    let ended: (CGFloat, CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let x: CGFloat = recognizer.translation(in: recognizer.view).x
        switch recognizer.state {
        case .began, .changed:
            changed(x)
        case .ended:
            ended(x, recognizer.velocity(in: recognizer.view).x)
        case .cancelled, .failed:
            ended(0, 0)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let v: CGPoint = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y) * 1.2
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            otherGestureRecognizer.view is UIScrollView
        }
    }
}
