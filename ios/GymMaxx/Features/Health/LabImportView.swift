import PhotosUI
import UniformTypeIdentifiers
import SwiftUI

/// Add a lab panel from a PDF, a photo of a paper report, or by hand.
/// Reading happens on the phone, and nothing is saved until you check it.
struct LabImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step = .sources
    @State private var readings: [LabReading] = []
    @State private var source = ""
    @State private var picksPDF = false
    @State private var photo: PhotosPickerItem?
    @State private var fixing: LabReading?
    @State private var showsHealthNote = false

    private let reader: any LabReportReader = OnDeviceLabReader()

    enum Step { case sources, reading, review }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g6) {
                    switch step {
                    case .sources: sources
                    case .reading: reading
                    case .review: review
                    }
                }
                .sprintScreen()
                .padding(.bottom, 110)
            }
            .scrollIndicators(.hidden)
            .background(Sprint.bg)
            .navigationTitle(step == .review ? "Check results" : "Add labs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if step == .review && !readings.isEmpty {
                    Button("Save \(readings.count) markers") {
                        LabStore.shared.save(readings, source: source)
                        dismiss()
                    }
                    .buttonStyle(.sprint())
                    .padding(.horizontal, Space.g3)
                    .padding(.bottom, Space.g2)
                    .accessibilityIdentifier("saveLabs")
                }
            }
            .fileImporter(isPresented: $picksPDF, allowedContentTypes: [.pdf]) { result in
                guard case .success(let url) = result else { return }
                readPDF(url)
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                readPhoto(item)
            }
            .sheet(item: $fixing) { r in
                FixReadingSheet(reading: r) { fixed in
                    if let i = readings.firstIndex(where: { $0.id == fixed.id }) { readings[i] = fixed }
                } onRemove: {
                    readings.removeAll { $0.id == r.id }
                }
                .presentationDetents([.medium])
            }
            .alert("Apple Health records", isPresented: $showsHealthNote) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("This needs the Health Records capability turned on for Bruut first. Until then, add a PDF or a photo.")
            }
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: Space.g6) {
            Text("Every marker gets its range, its trend and a word for what it means.").tSub()
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("Fastest, and exact").tCap()
                Text("Apple Health records").tTitle()
                Text("If your clinic or lab connects to Apple Health, results come in on their own with units and ranges.").tSub()
                Button("Connect Apple Health") { showsHealthNote = true }.buttonStyle(.sprint())
            }
            .panel()
            VStack(alignment: .leading, spacing: Space.g1) {
                Text("Or add a report").tCap()
                Button { picksPDF = true } label: { sourceRow("doc.text", "Upload a PDF", "The file your lab sent you", divider: true) }
                    .pressFeel()
                PhotosPicker(selection: $photo, matching: .images) {
                    sourceRow("camera", "Photo of a paper report", "Flat, well lit, a page at a time", divider: Motion.uiTesting)
                }
                .pressFeel()
                // The sample report could be saved as your own labs, so
                // only UI tests (-uiTesting) offer it.
                if Motion.uiTesting {
                    Button { useSample() } label: { sourceRow("list.bullet.rectangle", "Try a sample report", "See how checking works", divider: false) }
                        .pressFeel()
                        .accessibilityIdentifier("sampleLabs")
                }
            }
            Text("Read only, and read on your phone. You check every value before it's saved.").tCap()
        }
    }

    private func sourceRow(_ icon: String, _ title: String, _ sub: String, divider: Bool) -> some View {
        Row(divider: divider) {
            HStack(spacing: Space.g3) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(Sprint.muted).frame(width: 28)
                TitleSub(title: title, sub: sub)
            }
        } trailing: {
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
        }
    }

    private var reading: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            Text(source).tTitle()
            ProgressView().tint(Sprint.coral)
            Text("Looking for names, values, units and the ranges printed beside them.").tSub()
        }
        .panel()
    }

    @ViewBuilder private var review: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(source).tL()
            Text("Tap a value to fix it. Nothing is saved until you tap Save.").tSub()
        }
        if readings.isEmpty {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("No markers found").tTitle()
                Text("Try a clearer photo, one page at a time, or a PDF from your lab.").tSub()
                Button("Try again") { step = .sources }.buttonStyle(.sprint(.secondary, .medium))
            }
            .panel()
        } else {
            VStack(alignment: .leading, spacing: Space.g1) {
                Text("Read from the report · \(readings.count)").tCap()
                ForEach(Array(readings.enumerated()), id: \.element.id) { i, r in
                    Button { fixing = r } label: {
                        Row(divider: i < readings.count - 1) {
                            TitleSub(title: r.name, sub: r.range.map { "Report range \($0)" } ?? "No range on report")
                        } trailing: {
                            HStack(alignment: .firstTextBaseline, spacing: 3) { Text(r.display).nM(); UnitText(r.unit) }
                        }
                    }
                    .pressFeel()
                    .accessibilityIdentifier("reading-\(i)")
                }
            }
        }
    }

    private func readPDF(_ url: URL) {
        source = url.deletingPathExtension().lastPathComponent
        step = .reading
        Task {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let found = (try? await reader.read(pdf: url)) ?? []
            finish(found)
        }
    }

    private func readPhoto(_ item: PhotosPickerItem) {
        source = "Photo of a report"
        step = .reading
        Task {
            var found: [LabReading] = []
            if let data = try? await item.loadTransferable(type: Data.self), let ui = UIImage(data: data) {
                found = (try? await reader.read(image: ui)) ?? []
            }
            finish(found)
        }
    }

    private func useSample() {
        source = "Sample report, Mar 18"
        finish(LabParser.parse(LabSample.text))
    }

    private func finish(_ found: [LabReading]) {
        Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
            readings = found
            step = .review
        }
    }
}

/// Fix one value the reader got wrong, or drop it.
private struct FixReadingSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var reading: LabReading
    var onSave: (LabReading) -> Void
    var onRemove: () -> Void
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            TitleSub(title: reading.name, sub: "On the report: \(reading.display) \(reading.unit)")
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                TextField(reading.display, text: $text)
                    .keyboardType(.decimalPad)
                    .font(.numeral(56))
                    .accessibilityIdentifier("fixValue")
                UnitText(reading.unit)
            }
            HStack(spacing: Space.g2) {
                Button("Remove") { onRemove(); dismiss() }.buttonStyle(.sprint(.secondary, .large))
                    .frame(width: 120)
                Button("Save fix") {
                    if let v = Double(text.replacingOccurrences(of: ",", with: ".")) { reading.value = v }
                    onSave(reading)
                    dismiss()
                }
                .buttonStyle(.sprint())
            }
        }
        .padding(Space.g4)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Sprint.bg)
        .onAppear { text = reading.display }
    }
}
