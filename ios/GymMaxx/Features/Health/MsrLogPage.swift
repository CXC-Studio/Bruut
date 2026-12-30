import AVFoundation
import PhotosUI
import SwiftUI

// Logging measurements: show weight, waist and body fat before the optional
// photo. Save writes what was typed as one dated entry.

// MARK: - What is typed

/// A row of the list: body weight, or a place the tape goes.
nonisolated enum MsrRow: Hashable, Identifiable, Sendable {
    case weight
    case site(BodySite)

    /// Top to bottom, as on the page.
    static let all: [MsrRow] = [.weight] + MsrWords.sites.map { .site($0) }

    var id: String {
        switch self {
        case .weight: "weight"
        case .site(let s): s.rawValue
        }
    }

    var title: String {
        switch self {
        case .weight: "Body weight"
        case .site(let s): MsrWords.title(s)
        }
    }

    func symbol(_ units: BodyUnits) -> String {
        switch self {
        case .weight: units.massSymbol
        case .site(let s): units.symbol(for: s)
        }
    }

    func spokenUnit(_ units: BodyUnits) -> String {
        switch self {
        case .weight: units.massSpoken
        case .site(let s): MsrWords.spokenUnit(s, units)
        }
    }

    /// The row under this one; nil on the last.
    var next: MsrRow? {
        guard let i = Self.all.firstIndex(of: self), i + 1 < Self.all.count else { return nil }
        return Self.all[i + 1]
    }
}

/// The numbers typed so far, in the unit on screen. A row nobody typed in
/// stays empty and is never saved.
nonisolated struct MsrForm: Equatable, Sendable {
    let units: BodyUnits
    private var drafts: [MsrRow: BodyDraft] = [:]

    init(units: BodyUnits) { self.units = units }

    func text(_ row: MsrRow) -> String { drafts[row]?.text ?? "" }
    func isEmpty(_ row: MsrRow) -> Bool { text(row).isEmpty }

    /// A key on the pad. False when it did nothing.
    @discardableResult
    mutating func press(_ key: String, in row: MsrRow) -> Bool {
        var draft = drafts[row] ?? BodyDraft(nil)
        if key == "⌫", draft.text.isEmpty { return false }
        let took = draft.press(key)
        drafts[row] = draft.text.isEmpty ? nil : draft
        return took
    }

    /// A step key (build 29's set pad): moves the row's number by `step`,
    /// from `start` (the last one kept) when nothing is typed yet.
    mutating func nudge(_ step: Double, in row: MsrRow, from start: Double?) {
        var draft = drafts[row] ?? BodyDraft(start)
        draft.nudge(step)
        drafts[row] = draft
    }

    /// Repeating a measurement requires its own tap. A new digit replaces it.
    mutating func usePrevious(_ value: Double, in row: MsrRow) {
        guard isEmpty(row), value.isFinite, value > 0 else { return }
        drafts[row] = BodyDraft(value)
    }

    /// Kilograms, centimetres or percent; nil when empty or out of range.
    func stored(_ row: MsrRow) -> Double? {
        guard let v = drafts[row]?.value else { return nil }
        switch row {
        case .weight:
            let kg = units.kilograms(v)
            return BodyLimits.isValidWeight(kg) ? kg : nil
        case .site(let s):
            let value = units.stored(v, site: s)
            return BodyLimits.isValid(value, site: s) ? value : nil
        }
    }

    /// Typed, but not a number this row can hold.
    func isBad(_ row: MsrRow) -> Bool { !isEmpty(row) && stored(row) == nil }

    var hasNumbers: Bool { !drafts.isEmpty }
    var firstBad: MsrRow? { MsrRow.all.first { isBad($0) } }
    var weightKg: Double? { stored(.weight) }

    var measurements: [BodySite: Double] {
        var out: [BodySite: Double] = [:]
        for site in MsrWords.sites { out[site] = stored(.site(site)) }
        return out
    }

    /// "45–881 lb".
    func rangeText(_ row: MsrRow) -> String {
        switch row {
        case .weight: return BodyLimits.weightRangeText(units)
        case .site(let s):
            let r = s.validRange
            let low = BodyFormat.trimmed(units.shown(r.lowerBound, site: s))
            let high = BodyFormat.trimmed(units.shown(r.upperBound, site: s))
            return MsrWords.amount("\(low)–\(high)", units.symbol(for: s))
        }
    }

    /// The screenshot walk's list, filled in (-screen measureFilled).
    static func sample(_ units: BodyUnits) -> MsrForm {
        var form = MsrForm(units: units)
        let typed: [(MsrRow, String)] = [
            (.weight, "183.8"), (.site(.waist), "33.2"), (.site(.bodyFat), "17.6"), (.site(.neck), "15.7"),
            (.site(.shoulders), "49.5"), (.site(.chest), "42.1"), (.site(.leftArm), "15.4"), (.site(.rightArm), "15.5"),
            (.site(.leftForearm), "12.1"), (.site(.rightForearm), "12.3"), (.site(.abdomen), "34.6"), (.site(.hips), "39"),
            (.site(.leftThigh), "23.4"), (.site(.rightThigh), "23.5"), (.site(.leftCalf), "15.1"), (.site(.rightCalf), "15.2"),
        ]
        for (row, text) in typed {
            for key in text { form.press(String(key), in: row) }
        }
        return form
    }
}

