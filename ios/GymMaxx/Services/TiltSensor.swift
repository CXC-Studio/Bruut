import CoreMotion
import Foundation

/// Smooths gravity readings with a one-pole low-pass filter, so sensor
/// jitter never shows as a trembling water surface. Pure numbers, for the
/// tests: `TiltSensor` feeds it.
nonisolated struct GravityFilter: Sendable {
    /// Seconds for the output to cover about 63% of a step change.
    var timeConstant: Double = 0.08
    private(set) var x: Double = 0
    private(set) var y: Double = 0
    private(set) var hasValue = false

    /// Takes a reading `dt` seconds after the last one. The first reading
    /// passes straight through; gaps over a tenth of a second count as a
    /// tenth, so a stall never lets one jump through unfiltered.
    mutating func add(x newX: Double, y newY: Double, dt: Double) {
        guard newX.isFinite, newY.isFinite else { return }
        guard hasValue else {
            x = newX
            y = newY
            hasValue = true
            return
        }
        let step = min(0.1, max(0, dt))
        let a = 1 - exp(-step / max(0.001, timeConstant))
        x += (newX - x) * a
        y += (newY - y) * a
    }

    mutating func reset() {
        x = 0
        y = 0
        hasValue = false
    }
}

/// The app's one CMMotionManager for the water bottle, used in pull mode
/// from the main actor: no handler closures, so nothing crosses an
/// isolation boundary. Device motion (gravity) needs no permission prompt
/// and no Info.plist key; only the motion-activity APIs (steps, activity
/// type) do.
///
/// Reference counted: the sensor runs only while some visible bottle wants
/// it, and stops the moment the last one leaves the screen or the app goes
/// inactive. At most 60 samples a second.
final class TiltSensor {
    static let shared = TiltSensor()

    /// Highest and resting sample rates, per second.
    static let fastRate = 60.0
    static let slowRate = 30.0

    private let manager = CMMotionManager()
    private var users = 0
    private var filter = GravityFilter()
    private var lastTimestamp: TimeInterval?
    private var rate = 60.0

    /// False in the Simulator and on devices without a gyro.
    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    /// Starts updates if this is the first user. False when the device has
    /// no motion sensors, and then nothing was started.
    func start() -> Bool {
        guard manager.isDeviceMotionAvailable else { return false }
        users += 1
        if users == 1 {
            filter.reset()
            lastTimestamp = nil
            rate = Self.fastRate
            manager.deviceMotionUpdateInterval = 1 / rate
            manager.startDeviceMotionUpdates()
        }
        return true
    }

    /// Stops updates when the last user leaves.
    func stop() {
        guard users > 0 else { return }
        users -= 1
        if users == 0 {
            manager.stopDeviceMotionUpdates()
            filter.reset()
            lastTimestamp = nil
        }
    }

    /// Asks for `fastRate` while the water moves and `slowRate` while it
    /// rests, to spend less power on a phone held still.
    func prefer(fast: Bool) {
        let wanted = fast ? Self.fastRate : Self.slowRate
        guard users > 0, wanted != rate else { return }
        rate = wanted
        manager.deviceMotionUpdateInterval = 1 / wanted
    }

    /// Latest low-passed gravity in device axes (x right, y up), in g, or
    /// nil before the first sample.
    func gravity() -> (x: Double, y: Double)? {
        guard users > 0, let motion = manager.deviceMotion else { return nil }
        let t = motion.timestamp
        if t != lastTimestamp {
            let dt = lastTimestamp.map { t - $0 } ?? 0
            lastTimestamp = t
            filter.add(x: motion.gravity.x, y: motion.gravity.y, dt: dt)
        }
        guard filter.hasValue else { return nil }
        return (filter.x, filter.y)
    }
}
