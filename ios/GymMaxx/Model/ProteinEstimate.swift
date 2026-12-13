import Foundation

/// A transient total daily reference for adults who lift. No intake or goal state.
/// The 1.4–1.8 band is a product choice around the ~1.6 g/kg research estimate
/// (Morton et al., doi:10.1136/bjsports-2017-097608). The height adjustment
/// is an unvalidated display heuristic, not a body-composition measurement.
struct ProteinEstimate: Equatable, Sendable {
    let referenceKg: Double
    let usesReference: Bool
    let range: ClosedRange<Int>

    init?(adultConfirmed: Bool, height: String, weight: String, imperial: Bool) {
        guard adultConfirmed,
              let h = TDEE.measurement(height), let w = TDEE.measurement(weight),
              h <= 230, w <= 552 else { return nil }

        // Parse up to six decimal places. Keep conversions exact through the
        // final nearest-5 g rounding, including exact halves like 62.5 kg.
        let heightTicks = Int128((h * 1e6).rounded()) * (imperial ? 254 : 100) // 10^-10 m
        let massTicks = Int128((w * 1e6).rounded()) * (imperial ? 45_359_237 : 100_000_000) // 10^-14 kg
        let metre: Int128 = 10_000_000_000
        let kg: Int128 = 100_000_000_000_000
        guard (120 * (metre / 100)...230 * (metre / 100)).contains(heightTicks),
              (35 * kg...250 * kg).contains(massTicks) else { return nil }

        // min(entered kg, 27.5 × metres²), both expressed in 10^-21 kg.
        let scale = metre * metre * 10
        let mass = massTicks * (scale / kg)
        let limit = 275 * heightTicks * heightTicks
        let basis = min(mass, limit)
        referenceKg = Double(basis) / Double(scale)
        usesReference = mass > limit
        func grams(_ tenths: Int128) -> Int {
            Int((basis * tenths + 25 * scale) / (50 * scale)) * 5
        }
        range = grams(14)...grams(18)
    }
}
