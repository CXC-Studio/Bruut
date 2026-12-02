import Foundation
import Observation
import PDFKit
import UIKit
import Vision

/// One value read off a lab report, before you confirm it.
struct LabReading: Identifiable, Hashable {
    var id = UUID()
    /// The name as printed.
    var printed: String
    /// Our marker id when we recognise the name, like "ldl".
    var markerID: String?
    var value: Double
    var unit: String
    var range: String?

    var known: Bool { markerID != nil }
    var name: String { LabParser.names[markerID ?? ""] ?? printed }
    var display: String { value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(value) }
}

/// Reads a report into readings. Everything here runs on the phone:
/// PDFKit for text PDFs, Vision for photos and scanned pages.
protocol LabReportReader {
    func read(pdf url: URL) async throws -> [LabReading]
    func read(image: UIImage) async throws -> [LabReading]
}

struct OnDeviceLabReader: LabReportReader {
    func read(pdf url: URL) async throws -> [LabReading] {
        guard let doc = PDFDocument(url: url) else { return [] }
        let text = doc.string ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).count > 40 {
            return LabParser.parse(text)
        }
        // A scanned PDF has no text layer: read each page as an image.
        var lines: [String] = []
        for i in 0..<min(doc.pageCount, 6) {
            guard let page = doc.page(at: i) else { continue }
            let box = page.bounds(for: .mediaBox)
            let image = page.thumbnail(of: CGSize(width: box.width * 2, height: box.height * 2), for: .mediaBox)
            lines += try await recognise(image)
        }
        return LabParser.parse(lines.joined(separator: "\n"))
    }

    func read(image: UIImage) async throws -> [LabReading] {
        LabParser.parse(try await recognise(image).joined(separator: "\n"))
    }

    private func recognise(_ image: UIImage) async throws -> [String] {
        guard let cg = image.cgImage else { return [] }
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        let found = try await request.perform(on: cg)
        return found.compactMap { $0.topCandidates(1).first?.string }
    }
}

/// Finds known markers in report text: the name, then the first number,
/// a unit and a printed range if there is one.
enum LabParser {
    static let names: [String: String] = [
        "tes": "Testosterone", "ftes": "Free testosterone", "vd": "Vitamin D", "ldl": "LDL",
        "hdl": "HDL", "a1c": "HbA1c", "fer": "Ferritin", "tg": "Triglycerides", "glu": "Glucose",
    ]

    /// Lower-cased names as labs print them, longest first so "free
    /// testosterone" wins over "testosterone".
    private static let aliases: [(String, String)] = [
        ("free testosterone", "ftes"), ("testosterone, free", "ftes"), ("free t", "ftes"),
        ("testosterone, total", "tes"), ("total testosterone", "tes"), ("testosterone", "tes"),
        ("vitamin d, 25-hydroxy", "vd"), ("25-hydroxy", "vd"), ("vitamin d", "vd"),
        ("ldl cholesterol", "ldl"), ("ldl-c", "ldl"), ("ldl", "ldl"),
        ("hdl cholesterol", "hdl"), ("hdl", "hdl"),
        ("hemoglobin a1c", "a1c"), ("hba1c", "a1c"), ("a1c", "a1c"),
        ("ferritin", "fer"), ("triglycerides", "tg"), ("glucose", "glu"),
    ]

    static func parse(_ text: String) -> [LabReading] {
        var out: [LabReading] = []
        var seen: Set<String> = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let lower = line.lowercased()
            guard let (alias, id) = aliases.first(where: { lower.contains($0.0) }), !seen.contains(id) else { continue }
            guard let hit = line.range(of: alias, options: .caseInsensitive) else { continue }
            let rest = String(line[hit.upperBound...])
            guard let reading = reading(in: rest, printed: String(line.prefix(40)), id: id) else { continue }
            seen.insert(id)
            out.append(reading)
        }
        return out
    }

    private static func reading(in rest: String, printed: String, id: String) -> LabReading? {
        let number = /([0-9]+(?:\.[0-9]+)?)/
        guard let first = rest.firstMatch(of: number), let value = Double(first.1) else { return nil }
        let after = rest[first.range.upperBound...]
        let unit = after.firstMatch(of: /\s*(ng\/dL|ng\/mL|pg\/mL|mg\/dL|mmol\/L|nmol\/L|µg\/L|ug\/L|%)/).map { String($0.1) } ?? ""
        var range: String?
        if let r = after.firstMatch(of: /([0-9]+(?:\.[0-9]+)?)\s*-\s*([0-9]+(?:\.[0-9]+)?)/) {
            range = "\(r.1) to \(r.2)"
        } else if let r = after.firstMatch(of: /<\s*=?\s*([0-9]+(?:\.[0-9]+)?)/) {
            range = "under \(r.1)"
        } else if let r = after.firstMatch(of: />\s*=?\s*([0-9]+(?:\.[0-9]+)?)/) {
            range = "over \(r.1)"
        }
        return LabReading(printed: printed, markerID: id, value: value, unit: unit, range: range)
    }
}

