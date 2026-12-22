import SwiftUI

/// Settings › Units (build 29): a full page with back. Two rows, pounds
/// and inches (the default) or kilograms and centimetres; weights and
/// body measurements switch together. Onboarding asks no unit question:
/// its "You're set" page opens this one.
struct PrfUnitsPage: View {
    @Environment(WorkoutSession.self) private var session
    @AppStorage(Units.key) private var unitRaw = WeightUnit.lb.rawValue

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .lb }

    var body: some View {
        PrfPage(title: "Units", id: "unitsPage") {
            PrfTitle(title: "Units")
            VStack(spacing: 0) {
                row(.lb, title: "Pounds and inches", sub: "lb, in")
                row(.kg, title: "Kilograms and centimeters", sub: "kg, cm", last: true)
            }
            .padding(.top, 16)
            PrfNote(text: session.isActive ? "Finish the workout to change units."
                                           : "Your history converts both ways. Nothing is lost.", top: 12)
        }
    }

    private func row(_ u: WeightUnit, title: String, sub: String, last: Bool = false) -> some View {
        let on = unit == u
        return Button {
            guard !on, !session.isActive else { return }
            Feel.selection()
            unitRaw = u.rawValue
            Units.set(u)
            // The widgets and the Live Activity follow.
            HomeWidgets.refresh(session: session)
        } label: {
            PrfRowLabel(title: title, sub: sub, chevron: false, last: last)
                .overlay(alignment: .trailing) {
                    // The check every other pick on the profile wears.
                    BruutGlyphView(glyph: .check, size: 18, color: BruutColor.text)
                        .opacity(on ? 1 : 0)
                        .modifier(PrfGutter())
                        .accessibilityHidden(true)
                }
        }
        .buttonStyle(PrfPress())
        .disabled(session.isActive)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("unit-\(u.rawValue)")
    }
}
