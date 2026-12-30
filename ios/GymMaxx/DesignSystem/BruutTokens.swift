import SwiftUI
import UIKit

// The Bruut design tokens (mockups/app-v1, the owner's decisions of 14 and
// 15 Dec 2026): neutral greys, emerald for done, red for the brand and the
// one Start, gold only for records. No glows, tints, grain, sparkles or
// gradients on containers. One page and one container for the whole app
// (the owner, 30 Dec 2026: every page as Home's); the older kits (`Sprint`,
// `HomeOpen`, `BoardPalette`, `Ahead`) read the same neutrals.

// MARK: - Colour

enum BruutColor {
    static func hex(_ v: UInt32, _ alpha: Double = 1) -> Color {
        Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
              blue: Double(v & 0xFF) / 255, opacity: alpha)
    }

    /// #151515: the page, under every screen, sheet and cover (Home's grey
    /// of build 32, on the whole app since build 33).
    static let page = hex(0x151515)
    /// Home's page is the app's.
    static let homePage = page
    /// #202023: every container on the page: cards, tiles, the docked pads
    /// (L1). No outline, no top light.
    static let surface = hex(0x202023)
    /// The day's card on Home (`bruutHero(fill:)`), the same container.
    static let homeCard = surface
    /// The one hero on a screen (L2): Health's water and Done's. The same
    /// container; radius 28, the 1 pt top light and a 7% edge tell it apart
    /// (`bruutHero`).
    static let hero = surface
    /// The edge of the days beside Home's card (their fill is `heroKey`), 1 pt.
    static let peekEdge = Color.white.opacity(0.10)
    /// #222224: a day to come in Home's week strip.
    static let homeTile = hex(0x222224)
    /// #2A2A2D: a key or chip on a container.
    static let heroKey = hex(0x2A2A2D)
    /// The hero's 1 pt edge: #D0D0D0 at 7%.
    static let heroEdge = hex(0xD0D0D0, 0.07)
    /// A raised control: a chip, a field, a round key, on a container or
    /// straight on the page. The same as `heroKey`.
    static let raised = heroKey
    /// #1B1B1D: the avatar's plate with no photo. It stands on the page with
    /// a `rim2` ring, never on a container.
    static let avatar = hex(0x1B1B1D)
    /// #2F2F33: an unfilled meter or bar, on a container or on the page.
    static let track = hex(0x2F2F33)
    /// #222224: an unfilled meter where Home draws it, on its page and on
    /// the nav's glass. Too close to `surface` to use on a container.
    static let homeTrack = hex(0x222224)
    /// #3C3C40: past weeks' bars, a pad's digit, the brighter control beside
    /// a raised one.
    static let key = hex(0x3C3C40)

    /// #09090A and #121213: the ground and the tiles of the pictures the app
    /// makes to share. They stay near-black whatever the app's own page is.
    static let pictureGround = hex(0x09090A)
    static let pictureTile = hex(0x121213)

    /// The 1 pt light along a surface's top edge.
    static let top = Color.white.opacity(0.075)
    /// A surface's outline.
    static let rim = hex(0xD0D0D0, 0.06)
    /// A key's outline.
    static let rim2 = hex(0xD9D9D9, 0.13)
    /// A small pill's outline (Today, Connect).
    static let rim3 = hex(0xDFDFDF, 0.22)
    /// Hairlines between rows.
    static let hair = hex(0xBABABA, 0.10)

    /// #F2F2F3: text.
    static let text = hex(0xF2F2F3)
    /// #B3B3B8: secondary text, the coach's sentence, icons.
    static let grey1 = hex(0xB3B3B8)
    /// #909096: labels, captions, units.
    static let grey2 = hex(0x909096)
    /// #C8C8CC: on Home's card, a weight that held since last time.
    static let held = hex(0xC8C8CC)
    /// #5F5F65: dashes and quiet marks, never text.
    static let grey3 = hex(0x5F5F65)

    /// #FF2A14: the brand, Start, the current tab.
    static let red = hex(0xFF2A14)
    /// #FF5843: red words (today's date, LIVE).
    static let redText = hex(0xFF5843)
    /// #2FD67B: done, goal met.
    static let green = hex(0x2FD67B)
    /// #E8B34A: records only.
    static let gold = hex(0xE8B34A)
    /// #4AA3FF: water only.
    static let blue = hex(0x4AA3FF)
    static let blueText = hex(0x8EC6FF)
    /// #0A0A0A: ink on red and on white.
    static let ink = hex(0x0A0A0A)
    /// #05230F: ink on emerald.
    static let onGreen = hex(0x05230F)

    /// A neutral chip's fill.
    static let chip = hex(0xF2F2F3, 0.08)
    /// The +5 chip's fill.
    static let upChip = hex(0x2FD67B, 0.13)
    /// The Best chip's fill on Home's card.
    static let bestChip = hex(0xE8B34A, 0.15)
    /// Water's +12 oz chip.
    static let waterChip = hex(0x4AA3FF, 0.16)
}

