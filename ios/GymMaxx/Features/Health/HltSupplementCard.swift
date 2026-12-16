import SwiftUI

/// Supplements on Health: today's count in large type, and each one with a
/// target big enough to tick without aiming. The header opens the page.
struct HltSupplementCard: View {
    let m: BruutMetrics
    let open: () -> Void
    @State private var store = SupplementStore.shared
    @State private var adding: SupplementEntry?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let most = 8

    /// Your list in the day's order, as on the page.
    private var ordered: [SupplementEntry] {
        SupplementSlot.allCases.flatMap { slot in store.items.filter { $0.slot == slot } }
    }

    var body: some View {
        let items = ordered
        PrgCard(m: m) {
            header(items)
            if !items.isEmpty {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(Array(items.prefix(Self.most))) { item in
                        cell(item)
                    }
                }
                .padding(.top, 12)
                if items.count > Self.most {
                    Button(action: open) {
                        Text("+\(items.count - Self.most) more")
                            .font(BruutFont.text(13, .semibold, type))
                            .foregroundStyle(BruutColor.grey1)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(PrgRowButtonStyle())
                    .accessibilityIdentifier("healthMoreSupplements")
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if items.isEmpty {
                Button("Add") { adding = SupplementEntry(name: "", dose: "", slot: .morning) }
                    .buttonStyle(BruutPillStyle(ink: BruutColor.text, fill: BruutColor.raised, outline: BruutColor.rim3))
                    .padding(.top, 6)
                    .padding(.trailing, 6)
                    .accessibilityLabel("Add supplement")
                    .accessibilityIdentifier("healthAddSupplement")
            }
        }
        .onAppear { store.reload() }
        .sheet(item: $adding) { entry in SupplementEditor(draft: entry, isNew: true) }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: type.isAccessibilitySize ? 1 : 2)
    }

    private func header(_ items: [SupplementEntry]) -> some View {
        let taken = store.takenToday
        let all = !items.isEmpty && taken == items.count
        return Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                PrgCardLabel(label: "Supplements", chevron: !items.isEmpty)
                if items.isEmpty {
                    Text("Nothing added")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                        .padding(.top, 8)
                } else {
                    PrgNumberRow(value: "\(taken)", unit: "of \(items.count) taken",
                                 color: all ? BruutColor.green : BruutColor.text, size: m.tileNumber)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Supplements")
        .accessibilityValue(items.isEmpty ? "Nothing added" : "\(taken) of \(items.count) taken")
        .accessibilityHint("Opens supplements")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("healthSupplements")
    }

    /// The whole cell ticks it: a solid green disc once taken.
    private func cell(_ item: SupplementEntry) -> some View {
        let on = store.isTaken(item)
        return Button {
            Feel.warmupDone()
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) { store.toggle(item.id) }
        } label: {
            HStack(spacing: 10) {
                if on {
                    BruutDoneDisc(size: 24)
                } else {
                    Circle().strokeBorder(BruutColor.grey3, lineWidth: 1.5)
                        .frame(width: 24, height: 24)
                }
                Text(item.name)
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(BruutColor.raised, in: .rect(cornerRadius: 14, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Taken today: \(item.name)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("healthTake-\(item.name)")
    }
}
