import PhotosUI
import SwiftUI

/// Snap or pick a meal photo, get a guess for each item, and confirm what
/// goes on the plate. Nothing is logged until you tap Add.
struct PhotoMealView: View {
    var onAdd: ([Mock.Food]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pick: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var guesses: [PlateGuess] = []
    @State private var kept: Set<UUID> = []
    @State private var thinking = false
    @State private var showsCamera = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var total: Int { guesses.filter { kept.contains($0.id) }.reduce(0) { $0 + $1.food.kcal } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g4) {
                    photo
                    if thinking {
                        HStack(spacing: Space.g2) {
                            ProgressView().tint(Color.white)
                            Text("Looking at your plate").tSub()
                        }
                    }
                    if !guesses.isEmpty {
                        Text("Check each one. Tap to leave it off.").tCap()
                        VStack(spacing: 0) {
                            ForEach(Array(guesses.enumerated()), id: \.element.id) { i, g in
                                guessRow(g, divider: i < guesses.count - 1)
                            }
                        }
                    }
                }
                .sprintScreen()
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .background(Sprint.bg)
            .navigationTitle("Photo of a meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !kept.isEmpty {
                    Button("Add \(kept.count) · \(total) kcal") {
                        onAdd(guesses.filter { kept.contains($0.id) }.map(\.food))
                        dismiss()
                    }
                    .buttonStyle(.sprint())
                    .padding(.horizontal, Space.g3)
                    .padding(.bottom, Space.g2)
                    .accessibilityIdentifier("addPhotoFoods")
                }
            }
            .onChange(of: pick) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let ui = UIImage(data: data) {
                        use(ui)
                    }
                }
            }
            .fullScreenCover(isPresented: $showsCamera) {
                CameraPicker { use($0) }.ignoresSafeArea()
            }
        }
    }

    @ViewBuilder private var photo: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(height: 220)
                .frame(maxWidth: .infinity)
                .clipShape(.rect(cornerRadius: Radius.panel, style: .continuous))
                .accessibilityLabel("Your meal photo")
        } else {
            VStack(spacing: Space.g3) {
                Image(systemName: "camera.viewfinder").font(.system(size: 40, weight: .semibold)).foregroundStyle(Sprint.muted)
                Text("Photos stay on your phone.").tSub()
                HStack(spacing: Space.g2) {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) && !Motion.uiTesting {
                        Button("Take photo") { showsCamera = true }.buttonStyle(.sprint(.primary, .medium))
                    }
                    PhotosPicker("Choose photo", selection: $pick, matching: .images)
                        .buttonStyle(.sprint(.secondary, .medium))
                    if Motion.uiTesting {
                        Button("Sample") { use(UIImage(systemName: "fork.knife") ?? UIImage()) }
                            .buttonStyle(.sprint(.tint, .medium))
                            .accessibilityIdentifier("samplePhoto")
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 220)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        }
    }

    private func guessRow(_ g: PlateGuess, divider: Bool) -> some View {
        let on = kept.contains(g.id)
        return Button {
            if on { kept.remove(g.id) } else { kept.insert(g.id) }
        } label: {
            Row(divider: divider) {
                TitleSub(title: g.food.name, sub: "\(g.food.serving) · \(g.confidenceLabel) confidence")
            } trailing: {
                HStack(spacing: Space.g3) {
                    Text("\(g.food.kcal)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(on ? Sprint.coral : Sprint.faint)
                }
            }
            .opacity(on ? 1 : 0.55)
        }
        .pressFeel()
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func use(_ ui: UIImage) {
        image = ui
        thinking = true
        guesses = []
        Task {
            let found = (try? await FoodServices.photo.estimate(ui)) ?? []
            Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                thinking = false
                guesses = found
                kept = Set(found.filter { $0.confidence >= 0.5 }.map(\.id))
            }
        }
    }
}

/// The system camera, for one photo.
private struct CameraPicker: UIViewControllerRepresentable {
    var onPhoto: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let vc = UIImagePickerController()
        vc.sourceType = .camera
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let ui = info[.originalImage] as? UIImage { parent.onPhoto(ui) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
