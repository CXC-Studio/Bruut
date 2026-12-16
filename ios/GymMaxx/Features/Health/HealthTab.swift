import SwiftUI

/// Health, from round 06's layout without the modules the product no longer
/// has (readiness, sleep, labs and supplement advice): Home's header, the
/// body-weight trend card, the daily protein range, Home's steps and water
/// rows, and a MORE card. Opening this tab never starts a connection or
/// changes a goal.
struct HealthTab: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @State private var bodyStore = BodyStore.shared
    @State private var numbers = BodyNumbers.shared
    @State private var supplements = SupplementStore.shared
    @State private var adding = false
    @State private var toast: String?
    /// Where the page rests when it appears (shared rules §7): chosen once.
    @State private var rest: CGFloat?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        let now = HomeDemo.now
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let history = TrainingCalendar(visits: logs.map(\.date), now: now, calendar: TrainingLog.calendar)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BruutTabHeader(title: headline(now), date: now, streak: history.streak,
                               trained: history.trainedThisWeek)
                weightCard
                    .padding(.top, 16)
                proteinCard
                    .padding(.top, 16)
                VStack(spacing: 0) {
                    HomeRule()
                    HomeStepsRow(open: { path.append(Route.steps) }, identifier: "healthSteps")
                        .zoomSource(ZoomID.steps, in: zoom, cornerRadius: HomeOpen.cardRadius)
                    HomeRule()
                    HomeWaterRow(open: { path.append(Route.water) }, added: { toast = $0 }, identifier: "healthWater")
                        .zoomSource(ZoomID.water, in: zoom, cornerRadius: HomeOpen.cardRadius)
                    HomeRule()
                }
                .padding(.top, 24)
                moreCard
                    .padding(.top, 24)
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, rest ?? 0)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .tabTop(.health)
        .progressRest($rest, gap: 20)
        .statusFade()
        .bruutBackground(HomeOpen.page)
        .sheet(isPresented: $adding) { WeightEntrySheet(store: bodyStore, mode: .new) }
        .overlay(alignment: .bottom) {
            if let toast {
                UndoToast(message: toast) {
                    _ = WaterMoments.shared.perform { WaterStore.shared.undo() }
                    withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { self.toast = nil }
                }
                .padding(.bottom, 96)
                .transition(.opacity)
                .task(id: toast) {
                    try? await Task.sleep(for: .seconds(5))
                    withAnimation(.easeOut(duration: 0.2)) { self.toast = nil }
                }
            }
        }
        .task { await numbers.refresh() }
        .accessibilityIdentifier("healthTab")
    }

    /// "Thu, Dec 10 · Push Day today", as Home's date line on a training day.
    private func headline(_ now: Date) -> String {
        let date = HomeDate.line(now)
        guard !session.isActive, !DayKind.isRest else { return date }
        let name = session.today.title.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? date : "\(date) · \(name) today"
    }

    // MARK: Body weight

    private var weightCard: some View {
        let units = bodyStore.units
        let trend = bodyStore.trend
        let first = bodyStore.readings.first
        let last = bodyStore.latest
        return VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HomeCapsLabel(text: trend == nil ? "Body weight" : "Body weight · trend")
                        if let trend {
                            HomeNumberLine(number: BodyFormat.one(units.mass(trend)), unit: units.massSymbol, size: 34)
                                .progressLine()
                            Text(rateLine(units))
                                .font(HomeType.font(15, .semibold, type))
                                .foregroundStyle(Color.white)
                                .lineLimit(1).minimumScaleFactor(0.8)
                                .progressLine()
                        } else {
                            Text("No weigh-ins yet")
                                .font(HomeType.font(16, .semibold, type))
                                .foregroundStyle(Color.white)
                                .progressLine()
                            Text("Log one to start your trend. Everything else works without it.")
                                .font(HomeType.font(13, .medium, type))
                                .foregroundStyle(HomeOpen.grey)
                                .fixedSize(horizontal: false, vertical: true)
                                .progressLine()
                        }
                    }
                    Spacer(minLength: 0)
                    Button { adding = true } label: {
                        Label("Add weight", systemImage: "plus")
                            .font(HomeType.font(15, .semibold, type))
                            .foregroundStyle(Color.white)
                            .lineLimit(1)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(HealthLookKeys.key, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("healthAddWeight")
                }
                if bodyStore.trendDays.count >= 2 {
                    HealthTrendSpark(days: bodyStore.trendDays.suffix(120).map { $0 },
                                     readings: bodyStore.readings.suffix(120).map { $0 })
                        .frame(height: 64)
                        .padding(.top, 16)
                    HStack {
                        if let first {
                            Text("\(HomeDate.line(first.date)) · \(BodyFormat.one(units.mass(first.value))) \(units.massSymbol)")
                        }
                        Spacer(minLength: 8)
                        if let last {
                            Text("Last weigh-in \(BodyFormat.one(units.mass(last.value))) \(units.massSymbol)")
                        }
                    }
                    .font(HomeType.font(12, .semibold, type))
                    .foregroundStyle(HomeOpen.grey)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.top, 10)
                    .progressLine()
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeOpenSurface()
            .contentShape(.rect)
            // The card opens Body; Add weight inside it is its own button.
            .onTapGesture { path.append(Route.body) }
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Open body weight") { path.append(Route.body) }
            .accessibilityIdentifier("healthBody")
    }

    private func rateLine(_ units: BodyUnits) -> String {
        guard let rate = bodyStore.weeklyRate else { return "The trend settles over two weeks" }
        let shown = units.mass(abs(rate))
        if shown < 0.05 { return "Steady this month" }
        return "\(rate > 0 ? "Up" : "Down") \(BodyFormat.one(shown)) \(units.massSymbol) a week"
    }

    // MARK: Protein

    /// The calculator's daily range on your trend weight and Health's height.
    private var proteinRange: ClosedRange<Int>? {
        guard let kg = bodyStore.trend, let cm = numbers.stats.heightCm else { return nil }
        return ProteinEstimate(height: String(format: "%.1f", cm), weight: String(format: "%.2f", kg), imperial: false)?.range
    }

    private var proteinCard: some View {
        NavigationLink { YourNumbersView() } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    HomeCapsLabel(text: "Protein · your range")
                    Spacer()
                    Image(systemName: "chevron.right").font(HomeType.font(13, .bold, type))
                        .foregroundStyle(HomeOpen.grey).accessibilityHidden(true)
                }
                if let range = proteinRange {
                    HomeNumberLine(number: "\(range.lowerBound)–\(range.upperBound)", unit: "g a day", size: 30)
                        .progressLine()
                    Text("1.4–1.8 g per kg of your trend weight.")
                        .font(HomeType.font(15, .semibold, type)).foregroundStyle(Color.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .progressLine()
                    Text("Moves with your trend. Nothing to log.")
                        .font(HomeType.font(13, .medium, type)).foregroundStyle(HomeOpen.grey)
                        .progressLine()
                } else {
                    Text("Your daily range")
                        .font(HomeType.font(16, .semibold, type)).foregroundStyle(Color.white)
                        .progressLine()
                    Text("Enter your height and weight in the calculator. Nothing to log.")
                        .font(HomeType.font(13, .medium, type)).foregroundStyle(HomeOpen.grey)
                        .fixedSize(horizontal: false, vertical: true)
                        .progressLine()
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeOpenSurface()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("healthProtein")
    }

    // MARK: More

    private var moreCard: some View {
        let count = supplements.items.count
        let sites = bodyStore.siteReadings.keys.filter { $0 != .bodyFat }.count
        return VStack(alignment: .leading, spacing: 0) {
            HomeCapsLabel(text: "More").padding(.bottom, 4)
            NavigationLink { YourNumbersView() } label: {
                HealthMoreRow(symbol: "function", title: "Calculators", detail: "Maintenance, protein, body fat",
                              value: nil)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("healthCalculators")
            HomeRule()
            Button { path.append(Route.body) } label: {
                HealthMoreRow(symbol: "ruler", title: "Measurements",
                              detail: sites == 0 ? "Waist, chest, arms and more" : "\(sites) \(sites == 1 ? "site" : "sites") logged",
                              value: nil)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("healthMeasurements")
            HomeRule()
            Button { path.append(Route.supplements) } label: {
                HealthMoreRow(symbol: "pills", title: "Supplements", detail: "A plain list of what you take",
                              value: count == 0 ? nil : "\(count)")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("healthSupplements")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .homeOpenSurface()
    }
}

enum HealthLookKeys {
    /// The grey key fill, #1D1D20 (shared rules §2).
    static let key = Color(red: 29 / 255, green: 29 / 255, blue: 32 / 255)
}

/// A MORE row: a 40 pt bordered tile, the title over a grey line, a value
/// and a chevron on the row's centre line.
private struct HealthMoreRow: View {
    let symbol: String
    let title: String
    let detail: String
    let value: String?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(HomeType.font(16, .semibold, type))
                .foregroundStyle(Color.white)
                .frame(width: 40, height: 40)
                .overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(LiftTile.edge) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(HomeType.font(16, .semibold, type)).foregroundStyle(Color.white).progressLine()
                Text(detail).font(HomeType.font(13, .medium, type)).foregroundStyle(HomeOpen.grey)
                    .lineLimit(1).minimumScaleFactor(0.8).progressLine()
            }
            Spacer(minLength: 8)
            if let value {
                Text(value).font(HomeType.font(15, .semibold, type)).foregroundStyle(Color.white)
            }
            Image(systemName: "chevron.right").font(HomeType.font(13, .bold, type))
                .foregroundStyle(HomeOpen.grey).accessibilityHidden(true)
        }
        .frame(minHeight: 64)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The trend card's chart: weigh-ins as small grey dots, the trend as a
/// white line ending in a dot, scaled to the weights shown.
private struct HealthTrendSpark: View {
    let days: [TrendDay]
    let readings: [BodyReading]

    var body: some View {
        Canvas { context, size in
            guard let start = days.first?.day, let end = days.last?.day else { return }
            let values = days.map(\.trend) + readings.filter { $0.date >= start }.map(\.value)
            guard let lo = values.min(), let hi = values.max() else { return }
            let span = max(hi - lo, 0.5)
            let time = max(end.timeIntervalSince(start), 1)
            func point(_ date: Date, _ value: Double) -> CGPoint {
                CGPoint(x: 4 + (size.width - 8) * CGFloat(date.timeIntervalSince(start) / time),
                        y: 4 + (size.height - 8) * CGFloat(1 - (value - lo) / span))
            }
            for r in readings where r.date >= start {
                let p = point(r.date, r.value)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 1.6, y: p.y - 1.6, width: 3.2, height: 3.2)),
                             with: .color(Color.white.opacity(0.35)))
            }
            var line = Path()
            for (i, d) in days.enumerated() {
                let p = point(d.day, d.trend)
                if i == 0 { line.move(to: p) } else { line.addLine(to: p) }
            }
            context.stroke(line, with: .color(.white), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            if let lastDay = days.last {
                let p = point(lastDay.day, lastDay.trend)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(.white))
            }
        }
        .accessibilityHidden(true)
    }
}
