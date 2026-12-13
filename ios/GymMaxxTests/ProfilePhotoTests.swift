#if DEBUG
import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import GymMaxx

/// The profile photo's pure parts: where it's kept, how big it's decoded
/// and saved, which square the crop circle cuts, and the monogram's
/// letters. Nothing here reads or writes the app's own photo.
@Suite("Profile photo")
struct ProfilePhotoTests {
    // MARK: Naming

    @Test func thePhotoHasItsOwnFolderAndName() {
        #expect(ProfilePhotoMath.folderName == "Profile")
        #expect(ProfilePhotoMath.fileName == "avatar.jpg")
        #expect(ProfilePhotoMath.outputSide == 512)
    }

    @MainActor @Test func itLivesInApplicationSupportNotUserDefaults() {
        let url = ProfilePhotoStore.fileURL
        #expect(url.lastPathComponent == "avatar.jpg")
        #expect(url.deletingLastPathComponent().lastPathComponent == "Profile")
        #expect(url.path(percentEncoded: false).contains("Application Support"))
    }

    // MARK: Downscale

    @Test func aBigLandscapePhotoKeepsItsShape() {
        let out = ProfilePhotoMath.downscaledSize(CGSize(width: 4032, height: 3024), maxSide: 2048)
        #expect(out == CGSize(width: 2048, height: 1536))
    }

    @Test func aBigPortraitPhotoKeepsItsShape() {
        let out = ProfilePhotoMath.downscaledSize(CGSize(width: 3024, height: 4032), maxSide: 2048)
        #expect(out == CGSize(width: 1536, height: 2048))
    }

    @Test func aSmallPhotoIsNeverScaledUp() {
        let out = ProfilePhotoMath.downscaledSize(CGSize(width: 400, height: 300), maxSide: 2048)
        #expect(out == CGSize(width: 400, height: 300))
    }

    @Test func anEmptySizeStaysEmpty() {
        #expect(ProfilePhotoMath.downscaledSize(.zero, maxSide: 2048) == .zero)
        #expect(ProfilePhotoMath.downscaledSize(CGSize(width: 100, height: 100), maxSide: 0) == .zero)
    }

    // MARK: Crop

    private let landscape = CGSize(width: 2000, height: 1000)

    @Test func aSquarePhotoAtRestIsCroppedWhole() {
        let rect = ProfilePhotoMath.cropRect(image: CGSize(width: 1000, height: 1000), side: 300, zoom: 1, offset: .zero)
        #expect(rect == CGRect(x: 0, y: 0, width: 1000, height: 1000))
    }

    @Test func aLandscapePhotoAtRestShowsItsMiddle() {
        let rect = ProfilePhotoMath.cropRect(image: landscape, side: 300, zoom: 1, offset: .zero)
        #expect(rect == CGRect(x: 500, y: 0, width: 1000, height: 1000))
    }

    @Test func zoomingInCutsASmallerSquareFromTheMiddle() {
        let rect = ProfilePhotoMath.cropRect(image: landscape, side: 300, zoom: 2, offset: .zero)
        #expect(rect == CGRect(x: 750, y: 250, width: 500, height: 500))
    }

    /// Dragging the photo right brings its left side into the circle.
    @Test func draggingRightMovesTheCropLeft() {
        let rect = ProfilePhotoMath.cropRect(image: landscape, side: 300, zoom: 1, offset: CGSize(width: 150, height: 0))
        #expect(rect.minX == 0)
        #expect(rect.width == 1000)
    }

    /// However far it's dragged, the circle never shows past the edge.
    @Test func theCropNeverLeavesThePhoto() {
        let far = ProfilePhotoMath.cropRect(image: landscape, side: 300, zoom: 3, offset: CGSize(width: -5000, height: 5000))
        let bounds = CGRect(origin: .zero, size: landscape)
        #expect(bounds.contains(far))
        #expect(far.width == far.height)
    }

