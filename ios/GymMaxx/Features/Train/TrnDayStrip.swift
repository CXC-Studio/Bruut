import SwiftUI

/// This week's seven days, on Home and the finish receipt: the letter, the
/// tile with the workout's lift, the date. Done is emerald and today is the
/// one solid white tile (emerald once it's done, its date still red), with
/// no ring round it. Another day chosen has a white edge on its own tile,
/// which slides to the next; a missed day's dashes turn white instead. The first and the last tile stand on the page's
/// margins (`HomeWeekColumns`).
struct TrnDayStrip: View {
    let days: [HomeRowDay]
    let selected: Int
    let m: BruutMetrics
    /// Home's week complete (S7): today's tile filling from its foot, 0 to
    /// 1, over its "today" face. Nil when still.
    var fill: CGFloat? = nil
    /// The strip's own identifier, if the page names it.
    var stripID: String? = nil
    /// What the tiles sit on, for the record medal's ring.
    var behind: Color = BruutColor.surface
    /// A day to come's fill (`BruutWeekTile.coming`).
    var coming: Color = BruutColor.surface
    /// Home's: the letters and the dates stop growing at 1.6 times.
    var capped = false
    /// Home: the splash lands on the days.
    var splash = false
    /// Nil on the finish receipt, where the week is only to look at.
    let select: ((Int) -> Void)?
    @Namespace private var ring
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let side = m.weekTile
        HomeWeekColumns(side: side) {
            ForEach(days) { d in
                if let select {
                    Button { select(d.index) } label: { face(d, side: side) }
                        .buttonStyle(BruutPressStyle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(d.spoken)
                        .accessibilityAddTraits(d.index == selected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("homeDayTile\(d.index)")
                } else {
                    face(d, side: side)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(d.spoken)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("This week")
        .accessibilityIdentifier(stripID ?? "")
    }

    /// The letter, the tile and the date.
    private func face(_ d: HomeRowDay, side: CGFloat) -> some View {
        VStack(spacing: m.small ? HomeGrid.small.day : HomeGrid.tall.day) {
            Text(HomeWeek.letters[d.index])
                .font(font(d))
                .foregroundStyle(d.isToday || d.index == selected ? BruutColor.text : BruutColor.grey2)
                .frame(minHeight: 16)
            tile(d, side: side)
                .overlay {
                    if Self.edge(d, selected: selected) == .solid {
                        RoundedRectangle(cornerRadius: BruutRadius.tile(side), style: .continuous)
                            .strokeBorder(BruutColor.text, lineWidth: 2)
                            .matchedGeometryEffect(id: "ring", in: ring)
                            .allowsHitTesting(false)
                    }
                }
                // Over the edge, so a record day chosen keeps
                // its medal whole. While today fills (S7) it waits.
                .modifier(TrnDayMedal(on: d.record && !(d.isToday && fill != nil), behind: behind))
                .modifier(TrnDaySplash(index: d.index, on: splash))
            Text("\(Calendar.current.component(.day, from: d.date))")
                .font(font(d))
                .monospacedDigit()
                .foregroundStyle(d.isToday ? BruutColor.redText : (d.index == selected ? BruutColor.text : BruutColor.grey2))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(minHeight: 16)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(.rect)
    }

    private func font(_ d: HomeRowDay) -> Font {
        let weight: Font.Weight = d.isToday ? .semibold : .medium
        return capped ? BruutFont.capped(13, weight, type) : BruutFont.text(13, weight, type)
    }

    /// The white edge of the day chosen: round its tile, or in place of a
    /// missed day's own dashes. Today is marked by its solid tile already.
    enum Edge: Equatable { case none, solid, dashed }

    static func edge(_ d: HomeRowDay, selected: Int) -> Edge {
        guard d.index == selected, !d.isToday else { return .none }
        return d.look == .missed ? .dashed : .solid
    }

    /// Today is white until it's done, a rest day too: the strip's one mark
    /// for where you are.
    static func look(_ d: HomeRowDay) -> BruutWeekTile.Look {
        d.isToday && d.look != .done ? .today : d.look
    }

    @ViewBuilder
    private func tile(_ d: HomeRowDay, side: CGFloat) -> some View {
        let icon = (side * 0.5).rounded()
        let face = BruutWeekTile(look: Self.look(d), iconKey: d.icon, record: false, selected: false,
                                 side: side, iconSize: icon, medalSize: 13,
                                 behind: behind, coming: coming,
                                 dashes: Self.edge(d, selected: selected) == .dashed ? BruutColor.text : nil)
        if d.isToday, let fill {
            ZStack {
                BruutWeekTile(look: .today, iconKey: d.icon, selected: false, side: side,
                              iconSize: icon, medalSize: 13, behind: behind)
                // Reduce Motion: the trained face fades in, nothing travels.
                face
                    .mask(alignment: .bottom) {
                        Rectangle().frame(height: reduceMotion ? side : side * fill)
                    }
                    .opacity(reduceMotion ? fill : 1)
            }
        } else {
            face
        }
    }
}

/// A record day's medal on the corner of its tile.
private struct TrnDayMedal: ViewModifier {
    let on: Bool
    let behind: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // Laid over the tile, so the tile and its ring stay one view as the
        // medal comes.
        content
            .overlay {
                if on {
                    Color.clear.bruutMedalPin(size: 13, ring: behind)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .animation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion), value: on)
    }
}

/// Home's splash lands on the week's days (`SplashStage.noteDay`).
private struct TrnDaySplash: ViewModifier {
    let index: Int
    let on: Bool

    func body(content: Content) -> some View {
        if on {
            content
                .splashTarget { frame in SplashStage.shared.noteDay(index, frame) }
                .splashArrival(.day(index))
        } else {
            content
        }
    }
}
