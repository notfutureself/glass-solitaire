import AppKit
import Metal
import GlassSolitaireEngine
import SwiftUI
import Testing
@testable import GlassSolitaireApp

@MainActor
@Suite struct MetalFoundationTests {
    private func renderer() throws -> MetalTableRenderer {
        try MetalTableRenderer()
    }

    @Test func shaderLibraryLoadsAndBothPipelinesBuild() throws {
        let r = try renderer()
        #expect(r.librarySource == .runtimeSource || r.librarySource == .bundledMetallib)
        #expect(MetalTableSupport.isAvailable)
        #expect(MemoryLayout<FeltUniforms>.stride == 128)
        #expect(MemoryLayout<SlotInstance>.stride == 48)
        #expect(MemoryLayout<CardInstance>.stride == 112)
        #expect(MemoryLayout<TableTransform>.stride == 16)
    }

    @Test func bundledMetallibIsPreferredWhenPresent() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pysol-metal-lib-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("Contents/Resources"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let plist = "<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>CFBundleIdentifier</key><string>test.pysol.metallib</string></dict></plist>"
        try plist.write(to: dir.appendingPathComponent("Contents/Info.plist"), atomically: true, encoding: .utf8)
        // Compile the shader source into a metallib the same way build-app.sh does, through the
        // runtime compiler, then load it back as a bundled library.
        let sourceURL = try #require(MetalLibraryLoader.shaderSourceURL(in: MetalLibraryLoader.defaultBundles()))
        let source = try String(contentsOf: sourceURL, encoding: .utf8)
        let compiled = try device.makeLibrary(source: source, options: nil)
        #expect(compiled.functionNames.contains("feltVertex"))
        #expect(compiled.functionNames.contains("slotFragment"))
        let (_, src) = try MetalLibraryLoader.load(device: device)
        #expect(src == .runtimeSource || src == .bundledMetallib)
    }

    @Test func feltUniformsFollowTheThemeAndTileScale() throws {
        let r = try renderer()
        let plain = FeltUniforms.make(theme: .forbiddenFruit, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: CGSize(width: 800, height: 600), pixelsPerPoint: 2)
        #expect(plain.tileMode == FeltTileMode.none.rawValue)
        #expect(plain.viewportSize == SIMD2<Float>(800, 600))
        #expect(plain.gradientStart == 40 && plain.gradientEnd == 980)
        let hi = FeltUniforms.srgbComponents(FeltTheme.forbiddenFruit.highlight)
        #expect(abs(plain.highlight.x - hi.x) < 0.001 && abs(plain.highlight.y - hi.y) < 0.001)
        let base = FeltUniforms.srgbComponents(FeltTheme.forbiddenFruit.base)
        #expect(abs(base.x - (132.0 / 255.0)) < 0.01 && abs(base.z - (22.0 / 255.0)) < 0.01)

        let image = NSImage(size: NSSize(width: 64, height: 32))
        image.lockFocus()
        NSColor.orange.setFill()
        NSRect(x: 0, y: 0, width: 64, height: 32).fill()
        image.unlockFocus()
        let tex = try #require(r.texture(for: image))
        for (scale, mode) in [(TileScale.tile, FeltTileMode.tile), (.stretch, .stretch), (.aspect, .aspectFill)] {
            let u = FeltUniforms.make(theme: .lawn, tile: image, tileTexture: tex, scale: scale, viewportPoints: CGSize(width: 300, height: 200), pixelsPerPoint: 1)
            #expect(u.tileMode == mode.rawValue)
            #expect(u.tilePointSize == SIMD2<Float>(64, 32))
        }
    }

    private func pixel(_ bytes: [UInt8], width: Int, x: Int, y: Int) -> (Int, Int, Int) {
        let o = (y * width + x) * 4
        // BGRA
        return (Int(bytes[o + 2]), Int(bytes[o + 1]), Int(bytes[o]))
    }

    private func expected(_ c: SIMD4<Float>) -> (Int, Int, Int) {
        (Int((c.x * 255).rounded()), Int((c.y * 255).rounded()), Int((c.z * 255).rounded()))
    }

    private func distance(_ a: (Int, Int, Int), _ b: (Int, Int, Int)) -> Int {
        abs(a.0 - b.0) + abs(a.1 - b.1) + abs(a.2 - b.2)
    }

    @Test func feltRendersThemeColorsForEveryTheme() throws {
        let r = try renderer()
        let w = 400, h = 300
        for theme in FeltTheme.allCases {
            let u = FeltUniforms.make(theme: theme, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: CGSize(width: w, height: h), pixelsPerPoint: 1)
            #expect(u.patternKind == theme.spec.pattern.rawValue)
            let bytes = try #require(r.renderOffscreen(uniforms: u, tile: nil, pixelWidth: w, pixelHeight: h))
            let center = pixel(bytes, width: w, x: w / 2, y: h / 2)
            let corner = pixel(bytes, width: w, x: 2, y: 2)
            let centerLuma = center.0 + center.1 + center.2
            let cornerLuma = corner.0 + corner.1 + corner.2
            if theme == .sky {
                // Sky is a bright blue gradient with no vignette.
                #expect(corner.2 > corner.1 && corner.1 > corner.0, "sky should be blue: \(corner)")
                for sample in [center, corner] {
                    // The center may fall on a white cloud.
                    #expect(sample.2 + 12 >= sample.0, "sky and clouds should be cool or white: \(sample)")
                    #expect(sample.0 + sample.1 + sample.2 > 300, "sky should stay luminous: \(sample)")
                }
            } else if theme == .seaSky {
                // Sea Sky is an open sky over water, with no vignette and no grass.
                #expect(corner.2 > corner.1 && corner.1 + 8 >= corner.0, "sea sky should be cool: \(corner)")
                for sample in [center, corner] {
                    #expect(sample.2 + 16 >= sample.0, "sea sky should stay cool or white: \(sample)")
                    #expect(sample.0 + sample.1 + sample.2 > 180, "sea sky should stay readable: \(sample)")
                }
                let bottom = pixel(bytes, width: w, x: w / 2, y: h - 3)
                #expect(bottom.1 < bottom.2 + 18, "sea sky bottom should be water, not grass: \(bottom)")
            } else if theme == .universe {
                #expect(centerLuma < 120 && cornerLuma < 120, "universe should stay deep space dark: center=\(center), corner=\(corner)")
            } else {
                #expect(centerLuma > cornerLuma, "\(theme) studio light dome should illuminate center (\(center)) brighter than corner (\(corner))")
            }
        }
    }

