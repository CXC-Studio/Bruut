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
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reload()
    }

    /// Reads the saved list again, so an erase elsewhere shows at once.
    func reload() {
        if deleted != nil { deleted = nil }
        if Motion.uiTesting {
            // The walk's phone with nothing added (-supplementsNone).
            if items.isEmpty, !ProcessInfo.processInfo.arguments.contains("-supplementsNone") { items = Self.demo }
            return
        }
        var saved: [SupplementEntry] = []
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([SupplementEntry].self, from: data) {
            saved = decoded
        }
        if saved != items { items = saved }
    }

    /// Adds it, or saves its new name, dose and time of day. Its ticks stay
    /// with it: a corrected dose is still the same supplement. False only
    /// for an empty name.
    @discardableResult
    func save(_ entry: SupplementEntry) -> Bool {
        var e = entry
        e.name = e.name.trimmingCharacters(in: .whitespacesAndNewlines)
        e.dose = e.dose.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !e.name.isEmpty else { return false }
        if let i = items.firstIndex(where: { $0.id == e.id }) {
            e.takenDays = items[i].takenDays
            items[i] = e
        } else {
            // A new entry never imports another item's history.
            e.takenDays = []
            items.append(e)
        }
        write()
        return true
    }

    /// The last one deleted and where it stood, for Undo. Never saved.
    private(set) var deleted: (entry: SupplementEntry, index: Int)?

    /// Takes it off your list at once. `undoDelete` can put it back.
    func delete(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        deleted = (entry: items.remove(at: i), index: i)
        write()
    }

    /// Puts the last one deleted back in its place, its ticks with it.
    @discardableResult
    func undoDelete() -> Bool {
        guard let gone = deleted else { return false }
        deleted = nil
        guard !contains(gone.entry.id) else { return false }
        items.insert(gone.entry, at: min(gone.index, items.count))
        write()
        return true
    }

    /// The time to undo it is up.
    func forgetDeleted() { deleted = nil }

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
        defaults.set(data, forKey: Self.key)
    }

    /// The mockup's stack, for the screenshot walk only: five, the morning
    /// three ticked today, every dose the days before but magnesium two
    /// days back. `-supplementsDemo` picks the board's other cards (build
    /// 27): eight (nothing yet), eightMorning (the morning taken), long
    /// (long names and doses), all (all taken) and partway (two of the
    /// morning's three).
    private static var demo: [SupplementEntry] {
        let cal = Calendar.current
        let added = cal.date(byAdding: .day, value: -30, to: HomeDemo.now) ?? HomeDemo.now
        let args = ProcessInfo.processInfo.arguments
        let pick = args.firstIndex(of: "-supplementsDemo").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? ""
        typealias Item = (name: String, dose: String, slot: SupplementSlot, today: Bool)
        let five: [Item] = [
            ("Creatine", "5 g", .morning, true),
            ("Vitamin D3", "2,000 IU", .morning, true),
            ("Omega-3", "2 capsules", .morning, true),
            ("Caffeine", "200 mg", .training, false),
            ("Magnesium glycinate", "400 mg", .night, false),
        ]
        func eight(morning: Bool) -> [Item] {
            [("Creatine", "5 g", .morning, morning),
             ("Vitamin D3", "2,000 IU", .morning, morning),
             ("Omega-3", "2 capsules", .morning, morning),
             ("Caffeine", "200 mg", .training, false),
             ("Beta-alanine", "3.2 g", .training, false),
             ("Magnesium glycinate", "400 mg", .night, false),
             ("Zinc", "15 mg", .night, false),
             ("Electrolytes", "1 scoop", .anytime, false)]
        }
        let stack: [Item]
        switch pick {
        case "eight": stack = eight(morning: false)
        case "eightMorning": stack = eight(morning: true)
        case "long":
            stack = [("Vitamin B complex with folate", "1 tablet", .morning, true),
                     ("Fish oil", "2 capsules (1,000 mg EPA + DHA)", .morning, false),
                     ("Magnesium glycinate", "2 capsules (400 mg)", .night, false),
                     ("Ashwagandha KSM-66", "600 mg", .night, false)]
        case "all": stack = five.map { ($0.name, $0.dose, $0.slot, true) }
        case "partway": stack = five.enumerated().map { i, x in (x.name, x.dose, x.slot, i < 2) }
        default: stack = five
        }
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

/// Supplements (mockups/app-v1 src/t-health.js h-supps): today's count,
/// this week as the shared strip, today's list with a tick each, and Add.
/// A plain list of what you take; nothing is suggested.
struct SupplementsPage: View {
    @State private var store = SupplementStore.shared
    @State private var editor: SupplementEntry?
    @State private var m = BruutMetrics.phone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    /// Your list in the day's order: morning, before training, night, any time.
    private var ordered: [SupplementEntry] {
        SupplementSlot.allCases.flatMap { slot in store.items.filter { $0.slot == slot } }
    }

    var body: some View {
        let taken = store.takenToday
        let total = store.items.count
        let all = total > 0 && taken == total
        PrgPage(title: "Supplements", identifier: "supplementsPage") {
            PrgTitleBlock(label: total == 0 ? "Today" : "Today · \(taken) of \(total)",
                          labelColor: all ? BruutColor.green : BruutColor.grey2, title: "Supplements", m: m)
                .padding(.horizontal, m.gutter)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("stackHero")
            if store.items.isEmpty {
                empty
            } else {
                week
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.small ? 12 : 16)
                BruutSectionHeader(title: "Today")
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.prgSectionTop)
                stack
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 4)
            }
            PrgNote(text: "Stays on this phone")
                .padding(.horizontal, m.gutter)
                .padding(.top, 16)
        }
        .prgMetrics($m)
        .overlay(alignment: .bottom) { undo }
        .onAppear { store.reload() }
        .onDisappear { store.forgetDeleted() }
        .sheet(item: $editor) { entry in
            SupplementEditor(draft: entry, isNew: !store.contains(entry.id))
        }
    }

    /// "Creatine deleted · Undo", for five seconds as in Water.
    @ViewBuilder private var undo: some View {
        if let gone = store.deleted {
            UndoToast(message: "\(gone.entry.name) deleted") {
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { _ = store.undoDelete() }
            }
            .id(gone.entry.id)
            .clearsNav()
            .transition(.opacity)
            .task(id: gone.entry.id) {
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { return }
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { store.forgetDeleted() }
            }
        }
    }

    private func addNew() {
        editor = SupplementEntry(name: "", dose: "", slot: .morning)
    }

    // MARK: This week

    /// This week, Monday first, in the strip Home and the receipt have:
    /// on the page, its first and last tile on the margins.
    private var week: some View {
        let cal = Calendar.current
        let days = store.lastSevenDaysByDay
        let today = cal.startOfDay(for: HomeDemo.now)
        var weekCalendar = cal
        weekCalendar.firstWeekday = 2
        let start = weekCalendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let monday = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        let cells: [(taken: Int, possible: Int, future: Bool)] = monday.map { d in
            let back = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: today).day ?? 0
            guard back >= 0, back < days.count else { return (0, 0, true) }
            let v = days[days.count - 1 - back]
            return (v.taken, v.possible, false)
        }
        let taken = cells.reduce(0) { $0 + $1.taken }
        let possible = cells.reduce(0) { $0 + $1.possible }
        let todayIndex = monday.firstIndex { cal.isDate($0, inSameDayAs: today) }
        return VStack(alignment: .leading, spacing: 12) {
            BruutSectionHeader(title: "This week", note: "\(taken) of \(possible)")
            HomeWeekColumns(side: m.weekTile) {
                ForEach(Array(cells.enumerated()), id: \.offset) { i, c in
                    StackDayCell(day: monday[i], index: i, taken: c.taken, possible: c.possible,
                                 future: c.future, isToday: i == todayIndex, m: m)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week: \(taken) of \(possible) taken")
    }

    // MARK: Today

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            PrgNote(text: "Nothing added yet", size: 15, color: BruutColor.grey1)
            Button("Add supplement") { addNew() }
                .buttonStyle(BruutPillStyle())
                .accessibilityIdentifier("addSupplement")
        }
        .padding(.horizontal, m.gutter)
        .padding(.top, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("stackEmpty")
    }

    private var stack: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(ordered) { item in
                row(item)
            }
            Button { addNew() } label: {
                PrgRow(glyph: .plus, title: "Add supplement", chevron: false, last: true, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("addSupplement")
        }
    }

    /// Only show the slot and description saved by the user.
    private func detail(_ item: SupplementEntry) -> String {
        [item.dose, item.slot.title].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func row(_ item: SupplementEntry) -> some View {
        let on = store.isTaken(item)
        let sub = detail(item)
        return HStack(spacing: 4) {
            Button { editor = item } label: {
                PrgRow(glyph: .pill, glyphColor: on ? BruutColor.grey2 : BruutColor.grey1, title: item.name,
                       sub: sub.isEmpty ? nil : sub, chevron: false, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityHint("Edit or delete")
            Button {
                // The same feel as the tick on Health.
                if on { Feel.selection() } else { Feel.supplementTaken() }
                Motion.perform(Motion.settle, reduceMotion: reduceMotion) { store.toggle(item.id) }
            } label: {
                SuppTick(on: on)
                    .contentShape(.rect)
            }
            .buttonStyle(SuppPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Taken today: \(item.name)")
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            .accessibilityIdentifier("taken-\(item.name)")
            .padding(.trailing, -4)
        }
        .contextMenu {
            Button("Edit", systemImage: "pencil") { editor = item }
            Button("Delete", systemImage: "trash", role: .destructive) {
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { store.delete(item.id) }
            }
        }
    }
}

/// One day of the week, drawn as `TrnDayStrip` draws a trained day: the
/// letter, the tile, the date. Emerald with a tick when everything was
/// taken, filled from the floor by the share taken, a hairline before
/// anything was on your list or still to come. Today is the one white tile
/// (emerald once it's all taken) with its date in red.
private struct StackDayCell: View {
    let day: Date
    let index: Int
    let taken: Int
    let possible: Int
    let future: Bool
    let isToday: Bool
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: m.small ? HomeGrid.small.day : HomeGrid.tall.day) {
            Text(HomeWeek.letters[index])
                .font(BruutFont.text(13, isToday ? .semibold : .medium, type))
                .foregroundStyle(isToday ? BruutColor.text : BruutColor.grey2)
                .frame(minHeight: 16)
            tile
                .frame(width: m.weekTile, height: m.weekTile)
            Text("\(Calendar.current.component(.day, from: day))")
                .font(BruutFont.text(13, isToday ? .semibold : .medium, type))
                .monospacedDigit()
                .foregroundStyle(isToday ? BruutColor.redText : BruutColor.grey2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(minHeight: 16)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: BruutRadius.tile(m.weekTile), style: .continuous)
        let share = possible > 0 ? min(1, Double(taken) / Double(possible)) : 0
        if possible > 0, share >= 1 {
            shape.fill(BruutColor.green)
                .overlay { BruutGlyphView(glyph: .check, size: 14, color: BruutColor.onGreen) }
        } else if future || possible == 0, !isToday {
            shape.strokeBorder(BruutColor.hair, lineWidth: 1)
        } else {
            shape.fill(isToday ? BruutColor.text : BruutColor.raised)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(isToday ? BruutColor.green : BruutColor.green.opacity(0.32))
                        .frame(height: m.weekTile * share)
                }
                .clipShape(shape)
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
    @FocusState private var focus: Field?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                        // It asks first, and the page behind offers Undo after.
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
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("Save") {
                    guard store.save(draft) else { return }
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
        }
        .confirmationDialog("Delete \(trimmedName)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { store.delete(draft.id) }
            }
        } message: {
            Text("Its ticks go with it.")
        }
        .bruutSheet()
        .onAppear {
            if isNew && draft.name.isEmpty { focus = .name }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text).boardTag(14).foregroundStyle(BruutColor.grey1)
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
                        withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { draft.slot = slot }
                        Feel.selection()
                    } label: {
                        slotRow(slot, divider: i < SupplementSlot.allCases.count - 1)
                    }
                    .buttonStyle(PrgRowButtonStyle())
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
                    Circle().fill(BruutColor.green).frame(width: size, height: size)
                } else {
                    Circle().strokeBorder(HealthLook.dotRing, lineWidth: 1.5).frame(width: size, height: size)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
