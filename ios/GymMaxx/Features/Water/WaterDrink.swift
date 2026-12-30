import SwiftUI

// "Your drink" (design/bruut-ahead/DESIGN.md, "Water", "Quick-add size"):
// one saved size that every one-tap add uses, the Water page's white
// button, Home's tile, the widgets, Lock Screen and Control Center. Set
// here, from Water settings or by touch and hold on the add. "Other" adds a
// different amount once without changing it.

// MARK: - Your drink

/// Six presets with a picture that grows with the size, a custom stepper
/// (1 oz or 10 ml a step, 4 to 64 oz or 100 to 2,000 ml), and the one
/// white "Use 20 oz", which saves it everywhere.
struct YourDrinkSheet: View {
    @State private var water = WaterStore.shared
    /// The size picked, in the display unit.
    @State private var amount: Double
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        let w = WaterStore.shared
        _amount = State(initialValue: w.unit.rounded(w.quickAddMilliliters, style: .preset))
    }

    private var unit: WaterUnit { water.unit }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            // The sheet's hero (health-pages.html, Your drink): × top left,
            // YOUR DRINK caps, the size as the verdict with its name beside it.
            HStack(spacing: Space.g3) {
                HeaderCircle(systemName: "xmark", label: "Close") { dismiss() }
                    .accessibilityIdentifier("sheetClose")
                Text("Your drink")
                    .font(HealthLook.pageCaps)
                    .tracking(0.95)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.faint)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            .padding(.top, Space.g2)
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                let parts = label(amount).split(separator: " ", maxSplits: 1).map(String.init)
                HealthHeadline(text: parts.first ?? "", unit: parts.count > 1 ? parts[1] : nil)
                    .fixedSize()
                if let name = presetName(amount) {
                    Text(name + ".").wide(.pad).foregroundStyle(Color.white).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            Text("What you usually drink at once. One tap adds it on Health, on Water, in your widgets, on the Lock Screen and in Control Center.")
                .font(HealthLook.why)
                .foregroundStyle(Sprint.faint)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, -Space.g1)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.g2), count: 3), spacing: Space.g2) {
                ForEach(Array(unit.presets.enumerated()), id: \.offset) { i, p in
                    preset(i, p)
                }
            }
            custom
            Button("Use \(label(amount))") { save() }
                .buttonStyle(.sprint(.primary, .large))
                .accessibilityIdentifier("useDrink")
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g3)
        .padding(.bottom, Space.g2)
        .frame(maxHeight: .infinity, alignment: .top)
        // The whole sheet under the grabber and no more, as drawn.
        .presentationDetents([.height(600), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Ahead.sheet)
        .presentationCornerRadius(34)
        .accessibilityIdentifier("yourDrinkSheet")
    }

    private func label(_ value: Double) -> String { unit.drinkLabel(unit.inMilliliters(value)) }

    /// "Can" for a preset size, nil for a custom one.
    private func presetName(_ value: Double) -> String? {
        unit.presets.firstIndex { abs($0 - value) < 0.01 }.map { unit.presetNames[$0] }
    }

    private func preset(_ i: Int, _ p: Double) -> some View {
        let on = abs(p - amount) < 0.01
        return Button {
            withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { amount = p }
            Feel.selection()
        } label: {
            VStack(spacing: 4) {
                DrinkPicture(index: i)
                    .frame(height: 40)
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    let text = label(p)
                    let parts = text.split(separator: " ", maxSplits: 1).map(String.init)
                    Text(parts.first ?? text).wide(.row)
                    if parts.count > 1 {
                        Text(parts[1]).font(.caption2.weight(.semibold)).foregroundStyle(BruutColor.grey1)
                    }
                }
                .foregroundStyle(Color.white)
                .lineLimit(1)
                Text(unit.presetNames[i])
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(BruutColor.grey1)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(HealthLook.drinkTile, in: .rect(cornerRadius: 18, style: .continuous))
            .overlay {
                if on { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white, lineWidth: 2) }
            }
            .overlay(alignment: .topTrailing) {
                if on {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Sprint.onPrimary)
                        .frame(width: 20, height: 20)
                        .background(Color.white, in: .circle)
                        .offset(x: 5, y: -5)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(WaterPress())
        .accessibilityLabel("\(unit.presetNames[i]), \(unit.spoken(unit.inMilliliters(p), style: .preset))")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("drinkPreset-\(i)")
    }

    private var custom: some View {
        HStack(spacing: Space.g3) {
            Text("Custom").font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
            Spacer(minLength: Space.g2)
            DrinkStepper(amount: $amount, range: unit.drinkRange, step: unit.drinkStep) { label($0) }
        }
        .padding(.horizontal, Space.g4)
        .frame(minHeight: 52)
        .background(HealthLook.drinkTile, in: .rect(cornerRadius: 18, style: .continuous))
    }

    private func save() {
        if water.setQuickAdd(amount, unit: unit) {
            Feel.entered()
            dismiss()
        } else {
            Feel.error()
        }
    }
}

