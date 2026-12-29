#if canImport(AVKit)
import AVFoundation
import Combine
import SwiftUI
import UIKit

/// One owner per expanded lift. Timelines, the workout and the rest clock never
/// share state. The media files contain no sound and we never set an audio session.
@MainActor
final class BruutFormPlayback: ObservableObject {
    let player = AVQueuePlayer()
    @Published private(set) var ready = false
    @Published private(set) var unavailable = false
    @Published private(set) var wantsPlay = false

    private var looper: AVPlayerLooper?
    private var active = false
    private var generation = 0

    init() {
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
    }

    /// Load only when requested. Let the queue loop on its own so playback
    /// doesn't publish a new SwiftUI value on every frame.
    func run(_ url: URL, autoplay: Bool) async {
        guard !unavailable, !Task.isCancelled else { return }
        generation += 1
        let token = generation
        active = true
        defer {
            if token == generation {
                active = false
                player.pause()
            }
        }

        if looper == nil {
            wantsPlay = autoplay
            let asset = AVURLAsset(url: url)
            do {
                let duration = try await asset.load(.duration)
                guard !Task.isCancelled, token == generation else { return }
                guard duration.seconds.isFinite, duration.seconds > 0 else {
                    unavailable = true
                    return
                }
                looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(asset: asset))
            } catch {
                if !Task.isCancelled, token == generation { unavailable = true }
                return
            }
        }
        applyRate()

        // Avoid a surviving time observer when the list hides or replaces a lift.
        var waiting = 0
        while !Task.isCancelled, token == generation {
            if player.status == .failed || player.currentItem?.status == .failed ||
                looper?.status == .failed || waiting >= 160 {
                unavailable = true
                ready = false
                return
            }
            if !ready {
                if player.currentItem?.status == .readyToPlay {
                    ready = true
                    applyRate()
                } else {
                    waiting += 1
                }
            }
            do {
                try await Task.sleep(for: .milliseconds(ready ? 500 : 50))
            } catch {
                return
            }
        }
    }

    func setPlaying(_ value: Bool) {
        wantsPlay = value
        applyRate()
    }

    private func applyRate() {
        if active && ready && wantsPlay { player.play() }
        else { player.pause() }
    }
}

/// The movie follows the sheet's scroll gesture. Aspect fit keeps the weights visible.
final class BruutMovieSurface: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var video: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct BruutMovieLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> BruutMovieSurface {
        let surface = BruutMovieSurface()
        surface.video.videoGravity = .resizeAspect
        return surface
    }

    func updateUIView(_ view: BruutMovieSurface, context: Context) {
        if view.video.player !== player { view.video.player = player }
    }

    static func dismantleUIView(_ view: BruutMovieSurface, coordinator: Void) {
        view.video.player = nil
    }
}
#endif
