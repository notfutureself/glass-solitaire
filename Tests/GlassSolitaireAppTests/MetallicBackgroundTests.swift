import AppKit
import CoreGraphics
import Foundation
import ImageIO
import Metal
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite struct MetallicBackgroundTests {

    @Test func allNineTableCollectionsHaveDistinctPatternsAndValidSpecs() throws {
        let themes = FeltTheme.allCases
        // Seven existing collections plus Sky and Sea Sky.
        #expect(themes.count == 9)
        #expect(themes.contains(.sky))
        #expect(themes.contains(.seaSky))
        let patterns = Set(themes.map { $0.spec.pattern })
        #expect(patterns.count == 9)
        for theme in themes {
            let s = theme.spec
            if theme == .sky || theme == .seaSky {
                // Open, non-metallic backgrounds intentionally have no metallic finish.
                #expect(s.pattern == (theme == .sky ? .sky : .seaSky))
                #expect(s.brushStrength == 0)
                #expect(s.flakeStrength == 0)
                #expect(s.sheenStrength == 0)
            } else {
                #expect(s.brushStrength > 0 && s.brushStrength <= 1)
                #expect(s.flakeStrength > 0 && s.flakeStrength <= 1)
                #expect(s.sheenStrength > 0 && s.sheenStrength <= 1)
            }
            #expect(s.patternStrength > 0 && s.patternStrength <= 1)
        }
    }

    @Test func legacyFeltRawValuesMigrateToMetallicCollections() throws {
        #expect(FeltTheme(persistedRawValue: "classicGreen") == .lawn)
        #expect(FeltTheme(persistedRawValue: "royalBlue") == .resonance)
        #expect(FeltTheme(persistedRawValue: "burgundy") == .forbiddenFruit)
        #expect(FeltTheme(persistedRawValue: "slate") == .obsidian)
        #expect(FeltTheme(persistedRawValue: "waves") == .waves)
        #expect(FeltTheme(persistedRawValue: "obsidian") == .obsidian)
        #expect(FeltTheme(persistedRawValue: "itanhaem") == .itanhaem)
        #expect(FeltTheme(persistedRawValue: "unknown") == nil)
    }

    @Test func itanhaemCollectionKeepsExactAccentedNameInEnglishAndPortuguese() {
        #expect(FeltTheme.itanhaem.label == "Itanhaém")
        #expect(FeltTheme.itanhaem.localizationKey == "felt.itanhaem")
        #expect(StringCatalog.text("felt.itanhaem", .en) == "Itanhaém")
        #expect(StringCatalog.text("felt.itanhaem", .ptBR) == "Itanhaém")
        let s = FeltTheme.itanhaem.spec
        #expect(s.pattern == .itanhaem)
        #expect(abs(s.shadow.x - 0.0 / 255.0) < 0.005)
        #expect(abs(s.shadow.y - 137.0 / 255.0) < 0.005)
        #expect(abs(s.shadow.z - 184.0 / 255.0) < 0.005)
        #expect(abs(s.mid.x - 96.0 / 255.0) < 0.005)
        #expect(abs(s.mid.y - 79.0 / 255.0) < 0.005)
        #expect(abs(s.mid.z - 167.0 / 255.0) < 0.005)
        #expect(abs(s.highlight.x - 217.0 / 255.0) < 0.005)
        #expect(abs(s.highlight.y - 69.0 / 255.0) < 0.005)
        #expect(abs(s.highlight.z - 57.0 / 255.0) < 0.005)
    }

    @Test func metallicCollectionsRenderDistinctNonFlatSurfaces() throws {
        let renderer = try MetalTableRenderer()
        let w = 320, h = 200
        var meanColors: [FeltTheme: (Double, Double, Double)] = [:]
        for theme in FeltTheme.allCases {
            let u = FeltUniforms.make(
                theme: theme,
                tile: nil,
                tileTexture: nil,
                scale: .tile,
                viewportPoints: CGSize(width: w, height: h),
                pixelsPerPoint: 1
            )
            let bytes = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, pixelWidth: w, pixelHeight: h))
            var sr = 0.0, sg = 0.0, sb = 0.0
            var minL = 999, maxL = 0
            let step = 4
            var count = 0
            for y in stride(from: 8, to: h - 8, by: step) {
                for x in stride(from: 8, to: w - 8, by: step) {
                    let o = (y * w + x) * 4
                    let r = Int(bytes[o + 2]), g = Int(bytes[o + 1]), b = Int(bytes[o])
                    sr += Double(r); sg += Double(g); sb += Double(b)
                    let l = r + g + b
                    if l < minL { minL = l }
                    if l > maxL { maxL = l }
                    count += 1
                }
            }
            #expect(maxL - minL >= 18, "(theme) surface looks too flat (luma range (minL)...(maxL))")
            meanColors[theme] = (sr / Double(count), sg / Double(count), sb / Double(count))
        }
        let res = try #require(meanColors[.resonance])
        #expect(res.2 > res.0 + 30, "Resonance should be blue-dominant: (res)")
        let lawn = try #require(meanColors[.lawn])
        #expect(lawn.1 > lawn.0 + 25 && lawn.1 > lawn.2 + 15, "Lawn should be green-dominant: (lawn)")
        let fruit = try #require(meanColors[.forbiddenFruit])
        #expect(fruit.0 > fruit.1 + 50 && fruit.0 > fruit.2 + 40, "Forbidden Fruit should be crimson-dominant: (fruit)")
        let obs = try #require(meanColors[.obsidian])
        #expect(obs.0 < 85 && obs.1 < 85 && obs.2 < 85, "Obsidian should stay dark titanium/graphite: (obs)")
        let ita = try #require(meanColors[.itanhaem])
        #expect(ita.0 > 45 && ita.2 > 60, "Itanhaem should blend warm coastal sunset & deep ocean blue: (ita)")
        let uni = try #require(meanColors[.universe])
        #expect(uni.0 < 35 && uni.1 < 35 && uni.2 < 48, "Universe should stay deep obsidian space-black: \(uni)")
    }

    // Keep third-party color trademarks out of app source and UI; palette attribution lives in CREDITS.
    @Test func sourcesContainNoColorTrademarkStrings() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let fm = FileManager.default
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in en where url.pathExtension == "swift" || url.pathExtension == "metal" {
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(!text.localizedCaseInsensitiveContains("pan" + "tone"), "Found color trademark string in (url.lastPathComponent)")
        }
    }

    @Test func renderMetallicPreviewsWhenRequested() async throws {
        guard let outDir = ProcessInfo.processInfo.environment["GLASS_RENDER_METALLIC_PREVIEWS"], !outDir.isEmpty else {
            return
        }
        try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-metallic-previews-(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let model = AppModel(storeDirectory: dir)
        guard model.hasFriscoDeck else { return }
        model.selectCardset(AppearanceID.friscoClassic)
        model.setFriscoGlow(.goldenGate)
        model.setFriscoRayTracing(true)
        model.selectGame("klondike")

        let window = NSWindow(
            contentRect: NSRect(x: 40, y: 60, width: 1200, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
        window.setContentSize(NSSize(width: 1200, height: 760))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(1400))

        // Deal one stock turn so Waste displays face-up Frisco glass cards too.
        model.dealStock()
        try await Task.sleep(for: .milliseconds(1200))

        let renderer = try #require(MetalTableSupport.renderer)
        let viewport = CGSize(width: 1000, height: 625)
        let scale: CGFloat = 1.6
        let pixelW = Int(viewport.width * scale)
        let pixelH = Int(viewport.height * scale)

        let ordered: [(String, FeltTheme)] = [
            ("01-resonance.png", .resonance),
            ("02-waves.png", .waves),
            ("03-lawn.png", .lawn),
            ("04-forbidden-fruit.png", .forbiddenFruit),
            ("05-obsidian.png", .obsidian),
            ("06-itanhaem.png", .itanhaem),
        ]

        let scene = model.metalBridge.scene
        for (filename, theme) in ordered {
            model.selectFelt(theme)
            let atlas = try #require(renderer.cardAtlas(
                cardsetID: AppearanceID.friscoClassic,
                cardset: nil,
                classicDeckURL: nil,
                friscoDeckURL: model.friscoDeckURL,
                art: CardArt(),
                theme: theme,
                backingScale: 2.0
            ))
            let uniforms = FeltUniforms.make(
                theme: theme,
                tile: nil,
                tileTexture: nil,
                scale: .tile,
                viewportPoints: viewport,
                pixelsPerPoint: scale
            )
            let cg = try #require(renderer.renderCGImage(
                uniforms: uniforms,
                tile: nil,
                slots: scene.slots,
                slotGlyphs: scene.slotGlyphs,
                cards: scene.cards,
                pileBadges: scene.pileBadges,
                cardAtlas: atlas,
                canvasOrigin: .zero,
                contentClipPixels: nil,
                pixelWidth: pixelW,
                pixelHeight: pixelH,
                glass: scene.glassAppearance
            ))
            let outURL = URL(fileURLWithPath: outDir).appendingPathComponent(filename)
            let dest = try #require(CGImageDestinationCreateWithURL(outURL as CFURL, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(dest, cg, nil)
            #expect(CGImageDestinationFinalize(dest))
        }

        // Also render drag-stack-check.png: a dragged 6-card cascade hovering over stationary
        // cards on Obsidian with Frisco Classic Golden Gate + Ray Tracing ON, verifying
        // organic sheen, zero final-card blowout, card-to-card light bounce, and live RT refraction.
        do {
            let theme: FeltTheme = .obsidian
            let atlas = try #require(renderer.cardAtlas(
                cardsetID: AppearanceID.friscoClassic,
                cardset: nil,
                classicDeckURL: nil,
                friscoDeckURL: model.friscoDeckURL,
                art: CardArt(),
                theme: theme,
                backingScale: 2.0
            ))
            let uniforms = FeltUniforms.make(
                theme: theme,
                tile: nil,
                tileTexture: nil,
                scale: .tile,
                viewportPoints: viewport,
                pixelsPerPoint: scale
            )
            var cards = scene.cards
            let cardSize = cards.first?.size ?? SIMD2<Float>(86, 120)
            let cardScale = cards.first?.cardScale ?? 1.0
            let cornerR = cards.first?.cornerRadius ?? 8.0
            let cascadeSpecs: [(Suit, Rank)] = [
                (.spades, .eight), (.hearts, .seven), (.clubs, .six),
                (.diamonds, .five), (.spades, .four), (.hearts, .three),
            ]
            for (i, (suit, rank)) in cascadeSpecs.enumerated() {
                var c = CardInstance(
                    center: SIMD2<Float>(520 + Float(i) * 1.5, 250 + Float(i) * 32.0),
                    size: cardSize,
                    elevation: 1.0,
                    rotationZ: Float(1.8 * .pi / 180.0),
                    scaleX: 1.04,
                    scaleY: 1.04,
                    cornerRadius: cornerR,
                    sliceIndex: CardSliceLayout.faceSlice(suit: suit, rank: rank),
                    overlaySlice: CardInstance.noOverlay,
                    ringWidth: 0,
                    highlightColor: .zero,
                    opacity: 1,
                    borderAlpha: 0,
                    cardScale: cardScale,
                    flags: CardInstance.flagMoving | CardInstance.flagHeld
                )
                c.cardID = Int32(9000 + i)
                c.faceSlice = c.sliceIndex
                c.stackIndex = Int32(i)
                cards.append(c)
            }
            let cg = try #require(renderer.renderCGImage(
                uniforms: uniforms,
                tile: nil,
                slots: scene.slots,
                slotGlyphs: scene.slotGlyphs,
                cards: cards,
                pileBadges: scene.pileBadges,
                cardAtlas: atlas,
                canvasOrigin: .zero,
                contentClipPixels: nil,
                pixelWidth: pixelW,
                pixelHeight: pixelH,
                glass: GlassAppearance(glow: .goldenGate, rayTracing: true)
            ))
            let outURL = URL(fileURLWithPath: outDir).appendingPathComponent("drag-stack-check.png")
            let dest = try #require(CGImageDestinationCreateWithURL(outURL as CFURL, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(dest, cg, nil)
            #expect(CGImageDestinationFinalize(dest))
        }
    }
}
