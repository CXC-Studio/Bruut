import SwiftUI

// The widgets for review, without a Home Screen (Scripts/screens.sh). A
// Home Screen widget can't be opened by a launch argument, so this draws
// the very views the widget extension puts in its widgets (Shared/
// WidgetFaces.swift, LockFaces.swift, LiveFaces.swift) at the widgets'
// sizes, on a dark Home Screen or Lock Screen backdrop, with the mockups'
// demo numbers. Only with -uiTesting and -screen widgets<n>: never in
// normal use. It is a picture of the faces, not the system's widget: the
// timeline, Edit Widget, the buttons and the real Live Activity are not
// in it.

enum WidgetGallery {
    /// The page asked for, 1 to `pages`, or nil when this isn't a gallery launch.
    static var page: Int? {
        guard Motion.uiTesting, let screen = UserDefaults.standard.string(forKey: "screen"),
              screen.hasPrefix("widgets") else { return nil }
        return min(pages, max(1, Int(screen.dropFirst("widgets".count)) ?? 1))
    }

    static let pages = 16
}

struct WidgetGalleryView: View {
    let page: Int

    var body: some View {
        VStack(spacing: 12) {
            Text(GalleryDemo.title(page))
                .font(TileType.words(12, .semibold))
                .foregroundStyle(Color.white.opacity(0.55))
            content
        }
        .padding(.top, 60)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { GalleryBackdrop(lock: page == 7 || page == 15) }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var content: some View {
        let d = GalleryDemo.self
        switch page {
        case 1:
            stepsGrid([
                (d.steps(312), "312 · Track"), (d.steps(7_412), "7,412"),
                (d.steps(10_140), "10,140 · goal met"), (d.steps(11_206), "11,206 · past goal"),
                (d.steps(21_000), "21,000 · 2 laps"), (d.steps(100_000), "100,000 · 10 laps"),
            ]) { face in StepsSmallFace(face: face, style: .track) }
        case 2:
            VStack(spacing: 10) {
                stepsGrid([(d.steps(7_412), "Hourly · 7,412"), (d.steps(11_206), "Hourly · 11,206")]) { face in
                    StepsSmallFace(face: face, style: .hourly)
                }
                stepsGrid([(d.steps(312), "Hourly · 312"), (d.steps(7_412), "Stride · 7,412")]) { face in
                    StepsSmallFace(face: face, style: face.steps == 312 ? .hourly : .stride)
                }
                stepsGrid([(d.steps(11_206), "Stride · 11,206"), (d.steps(16_500), "Stride · 16,500")]) { face in
                    StepsSmallFace(face: face, style: .stride)
                }
            }
        case 3:
            VStack(spacing: 12) {
                StepsMediumFace(face: d.steps(7_412)).widget(338, 158)
                StepsMediumFace(face: d.steps(11_206)).widget(338, 158)
                StepsLargeFace(face: d.steps(7_412)).widget(338, 354)
            }
        case 4:
            VStack(spacing: 10) {
                waterGrid([(d.water(0), "Bottle · 0 oz"), (d.water(58), "Bottle · 58 oz"),
                      (d.water(100), "Bottle · 100 oz"), (d.water(156), "Bottle · 156 oz")]) { face in
                    WaterSmallFace(face: face, style: .bottle)
                }
                waterGrid([(d.water(0), "Loop · 0 oz"), (d.water(58), "Loop · 58 oz")]) { face in
                    WaterSmallFace(face: face, style: .loop)
                }
            }
        case 5:
            VStack(spacing: 10) {
                waterGrid([(d.water(100), "Loop · 100 oz"), (d.water(156), "Loop · 156 oz")]) { face in
                    WaterSmallFace(face: face, style: .loop)
                }
                waterGrid([(d.water(0), "Glasses · 0 oz"), (d.water(58), "Glasses · 58 oz"),
                      (d.water(100), "Glasses · 100 oz"), (d.water(156), "Glasses · 156 oz")]) { face in
                    WaterSmallFace(face: face, style: .glasses)
                }
            }
        case 6:
            VStack(spacing: 12) {
                WaterMediumFace(face: d.water(58)).widget(338, 158)
                WaterMediumFace(face: d.water(104)).widget(338, 158)
                WaterMediumFace(face: d.water(162)).widget(338, 158)
                stepsGrid([(d.steps(7_412), "Track · walker off"), (d.steps(4_300), "Track · 4,300")]) { face in
                    StepsSmallFace(face: face, style: .track, walker: face.steps != 7_412)
                }
            }
        case 7: lockScreen
        case 8: banners([.setReady, .lastSet, .resting, .nextLift])
        case 9: banners([.go, .record, .allIn, .complete])
        case 10:
            VStack(spacing: 10) {
                banners([.stillTraining, .empty])
                islands([.setReady, .resting])
            }
        case 11: islands([.go, .record, .nextLift, .allIn])
        case 12:
            VStack(spacing: 10) {
                islands([.complete, .stillTraining, .empty])
                compacts([.setReady, .lastSet])
            }
        case 13:
            compacts([.resting, .nextLift, .go, .record, .allIn, .complete, .stillTraining, .empty])
        case 14:
            minimals([.setReady, .lastSet, .resting, .go, .record, .complete, .stillTraining, .empty])
        case 15: lockSpacing
        default:
            // Walker A from 0 steps: the low counts, where the walked lane
            // is his fading trail (`TrackTrail`), then a side and the bottom.
            stepsGrid([
                (d.steps(0), "0 · Track"), (d.steps(150), "150"),
                (d.steps(312), "312"), (d.steps(1_000), "1,000"),
                (d.steps(2_500), "2,500 · right side"), (d.steps(7_500), "7,500 · left side"),
            ]) { face in StepsSmallFace(face: face, style: .track) }
        }
    }

    /// The rectangular Steps face before and after the even spacing, at
    /// about the height a phone gives it (60, measured from a Lock Screen
    /// photo) and at the gallery's 72, each in a faint outline of its
    /// bounds; then Water's at 60, spaced the same.
    private var lockSpacing: some View {
        let d = GalleryDemo.self
        return VStack(spacing: 16) {
            ForEach([CGFloat(60), 72], id: \.self) { (h: CGFloat) in
                HStack(spacing: 14) {
                    labelled("Before · \(Int(h)) pt") {
                        StepsRectangularFace(face: d.steps(312), numberTop: 20).frame(width: 160, height: h).faceBounds()
                    }
                    labelled("After · \(Int(h)) pt") {
                        StepsRectangularFace(face: d.steps(312)).frame(width: 160, height: h).faceBounds()
                    }
                }
            }
            HStack(spacing: 14) {
                labelled("After · 7,412") {
                    StepsRectangularFace(face: d.steps(7_412)).frame(width: 160, height: 60).faceBounds()
                }
                labelled("Water · after") {
                    WaterRectangularFace(face: d.water(58)).frame(width: 160, height: 60).faceBounds()
                }
            }
        }
    }

    // MARK: Layout

    private func stepsGrid<V: View>(_ items: [(StepsFace, String)], @ViewBuilder _ make: @escaping (StepsFace) -> V) -> some View {
        LazyVGrid(columns: [GridItem(.fixed(158), spacing: 18), GridItem(.fixed(158))], spacing: 10) {
            ForEach(items.indices, id: \.self) { i in
                labelled(items[i].1) { make(items[i].0).widget(158, 158) }
            }
        }
    }

    private func waterGrid<V: View>(_ items: [(WaterFace, String)], @ViewBuilder _ make: @escaping (WaterFace) -> V) -> some View {
        LazyVGrid(columns: [GridItem(.fixed(158), spacing: 18), GridItem(.fixed(158))], spacing: 10) {
            ForEach(items.indices, id: \.self) { i in
                labelled(items[i].1) { make(items[i].0).widget(158, 158) }
            }
        }
    }

    private func labelled<V: View>(_ caption: String, @ViewBuilder _ content: () -> V) -> some View {
        VStack(spacing: 5) {
            content()
            Text(caption)
                .font(TileType.words(10.5, .semibold))
                .foregroundStyle(Color.white.opacity(0.6))
                .lineLimit(1)
        }
    }

    private var lockScreen: some View {
        let d = GalleryDemo.self
        return VStack(spacing: 18) {
            Text("9:41")
                .font(TileType.number(84))
                .foregroundStyle(Color.white.opacity(0.94))
                .padding(.bottom, 6)
            HStack(spacing: 12) {
                labelled("Steps") { StepsCircularFace(face: d.steps(7_412), systemBackground: false) }
                labelled("Steps, goal") { StepsCircularFace(face: d.steps(12_410), systemBackground: false) }
                labelled("Water") { WaterCircularFace(face: d.water(58), systemBackground: false) }
            }
            HStack(spacing: 14) {
                labelled("Steps") { StepsRectangularFace(face: d.steps(7_412)).frame(width: 160, height: 72) }
                labelled("Water") { WaterRectangularFace(face: d.water(58)).frame(width: 160, height: 72) }
            }
            HStack(spacing: 14) {
                labelled("Steps, goal") { StepsRectangularFace(face: d.steps(12_410)).frame(width: 160, height: 72) }
                labelled("Water, goal") { WaterRectangularFace(face: d.water(104)).frame(width: 160, height: 72) }
            }
            VStack(spacing: 10) {
                StepsInlineFace(face: d.steps(7_412))
                WaterInlineFace(face: d.water(58))
            }
            .font(TileType.words(15, .semibold))
            .foregroundStyle(Color.white.opacity(0.92))
        }
    }

    private func banners(_ looks: [LiveLook]) -> some View {
        VStack(spacing: 12) {
            ForEach(looks.indices, id: \.self) { i in
                LiveBannerFace(face: GalleryDemo.live(looks[i]))
                    .frame(width: 364)
                    .background(LiveInk.banner)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                    }
            }
        }
    }

