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
            PrfTitle(label: "", title: "Units")
            VStack(spacing: 0) {
                row(.lb, title: "Pounds and inches", sub: "lb, in")
                PrfHair()
                row(.kg, title: "Kilograms and centimetres", sub: "kg, cm")
            }
            .padding(.top, 16)
            PrfNote(text: session.isActive ? "Finish the workout to change units."
                                           : "Your history converts both ways. Nothing is lost.", top: 12)
        }
    }

    private func row(_ u: WeightUnit, title: String, sub: String) -> some View {
        let on = unit == u
        return Button {
            guard !on, !session.isActive else { return }
            Feel.selection()
            unitRaw = u.rawValue
            Units.set(u)
            // The widgets and the Live Activity follow.
            HomeWidgets.refresh(session: session)
        } label: {
            PrfRowLabel(title: title, sub: sub, chevron: false)
                .overlay(alignment: .trailing) {
                    if on {
                        ObTick(on: true, size: 22)
                            .padding(.trailing, 20)
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(PrfPress())
        .disabled(session.isActive)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("unit-\(u.rawValue)")
    }
}