// MARK: - A different amount

/// "Other" on the Water page: an amount added once. The stepper, quick
/// sizes, the white "Add 16 oz", and "Make 16 oz my drink", which saves the
/// size as your drink and adds nothing.
struct OtherAmountSheet: View {
    /// Adds the amount, in millilitres.
    let onAdd: (Double) -> Void
    @State private var water = WaterStore.shared
    @State private var amount: Double
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(onAdd: @escaping (Double) -> Void) {
        self.onAdd = onAdd
        let w = WaterStore.shared
        let drink = w.unit.rounded(w.quickAddMilliliters, style: .preset)
        let glass = w.unit.presets[2]
        _amount = State(initialValue: abs(glass - drink) < 0.01 ? w.unit.presets[4] : glass)
    }

    private var unit: WaterUnit { water.unit }

    /// 8 · 12 · 16 · 24 · 32 oz, or 250 · 350 · 500 · 750 ml · 1 L.
    private var quick: [Double] {
        unit.presets.enumerated().filter { $0.offset != 3 }.map(\.element)
    }

    private func label(_ value: Double) -> String { unit.drinkLabel(unit.inMilliliters(value)) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            Text("A different amount")
                .wide(.pad)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Space.g4)
            Text("Just this once. Your drink stays \(water.drinkText).")
                .font(.footnote.weight(.medium))
                .foregroundStyle(HealthLook.sheetNote)
                .padding(.top, -Space.g2)
            HStack {
                roundButton("minus", label: "Less") { change(-unit.drinkStep) }
                Spacer(minLength: Space.g2)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    let parts = label(amount).split(separator: " ", maxSplits: 1).map(String.init)
                    Text(parts.first ?? "").wide(.door).contentTransition(.numericText())
                    if parts.count > 1 {
                        Text(parts[1]).font(HealthLook.bigUnit).foregroundStyle(BruutColor.grey1)
                    }
                }
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Amount")
                .accessibilityValue(unit.spoken(unit.inMilliliters(amount), style: .preset))
                .accessibilityAdjustableAction { d in change(d == .increment ? unit.drinkStep : -unit.drinkStep) }
                Spacer(minLength: Space.g2)
                roundButton("plus", label: "More") { change(unit.drinkStep) }
            }
            HStack(spacing: Space.g2) {
                ForEach(quick, id: \.self) { q in
                    Button {
                        withAnimation(BruutSpring.pick(BruutSpring.rollFast, reduceMotion: reduceMotion)) { amount = q }
                        Feel.selection()
                    } label: {
                        AheadChip(title: unit == .milliliters && q >= 1_000 ? "1 L" : unit.number(unit.inMilliliters(q), style: .preset),
                                  picked: abs(q - amount) < 0.01)
                    }
                    .buttonStyle(WaterPress())
                    .accessibilityLabel(unit.spoken(unit.inMilliliters(q), style: .preset))
                }
            }
            Button {
                onAdd(unit.inMilliliters(amount))
                dismiss()
            } label: {
                Label("Add \(label(amount))", systemImage: "drop.fill")
            }
            .buttonStyle(.sprint(.primary, .large))
            .accessibilityIdentifier("addOther")
            Button {
                if water.setQuickAdd(amount, unit: unit) {
                    Feel.entered()
                    dismiss()
                } else {
                    Feel.error()
                }
            } label: {
                Text("Make \(label(amount)) my drink")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: Space.minHit)
            }
            .buttonStyle(WaterPress())
            .accessibilityIdentifier("makeMyDrink")
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g3)
        .padding(.bottom, Space.g2)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .presentationBackground(HealthLook.drinkSheet)
        .presentationCornerRadius(38)
    }

    private func change(_ by: Double) {
        let next = min(max(amount + by, unit.drinkRange.lowerBound), unit.drinkRange.upperBound)
        guard next != amount else { Feel.error(); return }
        withAnimation(BruutSpring.pick(BruutSpring.rollFast, reduceMotion: reduceMotion)) { amount = next }
        Feel.selection()
    }

    private func roundButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.headline.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(width: 56, height: 56)
                .background(HealthLook.drinkButton, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(WaterPress())
        .accessibilityLabel(label)
    }
}

