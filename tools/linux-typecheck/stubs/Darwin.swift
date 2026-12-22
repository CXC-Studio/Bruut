@_exported import UIKit
@_exported import Glibc
public typealias u_int=UInt32
public struct kinfo_proc { public struct P { public struct U { public var __p_starttime=timeval() }; public var p_un=U() }; public init(){}; public var kp_proc=P() }
public let CTL_KERN: Int32=1, KERN_PROC: Int32=1, KERN_PROC_PID: Int32=1
public func sysctl(_ a: UnsafeMutablePointer<Int32>, _ n: UInt32, _ i: UnsafeMutableRawPointer?, _ s: UnsafeMutablePointer<Int>?, _ x: UnsafeMutableRawPointer?, _ y: Int) -> Int32 {0}
