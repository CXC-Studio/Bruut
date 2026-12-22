@_exported import UIKit
public class CGImageSource {}; public class CGImageDestination {}
public let kCGImageSourceShouldCache="a", kCGImageSourceCreateThumbnailFromImageAlways="b", kCGImageSourceCreateThumbnailWithTransform="c", kCGImageSourceThumbnailMaxPixelSize="d", kCGImageSourceShouldCacheImmediately="e", kCGImageDestinationLossyCompressionQuality="f"
public func CGImageSourceCreateWithData(_ d: Data, _ o: [String: Any]?) -> CGImageSource? {nil}
public func CGImageSourceCreateThumbnailAtIndex(_ s: CGImageSource, _ i: Int, _ o: [String: Any]?) -> CGImage? {nil}
public func CGImageDestinationCreateWithData(_ d: NSMutableData, _ t: String, _ n: Int, _ o: [String: Any]?) -> CGImageDestination? {nil}
public func CGImageDestinationAddImage(_ d: CGImageDestination, _ i: CGImage, _ o: [String: Any]?){}
public func CGImageDestinationFinalize(_ d: CGImageDestination) -> Bool {false}
public func CGImageSourceCopyPropertiesAtIndex(_ s: CGImageSource, _ i: Int, _ o: [String: Any]?) -> [String: Any]? {nil}
public let kCGImagePropertyPixelHeight="h", kCGImagePropertyPixelWidth="w", kCGImagePropertyGPSDictionary="g"
