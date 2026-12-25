import AppKit
import CoreGraphics
import QuartzCore
import Testing
@testable import GlassSolitaireApp

@MainActor
struct MetalFreezeThawTests {
    @Test func freezeCapturesStaticSnapshotDetachesMetalAndShrinksDrawableThenThawRestoresSynchronously() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        guard MetalTableSupport.isAvailable else { return }

        let frame = NSRect(x: 0, y: 0, width: 640, height: 420)
        let window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .resizable],
            backing: .buffered,
            defer: false
        )
        let view = MetalTableNSView(frame: frame)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        defer {
            view.stop()
            window.orderOut(nil)
        }

        let metalLayer = try #require(view.metalLayer)
        let snapshotLayer = try #require(view.snapshotLayer)

        #expect(view.isFrozen == false)
        #expect(metalLayer.framebufferOnly == true)
        #expect(metalLayer.isHidden == false)
        #expect(metalLayer.superlayer != nil)
        #expect(snapshotLayer.isHidden == true)
        #expect(view.renderedFrames >= 1)
        let activeDrawableSize = metalLayer.drawableSize
        #expect(activeDrawableSize.width >= 640)
        #expect(activeDrawableSize.height >= 420)

        // Freeze: captures 1:1 sRGB opaque CGImage, detaches and releases CAMetalLayer.
        view.freezeMetalSurface()

        #expect(view.isFrozen == true)
        #expect(view.metalLayer == nil)
        #expect(snapshotLayer.isHidden == false)
        #expect(snapshotLayer.isOpaque == true)
        #expect(snapshotLayer.contents != nil)
        let snapshotImage = try #require(snapshotLayer.contents as! CGImage?)
        #expect(snapshotImage.width == Int(activeDrawableSize.width))
        #expect(snapshotImage.height == Int(activeDrawableSize.height))
        #expect(snapshotImage.colorSpace?.name == CGColorSpace.sRGB)
        #expect(metalLayer.isHidden == true)
        #expect(metalLayer.superlayer == nil)

        // Background requestFrame while inactive must not re-allocate a CAMetalLayer.
        let framesBeforeBackgroundRequest = view.renderedFrames
        if !NSApp.isActive {
            view.requestFrame()
            #expect(view.isFrozen == true)
            #expect(view.metalLayer == nil)
            #expect(view.renderedFrames == framesBeforeBackgroundRequest)
        }

        // Thaw: creates a fresh CAMetalLayer with clean CAImageQueue, renders synchronously, hides snapshot.
        let framesBeforeThaw = view.renderedFrames
        view.thawMetalSurface()

        let restoredMetalLayer = try #require(view.metalLayer)
        #expect(view.isFrozen == false)
        #expect(restoredMetalLayer !== metalLayer)
        #expect(restoredMetalLayer.isHidden == false)
        #expect(restoredMetalLayer.superlayer === view.layer)
        #expect(restoredMetalLayer.drawableSize == activeDrawableSize)
        #expect(restoredMetalLayer.presentsWithTransaction == false)
        #expect(snapshotLayer.isHidden == true)
        #expect(snapshotLayer.contents == nil)
        #expect(view.renderedFrames >= framesBeforeThaw + 1)
    }

    @Test func freezeDefersUntilActiveMotionSettles() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        guard MetalTableSupport.isAvailable else { return }

        let frame = NSRect(x: 0, y: 0, width: 480, height: 320)
        let window = NSWindow(
            contentRect: frame,
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let view = MetalTableNSView(frame: frame)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        defer {
            view.stop()
            window.orderOut(nil)
        }

        // Step a card from one position to another so motion.hasActiveMotion is true.
        let t0 = CACurrentMediaTime()
        var cardA = CardInstance()
        cardA.center = SIMD2<Float>(80, 96)
        cardA.size = SIMD2<Float>(80, 112)
        cardA.cardID = 1
        var scene1 = MetalTableScene()
        scene1.cards = [cardA]
        _ = view.motion.step(scene: scene1, at: t0)

        cardA.center = SIMD2<Float>(320, 220)
        var scene2 = MetalTableScene()
        scene2.cards = [cardA]
        _ = view.motion.step(scene: scene2, at: t0 + 0.016)
        #expect(view.motion.hasActiveMotion == true)

        view.freezeMetalSurface()
        #expect(view.isFrozen == false)

        // End drag and reset motion, then freeze succeeds.
        view.motion.reset()
        #expect(view.motion.hasActiveMotion == false)
        view.freezeMetalSurface()
        #expect(view.isFrozen == true)
    }

    @Test func frozenSnapshotAtFillSizeIsRightSideUpOpaqueAndMatchesSRGB() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        guard MetalTableSupport.isAvailable else { return }

        let frame = NSRect(x: 0, y: 0, width: 1710, height: 1073)
        let window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .resizable],
            backing: .buffered,
            defer: false
        )
        let bridge = MetalTableBridge()
        var slot = SlotInstance()
        slot.center = SIMD2<Float>(300, 120) // near TOP of flipped view
        slot.size = SIMD2<Float>(240, 180)
        slot.cornerRadius = 10
        slot.fillAlpha = 0.95 // nearly black patch near TOP against green felt
        slot.strokeAlpha = 0
        var scene = MetalTableScene()
        scene.slots = [slot]
        bridge.update(
            scene: scene,
            atlasSource: .init(cardsetID: "classic", cardset: nil, classicDeckURL: nil, art: CardArt(), theme: .lawn),
            topSafeAreaInset: 0
        )

        let view = MetalTableNSView(frame: frame)
        view.bridge = bridge
        bridge.metalView = view
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        defer {
            view.stop()
            window.orderOut(nil)
        }

        let scale = max(window.backingScaleFactor, 1)
        let expectedW = Int((frame.width * scale).rounded())
        let expectedH = Int((frame.height * scale).rounded())

        view.freezeMetalSurface()
        #expect(view.isFrozen == true)

        let snapshotLayer = try #require(view.snapshotLayer)
        let cgImage = try #require(snapshotLayer.contents as! CGImage?)
        #expect(cgImage.width == expectedW)
        #expect(cgImage.height == expectedH)
        #expect(cgImage.colorSpace?.name == CGColorSpace.sRGB)
        #expect(cgImage.alphaInfo == .noneSkipFirst)

        // Render the view's backing layer tree into a top-down bitmap context and verify
        // the bright slot at y=120 appears in the TOP half (not flipped to the bottom).
        let probeW = 171
        let probeH = 107
        var pixels = [UInt8](repeating: 0, count: probeW * probeH * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let ctx = try #require(CGContext(
            data: &pixels,
            width: probeW,
            height: probeH,
            bitsPerComponent: 8,
            bytesPerRow: probeW * 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        // Core Graphics context origin is bottom-left; flip to top-down view coords matching isFlipped == true.
        ctx.translateBy(x: 0, y: CGFloat(probeH))
        ctx.scaleBy(x: CGFloat(probeW) / frame.width, y: -CGFloat(probeH) / frame.height)
        let rootLayer = try #require(view.layer)
        rootLayer.render(in: ctx)

        func lumaAt(x: Int, y: Int) -> Int {
            let idx = (y * probeW + x) * 4
            return Int(pixels[idx]) + Int(pixels[idx + 1]) + Int(pixels[idx + 2])
        }
        // Slot is at (300, 120) -> scaled (30, 12) in top-down probe coords; mirrored bottom would be (30, 95).
        let topLuma = lumaAt(x: 30, y: 12)
        let bottomLuma = lumaAt(x: 30, y: 95)
        #expect(topLuma + 40 < bottomLuma, "Snapshot must render right-side-up (topLuma=\(topLuma), bottomLuma=\(bottomLuma))")

        // Thaw restores exact Fill drawableSize.
        view.thawMetalSurface()
        let metalLayer = try #require(view.metalLayer)
        #expect(view.isFrozen == false)
        #expect(metalLayer.drawableSize == CGSize(width: expectedW, height: expectedH))
        #expect(snapshotLayer.isHidden == true)
        #expect(snapshotLayer.contents == nil)
    }
}
