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
                VStack(alignment: .leading, spacing: Space.g3) {
                    photo
                    if thinking {
                        HStack(spacing: Space.g2) {
                            ProgressView().tint(Color.white)
                            Text("Looking at your plate").tSub()
                        }
                    }
                    if !guesses.isEmpty {
                        Text("Check each one. Tap to leave it off.").tCap()
                        guessBoard
                    }
                }
                .sprintScreen()
                .padding(.top, Space.g2)
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .bruutBackground()
            .navigationTitle("Photo of a meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("photoCancel")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !kept.isEmpty {
                    ActionButton(title: "Add \(kept.count)", detail: "\(total.grouped) kcal onto the plate", trailing: .check) {
                        Feel.entered()
                        onAdd(guesses.filter { kept.contains($0.id) }.map(\.food))
                        dismiss()
                    }
                    .accessibilityIdentifier("addPhotoFoods")
                    .padding(.horizontal, Space.gutter - 12)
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
        .bruutSheet()
    }

    @ViewBuilder private var photo: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(height: 220)
                .frame(maxWidth: .infinity)
                .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
                .accessibilityLabel("Your meal photo")
        } else {
            VStack(spacing: Space.g3) {
                Image(systemName: "camera.viewfinder").font(.system(size: 40, weight: .semibold)).foregroundStyle(Sprint.muted)
                    .accessibilityHidden(true)
                Text("Photos stay on your phone.").tSub()
                HStack(spacing: Space.g2) {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) && !Motion.uiTesting {
                        Button("Take photo") { showsCamera = true }.buttonStyle(.sprint(.secondary, .medium))
                    }
                    PhotosPicker("Choose photo", selection: $pick, matching: .images)
                        .buttonStyle(.sprint(.secondary, .medium))
                    if Motion.uiTesting {
                        Button("Sample") { use(UIImage(systemName: "fork.knife") ?? UIImage()) }
                            .buttonStyle(.sprint(.quiet, .medium))
                            .accessibilityIdentifier("samplePhoto")
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 220)
            .boardCard()
        }
    }

    /// What the photo found, on one board: tick what goes on the plate.
    private var guessBoard: some View {
        Board("On your plate") {
            Text("\(kept.count) of \(guesses.count)").boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            ForEach(Array(guesses.enumerated()), id: \.element.id) { i, g in
                guessRow(g, divider: i < guesses.count - 1)
            }
        }
    }

    private func guessRow(_ g: PlateGuess, divider: Bool) -> some View {
        let on = kept.contains(g.id)
        return Button {
            Feel.selection()
            if on { kept.remove(g.id) } else { kept.insert(g.id) }
        } label: {
            HStack(spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(g.food.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
                    Text("\(g.food.serving) · \(g.confidenceLabel) confidence")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                }
                Spacer(minLength: Space.g2)
                Text(g.food.kcal.grouped)
                    .font(.numeralRow)
                    .foregroundStyle(Color.white)
                    .fixedSize()
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(on ? Color.white : Sprint.dim)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 56)
            .opacity(on ? 1 : 0.55)
            .overlay(alignment: .bottom) {
                if divider { BoardRule().padding(.leading, 14) }
            }
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .combine)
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