// MARK: - Pieces

/// − 20 oz +: a small stepper in the drink's own steps.
struct DrinkStepper: View {
    @Binding var amount: Double
    let range: ClosedRange<Double>
    let step: Double
    let label: (Double) -> String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Space.g2) {
            button("minus", by: -step)
            Text(label(amount))
                .wide(.row)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .frame(minWidth: 72)
                .contentTransition(.numericText())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Custom size")
                .accessibilityValue(label(amount))
                .accessibilityAdjustableAction { d in move(d == .increment ? step : -step) }
            button("plus", by: step)
        }
    }

    private func button(_ icon: String, by: Double) -> some View {
        Button { move(by) } label: {
            Image(systemName: icon)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(width: 34, height: 34)
                .background(HealthLook.drinkButton, in: .circle)
                .contentShape(MinHitShape())
        }
        .buttonStyle(WaterPress())
        .accessibilityLabel(by > 0 ? "More" : "Less")
    }

    private func move(_ by: Double) {
        // Off-step sizes (a converted preset) land on the step first.
        let snapped = (by > 0 ? (amount / step).rounded(.down) : (amount / step).rounded(.up)) * step
        let next = min(max(snapped + by, range.lowerBound), range.upperBound)
        guard next != amount else { Feel.error(); return }
        withAnimation(BruutSpring.pick(BruutSpring.rollFast, reduceMotion: reduceMotion)) { amount = next }
        Feel.selection()
    }
}

/// A preset's picture: three glasses then three bottles, each a little
/// taller than the last, with water in the bottom part.
struct DrinkPicture: View {
    let index: Int

    var body: some View {
        let bottle = index >= 3
        let scale = 0.55 + 0.09 * CGFloat(index)
        let water: Color = Sprint.water
        GeometryReader { geo in
            let h = geo.size.height * min(1, scale)
            let w = h * (bottle ? 0.42 : 0.62)
            ZStack(alignment: .bottom) {
                DrinkShape(bottle: bottle)
                    .fill(Color.white.opacity(0.10))
                DrinkShape(bottle: bottle)
                    .fill(water)
                    .mask(alignment: .bottom) { Rectangle().frame(height: h * 0.62) }
                DrinkShape(bottle: bottle)
                    .stroke(Color.white.opacity(0.7), lineWidth: 1.2)
            }
            .frame(width: w, height: h)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// A glass (a little wider at the top) or a bottle (a neck and a cap).
nonisolated struct DrinkShape: Shape {
    let bottle: Bool

    func path(in r: CGRect) -> Path {
        var p = Path()
        if bottle {
            let neck = r.width * 0.42
            let shoulder = r.minY + r.height * 0.3
            p.addRoundedRect(in: CGRect(x: r.midX - neck / 2, y: r.minY, width: neck, height: r.height * 0.14),
                             cornerSize: CGSize(width: 1.5, height: 1.5))
            p.move(to: CGPoint(x: r.midX - neck / 2, y: r.minY + r.height * 0.16))
            p.addLine(to: CGPoint(x: r.midX + neck / 2, y: r.minY + r.height * 0.16))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: shoulder), control: CGPoint(x: r.maxX, y: r.minY + r.height * 0.18))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - 3))
            p.addQuadCurve(to: CGPoint(x: r.maxX - 3, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + 3, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - 3), control: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: shoulder))
            p.addQuadCurve(to: CGPoint(x: r.midX - neck / 2, y: r.minY + r.height * 0.16),
                           control: CGPoint(x: r.minX, y: r.minY + r.height * 0.18))
            p.closeSubpath()
        } else {
            let inset = r.width * 0.1
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - inset, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + inset, y: r.maxY))
            p.closeSubpath()
        }
        return p
    }
}
