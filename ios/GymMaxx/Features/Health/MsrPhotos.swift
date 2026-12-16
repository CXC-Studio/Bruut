import Observation
import SwiftUI
import UIKit

// Progress photos: one a day, beside that day's measurements. They are
// files in the app's own folder on this phone: never uploaded, never
// logged, left out of device backups, and gone with Erase all data.

// MARK: - The store

/// The photos, by day ("2026-12-16"). UI and unit test runs keep them in
/// memory.
@Observable
final class BodyPhotoStore {
    static let shared = BodyPhotoStore(folder: Motion.uiTesting || GymMaxxApp.hostsUnitTests ? nil : BodyPhotoStore.defaultFolder)

    nonisolated static let folderName = "ProgressPhotos"
    /// The longest side kept, in pixels.
    nonisolated static let maxSide = 2048

    static var defaultFolder: URL {
        URL.applicationSupportDirectory.appending(path: folderName, directoryHint: .isDirectory)
    }

    /// Days with a photo, newest first.
    private(set) var days: [String] = []
    /// Bumped on every change, so a replaced photo is read again.
    private(set) var version = 0
    @ObservationIgnored private let folder: URL?
    @ObservationIgnored private var memory: [String: Data] = [:]

    /// `folder` nil keeps everything in memory.
    init(folder: URL?) {
        self.folder = folder
        guard let folder else { return }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        days = names.filter { $0.hasSuffix(".jpg") }.map { String($0.dropLast(4)) }
            .filter { Self.date($0) != nil }.sorted(by: >)
    }

    // MARK: Days

    /// "2026-12-16", whatever the phone's language.
    static func key(_ date: Date, calendar: Calendar = .current) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let c = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, key.count == 10 else { return nil }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    // MARK: Reading

    func has(_ day: String) -> Bool { days.contains(day) }

    func image(_ day: String, maxSide: Int) async -> UIImage? {
        guard let data = data(day) else { return nil }
        return await BodyPhotoReader.image(data, maxSide: maxSide)
    }

    func data(_ day: String) -> Data? {
        guard has(day) else { return nil }
        guard let folder else { return memory[day] }
        return try? Data(contentsOf: Self.file(day, in: folder))
    }

    // MARK: Changing

    /// The photo upright and at most `maxSide` long, as a new JPEG: where
    /// and when it was taken isn't carried over.
    static func prepare(_ image: UIImage) -> (image: UIImage, jpeg: Data)? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let size = ProfilePhotoMath.downscaledSize(pixels, maxSide: CGFloat(maxSide))
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let drawn = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = drawn.jpegData(compressionQuality: 0.85) else { return nil }
        return (drawn, jpeg)
    }

    /// Keeps a day's photo, in place of the one it had.
    func save(_ jpeg: Data, day: String) throws {
        if var folder {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            try jpeg.write(to: Self.file(day, in: folder), options: [.atomic, .completeFileProtection])
        } else {
            memory[day] = jpeg
        }
        if !has(day) { days = (days + [day]).sorted(by: >) }
        version += 1
    }

    func delete(_ day: String) throws {
        guard has(day) else { return }
        if let folder {
            let file = Self.file(day, in: folder)
            if FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) {
                try FileManager.default.removeItem(at: file)
            }
        }
        memory[day] = nil
        days.removeAll { $0 == day }
        version += 1
    }

    /// Erase all data: every photo and the folder.
    func eraseAll() {
        if let folder { try? FileManager.default.removeItem(at: folder) }
        memory = [:]
        days = []
        version += 1
    }

    static func file(_ day: String, in folder: URL) -> URL {
        folder.appending(path: day + ".jpg", directoryHint: .notDirectory)
    }
}

/// Decoding away from the main actor.
nonisolated enum BodyPhotoReader {
    @concurrent static func image(_ data: Data, maxSide: Int) async -> sending UIImage? {
        try? ProfilePhotoCodec.decode(data, maxSide: maxSide)
    }
}

// MARK: - Camera

/// The system camera for one picture.
struct MsrCamera: UIViewControllerRepresentable {
    let onTake: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(onTake: onTake, close: { dismiss() }) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onTake: (UIImage) -> Void
        private let close: () -> Void

        init(onTake: @escaping (UIImage) -> Void, close: @escaping () -> Void) {
            self.onTake = onTake
            self.close = close
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { onTake(image) }
            close()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { close() }
    }
}

// MARK: - On the Measurements page

/// Your photos, newest first. Tap one to see it, or to delete it.
struct MsrPhotoStrip: View {
    let m: BruutMetrics
    @State private var photos = BodyPhotoStore.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: m.gap) {
                ForEach(photos.days, id: \.self) { day in
                    NavigationLink { MsrPhotoPage(day: day) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            MsrPhoto(day: day, maxSide: 400)
                                .frame(width: 84, height: 112)
                                .clipShape(.rect(cornerRadius: 12, style: .continuous))
                            Text(MsrPhotoPage.words(day))
                                .font(BruutFont.text(11, .semibold, type))
                                .foregroundStyle(BruutColor.grey2)
                                .lineLimit(1)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(PrgRowButtonStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Progress photo, \(MsrPhotoPage.words(day))")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("progressPhoto-\(day)")
                }
            }
            .padding(.horizontal, m.gutter)
        }
        .scrollIndicators(.hidden)
    }
}

/// One day's photo filling its frame, read when it is first shown.
struct MsrPhoto: View {
    let day: String
    let maxSide: Int
    var fits = false
    @State private var photos = BodyPhotoStore.shared
    @State private var image: UIImage?

    var body: some View {
        BruutColor.surface
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: fits ? .fit : .fill)
                }
            }
            .clipped()
            .task(id: "\(day) \(photos.version)") { image = await photos.image(day, maxSide: maxSide) }
    }
}

/// One photo, large, with Delete.
struct MsrPhotoPage: View {
    let day: String
    @State private var photos = BodyPhotoStore.shared
    @State private var confirming = false
    @State private var failed = false
    @State private var m = BruutMetrics.phone
    @Environment(\.dismiss) private var dismiss

    static func words(_ day: String) -> String {
        BodyPhotoStore.date(day).map { BodyDates.day($0) } ?? day
    }

    var body: some View {
        PrgPage(title: Self.words(day), identifier: "progressPhotoPage", action: {
            PrgTextAction(title: "Delete", identifier: "deletePhoto") { confirming = true }
        }, content: {
            PrgTitleBlock(label: "Progress photo", title: Self.words(day), m: m)
                .padding(.horizontal, m.gutter)
            if failed {
                PrgNote(text: "The photo couldn’t be deleted", color: BruutColor.redText)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 8)
            }
            MsrPhoto(day: day, maxSide: BodyPhotoStore.maxSide, fits: true)
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 16, style: .continuous))
                .accessibilityElement()
                .accessibilityLabel("Progress photo, \(Self.words(day))")
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 12 : 16)
        })
        .prgMetrics($m)
        .confirmationDialog("Delete this photo?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                do {
                    try photos.delete(day)
                    dismiss()
                } catch {
                    failed = true
                    Feel.error()
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}
