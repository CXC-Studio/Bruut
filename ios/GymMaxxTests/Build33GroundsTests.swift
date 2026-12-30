#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 33: the page and the container of build 32's Home, on every page.
/// One page, one container, and each thing that stands on another is lighter
/// than what it stands on.
@MainActor
@Suite("Build 33 grounds")
struct Build33GroundsTests {
    // The values, once. `theTokensAreTheseValues` ties them to the tokens,
    // since a Color can't be read back.
    private static let page: UInt32 = 0x151515
    private static let card: UInt32 = 0x202023
    private static let raised: UInt32 = 0x2A2A2D
    private static let track: UInt32 = 0x2F2F33
    private static let key: UInt32 = 0x3C3C40

    private func light(_ v: UInt32) -> Double {
        func part(_ c: UInt32) -> Double {
            let x = Double(c & 0xFF) / 255
            return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * part(v >> 16) + 0.7152 * part(v >> 8) + 0.0722 * part(v)
    }

    private func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let (x, y) = (light(a), light(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// `top` at `alpha` over `under`.
    private func over(_ top: UInt32, _ alpha: Double, _ under: UInt32) -> UInt32 {
        var out: UInt32 = 0
        for shift in [16, 8, 0] as [UInt32] {
            let a = Double((top >> shift) & 0xFF)
            let b = Double((under >> shift) & 0xFF)
            let mixed: Double = a * alpha + b * (1 - alpha)
            out |= UInt32(mixed.rounded()) << shift
        }
        return out
    }

    @Test func theTokensAreTheseValues() {
        #expect(BruutColor.page == BruutColor.hex(Self.page))
        #expect(BruutColor.surface == BruutColor.hex(Self.card))
        #expect(BruutColor.raised == BruutColor.hex(Self.raised))
        #expect(BruutColor.track == BruutColor.hex(Self.track))
        #expect(BruutColor.key == BruutColor.hex(Self.key))
    }

    /// Home's page is the page, in every kit a screen may draw with.
    @Test func thereIsOnePage() {
        let pages = [BruutColor.homePage, Sprint.bg, HomeOpen.page, ProgressInk.page, Ahead.sheet, HealthLook.drinkSheet,
                     ObInk.sheet, NavEdgeFade().color]
        for page in pages { #expect(page == BruutColor.page) }
    }

    /// Home's card is the container, and so is a screen's hero.
    @Test func thereIsOneContainer() {
        let cards = [BruutColor.homeCard, BruutColor.hero, Sprint.s1, HomeOpen.card, ProgressInk.card, BoardPalette.surface,
                     LoggerStyle.card, HealthLook.drinkTile]
        for card in cards { #expect(card == BruutColor.surface) }
    }

    @Test func aKeyIsTheSameOnEveryContainer() {
        for key in [BruutColor.heroKey, Sprint.s2, LoggerStyle.raised, Ahead.fnKey] { #expect(key == BruutColor.raised) }
    }

    /// Never darker than what is under it, nor the same.
    @Test func eachStepIsLighterThanTheOneUnderIt() {
        #expect(light(Self.card) > light(Self.page))
        #expect(light(Self.raised) > light(Self.card))
        #expect(light(Self.track) > light(Self.raised))
        #expect(light(Self.key) > light(Self.track))
        // As far apart as Home's page and card, or further.
        let step = contrast(Self.card, Self.page)
        #expect(contrast(Self.raised, Self.card) >= step)
        #expect(contrast(Self.track, Self.card) >= step)
        #expect(contrast(Self.key, Self.raised) >= step)
        #expect(contrast(Self.key, Self.track) >= step)
        // Home's own track would be lost on a container.
        #expect(contrast(0x222224, Self.card) < step)
    }

    /// Small words: 4.5 and up on whatever they stand on.
    @Test func everyWordCanBeRead() {
        let grey1: UInt32 = 0xB3B3B8, grey2: UInt32 = 0x909096, redText: UInt32 = 0xFF5843
        #expect(BruutColor.redText == BruutColor.hex(redText))
        for ground in [Self.page, Self.card, Self.raised] {
            for ink in [0xF2F2F3, grey1, grey2, redText, 0x2FD67B, 0xE8B34A, 0x8EC6FF] as [UInt32] {
                #expect(contrast(ink, ground) >= 4.5)
            }
        }
        // On a key grey2 is too dim: small words there are grey1.
        #expect(contrast(grey2, Self.key) < 4.5)
        #expect(contrast(grey1, Self.key) >= 4.5)
        // A quiet key (8%) on the page: its words, and a delete's.
        for ink in [0xF2F2F3, grey1, grey2, redText] as [UInt32] {
            #expect(contrast(ink, over(0xF2F2F3, 0.08, Self.page)) >= 4.5)
        }
        #expect(Sprint.destructive == BruutColor.redText)
        // The quietest greys are the one that passes.
        #expect(Sprint.faint == BruutColor.grey2 && ObInk.quiet == BruutColor.grey2)
    }

    /// The bar's glass and the fade under it, on every tab and every page.
    @Test func theFootOfTheScreenIsHomesEverywhere() {
        for tab in AppTab.allCases {
            for atRoot in [true, false] {
                #expect(ShellGround.of(tab: tab, atRoot: atRoot) == ShellGround(page: BruutColor.page, glass: BottomNav.homeTint))
            }
        }
        #expect(BottomNav.tint == BottomNav.homeTint && BottomNav.glassInk == BruutColor.hex(0x18181C))
    }

    /// What leaves the app as a picture keeps its near-black.
    @Test func sharedPicturesStayNearBlack() {
        #expect(BruutColor.pictureGround == BruutColor.hex(0x09090A))
        #expect(BruutColor.pictureTile == BruutColor.hex(0x121213))
    }
}
#endif
