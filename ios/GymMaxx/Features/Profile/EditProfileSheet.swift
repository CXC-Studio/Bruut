import PhotosUI
import SwiftUI

/// Change your photo and the name Bruut calls you. The photo comes from
/// your library through the system picker (no permission prompt), then a
/// circular crop you can move and scale. Nothing is saved until Save.
struct EditProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("userName") private var savedName = ""
    @State private var photos = ProfilePhotoStore.shared
    @State private var name = ""
    @State private var pick: PhotosPickerItem?
    /// A picked photo, decoded and upright, waiting to be cropped.
    @State private var cropping: UIImage?
    /// The cropped photo, waiting for Save.
    @State private var pending: Pending?
    /// Remove photo was tapped; Save goes back to the monogram.
    @State private var removing = false
    @State private var loading = false
    @State private var problem: String?

    private struct Pending {
        let image: UIImage
        let jpeg: Data
    }

    static let nameLimit = 40

    /// The photo the preview shows: the new crop, nothing once removed,
    /// else the saved one.
    private var shown: UIImage? {
        if let pending { return pending.image }
        return removing ? nil : photos.image
    }

    var body: some View {
        NavigationStack {
            Group {
                if let cropping {
                    ProfilePhotoCropper(image: cropping) {
                        withAnimation(Motion.settle) { self.cropping = nil }
                    } onUse: { image, jpeg in
                        Motion.perform(Motion.settle, reduceMotion: reduceMotion) {
                            pending = Pending(image: image, jpeg: jpeg)
                            removing = false
                            self.cropping = nil
                        }
                        Feel.selection()
                    }
                    .transition(.opacity)
                } else {
                    form
                        .transition(.opacity)
                }
            }
            .navigationTitle(cropping == nil ? "Edit profile" : "Move and scale")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if cropping == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .accessibilityIdentifier("cancelEditProfile")
                    }
                }
            }
        }
        .bruutSheet()
        // Half-made changes are dropped by Cancel, never by a stray swipe.
        .interactiveDismissDisabled(pending != nil || removing || cropping != nil)
        .onAppear {
            name = savedName
            Task { await photos.load() }
        }
        .onChange(of: pick) { _, item in
            if let item { open(item) }
        }
    }

    // MARK: The form

    private var form: some View {
        ScrollView {
            VStack(spacing: Space.g5) {
                preview
                    .padding(.top, Space.g4)

                VStack(spacing: Space.g2) {
                    PhotosPicker(selection: $pick, matching: .images) { [hasPhoto = shown != nil] in
                        Label(!hasPhoto ? "Choose photo" : "Choose another photo", systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .disabled(loading)
                    .accessibilityIdentifier("choosePhoto")

                    if shown != nil {
                        Button("Remove photo", role: .destructive) {
                            Motion.perform(Motion.settle, reduceMotion: reduceMotion) {
                                pending = nil
                                removing = true
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Sprint.destructive)
                        .frame(minHeight: Space.minHit)
                        .accessibilityIdentifier("removePhoto")
                    }
                }

                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Space.g3)
                        .background(Sprint.warning.opacity(0.12), in: .rect(cornerRadius: Radius.small, style: .continuous))
                        .fixedSize(horizontal: false, vertical: true)
                }

                nameField

                Label("Your photo stays on this phone. Bruut never uploads or shares it, and Erase all data removes it.",
                      systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(Sprint.faint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        // The save is the sheet's one primary action, at its foot.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Save") { save() }
                .buttonStyle(.sprint(.primary))
                .disabled(loading)
                .padding(.horizontal, Space.gutter)
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g3)
                .accessibilityIdentifier("saveProfile")
        }
    }

    /// The avatar as it will look, big. Tap it to pick a photo too.
    private var preview: some View {
        PhotosPicker(selection: $pick, matching: .images) { [shown, name, loading] in
            ZStack {
                if let shown {
                    Image(uiImage: shown)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 140, height: 140)
                        .clipShape(.circle)
                } else {
                    ProfileMonogram(name: name, size: 140)
                }
                if loading {
                    Circle().fill(Color.black.opacity(0.55))
                    ProgressView().tint(.white)
                }
            }
            .frame(width: 140, height: 140)
            .overlay { Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1) }
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(loading)
        .accessibilityLabel(shown == nil ? "Profile photo, none. Showing your initials." : "Profile photo")
        .accessibilityHint("Double-tap to choose a photo.")
        .accessibilityIdentifier("editProfilePhoto")
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: "Name").accessibilityHidden(true)
            TextField("Your name", text: $name)
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .font(.body.weight(.semibold))
                .padding(.horizontal, Space.g4)
                .frame(minHeight: 52)
                .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .sprintStroke(radius: Radius.control)
                .onChange(of: name) { _, new in
                    if new.count > Self.nameLimit { name = String(new.prefix(Self.nameLimit)) }
                }
                .accessibilityLabel("Name")
                .accessibilityIdentifier("profileName")
            Text("Shown on Profile, in Home's greeting and on cards you share.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Actions

    /// Reads the picked photo and opens the crop step. HEIC, big and
    /// rotated photos are decoded upright at a working size, off the main
    /// actor.
    private func open(_ item: PhotosPickerItem) {
        loading = true
        problem = nil
        Task {
            defer {
                loading = false
                pick = nil
            }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw ProfilePhotoCodec.Failure.unreadable
                }
                let image = try await ProfilePhotoCodec.decodeInBackground(data)
                Motion.perform(Motion.settle, reduceMotion: reduceMotion) { cropping = image }
            } catch {
                problem = "That photo couldn't be opened. Try another one."
                Feel.error()
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        savedName = String(trimmed.prefix(Self.nameLimit))
        do {
            if let pending {
                try photos.save(image: pending.image, jpeg: pending.jpeg)
            } else if removing {
                photos.delete()
            }
            Feel.selection()
            dismiss()
        } catch {
            problem = "The photo couldn't be saved. Check your phone has space, then try again."
            Feel.error()
        }
    }
}

// MARK: - Crop

/// The picked photo under a circle: drag to move it, pinch or use the
/// slider to zoom. The photo always covers the circle. Use photo cuts a
/// 512 px square out of what the circle shows.
struct ProfilePhotoCropper: View {
    let image: UIImage
    let onCancel: () -> Void
    let onUse: (UIImage, Data) -> Void

    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var startZoom: CGFloat = 1
    @State private var startOffset: CGSize = .zero
    @State private var side: CGFloat = 300
    @State private var failed = false

    /// The image in pixels; decoded photos are upright at scale 1.
    private var pixels: CGSize {
        if let cg = image.cgImage { return CGSize(width: cg.width, height: cg.height) }
        return CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
    }

    var body: some View {
        VStack(spacing: Space.g5) {
            Text("Drag to move. Pinch to zoom.")
                .tSub()
                .padding(.top, Space.g2)

            GeometryReader { geo in
                let length = min(geo.size.width, geo.size.height)
                let scale = ProfilePhotoMath.fillScale(image: pixels, side: length) * zoom
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: pixels.width * scale, height: pixels.height * scale)
                    .offset(offset)
                    .frame(width: length, height: length)
                    .clipped()
                    .overlay { cutout }
                    .contentShape(.rect)
                    .gesture(drag)
                    .simultaneousGesture(pinch)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .aspectRatio(1, contentMode: .fit)
            .onGeometryChange(for: CGFloat.self) { min($0.size.width, $0.size.height) } action: { side = $0 }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Photo in the crop circle")
            .accessibilityValue("Zoom \(Int((zoom * 100).rounded())) percent")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: setZoom(zoom + 0.25)
                case .decrement: setZoom(zoom - 0.25)
                @unknown default: break
                }
            }
            .accessibilityAction(named: "Center the photo") {
                offset = .zero
                startOffset = .zero
            }

            HStack(spacing: Space.g3) {
                Image(systemName: "minus.magnifyingglass").foregroundStyle(Sprint.muted).accessibilityHidden(true)
                Slider(value: Binding(get: { zoom }, set: { setZoom($0) }), in: 1...ProfilePhotoMath.maxZoom)
                    .tint(Color.white)
                    .accessibilityLabel("Zoom")
                    .accessibilityIdentifier("cropZoom")
                Image(systemName: "plus.magnifyingglass").foregroundStyle(Sprint.muted).accessibilityHidden(true)
            }

            if failed {
                Label("That crop couldn't be made. Try again, or pick another photo.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            HStack(spacing: Space.g3) {
                Button("Cancel", action: onCancel)
                    .buttonStyle(.sprint(.secondary, .medium))
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("cropCancel")
                Button("Use photo") { use() }
                    .buttonStyle(.sprint(.primary, .medium))
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("cropUse")
            }
        }
        .sprintScreen()
        .padding(.bottom, Space.g4)
    }

    /// Dims everything outside the circle, and rings it.
    private var cutout: some View {
        ZStack {
            Color.black.opacity(0.58)
            Circle().blendMode(.destinationOut)
        }
        .compositingGroup()
        .overlay { Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5) }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let moved = CGSize(width: startOffset.width + value.translation.width,
                                   height: startOffset.height + value.translation.height)
                offset = ProfilePhotoMath.clampedOffset(moved, image: pixels, side: side, zoom: zoom)
            }
            .onEnded { _ in startOffset = offset }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                zoom = ProfilePhotoMath.clampZoom(startZoom * value.magnification)
                offset = ProfilePhotoMath.clampedOffset(offset, image: pixels, side: side, zoom: zoom)
            }
            .onEnded { _ in
                startZoom = zoom
                startOffset = offset
            }
    }

    private func setZoom(_ value: CGFloat) {
        zoom = ProfilePhotoMath.clampZoom(value)
        startZoom = zoom
        offset = ProfilePhotoMath.clampedOffset(offset, image: pixels, side: side, zoom: zoom)
        startOffset = offset
    }

    private func use() {
        let rect = ProfilePhotoMath.cropRect(image: pixels, side: side, zoom: zoom, offset: offset)
        do {
            let out = try ProfilePhotoCodec.crop(image, to: rect)
            onUse(out.image, out.jpeg)
        } catch {
            failed = true
            Feel.error()
        }
    }
}
