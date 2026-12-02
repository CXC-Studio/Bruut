import Observation
import SwiftUI

// Supplements (Health's Stack pane): what you take and when, ticked off as
// you take it. The list is yours: it starts empty, nothing is suggested,
// and it stays on this phone. Evidence grades are static reference content.

// MARK: - Model

/// When in the day a supplement is taken.
nonisolated enum SupplementSlot: String, Codable, CaseIterable, Identifiable, Sendable {
    case morning, training, night, anytime
    var id: Self { self }

    var title: String {
        switch self {
        case .morning: "Morning"
        case .training: "Before training"
        case .night: "Night"
        case .anytime: "Any time"
        }
    }

    var symbol: String {
        switch self {
        case .morning: "sunrise"
        case .training: "dumbbell"
        case .night: "moon"
        case .anytime: "clock"
        }
    }
}

/// One supplement you added.
nonisolated struct SupplementEntry: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var dose: String
    var slot: SupplementSlot
    var added: Date = .now
    /// Days you ticked it, as "2026-12-02" in the phone's calendar. The
    /// last 60 days are kept.
    var takenDays: [String] = []
}

/// Your supplements, saved on this phone. UI tests (-uiTesting) see the
/// demo stack and save nothing.
@Observable
final class SupplementStore {
    static let shared = SupplementStore()
    /// In UserDefaults, so Erase all data (which clears the app's defaults)
    /// removes it from disk.
    static let key = "supplementStack.v1"

    private(set) var items: [SupplementEntry] = []

    init() { reload() }

    /// Reads the saved list again, so an erase elsewhere shows at once.
    func reload() {
        if Motion.uiTesting {
            if items.isEmpty { items = Self.demo }
            return
        }
        var saved: [SupplementEntry] = []
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([SupplementEntry].self, from: data) {
            saved = decoded
        }
        if saved != items { items = saved }
    }

    func save(_ entry: SupplementEntry) {
        var e = entry
        e.name = e.name.trimmingCharacters(in: .whitespacesAndNewlines)
        e.dose = e.dose.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !e.name.isEmpty else { return }
        if let i = items.firstIndex(where: { $0.id == e.id }) {
            items[i] = e
        } else {
            items.append(e)
        }
        write()
    }

    func delete(_ id: UUID) {
        items.removeAll { $0.id == id }
        write()
    }

    func contains(_ id: UUID) -> Bool { items.contains { $0.id == id } }

    // MARK: Taken

    static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func isTaken(_ entry: SupplementEntry, on date: Date = .now) -> Bool {
        entry.takenDays.contains(Self.dayKey(date))
    }

    func toggle(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let today = Self.dayKey(.now)
        if items[i].takenDays.contains(today) {
            items[i].takenDays.removeAll { $0 == today }
        } else {
            items[i].takenDays.append(today)
        }
        prune(i)
        write()
    }

    /// Ticks every supplement in a slot for today.
    func markAll(_ slot: SupplementSlot) {
        let today = Self.dayKey(.now)
        for i in items.indices where items[i].slot == slot && !items[i].takenDays.contains(today) {
            items[i].takenDays.append(today)
            prune(i)
        }
        write()
    }

    var takenToday: Int { items.filter { isTaken($0) }.count }

    /// Ticks over the last seven days against the days each supplement was
    /// on your list, so one added yesterday isn't counted as missed all week.
    var lastSevenDays: (taken: Int, possible: Int) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        var taken = 0, possible = 0
        for back in 0..<7 {
            guard let day = cal.date(byAdding: .day, value: -back, to: today) else { continue }
            let key = Self.dayKey(day)
            for e in items where cal.startOfDay(for: e.added) <= day {
                possible += 1
                if e.takenDays.contains(key) { taken += 1 }
            }
        }
        return (taken, possible)
    }

    private func prune(_ i: Int) {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -60, to: .now) else { return }
        let floor = Self.dayKey(cutoff)
        // Keys sort as dates, so a string compare is a date compare.
        items[i].takenDays = items[i].takenDays.filter { $0 >= floor }.sorted()
    }

    private func write() {
        guard !Motion.uiTesting, let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }

    /// The mockup's stack, for the screenshot walk only.
    private static var demo: [SupplementEntry] {
        let today = dayKey(.now)
        let added = Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .now
        return Mock.slots.flatMap { slot -> [SupplementEntry] in
            let s: SupplementSlot = slot.name == "Morning" ? .morning : slot.name == "Night" ? .night : .training
            return slot.items.map { item in
                SupplementEntry(name: item.name, dose: item.dose, slot: s, added: added,
                                takenDays: item.taken ? [today] : [])
            }
        }
    }
}

