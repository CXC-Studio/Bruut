@_exported import UIKit
public class CIImage: NSObject { public var extent: CGRect {.zero}; public func transformed(by: CGAffineTransform) -> CIImage {self} }
public class CIContext: NSObject { public override init(){}; public func createCGImage(_ i: CIImage, from: CGRect) -> CGImage? {nil} }
public class CIFilter: NSObject { public static func qrCodeGenerator() -> CIQR {CIQR()} }
public class CIQR: CIFilter { public var message=Data(); public var correctionLevel=""; public var outputImage: CIImage? {nil} }
