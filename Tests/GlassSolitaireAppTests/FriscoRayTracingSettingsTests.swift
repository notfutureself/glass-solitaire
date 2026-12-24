
import AppKit
import Foundation
import Metal
import GlassSolitaireEngine
import SwiftUI
import Testing
@testable import GlassSolitaireApp

@Suite("Frisco glow, ray tracing and stock deal stability")
@MainActor
struct FriscoRayTracingSettingsTests {
    private func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("glass-solitaire-sf-rt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("Glow presets carry the specified colors and names, Golden Gate is the default")
    func glowPresets() throws {
        #expect(FriscoGlowColor.allCases == [.goldenGate, .theBay, .fogCity, .custom])
        let profile = PlayerProfile()
        #expect(profile.cardsetID == AppearanceID.friscoClassic)
        #expect(profile.friscoGlow == .goldenGate)
        #expect(profile.friscoCustomGlowHex == FriscoGlowColor.defaultCustomHex)
        #expect(profile.friscoRayTracing == PlayerProfile.defaultRayTracingEnabled)

        func bytes(_ c: SIMD3<Float>) -> [Int] { [Int((c.x * 255).rounded()), Int((c.y * 255).rounded()), Int((c.z * 255).rounded())] }
        #expect(bytes(FriscoGlowColor.goldenGate.coreSRGB) == [245, 223, 77])
        #expect(bytes(FriscoGlowColor.goldenGate.highlightSRGB) == [255, 245, 184])
        #expect(bytes(FriscoGlowColor.theBay.coreSRGB) == [135, 206, 210])
        #expect(bytes(FriscoGlowColor.theBay.highlightSRGB) == [204, 245, 247])
        #expect(bytes(FriscoGlowColor.fogCity.coreSRGB) == [240, 238, 233])
        #expect(bytes(FriscoGlowColor.fogCity.highlightSRGB) == [255, 255, 255])

        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        model.setLanguage(.ptBR)
        #expect(model.text("settings.friscoGlow.goldenGate") == "Golden Gate")
        #expect(model.text("settings.friscoGlow.theBay") == "The Bay")
        #expect(model.text("settings.friscoGlow.fogCity") == "Fog City")
        #expect(model.text("settings.friscoGlow.custom") == "Personalizada")
        #expect(model.text("settings.friscoCustomGlow") == "Cor personalizada")
        #expect(model.text("settings.friscoCustomGlowHex") == "Código Hex")
        #expect(model.text("settings.friscoRayTracing") == "Ray Tracing (Metal)")
        for key in ["settings.friscoGlow", "settings.friscoGlow.goldenGate", "settings.friscoGlow.theBay",
                    "settings.friscoGlow.fogCity", "settings.friscoGlow.custom",
                    "settings.friscoCustomGlow", "settings.friscoCustomGlowHex",
                    "settings.friscoRayTracing", "settings.friscoRayTracingHelp"] {
            #expect(!model.text(key).localizedCaseInsensitiveContains("pantone"))
            #expect(model.text(key) != key, "missing localization for \(key)")
        }
        model.setLanguage(.en)
        #expect(model.text("settings.friscoGlow.theBay") == "The Bay")
        #expect(model.text("settings.friscoGlow.fogCity") == "Fog City")
        #expect(model.text("settings.friscoGlow.goldenGate") == "Golden Gate")
        #expect(model.text("settings.friscoGlow.custom") == "Custom")
        #expect(model.text("settings.friscoCustomGlow") == "Custom color")
        #expect(model.text("settings.friscoCustomGlowHex") == "Hex code")
    }

    @Test("Glow color and ray tracing flag persist in the profile")
    func persistence() throws {
        var profile = PlayerProfile()
        profile.friscoGlow = .fogCity
        profile.friscoRayTracing = false
        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(PlayerProfile.self, from: data)
        #expect(decoded.friscoGlow == .fogCity)
        #expect(decoded.friscoRayTracing == false)

        // Profiles saved before these settings existed read the defaults.
        let legacy = Data("{}".utf8)
        let old = try JSONDecoder().decode(PlayerProfile.self, from: legacy)
        #expect(old.cardsetID == AppearanceID.friscoClassic)
        #expect(old.friscoGlow == .goldenGate)
        #expect(old.friscoCustomGlowHex == FriscoGlowColor.defaultCustomHex)
        #expect(old.friscoRayTracing == PlayerProfile.defaultRayTracingEnabled)

        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        model.setFriscoGlow(.theBay)
        model.setFriscoRayTracing(false)
        model.persist()
        #expect(model.profile.friscoGlow == .theBay)
    }

    @Test("Corner indices use Apple New York Bold resolved at runtime")
    func newYorkBoldResolved() {
        #expect(FriscoCornerIndices.resolvedFontName.localizedCaseInsensitiveContains("NewYork"))
        let dir = FriscoDeck.locate()
        #expect(dir != nil)
        if let dir {
            for suit in Suit.allCases {
                for rank in Rank.allCases {
                    #expect(FileManager.default.fileExists(atPath: FriscoDeck.rankMaskURL(rank: rank, suit: suit, in: dir).path))
                }
            }
        }
    }

    @Test("Stock deal keeps stock and waste stack depth while cards fly")
    func stockDealKeepsStackDepth() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }

        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        guard model.hasFriscoDeck else { return }
        model.selectCardset(AppearanceID.friscoClassic)
        model.selectGame("klondike")

