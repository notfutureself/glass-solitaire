import AppKit
import Foundation
import ImageIO
import Metal
import Testing
@testable import GlassSolitaireApp
import GlassSolitaireEngine

/// Offscreen preview of the Sky table with Cathédrale cards. Runs only when
/// GLASS_SOLITAIRE_R2_PREVIEW_DIR is set; never opens a window.
@Suite("Round 2 offscreen preview")
@MainActor
struct Round2PreviewTests {
    @Test("Render Sky preview with Cathédrale cards")
    func renderPreview() throws {
        guard let out = ProcessInfo.processInfo.environment["GLASS_SOLITAIRE_R2_PREVIEW_DIR"], !out.isEmpty else { return }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-r2-preview-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = "io.glasssolitaire.test.\(UUID().uuidString)"
        let model = AppModel(storeDirectory: dir, legacyStoreDirectories: [], defaults: UserDefaults(suiteName: suite)!)
        model.selectCardset(AppearanceID.cathedrale)
        model.selectGame("klondike")
        let area = CGSize(width: 1280, height: 800)
        model.updateTableArea(area)
        let geometry = TableGeometry.fitted(game: model.game, area: area, spacing: model.profile.cardSpacing)

        var slots: [SlotInstance] = []
        for slot in geometry.slots {
            slots.append(SlotInstance(
                center: SIMD2(Float(slot.rect.midX), Float(slot.rect.midY)),
                size: SIMD2(Float(slot.rect.width), Float(slot.rect.height)),
                cornerRadius: Float(geometry.metrics.corner),
                lineWidth: 1.5,
                fillAlpha: 0.06,
                strokeAlpha: 0.55
            ))
        }
        var cards: [CardInstance] = []
        for frame in geometry.cards.sorted(by: { $0.z < $1.z }) {
            guard let card = model.card(id: frame.cardID) else { continue }
            let face = CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank)
            var inst = CardInstance(
                center: SIMD2(Float(frame.rect.midX), Float(frame.rect.midY)),
                size: SIMD2(Float(frame.rect.width), Float(frame.rect.height)),
                cornerRadius: Float(geometry.metrics.corner),
                sliceIndex: card.faceUp ? face : CardSliceLayout.backSlice,
                overlaySlice: CardInstance.noOverlay,
                opacity: 1,
                borderAlpha: 0,
                cardScale: Float(geometry.metrics.scale),
                flags: 0
            )
            inst.cardID = Int32(frame.cardID)
            inst.faceSlice = face
            cards.append(inst)
        }

        let renderer = try #require(MetalTableSupport.renderer)
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.cathedrale, cardset: nil, classicDeckURL: nil,
            friscoDeckURL: model.friscoDeckURL, art: CardArt(), theme: .sky, backingScale: 2
        ))
        let scale: CGFloat = 2
        let uniforms = FeltUniforms.make(theme: .sky, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: scale)
        let glass = GlassAppearance(glow: model.profile.friscoGlow, customGlowHex: model.profile.friscoCustomGlowHex, cardsetID: AppearanceID.cathedrale, rayTracing: model.profile.friscoRayTracing)
        let cg = try #require(renderer.renderCGImage(
            uniforms: uniforms, tile: nil, slots: slots, cards: cards, cardAtlas: atlas, canvasOrigin: .zero,
            contentClipPixels: nil, pixelWidth: Int(area.width * scale), pixelHeight: Int(area.height * scale), glass: glass
        ))
        let url = URL(fileURLWithPath: out).appendingPathComponent("r2-preview.png")
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cg, nil)
        #expect(CGImageDestinationFinalize(dest))

        // Deck sheet: every Cathédrale face for hearts/diamonds/spades comparison.
        try renderDeckSheet(to: URL(fileURLWithPath: out).appendingPathComponent("r2-cathedrale-sheet.png"))
    }

    private func renderDeckSheet(to url: URL) throws {
        let w = 172, h = 240, cols = 13
        let suits: [Suit] = [.hearts, .diamonds, .spades, .clubs]
        let ctx = try #require(CGContext(
            data: nil, width: w * cols, height: h * suits.count, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(CGColor(red: 0.25, green: 0.55, blue: 0.85, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w * cols, height: h * suits.count))
        for (row, suit) in suits.enumerated() {
            for (col, rank) in Rank.allCases.enumerated() {
                guard let img = CathedraleDeck.makeFaceImage(suit: suit, rank: rank, width: w, height: h) else { continue }
                let y = (suits.count - 1 - row) * h
                ctx.draw(img, in: CGRect(x: col * w, y: y, width: w, height: h))
            }
        }
        let cg = try #require(ctx.makeImage())
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cg, nil)
        #expect(CGImageDestinationFinalize(dest))
    }
}
