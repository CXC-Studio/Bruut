import SwiftUI
import CoreGraphics

// MARK: - Rubber-floor grain
//
// A barely-there speckle over black, like a gym's rubber floor, in place of
// perfect digital black. About 1.7% white on average, 5.5% at the brightest
// fleck, and a fifth of the texels left pure black: invisible at a glance,
// felt as a surface on an OLED screen.
//
// How it stays cheap and calm:
// - One 256 x 256 tile of white noise, made once from a fixed seed (the
//   same every launch, no asset to ship) and cached for the app's life.
// - Drawn tiled at one texel per device pixel with no interpolation, so
//   it is never resampled: no banding, and no shimmer when a card carrying
//   it scrolls, since it only ever moves by whole pixels.
// - Static. Nothing animates and nothing redraws after the first frame.
// - Off under Reduce Transparency and Increase Contrast, where the plain
//   colour reads better.
//
// Where: screen backgrounds (`.bruutBackground()`), hero cards (built into
// `.card(.hero)`), the Done screen and share cards. Not lists or the logger.

/// The grain tile and its settings.
enum Grain {
    /// Tile edge in pixels.
    static let tileSize: Int = 256
    /// Alpha of the brightest fleck.
    static let peak: Double = 0.055
    /// The share of the noise range left at pure black, so the floor stays
    /// mostly black and the flecks read as grain, not as a grey lift.
    static let floor: Double = 0.3
    /// Fixed seed: the same grain every launch.
    static let seed: UInt64 = 0x0B1A_C0FF

    /// The tile, made on first use and kept. Nil only if Core Graphics
    /// can't make it, in which case nothing is drawn.
    static let tile: CGImage? = makeTile(size: tileSize, peak: peak, floor: floor, seed: seed)

    /// White noise as premultiplied white-with-alpha, triangular
    /// distribution, the low `floor` of it clipped to clear.
    nonisolated static func makeTile(size: Int, peak: Double, floor: Double, seed: UInt64) -> CGImage? {
        guard (size > 0) && (floor < 1) else { return nil }
        var state: UInt64 = seed
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        let unit: Double = 1.0 / Double(UInt64(1) << 53)
        for i in 0..<(size * size) {
            let u1: Double = Double(splitMix(&state) >> 11) * unit
            let u2: Double = Double(splitMix(&state) >> 11) * unit
            let n: Double = (u1 + u2) / 2
            let lifted: Double = min(1, max(0, (n - floor) / (1 - floor)))
            let alpha: Double = lifted * peak * 255
            let value = UInt8(min(255, alpha.rounded()))
            let at: Int = i * 4
            bytes[at] = value
            bytes[at + 1] = value
            bytes[at + 2] = value
            bytes[at + 3] = value
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: size * 4, space: space, bitmapInfo: info, provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// SplitMix64: small, fast and the same on every device.
    nonisolated private static func splitMix(_ state: inout UInt64) -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z: UInt64 = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// The grain, filling the space it's given. Put it over a black or s1
/// fill. Draws nothing under Reduce Transparency or Increase Contrast.
struct GrainLayer: View {
    /// Scales the grain's strength: 1 is the standard 1.7% average.
    var intensity: Double = 1

    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if !reduceTransparency, contrast != .increased, let tile = Grain.tile {
            Image(decorative: tile, scale: displayScale)
                .resizable(resizingMode: .tile)
                .interpolation(.none)
                .opacity(min(1, max(0, intensity)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// The screen background: Sprint black with the faint grain, reaching
    /// under the safe areas. Replaces `.background(Sprint.bg)` on a screen's
    /// root (the ScrollView or List), where it stays still while content
    /// scrolls over it.
    func bruutBackground(_ color: Color = Sprint.bg) -> some View {
        background {
            GrainLayer()
                .ignoresSafeArea()
        }
        .background(color)
    }

    /// The grain behind this view's content, for the Done screen or a share
    /// card drawn by hand. Put it before the surface's fill, so the fill
    /// sits under the grain: `.grain().background(Sprint.s1, in: shape)`.
    func grain(_ intensity: Double = 1) -> some View {
        background {
            GrainLayer(intensity: intensity)
        }
    }
}