/// The record medal's golds (the prototype's GOLDS).
enum BruutGold {
    static let high = BruutColor.hex(0xFFF1C4)
    static let light = BruutColor.hex(0xF6CF6A)
    static let mid = BruutColor.hex(0xE2A940)
    static let dark = BruutColor.hex(0xB27A22)
    static let shadow = BruutColor.hex(0x7E5212)
    static let ribbon1 = BruutColor.hex(0x94611A)
    static let ribbon2 = BruutColor.hex(0xD0952F)
    static let ribbon3 = BruutColor.hex(0x7A4E12)
    static let faceLight = BruutColor.hex(0xFCE19A)
    static let faceDark = BruutColor.hex(0xC08628)
}

// MARK: - Type

/// The type scale: the system face for words, Unbounded Bold for titles and
/// numbers. Sizes are the prototype's at Large and follow Dynamic Type
/// (`HomeType.factor`), so a reader's larger text grows every line.
enum BruutFont {
    /// Words: 17 header, 15 names and sentences, 13 captions, 11 labels.
    static func text(_ size: CGFloat, _ weight: Font.Weight, _ type: DynamicTypeSize) -> Font {
        HomeType.font(size, weight, type)
    }

    /// Words that stop growing at 1.6 times, as Unbounded does: a unit, a
    /// chip, the week strip's letters and dates.
    static func capped(_ size: CGFloat, _ weight: Font.Weight, _ type: DynamicTypeSize) -> Font {
        .system(size: cappedSize(size, type), weight: weight)
    }

    static func cappedSize(_ size: CGFloat, _ type: DynamicTypeSize) -> CGFloat { size * min(HomeType.factor(type), 1.6) }

    /// Unbounded Bold, scaled like the words but capped at 1.6x, so a
    /// title still fits a line at the accessibility sizes. Its digits are
    /// the font's fixed-width ones, so a rolling number doesn't wobble.
    /// `most` is that cap, for a number with a line to itself.
    static func wide(_ size: CGFloat, _ type: DynamicTypeSize, most: CGFloat = 1.6) -> Font {
        Font.custom(TileType.fontName, fixedSize: wideSize(size, type, most: most)).monospacedDigit()
    }

    static func wideSize(_ size: CGFloat, _ type: DynamicTypeSize, most: CGFloat = 1.6) -> CGFloat {
        min(size * HomeType.factor(type), size * most)
    }

    /// The 11 pt caps label's letter spacing (0.08 em).
    static let capsTracking: CGFloat = 0.88
}

// MARK: - Layout

/// Home's measures for the standard and the small iPhone (the prototype's
/// MX and K1M). The small iPhone is anything under 700 pt tall.
struct BruutMetrics: Equatable {
    let small: Bool
    /// The page's side margin.
    let gutter: CGFloat
    /// A card's or tile's side padding.
    let pad: CGFloat
    /// The gap between tiles.
    let gap: CGFloat
    /// The day's title size.
    let title: CGFloat
    /// A week tile.
    let weekTile: CGFloat
    /// A lift row.
    let row: CGFloat
    /// "+N more".
    let more: CGFloat
    /// The key inside the card.
    let key: CGFloat
    /// A tile's big number.
    let tileNumber: CGFloat
    /// The small and the medium tile.
    let smallTile: CGFloat
    let mediumTile: CGFloat
    /// The avatar.
    let avatar: CGFloat
    /// The header's height.
    let header: CGFloat
    /// The lift icon in a row.
    let rowIcon: CGFloat = 20
    /// From the card's inner edge to the text column.
    var textColumn: CGFloat { (small ? 56 : 62) - gutter - pad }

    static let phone = BruutMetrics(small: false, gutter: 20, pad: 16, gap: 10, title: 30, weekTile: 38, row: 44,
                                    more: 32, key: 48, tileNumber: 22, smallTile: 92, mediumTile: 156, avatar: 40, header: 40)
    static let compact = BruutMetrics(small: true, gutter: 16, pad: 14, gap: 9, title: 26, weekTile: 34, row: 44,
                                      more: 32, key: 44, tileNumber: 20, smallTile: 88, mediumTile: 144, avatar: 36, header: 32)

    static func pick(height: CGFloat) -> BruutMetrics { height < 700 ? compact : phone }
}

enum BruutRadius {
    /// Cards and tiles.
    static let card: CGFloat = 20
    /// The hero (L2).
    static let hero: CGFloat = 28
    /// A chip.
    static let chip: CGFloat = 6
    /// A week tile: 30% of its side.
    static func tile(_ side: CGFloat) -> CGFloat { (side * 0.3).rounded() }
}

// MARK: - Motion

/// Older names for the motion tokens (`Motion`, Motion.swift), kept so the
/// screens that use them move with the same set. New code uses `Motion`.
enum BruutSpring {
    static let press = Motion.press
    static let settle = Motion.change
    static let page = Motion.travel
    static let sheet = Motion.travel
    static let roll = Motion.roll
    static let rollFast = Motion.rollFast
    static let fill = Motion.fill
    static let confirm = Motion.change
    static let seat = Motion.land
    static let swing = Motion.swing
    static let thrown = Motion.land
    static let fade = Motion.fade
    static let stagger: Double = Motion.stagger

    /// Same as `Motion.animation(_:reduceMotion:)`.
    static func pick(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        Motion.animation(animation, reduceMotion: reduceMotion)
    }
}