// MARK: - The pane

/// Health's Stack pane: today's ticks, your supplements by time of day,
/// and an evidence guide you can add from.
struct SupplementsPane: View {
    @State private var store = SupplementStore.shared
    @State private var editor: SupplementEntry?
    @State private var reading: Evidence.Reference?
    @State private var pendingAdd: String?
    @State private var showsAllGuide = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            if store.items.isEmpty {
                emptyHero
            } else {
                hero
                ForEach(SupplementSlot.allCases) { slot in
                    let items = store.items.filter { $0.slot == slot }
                    if !items.isEmpty { slotCard(slot, items) }
                }
                Button {
                    editor = SupplementEntry(name: "", dose: "", slot: .morning)
                } label: {
                    Label("Add a supplement", systemImage: "plus")
                }
                .buttonStyle(.sprint(.secondary, .medium))
                .accessibilityIdentifier("addSupplement")
            }
            guide
            Text("Evidence grades are Bruut's own read of the research, by outcome. They aren't medical advice: check with your doctor, especially if you take medicine. Bruut never sells supplements.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.g1)
        }
        .onAppear { store.reload() }
        .sheet(item: $editor) { entry in
            SupplementEditor(draft: entry, isNew: !store.contains(entry.id))
        }
        .sheet(item: $reading, onDismiss: {
            guard let name = pendingAdd else { return }
            pendingAdd = nil
            editor = SupplementEntry(name: name, dose: "", slot: .morning)
        }) { ref in
            EvidenceSheet(reference: ref, onList: listed(ref)) {
                pendingAdd = ref.name
                reading = nil
            }
        }
    }

    // MARK: Hero

    private var emptyHero: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            Image(systemName: "pills")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Sprint.muted)
                .frame(width: 48, height: 48)
                .background(Sprint.s2, in: .circle)
                .accessibilityHidden(true)
            Text("Your supplements").tM()
            Text("Add what you take and when. Tick each one off as you take it, and Bruut keeps the last 60 days on this phone. Nothing is suggested, sold or shared.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
            Button {
                editor = SupplementEntry(name: "", dose: "", slot: .morning)
            } label: {
                Label("Add a supplement", systemImage: "plus")
            }
            .buttonStyle(.sprint(.primary, .medium))
            .accessibilityIdentifier("addSupplement")
        }
        .card(.hero, ghost: .plate)
        .accessibilityIdentifier("stackEmpty")
    }

    private var hero: some View {
        let taken = store.takenToday
        let total = store.items.count
        let week = store.lastSevenDays
        let done = taken == total
        return VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .firstTextBaseline) {
                Caps(text: "Today")
                Spacer(minLength: Space.g2)
                if week.possible > total {
                    Text("Last 7 days \(week.taken) of \(week.possible)").tCap().monospacedDigit()
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                Text("\(taken)").font(.numeral(52, .black))
                    .foregroundStyle(done ? Sprint.green : Color.white)
                    .contentTransition(.numericText(value: Double(taken)))
                Text("of \(total) taken").font(.title3.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            HStack(spacing: Space.g3) {
                Bar(value: Double(taken) / Double(max(total, 1)), tint: Sprint.green, height: 6)
                Text(done ? "All done" : "\(total - taken) left").tCap().fixedSize()
            }
        }
        .card(.hero, ghost: .plate)
        .sensoryFeedback(.selection, trigger: taken)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stackHero")
    }

    // MARK: A time of day

    private func slotCard(_ slot: SupplementSlot, _ items: [SupplementEntry]) -> some View {
        let allTaken = items.allSatisfy { store.isTaken($0) }
        return ListCard {
            HStack(spacing: Space.g2) {
                Image(systemName: slot.symbol).font(.footnote.weight(.bold)).foregroundStyle(Sprint.muted)
                    .accessibilityHidden(true)
                Text(slot.title).font(.display(19, .heavy)).textCase(.uppercase)
                Spacer(minLength: Space.g2)
                if allTaken {
                    Label("Done", systemImage: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Sprint.green)
                } else {
                    Button("Log all") {
                        Motion.perform(Motion.settle, reduceMotion: reduceMotion) { store.markAll(slot) }
                    }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityLabel("Log all \(slot.title.lowercased())")
                }
            }
            .padding(.vertical, Space.g3)
            Rectangle().fill(Sprint.line).frame(height: 1)
            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                row(item, divider: i < items.count - 1)
            }
        }
    }

    private func row(_ item: SupplementEntry, divider: Bool) -> some View {
        let on = store.isTaken(item)
        return Row(divider: divider) {
            Button { editor = item } label: {
                VStack(alignment: .leading, spacing: 4) {
                    TitleSub(title: item.name, sub: item.dose.isEmpty ? nil : item.dose)
                    EvidenceChip(name: item.name)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .pressFeel()
            .accessibilityHint("Edit or delete")
        } trailing: {
            Button {
                Motion.perform(Motion.settle, reduceMotion: reduceMotion) { store.toggle(item.id) }
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(on ? Color.black : Sprint.dim)
                    .frame(width: 34, height: 34)
                    .background(on ? Sprint.green : Sprint.s2, in: .circle)
                    .frame(width: Space.minHit, height: Space.minHit)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .light), trigger: on)
            .accessibilityLabel("Taken today: \(item.name)")
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("taken-\(item.name)")
        }
        .contextMenu {
            Button("Edit", systemImage: "pencil") { editor = item }
            Button("Delete", systemImage: "trash", role: .destructive) {
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { store.delete(item.id) }
            }
        }
    }

    // MARK: Evidence guide

    private func listed(_ ref: Evidence.Reference) -> Bool {
        store.items.contains { Evidence.reference($0.name)?.id == ref.id }
    }

    private var guide: some View {
        let all = Evidence.library
        let shown = showsAllGuide ? all : Array(all.prefix(5))
        return VStack(alignment: .leading, spacing: Space.g2) {
            VStack(alignment: .leading, spacing: 2) {
                Caps(text: "Evidence guide")
                Text("Common supplements, graded by what studies show. For reference only: Bruut doesn't tell you to take any of them.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Space.g1)
            .padding(.top, Space.g2)
            ListCard {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, ref in
                    Button { reading = ref } label: {
                        Row(divider: (i < shown.count - 1) || (all.count > 5)) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(ref.name).tTitle()
                                EvidenceChip(name: ref.name)
                            }
                        } trailing: {
                            if listed(ref) {
                                Text("On your list").tCap()
                            } else {
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                            }
                        }
                    }
                    .pressFeel()
                    .accessibilityIdentifier("evidence-\(ref.name)")
                }
                if all.count > 5 {
                    Button {
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { showsAllGuide.toggle() }
                    } label: {
                        Text(showsAllGuide ? "Show fewer" : "Show all \(all.count)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity, minHeight: Space.minHit)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Add and edit

/// Name, dose and time of day. Typing a known name shows its evidence.
struct SupplementEditor: View {
    let isNew: Bool
    @State private var draft: SupplementEntry
    @State private var store = SupplementStore.shared
    @State private var confirmingDelete = false
    @FocusState private var focus: Field?
    @Environment(\.dismiss) private var dismiss

    private enum Field { case name, dose }

    init(draft: SupplementEntry, isNew: Bool) {
        self.isNew = isNew
        _draft = State(initialValue: draft)
    }

    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var reference: Evidence.Reference? { Evidence.reference(draft.name) }

    private var suggestions: [Evidence.Reference] {
        let q = trimmedName.lowercased()
        guard !q.isEmpty, reference == nil else { return [] }
        return Array(Evidence.library.filter { ref in
            ref.name.lowercased().contains(q) || ref.aliases.contains { $0.contains(q) }
        }.prefix(4))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g5) {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Caps(text: "Name")
                        TextField("Creatine, vitamin D3…", text: $draft.name)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.next)
                            .focused($focus, equals: .name)
                            .onSubmit { focus = .dose }
                            .modifier(EditorField())
                            .accessibilityIdentifier("supplementName")
                        if !suggestions.isEmpty {
                            ScrollView(.horizontal) {
                                HStack(spacing: Space.g2) {
                                    ForEach(suggestions) { ref in
                                        Button(ref.name) {
                                            draft.name = ref.name
                                            focus = .dose
                                        }
                                        .buttonStyle(.sprint(.secondary, .small))
                                    }
                                }
                            }
                            .scrollIndicators(.hidden)
                        }
                    }
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Caps(text: "Dose")
                        TextField("5 g, 1 capsule…", text: $draft.dose)
                            .submitLabel(.done)
                            .focused($focus, equals: .dose)
                            .onSubmit { focus = nil }
                            .modifier(EditorField())
                            .accessibilityIdentifier("supplementDose")
                    }
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Caps(text: "When")
                        ListCard {
                            ForEach(Array(SupplementSlot.allCases.enumerated()), id: \.element) { i, slot in
                                Button {
                                    draft.slot = slot
                                    Feel.selection()
                                } label: {
                                    Row(divider: i < SupplementSlot.allCases.count - 1) {
                                        Label(slot.title, systemImage: slot.symbol).tTitle()
                                    } trailing: {
                                        if draft.slot == slot {
                                            Image(systemName: "checkmark").font(.body.weight(.bold))
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(draft.slot == slot ? .isSelected : [])
                            }
                        }
                    }
                    if let reference {
                        VStack(alignment: .leading, spacing: Space.g2) {
                            Caps(text: "What the research says")
                            EvidenceChip(name: reference.name)
                            Text(reference.note).font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Doses studied: \(reference.studied).").tSub()
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .card()
                    }
                    if !isNew {
                        Button("Delete \(trimmedName.isEmpty ? "this supplement" : trimmedName)", role: .destructive) {
                            confirmingDelete = true
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Sprint.destructive)
                        .frame(maxWidth: .infinity, minHeight: Space.minHit)
                    }
                }
                .sprintScreen()
                .padding(.top, Space.g2)
                .padding(.bottom, 110)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Sprint.bg)
            .navigationTitle(isNew ? "Add supplement" : "Edit supplement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(isNew ? "Add" : "Save") {
                    store.save(draft)
                    Feel.entered()
                    dismiss()
                }
                .buttonStyle(.sprint())
                .disabled(trimmedName.isEmpty)
                .opacity(trimmedName.isEmpty ? 0.4 : 1)
                .padding(.horizontal, Space.g3)
                .padding(.bottom, Space.g2)
                .accessibilityIdentifier("saveSupplement")
            }
            .confirmationDialog("Delete \(trimmedName)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    store.delete(draft.id)
                    dismiss()
                }
            } message: {
                Text("Its ticks go with it.")
            }
        }
        .onAppear {
            if isNew && draft.name.isEmpty { focus = .name }
        }
    }
}

/// A text field on the raised surface, 52 tall.
private struct EditorField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.body.weight(.semibold))
            .padding(.horizontal, Space.g4)
            .frame(minHeight: 52)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .sprintStroke(radius: Radius.control)
    }
}

