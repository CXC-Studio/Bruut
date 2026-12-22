import SwiftUI
import UniformTypeIdentifiers

private nonisolated struct HistoryDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// A deliberate local export, without a persistent staging file or a preview
/// of the private contents. The user chooses the destination in Files.
struct LegacyHealthControls: View {
    @State private var document: HistoryDocument?
    @State private var exporting = false
    @State private var confirm = false
    @State private var status = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Older health data")
            PrfActionRow(glyph: .export, title: "Export health archive", sub: "Step goals, rest credits, older sleep", value: "JSON",
                         id: "archiveHealthExport") {
                do {
                    status = ""
                    document = HistoryDocument(data: try LegacyHealthArchive().snapshot())
                    exporting = true
                } catch {
                    status = "Couldn’t read the full archive. Unlock your phone and try again."
                }
            }
            PrfRedRow(glyph: .trash, title: "Erase older health files", last: true, id: "archiveHealthErase") { confirm = true }
            if !status.isEmpty { PrfNote(text: status, color: BruutColor.text) }
            PrfNote(text: "Save the archive somewhere private: files you save may sync outside this phone. Erasing here keeps your workouts, step goals and Apple Health.")
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "Bruut private archive") { result in
            document = nil
            switch result {
            case .success: status = "Archive exported."
            case .failure: status = "Export didn’t finish."
            }
        }
        .onChange(of: exporting) { _, active in if !active { document = nil } }
        .confirmationDialog("Permanently erase older health files on this phone?", isPresented: $confirm,
                            titleVisibility: .visible) {
            Button("Erase files", role: .destructive) {
                guard ExternalAccess.featuresOn, !Motion.uiTesting else { return }
                status = LegacyHealthArchive().eraseAll() ? "No older health files remain." : "Erase incomplete. Unlock your phone and try again."
            }
        } message: {
            Text("This cannot be undone. Earlier exports and backups may remain.")
        }
    }
}
