import CoreImage.CIFilterBuiltins
import SwiftUI

/// A routine as it travels in a link: lifts with sets, reps and rest.
/// Weights only go along if the sender turns them on.
nonisolated struct SharedRoutine: Codable, Identifiable, Equatable {
    nonisolated struct Item: Codable, Equatable {
        var id: String
        var name: String
        var sets: Int
        var reps: Int
        var rest: Int
        var weight: Int?
        var repStyle: RepStyle? = nil
    }

    var name: String
    var from: String
    var items: [Item]
    var id: String { name + from }

    /// Until Bruut has its own domain for universal links, links use the
    /// app's URL scheme, which opens Bruut when it's installed.
    static let scheme = "bruut"

    var url: URL? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        let code = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        var c = URLComponents()
        c.scheme = Self.scheme
        c.host = "routine"
        c.queryItems = [URLQueryItem(name: "d", value: code)]
        guard let url = c.url, SharedRoutine(url: url) == self else { return nil }
        return url
    }

    init(name: String, from: String, items: [Item]) {
        self.name = name; self.from = from; self.items = items
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme, url.host == "routine", url.absoluteString.utf8.count <= 131_072,
              var code = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "d" })?.value
        else { return nil }
        code = code.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while code.count % 4 != 0 { code += "=" }
        guard let data = Data(base64Encoded: code),
              let r = try? JSONDecoder().decode(SharedRoutine.self, from: data),
              (1...40).contains(r.items.count),
              Set(r.items.map(\.id)).count == r.items.count, r.items.allSatisfy({ item in
                  // Limits for an imported payload only. Do not allocate an
                  // unbounded number of set rows or overflow volume maths.
                  !item.id.isEmpty && !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                  (1...100).contains(item.sets) && (1...1_000).contains(item.reps) &&
                  (0...3_600).contains(item.rest) && (0...100_000).contains(item.weight ?? 0) &&
                  (item.repStyle?.isValid(count: item.sets) ?? true) &&
                  (item.repStyle?.kind != .paced || item.repStyle?.isSetup == true) && item.repStyle == item.repStyle?.shared &&
                  (item.repStyle.map { item.reps >= $0.low && item.reps <= $0.high } ?? true)
              })
        else { return nil }
        self = r
    }

    /// Signed with the name given in onboarding. UI tests keep the demo's.
    @MainActor static var sender: String {
        if Motion.uiTesting { return "Sam" }
        let name = (UserDefaults.standard.string(forKey: "userName") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "A friend" : name
    }
}

/// Freeze only the fields the preview can share. Never fall back from a
/// program day to the separate plan held by an idle workout session.
struct RoutineShareSelection: Identifiable {
    let id = UUID()
    private let snapshot: SharedRoutine?
    let source: String

    @MainActor init(preview: TodayWorkout?, session: WorkoutSession) {
        source = preview.map { $0.isProgramDay ? "Program day" : "My plan" } ?? "Workout in progress"
        snapshot = Self.capture(preview, session: session)
    }

    /// A personal pace stays on this phone; a build 19 setup travels.
    private static func shareable(_ style: RepStyle?) -> RepStyle? {
        guard let style, style.kind != .paced || style.isSetup else { return nil }
        return style.shared
    }

    /// Keep exercise names intact. The receiving sheet cannot distinguish
    /// added, assisted or per-hand weights from a total load.
    @MainActor private static func canDescribeLoad(_ lift: Lift) -> Bool {
        !lift.isPair && lift.equipment != .bodyweight &&
        lift.equipment != .assisted && lift.equipment != .weighted
    }

