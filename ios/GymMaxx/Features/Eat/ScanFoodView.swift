import SwiftUI
import Vision
import VisionKit

/// Point the camera at a barcode. Scanning runs on the phone with
/// VisionKit; only the number goes to the food lookup.
struct ScanFoodView: View {
    var onAdd: (Mock.Food) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var code: String?
    @State private var food: Mock.Food?
    @State private var looking = false
    @State private var missed = false
    @State private var typed = ""

    private var cameraWorks: Bool {
        !Motion.uiTesting && DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if cameraWorks {
                BarcodeScanner { found in
                    guard code == nil else { return }
                    lookUp(found)
                }
                .ignoresSafeArea()
                RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                    .strokeBorder(Sprint.coral, lineWidth: 3)
                    .frame(width: 260, height: 150)
                    .accessibilityHidden(true)
            } else {
                noCamera
            }
            VStack {
                HStack {
                    IconButton(systemName: "xmark", label: "Close") { dismiss() }
                        .accessibilityIdentifier("closeScan")
                    Spacer()
                }
                Spacer()
                result
            }
            .padding(Space.g4)
        }
        .foregroundStyle(Color.white)
        .sensoryFeedback(.success, trigger: food)
    }

    private var noCamera: some View {
        VStack(spacing: Space.g4) {
            Image(systemName: "barcode.viewfinder").font(.system(size: 48, weight: .semibold)).foregroundStyle(Sprint.muted)
            Text("Type the barcode").tM()
            TextField("Numbers under the bars", text: $typed)
                .keyboardType(.numberPad)
                .padding(.horizontal, Space.g3)
                .frame(height: 44)
                .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .accessibilityIdentifier("barcodeField")
            HStack(spacing: Space.g2) {
                Button("Look up") { lookUp(typed) }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .disabled(typed.count < 8)
                Button("Try a sample") { lookUp(MockBarcodeLookup.sample) }
                    .buttonStyle(.sprint(.tint, .medium))
                    .accessibilityIdentifier("sampleBarcode")
            }
        }
        .padding(Space.g6)
    }

    @ViewBuilder private var result: some View {
        if looking {
            ProgressView().tint(Color.white).padding(Space.g4)
        } else if let food {
            VStack(alignment: .leading, spacing: Space.g3) {
                TitleSub(title: food.name, sub: "\(food.serving) · \(food.macros)")
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(food.kcal)").nL()
                    UnitText("kcal")
                }
                HStack(spacing: Space.g2) {
                    Button("Scan again") { reset() }.buttonStyle(.sprint(.secondary, .medium))
                    Button("Add to plate") { onAdd(food); dismiss() }
                        .buttonStyle(.sprint(.primary, .medium))
                        .accessibilityIdentifier("addScanned")
                }
            }
            .padding(Space.g4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.panel, style: .continuous))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if missed {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("We don't know that one yet").tTitle()
                Text("Search for it by name, or add it from the label.").tSub()
                Button("Scan again") { reset() }.buttonStyle(.sprint(.secondary, .medium))
            }
            .padding(Space.g4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        }
    }

    private func lookUp(_ barcode: String) {
        code = barcode
        looking = true
        missed = false
        Task {
            let found = try? await FoodServices.barcode.food(for: barcode)
            Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                looking = false
                food = found
                missed = found == nil
            }
        }
    }

    private func reset() {
        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { code = nil; food = nil; missed = false; typed = "" }
    }
}

/// VisionKit's live barcode scanner.
private struct BarcodeScanner: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) {
        vc.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let code) = item, let value = code.payloadStringValue {
                    onCode(value)
                    return
                }
            }
        }
    }
}
