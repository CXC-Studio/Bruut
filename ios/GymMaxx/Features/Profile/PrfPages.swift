import PhotosUI
import SwiftUI

// The profile's smaller pages (mockups/app-v1 p-profile.js): Apple Health,
// Body, Privacy and Terms, and Edit profile. Each is a full page with back.

// MARK: - Apple Health

/// Saving workouts and water to Apple Health, and a way to the Health app,
/// where access is reviewed. Water's goal and sizes are on its own page.
struct PrfHealthPage: View {
    @State private var access = HealthAccess.shared
    @State private var requesting = false
    @State private var water = WaterStore.shared
    /// Waiting on Apple's permission sheet for water.
    @State private var waterRequesting = false
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var accessChoice = ""
    @Environment(\.openURL) private var openURL

    var body: some View {
        PrfPage(title: "Apple Health", id: "healthSettings") {
            PrfTitle(facts: on ? "On" : "Off", title: "Apple Health")
            if access.healthAvailable {
                PrfSwitchRow(title: "Save workouts to Apple Health", isOn: workoutsBinding, enabled: !requesting,
                             last: true, id: "workoutHealthSync")
                    .padding(.top, 12)
                PrfNote(text: workoutNote)
                if connected {
                    PrfSwitchRow(title: "Save water to Apple Health", isOn: waterBinding,
                                 enabled: water.healthStatus != .unavailable && !waterRequesting, last: true, id: "waterHealth")
                        .padding(.top, 12)
                    PrfNote(text: waterNote)
                }
                PrfSection(title: "Access")
                PrfActionRow(glyph: .heart, glyphColor: BruutColor.red, title: "Open Health", sub: "Choose what Bruut reads",
                             last: true, id: "openHealth") {
                    if let url = URL(string: "x-apple-health://") { openURL(url) }
                }
            } else {
                PrfNote(text: "Not on this device", top: 12)
            }
        }
    }

    private var on: Bool { access.asked || access.workoutsAsked || access.bodyAsked }

    private var workoutsBinding: Binding<Bool> {
        Binding(get: { requesting || access.workoutsAsked }, set: { enabled in
            if enabled {
                requesting = true
                Task {
                    await access.connectWorkouts()
                    requesting = false
                }
            } else {
                access.disconnectWorkouts()
            }
        })
    }

    private var connected: Bool {
        _ = accessChoice
        return ExternalAccess.featuresOn
    }

    private var waterBinding: Binding<Bool> {
        Binding(get: { waterRequesting || water.healthStatus == .on || water.healthStatus == .denied }, set: { on in
            if on {
                waterRequesting = true
                Task {
                    await water.enableHealthSync()
                    waterRequesting = false
                }
            } else {
                water.disableHealthSync()
            }
        })
    }

    private var waterNote: String {
        if waterRequesting { return "Waiting for Apple Health" }
        switch water.healthStatus {
        case .off: return "Turning it on can also send the water you logged today"
        case .on: return "If you edit or delete a drink, check it in Health too"
        case .denied: return "Apple Health isn’t taking water. Check access in Health"
        case .unavailable: return "Not on this device. Water stays in Bruut"
        }
    }

    private var workoutNote: String {
        if requesting { return "Waiting for Apple Health" }
        if access.workoutsAsked && !access.workoutsAllowed { return "Apple Health isn’t taking workouts. Check access in Health" }
        return "Turning it off keeps what’s already there"
    }
}

// MARK: - Water

/// The daily goal, the unit and your drink: what the Water page counts
/// against and what one tap adds.
struct PrfWaterPage: View {
    @State private var water = WaterStore.shared
    @State private var typingGoal = false
    @State private var goalDraft = ""
    @State private var choosingDrink = false

