@_exported import UIKit
public enum PHAuthorizationStatus: Sendable { case notDetermined, authorized, limited, denied, restricted }
public enum PHAccessLevel: Sendable { case addOnly, readWrite }
public class PHPhotoLibrary: NSObject, @unchecked Sendable { public static func shared() -> PHPhotoLibrary {PHPhotoLibrary()}; public static func requestAuthorization(for: PHAccessLevel) async -> PHAuthorizationStatus {.denied}; public static func authorizationStatus(for: PHAccessLevel) -> PHAuthorizationStatus {.denied}; public func performChanges(_ b: @escaping @Sendable () -> Void) async throws {} }
public enum PHAssetResourceType: Sendable { case photo }
public class PHAssetCreationRequest: NSObject { public static func forAsset() -> PHAssetCreationRequest {PHAssetCreationRequest()}; public func addResource(with: PHAssetResourceType, data: Data, options: Int?){} }