    @Test func theOffsetIsHeldSoThePhotoCoversTheCircle() {
        // At zoom 1 the 2:1 photo is 600 × 300 on a 300 pt square: 150 of
        // play sideways, none up or down.
        let held = ProfilePhotoMath.clampedOffset(CGSize(width: 400, height: -80), image: landscape, side: 300, zoom: 1)
        #expect(held == CGSize(width: 150, height: 0))
    }

    @Test func zoomStaysBetweenOneAndFour() {
        #expect(ProfilePhotoMath.clampZoom(0.2) == 1)
        #expect(ProfilePhotoMath.clampZoom(2.5) == 2.5)
        #expect(ProfilePhotoMath.clampZoom(9) == ProfilePhotoMath.maxZoom)
    }

    /// The real crop: a 600 × 400 picture becomes a 512 px square JPEG.
    @Test func theCropIsA512PixelJPEG() throws {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: 600, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 0.4, blue: 0.3, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 600, height: 400))
        let picture = UIImage(cgImage: try #require(context.makeImage()))
        let rect = ProfilePhotoMath.cropRect(image: CGSize(width: 600, height: 400), side: 300, zoom: 1, offset: .zero)
        let out = try ProfilePhotoCodec.crop(picture, to: rect)
        let pixels = try #require(out.image.cgImage)
        #expect(pixels.width == 512)
        #expect(pixels.height == 512)
        #expect(!out.jpeg.isEmpty)
        let reread = try ProfilePhotoCodec.decode(out.jpeg, maxSide: 512)
        #expect(reread.cgImage?.width == 512)
    }

    @Test func bytesThatArentAPhotoAreRefused() {
        #expect(throws: (any Error).self) { try ProfilePhotoCodec.decode(Data("not a photo".utf8)) }
    }

    // MARK: Monogram

    @Test func initialsAreTheFirstAndLastNames() {
        #expect(ProfilePhotoMath.initials("Alex Morgan") == "AM")
        #expect(ProfilePhotoMath.initials("alex") == "A")
        #expect(ProfilePhotoMath.initials("Mary-Jane Watson") == "MW")
        #expect(ProfilePhotoMath.initials("  Sam   de la Cruz ") == "SC")
    }

    @Test func noNameMeansNoLetters() {
        #expect(ProfilePhotoMath.initials("").isEmpty)
        #expect(ProfilePhotoMath.initials("   ").isEmpty)
        #expect(ProfilePhotoMath.initials("123").isEmpty)
    }
}

/// The max tiles' trend line: today's best estimate against a month ago.
@MainActor
@Suite("Strength trend")
struct StrengthTrendTests {
    private func set(_ date: Date, _ weight: Int, _ reps: Int) -> LoggedSet {
        LoggedSet(lift: "Bench Press", date: date, position: 0, weight: weight, reps: reps, repsRight: nil, rpe: nil, record: false)
    }

    private let now = TestDay.three
    private var monthAgo: Date { now.addingTimeInterval(-40 * 86_400) }

    @Test func theBestIsTheHighestEstimate() {
        let best = StrengthTrend.best([set(monthAgo, 225, 4), set(now, 205, 10)], through: now)
        // 225 × 4 → 255; 205 × 10 → 273.
        let e1rm: Int? = best?.e1rm
        #expect(e1rm == 273)
        let reps: Int? = best?.reps
        #expect(reps == 10)
    }

    @Test func gainIsAgainstTheBestAMonthAgo() {
        let gain = StrengthTrend.gain([set(monthAgo, 225, 4), set(now, 235, 4)], now: now, calendar: TrainingLog.calendar)
        // 235 × 4 → 266 against 225 × 4 → 255.
        let expected: Int? = 266 - 255
        #expect(gain == expected)
    }

    /// A lift first logged this month has no trend yet, not its whole max as a gain.
    @Test func aNewLiftHasNoGain() {
        let gain = StrengthTrend.gain([set(now, 235, 5)], now: now, calendar: TrainingLog.calendar)
        #expect(gain == nil)
    }

    @Test func setsPastTenRepsDontCount() {
        #expect(StrengthTrend.best([set(now, 135, 15)], through: now) == nil)
    }
}
#endif