    var body: some View {
        PrfPage(title: "Water", id: "waterSettingsPage") {
            PrfTitle(title: "Water")
            VStack(spacing: 0) {
                if water.hasGoal {
                    PrfControlRow(title: "Daily goal") {
                        PrfStepper(value: WaterEntrySheet.text(for: goal, unit: water.unit), unit: water.unit.label,
                                   label: "Daily goal", canDown: goal > range.lowerBound, canUp: goal < range.upperBound,
                                   width: 72, id: "waterGoalStepper",
                                   down: { water.setGoal(max(range.lowerBound, goal - step)) },
                                   up: { water.setGoal(min(range.upperBound, goal + step)) })
                    }
                    PrfActionRow(title: "Type a goal", id: "waterGoalField") { typeGoal() }
                } else {
                    PrfActionRow(title: "Daily goal", value: "Off", id: "waterGoalField") { typeGoal() }
                }
                PrfControlRow(title: "Unit") {
                    PrfSegmented(options: WaterUnit.allCases, selected: water.unit, title: { $0.label }, label: "Unit",
                                 width: 120, ident: { "waterUnit-\($0.rawValue)" }) { water.setUnit($0) }
                }
                PrfActionRow(title: "Your drink", sub: "What one tap adds", value: water.drinkText, last: true,
                             id: "waterQuickAdd") { choosingDrink = true }
            }
            .padding(.top, 12)
        }
        .sheet(isPresented: $choosingDrink) { YourDrinkSheet() }
        .alert("Daily goal", isPresented: $typingGoal) {
            TextField(water.unit.label, text: $goalDraft)
                .keyboardType(.decimalPad)
            Button("Save") {
                if let value = WaterEntrySheet.parse(goalDraft), range.contains(value) { water.setGoal(value) }
            }
            .disabled(!range.contains(WaterEntrySheet.parse(goalDraft) ?? 0))
            if water.hasGoal {
                Button("Turn off goal") { water.clearGoal() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("From \(Int(range.lowerBound)) to \(Int(range.upperBound)) \(water.unit.label). These are the app’s limits, not advice on how much to drink.")
        }
    }

    private var goal: Double { water.unit.rounded(water.goalMilliliters) }

    /// The goal's limits in the display unit, inside `WaterStore.goalRange`.
    private var range: ClosedRange<Double> {
        let low = water.unit.amount(fromMilliliters: WaterStore.goalRange.lowerBound).rounded(.up)
        let high = water.unit.amount(fromMilliliters: WaterStore.goalRange.upperBound).rounded(.down)
        return low...max(low, high)
    }

    private var step: Double { water.unit == .ounces ? 4 : 100 }

    private func typeGoal() {
        goalDraft = water.hasGoal ? WaterEntrySheet.text(for: goal, unit: water.unit) : ""
        typingGoal = true
    }
}

// MARK: - Body

/// Height and weight, named as its row on the profile is; Measurements and
/// Calculators are that row's neighbours, not repeated here. Weight opens
/// Body; height comes from Apple Health or the calculators.
struct PrfBodyPage: View {
    @AppStorage(Units.key) private var unitRaw = WeightUnit.lb.rawValue
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var accessChoice = ""
    @State private var numbers = BodyNumbers.shared

    var body: some View {
        let unit = WeightUnit(rawValue: unitRaw) ?? .lb
        PrfPage(title: "Height and weight", id: "bodySettings") {
            PrfTitle(title: "Height and weight")
            VStack(spacing: 0) {
                if connected {
                    PrfLinkRow(title: "Weight", value: PrfBodyText.weightLb(numbers).map { PrfBodyText.weight($0, unit: unit) } ?? "Add",
                               id: "bodyWeight") {
                        BodyPage()
                    }
                }
                PrfRowLabel(title: "Height", value: PrfBodyText.heightCm(numbers).map { PrfBodyText.height($0, unit: unit) } ?? "Not set",
                            chevron: false, last: true)
                    .accessibilityIdentifier("bodyHeight")
            }
            .padding(.top, 12)
            PrfNote(text: "Height comes from Apple Health or the calculators")
        }
        .task {
            guard connected else { return }
            await numbers.refresh()
        }
    }

    private var connected: Bool {
        _ = accessChoice
        return ExternalAccess.featuresOn
    }
}

// MARK: - Privacy and terms

/// The facts, not the document (p-legal), then the whole document.
struct PrfLegalPage: View {
    enum Kind { case privacy, terms }
    let kind: Kind
    @State private var store = Store.shared
    @Environment(\.openURL) private var openURL

    private var facts: [(PrfGlyph, String, String)] {
        switch kind {
        case .privacy:
            return [(.lock, "On this phone", "Workouts, body, settings"),
                    (.person, "No account", "Nothing to sign in to"),
                    (.shield, "No ads, no tracking", "Nothing is sold"),
                    (.heart, "Apple Health", "Only what you allow")]
        case .terms:
            var rows: [(PrfGlyph, String, String)] = [(.doc, "Apple’s standard terms", "App Store license")]
            if store.isPro { rows.append((.star, "Subscriptions", "Cancel any time in Settings")) }
            rows.append((.restore, "Refunds", "Through Apple"))
            return rows
        }
    }

    var body: some View {
        let privacy = kind == .privacy
        let rows = facts
        PrfPage(title: privacy ? "Privacy" : "Terms of use", id: privacy ? "privacyPolicyView" : "termsPage") {
            PrfTitle(title: privacy ? "Privacy" : "Terms of use")
            VStack(spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    PrfRowLabel(glyph: rows[i].0, title: rows[i].1, sub: rows[i].2, chevron: false, last: i == rows.count - 1)
                }
            }
            .padding(.top, 12)
            Group {
                if privacy {
                    if let url = Legal.privacyURL {
                        Button { openURL(url) } label: { PrfGreyKeyLabel(title: "Read the full policy") }
                            .buttonStyle(PrfPress())
                    } else {
                        NavigationLink { PrivacyPolicyView() } label: { PrfGreyKeyLabel(title: "Read the full policy") }
                            .buttonStyle(PrfPress())
                    }
                } else if let url = Legal.termsURL {
                    Button { openURL(url) } label: { PrfGreyKeyLabel(title: "Read the full terms") }
                        .buttonStyle(PrfPress())
                }
            }
            .accessibilityIdentifier("legalDocument")
            .modifier(PrfGutter())
            .padding(.top, 20)
        }
    }
}

/// A neutral key's label: white words on the raised fill.
struct PrfGreyKeyLabel: View {
    let title: String
    var height: CGFloat = BruutButton.secondaryHeight
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Text(title)
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Capsule().fill(BruutColor.raised))
            .contentShape(.capsule)
    }
}

