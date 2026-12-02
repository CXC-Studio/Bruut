import UIKit

/// The rest strip's adjustments, told apart by feel: +15 s is a light,
/// crisp tick, −15 s a duller one. Skip keeps `Feel.skip()` (soft) and the
/// end of rest keeps `Feel.restEnd()`, so nothing rings twice. Follows the
/// Haptics setting, and stays quiet under UI tests.
extension Feel {
    private static let restUpTick = UIImpactFeedbackGenerator(style: .rigid)
    private static let restDownTick = UIImpactFeedbackGenerator(style: .light)

    static func restNudge(up: Bool) {
        guard hapticsOn, !Motion.uiTesting else { return }
        let generator = up ? restUpTick : restDownTick
        generator.impactOccurred(intensity: up ? 0.55 : 0.5)
        generator.prepare()
    }
}
