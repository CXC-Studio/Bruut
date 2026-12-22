@_exported import Foundation
public class CGColorSpace: @unchecked Sendable { public init(){}; public init?(name: String){}; public static let sRGB="", displayP3="", linearSRGB="", extendedSRGB=""}
public final class CFString: @unchecked Sendable { public init(){} }
public final class CFData: @unchecked Sendable { public init(){} }
public final class CFDictionary: @unchecked Sendable { public init(){} }
public typealias CFTimeInterval = Double
public func CGColorSpaceCreateDeviceGray() -> CGColorSpace { CGColorSpace() }
public func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { CGColorSpace() }
public class CGColor: @unchecked Sendable { public init(){}; public init(gray: CGFloat, alpha: CGFloat){}; public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat){}; public var components: [CGFloat]? { nil }; public var alpha: CGFloat {1}
  public func converted(to: CGColorSpace, intent: CGColorRenderingIntent, options: CFDictionary?) -> CGColor? { nil } }
public enum CGColorRenderingIntent: Sendable { case defaultIntent, absoluteColorimetric, relativeColorimetric }
public enum CGImageAlphaInfo: UInt32, Sendable { case none, premultipliedLast, premultipliedFirst, last, first, noneSkipLast, noneSkipFirst, alphaOnly }
public struct CGBitmapInfo: OptionSet, Sendable { public let rawValue: UInt32; public init(rawValue: UInt32){self.rawValue=rawValue}; public static let byteOrder32Big = CGBitmapInfo(rawValue: 1); public static let byteOrder32Little = CGBitmapInfo(rawValue: 2) }
public final class CGDataProvider: @unchecked Sendable { public init?(data: Data){}; public var data: Data? { nil } }
public final class CGImage: @unchecked Sendable { public var width: Int {0}; public var height: Int {0}; public var dataProvider: CGDataProvider? {nil}; public var bytesPerRow: Int {0}; public var bitsPerPixel: Int {0}; public var alphaInfo: CGImageAlphaInfo {.none}
 public init?(width: Int, height: Int, bitsPerComponent: Int, bitsPerPixel: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: CGBitmapInfo, provider: CGDataProvider, decode: UnsafePointer<CGFloat>?, shouldInterpolate: Bool, intent: CGColorRenderingIntent){}
 public func cropping(to: CGRect) -> CGImage? { nil }
 public func copy() -> CGImage? {nil} }
public enum CGInterpolationQuality: Int32, Sendable { case `default`, none, low, high, medium }
public enum CGBlendMode: Int32, Sendable { case normal, multiply, screen, clear, copy, sourceIn, destinationOut }
public enum CGPathDrawingMode: Int32, Sendable { case fill, eoFill, stroke, fillStroke, eoFillStroke }
public final class CGContext { public init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: UInt32){}
 public func draw(_ i: CGImage, in r: CGRect, byTiling: Bool = false){}; public func makeImage() -> CGImage? {nil}; public var data: UnsafeMutableRawPointer? {nil}; public var interpolationQuality: CGInterpolationQuality = .default
 public func setFillColor(_ c: CGColor){}; public func fill(_ r: CGRect){}; public func setBlendMode(_ m: CGBlendMode){}; public func translateBy(x: CGFloat, y: CGFloat){}; public func scaleBy(x: CGFloat, y: CGFloat){}; public func saveGState(){}; public func restoreGState(){}; public func addPath(_ p: CGPath){}; public func fillPath(){}; public func clip(){}; public func concatenate(_ t: CGAffineTransform){}; public func rotate(by: CGFloat){}; public func setStrokeColor(_ c: CGColor){}; public func setLineWidth(_ w: CGFloat){}; public func strokePath(){}; public func drawPath(using: CGPathDrawingMode){}; public func setAlpha(_ a: CGFloat){}; public func clear(_ r: CGRect){} }
public enum CGLineCap: Int32, Sendable { case butt, round, square }
public enum CGLineJoin: Int32, Sendable { case miter, round, bevel }
public enum CGPathFillRule: Int32, Sendable { case winding, evenOdd }
public struct CGVector: Equatable, Hashable, Codable, Sendable { public var dx: CGFloat, dy: CGFloat; public init(){dx=0;dy=0}; public init(dx: CGFloat, dy: CGFloat){self.dx=dx;self.dy=dy}; public init(dx: Double, dy: Double){self.dx=CGFloat(dx);self.dy=CGFloat(dy)}; public static let zero = CGVector() }
public struct CGAffineTransform: Equatable, Hashable, Codable, Sendable { public var a: CGFloat, b: CGFloat, c: CGFloat, d: CGFloat, tx: CGFloat, ty: CGFloat
 public init(){a=1;b=0;c=0;d=1;tx=0;ty=0}
 public init(a: CGFloat, b: CGFloat, c: CGFloat, d: CGFloat, tx: CGFloat, ty: CGFloat){self.a=a;self.b=b;self.c=c;self.d=d;self.tx=tx;self.ty=ty}
 public init(translationX x: CGFloat, y: CGFloat){self.init(a:1,b:0,c:0,d:1,tx:x,ty:y)}
 public init(scaleX x: CGFloat, y: CGFloat){self.init(a:x,b:0,c:0,d:y,tx:0,ty:0)}
 public init(rotationAngle r: CGFloat){let s=CGFloat(Foundation.sin(Double(r))), k=CGFloat(Foundation.cos(Double(r)));self.init(a:k,b:s,c:-s,d:k,tx:0,ty:0)}
 public static let identity = CGAffineTransform(); public var isIdentity: Bool { self == .identity }
 public func concatenating(_ t: CGAffineTransform) -> CGAffineTransform { CGAffineTransform(a:a*t.a+b*t.c,b:a*t.b+b*t.d,c:c*t.a+d*t.c,d:c*t.b+d*t.d,tx:tx*t.a+ty*t.c+t.tx,ty:tx*t.b+ty*t.d+t.ty) }
 public func translatedBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { CGAffineTransform(translationX:x,y:y).concatenating(self) }
 public func scaledBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { CGAffineTransform(scaleX:x,y:y).concatenating(self) }
 public func rotated(by r: CGFloat) -> CGAffineTransform { CGAffineTransform(rotationAngle:r).concatenating(self) }
 public func inverted() -> CGAffineTransform { let z=a*d-b*c; return CGAffineTransform(a:d/z,b:-b/z,c:-c/z,d:a/z,tx:(c*ty-d*tx)/z,ty:(b*tx-a*ty)/z) } }
