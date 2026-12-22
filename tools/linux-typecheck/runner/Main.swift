import Testing
import UIKit

@main struct Runner {
    static func main() async { await Testing.__swiftPMEntryPoint() as Never }
}

// A few tests draw with this; the UIKit stand-in has no drawing.
extension UIColor {
    func setFill() {}
}
