import SwiftUI

/// Share a workout as a picture sized for Stories. Swipe between the cards
/// this workout can fill (Summary; Record, only with a real record;
/// Muscles; Minimal; and a transparent Sticker of the Summary to lay over
/// a photo), then send the one on screen to Instagram Stories, save it, or
/// open the share sheet. Each card is drawn on the phone from the real
/// workout; nothing leaves the app until you tap, and no card carries
/// body weight or Health data.
struct ShareCardView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let workout: StoryWorkout

    @State private var style: StoryStyle = .summary
    /// Per-lift weights, the top set's equipment and the record's numbers.
    @AppStorage("storyShowsWeights") private var showsWeights = true
    @State private var renders: [StoryStyle: StoryRender] = [:]
    @State private var instagram = false
    @State private var note: String?
    @State private var saves = 0

    var body: some View {
        VStack(spacing: Space.g3) {
            header
            pager
            picker
            Text(hint)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            weightsToggle
            actions
            if let note {
                Text(note)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("storyNote")
            }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.g3)
        .background(Sprint.bg)
        .onAppear { instagram = InstagramStories.isAvailable }
        .task(id: showsWeights) { await renderAll() }
        .sensoryFeedback(.success, trigger: saves)
    }

    // MARK: Header

    private var header: some View {
        HStack {
            IconButton(systemName: "xmark", label: "Close") { dismiss() }
            Text("Share workout").tTitle().frame(maxWidth: .infinity)
            Color.clear.frame(width: 40, height: 40)
        }
    }

    // MARK: Cards

    /// Swipe between cards; each page shows the very image that's shared.
    private var pager: some View {
        TabView(selection: $style) {
            ForEach(workout.styles) { s in
                page(s).tag(s)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(maxHeight: .infinity)
        .accessibilityIdentifier("storyPager")
    }

    private func page(_ s: StoryStyle) -> some View {
        Group {
            if let r = renders[s] {
                Image(uiImage: r.image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .background {
                        if s == .sticker { Checkerboard() }
                    }
                    .clipShape(.rect(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Sprint.strokeHigh, lineWidth: 1))
            } else {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Sprint.s1)
                    .aspectRatio(StoryCanvas.size.width / StoryCanvas.size.height, contentMode: .fit)
                    .overlay { ProgressView().tint(Color.white) }
            }
        }
        .padding(.horizontal, Space.g5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(workout.spoken(s, showsWeights: showsWeights))
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("storyCard-\(s.rawValue)")
    }

    /// The card names, as buttons: the same choice as swiping.
    private var picker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.g2) {
                ForEach(workout.styles) { s in
                    let on = s == style
                    Button {
                        withAnimation(reduceMotion ? nil : Motion.calm) { style = s }
                    } label: {
                        Text(s.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(on ? Color.black : Color.white)
                            .padding(.horizontal, Space.g4)
                            .frame(minHeight: 36)
                            .background(on ? Color.white : Sprint.s2, in: .capsule)
                            .contentShape(MinHitShape())
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: Space.minHit)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("storyStyle-\(s.rawValue)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Card style")
    }

    private var hint: String {
        if style == .sticker {
            return "Transparent background. Share it, tap Copy, then paste it over a photo in your story."
        }
        return "1080 × 1920, sized for Stories."
    }

    private var weightsToggle: some View {
        Toggle(isOn: $showsWeights) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Show weights").tTitle()
                Text(showsWeights ? "Lifts show their sets and weights." : "Lifts show sets only.").tSub()
            }
        }
        .tint(Sprint.green)
        .frame(minHeight: Space.minHit)
        .accessibilityIdentifier("storyWeights")
    }

    // MARK: Actions

    private var current: StoryRender? { renders[style] }

    /// Instagram first when it's there (the one coral button), then Save
    /// and the share sheet. With no Instagram the share sheet is primary.
    private var actions: some View {
        VStack(spacing: Space.g2) {
            if instagram {
                Button { toInstagram() } label: {
                    Label("Instagram Stories", systemImage: "camera")
                }
                .buttonStyle(.sprint())
                .disabled(current == nil)
                .accessibilityHint("Opens Instagram with this card in a new story.")
                .accessibilityIdentifier("storyInstagram")
            }
            HStack(spacing: Space.g2) {
                if StorySaver.canSave {
                    Button { save() } label: {
                        Label("Save image", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .disabled(current == nil)
                    .accessibilityIdentifier("storySave")
                }
                shareButton
            }
        }
    }

    @ViewBuilder private var shareButton: some View {
        let kind: SprintButtonStyle.Kind = instagram ? .secondary : .primary
        let size: SprintButtonStyle.Size = instagram || StorySaver.canSave ? .medium : .large
        // Without the Photos key there's no Save button: the share sheet's
        // Save Image does it, so the button says so.
        let title = StorySaver.canSave ? "Share" : "Save or share"
        if let r = current {
            ShareLink(item: r.file,
                      preview: SharePreview("\(workout.title) · \(r.style.title)", image: Image(uiImage: r.image))) {
                Label(title, systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SprintButtonStyle(kind: kind, size: size))
            .accessibilityIdentifier("storyShare")
        } else {
            Button {} label: {
                Label(title, systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SprintButtonStyle(kind: kind, size: size))
            .disabled(true)
        }
    }

    private func toInstagram() {
        guard let r = current, let url = InstagramStories.shareURL(source: InstagramStories.source) else { return }
        InstagramStories.copy(png: r.file.png, sticker: r.style == .sticker)
        note = nil
        openURL(url)
    }

    private func save() {
        guard let r = current else { return }
        let png = r.file.png
        Task {
            let ok = await StorySaver.save(png)
            if ok {
                note = "Saved to Photos."
                saves += 1
            } else {
                note = "Couldn't save. Allow Bruut to add photos in Settings."
            }
        }
    }

    // MARK: Rendering

    /// Draws every card, the one on screen first. Toggling weights clears
    /// them first, so an image with the old setting can't be shared.
    private func renderAll() async {
        renders = [:]
        let order = [style] + workout.styles.filter { $0 != style }
        for s in order where workout.styles.contains(s) {
            if Task.isCancelled { return }
            if let r = StoryRender.make(s, workout: workout, showsWeights: showsWeights) {
                renders[s] = r
            }
            await Task.yield()
        }
    }
}

/// Grey squares behind the sticker, the usual sign for "transparent".
private struct Checkerboard: View {
    var body: some View {
        // Read here: the Canvas closure can't read main-actor colours.
        let light = Sprint.s3
        let dark = Sprint.s1
        Canvas { ctx, size in
            let cell: CGFloat = 10
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(dark))
            var row = 0
            var y: CGFloat = 0
            while y < size.height {
                var x: CGFloat = (row % 2 == 0) ? 0 : cell
                while x < size.width {
                    ctx.fill(Path(CGRect(x: x, y: y, width: cell, height: cell)), with: .color(light))
                    x += cell * 2
                }
                y += cell
                row += 1
            }
        }
        .accessibilityHidden(true)
    }
}
