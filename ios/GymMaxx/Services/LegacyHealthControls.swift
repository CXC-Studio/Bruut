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
        VStack(alignment: .leading, spacing: 10) {
            Text("Step goals and earlier health data").font(.headline)
            Text("The JSON export includes saved step goals, earlier rest credits and any sleep values saved with workouts. Earlier lab files are included as Base64 data. Choose a private location. Files may sync outside this phone.")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Export private archive") {
                do {
                    status = ""
                    document = HistoryDocument(data: try LegacyHealthArchive().snapshot())
                    exporting = true
                } catch {
                    status = "Couldn’t read the full archive. Unlock your phone and try again."
                }
            }
            .accessibilityIdentifier("archiveHealthExport")
            .frame(minHeight: 44)
            Button("Erase earlier lab files", role: .destructive) { confirm = true }
                .accessibilityIdentifier("archiveHealthErase")
                .frame(minHeight: 44)
            Text("Use Erase all data to remove workout history and step goals too. Manage Apple Health separately.")
                .font(.footnote).foregroundStyle(.secondary)
            if !status.isEmpty { Text(status).font(.footnote) }
        }
        .buttonStyle(.borderless)
        .padding(14)
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "Bruut private archive") { result in
            document = nil
            switch result {
            case .success: status = "Archive exported."
            case .failure: status = "Export didn’t finish."
            }
        }
        .onChange(of: exporting) { _, active in if !active { document = nil } }
        .confirmationDialog("Permanently erase earlier lab files on this phone?", isPresented: $confirm,
                            titleVisibility: .visible) {
            Button("Erase files", role: .destructive) {
                guard ExternalAccess.adultConfirmed, !Motion.uiTesting else { return }
                status = LegacyHealthArchive().eraseAll() ? "No local lab files remain." : "Erase incomplete. Unlock your phone and try again."
            }
        } message: {
            Text("This cannot be undone. Earlier exports and backups may remain.")
        }
    }
}
