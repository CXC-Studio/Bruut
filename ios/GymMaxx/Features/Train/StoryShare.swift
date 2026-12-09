import SwiftUI
import UIKit
import Photos
import ImageIO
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
        let card = StoryCard(style: style, workout: workout, showsWeights: showsWeights)
        guard let image = raster(card, opaque: style.isOpaque), let png = encodePNG(image) else { return nil }
        return StoryRender(style: style, image: image, file: StoryImage(png: png))
    }

    /// Draws the square card at 1080 × 1080. Nil if the renderer gives
    /// nothing back.
    static func square(workout: StoryWorkout, showsWeights: Bool) -> StoryRender? {
        let card = StorySquareCard(workout: workout, showsWeights: showsWeights)
        guard let image = raster(card, opaque: true), let png = encodePNG(image) else { return nil }
        return StoryRender(style: .summary, image: image, file: StoryImage(png: png), square: true)
    }

    /// The card drawn into a bitmap this code owns, in ordinary memory.
    ///
    /// Why not `ImageRenderer.uiImage`: that image is rasterised on the GPU
    /// and its pixels are only read back when something asks for them. The
    /// PNG writer is the first to ask, and on a busy phone or a loaded CI
    /// Simulator (two Simulators booted, a slow runner) that read-back now
    /// and then comes up empty: ImageIO logs "zlib error" and "No IDATs
    /// written into file" and `pngData()` returns nothing. Asking again
    /// reads the same broken image, which is why retrying the encode never
    /// helped. Drawing through `render(rasterizationScale:renderer:)` into
    /// a CPU bitmap context leaves nothing to read back: the PNG is made
    /// from bytes already in memory. The card is the same view at the same
    /// 3x scale (`StoryCanvas.scale`).
    static func raster<Card: View>(_ card: Card, opaque: Bool, scale: CGFloat = StoryCanvas.scale) -> UIImage? {
        let renderer = ImageRenderer(content: card)
        var made: CGImage?
        renderer.render(rasterizationScale: scale) { size, draw in
            let width = Int((size.width * scale).rounded())
            let height = Int((size.height * scale).rounded())
            let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
            guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: space, bitmapInfo: alpha.rawValue)
            else { return }
            if opaque {
                // No stray transparency in an opaque card: black under it.
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
            context.scaleBy(x: scale, y: scale)
            draw(context)
            made = context.makeImage()
        }
        guard let made else { return nil }
        return UIImage(cgImage: made, scale: scale, orientation: .up)
    }

    /// The card's PNG, from the bitmap `raster` drew, through ImageIO's
    /// writer if UIKit's gives nothing back.
    static func encodePNG(_ image: UIImage) -> Data? {
        if let png = image.pngData(), !png.isEmpty { return png }
        guard let cg = image.cgImage else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cg, nil)
        guard CGImageDestinationFinalize(dest), out.length > 0 else { return nil }
        return out as Data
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