        let host = NSHostingView(rootView: GameSplitView(model: model).frame(width: 1100, height: 760))
        host.frame = NSRect(x: 0, y: 0, width: 1100, height: 760)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(700))
        host.layoutSubtreeIfNeeded()

        func slices() -> (stock: Int, waste: Int, wasteUnder: Int, stockBacks: Int) {
            let scene = model.metalBridge.scene
            let piles = model.game.state.piles
            let talon = piles.firstIndex { $0.kind == .talon } ?? -1
            let waste = piles.firstIndex { $0.kind == .waste } ?? -2
            var stock = 0, wasteSlices = 0, under = 0, backs = 0
            for card in scene.cards {
                if (card.flags & CardInstance.flagStackEdge) != 0 {
                    if Int(card.stackIndex) == talon { stock += 1 }
                    if Int(card.stackIndex) == waste { wasteSlices += 1 }
                }
                if (card.flags & CardInstance.flagUnderStackFace) != 0, Int(card.stackIndex) == waste { under += 1 }
            }
            _ = backs
            backs = 0
            return (stock, wasteSlices, under, backs)
        }

        // Draw until the waste holds at least two cards, letting each deal finish.
        var guardCount = 0
        while (model.game.state.piles.first { $0.kind == .waste }?.cards.count ?? 0) < 2, guardCount < 6 {
            model.dealStock()
            let waitUntil = Date().addingTimeInterval(4)
            while Date() < waitUntil, !model.stockDealIDs.isEmpty {
                try await Task.sleep(for: .milliseconds(25))
            }
            host.layoutSubtreeIfNeeded()
            guardCount += 1
        }
        try await Task.sleep(for: .milliseconds(200))
        host.layoutSubtreeIfNeeded()
        let before = slices()
        #expect(before.stock > 0, "stock should show glass depth slices before the draw")
        #expect(before.waste > 0, "waste should show glass depth slices before the draw")

        model.dealStock()
        try await Task.sleep(for: .milliseconds(60))
        var sawDeal = false
        var minStock = Int.max
        var minWaste = Int.max
        var minUnder = Int.max
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, !model.stockDealIDs.isEmpty {
            sawDeal = true
            let now = slices()
            minStock = min(minStock, now.stock)
            minWaste = min(minWaste, now.waste)
            minUnder = min(minUnder, now.wasteUnder)
            try await Task.sleep(for: .milliseconds(16))
        }
        #expect(sawDeal)
        #expect(minStock >= before.stock, "stock depth dropped during the draw: before \(before.stock) min \(minStock)")
        #expect(minWaste >= before.waste, "waste depth dropped during the flight: before \(before.waste) min \(minWaste)")
        if before.wasteUnder > 0 {
            #expect(minUnder >= before.wasteUnder, "waste lost the card beneath its top during the flight")
        }
    }

    @Test("Custom glow hex normalizes, persists, and derives linear GlassAppearance colors")
    func customGlowHexAndGlassAppearance() throws {
        #expect(FriscoGlowColor.normalizeHex("a78bfa") == "#A78BFA")
        #expect(FriscoGlowColor.normalizeHex("  #ff3b30 ") == "#FF3B30")
        #expect(FriscoGlowColor.normalizeHex("#FFF") == nil)
        #expect(FriscoGlowColor.normalizeHex("#GGGGGG") == nil)
        #expect(FriscoGlowColor.normalizeHex("") == nil)

        let parsed = try #require(FriscoGlowColor.srgb(fromHex: "#A78BFA"))
        #expect(FriscoGlowColor.hex(fromSRGB: parsed) == "#A78BFA")

        // Very dark hex still gets a gentle luminous floor so glass stays readable and glowing.
        let darkCore = FriscoGlowColor.customCoreSRGB(fromHex: "#050508")
        #expect(darkCore.x > 0.10 && darkCore.y > 0.10 && darkCore.z > 0.10)
        let customHighlight = FriscoGlowColor.customHighlightSRGB(fromHex: "#A78BFA")
        #expect(customHighlight.x > parsed.x && customHighlight.y > parsed.y && customHighlight.z > parsed.z)

        // PlayerProfile round-trip persistence + invalid hex fallback.
        var profile = PlayerProfile()
        profile.friscoGlow = .custom
        profile.friscoCustomGlowHex = "#00E5FF"
        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(PlayerProfile.self, from: data)
        #expect(decoded.friscoGlow == .custom)
        #expect(decoded.friscoCustomGlowHex == "#00E5FF")

        let corruptHex = Data(#"{"friscoGlow":"custom","friscoCustomGlowHex":"not-a-hex"}"#.utf8)
        let fallback = try JSONDecoder().decode(PlayerProfile.self, from: corruptHex)
        #expect(fallback.friscoGlow == .custom)
        #expect(fallback.friscoCustomGlowHex == FriscoGlowColor.defaultCustomHex)

        // GlassAppearance derives distinct linear RGB from custom hex vs Solar.
        let solar = GlassAppearance(glow: .goldenGate, rayTracing: true)
        let violet = GlassAppearance(glow: .custom, customGlowHex: "#A78BFA", rayTracing: true)
        #expect(violet.glowCoreLinear != solar.glowCoreLinear)
        #expect(violet.glowCoreLinear.z > violet.glowCoreLinear.y)
        #expect(violet.glowHighlightLinear.x > violet.glowCoreLinear.x)

        // AppModel setter normalizes and ignores invalid hex strings.
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        model.setFriscoGlow(.custom)
        model.setFriscoCustomGlowHex("ff66aa")
        #expect(model.profile.friscoCustomGlowHex == "#FF66AA")
        model.setFriscoCustomGlowHex("zzz")
        #expect(model.profile.friscoCustomGlowHex == "#FF66AA")
    }

    @Test("Dragging 3 or more cards keeps stationary tableau refraction identical")
    func draggingThreeOrMoreCardsPreservesStationaryRefraction() throws {
        guard let dir = FriscoDeck.locate() else { return }
        let renderer = try MetalTableRenderer()
        let art = CardArt()
        let area = CGSize(width: 600, height: 460)
        let scale: CGFloat = 2.0
        let pw = Int(area.width * scale), ph = Int(area.height * scale)
        let uniforms = FeltUniforms.make(theme: .classicGreen, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: scale)
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.friscoClassic,
            cardset: nil,
            classicDeckURL: nil,
            friscoDeckURL: dir,
            art: art,
            theme: .classicGreen,
            backingScale: scale
        ))
        renderer.glassAppearance = GlassAppearance(glow: .goldenGate, variation: .classic, rayTracing: renderer.supportsRayTracing)

        let cardScale: Float = 1.1
        let cardSize = SIMD2(Float(CardMetrics.design.width) * cardScale, Float(CardMetrics.design.height) * cardScale)
        let cornerRadius: Float = 8.0 * cardScale
        func makeCard(suit: Suit, rank: Rank, center: SIMD2<Float>, elevation: Float = 0, moving: Bool = false) -> CardInstance {
            var c = CardInstance(
                center: center, size: cardSize, elevation: elevation, rotationZ: 0, scaleX: 1, scaleY: 1,
                cornerRadius: cornerRadius, sliceIndex: CardSliceLayout.faceSlice(suit: suit, rank: rank),
                overlaySlice: CardInstance.noOverlay, ringWidth: 0, highlightColor: .zero,
                opacity: 1, borderAlpha: 0, cardScale: cardScale, flags: moving ? CardInstance.flagMoving : 0
            )
            c.faceSlice = c.sliceIndex
            return c
        }

        // 7-card stationary tableau column on the left (7 depth layers — exceeds the old v5 cap of 4).
        let stationaryRanks: [(Suit, Rank)] = [
            (.spades, .king), (.hearts, .queen), (.clubs, .jack),
            (.diamonds, .ten), (.spades, .nine), (.hearts, .eight), (.clubs, .seven)
        ]
        var baseCards: [CardInstance] = []
        for (i, pair) in stationaryRanks.enumerated() {
            baseCards.append(makeCard(suit: pair.0, rank: pair.1, center: SIMD2(130, 95 + Float(i) * 38)))
        }

        // Same stationary column + 4 moving cards dragged on the far right side.
        var drag4Cards = baseCards
        let movingRanks: [(Suit, Rank)] = [(.diamonds, .six), (.spades, .five), (.hearts, .four), (.clubs, .three)]
        for (i, pair) in movingRanks.enumerated() {
            drag4Cards.append(makeCard(suit: pair.0, rank: pair.1, center: SIMD2(410, 120 + Float(i) * 32), elevation: 0.9, moving: true))
        }

        let img0 = try #require(renderer.renderOffscreen(
            uniforms: uniforms, tile: nil, slots: [], slotGlyphs: [], cards: baseCards,
            pileBadges: [], cardAtlas: atlas, canvasOrigin: .zero, contentClipPixels: nil,
            pixelWidth: pw, pixelHeight: ph
        ))
        let img4 = try #require(renderer.renderOffscreen(
            uniforms: uniforms, tile: nil, slots: [], slotGlyphs: [], cards: drag4Cards,
            pileBadges: [], cardAtlas: atlas, canvasOrigin: .zero, contentClipPixels: nil,
            pixelWidth: pw, pixelHeight: ph
        ))

        // Compare the stationary 7-card column bounding box (x: 75...185 pt, y: 40...390 pt).
        var sumDiff: Double = 0
        var count = 0
        for py in (40 * 2)..<(390 * 2) {
            for px in (75 * 2)..<(185 * 2) {
                let off = (py * pw + px) * 4
                let dr = abs(Int(img0[off + 2]) - Int(img4[off + 2]))
                let dg = abs(Int(img0[off + 1]) - Int(img4[off + 1]))
                let db = abs(Int(img0[off]) - Int(img4[off]))
                sumDiff += Double(dr + dg + db) / 3.0
                count += 1
            }
        }
        let meanDelta = sumDiff / Double(max(count, 1))
        #expect(meanDelta < 1.5, "Stationary 7-card cascade shifted refraction when 4 cards moved (mean delta \(meanDelta)/255)")
    }
}