// MARK: - One supplement's evidence

/// What the research says about one supplement, with a way to add it to
/// your own list.
struct EvidenceSheet: View {
    let reference: Evidence.Reference
    /// Already on your list, so there's nothing to add.
    let onList: Bool
    let add: () -> Void
    @Environment(\.dismiss) private var dismiss

    init(reference: Evidence.Reference, onList: Bool, add: @escaping () -> Void) {
        self.reference = reference
        self.onList = onList
        self.add = add
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Caps(text: "Evidence · \(reference.outcome)")
                        Text(reference.name).tL()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: Space.g2)
                    CloseButton { dismiss() }
                }
                EvidenceChip(name: reference.name)
                Text(reference.note).font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: Space.g1) {
                    Caps(text: "Doses studied")
                    Text(reference.studied).font(.subheadline.weight(.semibold))
                }
                .card()
                Text("Bruut's own read of the research. Not medical advice: check with your doctor first, especially if you take medicine.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                if onList {
                    Label("On your list", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Sprint.green)
                        .frame(maxWidth: .infinity, minHeight: Space.minHit)
                } else {
                    Button("I take this", action: add)
                        .buttonStyle(.sprint(.secondary, .medium))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("addFromEvidence")
                }
            }
            .padding(.horizontal, Space.g4)
            .padding(.top, Space.g5)
            .padding(.bottom, Space.g4)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
