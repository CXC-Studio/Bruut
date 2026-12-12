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
                VStack(alignment: .leading, spacing: Space.boardGap) {
                    switch step {
                    case .sources: sources
                    case .reading: reading
                    case .review: review
                    }
                }
                .sprintScreen()
                .padding(.top, Space.g2)
                .padding(.bottom, 110)
            }
            .scrollIndicators(.hidden)
            .background(Sprint.bg)
            .navigationTitle(step == .review ? "Check results" : "Add labs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if step == .review && !readings.isEmpty {
                    Button("Save \(readings.count) markers") {
                        LabStore.shared.save(readings, source: source)
                        dismiss()
                    }
                    .buttonStyle(.sprint(.primary, .large))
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
                .bruutSheet([.medium])
            }
            .alert("Apple Health records", isPresented: $showsHealthNote) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("This needs the Health Records capability turned on for Bruut first. Until then, add a PDF or a photo.")
            }
        }
        .bruutSheet()
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: Space.boardGap) {
            Text("Every marker keeps its value, its unit and the range your report printed.").tSub()
                .fixedSize(horizontal: false, vertical: true)
            Board("Apple Health") {
                Text("Fastest, and exact").boardTag(14).foregroundStyle(Sprint.muted)
            } content: {
                Text("If your clinic or lab connects to Apple Health, results come in on their own with units and ranges.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.top, Space.g3)
                Button { showsHealthNote = true } label: {
                    QuietButton(title: "Connect Apple Health", icon: "heart.fill")
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g1)
            }
            Board("Or add a report") {
                EmptyView()
            } content: {
                Button { picksPDF = true } label: {
                    BoardRow(icon: "doc.text", title: "Upload a PDF", detail: "The file your lab sent you", chevron: true)
                }
                .pressFeel()
                PhotosPicker(selection: $photo, matching: .images) {
                    BoardRow(icon: "camera", title: "Photo of a paper report", detail: "Flat, well lit, a page at a time",
                             chevron: true, divider: Motion.uiTesting)
                }
                .pressFeel()
                // The sample report could be saved as your own labs, so
                // only UI tests (-uiTesting) offer it.
                if Motion.uiTesting {
                    Button { useSample() } label: {
                        BoardRow(icon: "list.bullet.rectangle", title: "Try a sample report", detail: "See how checking works",
                                 chevron: true, divider: false)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("sampleLabs")
                }
            }
            Text("Read only, and read on your phone. You check every value before it's saved.").tCap()
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var reading: some View {
        Board("Reading") {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text(source).tTitle()
                ProgressView().tint(.white)
                Text("Looking for names, values, units and the ranges printed beside them.").tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
    }

    @ViewBuilder private var review: some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            Text(source)
                .font(.displaySection)
                .textCase(.uppercase)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            Text("Tap a value to fix it. Nothing is saved until you tap Save.").tSub()
        }
        if readings.isEmpty {
            Board("Report") {
                EmptyView()
            } content: {
                EmptyState(systemImage: "doc.text.magnifyingglass", title: "No markers found",
                           message: "Try a clearer photo, one page at a time, or a PDF from your lab.",
                           actionTitle: "Try again", action: { step = .sources })
                    .padding(.horizontal, 14)
            }
        } else {
            Board("Read from the report") {
                Text("\(readings.count) markers").boardTag(14).foregroundStyle(Sprint.muted)
            } content: {
                ForEach(Array(readings.enumerated()), id: \.element.id) { i, r in
                    Button { fixing = r } label: {
                        let band = LabBand.report(r.range, value: r.value)
                        LabMarkerRow(name: r.name, value: r.display, unit: r.unit, band: band,
                                     detail: band == nil ? (r.range.map { "Report range \($0)" } ?? "No range on report") : nil,
                                     chevron: true, divider: i < readings.count - 1)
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

/// Fix one value the reader got wrong, or drop it: a form sheet with
/// Cancel on the left and the primary Save fix at the foot.
private struct FixReadingSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var reading: LabReading
    var onSave: (LabReading) -> Void
    var onRemove: () -> Void
    @State private var text = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Space.g4) {
                Text("On the report: \(reading.display) \(reading.unit)").tSub()
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    TextField(reading.display, text: $text)
                        .keyboardType(.decimalPad)
                        .font(.numeral(56))
                        .accessibilityIdentifier("fixValue")
                    UnitText(reading.unit)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g2)
                .boardCard()
                Button { onRemove(); dismiss() } label: {
                    QuietButton(title: "Remove this marker", icon: "trash")
                }
                .buttonStyle(.plain)
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Sprint.bg)
            .navigationTitle(reading.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("Save fix") {
                    if let v = Double(text.replacingOccurrences(of: ",", with: ".")) { reading.value = v }
                    onSave(reading)
                    dismiss()
                }
                .buttonStyle(.sprint(.primary, .large))
                .padding(.horizontal, Space.g3)
                .padding(.bottom, Space.g2)
            }
        }
        .onAppear { text = reading.display }
    }
}
