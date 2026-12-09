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

    private func prune(_ i: Int) {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -60, to: HomeDemo.now) else { return }
        let floor = Self.dayKey(cutoff)
        // Keys sort as dates, so a string compare is a date compare.
        items[i].takenDays = items[i].takenDays.filter { $0 >= floor }.sorted()
    }

    private func write() {
        guard !Motion.uiTesting, let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }

    /// The mockup's stack (health.html, Supplements), for the screenshot
    /// walk only: five, three ticked today, every dose the days before but
    /// magnesium two days back.
    private static var demo: [SupplementEntry] {
        let cal = Calendar.current
        let added = cal.date(byAdding: .day, value: -30, to: HomeDemo.now) ?? HomeDemo.now
        let stack: [(name: String, dose: String, slot: SupplementSlot, today: Bool)] = [
            ("Creatine", "5 g", .morning, true),
            ("Vitamin D3", "2,000 IU", .morning, true),
            ("Omega-3", "2 g", .morning, true),
            ("Caffeine", "200 mg", .training, false),
            ("Magnesium glycinate", "400 mg", .night, false),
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

/// Health › Supplements (DESIGN.md, "Supplements"): "3 of 5" as the hero
/// with today's dots at the right, the next one in one sentence ("Caffeine
/// before Pull."), this week's squares in the gauge's place, what's after
/// it and what's done in grey, today's stack with a check tile per
/// supplement, and the evidence guide. No white button: the check tiles
/// are the page's action.
struct SupplementsPage: View {
    @State private var store = SupplementStore.shared
    @State private var editor: SupplementEntry?
    @State private var reading: Evidence.Reference?
    @State private var pendingAdd: String?
    @State private var showsAllGuide = false
    @Environment(WorkoutSession.self) private var session
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("firstWorkoutDone") private var firstDone = true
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
                    if let why = afterNext {
                        Text(why)
                            .font(HealthLook.why)
                            .foregroundStyle(Sprint.faint)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 16)
                    }
                    stack
                        .padding(.top, 18)
                }
                guide
                    .padding(.top, 10)
                HealthFootnote(text: "Evidence grades are Bruut's own read of the research, by outcome. They aren't medical advice: check with your doctor, especially if you take medicine. Bruut never sells supplements.")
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
        .accessibilityIdentifier("supplementsPage")
    }

    private func addNew() {
        editor = SupplementEntry(name: "", dose: "", slot: .morning)
    }

    // MARK: Hero

    /// Today's workout's short name, for "Caffeine before Pull.".
    private var workoutName: String? {
        let train = TrainBoardState.make(now: HomeDemo.now, session: session, program: program, firstDone: firstDone,
                                         restRecommended: DayKind.isRest)
        return train.today.pending ? train.todayName(session: session) : nil
    }

    private var hero: some View {
        let taken = store.takenToday
        let total = store.items.count
        let head = HealthPageWords.supplementsHeadline(taken: taken, total: total)
        let next = ordered.first { !store.isTaken($0) }
        let line = next.map { HealthPageWords.supplementNext(Self.spoken($0.name), slot: $0.slot, workout: workoutName) }
        return HealthHero(headline: HealthHeadline(text: head.text, color: head.done ? Sprint.green : Color.white),
                          sentence: HealthSentence(line ?? "All taken.", color: line == nil ? Sprint.green : Color.white)) {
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
        .accessibilityLabel("\(taken) of \(total) taken today. \(line ?? "All taken.")")
        .accessibilityIdentifier("stackHero")
    }

    /// "Then magnesium tonight. Creatine, vitamin D3 and omega-3 are done
    /// for today."
    private var afterNext: String? {
        let left = ordered.filter { !store.isTaken($0) }
        let done = ordered.filter { store.isTaken($0) }
        return HealthPageWords.supplementsAfter(left.dropFirst().map { (name: Self.spoken($0.name), slot: $0.slot) },
                                               done: done.map { Self.spoken($0.name) }, workout: workoutName)
    }

    /// A name inside a sentence: "Magnesium glycinate" says "magnesium",
    /// "Omega-3" says "omega-3", "Vitamin D3" says "vitamin D3".
    static func spoken(_ name: String) -> String {
        var words = name.split(separator: " ").map(String.init)
        if words.count == 2, words[1] == words[1].lowercased() { words = [words[0]] }
        guard let first = words.first, let c = first.first else { return name }
        let rest = first.dropFirst()
        let head = rest.contains(where: { $0.isUppercase }) ? first : c.lowercased() + rest
        return ([head] + words.dropFirst()).joined(separator: " ")
    }

    /// "a", "a and b", "a, b and c".
    static func list(_ parts: [String]) -> String {
        guard parts.count > 1 else { return parts.first ?? "" }
        return parts.dropLast().joined(separator: ", ") + " and " + (parts.last ?? "")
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
        let monday = ReadinessWeekRow.week(cal)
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
        let next = ordered.first { !store.isTaken($0) }?.id
        return VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "Today's stack", trailing: Text("Tap a row to edit"))
                .padding(.bottom, 4)
            ForEach(ordered) { item in
                row(item, isNext: item.id == next)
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

    /// "5 g · Morning", "200 mg · Before Pull": the dose and when.
    private func detail(_ item: SupplementEntry) -> String {
        let when = item.slot == .training ? workoutName.map { "Before \($0)" } ?? item.slot.title : item.slot.title
        return [item.dose, when].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// One supplement, 52 tall: its pill tile, the name over the dose and
    /// time (white for the next one), the evidence tag, and the check tile
    /// (green with a dark tick once taken today, white 8% before). Tap the
    /// row to edit it.
    private func row(_ item: SupplementEntry, isNext: Bool) -> some View {
        let on = store.isTaken(item)
        return HStack(spacing: Space.g2) {
            Button { editor = item } label: {
                HealthRow(icon: "pill.fill", title: item.name, sub: detail(item).isEmpty ? nil : detail(item),
                          subColor: isNext ? Color.white : Sprint.faint,
                          iconColor: on ? Sprint.muted : HealthLook.footInk, chevron: false) {
                    EvidenceChip(name: item.name, hidesWeak: true)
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

    // MARK: Evidence guide

    private func listed(_ ref: Evidence.Reference) -> Bool {
        store.items.contains { Evidence.reference($0.name)?.id == ref.id }
    }

    private var guide: some View {
        let all = Evidence.library
        let shown = showsAllGuide ? all : Array(all.prefix(5))
        return VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "Evidence guide", trailing: Text("\(all.count) graded by the studies"))
                .padding(.horizontal, 16)
            Text("Common supplements, graded by what studies show. For reference only: Bruut doesn't tell you to take any of them.")
                .font(HealthLook.rowSub)
                .foregroundStyle(Sprint.faint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 4)
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, ref in
                Button { reading = ref } label: {
                    guideRow(ref, divider: (i < shown.count - 1) || (all.count > 5))
                }
                .pressFeel()
                .accessibilityIdentifier("evidence-\(ref.name)")
            }
            if all.count > 5 {
                Button {
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { showsAllGuide.toggle() }
                } label: {
                    Text(showsAllGuide ? "Show fewer" : "Show all \(all.count)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity, minHeight: Space.minHit)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .aheadTile()
    }

    private func guideRow(_ ref: Evidence.Reference, divider: Bool) -> some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 4) {
                Text(ref.name)
                    .font(HealthLook.rowName)
                    .foregroundStyle(Color.white)
                Text(ref.outcome.prefix(1).uppercased() + String(ref.outcome.dropFirst()))
                    .font(HealthLook.rowSub)
                    .foregroundStyle(Sprint.faint)
                    .lineLimit(1)
            }
            Spacer(minLength: Space.g2)
            if listed(ref) {
                Text("On your list").tCap()
            } else {
                EvidenceChip(name: ref.name)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(HealthLook.chevron)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .overlay(alignment: .bottom) {
            if divider { TileRule().padding(.leading, 16) }
        }
        .contentShape(.rect)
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
/// primary Save at the foot. Typing a known name shows its evidence.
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
                    nameField
                    VStack(alignment: .leading, spacing: Space.g2) {
                        fieldLabel("Dose")
                        TextField("5 g, 1 capsule…", text: $draft.dose)
                            .submitLabel(.done)
                            .focused($focus, equals: .dose)
                            .onSubmit { focus = nil }
                            .modifier(EditorField())
                            .accessibilityIdentifier("supplementDose")
                    }
                    slots
                    if let reference {
                        Board("What the research says") {
                            EvidenceChip(name: reference.name)
                        } content: {
                            VStack(alignment: .leading, spacing: Space.g2) {
                                Text(reference.note).font(.subheadline)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text("Doses studied: \(reference.studied).").tSub()
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(14)
                        }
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
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("Save") {
                    store.save(draft)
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
                            Chip(title: ref.name, small: true) {
                                Feel.selection()
                                draft.name = ref.name
                                focus = .dose
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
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

// MARK: - One supplement's evidence

/// What the research says about one supplement, as an info sheet, with a
/// way to add it to your own list.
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
            VStack(alignment: .leading, spacing: Space.boardGap) {
                SheetHeader(title: reference.name) { dismiss() }
                Board("Evidence") {
                    EvidenceChip(name: reference.name)
                } content: {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Text("Graded for \(reference.outcome)").tCap()
                        Text(reference.note).font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    BoardRule()
                    BoardRow(title: "Doses studied", detail: reference.studied, divider: false)
                }
                Text("Bruut's own read of the research. Not medical advice: check with your doctor first, especially if you take medicine.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                if onList {
                    Label("On your list", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Sprint.done)
                        .frame(maxWidth: .infinity, minHeight: Space.minHit)
                } else {
                    Button("I take this", action: add)
                        .buttonStyle(.sprint(.secondary, .medium))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("addFromEvidence")
                }
            }
            .sprintScreen()
            .padding(.top, Space.g4)
            .padding(.bottom, Space.g4)
        }
        .scrollIndicators(.hidden)
        .bruutSheet([.medium, .large])
    }
}
