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
    /// Plates seated a side on the preview's bar: they go on heaviest
    /// first, 70 ms apart, once when the page opens. UI tests and Reduce
    /// Motion start with them all on.
    @State private var seated: Int? = Motion.uiTesting ? nil : 0
    @Environment(\.dynamicTypeSize) private var type

    // Build 29: a full page with back, not a sheet. The card (276 × 490,
    // the very one shared), Story / Square / Text, then Save and Share.
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Share")
                    .font(BruutFont.text(17, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    PrgBackKey { dismiss() }
                        .accessibilityIdentifier("shareBack")
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 16)
            .padding(.top, 4)
            pane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            formats
                .padding(.top, 12)
            VStack(spacing: Space.g3) {
                if format != .text { weightsToggle }
                if let note {
                    Text(note)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("storyNote")
                }
                actions
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, 14)
            .padding(.bottom, Space.g3)
        }
        .background(BruutColor.page.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .keepsSwipeBack()
        .onAppear { instagram = InstagramStories.isAvailable }
        .task(id: showsWeights) { await renderAll() }
        .task { await seat() }
    }

    /// Story, Square, Text: chips under the card, white when picked.
    private var formats: some View {
        HStack(spacing: 8) {
            ForEach(Format.allCases, id: \.self) { f in
                Button(f.title) {
                    withAnimation(reduceMotion ? nil : Motion.fade) { format = f }
                    note = nil
                }
                .buttonStyle(BruutChipStyle(tone: f == format ? .picked : .plain))
                .accessibilityAddTraits(f == format ? .isSelected : [])
                .accessibilityIdentifier("shareFormat-\(f.rawValue)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shareFormats")
    }

    /// The plates go on the preview's bar heaviest first, 70 ms apart,
    /// each with its clank, once.
    private func seat() async {
        guard seated != nil else { return }
        guard !reduceMotion, case .barbell(let perSide, _, _)? = workout.feature?.gear, showsWeights else {
            seated = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(350))
        for i in 1...max(1, perSide.count) {
            if Task.isCancelled { break }
            seated = i
            Feel.lgrPlates([perSide[i - 1]], kilograms: Units.current == .kg)
            try? await Task.sleep(for: .milliseconds(70))
        }
        seated = nil
    }

    // MARK: Panes

    @ViewBuilder private var pane: some View {
        switch format {
        case .story: storyPane
        case .square: squarePane
        case .text: textPane
        }
    }

    /// The receipt card, drawn live at 276 × 490 so its plates can seat;
    /// what's shared is the same card rendered at 1080 × 1920.
    private var storyPane: some View {
        let width: CGFloat = 276
        let scale = width / StoryCanvas.size.width
        return StoryCard(style: .summary, workout: workout, showsWeights: showsWeights)
            .environment(\.storySeated, seated)
            .frame(width: StoryCanvas.size.width, height: StoryCanvas.size.height)
            .scaleEffect(scale)
            .frame(width: width, height: StoryCanvas.size.height * scale)
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(BruutColor.hair, lineWidth: 1))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(workout.spoken(.summary, showsWeights: showsWeights))
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("storyCard-summary")
    }

    private func placeholder(aspect: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
            .fill(BoardPalette.surface)
            .aspectRatio(aspect, contentMode: .fit)
            .overlay { ProgressView().tint(Color.white) }
    }

    private func hintText(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(BruutColor.grey2)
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
                Text("Show weights").lgrTitle().foregroundStyle(Color.white)
                Text(showsWeights ? "Lifts show their sets and weights." : "Lifts show sets only.").lgrSub()
            }
        }
        .tint(BruutToggleStyle.on)
        .accessibilityIdentifier("storyWeights")
        .padding(.horizontal, 14)
        .frame(minHeight: 56)
        .boardCard()
    }

    // MARK: Actions

    private var current: StoryRender? {
        format == .square ? squareRender : renders[style]
    }

    /// Save (128 wide) and Share (the rest, the brighter quiet pill): the
    /// system share sheet reaches Instagram and the rest. The text pane
    /// copies or shares the words. No red here.
    private var actions: some View {
        HStack(spacing: 10) {
            if format == .text {
                copyButton.frame(width: 128)
                textShareButton
            } else {
                if StorySaver.canSave { saveButton.frame(width: 128) }
                shareButton(primary: true)
            }
        }
    }

    private var saveButton: some View {
        Button { save() } label: {
            Text("Save")
        }
        .buttonStyle(BruutSecondaryStyle(height: 56))
        .disabled(current == nil)
        .accessibilityLabel("Save image")
        .accessibilityIdentifier("storySave")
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
        } else {
            Text(title)
        }
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = workout.text(showsWeights: showsWeights)
            copied = true
            Feel.success()
        } label: {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(BruutSecondaryStyle(height: 56))
        .accessibilityIdentifier("storyCopyText")
    }

    private var textShareButton: some View {
        ShareLink(item: workout.text(showsWeights: showsWeights)) {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(BruutSecondaryStyle(height: 56, strong: true))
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
        content.buttonStyle(BruutSecondaryStyle(height: 56, strong: primary))
    }
}

/// Grey squares behind the sticker, the usual sign for "transparent".
private struct Checkerboard: View {
    var body: some View {
        // Read here: the Canvas closure can't read main-actor colours.
        let light = BruutColor.key
        let dark = BruutColor.surface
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
