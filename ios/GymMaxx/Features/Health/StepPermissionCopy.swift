/// Disclosure for the optional Steps connection outside first-run setup.
enum StepPermissionCopy {
    struct HealthRow: Equatable {
        let icon: ObIcon
        let title: String
        let detail: String
        let asks: [HealthAsk]
        /// Bruut saves this kind too (`HealthAsk.save`).
        var saves: Bool { asks.contains { HealthAsk.save.contains($0) } }
    }

    /// Everything the one request covers (`HealthAsk.read` and `.save`),
    /// each kind on exactly one row.
    static let healthRows: [HealthRow] = [
        HealthRow(icon: .steps, title: "Steps", detail: "Daily counts and trends", asks: [.steps]),
        HealthRow(icon: .steps, title: "Walking and running distance", detail: "Distance alongside steps", asks: [.distance]),
        HealthRow(icon: .steps, title: "Flights climbed", detail: "Floors climbed today", asks: [.flights]),
    ]
}