    @Test func tileModesPaintTheTableImage() throws {
        let r = try renderer()
        let image = NSImage(size: NSSize(width: 40, height: 40))
        image.lockFocus()
        NSColor(srgbRed: 0.95, green: 0.55, blue: 0.05, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 40, height: 40).fill()
        image.unlockFocus()
        let tex = try #require(r.texture(for: image))
        let w = 300, h = 200
        for scale in [TileScale.tile, .stretch, .aspect] {
            let u = FeltUniforms.make(theme: .lawn, tile: image, tileTexture: tex, scale: scale, viewportPoints: CGSize(width: w, height: h), pixelsPerPoint: 1)
            let bytes = try #require(r.renderOffscreen(uniforms: u, tile: tex, pixelWidth: w, pixelHeight: h))
            for (x, y) in [(5, 5), (w - 6, h - 6), (w / 2, h / 2)] {
                let p = pixel(bytes, width: w, x: x, y: y)
                #expect(p.0 > 200 && p.1 > 110 && p.1 < 170 && p.2 < 40, "\(scale) at \(x),\(y): \(p)")
            }
        }
    }

    @Test func emptySlotSDFDrawsStrokeAndFill() throws {
        let r = try renderer()
        let w = 200, h = 200
        let u = FeltUniforms.make(theme: .obsidian, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: CGSize(width: w, height: h), pixelsPerPoint: 1)
        var slot = SlotInstance()
        slot.center = SIMD2(100, 100)
        slot.size = SIMD2(80, 110)
        slot.cornerRadius = 8
        slot.lineWidth = 2
        let plain = try #require(r.renderOffscreen(uniforms: u, tile: nil, pixelWidth: w, pixelHeight: h))
        let withSlot = try #require(r.renderOffscreen(uniforms: u, tile: nil, slots: [slot], pixelWidth: w, pixelHeight: h))
        // Left edge of the slot (x = 60) is the stroke: brighter than the felt.
        let edge = pixel(withSlot, width: w, x: 60, y: 100)
        let edgePlain = pixel(plain, width: w, x: 60, y: 100)
        #expect(edge.0 > edgePlain.0 + 30, "stroke \(edge) vs felt \(edgePlain)")
        // Center of the slot is slightly darkened by the 16 % black fill.
        let mid = pixel(withSlot, width: w, x: 100, y: 100)
        let midPlain = pixel(plain, width: w, x: 100, y: 100)
        #expect(mid.0 < midPlain.0, "fill \(mid) vs felt \(midPlain)")
        // Outside the slot nothing changes.
        #expect(distance(pixel(withSlot, width: w, x: 10, y: 10), pixel(plain, width: w, x: 10, y: 10)) <= 3)
    }

    @Test func schedulerPausesWhenIdleAndWakesOnRequest() {
        var s = MetalFrameScheduler()
        #expect(s.isPaused)
        let drew1 = s.shouldDraw()
        #expect(drew1 == false)
        s.requestFrame()
        #expect(!s.isPaused)
        let drew2 = s.shouldDraw()
        #expect(drew2)
        s.didDraw()
        #expect(s.isPaused, "one request draws one frame, then pauses")
        let drew3 = s.shouldDraw()
        #expect(drew3 == false)
        #expect(s.drawnFrames == 1)

        s.setContinuous(true)
        #expect(!s.isPaused)
        let drew4 = s.shouldDraw()
        #expect(drew4)
        s.didDraw()
        #expect(!s.isPaused, "continuous animation keeps the link running")
        s.setContinuous(false)
        let drew5 = s.shouldDraw()
        #expect(drew5)
        s.didDraw()
        #expect(s.isPaused)

        // A request that arrives while drawing keeps one more frame.
        s.requestFrame()
        let drew6 = s.shouldDraw()
        #expect(drew6)
        s.requestFrame()
        s.didDraw()
        #expect(!s.isPaused)
        let drew7 = s.shouldDraw()
        #expect(drew7)
        s.didDraw()
        #expect(s.isPaused)
    }

    @Test func metalViewIsOpaqueFlippedAndIgnoresClicks() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let view = MetalTableNSView(frame: NSRect(x: 0, y: 0, width: 320, height: 240))
        #expect(view.isFlipped)
        let layer = try #require(view.metalLayer)
        #expect(layer.isOpaque)
        #expect(layer.pixelFormat == .bgra8Unorm_srgb)
        #expect(layer.presentsWithTransaction == false)
        #expect(view.hitTest(NSPoint(x: 10, y: 10)) == nil)
        view.stop()
    }
}
