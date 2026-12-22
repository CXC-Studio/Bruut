@_exported import UIKit
public struct CMAcceleration: Sendable { public var x: Double {0}; public var y: Double {0}; public var z: Double {0} }
public class CMDeviceMotion: NSObject, @unchecked Sendable { public var timestamp: Double {0}; public var gravity: CMAcceleration {.init()}; public var userAcceleration: CMAcceleration {.init()} }
public class CMMotionManager: NSObject { public var isDeviceMotionAvailable: Bool {false}; public var isDeviceMotionActive: Bool {false}; public var deviceMotionUpdateInterval: Double=0; public var deviceMotion: CMDeviceMotion? {nil}; public func startDeviceMotionUpdates(){}; public func startDeviceMotionUpdates(to: OperationQueue, withHandler: @escaping (CMDeviceMotion?, (any Error)?) -> Void){}; public func stopDeviceMotionUpdates(){} }