// MARK: - Edit profile

/// Your photo and the name Bruut calls you (p-edit). The photo comes from
/// your library through the system picker (no permission prompt), then the
/// circular crop. Nothing is saved until Save.
struct PrfEditProfilePage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.navRoom) private var navRoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @AppStorage("userName") private var savedName = ""
    @State private var photos = ProfilePhotoStore.shared
    @State private var name = ""
    /// The name's field holds the saved name.
    @State private var ready = false
    @State private var pick: PhotosPickerItem?
    /// A picked photo, decoded and upright, waiting to be cropped.
    @State private var cropping: UIImage?
    /// The cropped photo, waiting for Save.
    @State private var pending: (image: UIImage, jpeg: Data)?
    /// Remove photo was tapped; Save goes back to the initials.
    @State private var removing = false
    @State private var loading = false
    @State private var problem: String?
    @State private var height: CGFloat = 874
    @FocusState private var typing: Bool

    static let nameLimit = 40

    /// Something Save would keep. The name's field fills from the saved one
    /// as the page opens (`ready`), so an untouched page is never dirty.
    private var isDirty: Bool {
        pending != nil || (removing && photos.image != nil) || (ready && Self.kept(name) != Self.kept(savedName))
    }

    /// The name as Save keeps it.
    static func kept(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(nameLimit))
    }

    private var shown: UIImage? {
        if let pending { return pending.image }
        return removing ? nil : photos.image
    }

    var body: some View {
        let small = height < 700
        let side: CGFloat = small ? 96 : 112
        PrfPage(title: "Edit profile", id: "editProfilePage", isDirty: isDirty) {
            PrfTitle(title: "Edit profile")
            VStack(spacing: 14) {
                PhotosPicker(selection: $pick, matching: .images) { [shown, name, loading] in
                    ZStack {
                        if let shown {
                            Image(uiImage: shown)
                                .resizable()
                                .scaledToFill()
                                .frame(width: side, height: side)
                                .clipShape(.circle)
                        } else {
                            ProfileMonogram(name: name, size: side)
                        }
                        if loading {
                            Circle().fill(BruutColor.page.opacity(0.6))
                            ProgressView().tint(BruutColor.text)
                        }
                    }
                    .frame(width: side, height: side)
                    .contentShape(.circle)
                }
                .buttonStyle(BruutPressStyle())
                .disabled(loading)
                .accessibilityLabel(shown == nil ? "Profile photo, none" : "Profile photo")
                .accessibilityHint("Choose a photo")
                .accessibilityIdentifier("editProfilePhoto")

                PhotosPicker(selection: $pick, matching: .images) {
                    PrfGreyKeyLabel(title: shown == nil ? "Choose photo" : "Choose another photo", height: 44)
                }
                .buttonStyle(PrfPress())
                .disabled(loading)
                .accessibilityIdentifier("choosePhoto")

                if shown != nil {
                    Button {
                        Feel.selection()
                        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
                            pending = nil
                            removing = true
                        }
                    } label: {
                        Text("Remove photo")
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.redText)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(PrfPress())
                    .accessibilityIdentifier("removePhoto")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, small ? 16 : 20)
            .padding(.top, small ? 12 : 16)

            if let problem {
                PrfNote(text: problem, top: 12, color: BruutColor.redText)
            }

            PrfSection(title: "Name", top: small ? 20 : 24)
            TextField("", text: $name, prompt: Text("Your name").foregroundStyle(BruutColor.grey2))
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($typing)
                .font(BruutFont.text(17, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .tint(BruutColor.red)
                .padding(.horizontal, 16)
                .frame(minHeight: small ? 48 : 52)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BruutColor.surface))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BruutColor.rim2, lineWidth: 1) }
                .onChange(of: name) { _, new in
                    if new.count > Self.nameLimit { name = String(new.prefix(Self.nameLimit)) }
                }
                .accessibilityLabel("Name")
                .accessibilityIdentifier("profileName")
                .padding(.horizontal, small ? 16 : 20)
                .padding(.top, 4)
            PrfNote(text: "Photo and name stay on this phone", top: 12)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Save") { save() }
                .buttonStyle(BruutSecondaryStyle(height: PrfMetrics(small: small).key))
                .disabled(loading)
                .padding(.horizontal, small ? 16 : 20)
                .padding(.top, 8)
                // Docked above the floating nav, 12 pt clear of it.
                .padding(.bottom, navRoom > 0 ? navRoom - 8 : small ? 8 : 4)
                .background(BruutColor.page.ignoresSafeArea(edges: .bottom))
                .accessibilityIdentifier("saveProfile")
        }
        .onGeometryChange(for: CGFloat.self) { p in
            p.size.height + p.safeAreaInsets.top + p.safeAreaInsets.bottom
        } action: { h in
            height = h
        }
        .fullScreenCover(isPresented: Binding(get: { cropping != nil }, set: { if !$0 { cropping = nil } })) {
            if let cropping {
                NavigationStack {
                    ProfilePhotoCropper(image: cropping) {
                        self.cropping = nil
                    } onUse: { image, jpeg in
                        pending = (image, jpeg)
                        removing = false
                        self.cropping = nil
                        Feel.selection()
                    }
                    .navigationTitle("Move and scale")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
        .onAppear {
            if !ready {
                name = savedName
                ready = true
            }
            Task { await photos.load() }
        }
        .onChange(of: pick) { _, item in
            if let item { open(item) }
        }
    }

    /// Reads the picked photo and opens the crop. HEIC, big and rotated
    /// photos are decoded upright at a working size, off the main actor.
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
                cropping = try await ProfilePhotoCodec.decodeInBackground(data)
            } catch {
                problem = "That photo couldn’t be opened"
                Feel.error()
            }
        }
    }

    private func save() {
        typing = false
        savedName = Self.kept(name)
        do {
            if let pending {
                try photos.save(image: pending.image, jpeg: pending.jpeg)
            } else if removing {
                photos.delete()
            }
            Feel.success()
            dismiss()
        } catch {
            problem = "The photo couldn’t be saved. Free some space and try again"
            Feel.error()
        }
    }
}
