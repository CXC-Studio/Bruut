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

/// One device-motion reading: gravity in device axes (x right, y up, z out
/// of the screen) in g, how hard the phone is being moved on top of
/// gravity (the user-acceleration magnitude, in g), and the sensor's clock.
nonisolated struct MotionSample: Equatable, Sendable {
    var gravity: SIMD3<Double>
    var shake: Double
    var timestamp: TimeInterval
}

/// How far the gold plate leans with the phone, in degrees: `yaw` turns it
/// about its vertical axis (the phone rolled left or right), `pitch` about
/// its horizontal axis (the phone tipped toward or away from you). Rounded
/// to a tenth of a degree, so a phone held still stops redrawing it.
nonisolated struct PlateLean: Equatable, Sendable {
    var yaw: Double
    var pitch: Double

    /// The most it leans either way: a few degrees, an object in the hand,
    /// never a spinning card.
    static let maxDegrees = 6.0
    static let rest = PlateLean(yaw: 0, pitch: 0)

    init(yaw: Double, pitch: Double) {
        let m = Self.maxDegrees
        func tidy(_ v: Double) -> Double {
            guard v.isFinite else { return 0 }
            return (min(m, max(-m, v)) * 10).rounded() / 10
        }
        self.yaw = tidy(yaw)
        self.pitch = tidy(pitch)
    }

    /// Where the specular light crosses the plate, as a share of its width
    /// and height from the top-left (0.5, 0.5 is the middle). The light is
    /// fixed in the room, so it slides the other way to the lean: at rest
    /// it sits up and to the left, where the render's own light comes from.
    var highlight: (x: Double, y: Double) {
        let m = Self.maxDegrees
        return (0.38 - yaw / m * 0.3, 0.32 + pitch / m * 0.22)
    }
}

/// Turns gravity readings into the plate's lean. The pose the phone is in
/// when the plate first shows is face-on, and that baseline slowly follows
/// a new grip (about four seconds), so the plate always comes back to rest
/// facing you. Readings are smoothed like the water's (`GravityFilter`).
/// Pure numbers, for the tests: `TiltPlate` feeds it.
nonisolated struct PlateLeanTracker: Sendable {
    /// Degrees of lean per g of change: a 14 degree turn of the phone
    /// (about 0.25 g) reaches the full lean.
    var gain = 24.0
    /// Seconds for the smoothing to cover about 63% of a step.
    var smoothing = 0.08
    /// Seconds for the face-on pose to catch up with a new grip.
    var recenter = 4.0
    private(set) var smoothed: SIMD3<Double>?
    private(set) var baseline: SIMD3<Double>?

    /// Takes a reading `dt` seconds after the last and gives the lean.
    /// The first reading is the baseline, so it leans nowhere. Gaps over a
    /// tenth of a second count as a tenth.
    mutating func update(gravity g: SIMD3<Double>, dt: Double) -> PlateLean {
        guard g.x.isFinite, g.y.isFinite, g.z.isFinite else { return lean }
        guard let s = smoothed, let b = baseline else {
            smoothed = g
            baseline = g
            return .rest
        }
        let step = min(0.1, max(0, dt))
        let a = 1 - exp(-step / max(0.001, smoothing))
        let next = s + (g - s) * a
        let r = 1 - exp(-step / max(0.001, recenter))
        smoothed = next
        baseline = b + (next - b) * r
        return lean
    }

    /// The lean for the readings so far.
    var lean: PlateLean {
        guard let s = smoothed, let b = baseline else { return .rest }
        let d = s - b
        // Roll the phone right (x grows) and the plate turns with it;
        // tip its top away (z grows) and the plate's top tips away too.
        return PlateLean(yaw: d.x * gain, pitch: -d.z * gain)
    }

    mutating func reset() {
        smoothed = nil
        baseline = nil
    }
}

/// A deliberate shake, from the user-acceleration magnitude: two hard
/// jolts (over `threshold` g) within `window` seconds. It fires once, then
/// rests for `cooldown` seconds, so one shake spins the plate once and a
/// walk or a set put down on the bench never does. Pure numbers.
nonisolated struct ShakeDetector: Sendable {
    var threshold = 1.3
    var window = 0.6
    var cooldown = 1.5
    private var above = false
    private var lastJolt: Double?
    private var lastFired: Double?

    /// Takes a reading at time `t` (seconds, any clock that only goes
    /// forward). True on the reading that completes a shake.
    mutating func add(_ magnitude: Double, at t: Double) -> Bool {
        guard magnitude.isFinite, t.isFinite else { return false }
        let over = magnitude >= threshold
        defer { above = over }
        // Count each jolt once, as it crosses the threshold.
        guard over, !above else { return false }
        if let fired = lastFired, t - fired < cooldown { return false }
        if let jolt = lastJolt, t - jolt <= window, t >= jolt {
            lastJolt = nil
            lastFired = t
            return true
        }
        lastJolt = t
        return false
    }
}

/// The app's one CMMotionManager for the water bottle and the gold record
/// plate (`TiltPlate`), used in pull mode from the main actor: no handler
/// closures, so nothing crosses an isolation boundary. Device motion
/// (gravity) needs no permission prompt and no Info.plist key; only the
/// motion-activity APIs (steps, activity type) do.
///
/// Reference counted: the sensor runs only while some visible bottle or
/// plate wants it, and stops the moment the last one leaves the screen or the app goes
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

    /// The latest raw reading for the gold plate (`PlateLeanTracker` and
    /// `ShakeDetector` smooth and read it themselves), or nil before the
    /// first sample. Doesn't touch the water's filter.
    func sample() -> MotionSample? {
        guard users > 0, let motion = manager.deviceMotion else { return nil }
        let g = motion.gravity
        let a = motion.userAcceleration
        return MotionSample(gravity: SIMD3(g.x, g.y, g.z),
                            shake: (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot(),
                            timestamp: motion.timestamp)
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
