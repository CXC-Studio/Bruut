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
        return c.url
    }

    init(name: String, from: String, items: [Item]) {
        self.name = name; self.from = from; self.items = items
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme, url.host == "routine",
              var code = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "d" })?.value
        else { return nil }
        code = code.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while code.count % 4 != 0 { code += "=" }
        guard let data = Data(base64Encoded: code),
              let r = try? JSONDecoder().decode(SharedRoutine.self, from: data),
              r.items.count <= 40
        else { return nil }
        self = r
    }

    /// Signed with the name given in onboarding. UI tests keep the demo's.
    @MainActor static var sender: String {
        if Motion.uiTesting { return "Skyler" }
        let name = (UserDefaults.standard.string(forKey: "userName") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "A friend" : name
    }

    @MainActor static func from(_ lifts: [Lift], name: String, weights: Bool) -> SharedRoutine {
        SharedRoutine(name: name, from: sender, items: lifts.map {
            Item(id: $0.id, name: $0.name, sets: $0.sets, reps: $0.reps, rest: $0.restSeconds, weight: weights ? $0.today : nil)
        })
    }
}

/// Share today's routine by QR, Messages, AirDrop or a copied link.
struct ShareRoutineSheet: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var weights = false

    private var routine: SharedRoutine { .from(session.lifts, name: session.title, weights: weights) }

    var body: some View {
        VStack(spacing: Space.g4) {
            HStack {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Share \(session.title)").tTitle()
                    Text("\(session.lifts.count) lifts with sets, reps and rest").tSub()
                }
                Spacer()
                IconButton(systemName: "xmark", label: "Close") { dismiss() }
            }
            if let url = routine.url {
                VStack(spacing: Space.g2) {
                    QRCode(text: url.absoluteString)
                        .frame(width: 168, height: 168)
                        .accessibilityLabel("QR code for this routine")
                    Text("Scan with the iPhone camera").tCap()
                }
                Toggle(isOn: $weights) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Include my weights").tTitle()
                        Text(weights ? "They see your numbers" : "Off: they start from their own numbers").tSub()
                    }
                }
                .tint(Sprint.coral)
                .padding(.vertical, Space.g2)
                .overlay(alignment: .top) { Rectangle().fill(Sprint.line).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(Sprint.line).frame(height: 1) }
                .accessibilityIdentifier("includeWeights")
                ShareLink(item: url, subject: Text(session.title), message: Text("Try my \(session.title) on Bruut")) {
                    Label("Share link", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("shareRoutine")
            }
        }
        .padding(Space.g4)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Sprint.bg)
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

/// What the person who opens a shared routine sees: the plan, with their
/// own weights filled in from their history.
struct ReceivedRoutineView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    /// Optional: the sheet is presented from the app's root, which may sit
    /// outside the session's environment.
    @Environment(WorkoutSession.self) private var session: WorkoutSession?
    let routine: SharedRoutine
    @State private var added = false

    private var busy: Bool { session?.isActive ?? false }

    /// The routine as lifts Bruut knows, with the sender's sets and reps,
    /// starting from your own last weight (or theirs, if they sent them).
    /// Lifts outside the library are left out.
    private var lifts: [Lift] {
        routine.items.compactMap { item in
            guard let e = ExerciseLibrary.named(item.name) else { return nil }
            return Lift.planned(e, scheme: "\(max(1, item.sets)) × \(max(1, item.reps))", weight: mine(item) ?? item.weight)
        }
    }

    /// The heaviest set of your last workout of this lift, from this phone's
    /// history. Nil when you've never logged it. UI tests use the demo's.
    private func mine(_ item: SharedRoutine.Item) -> Int? {
        if Motion.uiTesting { return Mock.lifts.first { $0.id == item.id || $0.name == item.name }?.today }
        return LiftHistory.lastWorkout(for: item.name).map(\.weight).max()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g6) {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Text("Shared by \(routine.from)").tCap()
                        Text(routine.name).tXL()
                        Text("\(routine.items.count) lifts · \(routine.items.first?.weight == nil ? "\(routine.from)'s weights stay private" : "with \(routine.from)'s weights")").tSub()
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(routine.items.enumerated()), id: \.offset) { i, item in
                            Row(divider: i < routine.items.count - 1) {
                                VStack(alignment: .leading, spacing: Space.g1) {
                                    Text(item.name).tTitle()
                                    if let w = mine(item) {
                                        Text("You: \(w) lb from your history").tSub()
                                    } else {
                                        Text("New to you. Start light").font(.footnote.weight(.medium)).foregroundStyle(Sprint.muted)
                                    }
                                }
                            } trailing: {
                                Text("\(item.sets) × \(item.reps)").font(.numeral(20))
                            }
                        }
                    }
                }
                .sprintScreen()
                .padding(.bottom, 100)
            }
            .background(Sprint.bg)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(added ? "Saved to your routines" : (busy ? "Finish your workout first" : "Use as today's plan")) {
                    let list = lifts
                    guard !list.isEmpty, !busy else { return }
                    // Today's plan on Train and the Start tab, and a routine
                    // to come back to.
                    if let session {
                        session.makeTodaysPlan(list, name: routine.name)
                    } else {
                        TodayPlan.save(name: routine.name, lifts: list)
                    }
                    SavedRoutines.save(name: routine.name, lifts: list)
                    Feel.entered()
                    Motion.perform(Motion.settle, reduceMotion: reduceMotion) { added = true }
                }
                .buttonStyle(.sprint(added ? .secondary : .primary))
                .disabled(added || busy || lifts.isEmpty)
                .accessibilityIdentifier("useSharedRoutine")
                .padding(.horizontal, Space.g3)
                .padding(.bottom, Space.g2)
            }
        }
    }
}