    private func islands(_ looks: [LiveLook]) -> some View {
        VStack(spacing: 12) {
            ForEach(looks.indices, id: \.self) { i in
                GalleryIsland(face: GalleryDemo.live(looks[i]))
            }
        }
    }

    private func compacts(_ looks: [LiveLook]) -> some View {
        VStack(spacing: 8) {
            ForEach(looks.indices, id: \.self) { i in
                GalleryStrip(face: GalleryDemo.live(looks[i]), minimal: false)
            }
        }
    }

    private func minimals(_ looks: [LiveLook]) -> some View {
        VStack(spacing: 8) {
            ForEach(looks.indices, id: \.self) { i in
                GalleryStrip(face: GalleryDemo.live(looks[i]), minimal: true)
            }
        }
    }
}

private extension View {
    /// A widget at its size on the widget's own surface.
    func widget(_ width: CGFloat, _ height: CGFloat) -> some View {
        frame(width: width, height: height).modifier(FaceSurface())
    }

    /// A Lock Screen face's bounds as a faint outline, so its spacing reads
    /// against the height it has.
    func faceBounds() -> some View {
        overlay { Rectangle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5) }
    }
}

/// The wallpaper (widgets.html `.wp`, `.wp.lk`).
private struct GalleryBackdrop: View {
    let lock: Bool

