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
            // in upper half (y: 20%..46%) and lower half (y: 54%..80%) for red pips (hearts/diamonds)
            // or luminous-rimmed black pips (spades/clubs).
            var upperPip = 0
            var lowerPip = 0
            let isRed = suit == .hearts || suit == .diamonds
            let xMin = Int(Double(w) * 0.26)
            let xMax = Int(Double(w) * 0.74)
            func isPipPixel(r: Int, g: Int, b: Int) -> Bool {
                if isRed {
                    return r > 140 && r - g > 70 && r - b > 60
                } else {
                    // Pale-ivory rim around black glass pips on dark stained-glass field
                    return r > 110 && g > 105 && b > 95
                }
            }
            for y in Int(Double(h) * 0.20)..<Int(Double(h) * 0.46) {
                for x in xMin..<xMax {
                    let off = y * bpr + x * 4
                    if isPipPixel(r: Int(bytes[off + 2]), g: Int(bytes[off + 1]), b: Int(bytes[off])) { upperPip += 1 }
                }
            }
            for y in Int(Double(h) * 0.54)..<Int(Double(h) * 0.80) {
                for x in xMin..<xMax {
                    let off = y * bpr + x * 4
                    if isPipPixel(r: Int(bytes[off + 2]), g: Int(bytes[off + 1]), b: Int(bytes[off])) { lowerPip += 1 }
                }
            }
            #expect(upperPip > 40, "Missing upper-half pips on \(rank) of \(suit) (count=\(upperPip))")
            #expect(lowerPip > 40, "Missing lower-half pips on \(rank) of \(suit) (count=\(lowerPip))")
        }
    }
}


@Test func cathedraleTraditionalUsesTwoColorRedAndBlackInks() {
    let spades = CathedraleDeck.suitColors(for: .spades, palette: .traditional)
    let clubs = CathedraleDeck.suitColors(for: .clubs, palette: .traditional)
    let hearts = CathedraleDeck.suitColors(for: .hearts, palette: .traditional)
    let diamonds = CathedraleDeck.suitColors(for: .diamonds, palette: .traditional)
    // Black suits share the same near-black ink (never bright blue).
    #expect(spades.ink.r < 0.15 && spades.ink.g < 0.15 && spades.ink.b < 0.15)
    #expect(clubs.ink.r < 0.15 && clubs.ink.g < 0.15 && clubs.ink.b < 0.15)
    // Red suits share crisp red ink.
    #expect(hearts.ink.r > 0.55 && hearts.ink.g < 0.20 && hearts.ink.b < 0.25)
    #expect(diamonds.ink.r > 0.55 && diamonds.ink.g < 0.20 && diamonds.ink.b < 0.25)
}

@Test func cathedraleRedSuitsCarryIvoryRimAndDiamondsGlassDiffersFromHearts() {
    // Traditional: all four suits carry the ivory rim (red suits match the black suits).
    for suit in [Suit.hearts, .diamonds, .spades, .clubs] {
        #expect(CathedraleDeck.suitColors(for: suit, palette: .traditional).pipNeedsBrightRim, "Missing ivory rim")
    }
    for suit in [Suit.hearts, .diamonds] {
        #expect(CathedraleDeck.suitColors(for: suit, palette: .fourColor).pipNeedsBrightRim, "Missing ivory rim")
    }
    let hearts = CathedraleDeck.suitColors(for: .hearts, palette: .traditional)
    let diamonds = CathedraleDeck.suitColors(for: .diamonds, palette: .traditional)
    // Pip and index ink stay the same red on both red suits (two-color rule).
    func same(_ a: CathedraleDeck.RGB, _ b: CathedraleDeck.RGB) -> Bool { a.r == b.r && a.g == b.g && a.b == b.b }
    #expect(same(diamonds.ink, hearts.ink))
    #expect(same(diamonds.pipFill, hearts.pipFill))
    // Diamonds glass: reference color 20-0058 TPM Copper Skillet #B95118 and 20-0056 TPM Coralessence #F3705F.
    #expect(abs(diamonds.fieldDeep.r - 185.0 / 255.0) < 0.01 && abs(diamonds.fieldDeep.g - 81.0 / 255.0) < 0.01)
    #expect(abs(diamonds.fieldMid.r - 243.0 / 255.0) < 0.01 && abs(diamonds.fieldMid.b - 95.0 / 255.0) < 0.01)
    #expect(!same(diamonds.fieldDeep, hearts.fieldDeep))
    #expect(!same(diamonds.fieldMid, hearts.fieldMid))
}
