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

@Test func cathedraleNumberCardsRenderPipsInBothUpperAndLowerHalves() {
    let numberRanks: [Rank] = [.two, .three, .four, .five, .six, .seven, .eight, .nine, .ten]
    let w = 172
    let h = 240
    for suit in Suit.allCases {
        for rank in numberRanks {
            let img = CathedraleDeck.makeFaceImage(suit: suit, rank: rank, width: w, height: h)
            #expect(img != nil)
            guard let img, let data = img.dataProvider?.data else { continue }
            let bytes = CFDataGetBytePtr(data)!
            let bpr = img.bytesPerRow
            // Scan central pip field (x: 26%..74% of width, clear of medallions and border)
            // in upper half (y: 20%..46%) and lower half (y: 54%..80%) for luminous gold pip pixels.
            var upperGold = 0
            var lowerGold = 0
            let xMin = Int(Double(w) * 0.26)
            let xMax = Int(Double(w) * 0.74)
            for y in Int(Double(h) * 0.20)..<Int(Double(h) * 0.46) {
                for x in xMin..<xMax {
                    let off = y * bpr + x * 4
                    // BGRA8 premultiplied
                    let b = Int(bytes[off])
                    let g = Int(bytes[off + 1])
                    let r = Int(bytes[off + 2])
                    if r > 180 && g > 130 && r - b > 60 { upperGold += 1 }
                }
            }
            for y in Int(Double(h) * 0.54)..<Int(Double(h) * 0.80) {
                for x in xMin..<xMax {
                    let off = y * bpr + x * 4
                    let b = Int(bytes[off])
                    let g = Int(bytes[off + 1])
                    let r = Int(bytes[off + 2])
                    if r > 180 && g > 130 && r - b > 60 { lowerGold += 1 }
                }
            }
            #expect(upperGold > 40, "Missing upper-half pips on \(rank) of \(suit) (count=\(upperGold))")
            #expect(lowerGold > 40, "Missing lower-half pips on \(rank) of \(suit) (count=\(lowerGold))")
        }
    }
}

