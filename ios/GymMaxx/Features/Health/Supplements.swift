import Observation
import SwiftUI

// Supplements (Health's Stack pane): what you take and when, ticked off as
// you take it. The list is yours: it starts empty, nothing is suggested,
// and it stays on this phone.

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
    /// Days you ticked it, as "2026-12-02" in the phone's calendar. Every
    /// day is kept.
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
            // The walk's phone with nothing added (-supplementsNone).
            if items.isEmpty, !ProcessInfo.processInfo.arguments.contains("-supplementsNone") { items = Self.demo }
            return
        }
        var saved: [SupplementEntry] = []
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([SupplementEntry].self, from: data) {
            saved = decoded
        }
        if saved != items { items = saved }
    }

    func save(_ entry: SupplementEntry) -> Bool {
        var e = entry
        e.name = e.name.trimmingCharacters(in: .whitespacesAndNewlines)
        e.dose = e.dose.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !e.name.isEmpty else { return false }
        if let i = items.firstIndex(where: { $0.id == e.id }) {
            let current = items[i]
            guard current.takenDays.isEmpty || (e.name == current.name && e.dose == current.dose) else {
                return false
            }
            e.takenDays = current.takenDays
            items[i] = e
        } else {
            // A new entry never imports another item's history.
            e.takenDays = []
            items.append(e)
        }
        write()
        return true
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

    func isTaken(_ entry: SupplementEntry, on date: Date = HomeDemo.now) -> Bool {
        entry.takenDays.contains(Self.dayKey(date))
    }

    func toggle(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let today = Self.dayKey(HomeDemo.now)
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
        let today = Self.dayKey(HomeDemo.now)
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
        let today = cal.startOfDay(for: HomeDemo.now)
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

    /// The same seven days one by one, oldest first: each day's ticks
    /// against the supplements on your list that day.
    var lastSevenDaysByDay: [(taken: Int, possible: Int)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: HomeDemo.now)
        return (0..<7).reversed().map { (back: Int) -> (taken: Int, possible: Int) in
            guard let day = cal.date(byAdding: .day, value: -back, to: today) else { return (0, 0) }
            let key = Self.dayKey(day)
            var taken = 0, possible = 0
            for e in items where cal.startOfDay(for: e.added) <= day {
                possible += 1
                if e.takenDays.contains(key) { taken += 1 }
            }
            return (taken, possible)
        }
    }

    /// Keeps the days in order, once each. Every day you ticked is kept
    /// (until 9 Dec 2026 only the last 60 were).
    private func prune(_ i: Int) {
        // Keys sort as dates, so a string sort is a date sort.
        items[i].takenDays = Array(Set(items[i].takenDays)).sorted()
    }

    private func write() {
        guard !Motion.uiTesting, let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }

    /// The mockup's stack (health.html, Supplements), for the screenshot
    /// walk only: five, three ticked today, every dose the days before but
    /// magnesium two days back. No doses: the screenshots never show a
    /// dose figure.
    private static var demo: [SupplementEntry] {
        let cal = Calendar.current
        let added = cal.date(byAdding: .day, value: -30, to: HomeDemo.now) ?? HomeDemo.now
        let stack: [(name: String, dose: String, slot: SupplementSlot, today: Bool)] = [
            ("Creatine", "", .morning, true),
            ("Vitamin D3", "", .morning, true),
            ("Omega-3", "", .morning, true),
            ("Caffeine", "", .training, false),
            ("Magnesium glycinate", "", .night, false),
        ]
        return stack.map { item in
            var days: [String] = []
            for back in 0..<30 {
                guard let day = cal.date(byAdding: .day, value: -back, to: HomeDemo.now) else { continue }
                if back == 0 && !item.today { continue }
                if back == 2 && item.slot == .night { continue }
                days.append(dayKey(day))
            }
            return SupplementEntry(name: item.name, dose: item.dose, slot: item.slot, added: added,
                                   takenDays: days.sorted())
        }
    }
}

// MARK: - The pane

