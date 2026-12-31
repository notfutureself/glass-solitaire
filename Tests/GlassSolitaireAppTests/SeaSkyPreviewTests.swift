import AppKit
import Foundation
import ImageIO
import Metal
import Testing
@testable import GlassSolitaireApp
import GlassSolitaireEngine

/// Offscreen Sea Sky previews. Runs only when GLASS_SOLITAIRE_SEASKY_PREVIEW_DIR is set.
@Suite("Sea Sky offscreen preview")
@MainActor
struct SeaSkyPreviewTests {
    @Test("Render Sea Sky with cards")
    func renderPreview() throws {
        guard let out = ProcessInfo.processInfo.environment["GLASS_SOLITAIRE_SEASKY_PREVIEW_DIR"], !out.isEmpty else { return }
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-seasky-preview-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let suite = "io.glasssolitaire.test.\(UUID().uuidString)"
        let model = AppModel(storeDirectory: dir, legacyStoreDirectories: [], defaults: UserDefaults(suiteName: suite)!)
        model.profile.soundEnabled = false
        model.selectCardset(AppearanceID.friscoClassic)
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
            cardsetID: AppearanceID.friscoClassic, cardset: nil, classicDeckURL: nil,
            friscoDeckURL: model.friscoDeckURL, art: CardArt(), theme: .seaSky, backingScale: 2
        ))
        let scale: CGFloat = 2
        let glass = GlassAppearance(glow: model.profile.friscoGlow, customGlowHex: model.profile.friscoCustomGlowHex, cardsetID: AppearanceID.friscoClassic, rayTracing: false)

        let uniforms = FeltUniforms.make(theme: .seaSky, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: scale)
        let cg = try #require(renderer.renderCGImage(
            uniforms: uniforms, tile: nil, slots: slots, cards: cards, cardAtlas: atlas, canvasOrigin: .zero,
            contentClipPixels: nil, pixelWidth: Int(area.width * scale), pixelHeight: Int(area.height * scale), glass: glass
        ))
        let url = URL(fileURLWithPath: out).appendingPathComponent("sea-sky-shipping.png")
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cg, nil)
        #expect(CGImageDestinationFinalize(dest))

        let empty = try #require(renderer.renderCGImage(
            uniforms: uniforms, tile: nil, slots: [], cards: [], cardAtlas: atlas, canvasOrigin: .zero,
            contentClipPixels: nil, pixelWidth: Int(area.width * scale), pixelHeight: Int(area.height * scale), glass: glass
        ))
        let emptyURL = URL(fileURLWithPath: out).appendingPathComponent("sea-sky-shipping-empty.png")
        let emptyDest = try #require(CGImageDestinationCreateWithURL(emptyURL as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(emptyDest, empty, nil)
        #expect(CGImageDestinationFinalize(emptyDest))

        // Reference: existing Sky, unchanged.
        let skyAtlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.friscoClassic, cardset: nil, classicDeckURL: nil,
            friscoDeckURL: model.friscoDeckURL, art: CardArt(), theme: .sky, backingScale: 2
        ))
        let skyUniforms = FeltUniforms.make(theme: .sky, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: scale)
        let sky = try #require(renderer.renderCGImage(
            uniforms: skyUniforms, tile: nil, slots: slots, cards: cards, cardAtlas: skyAtlas, canvasOrigin: .zero,
            contentClipPixels: nil, pixelWidth: Int(area.width * scale), pixelHeight: Int(area.height * scale), glass: glass
        ))
        let skyURL = URL(fileURLWithPath: out).appendingPathComponent("sky-reference.png")
        let skyDest = try #require(CGImageDestinationCreateWithURL(skyURL as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(skyDest, sky, nil)
        #expect(CGImageDestinationFinalize(skyDest))
    }
}
