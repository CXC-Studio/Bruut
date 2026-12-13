import SwiftUI

/// Share a workout. An info sheet with three panes: Story (swipe between
/// the 9:16 cards this workout can fill: Summary; Record, only with a real
/// record; Muscles; Minimal; and a transparent Sticker of the Summary to lay
/// over a photo), Square (a 1080 × 1080 card) and Text. Then send the card
/// on screen to Instagram Stories (the one primary action), save it, or open
/// the share sheet. Each card is drawn on the phone from the real workout;
/// nothing leaves the app until you tap, and no card carries body weight or
/// Health data.
struct ShareCardView: View {
    /// The three panes.
    enum Format: String, CaseIterable, Hashable {
        case story, square, text

        var title: String {
            switch self {
            case .story: "Story"
            case .square: "Square"
            case .text: "Text"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let workout: StoryWorkout

    @State private var format: Format = .story
    @State private var style: StoryStyle = .summary
    /// Per-lift weights, the top set's equipment and the record's numbers.
    @AppStorage("storyShowsWeights") private var showsWeights = true
    @State private var renders: [StoryStyle: StoryRender] = [:]
    @State private var squareRender: StoryRender?
    @State private var instagram = false
    @State private var note: String?
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Share") { dismiss() }
                .padding(.horizontal, Space.gutter)
                .padding(.top, Space.g3)
            PageTabs(options: Format.allCases, selected: format, title: { $0.title },
                     identifier: { "shareFormat-\($0.rawValue)" }) { f in
                withAnimation(reduceMotion ? nil : Motion.fade) { format = f }
                note = nil
            }
            .accessibilityIdentifier("shareFormats")
            pane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: Space.g3) {
                weightsToggle
                if let note {
                    Text(note)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("storyNote")
                }
                actions
            }
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, Space.g3)
        }
        .bruutBackground()
        .onAppear { instagram = InstagramStories.isAvailable }
        .task(id: showsWeights) { await renderAll() }
    }

    // MARK: Panes

    @ViewBuilder private var pane: some View {
        switch format {
        case .story: storyPane
        case .square: squarePane
        case .text: textPane
        }
    }

    /// Swipe between cards; each page shows the very image that's shared.
    private var storyPane: some View {
        VStack(spacing: Space.g3) {
            TabView(selection: $style) {
                ForEach(workout.styles) { s in
                    page(s).tag(s)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(maxHeight: .infinity)
            .accessibilityIdentifier("storyPager")
            picker
            hintText(hint)
                .padding(.horizontal, Space.gutter)
        }
        .padding(.top, Space.g3)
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
                    .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).stroke(BoardPalette.rule, lineWidth: 1))
            } else {
                placeholder(aspect: StoryCanvas.size.width / StoryCanvas.size.height)
            }
        }
        .padding(.horizontal, Space.g5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(workout.spoken(s, showsWeights: showsWeights))
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("storyCard-\(s.rawValue)")
    }

    private func placeholder(aspect: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
            .fill(BoardPalette.surface)
            .aspectRatio(aspect, contentMode: .fit)
            .overlay { ProgressView().tint(Color.white) }
    }

    /// The card names, as chips: the same choice as swiping, white when picked.
    private var picker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.g2) {
                ForEach(workout.styles) { s in
                    Chip(title: s.title, selected: s == style, small: true) {
                        withAnimation(reduceMotion ? nil : Motion.glide) { style = s }
                    }
                    .accessibilityIdentifier("storyStyle-\(s.rawValue)")
                }
            }
            .padding(.horizontal, Space.gutter)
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

    private func hintText(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Sprint.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The square card, for a post or a chat.
    private var squarePane: some View {
        VStack(spacing: Space.g3) {
            Group {
                if let r = squareRender {
                    Image(uiImage: r.image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).stroke(BoardPalette.rule, lineWidth: 1))
                } else {
                    placeholder(aspect: 1)
                }
            }
            .padding(.horizontal, Space.g5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Square " + workout.spoken(.summary, showsWeights: showsWeights))
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("storyCard-square")
            hintText("1080 × 1080, for a post or a chat.")
                .padding(.horizontal, Space.gutter)
        }
        .padding(.top, Space.g3)
    }

    /// The workout as words, to paste anywhere.
    private var textPane: some View {
        ScrollView {
            Text(workout.text(showsWeights: showsWeights))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
        }
        .scrollIndicators(.hidden)
        .boardCard()
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.g3)
        .accessibilityIdentifier("storyText")
    }

    private var weightsToggle: some View {
        Toggle(isOn: $showsWeights) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Show weights").tTitle().foregroundStyle(Color.white)
                Text(showsWeights ? "Lifts show their sets and weights." : "Lifts show sets only.").tSub()
            }
        }
        .tint(Sprint.done)
        .accessibilityIdentifier("storyWeights")
        .padding(.horizontal, 14)
        .frame(minHeight: 56)
        .boardCard()
    }

    // MARK: Actions

    private var current: StoryRender? {
        format == .square ? squareRender : renders[style]
    }

    /// Save and More as secondary, Share to Stories as the one primary action.
    /// With no Instagram the share sheet is the primary; the text pane
    /// copies or shares the words.
    private var actions: some View {
        HStack(spacing: Space.g2) {
            if format == .text {
                copyButton
                textShareButton
            } else {
                if StorySaver.canSave { saveButton }
                if instagram {
                    shareButton(primary: false)
                    instagramButton
                } else {
                    shareButton(primary: true)
                }
            }
        }
    }

    private var saveButton: some View {
        Button { save() } label: {
            Text("Save").frame(minHeight: 52)
        }
        .buttonStyle(.sprint(.secondary, .medium))
        .disabled(current == nil)
        .accessibilityLabel("Save image")
        .accessibilityIdentifier("storySave")
    }

    private var instagramButton: some View {
        Button { toInstagram() } label: {
            Text("Share to Stories").minimumScaleFactor(0.7)
        }
        .buttonStyle(.sprint(.primary))
        .disabled(current == nil)
        .accessibilityHint("Opens Instagram with this card in a new story.")
        .accessibilityIdentifier("storyInstagram")
    }

    /// The system share sheet: "More" beside Share to Stories, the primary
    /// "Share" when Instagram isn't there.
    @ViewBuilder private func shareButton(primary: Bool) -> some View {
        // Without the Photos key there's no Save button: the share sheet's
        // Save Image does it, so the button says so.
        let title = primary ? (StorySaver.canSave ? "Share" : "Save or share") : "More"
        if let r = current {
            ShareLink(item: r.file,
                      preview: SharePreview("\(workout.title) · \(r.square ? "Square" : r.style.title)", image: Image(uiImage: r.image))) {
                shareLabel(title, primary: primary)
            }
            .modifier(ShareButtonLook(primary: primary))
            .accessibilityLabel(primary ? title : "More ways to share")
            .accessibilityIdentifier("storyShare")
        } else {
            Button {} label: { shareLabel(title, primary: primary) }
                .modifier(ShareButtonLook(primary: primary))
                .disabled(true)
        }
    }

    @ViewBuilder private func shareLabel(_ title: String, primary: Bool) -> some View {
        if primary {
            Label(title, systemImage: "square.and.arrow.up")
                .frame(maxWidth: .infinity)
        } else {
            Text(title).frame(minHeight: 52)
        }
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = workout.text(showsWeights: showsWeights)
            copied = true
            Feel.success()
        } label: {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                .frame(minHeight: 52)
        }
        .buttonStyle(.sprint(.secondary, .medium))
        .accessibilityIdentifier("storyCopyText")
    }

    private var textShareButton: some View {
        ShareLink(item: workout.text(showsWeights: showsWeights)) {
            Label("Share", systemImage: "square.and.arrow.up")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.sprint(.primary))
        .accessibilityIdentifier("storyShareText")
    }

    private func toInstagram() {
        guard let r = current, let url = InstagramStories.shareURL(source: InstagramStories.source) else { return }
        InstagramStories.copy(png: r.file.png, sticker: (r.style == .sticker) && !r.square)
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
                Feel.success()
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
        squareRender = nil
        if format == .square {
            squareRender = StoryRender.square(workout: workout, showsWeights: showsWeights)
            await Task.yield()
        }
        let order = [style] + workout.styles.filter { $0 != style }
        for s in order where workout.styles.contains(s) {
            if Task.isCancelled { return }
            if let r = StoryRender.make(s, workout: workout, showsWeights: showsWeights) {
                renders[s] = r
            }
            await Task.yield()
        }
        if Task.isCancelled { return }
        if squareRender == nil {
            squareRender = StoryRender.square(workout: workout, showsWeights: showsWeights)
        }
    }
}

/// The share button's look: primary and full width as the primary, the
/// secondary grey beside Share to Stories.
private struct ShareButtonLook: ViewModifier {
    let primary: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if primary {
            content.buttonStyle(.sprint(.primary))
        } else {
            content.buttonStyle(.sprint(.secondary, .medium))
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
