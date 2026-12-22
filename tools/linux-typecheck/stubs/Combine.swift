@_exported import Foundation
public protocol Publisher<Output, Failure> { associatedtype Output; associatedtype Failure: Error }
public protocol ObservableObject: AnyObject {}
public class AnyCancellable { public init(_ f: @escaping () -> Void){}; public func cancel(){}; public func store(in s: inout Set<AnyCancellable>){} }
extension AnyCancellable: Hashable { public static func ==(l: AnyCancellable, r: AnyCancellable) -> Bool {l===r}; public func hash(into h: inout Hasher){h.combine(ObjectIdentifier(self))} }
extension NotificationCenter { public struct NCPublisher: Publisher { public typealias Output=Notification; public typealias Failure=Never }; public func publisher(for n: Notification.Name, object: AnyObject? = nil) -> NCPublisher {.init()} }
extension Publisher { public func receive<S>(on: S) -> Self {self}; public func sink(receiveValue: @escaping (Output) -> Void) -> AnyCancellable {AnyCancellable{}} }
extension Timer { public struct TPub: Publisher { public typealias Output=Date; public typealias Failure=Never; public func autoconnect() -> TPub {self} }; public static func publish(every: TimeInterval, on: RunLoop, in: RunLoop.Mode) -> TPub {.init()} }