extension CGPoint { public func applying(_ t: CGAffineTransform) -> CGPoint { CGPoint(x:x*t.a+y*t.c+t.tx,y:x*t.b+y*t.d+t.ty) } }
extension CGSize { public func applying(_ t: CGAffineTransform) -> CGSize { CGSize(width:width*t.a+height*t.c,height:width*t.b+height*t.d) } }
extension CGRect { public func applying(_ t: CGAffineTransform) -> CGRect { let p=[CGPoint(x:minX,y:minY),CGPoint(x:maxX,y:minY),CGPoint(x:minX,y:maxY),CGPoint(x:maxX,y:maxY)].map{$0.applying(t)}; let xs=p.map(\.x), ys=p.map(\.y); return CGRect(x:xs.min()!,y:ys.min()!,width:xs.max()!-xs.min()!,height:ys.max()!-ys.min()!) } }
public enum CGPathElementType: Int32, Sendable { case moveToPoint, addLineToPoint, addQuadCurveToPoint, addCurveToPoint, closeSubpath }
public struct CGPathElement { public var type: CGPathElementType; public var points: UnsafeMutablePointer<CGPoint> }
public class CGPath: @unchecked Sendable { public init(){}; public convenience init(rect: CGRect, transform: UnsafePointer<CGAffineTransform>?){self.init()}; public convenience init(ellipseIn: CGRect, transform: UnsafePointer<CGAffineTransform>?){self.init()}; public convenience init(roundedRect: CGRect, cornerWidth: CGFloat, cornerHeight: CGFloat, transform: UnsafePointer<CGAffineTransform>?){self.init()}
 public var boundingBox: CGRect {.zero}; public var boundingBoxOfPath: CGRect {.zero}; public var isEmpty: Bool {true}; public func applyWithBlock(_ b: (UnsafePointer<CGPathElement>) -> Void){}
 public func contains(_ p: CGPoint, using: CGPathFillRule = .winding, transform: CGAffineTransform = .identity) -> Bool {false}
 public func copy(strokingWithWidth: CGFloat, lineCap: CGLineCap, lineJoin: CGLineJoin, miterLimit: CGFloat, transform: CGAffineTransform = .identity) -> CGPath {self}
 public func copy(using: UnsafePointer<CGAffineTransform>?) -> CGPath? {self}
 public func union(_ o: CGPath, using: CGPathFillRule = .winding) -> CGPath {self}; public func subtracting(_ o: CGPath, using: CGPathFillRule = .winding) -> CGPath {self}; public func intersection(_ o: CGPath, using: CGPathFillRule = .winding) -> CGPath {self} }
public final class CGMutablePath: CGPath, @unchecked Sendable { public func move(to: CGPoint, transform: CGAffineTransform = .identity){}; public func addLine(to: CGPoint, transform: CGAffineTransform = .identity){}; public func addQuadCurve(to: CGPoint, control: CGPoint, transform: CGAffineTransform = .identity){}; public func addCurve(to: CGPoint, control1: CGPoint, control2: CGPoint, transform: CGAffineTransform = .identity){}; public func closeSubpath(){}; public func addPath(_ p: CGPath, transform: CGAffineTransform = .identity){}; public func addRect(_ r: CGRect, transform: CGAffineTransform = .identity){}; public func addEllipse(in: CGRect, transform: CGAffineTransform = .identity){} }
public typealias CGGlyph = UInt16
extension CGFloat { public static func from(_ x: Double) -> CGFloat { CGFloat(x) } }
@inlinable public func autoreleasepool<R>(invoking body: () throws -> R) rethrows -> R { try body() }
public struct LocalizedStringResource: Equatable, Hashable, Sendable, ExpressibleByStringInterpolation { public var key: String; public init(stringLiteral s: String){key=s}; public init(_ s: String){key=s} }
extension String { public init(localized r: LocalizedStringResource){self=r.key} }

extension URL { public static var applicationSupportDirectory: URL { URL(fileURLWithPath: NSTemporaryDirectory()) } }
extension ProcessInfo { public var isLowPowerModeEnabled: Bool {false} }
public final class URLCache: @unchecked Sendable { public static let shared=URLCache(); public func removeAllCachedResponses(){} }
public protocol CustomLocalizedStringResourceConvertible { var localizedStringResource: LocalizedStringResource {get} }
public func CFGetTypeID(_ n: NSNumber) -> UInt {CFNumberIsBool(n) ? 1:0}
func CFNumberIsBool(_ n: NSNumber) -> Bool {String(cString:n.objCType)=="c"}
public func CFBooleanGetTypeID() -> UInt {1}