/// Personal journal. The summary reports logged entries without timing prompts.
struct SupplementsPage: View {
    @State private var store = SupplementStore.shared
    @State private var editor: SupplementEntry?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Your list in the day's order: morning, before training, night, any time.
    private var ordered: [SupplementEntry] {
        SupplementSlot.allCases.flatMap { slot in store.items.filter { $0.slot == slot } }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Supplements", date: Day.header(HomeDemo.now)) {
                    HeaderCircle(systemName: "plus", label: "Add supplement") { addNew() }
                        .accessibilityIdentifier("addSupplementTop")
                }
                .padding(.bottom, 8)
                if store.items.isEmpty {
                    empty
                } else {
                    hero
                    week
                        .padding(.top, 18)
                    stack
                        .padding(.top, 18)
                }
                HealthFootnote(text: "Use this list to record your own supplements. Check with a healthcare professional before taking one, especially if you use medication.")
                    .padding(.top, 14)
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .onAppear { store.reload() }
        .sheet(item: $editor) { entry in
            SupplementEditor(draft: entry, isNew: !store.contains(entry.id))
        }
        .accessibilityIdentifier("supplementsPage")
    }

    private func addNew() {
        editor = SupplementEntry(name: "", dose: "", slot: .morning)
    }

    // MARK: Hero

    private var hero: some View {
        let taken = store.takenToday
        let total = store.items.count
        let head = HealthPageWords.supplementsHeadline(taken: taken, total: total)
        return HealthHero(headline: HealthHeadline(text: head.text, color: Color.white),
                          sentence: HealthSentence(HealthPageWords.supplementStatus, color: Color.white)) {
            VStack(alignment: .trailing, spacing: 9) {
                Text("Today")
                    .font(HealthLook.pageCaps)
                    .tracking(0.95)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.faint)
                SupplementDots(taken: ordered.prefix(8).map { store.isTaken($0) }, size: 10)
            }
            .padding(.top, 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(taken) of \(total) logged today.")
        .accessibilityIdentifier("stackHero")
    }

    // MARK: This week

    /// This week, Monday first: a square a day, 34 tall, green with a tick
    /// when every supplement was taken, filled from the floor in green 32%
    /// by the share taken, today ringed white, days to come faint; "32 of
    /// 35 / this week" at the right.
    private var week: some View {
        let cal = Calendar.current
        let days = store.lastSevenDaysByDay
        let today = cal.startOfDay(for: HomeDemo.now)
        var weekCalendar = cal
        weekCalendar.firstWeekday = 2
        let start = weekCalendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let monday = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        let cells: [(taken: Int, possible: Int, letter: String, future: Bool)] = monday.map { d in
            let back = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: today).day ?? 0
            let letter = String(d.formatted(.dateTime.weekday(.narrow)))
            guard back >= 0, back < days.count else { return (0, 0, letter, true) }
            let v = days[days.count - 1 - back]
            return (v.taken, v.possible, letter, false)
        }
        let taken = cells.reduce(0) { $0 + $1.taken }
        let possible = cells.reduce(0) { $0 + $1.possible }
        let todayIndex = monday.firstIndex { cal.isDate($0, inSameDayAs: today) }
        return HStack(alignment: .center, spacing: 6) {
            ForEach(Array(cells.enumerated()), id: \.offset) { i, c in
                StackDayCell(taken: c.taken, possible: c.possible, letter: c.letter,
                             future: c.future, isToday: i == todayIndex)
                    .frame(maxWidth: 34)
                    .frame(height: 34)
            }
            Spacer(minLength: 6)
            // One line each, as the mockup sets them: the squares give way
            // (they narrow from 34) before "this week" ever wraps.
            VStack(alignment: .trailing, spacing: 5) {
                Text("\(taken) of \(possible)").wide(.cell).foregroundStyle(Color.white).lineLimit(1).fixedSize()
                Text("this week").font(HealthLook.change).foregroundStyle(Sprint.faint).lineLimit(1).fixedSize()
            }
            .fixedSize()
            .layoutPriority(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week: \(taken) of \(possible) taken")
    }

    // MARK: Today's stack

    private var empty: some View {
        VStack(alignment: .leading, spacing: 0) {
            HealthQuietHero(caps: HealthPageWords.supplementsQuiet.caps, title: HealthPageWords.supplementsQuiet.title,
                            why: HealthPageWords.supplementsQuiet.why) {
                Button { addNew() } label: { HealthPill(title: "Add supplement", icon: "plus") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("addSupplement")
            }
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("stackEmpty")
    }

    private var stack: some View {
        return VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "Today's stack", trailing: Text("Tap a row to edit"))
                .padding(.bottom, 4)
            ForEach(ordered) { item in
                row(item)
                    .overlay(alignment: .bottom) { TileRule() }
            }
            Button { addNew() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(HealthLook.rowName)
                        .frame(width: 34)
                    Text("Add supplement").font(HealthLook.rowName)
                    Spacer()
                }
                .foregroundStyle(Color.white)
                .frame(minHeight: 48)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("addSupplement")
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.bottom, 4)
        .aheadTile()
    }

    /// Only show the slot and description saved by the user.
    private func detail(_ item: SupplementEntry) -> String {
        [item.dose, item.slot.title].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func row(_ item: SupplementEntry) -> some View {
        let on = store.isTaken(item)
        return HStack(spacing: Space.g2) {
            Button { editor = item } label: {
                HealthRow(icon: "pill.fill", title: item.name, sub: detail(item).isEmpty ? nil : detail(item),
                          subColor: Sprint.faint,
                          iconColor: on ? Sprint.muted : HealthLook.footInk, chevron: false) {
                    EmptyView()
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit or delete")
            Button {
                Feel.warmupDone()
                Motion.perform(Motion.settle, reduceMotion: reduceMotion) { store.toggle(item.id) }
            } label: {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(on ? BoardPalette.greenInk : HealthLook.footInk)
                    .frame(width: 36, height: 36)
                    .background(on ? Sprint.green : Color.white.opacity(0.08),
                                in: .rect(cornerRadius: 11, style: .continuous))
                    .frame(width: Space.minHit, height: Space.minHit)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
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

}

/// One day of the week: green with a dark tick when everything was taken,
/// `#232327` filled from the floor in green 32% by the share taken, white
/// 5% with a faint letter before anything was on your list or to come;
/// today ringed white.
private struct StackDayCell: View {
    let taken: Int
    let possible: Int
    let letter: String
    let future: Bool
    let isToday: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let share = possible > 0 ? min(1, Double(taken) / Double(possible)) : 0
        let full = possible > 0 && share >= 1
        ZStack {
            shape.fill(full ? Sprint.green : (future || possible == 0 ? Color.white.opacity(0.05) : HealthLook.tag))
            if !full, share > 0 {
                GeometryReader { g in
                    Rectangle()
                        .fill(Sprint.green.opacity(0.32))
                        .frame(height: g.size.height * share)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .clipShape(shape)
            }
            if full {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(BoardPalette.greenInk)
            } else {
                Text(letter)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(future || possible == 0 ? Color.white.opacity(0.35) : Color.white)
            }
            if isToday {
                shape.strokeBorder(Color.white, lineWidth: 2)
            }
        }
    }
}

// MARK: - Add and edit

/// Name, dose and time of day, as a form sheet: Cancel on the left, the
/// primary Save at the foot.
struct SupplementEditor: View {
    let isNew: Bool
    @State private var draft: SupplementEntry
    @State private var store = SupplementStore.shared
    @State private var confirmingDelete = false
    @State private var changedHistory = false
    @FocusState private var focus: Field?
    @Environment(\.dismiss) private var dismiss

    private enum Field { case name, dose }

    init(draft: SupplementEntry, isNew: Bool) {
        self.isNew = isNew
        _draft = State(initialValue: draft)
    }

    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g5) {
                    nameField
                    VStack(alignment: .leading, spacing: Space.g2) {
                        fieldLabel("Dose")
                        TextField("Your dose (optional)", text: $draft.dose)
                            .submitLabel(.done)
                            .focused($focus, equals: .dose)
                            .onSubmit { focus = nil }
                            .modifier(EditorField())
                            .accessibilityIdentifier("supplementDose")
                    }
                    slots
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
            .alert("Entry not changed", isPresented: $changedHistory) {
                Button("OK") {}
            } message: {
                Text("Check that this entry still exists. To keep earlier check marks with the original product and dose, add changes as a new entry.")
            }
            .navigationTitle(isNew ? "Add supplement" : "Edit supplement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("Save") {
                    guard (isNew || store.contains(draft.id)), store.save(draft) else {
                        changedHistory = true
                        return
                    }
                    Feel.entered()
                    dismiss()
                }
                .buttonStyle(.sprint(.primary, .large))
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
        .bruutSheet()
        .onAppear {
            if isNew && draft.name.isEmpty { focus = .name }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text).boardTag(14).foregroundStyle(Sprint.muted)
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            fieldLabel("Name")
            TextField("Supplement name", text: $draft.name)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focus, equals: .name)
                .onSubmit { focus = .dose }
                .modifier(EditorField())
                .accessibilityIdentifier("supplementName")
        }
    }

    /// When in the day, as rows on a board; the picked one carries a white tick.
    private var slots: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            fieldLabel("When")
            VStack(spacing: 0) {
                ForEach(Array(SupplementSlot.allCases.enumerated()), id: \.element) { i, slot in
                    Button {
                        draft.slot = slot
                        Feel.selection()
                    } label: {
                        slotRow(slot, divider: i < SupplementSlot.allCases.count - 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(draft.slot == slot ? .isSelected : [])
                }
            }
            .boardCard()
        }
    }

    private func slotRow(_ slot: SupplementSlot, divider: Bool) -> some View {
        HStack(spacing: Space.g3) {
            Image(systemName: slot.symbol)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(width: 30, height: 30)
                .background(Sprint.s2, in: .rect(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            Text(slot.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
            Spacer(minLength: Space.g2)
            if draft.slot == slot {
                Image(systemName: "checkmark")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Color.white)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            if divider { TileRule().padding(.leading, 14) }
        }
        .contentShape(.rect)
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

/// A dot per supplement: green taken, a #55555B ring not yet.
struct SupplementDots: View {
    let taken: [Bool]
    var size: CGFloat = 7

    var body: some View {
        HStack(spacing: size * 0.57) {
            ForEach(Array(taken.enumerated()), id: \.offset) { _, on in
                if on {
                    Circle().fill(Sprint.green).frame(width: size, height: size)
                } else {
                    Circle().strokeBorder(HealthLook.dotRing, lineWidth: 1.5).frame(width: size, height: size)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
