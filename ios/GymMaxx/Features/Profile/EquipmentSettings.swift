import SwiftUI

/// Bar and plates, the dumbbell rack, stacks and body weight. The plate
/// loader, the dumbbell strip and the +/− keys all read these.
struct EquipmentSettingsView: View {
    @AppStorage(Loading.barKey) private var bar = 45.0
    @AppStorage(Loading.platesKey) private var platesText = ""
    @AppStorage(Loading.dumbbellStepKey) private var dbStep = 5
    @AppStorage(Loading.dumbbellMaxKey) private var dbMax = 120
    @AppStorage(Loading.cableStepKey) private var cableStep = 5
    @AppStorage(Loading.machineStepKey) private var machineStep = 10
    @AppStorage(Loading.bodyweightKey) private var bodyweight = 184

    private var plates: [Double] { Loading.plates }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: "Only weights you can load", color: Sprint.coral)
                    Text("Equipment").tXL()
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

                barbellHero

                group("Dumbbells") {
                    Row {
                        TitleSub(title: "Jumps between pairs", sub: "What one tap of + adds")
                    } trailing: {
                        Picker("Jumps", selection: $dbStep) {
                            Text("5 lb").tag(5)
                            Text("10 lb").tag(10)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 128)
                        .accessibilityIdentifier("dumbbellStep")
                    }
                    Row(divider: false) {
                        TitleSub(title: "Heaviest pair", sub: "Suggestions stop here")
                    } trailing: {
                        Stepper("\(dbMax) lb", value: $dbMax, in: 25...200, step: 5)
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                            .fixedSize()
                    }
                }

                group("Cables and machines") {
                    Row {
                        TitleSub(title: "Cable stack", sub: "Weight per pin")
                    } trailing: {
                        Picker("Cable stack", selection: $cableStep) {
                            Text("5").tag(5); Text("10").tag(10); Text("15").tag(15)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 140)
                    }
                    Row(divider: false) {
                        TitleSub(title: "Machine stack", sub: "Weight per pin")
                    } trailing: {
                        Picker("Machine stack", selection: $machineStep) {
                            Text("5").tag(5); Text("10").tag(10); Text("20").tag(20)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 140)
                    }
                }

                group("Bodyweight lifts") {
                    Row(divider: false) {
                        TitleSub(title: "Your weight", sub: "Counts toward volume on pull-ups, dips and push-ups")
                    } trailing: {
                        Stepper("\(bodyweight) lb", value: $bodyweight, in: 80...400)
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                            .fixedSize()
                    }
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: platesText)
    }

    private func toggle(_ p: Double) {
        var list = plates
        if let i = list.firstIndex(of: p) {
            guard list.count > 1 else { return }
            list.remove(at: i)
        } else {
            list.append(p)
        }
        Loading.storePlates(list)
        platesText = UserDefaults.standard.string(forKey: Loading.platesKey) ?? ""
    }

    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: title).accessibilityAddTraits(.isHeader)
            ListCard { content() }
        }
    }

    /// The bar, the plates on the floor, and the smallest jump they make.
    private var barbellHero: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: "Your bar", color: Sprint.coral)
                    Menu {
                        Picker("Bar", selection: $bar) {
                            ForEach([45.0, 35.0, 33.0, 25.0, 15.0], id: \.self) { Text("\(Plates.text($0)) lb").tag($0) }
                        }
                    } label: {
                        HStack(alignment: .lastTextBaseline, spacing: Space.g1) {
                            Text(Plates.text(bar)).font(.display(56, .heavy)).monospacedDigit()
                                .foregroundStyle(.white)
                                .contentTransition(.numericText())
                                .padding(.trailing, 4)
                            Text("lb").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption.weight(.bold)).foregroundStyle(Sprint.coral)
                                .padding(.leading, 2)
                        }
                    }
                    .accessibilityLabel("Bar, \(Plates.text(bar)) pounds")
                    .accessibilityIdentifier("barPicker")
                }
                Spacer(minLength: Space.g2)
                VStack(alignment: .trailing, spacing: 2) {
                    Caps(text: "Smallest jump")
                    Text("\(Plates.text((plates.min() ?? 2.5) * 2)) lb")
                        .font(.display(24, .heavy)).monospacedDigit()
                        .contentTransition(.numericText())
                }
                .padding(.top, Space.g1)
                .accessibilityElement(children: .combine)
            }

            VStack(alignment: .leading, spacing: Space.g2) {
                Caps(text: "Plates you have · tap to change")
                HStack(spacing: 6) {
                    ForEach(Loading.allPlates, id: \.self) { p in
                        plateChip(p)
                    }
                }
            }
        }
        .padding(Space.g4)
        .background { HeroBackground(glow: Sprint.coral, ghost: .barbell) }
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
        .animation(Motion.brisk, value: bar)
        .animation(Motion.brisk, value: platesText)
    }

    private func plateChip(_ p: Double) -> some View {
        let on = plates.contains(p)
        return Button { toggle(p) } label: {
            Text(Plates.text(p))
                .font(.display(18, .heavy)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(on ? Sprint.coralInk : Sprint.muted)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(on ? Sprint.coral : Color.white.opacity(0.06), in: .rect(cornerRadius: Radius.small, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Plates.text(p)) lb plates")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("plate-\(Plates.text(p))")
    }
}
