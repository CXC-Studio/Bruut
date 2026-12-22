@_exported import SwiftUI
public struct PHPickerFilter: Sendable { public static let images=Self() }
public struct PhotosPickerItem: Equatable, Hashable, Sendable { public func loadTransferable<T: Transferable>(type: T.Type) async throws -> T? {nil} }
public struct PhotosPicker<L: View>: View { public init(selection: Binding<PhotosPickerItem?>, matching: PHPickerFilter? = nil, preferredItemEncoding: Int = 0, @ViewBuilder label: () -> L){}; public var body: Never {fatalError()} }
extension View { nonisolated public func photosPicker(isPresented: Binding<Bool>, selection: Binding<PhotosPickerItem?>, matching: PHPickerFilter? = nil) -> some View {self} }