    @MainActor private static func capture(_ preview: TodayWorkout?, session: WorkoutSession) -> SharedRoutine? {
        guard ExternalAccess.featuresOn, !session.hasStoppedWork, !session.shorterToday else { return nil }
        // The preview groups supersets and hides duplicate occurrence IDs.
        // A link has only one independent rest per lift.
        let day = preview?.isProgramDay == true ? preview : nil
        let ids = (preview?.items.map { $0.lift.id } ?? session.lifts.map(\.id))
        let visible = Set(ids)
        let pairs = day?.pairs ?? session.pairs
        guard visible.count == ids.count,
              !pairs.contains(where: { visible.contains($0.key) && visible.contains($0.value) }) else { return nil }
        var rows: [SharedRoutine.Item] = []
        if let preview {
            guard !session.isActive else { return nil }
            for item in preview.items {
                guard let first = item.sets.first,
                      item.sets.allSatisfy({ !$0.allOut && $0.reps == first.reps }) else { return nil }
                // PlannedSet has only one rep count. Check both sides of
                // the plan Start opens before promising equal reps.
                if !preview.isProgramDay && item.lift.unilateral {
                    let actual = WorkoutSession.planned(item.lift, readiness: nil).sets
                    guard actual.count == item.sets.count,
                          actual.allSatisfy({ $0.reps == first.reps && $0.repsRight == first.reps }) else { return nil }
                }
                let uniform = canDescribeLoad(item.lift) && item.sets.allSatisfy { $0.weight == first.weight }
                rows.append(.init(id: "slot-\(rows.count)", name: item.lift.name, sets: item.sets.count,
                                  reps: first.reps, rest: WorkoutSession.baseRest(for: item.lift).seconds, weight: uniform ? first.weight : nil,
                                  repStyle: Self.shareable(item.lift.repStyle)))
            }
        } else {
            guard session.isActive, session.hasShareableProgramTargets else { return nil }
            for lift in session.lifts {
                guard let sets = session.sets[lift.id], let first = sets.first, sets.count == lift.sets,
                      sets.allSatisfy({ $0.reps == lift.reps && $0.repsRight == (lift.unilateral ? lift.reps : nil) }) else { return nil }
                // A typed load must equal the wire value in whole pounds,
                // even when both numbers round to the same local display.
                let exact = canDescribeLoad(lift) && sets.allSatisfy {
                    $0.weight == first.weight && $0.enteredLoad?.matchesTarget(pounds: $0.weight, displayUnit: "lb") != false
                }
                rows.append(.init(id: "slot-\(rows.count)", name: lift.name, sets: sets.count,
                                  reps: lift.reps, rest: WorkoutSession.baseRest(for: lift).seconds, weight: exact ? first.weight : nil,
                                  repStyle: Self.shareable(lift.repStyle)))
            }
        }
        return SharedRoutine(name: preview?.name ?? session.title, from: SharedRoutine.sender, items: rows)
    }

    var canIncludeWeights: Bool {
        guard let snapshot, !snapshot.items.isEmpty else { return false }
        return snapshot.items.allSatisfy { (1...100_000).contains($0.weight ?? -1) }
    }

    @MainActor func routine(weights: Bool) -> SharedRoutine? {
        guard ExternalAccess.featuresOn, var result = snapshot, result.from == SharedRoutine.sender else { return nil }
        if weights {
            guard canIncludeWeights else { return nil }
        } else {
            for i in result.items.indices { result.items[i].weight = nil }
        }
        return result
    }
}

/// Share today's routine by QR, Messages, AirDrop or a copied link. A form
/// sheet (design-system.md §3): the system inline bar with Cancel on the
/// leading side, the QR and the weights switch on boards, and Share link as
/// the primary at the foot.
struct ShareRoutineSheet: View {
    let selection: RoutineShareSelection
    @Environment(\.dismiss) private var dismiss
    @State private var weights = false
    @State private var showingCode = false