/// Saved panels, kept in a protected file in the app's own folder on the
/// phone. The file and its folder are left out of iCloud and computer backups.
@Observable
final class LabStore {
    nonisolated struct Panel: Codable, Identifiable {
        var id = UUID()
        var source: String
        var added: Date
        var readings: [Saved]
    }
    nonisolated struct Saved: Codable, Hashable {
        var markerID: String?
        var name: String
        var value: Double
        var unit: String
        var range: String?
    }

    static let shared = LabStore()
    private(set) var panels: [Panel] = []

    /// Labs get their own folder so it can be left out of backups.
    private static var folder: URL {
        URL.applicationSupportDirectory.appending(path: "Labs", directoryHint: .isDirectory)
    }

    private var url: URL {
        Self.folder.appending(path: "labs.json")
    }

    /// Where earlier builds kept the file, straight in Application Support.
    private var legacyURL: URL {
        URL.applicationSupportDirectory.appending(path: "labs.json")
    }

    init() {
        guard !Motion.uiTesting else { return }
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode([Panel].self, from: data) {
            panels = saved
        } else if let data = try? Data(contentsOf: legacyURL), let saved = try? JSONDecoder().decode([Panel].self, from: data) {
            // Move an earlier build's file into the excluded folder.
            panels = saved
            if write() { try? FileManager.default.removeItem(at: legacyURL) }
        }
    }

    func save(_ readings: [LabReading], source: String) {
        let panel = Panel(source: source, added: .now, readings: readings.map {
            Saved(markerID: $0.markerID, name: $0.name, value: $0.value, unit: $0.unit, range: $0.range)
        })
        panels.insert(panel, at: 0)
        guard !Motion.uiTesting else { return }
        write()
    }

    /// Removes one panel you added.
    func delete(_ id: UUID) {
        panels.removeAll { $0.id == id }
        guard !Motion.uiTesting else { return }
        write()
    }

    /// Erase all data: the panels in memory and every lab file on disk.
    func eraseAll() {
        panels = []
        let fm = FileManager.default
        try? fm.removeItem(at: url)
        try? fm.removeItem(at: Self.folder)
        try? fm.removeItem(at: legacyURL)
    }

    /// Writes the panels with full file protection, then marks the folder and
    /// the file as excluded from backup. An atomic write replaces the file, so
    /// the file is marked again after every write.
    @discardableResult
    private func write() -> Bool {
        let fm = FileManager.default
        var folder = Self.folder
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            Self.excludeFromBackup(&folder)
            let data = try JSONEncoder().encode(panels)
            var file = url
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            Self.excludeFromBackup(&file)
            return true
        } catch {
            return false
        }
    }

    private static func excludeFromBackup(_ url: inout URL) {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }
}

/// Sample text so the import flow can be shown without a real report.
enum LabSample {
    static let text = """
    Quest Diagnostics   Collected 03/18/2026
    Testosterone, Total, MS   742 ng/dL   264-916
    Testosterone, Free (calc)   98 pg/mL   47-244
    Vitamin D, 25-Hydroxy   58 ng/mL   30-100
    LDL-Cholesterol   118 mg/dL (calc)   <100
    HDL Cholesterol   62 mg/dL   >40
    Hemoglobin A1c   5.2 %   <5.7
    Ferritin   42 ng/mL   50-400
    """
}
