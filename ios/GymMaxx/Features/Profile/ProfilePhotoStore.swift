import Foundation
import ImageIO
import Observation
import UIKit
import UniformTypeIdentifiers

// The profile photo: picked from the library (PhotosPicker, so no
// permission prompt), cropped to a circle, kept as a 512 px JPEG in
// Application Support. It never leaves the phone. Erase all data removes it
// (DataEraser calls `ProfilePhotoStore.shared.eraseAll()`).

// MARK: - Pure maths

/// Naming, sizes and the crop rect. Pure, so the unit tests can check it.
nonisolated enum ProfilePhotoMath {
    /// The folder in Application Support.
    static let folderName = "Profile"
    /// The saved photo inside it.
    static let fileName = "avatar.jpg"
    /// The saved photo's side, in pixels: sharp at 3× on the 120 pt header
    /// avatar, about 40 KB as a JPEG.
    static let outputSide = 512
    /// The longest side a picked photo is decoded at for the crop step:
    /// enough to zoom in 4× on a 512 px crop without decoding a 48 MP
    /// original into memory.
    static let workingMaxSide = 2048
    /// How far the crop step zooms in.
    static let maxZoom: CGFloat = 4
    static let jpegQuality: CGFloat = 0.85

    /// `size` scaled down so its longest side is at most `maxSide`, aspect
    /// kept, whole pixels, never scaled up. Zero for an empty size.
    static func downscaledSize(_ size: CGSize, maxSide: CGFloat) -> CGSize {
        guard size.width > 0, size.height > 0, maxSide > 0 else { return .zero }
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return CGSize(width: size.width.rounded(), height: size.height.rounded()) }
        let k = maxSide / longest
        return CGSize(width: max(1, (size.width * k).rounded()), height: max(1, (size.height * k).rounded()))
    }

    /// The scale at which the image just covers a square of `side` points
    /// at zoom 1 (aspect fill).
    static func fillScale(image: CGSize, side: CGFloat) -> CGFloat {
        guard image.width > 0, image.height > 0 else { return 1 }
        return side / min(image.width, image.height)
    }

    static func clampZoom(_ zoom: CGFloat) -> CGFloat {
        min(max(zoom, 1), maxZoom)
    }

    /// The drag offset, held so the image always covers the whole square:
    /// it can never be dragged far enough to show an edge.
    static func clampedOffset(_ offset: CGSize, image: CGSize, side: CGFloat, zoom: CGFloat) -> CGSize {
        let s = fillScale(image: image, side: side) * clampZoom(zoom)
        let maxX = max(0, (image.width * s - side) / 2)
        let maxY = max(0, (image.height * s - side) / 2)
        return CGSize(width: min(max(offset.width, -maxX), maxX),
                      height: min(max(offset.height, -maxY), maxY))
    }

    /// The square of the image (in its own pixels) that the crop square
    /// shows: centred where the view is centred, a side of `side` points
    /// divided by the display scale, held inside the image. Dragging the
    /// image right (a positive offset) moves the crop left.
    static func cropRect(image: CGSize, side: CGFloat, zoom: CGFloat, offset: CGSize) -> CGRect {
        guard image.width > 0, image.height > 0, side > 0 else { return .zero }
        let z = clampZoom(zoom)
        let s = fillScale(image: image, side: side) * z
        let o = clampedOffset(offset, image: image, side: side, zoom: z)
        let length = max(1, min(side / s, image.width, image.height).rounded(.down))
        let cx = image.width / 2 - o.width / s
        let cy = image.height / 2 - o.height / s
        let x = min(max((cx - length / 2).rounded(), 0), max(0, image.width - length))
        let y = min(max((cy - length / 2).rounded(), 0), max(0, image.height - length))
        return CGRect(x: x, y: y, width: length, height: length)
    }

    /// One or two letters for the monogram: the first letters of the first
    /// and last words ("Alex Morgan" → "AM", "alex" → "A"). Empty for a
    /// name with no letters.
    static func initials(_ name: String) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace || $0 == "-" })
            .map { $0.filter { $0.isLetter } }
            .filter { !$0.isEmpty }
        guard let first = words.first?.first else { return "" }
        guard words.count > 1, let last = words.last?.first else { return String(first).uppercased() }
        return (String(first) + String(last)).uppercased()
    }
}