    var body: some View {
        ZStack {
            Color(red: lock ? 0.063 : 0.094, green: lock ? 0.063 : 0.090, blue: lock ? 0.071 : 0.102)
            if lock {
                RadialGradient(colors: [Color(red: 0.227, green: 0.227, blue: 0.267), .clear],
                               center: UnitPoint(x: 0.7, y: 0.1), startRadius: 0, endRadius: 420)
                RadialGradient(colors: [Color(red: 0.176, green: 0.153, blue: 0.141), .clear],
                               center: UnitPoint(x: 0, y: 0.8), startRadius: 0, endRadius: 380)
            } else {
                RadialGradient(colors: [Color(red: 0.231, green: 0.208, blue: 0.188), .clear],
                               center: UnitPoint(x: 0.2, y: 0.18), startRadius: 0, endRadius: 360)
                RadialGradient(colors: [Color(red: 0.149, green: 0.169, blue: 0.212), .clear],
                               center: UnitPoint(x: 0.9, y: 0.7), startRadius: 0, endRadius: 380)
            }
        }
        .ignoresSafeArea()
    }
}

/// The expanded island (`islX`): 368 wide, corner 46, the camera at the
/// top, the leading and trailing regions beside it, the bottom under.
private struct GalleryIsland: View {
    let face: LiveFace

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 46, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                IslandLeadingFace(face: face)
                Spacer(minLength: 8)
                IslandTrailingFace(face: face)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            Spacer(minLength: 0)
            IslandBottomFace(face: face)
                .padding(.bottom, 14)
        }
        .frame(width: 368, height: IslandBottomFace.height(face.look))
        .background(Color.black, in: shape)
        .overlay(alignment: .top) {
            Capsule().fill(Color(red: 0.051, green: 0.051, blue: 0.059)).frame(width: 125, height: 37)
        }
        .overlay {
            if let line = IslandBottomFace.keyline(face.look) { shape.strokeBorder(line, lineWidth: 1.5) }
        }
    }
}

