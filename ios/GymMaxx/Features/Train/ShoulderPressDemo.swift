import SwiftUI

/// Legacy lifts can lack an ID. Require the seated name and bilateral dumbbells too.
enum ShoulderPressDemo {
    static func available(for lift: Lift) -> Bool {
        guard lift.equipment == .dumbbell, !lift.unilateral, lift.name == "Seated DB Press" else { return false }
        return lift.exerciseID == "db-ohp" || lift.exerciseID == nil
    }
}

#if canImport(AVKit)
import AVFoundation
import UIKit

/// Local media only. The two stills remain useful if the movie cannot be read.
struct PressStudy: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scene
    @StateObject private var player = BruutFormPlayback()
    @State private var visible = false
    @State private var requested = false
    let last: LiftSeries.Session?

    private static let movie = Bundle.main.url(forResource: "Bruut-Press", withExtension: "mp4")
    private static let start = still("Start")
    private static let top = still("Top")

    private static func still(_ name: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: "Bruut-Press-" + name, withExtension: "jpg") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    private var staticOnly: Bool { reduceMotion || player.unavailable || Self.movie == nil }
    private var active: Bool { requested && visible && !staticOnly && scene == .active }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if staticOnly {
                    HStack(alignment: .top, spacing: 8) {
                        pose(Self.start, "Start")
                        pose(Self.top, "Overhead")
                    }
                } else {
                    ZStack {
                        Color(red: 0.05, green: 0.07, blue: 0.09)
                        if let image = Self.start {
                            Image(uiImage: image).resizable().scaledToFit()
                        }
                        if requested && player.ready {
                            BruutMovieLayer(player: player.player)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(height: 312)
                    .clipShape(.rect(cornerRadius: 18))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Seated dumbbell press, front view. Shoulders highlighted in red.")
                    .onScrollVisibilityChange(threshold: 0.25) { visible = $0 }
                    .task(id: active) {
                        guard active, let movie = Self.movie else { return }
                        await player.run(movie, autoplay: true)
                    }
                }
            }
            HStack {
                Text("Shoulders").font(.subheadline.weight(.semibold))
                Spacer()
                if !staticOnly {
                    Button {
                        if requested { player.setPlaying(!player.wantsPlay) }
                        else { requested = true }
                    } label: {
                        Label(player.wantsPlay ? "Pause" : "Play", systemImage: player.wantsPlay ? "pause.fill" : "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                            .padding(.horizontal, 16)
                            .background(BruutColor.raised, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("shoulderPressPlay")
                }
            }
            if let last {
                Text("Last workout").font(.headline)
                ForEach(Array(last.sets.enumerated()), id: \.offset) { index, set in
                    HStack {
                        Text("Set \(index + 1)").foregroundStyle(BruutColor.grey1)
                        Spacer()
                        Text("\(Units.number(set.weight)) \(Units.current.symbol) each × \(set.reps)").monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .onChange(of: scene) { if scene != .active { player.setPlaying(false) } }
        .onChange(of: reduceMotion) { if reduceMotion { player.setPlaying(false) } }
        .onChange(of: visible) { if !visible { player.setPlaying(false) } }
        .onDisappear { player.setPlaying(false) }
    }

    private func pose(_ image: UIImage?, _ title: String) -> some View {
        VStack(spacing: 6) {
            if let image {
                Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
            Text(title).font(.caption.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
    }
}
#endif