    var body: some View {
        let routine = selection.routine(weights: weights)
        let link = routine?.url
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g3) {
                    if let routine, let link {
                        Text(verbatim: "\(selection.source) · \(routine.name)").tTitle()
                        Text(verbatim: "Shared by \(routine.from)").tSub()
                        Text("Links include names as written, even if they contain numbers. Only working sets are listed. One-sided lifts show reps per side.").tSub()
                        if selection.canIncludeWeights {
                            weightsBoard
                        } else {
                            Text("Some weights are missing or cannot be represented accurately. All weight fields are omitted.").tSub()
                        }
                        ForEach(routine.items, id: \.id) { item in
                            if let style = item.repStyle { Text(verbatim: style.summary).tSub() }
                            let load = item.weight.map { " · \($0) lb" } ?? ""
                            Text(verbatim: "\(item.name) · \(item.sets) × \(item.reps) · \(item.rest) s rest\(load)")
                                .tSub()
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        // Maximum byte payload for a version 40 QR code at level M.
                        if link.absoluteString.utf8.count <= 2331 {
                            Button(showingCode ? "Hide QR code" : "Show QR code") { showingCode.toggle() }
                                .buttonStyle(.sprint(.secondary, .medium))
                            if showingCode { code(link, count: routine.items.count) }
                        } else {
                            Text("This routine is too long for a QR code. Use Share link.").tSub()
                        }
                    } else {
                        Text("This preview cannot be shared accurately as a routine link.").tSub()
                        if weights { weightsBoard }
                    }
                }
                .padding(.horizontal, Space.gutter)
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g4)
            }
            .scrollIndicators(.hidden)
            .background(Sprint.bg)
            .navigationTitle("Share routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let routine, let link {
                    ShareLink(item: link, subject: Text(verbatim: routine.name), message: Text("Preview my \(routine.name) on Bruut")) {
                        Label("Share link", systemImage: "square.and.arrow.up")
                    }
                    .id(link)
                    .buttonStyle(.sprint(.primary))
                    .accessibilityIdentifier("shareRoutine")
                    .padding(.horizontal, Space.gutter)
                    .padding(.vertical, Space.g2)
                    .background(Sprint.bg)
                }
            }
        }
        .bruutSheet([.large])
    }

    /// The QR on its board, with what travels in it.
    private func code(_ url: URL, count: Int) -> some View {
        Board("Scan") {
            Text("\(count) \(count == 1 ? "lift" : "lifts")")
                .boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(spacing: Space.g2) {
                QRCode(text: url.absoluteString)
                    .frame(width: 168, height: 168)
                    .accessibilityLabel("QR code for this routine")
                Text("Scan with the iPhone camera. Sets, reps and rest go along.").tCap()
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(14)
        }
    }

    /// Whether your weights go along: off by default. On reads green.
    private var weightsBoard: some View {
        Toggle(isOn: Binding(get: { weights }, set: { enabled in
            showingCode = false
            weights = enabled
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Include my weights").tTitle()
                Text(weights ? "Weights are sent in whole pounds. Kilogram displays are rounded." : "Weight fields are omitted.").tSub()
            }
        }
        .tint(Sprint.done)
        .padding(.horizontal, 14)
        .frame(minHeight: 64)
        .boardCard()
        .accessibilityIdentifier("includeWeights")
    }
}

/// QR code drawn on the phone with Core Image.
struct QRCode: View {
    let text: String

    var body: some View {
        if let image = Self.make(text) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .padding(10)
                .background(Color.white, in: .rect(cornerRadius: 12))
        }
    }

    static func make(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let out = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(out, from: out.extent)
        else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// Preview only until a received routine can be saved and selected reliably.
/// Keep this view independent of the workout session and all training stores.
struct ReceivedRoutineView: View {
    @Environment(\.dismiss) private var dismiss
    let routine: SharedRoutine

    private static let notice = "Preview only. Saving a shared routine or using it as today’s plan is temporarily unavailable. Your plan stays unchanged."

    private static func detail(_ item: SharedRoutine.Item) -> String {
        guard let weight = item.weight else { return "No weight shared" }
        return "Shared weight of \(Units.text(weight))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g6) {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Text(Self.notice)
                            .tTitle()
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("sharedRoutinePreviewOnly")
                        Text("Shared details are unverified. Weights can differ between machines.").tSub()
                        Text("Shared by \(routine.from)").tCap()
                        Text(verbatim: routine.name)
                            .font(.displayScreen)
                            .textCase(.uppercase)
                            .lineLimit(2)
                            .minimumScaleFactor(0.75)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Board("Lifts") {
                        Text("\(routine.items.count)").boardTag(14).foregroundStyle(Sprint.muted)
                    } content: {
                        VStack(spacing: 0) {
                            ForEach(Array(routine.items.enumerated()), id: \.offset) { i, item in
                                itemRow(item, divider: i < routine.items.count - 1)
                            }
                        }
                    }
                }
                .sprintScreen()
            }
            .background(Sprint.bg)
            .navigationTitle("Routine preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .bruutSheet([.large])
    }

    private func itemRow(_ item: SharedRoutine.Item, divider: Bool) -> some View {
        return HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.name).tTitle()
                if let style = item.repStyle { Text(verbatim: style.summary).tSub() }
                Text(Self.detail(item)).tSub()
                Text("Rest \(item.rest) seconds").tSub()
            }
            Spacer(minLength: Space.g2)
            Text("\(item.sets) × \(item.reps)").font(.numeralStat)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .accessibilityElement(children: .combine)
    }
}