/// The status bar with the compact pill (`islC`) or the minimal bubble (`islMin`).
private struct GalleryStrip: View {
    let face: LiveFace
    let minimal: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text("9:41")
                .font(TileType.words(15, .semibold))
                .foregroundStyle(Color.white)
                .offset(x: 30, y: 20)
            if minimal {
                Capsule().fill(Color.black).frame(width: 125, height: 37).offset(x: 121, y: 11)
                IslandMinimalFace(face: face)
                    .frame(width: 37, height: 37)
                    .background(Color.black, in: .circle)
                    .offset(x: 253, y: 11)
            } else {
                HStack {
                    IslandCompactLeadingFace(face: face)
                    Spacer(minLength: 8)
                    IslandCompactTrailingFace(face: face)
                }
                .padding(.leading, 13)
                .padding(.trailing, 14)
                .frame(width: 226, height: 37)
                .background(Color.black, in: .capsule)
                .offset(x: 82, y: 11)
            }
        }
        .frame(width: 390, height: 60, alignment: .topLeading)
        .background(Color(red: 0.102, green: 0.102, blue: 0.114), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// The mockups' demo day: 7,412 steps by 6:42 PM (11,206 by 9:12 PM,
/// goal met at 7:44 PM), 58 oz of 100 with a 12 oz drink, and the Push Day
/// mid-workout.
enum GalleryDemo {
    static func title(_ page: Int) -> String {
        switch page {
        case 1: "Steps · small · Track"
        case 2: "Steps · small · Hourly and Stride"
        case 3: "Steps · medium (Hourly) 7,412 and 11,206 · large 7,412"
        case 4: "Water · small · Bottle and Loop"
        case 5: "Water · small · Loop and Glasses"
        case 6: "Water · medium 58, 104, 162 oz · Track, walker off"
        case 7: "Lock Screen · Steps and Water"
        case 8, 9, 10: "Live Activity · Lock Screen"
        case 11: "Dynamic Island · expanded"
        case 12: "Dynamic Island · expanded and compact"
        case 13: "Dynamic Island · compact"
        case 14: "Dynamic Island · minimal"
        case 15: "Lock Screen · Steps rectangular, before and after"
        default: "Steps · small · Track, the walker from 0 steps"
        }
    }

    private static let cal = Calendar.current
    private static let hours = [0, 0, 0, 0, 0, 0, 60, 720, 880, 310, 260, 640, 1_280, 420, 350, 290, 910, 1_204, 88, 0, 0, 0, 0, 0]
    private static let usual = [0, 0, 0, 0, 0, 0, 180, 640, 780, 430, 360, 520, 900, 470, 410, 380, 720, 960, 700, 460, 260, 130, 40, 0]

    /// Steps at a count: the mockup's day shape scaled to it, the hour now
    /// 6 PM before the goal and 9 PM after it, a mile a 2,180 steps.
    static func steps(_ n: Int) -> StepsFace {
        let goal = 10_000
        var day = hours
        var now = 18
        if n >= goal {
            day[18] = 1_450
            day[19] = 1_620
            day[20] = 610
            day[21] = 202
            now = 21
        } else if n < 1_000 {
            day = Array(repeating: 0, count: 24)
            day[6] = 120
            day[7] = 192
            now = 7
        }
        let sum = max(1, day.reduce(0, +))
        let scaled = day.map { $0 * n / sum }
        let today = cal.startOfDay(for: .now)
        let metAt = n >= goal ? cal.date(bySettingHour: 19, minute: 44, second: 0, of: today) : nil
        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        // The mockup draws Monday's 9,400 green; a met day here is one at
        // the goal, so Monday walks 10,200.
        let past = [10_200, 11_200, 6_800, 10_400]
        let week: [StepsWeekColumn] = (0..<7).map { i in
            if i < 4 { return StepsWeekColumn(letter: letters[i], name: names[i], steps: past[i], state: past[i] >= goal ? .met : .short) }
            if i == 4 { return StepsWeekColumn(letter: letters[i], name: names[i], steps: n, state: n >= goal ? .met : .today) }
            return StepsWeekColumn(letter: letters[i], name: names[i], steps: 0, state: .future)
        }
        return StepsFace(loaded: true, steps: n, goal: goal, miles: Double(n) * 0.000459, hours: scaled, usual: usual,
                         hourNow: now, metAt: metAt, week: week)
    }

    /// Water at an amount of 100 oz, drinking 12 oz.
    static func water(_ oz: Int) -> WaterFace {
        WaterFace(loaded: true, amount: oz, goal: 100, drink: 12, unit: "oz", addText: "+12 oz", drinkText: "12 oz",
                  progress: Double(oz) / 100)
    }

    /// The Push Day in each of the activity's looks (widgets.html).
    static func live(_ look: LiveLook) -> LiveFace {
        typealias State = WorkoutActivityAttributes.ContentState
        let now = Date.now
        let start = now.addingTimeInterval(-(24 * 60 + 18))
        var name = "Push Day"
        var began = start
        let state: State
        switch look {
        case .setReady:
            state = State(phase: .ready, lift: "Incline Press", set: 2, of: 3, load: "70 × 10", restStarts: nil, restEnds: nil, record: nil, done: 6, total: 20,
                          liftDone: 1, glyph: "dumbbell", track: "dddd|dco|oooo|ooo|ooo|ooo")
        case .lastSet:
            began = now.addingTimeInterval(-(31 * 60 + 50))
            state = State(phase: .ready, lift: "Incline Press", set: 3, of: 3, load: "70 × 10", restStarts: nil, restEnds: nil, record: nil, done: 7, total: 20,
                          liftDone: 2, glyph: "dumbbell", track: "dddd|ddc|oooo|ooo|ooo|ooo")
        case .resting:
            state = State(phase: .resting, lift: "Incline Press", set: 3, of: 3, load: "70 × 10",
                          restStarts: now.addingTimeInterval(-33), restEnds: now.addingTimeInterval(87), record: nil, done: 7, total: 20,
                          liftDone: 2, glyph: "dumbbell", track: "dddd|ddc|oooo|ooo|ooo|ooo")
        case .nextLift:
            state = State(phase: .resting, lift: "Cable Fly", set: 1, of: 4, load: "35 × 12",
                          restStarts: now.addingTimeInterval(-33), restEnds: now.addingTimeInterval(87), record: nil, done: 7, total: 20,
                          liftDone: 0, glyph: "stack", track: "dddd|ddd|cooo|ooo|ooo|ooo")
        case .go:
            began = now.addingTimeInterval(-(26 * 60 + 40))
            state = State(phase: .ready, lift: "Incline Press", set: 3, of: 3, load: "70 × 10", restStarts: nil, restEnds: nil, record: nil, done: 7, total: 20,
                          liftDone: 2, glyph: "dumbbell", track: "dddd|ddc|oooo|ooo|ooo|ooo")
        case .record:
            state = State(phase: .resting, lift: "Incline Press", set: 2, of: 3, load: "140 × 8",
                          restStarts: now.addingTimeInterval(-4), restEnds: now.addingTimeInterval(116), record: "140 × 8",
                          done: 12, total: 20, liftDone: 1, recordLift: "Overhead Press", records: 1, glyph: "barbell",
                          track: "dddd|ddd|dddd|rco|ooo|ooo")
        case .allIn:
            began = now.addingTimeInterval(-(46 * 60 + 2))
            state = State(phase: .allIn, lift: "Tricep Pushdown", set: 3, of: 3, load: "65 × 12", restStarts: nil, restEnds: nil, record: nil, done: 20, total: 20,
                          liftDone: 3, records: 1, glyph: "stack", track: "dddd|ddd|dddd|drd|ddd|ddd")
        case .complete:
            state = State(phase: .finished, lift: "Tricep Pushdown", set: 3, of: 3, load: "65 × 12", restStarts: nil, restEnds: nil, record: nil, done: 20, total: 20,
                          liftDone: 3, volume: 21_340, records: 1, duration: 48 * 60, track: "dddd|ddd|dddd|drd|ddd|ddd")
        case .stillTraining:
            began = now.addingTimeInterval(-(72 * 60 + 40))
            state = State(phase: .ready, lift: "Lateral Raise", set: 1, of: 3, load: "20 × 15", restStarts: nil, restEnds: nil, record: nil, done: 14, total: 20,
                          liftDone: 0, lastLogged: now.addingTimeInterval(-45 * 60), glyph: "dumbbell",
                          track: "dddd|ddd|dddd|ddd|coo|ooo")
        case .empty:
            name = "Workout"
            began = now.addingTimeInterval(-130)
            state = State(phase: .ready, lift: "", set: 0, of: 0, load: "", restStarts: nil, restEnds: nil, record: nil, done: 0, total: 0)
        }
        return LiveFace(name: name, start: began, state: state, look: look)
    }
}
