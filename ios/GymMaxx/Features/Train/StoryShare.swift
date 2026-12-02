import SwiftUI
import UIKit
import Photos
import UniformTypeIdentifiers

// Getting a card out of the app: rendered to a PNG on the phone, then
// handed on only when you tap. Instagram Stories goes by Meta's documented
// no-SDK route (the pasteboard and its URL scheme); everything else goes
// through the system share sheet. Nothing is uploaded by Bruut.

// MARK: - The image

/// A rendered card as a PNG, for ShareLink and the share sheet. PNG keeps
/// the sticker's transparent background.
nonisolated struct StoryImage: Transferable, Sendable {
    let png: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { (image: StoryImage) in image.png }
            .suggestedFileName("Bruut workout.png")
    }
}

/// One card, rendered: the picture for the preview and its PNG.
struct StoryRender {
    let style: StoryStyle
    let image: UIImage
    let file: StoryImage
    /// The 1080 × 1080 square, not a Stories card.
    var square = false

    /// Draws the card at 1080 × 1920 (the sticker at 1080 wide, as tall as
    /// its content). Nil if the renderer gives nothing back.
    static func make(_ style: StoryStyle, workout: StoryWorkout, showsWeights: Bool) -> StoryRender? {
        let renderer = ImageRenderer(content: StoryCard(style: style, workout: workout, showsWeights: showsWeights))
        renderer.scale = StoryCanvas.scale
        renderer.isOpaque = style.isOpaque
        guard let image = renderer.uiImage, let png = image.pngData() else { return nil }
        return StoryRender(style: style, image: image, file: StoryImage(png: png))
    }

    /// Draws the square card at 1080 × 1080. Nil if the renderer gives
    /// nothing back.
    static func square(workout: StoryWorkout, showsWeights: Bool) -> StoryRender? {
        let renderer = ImageRenderer(content: StorySquareCard(workout: workout, showsWeights: showsWeights))
        renderer.scale = StoryCanvas.scale
        renderer.isOpaque = true
        guard let image = renderer.uiImage, let png = image.pngData() else { return nil }
        return StoryRender(style: .summary, image: image, file: StoryImage(png: png), square: true)
    }
}

// MARK: - Instagram Stories

/// Meta's Sharing to Stories without their SDK: the image goes on the
/// pasteboard under Instagram's keys, for five minutes, then the
/// `instagram-stories://share` URL opens Instagram on a new story with it.
/// Needs `instagram-stories` in LSApplicationQueriesSchemes, or
/// `canOpenURL` says no and the button stays hidden.
enum InstagramStories {
    static let backgroundKey = "com.instagram.sharedSticker.backgroundImage"
    static let stickerKey = "com.instagram.sharedSticker.stickerImage"
    static let topColorKey = "com.instagram.sharedSticker.backgroundTopColor"
    static let bottomColorKey = "com.instagram.sharedSticker.backgroundBottomColor"
    /// How long the card waits on the pasteboard for Instagram to take it.
    static let lifetime: TimeInterval = 5 * 60

    /// Who's sharing, for `source_application`: the app's bundle id.
    static var source: String { Bundle.main.bundleIdentifier ?? "com.skyhuddle.bruut" }

    static func shareURL(source: String) -> URL? {
        var c = URLComponents()
        c.scheme = "instagram-stories"
        c.host = "share"
        c.queryItems = [URLQueryItem(name: "source_application", value: source)]
        return c.url
    }

    /// True when Instagram is installed and the app may ask about it.
    static var isAvailable: Bool {
        guard let url = URL(string: "instagram-stories://share") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    /// The pasteboard item: a full card as the story's background, or the
    /// sticker on a plain black background you can change in Instagram.
    static func items(png: Data, sticker: Bool) -> [String: Any] {
        if sticker {
            return [stickerKey: png, topColorKey: "#000000", bottomColorKey: "#000000"]
        }
        return [backgroundKey: png]
    }

    /// Puts the card where Instagram looks for it. Only ever called from
    /// the Instagram button.
    static func copy(png: Data, sticker: Bool, now: Date = .now) {
        UIPasteboard.general.setItems([items(png: png, sticker: sticker)],
                                      options: [.expirationDate: now.addingTimeInterval(lifetime)])
    }
}

// MARK: - Photos

/// Saving straight to Photos. It needs NSPhotoLibraryAddUsageDescription
/// in Info.plist; without it iOS would end the app, so the Save button is
/// shown only when the key is there, and the share sheet's Save Image
/// covers it until then.
nonisolated enum StorySaver {
    static var canSave: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSPhotoLibraryAddUsageDescription") != nil
    }

    /// Adds the PNG to the library. iOS asks for add-only access the first
    /// time. False when access is refused or the save fails.
    static func save(_ png: Data) async -> Bool {
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: png, options: nil)
            }
            return true
        } catch {
            return false
        }
    }
}
