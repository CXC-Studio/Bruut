import SwiftUI

/// The gold record plate as an object in the hand: it leans a few degrees
/// with the phone (`PlateLean.maxDegrees`), a white specular light slides
/// across its face the other way, as if the light were fixed in the room,
/// and a shake spins it once round with one haptic. Wrap the hero-size
/// `GoldPlateView` with it, in the record moment and the Plate Wall's
/// plate sheet only: gold stays for records, and the plate never glows (the
/// light is inside the plate's own outline, never a halo round it).
///
/// The motion sensor (`TiltSensor`, shared and reference counted) runs only
/// while the plate is on screen and the app is active: leaving the screen
/// cancels the task and stops it. Reduce Motion and UI tests get the plain,
/// still plate with no sensor at all.
struct TiltPlate<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    private let content: () -> Content

    @State private var lean = PlateLean.rest
    /// Whole turns from shakes, in degrees; only ever grows.
    @State private var spin: Double = 0

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    private var moves: Bool { !reduceMotion && !Motion.uiTesting }
    private var live: Bool { moves && scenePhase == .active }

    var body: some View {
        if moves {
            content()
                .overlay {
                    // Masked by the plate itself, so the light stays on the metal.
                    PlateSpecular(lean: lean)
                        .mask { content() }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .rotation3DEffect(.degrees(lean.pitch), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
                .rotation3DEffect(.degrees(lean.yaw + spin), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                .task(id: live) {
                    guard live else { return }
                    await follow()
                }
        } else {
            content()
        }
    }

    /// Reads the sensor about 60 times a second while this task lives.
    private func follow() async {
        let sensor = TiltSensor.shared
        guard sensor.start() else { return }
        defer { sensor.stop() }
        var tracker = PlateLeanTracker()
        var shake = ShakeDetector()
        var last: TimeInterval?
        while !Task.isCancelled {
            if let s = sensor.sample(), s.timestamp != last {
                let dt: Double = last.map { s.timestamp - $0 } ?? 0
                last = s.timestamp
                let next = tracker.update(gravity: s.gravity, dt: dt)
                if next != lean { lean = next }
                if shake.add(s.shake, at: s.timestamp) { spinOnce() }
            }
            try? await Task.sleep(for: .milliseconds(16))
        }
        // Face-on again for next time.
        withAnimation(Motion.settle) { lean = .rest }
    }

    /// One full turn, like a coin flicked on the bench, landing face-on.
    /// A record is a celebration, so it's the `bounce` token.
    private func spinOnce() {
        Feel.clunk(0.7)
        withAnimation(Motion.bounce) { spin += 360 }
    }
}

/// The light on the plate: a narrow diagonal band of white at most 22%,
/// added to the metal, centred where `PlateLean.highlight` puts it.
private struct PlateSpecular: View {
    let lean: PlateLean

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let h: CGFloat = g.size.height
            let spot = lean.highlight
            LinearGradient(stops: [.init(color: Color.white.opacity(0), location: 0.42),
                                   .init(color: Color.white.opacity(0.22), location: 0.5),
                                   .init(color: Color.white.opacity(0), location: 0.58)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(width: w * 1.6, height: h * 1.6)
                .position(x: w * CGFloat(spot.x), y: h * CGFloat(spot.y))
        }
        .blendMode(.plusLighter)
    }
}
