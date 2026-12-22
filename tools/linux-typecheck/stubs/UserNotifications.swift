@_exported import Foundation
public struct UNNotificationSoundName: Sendable { public init(_ s: String){} }
public class UNNotificationSound: NSObject, @unchecked Sendable { public static let `default`=UNNotificationSound(); public override init(){}; public init(named: UNNotificationSoundName){} }
public enum UNNotificationInterruptionLevel: Sendable { case passive, active, timeSensitive, critical }
public class UNNotificationContent: NSObject, @unchecked Sendable { public var userInfo: [AnyHashable: Any]=[:] }
public class UNMutableNotificationContent: UNNotificationContent, @unchecked Sendable { public var title="", subtitle="", body="", threadIdentifier="", categoryIdentifier=""; public var sound: UNNotificationSound?; public var interruptionLevel: UNNotificationInterruptionLevel = .active; public var badge: NSNumber? }
public class UNNotificationTrigger: NSObject, @unchecked Sendable {}
public class UNTimeIntervalNotificationTrigger: UNNotificationTrigger, @unchecked Sendable { public init(timeInterval: TimeInterval, repeats: Bool){} }
public class UNCalendarNotificationTrigger: UNNotificationTrigger, @unchecked Sendable { public init(dateMatching: DateComponents, repeats: Bool){} }
public class UNNotificationRequest: NSObject, @unchecked Sendable { public init(identifier: String, content: UNNotificationContent, trigger: UNNotificationTrigger?){}; public var identifier: String {""}; public var content: UNNotificationContent {UNNotificationContent()} }
public class UNNotification: NSObject, @unchecked Sendable { public var request: UNNotificationRequest { fatalError() }; public var date: Date {Date()} }
public class UNNotificationResponse: NSObject, @unchecked Sendable { public var notification: UNNotification {UNNotification()}; public var actionIdentifier: String {""} }
public struct UNAuthorizationOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt){self.rawValue=rawValue}; public static let alert=Self(rawValue:1), sound=Self(rawValue:2), badge=Self(rawValue:4) }
public struct UNNotificationPresentationOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt){self.rawValue=rawValue}; public static let banner=Self(rawValue:1), sound=Self(rawValue:2), list=Self(rawValue:4) }
public enum UNAuthorizationStatus: Int, Sendable { case notDetermined, denied, authorized, provisional, ephemeral }
public class UNNotificationSettings: NSObject, @unchecked Sendable { public var authorizationStatus: UNAuthorizationStatus {.notDetermined} }
public protocol UNUserNotificationCenterDelegate: NSObjectProtocol {}
public class UNUserNotificationCenter: NSObject, @unchecked Sendable { public static func current() -> UNUserNotificationCenter {UNUserNotificationCenter()}; public weak var delegate: (any UNUserNotificationCenterDelegate)?; public func add(_ r: UNNotificationRequest) async throws {}; public func requestAuthorization(options: UNAuthorizationOptions = []) async throws -> Bool {false}; public func notificationSettings() async -> UNNotificationSettings {UNNotificationSettings()}; public func removePendingNotificationRequests(withIdentifiers: [String]){}; public func removeDeliveredNotifications(withIdentifiers: [String]){}; public func removeAllDeliveredNotifications(){}; public func removeAllPendingNotificationRequests(){}; public func pendingNotificationRequests() async -> [UNNotificationRequest] {[]} }
