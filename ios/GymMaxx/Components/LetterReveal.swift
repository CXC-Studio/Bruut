import SwiftUI

/// A headline that builds letter by letter: each glyph fades in and rises
/// into place about 30 ms after the one before it.
///
/// Underneath it is one Text drawn by a text renderer, so font, case,
/// kerning, line limits and scale factors set around it behave exactly as on
/// a plain Text, and VoiceOver reads the whole string as one label.
///
/// Reduce Motion swaps the build for a short fade. UI tests show it built.
struct LetterReveal: View {
    let text: String
    var stagger: Double = 0.03
    var delay: Duration = .zero
    /// Change it to play the build again, like the record moment's Replay.
    var trigger: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var elapsed: Double = Motion.uiTesting ? LetterRevealRenderer.built : 0
    @State private var faded = Motion.uiTesting

    init(_ text: String, stagger: Double = 0.03, delay: Duration = .zero, trigger: Int = 0) {
        self.text = text
        self.stagger = stagger
        self.delay = delay
        self.trigger = trigger
    }

    var body: some View {
        Text(verbatim: text)
            .textRenderer(LetterRevealRenderer(elapsed: reduceMotion ? LetterRevealRenderer.built : elapsed,
                                               stagger: stagger))
            .opacity(reduceMotion && !faded ? 0 : 1)
            .accessibilityLabel(text)
            .task(id: trigger) { await play() }
    }

    private func play() async {
        if Motion.uiTesting {
            elapsed = LetterRevealRenderer.built
            faded = true
            return
        }
        if reduceMotion {
            faded = false
            if delay > .zero { try? await Task.sleep(for: delay) }
            withAnimation(.easeOut(duration: 0.2)) { faded = true }
            return
        }
        if elapsed != 0 {
            // A replay: hide it, and let that frame land before building again.
            elapsed = 0
            try? await Task.sleep(for: .milliseconds(20))
        }
        if delay > .zero { try? await Task.sleep(for: delay) }
        guard !Task.isCancelled else { return }
        let total = Double(text.count) * stagger + LetterRevealRenderer.element
        withAnimation(.linear(duration: total)) { elapsed = total }
    }
}

/// Draws each glyph at its own point in the build. `elapsed` is the time
/// into the build in seconds; SwiftUI animates it linearly and each glyph
/// eases on its own slice of it.
nonisolated struct LetterRevealRenderer: TextRenderer, Animatable {
    /// Any elapsed at or past this draws the text whole.
    static let built: Double = 1_000
    /// How long one glyph takes to land.
    static let element: Double = 0.34

    var elapsed: Double
    var stagger: Double

    var animatableData: Double {
        get { elapsed }
        set { elapsed = newValue }
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        guard elapsed < Self.built else {
            for line in layout { ctx.draw(line) }
            return
        }
        var index = 0
        for line in layout {
            for run in line {
                for slice in run {
                    let t = (elapsed - Double(index) * stagger) / Self.element
                    let p = min(1, max(0, t))
                    let q = 1 - p
                    let eased = 1 - q * q * q
                    let rise: CGFloat = slice.typographicBounds.rect.height * 0.22
                    let below = CGFloat(1 - eased)
                    var copy = ctx
                    copy.opacity = min(1, p * 1.5)
                    copy.translateBy(x: 0, y: rise * below)
                    copy.draw(slice)
                    index += 1
                }
            }
        }
    }
}
