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
/// Nothing shows unless this phone holds older data.
struct LegacyHealthControls: View {
    @State private var document: HistoryDocument?
    @State private var exporting = false
    @State private var confirm = false
    @State private var status = ""
    /// Read as the page opens, and kept until it closes, so the line that
    /// says what an erase did isn't taken away with the rows.
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if shown { rows }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { if !shown { shown = LegacyHealthArchive().isWorthShowing } }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Older health data")
            PrfActionRow(glyph: .export, title: "Save a copy", sub: "Sleep, step goals and rest days",
                         id: "archiveHealthExport") {
                do {
                    status = ""
                    document = HistoryDocument(data: try LegacyHealthArchive().snapshot())
                    exporting = true
                } catch {
                    status = "Couldn’t read all of it. Unlock your phone and try again."
                }
            }
            PrfRedRow(glyph: .trash, title: "Erase older health files", last: true, id: "archiveHealthErase") { confirm = true }
            if !status.isEmpty { PrfNote(text: status, color: BruutColor.text) }
            PrfNote(text: "Keep the copy somewhere private: a file saved to iCloud Drive leaves this phone. Erasing doesn’t touch your workouts, step goals or Apple Health.")
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "Bruut private archive") { result in
            document = nil
            switch result {
            case .success: status = "Copy saved."
            case .failure: status = "The copy wasn’t saved."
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
