@_exported import UIKit
public struct CHHapticCaps { public var supportsHaptics: Bool {false} }
public struct CHEventType { public static let hapticTransient=Self(), hapticContinuous=Self() }
public struct CHParamID { public static let hapticIntensity=Self(), hapticSharpness=Self(), sustained=Self(), decayTime=Self() }
public struct CHDynID { public static let hapticIntensityControl=Self() }
public class CHHapticEventParameter { public init(parameterID: CHParamID, value: Float){} }
public class CHHapticEvent { public init(eventType: CHEventType, parameters: [CHHapticEventParameter], relativeTime: Double){}; public init(eventType: CHEventType, parameters: [CHHapticEventParameter], relativeTime: Double, duration: Double){} }
public class CHHapticParameterCurve { public class ControlPoint { public init(relativeTime: Double, value: Float){} }; public init(parameterID: CHDynID, controlPoints: [ControlPoint], relativeTime: Double){} }
public class CHHapticPattern { public init(events: [CHHapticEvent], parameterCurves: [CHHapticParameterCurve]) throws {} }
public protocol CHHapticPatternPlayer { func start(atTime: Double) throws }
public let CHHapticTimeImmediate: Double=0
public class CHHapticEngine: @unchecked Sendable { public static func capabilitiesForHardware() -> CHHapticCaps {.init()}; public init() throws {}; public var playsHapticsOnly=true; public var isAutoShutdownEnabled=true; public var resetHandler: () -> Void={}; public var stoppedHandler: (Int) -> Void={_ in}; public func start() throws {}; public func stop(completionHandler: ((( any Error)?) -> Void)?=nil){}; public func makePlayer(with: CHHapticPattern) throws -> any CHHapticPatternPlayer {throw CocoaError(.fileNoSuchFile)} }
