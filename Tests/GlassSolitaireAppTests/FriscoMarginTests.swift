import AppKit
import CoreGraphics
import Foundation
import Metal
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@Suite("Frisco face margins")
@MainActor
struct FriscoMarginTests {
    /// Outer margins (left, top, right, bottom) of the face artwork, as fractions of the slice.
    static func margins(_ atlas: CardTextureAtlas, slice: Int, classicPaper: Bool) -> [Double] {
        let w = atlas.sliceWidth, h = atlas.sliceHeight
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { raw in
            atlas.texture.getBytes(raw.baseAddress!, bytesPerRow: w * 4, bytesPerImage: w * h * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, slice: slice)
        }
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w {
                let o = (y * w + x) * 4
                let b = Int(bytes[o]), g = Int(bytes[o + 1]), r = Int(bytes[o + 2]), a = Int(bytes[o + 3])
                // Classic faces sit on opaque paper; Frisco faces are transparent outside the artwork.
                let content = classicPaper ? (a > 40 && abs(r - 252) + abs(g - 250) + abs(b - 245) > 60) : a > 40
                if content {
                    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                }
            }
        }
        return [Double(minX) / Double(w), Double(minY) / Double(h), Double(w - 1 - maxX) / Double(w), Double(h - 1 - maxY) / Double(h)]
    }

    @Test("Frisco faces keep the same breathing room around the card edge as the Classic deck")
    func friscoMarginsMatchClassic() throws {
        let renderer = try MetalTableRenderer()
        let frisco = try #require(FriscoDeck.locate())
        let classic = try #require(ClassicDeck.locate())
        func atlas(_ id: String) throws -> CardTextureAtlas {
            try #require(renderer.cardAtlas(cardsetID: id, cardset: nil, classicDeckURL: classic, friscoDeckURL: frisco, art: CardArt(), theme: .lawn, backingScale: 2))
        }
        let classicAtlas = try atlas(AppearanceID.classicCardset)
        let cards: [(Suit, Rank)] = [(.spades, .ace), (.hearts, .seven), (.diamonds, .ten), (.spades, .jack), (.clubs, .queen), (.hearts, .king)]
        #expect(FriscoDeck.faceContentScale < 1)
        for id in FriscoVariation.allCases.map(\.cardsetID) {
            let friscoAtlas = try atlas(id)
            for (suit, rank) in cards {
                let slice = Int(CardSliceLayout.faceSlice(suit: suit, rank: rank))
                let c = Self.margins(classicAtlas, slice: slice, classicPaper: true)
                let f = Self.margins(friscoAtlas, slice: slice, classicPaper: false)
                for side in 0..<4 {
                    #expect(abs(f[side] - c[side]) < 0.012, "\(id) \(rank) \(suit) side \(side): Frisco \(f[side]) vs Classic \(c[side])")
                    #expect(f[side] > 0.045, "\(id) \(rank) \(suit) side \(side): artwork too close to the edge (\(f[side]))")
                }
            }
        }
    }
}