// MARK: - The page

/// Add photo, then every measurement on its own row. Tap a row to type;
/// Next goes to the row under it. Save keeps what was typed, under today.
struct MsrLogPage: View {
    private let store: BodyStore
    @State private var photos = BodyPhotoStore.shared
    @State private var form: MsrForm
    @State private var editing: MsrRow?
    /// The weigh-in a failed save already wrote, so trying again corrects it.
    @State private var weightID: UUID?
    @State private var failedSave = false

    /// Today's photo as shown, and what Save does with it.
    @State private var photo: UIImage?
    @State private var newPhoto: Data?
    @State private var removesPhoto = false
    @State private var photoProblem: String?
    @State private var choosing = false
    @State private var picking = false
    @State private var shooting = false
    @State private var cameraOff = false
    @State private var picked: PhotosPickerItem?

    @State private var m = BruutMetrics.phone
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.navRoom) private var navRoom
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `start` opens the pad on that row.
    init(start: BodySite? = nil) {
        let store = BodyStore.shared
        self.store = store
        let units = store.units
        let screen = Motion.uiTesting ? UserDefaults.standard.string(forKey: "screen") : nil
        _form = State(initialValue: screen == "measureFilled" ? MsrForm.sample(units) : MsrForm(units: units))
        var row: MsrRow? = start.map { MsrRow.site($0) }
        if screen == "measurePad" { row = .weight }
        _editing = State(initialValue: row)
    }

    private var day: String { BodyPhotoStore.key(Date.now) }
    private var changesPhoto: Bool { newPhoto != nil || removesPhoto }
    private var hasChanges: Bool { form.hasNumbers || changesPhoto }
    private var canSave: Bool { hasChanges && form.firstBad == nil }

    var body: some View {
        ScrollViewReader { proxy in
            PrgPage(title: "Measure", identifier: "measureLogPage", isDirty: hasChanges, action: { saveKey }, content: {
                PrgTitleBlock(label: "Today", title: "Measure", m: m)
                    .padding(.horizontal, m.gutter)
                if let photoProblem {
                    PrgNote(text: photoProblem, color: BruutColor.redText)
                        .padding(.horizontal, m.gutter)
                        .padding(.top, 8)
                }
                if failedSave {
                    BodySaveWarning(changedUnits: form.units != store.units)
                        .padding(.horizontal, m.gutter)
                        .padding(.top, 8)
                }
                VStack(spacing: 0) {
                    ForEach(MsrRow.all) { row in
                        listRow(row).id(row)
                        if row == .site(.bodyFat) { photoCard }
                    }
                }
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 8 : 12)
            })
            // The docked pad leaves the nav's room itself.
            .environment(\.navRoom, editing == nil ? navRoom : 0)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let editing {
                    dock(editing)
                        .environment(\.navRoom, navRoom)
                        // A row under the pad fades out, as in the logger.
                        .overlay(alignment: .top) {
                            LinearGradient(colors: [BruutColor.page.opacity(0), BruutColor.page], startPoint: .top, endPoint: .bottom)
                                .frame(height: 24)
                                .offset(y: -24)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: .bottom))
                }
            }
            .onChange(of: editing) { _, now in
                guard let now else { return }
                withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
                    proxy.scrollTo(now, anchor: .center)
                }
            }
            .task {
                if let editing { proxy.scrollTo(editing, anchor: .center) }
            }
        }
        .prgMetrics($m)
        .confirmationDialog("Photo", isPresented: $choosing, titleVisibility: .hidden) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take photo") { openCamera() }
            }
            Button("Choose from Photos") { picking = true }
            if photo != nil {
                Button("Remove photo", role: .destructive) { removePhoto() }
            }
            Button("Cancel", role: .cancel) {}
        }
        .photosPicker(isPresented: $picking, selection: $picked, matching: .images)
        .fullScreenCover(isPresented: $shooting) {
            MsrCamera { taken in use(taken) }
                .ignoresSafeArea()
        }
        .alert("Camera is off for Bruut", isPresented: $cameraOff) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .onChange(of: picked) { _, item in
            if let item { open(item) }
        }
        .task {
            // Today's photo, when there is one already.
            guard photo == nil, !changesPhoto, let found = await photos.image(day, maxSide: 600) else { return }
            if !changesPhoto { photo = found }
        }
        .onAppear { Feel.prepareLogger() }
    }

    private var saveKey: some View {
        BruutHeaderAction(title: "Save", enabled: canSave) { save() }
            .accessibilityIdentifier("measureSave")
    }

    // MARK: Photo

    private var photoCard: some View {
        Button {
            Feel.selection()
            editing = nil
            choosing = true
        } label: {
            HStack(spacing: 12) {
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 60, height: 80)
                        .clipShape(.rect(cornerRadius: 10, style: .continuous))
                    Text("Photo added")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Spacer(minLength: 4)
                    BruutEndChevron()
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Add photo", systemImage: "plus")
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                        Text(MsrWords.photosStay)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                }
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(photo == nil ? "Add photo" : "Progress photo added")
        .accessibilityValue(photo == nil ? MsrWords.photosStay : "")
        .accessibilityHint(photo == nil ? "Takes or chooses a photo" : "Replaces or removes it")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("measurePhoto")
    }

    private func openCamera() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            shooting = true
        case .notDetermined:
            Task {
                if await AVCaptureDevice.requestAccess(for: .video) { shooting = true }
            }
        default:
            cameraOff = true
        }
    }

    private func open(_ item: PhotosPickerItem) {
        photoProblem = nil
        Task {
            defer { picked = nil }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let found = try? await ProfilePhotoCodec.decodeInBackground(data) else {
                photoProblem = "That photo couldn’t be opened"
                Feel.error()
                return
            }
            use(found)
        }
    }

    private func use(_ image: UIImage) {
        guard let made = BodyPhotoStore.prepare(image) else {
            photoProblem = "That photo couldn’t be opened"
            Feel.error()
            return
        }
        photoProblem = nil
        photo = made.image
        newPhoto = made.jpeg
        removesPhoto = false
        Feel.selection()
    }

    private func removePhoto() {
        photo = nil
        newPhoto = nil
        removesPhoto = photos.has(day)
        Feel.selection()
    }

    // MARK: Rows

    private func listRow(_ row: MsrRow) -> some View {
        let on = editing == row
        let typed = form.text(row)
        let hint = last(row)?.text
        let bad = form.isBad(row) && !on
        let symbol = row.symbol(form.units)
        return Button {
            Feel.selection()
            show(on ? nil : row)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(row.title)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                Spacer(minLength: 12)
                if typed.isEmpty {
                    // Small, grey and named: what you had last time, not
                    // what Save will keep.
                    Text(hint.map { "Last \(MsrWords.amount($0, symbol))" } ?? "Add")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(MsrWords.figure(typed, symbol))
                            .font(BruutFont.text(17, .semibold, type))
                            .foregroundStyle(bad ? BruutColor.redText : BruutColor.text)
                            .monospacedDigit()
                        if let unit = MsrWords.unitApart(symbol) {
                            Text(unit)
                                .font(BruutFont.text(13, .semibold, type))
                                .foregroundStyle(BruutColor.grey2)
                        }
                    }
                }
            }
            .lineLimit(type.isAccessibilitySize ? nil : 2)
            .minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, minHeight: max(44, m.prgRow1))
            .background {
                if on { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BruutColor.raised).padding(.horizontal, -10) }
            }
            .overlay {
                if on { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(BruutColor.text, lineWidth: 1.5).padding(.horizontal, -10) }
            }
            .overlay(alignment: .bottom) {
                if row.next != nil, !on { BruutColor.hair.frame(height: 1) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.title)
        .accessibilityValue(spoken(row))
        .accessibilityHint("Opens the number pad")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("measureRow-\(row.id)")
    }

    /// The last number kept for a row, as you see it, and its day.
    private func last(_ row: MsrRow) -> (text: String, date: Date)? {
        switch row {
        case .weight:
            return store.latest.map { (BodyFormat.one(form.units.mass($0.value)), $0.date) }
        case .site(let s):
            return store.latest(s).map { (BodyFormat.one(form.units.shown($0.value, site: s)), $0.date) }
        }
    }

    private func spoken(_ row: MsrRow) -> String {
        let unit = row.spokenUnit(form.units)
        let typed = form.text(row)
        if !typed.isEmpty { return "\(typed) \(unit)" }
        return last(row).map { "Empty, last \($0.text) \(unit)" } ?? "Empty"
    }

    private func show(_ row: MsrRow?) {
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { editing = row }
    }

    // MARK: The pad

    /// Build 29: the set pad. This row and the next on top, the last
    /// number kept (or the range, in red) under them, Next to the next row.
    private func dock(_ row: MsrRow) -> some View {
        let bad = form.isBad(row)
        let step = row == .weight ? SetPadRules.bodyWeightStep : 0.1
        var fields = [PadField(id: row.id, label: "\(row.title) · \(row.symbol(form.units))".uppercased(),
                               value: form.text(row), active: true, placeholder: form.isEmpty(row),
                               spoken: "\(row.title), \(spoken(row))", identifier: "measurePadValue")]
        if let next = row.next {
            fields.append(PadField(id: next.id, label: "\(next.title) · \(next.symbol(form.units))".uppercased(),
                                   value: form.text(next), placeholder: form.isEmpty(next),
                                   spoken: "\(next.title), \(spoken(next))"))
        }
        return SetPad(fields: fields, pick: { id in
                          if let to = MsrRow.all.first(where: { $0.id == id }), to != row {
                              Feel.selection()
                              show(to)
                          }
                      },
                      decimal: true, steps: form.isEmpty(row) ? nil : (down: "−\(Units.trim(step))", up: "+\(Units.trim(step))"),
                      stepsSpoken: (down: "Take off \(Units.trim(step))", up: "Add \(Units.trim(step))"),
                      next: (title: row.next == nil ? "Done" : "Next", detail: row.next?.title),
                      nextID: row.next == nil ? "measureDone" : "measureNext",
                      hideID: row.next == nil ? "measureHide" : "measureDone",
                      small: m.small, tap: { key in
                          switch key {
                          case "next":
                              Feel.selection()
                              show(row.next)
                          case "hide":
                              Feel.selection()
                              show(nil)
                          case "down", "up":
                              guard !form.isEmpty(row) else { return }
                              form.nudge(key == "up" ? step : -step, in: row, from: nil)
                              Feel.selection()
                          default: press(key, row)
                          }
                      }) {
            if form.isEmpty(row), let previous = last(row), let value = Double(previous.text) {
                HStack(spacing: 8) {
                    PrgCaption(BodyDates.relative(previous.date, calendar: store.calendar))
                        .accessibilityIdentifier("measureLast")
                    Spacer(minLength: 4)
                    Button {
                        form.usePrevious(value, in: row)
                        Feel.selection()
                    } label: {
                        Text("Use \(MsrWords.amount(previous.text, row.symbol(form.units)))")
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                            .monospacedDigit()
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityLabel("Use \(previous.text) \(row.spokenUnit(form.units))")
                    .accessibilityHint("Copies the previous measurement into \(row.title)")
                    .accessibilityIdentifier("measureUseLast")
                }
            } else {
                PrgCaption(bad ? form.rangeText(row) : lastText(row), color: bad ? BruutColor.redText : BruutColor.grey1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("measureLast")
            }
        }
        .padding(.horizontal, m.gutter)
        .padding(.top, m.small ? 8 : 10)
        .clearsNav(else: 12)
        .background {
            BruutColor.surface
                .overlay(alignment: .top) { BruutColor.hair.frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("measurePad")
    }

    /// "Last 15.7 in · Dec 2".
    private func lastText(_ row: MsrRow) -> String {
        guard let last = last(row) else { return "First time" }
        return "Last \(MsrWords.amount(last.text, row.symbol(form.units))) · \(BodyDates.relative(last.date, calendar: store.calendar))"
    }

    private func press(_ key: String, _ row: MsrRow) {
        guard form.press(key, in: row) else { Feel.error(); return }
        if key == "⌫" { Feel.backspace() } else { Feel.key() }
    }

    // MARK: Save

    /// One entry: everything typed, at the same moment. The photo and the
    /// weigh-in can be written again safely, so a failed save can be
    /// tried again without doubling anything.
    private func save() {
        if let bad = form.firstBad {
            Feel.error()
            show(bad)
            return
        }
        let now = Date.now
        let units = form.units
        failedSave = false
        do {
            if let newPhoto {
                try photos.save(newPhoto, day: BodyPhotoStore.key(now))
            } else if removesPhoto {
                try photos.delete(day)
            }
        } catch {
            photoProblem = "The photo couldn’t be saved"
            Feel.error()
            return
        }
        var ok = units == store.units
        if ok, let kg = form.weightKg {
            if let weightID {
                ok = store.updateWeight(weightID, kilograms: kg, screenUnits: units)
            } else {
                weightID = store.addWeight(kilograms: kg, at: now, screenUnits: units)?.id
                ok = weightID != nil
            }
        } else if ok, let id = weightID {
            ok = store.deleteWeight(id, screenUnits: units)
            if ok { weightID = nil }
        }
        let sizes = form.measurements
        if ok, !sizes.isEmpty {
            ok = store.addMeasurements(sizes, at: now, screenUnits: units).count == sizes.count
        }
        guard ok else {
            failedSave = true
            show(nil)
            Feel.error()
            return
        }
        Feel.entered()
        dismiss()
    }
}
