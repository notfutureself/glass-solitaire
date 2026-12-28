import CoreGraphics
import Testing
@testable import GlassSolitaireEngine

@Test func cathedraleAppearanceIdentityAndLocalization() {
    #expect(AppearanceID.cathedrale == "cathedrale")
    #expect(AppearanceID.isCathedraleCardset(AppearanceID.cathedrale))
    #expect(!AppearanceID.isCathedraleCardset(AppearanceID.friscoClassic))
    #expect(AppearanceID.isLiquidGlassCardset(AppearanceID.cathedrale))
    #expect(AppearanceID.isLiquidGlassCardset(AppearanceID.friscoClassic))
    #expect(!AppearanceID.isFriscoCardset(AppearanceID.cathedrale))
    // Default launch state stays untouched (Frisco Classic).
    #expect(AppearanceID.defaultCardset == AppearanceID.friscoClassic)

    #expect(StringCatalog.text("settings.cathedrale", .en) == "Cathédrale")
    #expect(StringCatalog.text("settings.cathedrale", .ptBR) == "Cathédrale")
}

@Test func cathedraleMedallionHasClearanceForQDescender() {
    // Rank cap center + half single-char font height (plus descender margin for Q) must stay
    // strictly above the top edge of the suit glyph so 'Q' never collides with Spades/Clubs/etc.
    let rankLowerBound = CathedraleDeck.medallionRankCenterY + CathedraleDeck.medallionRankFontSizeSingle * 0.56
    let suitUpperBound = CathedraleDeck.medallionSuitCenterY - CathedraleDeck.medallionSuitGlyphSize * 0.5
    #expect(suitUpperBound - rankLowerBound >= 10)
}

@Test func cathedraleRendersAll52FacesAndRoseWindowBack() {
    var hashes: Set<UInt64> = []
    for suit in Suit.allCases {
        for rank in Rank.allCases {
            let img = CathedraleDeck.makeFaceImage(suit: suit, rank: rank, width: 172, height: 240)
            #expect(img != nil, "Failed to render \(rank) of \(suit)")
            if let img {
                #expect(img.width == 172)
                #expect(img.height == 240)
                if let data = img.dataProvider?.data {
                    let bytes = CFDataGetBytePtr(data)!
                    let count = CFDataGetLength(data)
                    var h: UInt64 = 1469598103934665603
                    var i = 0
                    while i < count {
                        h = (h ^ UInt64(bytes[i])) &* 1099511628211
                        i += 17
                    }
                    hashes.insert(h)
                }
            }
        }
    }
    // Every single one of the 52 cards must produce a distinct rendered bitmap.
    #expect(hashes.count == 52)

    let back = CathedraleDeck.makeBackImage(width: 172, height: 240)
    #expect(back != nil)
    #expect(back?.width == 172)
    #expect(back?.height == 240)

    // Verify 4-color palette also renders cleanly (Clubs emerald vs traditional slate-blue).
    let clubsTrad = CathedraleDeck.makeFaceImage(suit: .clubs, rank: .ace, palette: .traditional, width: 172, height: 240)
    let clubsFour = CathedraleDeck.makeFaceImage(suit: .clubs, rank: .ace, palette: .fourColor, width: 172, height: 240)
    #expect(clubsTrad != nil)
    #expect(clubsFour != nil)
}