// MARK: - Decoding and encoding (off the main actor)

/// ImageIO work, safe to run on any thread.
nonisolated enum ProfilePhotoCodec {
    enum Failure: Error { case unreadable, encode }

    /// A picked photo, upright (EXIF orientation applied) and at most
    /// `maxSide` px on its longest side. Reads HEIC, JPEG and PNG, and
    /// never decodes the full-size original.
    static func decode(_ data: Data, maxSide: Int = ProfilePhotoMath.workingMaxSide) throws -> UIImage {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { throw Failure.unreadable }
        let thumb: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, thumb as CFDictionary) else { throw Failure.unreadable }
        return UIImage(cgImage: cg)
    }

    /// `decode`, off the main actor, for a big picked photo.
    @concurrent static func decodeInBackground(_ data: Data) async throws -> sending UIImage {
        try decode(data)
    }

    /// The circle's square cut out of `image` at `rect`, drawn into a
    /// `side` × `side` sRGB bitmap and encoded as JPEG.
    static func crop(_ image: UIImage, to rect: CGRect, side: Int = ProfilePhotoMath.outputSide) throws -> (image: UIImage, jpeg: Data) {
        guard let cg = image.cgImage, let cut = cg.cropping(to: rect) else { throw Failure.unreadable }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw Failure.encode }
        context.interpolationQuality = .high
        context.draw(cut, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let out = context.makeImage() else { throw Failure.encode }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw Failure.encode
        }
        CGImageDestinationAddImage(destination, out, [kCGImageDestinationLossyCompressionQuality: ProfilePhotoMath.jpegQuality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Failure.encode }
        return (UIImage(cgImage: out), data as Data)
    }

    /// The saved photo's bytes, or nil when there is none.
    static func readData(_ url: URL) -> Data? {
        try? Data(contentsOf: url)
    }
}

// MARK: - The store

/// The one profile photo, shared by every avatar in the app. Observable,
/// so a change shows everywhere at once. UI test runs keep it in memory
/// only.
@MainActor
@Observable
final class ProfilePhotoStore {
    static let shared = ProfilePhotoStore()

    /// The photo, once loaded. nil: no photo, show the monogram.
    private(set) var image: UIImage?
    /// Bumped on every change, so views can animate the swap.
    private(set) var version = 0
    private var loaded = false

    static var folder: URL {
        URL.applicationSupportDirectory.appending(path: ProfilePhotoMath.folderName, directoryHint: .isDirectory)
    }
    static var fileURL: URL {
        folder.appending(path: ProfilePhotoMath.fileName, directoryHint: .notDirectory)
    }

    /// Reads the saved photo once, off the main actor. Avatars call it from
    /// `.task`; later calls do nothing.
    func load() async {
        guard !loaded else { return }
        loaded = true
        guard !Motion.uiTesting else { return }
        let url = Self.fileURL
        // The file read happens off the main actor; the 512 px JPEG is
        // cheap to decode here.
        let data = await Task.detached(priority: .userInitiated) { ProfilePhotoCodec.readData(url) }.value
        // A photo saved while this was reading wins.
        if image == nil, let data, let found = try? ProfilePhotoCodec.decode(data, maxSide: ProfilePhotoMath.outputSide) {
            image = found
            version += 1
        }
    }

    /// Saves a cropped photo and shows it everywhere.
    func save(image new: UIImage, jpeg: Data) throws {
        if !Motion.uiTesting {
            let fm = FileManager.default
            try fm.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try jpeg.write(to: Self.fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        loaded = true
        image = new
        version += 1
    }

    /// Back to the monogram.
    func delete() {
        if !Motion.uiTesting { try? FileManager.default.removeItem(at: Self.fileURL) }
        loaded = true
        image = nil
        version += 1
    }

    /// Erase all data: the photo and its folder.
    func eraseAll() {
        try? FileManager.default.removeItem(at: Self.folder)
        loaded = true
        image = nil
        version += 1
    }
}
