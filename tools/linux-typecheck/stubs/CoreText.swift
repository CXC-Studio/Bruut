@_exported import UIKit
public class CTFont {}; public class CTRun {}; public class CTLine {}
public let kCTFontAttributeName="f", kCTKernAttributeName="k"
public struct CFRange { public init(location: Int, length: Int){} }
public func CTFontCreateWithName(_ n: String, _ s: CGFloat, _ m: UnsafePointer<CGAffineTransform>?) -> CTFont {CTFont()}
public func CTLineCreateWithAttributedString(_ a: NSAttributedString) -> CTLine {CTLine()}
public func CTLineGetGlyphRuns(_ l: CTLine) -> Any {[CTRun]()}
public func CTRunGetGlyphCount(_ r: CTRun) -> Int {0}
public func CTRunGetAttributes(_ r: CTRun) -> NSDictionary {NSDictionary()}
public func CTRunGetGlyphs(_ r: CTRun, _ g: CFRange, _ b: UnsafeMutablePointer<UInt16>){}
public func CTRunGetPositions(_ r: CTRun, _ g: CFRange, _ b: UnsafeMutablePointer<CGPoint>){}
public func CTFontCreatePathForGlyph(_ f: CTFont, _ g: UInt16, _ m: UnsafePointer<CGAffineTransform>?) -> CGPath? {nil}
