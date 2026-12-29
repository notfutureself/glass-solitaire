import SwiftUI
import AppKit
import Metal
import GlassSolitaireEngine
import QuartzCore
import simd

/// Where the shader library came from. Tests check both paths.
enum MetalLibrarySource: Equatable, Sendable {
    /// default.metallib compiled by scripts/build-app.sh into the app bundle.
    case bundledMetallib
    /// Runtime compile of the shader source, used by swift run and swift test.
    case runtimeSource
}

enum MetalTableError: Error, CustomStringConvertible {
    case noDevice
    case noLibrary(String)
    case missingFunction(String)

    var description: String {
        switch self {
        case .noDevice: "No Metal device"
        case .noLibrary(let why): "Metal library unavailable: \(why)"
        case .missingFunction(let name): "Metal function missing: \(name)"
        }
    }
}

/// Loads the table shaders: the bundled default.metallib first, then a runtime compile of
/// the .metal source that SwiftPM copies next to the binary (SwiftPM does not compile Metal).
enum MetalLibraryLoader {
    static let sourceFileName = "CardTableShaders.metal"

    static func load(device: MTLDevice, bundles: [Bundle]? = nil) throws -> (MTLLibrary, MetalLibrarySource) {
        let candidates = bundles ?? defaultBundles()
        for bundle in candidates {
            if bundle.url(forResource: "default", withExtension: "metallib") != nil,
               let library = try? device.makeDefaultLibrary(bundle: bundle),
               library.functionNames.contains("cardFragment") {
                return (library, .bundledMetallib)
            }
        }
        if let library = device.makeDefaultLibrary(), library.functionNames.contains("cardFragment") {
            return (library, .bundledMetallib)
        }
        guard let sourceURL = shaderSourceURL(in: candidates) else {
            throw MetalTableError.noLibrary("no default.metallib and no \(sourceFileName)")
        }
        let source = try String(contentsOf: sourceURL, encoding: .utf8)
        do {
            let library = try device.makeLibrary(source: source, options: nil)
            return (library, .runtimeSource)
        } catch {
            throw MetalTableError.noLibrary(String(describing: error))
        }
    }

    static func defaultBundles() -> [Bundle] {
        var bundles: [Bundle] = [Bundle.main]
        if let module = resourceBundle() { bundles.append(module) }
        let roots = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle.main.executableURL?.deletingLastPathComponent()].compactMap { $0 }
        for root in roots {
            let items = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
            for item in items where item.pathExtension == "bundle" {
                if let b = Bundle(url: item) { bundles.append(b) }
            }
        }
        return bundles
    }

    static func resourceBundle() -> Bundle? {
        let name = "GlassSolitaire_GlassSolitaireApp.bundle"
        let roots = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle.main.executableURL?.deletingLastPathComponent()].compactMap { $0 }
        for root in roots {
            let url = root.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path), let b = Bundle(url: url) { return b }
        }
        return nil
    }

    static func shaderSourceURL(in bundles: [Bundle]) -> URL? {
        for bundle in bundles {
            if let url = bundle.url(forResource: "CardTableShaders", withExtension: "metal") { return url }
        }
        // The source-tree fallback is only for development runs. Release builds ship default.metallib,
        // and leaving #filePath out of them keeps the build machine path out of the binary.
        #if DEBUG
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let dev = here.appendingPathComponent("Shaders/\(sourceFileName)")
        return FileManager.default.fileExists(atPath: dev.path) ? dev : nil
        #else
        return nil
        #endif
    }
}

/// Draws the entire table in a single Metal render pass:
/// 1) procedural felt background (or table image),
/// 2) SDF empty pile slots with optional highlight rings,
/// 3) empty-slot glyphs (foundation suit, stock recycle arrow, free-cell dot),
/// 4) stationary playing cards in one instanced draw call using a mipmapped texture2d_array
///    and analytical Gaussian rounded-rectangle soft shadows,
/// 5) pile count badges on stationary piles,
/// 6) dragged and flying cards with their shadows, above every stationary decorator.
@MainActor
final class MetalTableRenderer {
    let device: MTLDevice
    let librarySource: MetalLibrarySource
    let commandQueue: MTLCommandQueue
    let feltPipeline: MTLRenderPipelineState
    let slotPipeline: MTLRenderPipelineState
    let cardPipeline: MTLRenderPipelineState
    let liquidGlassCardPipeline: MTLRenderPipelineState
    let copyPipeline: MTLRenderPipelineState
    /// Premultiplied fullscreen copy with blending, used to composite the half-resolution
    /// table ray tracing result onto the full-Retina scene.
    let copyBlendPipeline: MTLRenderPipelineState
    let kawaseDownPipeline: MTLRenderPipelineState
    let kawaseUpPipeline: MTLRenderPipelineState
    let decoratorPipeline: MTLRenderPipelineState
    let decoratorAtlas: TableDecoratorAtlas
    /// Hardware ray tracing in render stages (Apple Silicon).
    let supportsRayTracing: Bool
    /// Frisco glass look for the frame being encoded.
    var glassAppearance = GlassAppearance()
    let rayTracingScene: RayTracingScene?
    let tableRayTracePipeline: MTLRenderPipelineState?
    private let rayTracingStart = CACurrentMediaTime()
    private var frameGlassUniforms = GlassUniforms(
        glowCore: GlassAppearance().glowCoreLinear, rayTracing: 0,
        glowHighlight: GlassAppearance().glowHighlightLinear, pixelsPerPoint: 1,
        canvasOrigin: .zero, viewportPoints: .zero, time: 0, instanceCount: 0
    )
    private var frameRayTracingActive = false
    /// True when the last encoded frame traced rays (Pro FPS HUD badge).
    var lastFrameUsedRayTracing: Bool { frameRayTracingActive }
    private let dummyRTBuffer: MTLBuffer
    /// Cards bound to the felt fragment for the metallic satin card reflection. Kept separate
    /// from the card drawing buffers, which are rewritten later in the same command buffer.
    private var reflectionCardBuffer: MTLBuffer?
    private var reflectionCards: [CardInstance] = []
    private let clampSampler: MTLSamplerState
    private let repeatSampler: MTLSamplerState
    private let cardSampler: MTLSamplerState
    static let maxCachedTiles = 4
    private var tileCache: [ObjectIdentifier: (NSImage, MTLTexture)] = [:]
    private var tileCacheOrder: [ObjectIdentifier] = []
    private var cachedAtlas: CardTextureAtlas?

    /// Reusable triple-buffered GPU storage for CardInstance arrays, eliminating per-frame
    /// device.makeBuffer allocations when >= 37 cards exceed Metal's 4096 B setVertexBytes cap.
    private var cardInstanceBuffers: [MTLBuffer?] = [nil, nil, nil]
    private var cardBufferSlot = 0
    private var stationaryScratch: [CardInstance] = []
    private var movingScratch: [CardInstance] = []
    /// Lazily allocated offscreen scene + Dual Kawase blur pyramid, used only when a
    /// Frisco Liquid Glass deck is active.
    private var glassSceneTexture: MTLTexture?
    private var glassBlurHalf: MTLTexture?
    private var glassBlurQuarter: MTLTexture?
    private var glassBlurEighth: MTLTexture?
    /// Half-resolution (W/2 x H/2) target for the felt ray tracing pass (soft shadows + radial glow).
    private var glassTableRT: MTLTexture?
    /// Non-RT stationary board cache: the composed felt + stationary layers + pile badges, and
    /// the Dual Kawase blur of that board used as the backdrop of moving cards.
    private var stationaryCacheScene: MTLTexture?
    private var stationaryCacheBlur: MTLTexture?
    private var stationaryCacheKey: StationaryCacheKey?
    private var stationaryCacheBlurValid = false
    private var stationaryCacheTime: Double = 0

    struct StationaryCacheKey: Equatable {
        var stationary: [CardInstance]
        var slots: [SlotInstance]
        var slotGlyphs: [TableDecorator]
        var pileBadges: [TableDecorator]
        var uniforms: FeltUniforms
        var tile: ObjectIdentifier?
        var atlas: ObjectIdentifier
        var appearance: GlassAppearance
        var width: Int
        var height: Int
        var canvasOrigin: SIMD2<Float>
        var clip: [Int]
    }
    /// Diagnostic counter read by tests: frames that reused the cached stationary board.
    private(set) var stationaryCacheHits = 0

    /// Diagnostic counters inspected by unit tests.
    private(set) var cardInstanceBufferAllocations = 0
    private(set) var fullAtlasBuildCount = 0
    private(set) var backOnlyAtlasUpdateCount = 0

    /// Number of table textures currently cached. Tests read this.
    var tileCacheCount: Int { tileCache.count }
    /// 1x1 transparent placeholder bound when there is no table image.
    private let emptyTexture: MTLTexture

    static let pixelFormat: MTLPixelFormat = .bgra8Unorm_srgb

    init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) throws {
        guard let device else { throw MetalTableError.noDevice }
        guard let queue = device.makeCommandQueue() else { throw MetalTableError.noDevice }
        self.device = device
        self.commandQueue = queue
        let (library, source) = try MetalLibraryLoader.load(device: device)
        self.librarySource = source

        func pipeline(vertex: String, fragment: String, blend: Bool) throws -> MTLRenderPipelineState {
            guard let v = library.makeFunction(name: vertex) else { throw MetalTableError.missingFunction(vertex) }
            guard let f = library.makeFunction(name: fragment) else { throw MetalTableError.missingFunction(fragment) }
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = v
            d.fragmentFunction = f
            let c = d.colorAttachments[0]!
            c.pixelFormat = Self.pixelFormat
            if blend {
                c.isBlendingEnabled = true
                c.rgbBlendOperation = .add
                c.alphaBlendOperation = .add
                c.sourceRGBBlendFactor = .one
                c.sourceAlphaBlendFactor = .one
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        feltPipeline = try pipeline(vertex: "feltVertex", fragment: "feltFragment", blend: false)
        slotPipeline = try pipeline(vertex: "slotVertex", fragment: "slotFragment", blend: true)
        cardPipeline = try pipeline(vertex: "cardVertex", fragment: "cardFragment", blend: true)
        liquidGlassCardPipeline = try pipeline(vertex: "cardVertex", fragment: "liquidGlassCardFragment", blend: true)
        copyPipeline = try pipeline(vertex: "fullscreenCopyVertex", fragment: "fullscreenCopyFragment", blend: false)
        copyBlendPipeline = try pipeline(vertex: "fullscreenCopyVertex", fragment: "fullscreenCopyFragment", blend: true)
        kawaseDownPipeline = try pipeline(vertex: "fullscreenCopyVertex", fragment: "kawaseDownFragment", blend: false)
        kawaseUpPipeline = try pipeline(vertex: "fullscreenCopyVertex", fragment: "kawaseUpFragment", blend: false)
        decoratorPipeline = try pipeline(vertex: "decoratorVertex", fragment: "decoratorFragment", blend: true)
        supportsRayTracing = device.supportsRaytracing && device.supportsRaytracingFromRender
        rayTracingScene = supportsRayTracing ? RayTracingScene(device: device) : nil
        tableRayTracePipeline = supportsRayTracing
            ? try? pipeline(vertex: "fullscreenCopyVertex", fragment: "glassTableRayTraceFragment", blend: true)
            : nil
        guard let dummy = device.makeBuffer(length: 256, options: .storageModeShared) else { throw MetalTableError.noDevice }
        dummyRTBuffer = dummy
        decoratorAtlas = TableDecoratorAtlas(device: device)

        let clamp = MTLSamplerDescriptor()
        clamp.minFilter = .linear
        clamp.magFilter = .linear
        clamp.mipFilter = .linear
        clamp.sAddressMode = .clampToEdge
        clamp.tAddressMode = .clampToEdge
        guard let cs = device.makeSamplerState(descriptor: clamp) else { throw MetalTableError.noDevice }
        clampSampler = cs

        let rep = MTLSamplerDescriptor()
        rep.minFilter = .linear
        rep.magFilter = .linear
        rep.mipFilter = .linear
        rep.sAddressMode = .repeat
        rep.tAddressMode = .repeat
        guard let rs = device.makeSamplerState(descriptor: rep) else { throw MetalTableError.noDevice }
        repeatSampler = rs

        let cardSamp = MTLSamplerDescriptor()
        cardSamp.minFilter = .linear
        cardSamp.magFilter = .linear
        cardSamp.mipFilter = .linear
        cardSamp.maxAnisotropy = 8
        cardSamp.sAddressMode = .clampToEdge
        cardSamp.tAddressMode = .clampToEdge
        guard let cardS = device.makeSamplerState(descriptor: cardSamp) else { throw MetalTableError.noDevice }
        cardSampler = cardS

        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: 1, height: 1, mipmapped: false)
        td.usage = .shaderRead
        guard let empty = device.makeTexture(descriptor: td) else { throw MetalTableError.noDevice }
        var zero: [UInt8] = [0, 0, 0, 0]
        empty.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &zero, bytesPerRow: 4)
        emptyTexture = empty
    }

    /// Returns the cached card texture2d_array for the active cardset, rebuilding only when the
    /// cardset, themed card back, or Retina backing scale changes.
    func cardAtlas(
        cardsetID: String,
        cardset: CardsetInfo?,
        classicDeckURL: URL?,
        friscoDeckURL: URL? = nil,
        art: CardArt,
        theme: FeltTheme,
        backingScale: CGFloat
    ) -> CardTextureAtlas? {
        let key = CardTextureAtlas.cacheKey(
            cardsetID: cardsetID,
            cardset: cardset,
            theme: theme,
            backingScale: backingScale
        )
        if let cachedAtlas {
            if cachedAtlas.key == key {
                return cachedAtlas
            }
            if cachedAtlas.key.cardsetID == key.cardsetID,
               cachedAtlas.key.backingScale == key.backingScale,
               let updated = cachedAtlas.updateBack(
                   commandQueue: commandQueue,
                   cardsetID: cardsetID,
                   cardset: cardset,
                   classicDeckURL: classicDeckURL,
                   friscoDeckURL: friscoDeckURL,
                   art: art,
                   theme: theme,
                   backingScale: backingScale
               ) {
                self.cachedAtlas = updated
                backOnlyAtlasUpdateCount += 1
                return updated
            }
        }
        let built = CardTextureAtlas.build(
            device: device,
            commandQueue: commandQueue,
            cardsetID: cardsetID,
            cardset: cardset,
            classicDeckURL: classicDeckURL,
            friscoDeckURL: friscoDeckURL,
            art: art,
            theme: theme,
            backingScale: backingScale
        )
        if let built {
            cachedAtlas = built
            fullAtlasBuildCount += 1
        }
        return built
    }

    /// GPU texture for a table image, cached per NSImage instance with an LRU cap.
    func texture(for image: NSImage?) -> MTLTexture? {
        guard let image else { return nil }
        let key = ObjectIdentifier(image)
        if let cached = tileCache[key], cached.0 === image {
            if let idx = tileCacheOrder.firstIndex(of: key) {
                tileCacheOrder.remove(at: idx)
            }
            tileCacheOrder.append(key)
            return cached.1
        }
        var rect = CGRect(origin: .zero, size: image.size)
        guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        let width = cg.width, height = cg.height
        guard width > 0, height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: width, height: height, mipmapped: true)
        d.usage = .shaderRead
        d.storageMode = .shared
        guard let loaded = device.makeTexture(descriptor: d) else { return nil }
        loaded.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: data, bytesPerRow: width * 4)
        if loaded.mipmapLevelCount > 1, let buffer = commandQueue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: loaded)
            blit.endEncoding()
            buffer.commit()
        }
        tileCache[key] = (image, loaded)
        if let idx = tileCacheOrder.firstIndex(of: key) {
            tileCacheOrder.remove(at: idx)
        }
        tileCacheOrder.append(key)
        while tileCacheOrder.count > Self.maxCachedTiles {
            let evicted = tileCacheOrder.removeFirst()
            tileCache.removeValue(forKey: evicted)
        }
        return loaded
    }

    /// Encodes felt, empty slots, and all visible cards in a single render pass.
    func encode(
        into target: MTLTexture,
        commandBuffer: MTLCommandBuffer,
        uniforms: FeltUniforms,
        tile: MTLTexture?,
        slots: [SlotInstance] = [],
        slotGlyphs: [TableDecorator] = [],
        cards: [CardInstance] = [],
        pileBadges: [TableDecorator] = [],
        cardAtlas: CardTextureAtlas? = nil,
        viewportPoints: CGSize,
        canvasOrigin: SIMD2<Float> = .zero,
        contentClipPixels: MTLScissorRect? = nil,
        glass: GlassAppearance? = nil
    ) {
        if let glass { glassAppearance = glass }
        if let cardAtlas, cardAtlas.usesLiquidGlass, !cards.isEmpty {
            encodeLiquidGlass(
                into: target,
                commandBuffer: commandBuffer,
                uniforms: uniforms,
                tile: tile,
                slots: slots,
                slotGlyphs: slotGlyphs,
                cards: cards,
                pileBadges: pileBadges,
                cardAtlas: cardAtlas,
                viewportPoints: viewportPoints,
                canvasOrigin: canvasOrigin,
                contentClipPixels: contentClipPixels
            )
            return
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        // The felt covers every pixel, so the previous contents are never read.
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }

        var u = uniforms
        encoder.setRenderPipelineState(feltPipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<FeltUniforms>.stride, index: 0)
        encoder.setFragmentTexture(tile ?? emptyTexture, index: 0)
        encoder.setFragmentSamplerState(u.tileMode == FeltTileMode.tile.rawValue ? repeatSampler : clampSampler, index: 0)
        // Paper decks keep the plain metallic surface; still bind so the fragment slots are valid.
        bindMetallicReflection(encoder, uniforms: u, cards: [], canvasOrigin: canvasOrigin, liquidGlass: false)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        if let clip = clampedScissor(contentClipPixels, width: target.width, height: target.height) {
            encoder.setScissorRect(clip)
        }

        var xform = TableTransform(
            viewportSize: SIMD2(Float(viewportPoints.width), Float(viewportPoints.height)),
            canvasOrigin: canvasOrigin
        )

        if !slots.isEmpty {
            let slotBytes = MemoryLayout<SlotInstance>.stride * slots.count
            encoder.setRenderPipelineState(slotPipeline)
            if slotBytes <= 4096 {
                var list = slots
                encoder.setVertexBytes(&list, length: slotBytes, index: 0)
            } else if let buf = device.makeBuffer(bytes: slots, length: slotBytes, options: .storageModeShared) {
                encoder.setVertexBuffer(buf, offset: 0, index: 0)
            }
            encoder.setVertexBytes(&xform, length: MemoryLayout<TableTransform>.stride, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: slots.count)
        }

        let backingScale = Int(max(u.pixelsPerPoint, 1).rounded())

        // Empty-slot glyphs sit on the felt and slots, under every card.
        drawDecorators(slotGlyphs, encoder: encoder, xform: &xform, backingScale: backingScale, canvasOrigin: canvasOrigin)

        // Stationary cards first, then badges, then dragged/flying cards. Partition in one pass
        // into reusable scratch arrays and upload both ranges into one ring-buffered MTLBuffer.
        stationaryScratch.removeAll(keepingCapacity: true)
        movingScratch.removeAll(keepingCapacity: true)
        for card in cards {
            if (card.flags & CardInstance.movingPassMask) == 0 {
                stationaryScratch.append(card)
            } else {
                movingScratch.append(card)
            }
        }
        let stride = MemoryLayout<CardInstance>.stride
        let stationaryCount = stationaryScratch.count
        let movingCount = movingScratch.count
        let totalCount = stationaryCount + movingCount
        let totalBytes = totalCount * stride
        let frameBuffer: MTLBuffer? = (totalBytes > 0 && cardAtlas != nil) ? acquireCardInstanceBuffer(bytes: totalBytes) : nil
        if let frameBuffer {
            let base = frameBuffer.contents()
            if stationaryCount > 0 {
                stationaryScratch.withUnsafeBytes { raw in
                    if let src = raw.baseAddress {
                        memcpy(base, src, stationaryCount * stride)
                    }
                }
            }
            if movingCount > 0 {
                movingScratch.withUnsafeBytes { raw in
                    if let src = raw.baseAddress {
                        memcpy(base.advanced(by: stationaryCount * stride), src, movingCount * stride)
                    }
                }
            }
        }

        if let frameBuffer, stationaryCount > 0, let cardAtlas {
            drawCards(buffer: frameBuffer, offset: 0, count: stationaryCount, encoder: encoder, xform: &xform, cardAtlas: cardAtlas)
        }
        drawDecorators(pileBadges, encoder: encoder, xform: &xform, backingScale: backingScale, canvasOrigin: canvasOrigin)
        if let frameBuffer, movingCount > 0, let cardAtlas {
            drawCards(buffer: frameBuffer, offset: stationaryCount * stride, count: movingCount, encoder: encoder, xform: &xform, cardAtlas: cardAtlas)
        }

        encoder.endEncoding()
    }


    // MARK: Frisco Liquid Glass multi-pass backdrop refraction

    private func ensureGlassTextures(width: Int, height: Int) -> (scene: MTLTexture, half: MTLTexture, quarter: MTLTexture, eighth: MTLTexture, tableRT: MTLTexture)? {
        if let s = glassSceneTexture, s.width == width, s.height == height,
           let h = glassBlurHalf, let q = glassBlurQuarter, let e = glassBlurEighth,
           let t = glassTableRT {
            return (s, h, q, e, t)
        }
        func makeRT(w: Int, h: Int) -> MTLTexture? {
            let td = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: Self.pixelFormat,
                width: max(w, 1),
                height: max(h, 1),
                mipmapped: false
            )
            td.usage = [.renderTarget, .shaderRead]
            td.storageMode = .private
            return device.makeTexture(descriptor: td)
        }
        guard let s = makeRT(w: width, h: height),
              let h = makeRT(w: max(width / 2, 1), h: max(height / 2, 1)),
              let q = makeRT(w: max(width / 4, 1), h: max(height / 4, 1)),
              let e = makeRT(w: max(width / 8, 1), h: max(height / 8, 1)),
              let t = makeRT(w: max(width / 2, 1), h: max(height / 2, 1)) else {
            return nil
        }
        glassSceneTexture = s
        glassBlurHalf = h
        glassBlurQuarter = q
        glassBlurEighth = e
        glassTableRT = t
        return (s, h, q, e, t)
    }

    private func encodeKawasePass(
        pipeline: MTLRenderPipelineState,
        source: MTLTexture,
        destination: MTLTexture,
        offsetScale: Float,
        commandBuffer: MTLCommandBuffer,
        scissor: MTLScissorRect? = nil
    ) {
        let clippedScissor: MTLScissorRect?
        if let scissor {
            guard let clipped = clampedScissor(scissor, width: destination.width, height: destination.height) else {
                // Requested scissor is completely outside the target; skip the blur pass.
                return
            }
            clippedScissor = clipped
        } else {
            clippedScissor = nil
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = destination
        // Scissored passes keep the pixels outside the scissor defined, because later layers
        // and the card shader may sample them; only full passes may discard.
        pass.colorAttachments[0].loadAction = clippedScissor == nil ? .dontCare : .load
        pass.colorAttachments[0].storeAction = .store
        guard let enc = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        if let clippedScissor {
            enc.setScissorRect(clippedScissor)
        }
        var halfPixel = SIMD2<Float>(
            offsetScale / Float(max(source.width, 1)),
            offsetScale / Float(max(source.height, 1))
        )
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentTexture(source, index: 0)
        enc.setFragmentSamplerState(clampSampler, index: 0)
        enc.setFragmentBytes(&halfPixel, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }

    private func encodeBackdropBlur(
        scene: MTLTexture,
        half: MTLTexture,
        quarter: MTLTexture,
        eighth: MTLTexture,
        commandBuffer: MTLCommandBuffer,
        shallow: Bool = false,
        region: PixelBox? = nil
    ) {
        // Dual Kawase 3-level downsample + 2-level upsample -> silky wide frosted glass diffusion.
        _ = shallow
        // Per-level scissors: each coarser level is rendered over a region padded by the kernel
        // reach of the pass that reads it, so every texel a later pass samples was written.
        var sHalfOut: MTLScissorRect?
        var sQuarterDown: MTLScissorRect?
        var sEighth: MTLScissorRect?
        var sQuarterUp: MTLScissorRect?
        var sHalfIn: MTLScissorRect?
        if let region {
            // Final half output is sampled by the glass shader (bilinear) inside region.
            let quarterUp = region.expanded(by: Self.kawaseUpReach(offsetScale: 1.25, divisor: 4) + 2)
            let eighthBox = quarterUp.expanded(by: Self.kawaseUpReach(offsetScale: 1.5, divisor: 8) + 2)
            let quarterDown = eighthBox.expanded(by: 1.75 * 4 + 2)
            let halfIn = quarterDown.expanded(by: 1.5 * 2 + 2)
            sHalfOut = region.scissor(divisor: 2, width: half.width, height: half.height)
            sQuarterUp = quarterUp.scissor(divisor: 4, width: quarter.width, height: quarter.height)
            sEighth = eighthBox.scissor(divisor: 8, width: eighth.width, height: eighth.height)
            sQuarterDown = quarterDown.scissor(divisor: 4, width: quarter.width, height: quarter.height)
            sHalfIn = halfIn.scissor(divisor: 2, width: half.width, height: half.height)
        }
        encodeKawasePass(pipeline: kawaseDownPipeline, source: scene, destination: half, offsetScale: 1.0, commandBuffer: commandBuffer, scissor: sHalfIn)
        encodeKawasePass(pipeline: kawaseDownPipeline, source: half, destination: quarter, offsetScale: 1.5, commandBuffer: commandBuffer, scissor: sQuarterDown)
        encodeKawasePass(pipeline: kawaseDownPipeline, source: quarter, destination: eighth, offsetScale: 1.75, commandBuffer: commandBuffer, scissor: sEighth)
        encodeKawasePass(pipeline: kawaseUpPipeline, source: eighth, destination: quarter, offsetScale: 1.5, commandBuffer: commandBuffer, scissor: sQuarterUp)
        encodeKawasePass(pipeline: kawaseUpPipeline, source: quarter, destination: half, offsetScale: 1.25, commandBuffer: commandBuffer, scissor: sHalfOut)
    }


    /// Axis-aligned rectangle in full-resolution scene pixels.
    struct PixelBox {
        var minX: Float
        var minY: Float
        var maxX: Float
        var maxY: Float

        func expanded(by pad: Float) -> PixelBox {
            PixelBox(minX: minX - pad, minY: minY - pad, maxX: maxX + pad, maxY: maxY + pad)
        }

        func union(_ other: PixelBox) -> PixelBox {
            PixelBox(minX: min(minX, other.minX), minY: min(minY, other.minY), maxX: max(maxX, other.maxX), maxY: max(maxY, other.maxY))
        }

        /// Converts to a scissor on a mip level whose texels span divisor full pixels.
        func scissor(divisor: Int, width: Int, height: Int) -> MTLScissorRect {
            let d = Float(divisor)
            let x0 = max(0, min(width, Int((minX / d).rounded(.down)) - 1))
            let y0 = max(0, min(height, Int((minY / d).rounded(.down)) - 1))
            let x1 = max(0, min(width, Int((maxX / d).rounded(.up)) + 1))
            let y1 = max(0, min(height, Int((maxY / d).rounded(.up)) + 1))
            return MTLScissorRect(x: x0, y: y0, width: max(0, x1 - x0), height: max(0, y1 - y0))
        }
    }

    /// Full-pixel reach of a Kawase upsample kernel: it samples up to 2 source texels away,
    /// and one source texel spans divisor full pixels.
    static func kawaseUpReach(offsetScale: Float, divisor: Float) -> Float {
        2 * offsetScale * divisor
    }

    /// Pixel bounds of one depth layer's cards, padded by the glass shader's furthest backdrop
    /// sample (refraction, rim lensing, inward bias and the 4-tap scatter, all in viewport UV)
    /// plus a contact-shadow margin and bilinear slack.
    static func layerRegion(
        _ cards: [CardInstance],
        canvasOrigin: SIMD2<Float>,
        pixelsPerPoint: Float,
        width: Int,
        height: Int
    ) -> PixelBox? {
        guard !cards.isEmpty else { return nil }
        var box = PixelBox(minX: .greatestFiniteMagnitude, minY: .greatestFiniteMagnitude, maxX: -.greatestFiniteMagnitude, maxY: -.greatestFiniteMagnitude)
        for card in cards {
            let hx = card.size.x * 0.5 * max(card.scaleX, 0.05)
            let hy = card.size.y * 0.5 * max(card.scaleY, 0.05)
            let c = abs(cos(card.rotationZ))
            let sn = abs(sin(card.rotationZ))
            let ex = (hx * c + hy * sn + 6) * pixelsPerPoint
            let ey = (hx * sn + hy * c + 6) * pixelsPerPoint
            let cx = (card.center.x + canvasOrigin.x) * pixelsPerPoint
            let cy = (card.center.y + canvasOrigin.y) * pixelsPerPoint
            box = box.union(PixelBox(minX: cx - ex, minY: cy - ey, maxX: cx + ex, maxY: cy + ey))
        }
        // Worst-case backdrop UV offset of liquidGlassCardFragment (< 0.075 of the viewport).
        let pad = 0.08 * Float(max(width, height)) + 12
        return box.expanded(by: pad)
    }

    /// Groups cards into non-overlapping depth layers while strictly preserving painter's-algorithm
    /// overlap order, so each card in a cascade refracts the actual card rendered underneath it.
    static func partitionDepthLayers(_ cards: [CardInstance], maxLayers: Int = 32) -> [[CardInstance]] {
        guard !cards.isEmpty else { return [] }
        struct Box {
            var minX: Float
            var maxX: Float
            var minY: Float
            var maxY: Float
            func overlaps(_ other: Box) -> Bool {
                minX < other.maxX && maxX > other.minX && minY < other.maxY && maxY > other.minY
            }
        }
        var layers: [[CardInstance]] = []
        var layerBoxes: [[Box]] = []
        for card in cards {
            let hx = card.size.x * 0.5 * max(card.scaleX, 0.05) + 4.0
            let hy = card.size.y * 0.5 * max(card.scaleY, 0.05) + 4.0
            let box = Box(minX: card.center.x - hx, maxX: card.center.x + hx, minY: card.center.y - hy, maxY: card.center.y + hy)
            var targetLayer = 0
            for (li, boxes) in layerBoxes.enumerated() {
                if boxes.contains(where: { $0.overlaps(box) }) {
                    targetLayer = li + 1
                }
            }
            if targetLayer >= maxLayers {
                targetLayer = maxLayers - 1
            }
            while layers.count <= targetLayer {
                layers.append([])
                layerBoxes.append([])
            }
            layers[targetLayer].append(card)
            layerBoxes[targetLayer].append(box)
        }
        return layers
    }


    private func makeCacheTexture(width: Int, height: Int) -> MTLTexture? {
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.pixelFormat, width: max(width, 1), height: max(height, 1), mipmapped: false)
        td.usage = [.renderTarget, .shaderRead]
        td.storageMode = .private
        return device.makeTexture(descriptor: td)
    }

    private func copyTexture(_ source: MTLTexture, to destination: MTLTexture, commandBuffer: MTLCommandBuffer) {
        guard source.width == destination.width, source.height == destination.height,
              let blit = commandBuffer.makeBlitCommandEncoder() else { return }
        blit.copy(from: source, sourceSlice: 0, sourceLevel: 0,
                  sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: source.width, height: source.height, depth: 1),
                  to: destination, destinationSlice: 0, destinationLevel: 0,
                  destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
        blit.endEncoding()
    }

    private func encodeLiquidGlass(
        into target: MTLTexture,
        commandBuffer: MTLCommandBuffer,
        uniforms: FeltUniforms,
        tile: MTLTexture?,
        slots: [SlotInstance],
        slotGlyphs: [TableDecorator],
        cards: [CardInstance],
        pileBadges: [TableDecorator],
        cardAtlas: CardTextureAtlas,
        viewportPoints: CGSize,
        canvasOrigin: SIMD2<Float>,
        contentClipPixels: MTLScissorRect?
    ) {
        guard let tex = ensureGlassTextures(width: target.width, height: target.height) else { return }
        let scissor = clampedScissor(contentClipPixels, width: target.width, height: target.height)
        var xform = TableTransform(
            viewportSize: SIMD2(Float(viewportPoints.width), Float(viewportPoints.height)),
            canvasOrigin: canvasOrigin
        )
        let backingScale = Int(max(uniforms.pixelsPerPoint, 1).rounded())
        var viewportPixels = SIMD2<Float>(Float(target.width), Float(target.height))

        // Pass 0: Felt + empty slots + slot glyphs into glassSceneTexture.
        do {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = tex.scene
            pass.colorAttachments[0].loadAction = .dontCare
            pass.colorAttachments[0].storeAction = .store
            guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            var u = uniforms
            encoder.setRenderPipelineState(feltPipeline)
            encoder.setFragmentBytes(&u, length: MemoryLayout<FeltUniforms>.stride, index: 0)
            encoder.setFragmentTexture(tile ?? emptyTexture, index: 0)
            encoder.setFragmentSamplerState(u.tileMode == FeltTileMode.tile.rawValue ? repeatSampler : clampSampler, index: 0)
            // Satin card sheen on metallic collections, from this frame's card positions
            // (motion engine output), so it follows drags and flights exactly.
            bindMetallicReflection(encoder, uniforms: u, cards: cards, canvasOrigin: canvasOrigin, liquidGlass: true)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

            if let scissor { encoder.setScissorRect(scissor) }
            if !slots.isEmpty {
                let slotBytes = MemoryLayout<SlotInstance>.stride * slots.count
                encoder.setRenderPipelineState(slotPipeline)
                if slotBytes <= 4096 {
                    var list = slots
                    encoder.setVertexBytes(&list, length: slotBytes, index: 0)
                } else if let buf = device.makeBuffer(bytes: slots, length: slotBytes, options: .storageModeShared) {
                    encoder.setVertexBuffer(buf, offset: 0, index: 0)
                }
                encoder.setVertexBytes(&xform, length: MemoryLayout<TableTransform>.stride, index: 1)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: slots.count)
            }
            drawDecorators(slotGlyphs, encoder: encoder, xform: &xform, backingScale: backingScale, canvasOrigin: canvasOrigin)
            encoder.endEncoding()
        }

        // Partition stationary and moving cards, and encode multi-card stack thickness
        // into CardInstance.borderAlpha (unused by Liquid Glass) so thick stacks (Waste,
        // Stock, Foundations) compound into luminous milky glass without green felt bleed.
        stationaryScratch.removeAll(keepingCapacity: true)
        movingScratch.removeAll(keepingCapacity: true)
        var edgeCenters: [(center: SIMD2<Float>, count: Float)] = []
        for card in cards where (card.flags & CardInstance.flagStackEdge) != 0 {
            edgeCenters.append((card.center, card.motionPad))
        }
        for var card in cards {
            if (card.flags & CardInstance.flagMoving) == 0 {
                // Landed cascade children drawn in the moving pass keep their resting look.
                if (card.flags & CardInstance.flagDrawWithMoving) != 0 {
                    movingScratch.append(card)
                    continue
                }
                if (card.flags & CardInstance.flagStackEdge) == 0 {
                    var edgeHits = 0
                    var restingCards = 0
                    for ec in edgeCenters {
                        if abs(ec.center.x - card.center.x) < 12.0 && abs(ec.center.y - card.center.y) < 12.0 {
                            edgeHits += 1
                            restingCards = max(restingCards, Int(ec.count.rounded()))
                        }
                    }
                    if edgeHits > 0 && restingCards == 0 { restingCards = edgeHits + 1 }
                    // Real resting card count of the pile (1...31) in flag bits 8...12, read by the
                    // ray tracing so stacked piles accumulate light smoothly with depth.
                    card.flags = (card.flags & ~CardInstance.stackCountMask) | ((UInt32(min(max(restingCards, 1), 31)) & 31) << 8)
                    // Gentle progression: a 2-card face-up stack (1 edge slice) stays almost as
                    // clear as a single card; only very deep stacks thicken toward ~0.53 milk.
                    card.borderAlpha = min(Float(edgeHits) / 5.0, 1.0)
                }
                stationaryScratch.append(card)
            } else {
                // Smoothly blend borderAlpha (frosted stack thickness & resting height) as a card
                // settles onto a multi-card pile in BOTH Ray Tracing and non-RT modes. This keeps
                // the landing card Z strictly above the cover card beneath it (preventing a
                // 1-frame shadow/milk snap on the waste pile) while still keeping stackCount = 1
                // in Ray Tracing mode so there is zero artificial stackCount light boost.
                let elev = min(max(card.elevation, 0), 1)
                var edgeHits = 0
                var restingCards = 1
                if elev < 0.45 {
                    let settleBlend = 1.0 - elev / 0.45
                    for ec in edgeCenters {
                        if abs(ec.center.x - card.center.x) < 18.0 && abs(ec.center.y - card.center.y) < 18.0 {
                            edgeHits += 1
                            restingCards = max(restingCards, Int(ec.count.rounded()))
                        }
                    }
                    if edgeHits > 0 && restingCards <= 1 { restingCards = edgeHits + 1 }
                    card.borderAlpha = min(Float(edgeHits) / 5.0, 1.0) * settleBlend
                    // Converge to the destination pile's resting count as the card settles, in
                    // Ray Tracing too, so the pile's accumulated light does not jump on landing.
                    let blendedCount = max(1, Int((1.0 + Float(restingCards - 1) * settleBlend).rounded()))
                    card.flags = (card.flags & ~CardInstance.stackCountMask) | ((UInt32(min(blendedCount, 31)) & 31) << 8)
                } else {
                    card.borderAlpha = 0
                    card.flags = (card.flags & ~CardInstance.stackCountMask) | (1 << 8)
                }
                movingScratch.append(card)
            }
        }

        // Ray tracing resources for this frame (Frisco only, when enabled and supported).
        // Built after the stack factors land in borderAlpha so thick stacks sit higher.
        prepareGlassFrame(
            stationary: stationaryScratch,
            moving: movingScratch,
            viewportPoints: viewportPoints,
            canvasOrigin: canvasOrigin,
            pixelsPerPoint: uniforms.pixelsPerPoint,
            commandBuffer: commandBuffer
        )


        // Pass 0b (after this frame's TLAS and uniforms are built, so the felt traces the
        // current cards in the current canvas coordinates, never the previous frame's): ray-traced felt shadows, ambient occlusion and caustics.
        // v5: the felt ray tracing (soft shadows + wide radial glow, purely low-frequency) renders at
        // half resolution into tex.tableRT, then is upsampled with hardware bilinear filtering and
        // premultiplied-blended onto the full-Retina scene. Cards and typography stay native Retina.
        if frameRayTracingActive, let tableRayTracePipeline,
           let tlas = rayTracingScene?.currentTLAS, let info = rayTracingScene?.currentInfo {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = tex.tableRT
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            pass.colorAttachments[0].storeAction = .store
            if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) {
                var halfUniforms = frameGlassUniforms
                halfUniforms.pixelsPerPoint = Float(tex.tableRT.width) / Float(max(viewportPoints.width, 1))
                if let scissor {
                    let sx = scissor.x / 2
                    let sy = scissor.y / 2
                    let sw = min(tex.tableRT.width - sx, (scissor.width + 1) / 2 + 1)
                    let sh = min(tex.tableRT.height - sy, (scissor.height + 1) / 2 + 1)
                    if let halfScissor = clampedScissor(MTLScissorRect(x: sx, y: sy, width: sw, height: sh), width: tex.tableRT.width, height: tex.tableRT.height) {
                        encoder.setScissorRect(halfScissor)
                    }
                }
                encoder.setRenderPipelineState(tableRayTracePipeline)
                encoder.setFragmentBytes(&halfUniforms, length: MemoryLayout<GlassUniforms>.stride, index: 0)
                encoder.setFragmentAccelerationStructure(tlas, bufferIndex: 1)
                encoder.setFragmentBuffer(info, offset: 0, index: 2)
                encoder.useResource(tlas, usage: .read, stages: .fragment)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                encoder.endEncoding()
            }
            let composite = MTLRenderPassDescriptor()
            composite.colorAttachments[0].texture = tex.scene
            composite.colorAttachments[0].loadAction = .load
            composite.colorAttachments[0].storeAction = .store
            if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: composite) {
                if let scissor { encoder.setScissorRect(scissor) }
                encoder.setRenderPipelineState(copyBlendPipeline)
                encoder.setFragmentTexture(tex.tableRT, index: 0)
                encoder.setFragmentSamplerState(clampSampler, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                encoder.endEncoding()
            }
        }


        // Non-RT stationary board cache. Without ray tracing the stationary board does not
        // depend on the moving cards, so while cards are dragged or fly and nothing stationary
        // changed, reuse the previously composed board and its blur. The time-driven shimmer
        // keeps animating because the cache is refreshed at least every 1/30 s. Ray tracing
        // mode always redraws, since moving cards cast live light and shadows on the board.
        // Metallic collections with the satin card sheen: the felt depends on the moving cards
        // too, so the stationary board cache (which ignores moving cards) must not be reused.
        let metallicSheen = uniforms.patternKind != 0 && cardAtlas.usesLiquidGlass
        let cacheEligible = !frameRayTracingActive && !metallicSheen
        var cacheKey: StationaryCacheKey?
        var reuseStationary = false
        if cacheEligible {
            let key = StationaryCacheKey(
                stationary: stationaryScratch, slots: slots, slotGlyphs: slotGlyphs, pileBadges: pileBadges,
                uniforms: uniforms, tile: tile.map { ObjectIdentifier($0) }, atlas: ObjectIdentifier(cardAtlas.texture),
                appearance: glassAppearance, width: target.width, height: target.height, canvasOrigin: canvasOrigin,
                clip: scissor.map { [$0.x, $0.y, $0.width, $0.height] } ?? []
            )
            cacheKey = key
            let now = CACurrentMediaTime()
            if !movingScratch.isEmpty, stationaryCacheKey == key,
               let cachedScene = stationaryCacheScene, cachedScene.width == tex.scene.width, cachedScene.height == tex.scene.height,
               abs(now - stationaryCacheTime) < 1.0 / 30.0 {
                reuseStationary = true
            }
        } else {
            stationaryCacheKey = nil
            stationaryCacheScene = nil
            stationaryCacheBlur = nil
            stationaryCacheBlurValid = false
        }

        // Always preserve full depth layers for both stationary and moving cards so every card
        // in a resting OR dragged cascade refracts the actual card beneath it live on every frame,
        // with zero post-drop transparency snap or settle delay.
        let layers = reuseStationary ? [] : Self.partitionDepthLayers(stationaryScratch)
        // During large cascades (e.g. Spider's 104-card victory cascade + ghost trail stamps),
        // collapse moving cards so we do 1 backdrop blur instead of up to 32 full-screen Kawase
        // blur passes per frame, and draw fading trail ghosts with the lightweight cardPipeline.
        let isLargeCascade = movingScratch.count > 16 || movingScratch.contains(where: { $0.opacity < 0.999 })
        let cascadeGhosts: [CardInstance] = isLargeCascade ? movingScratch.filter { $0.opacity < 0.999 } : []
        let movingLayers: [[CardInstance]] = if isLargeCascade {
            {
                let opaque = movingScratch.filter { $0.opacity >= 0.999 }
                return opaque.isEmpty ? [] : [opaque]
            }()
        } else {
            Self.partitionDepthLayers(movingScratch)
        }
        let stride = MemoryLayout<CardInstance>.stride
        let totalCount = stationaryScratch.count + movingScratch.count
        guard let frameBuffer = acquireCardInstanceBuffer(bytes: totalCount * stride) else { return }
        let base = frameBuffer.contents()
        var layerRanges: [(offset: Int, count: Int)] = []
        var cursor = 0
        for layer in layers {
            let bytes = layer.count * stride
            layer.withUnsafeBytes { raw in
                if let src = raw.baseAddress {
                    memcpy(base.advanced(by: cursor), src, bytes)
                }
            }
            layerRanges.append((offset: cursor, count: layer.count))
            cursor += bytes
        }
        var ghostRange: (offset: Int, count: Int)? = nil
        if !cascadeGhosts.isEmpty {
            let bytes = cascadeGhosts.count * stride
            cascadeGhosts.withUnsafeBytes { raw in
                if let src = raw.baseAddress {
                    memcpy(base.advanced(by: cursor), src, bytes)
                }
            }
            ghostRange = (offset: cursor, count: cascadeGhosts.count)
            cursor += bytes
        }
        var movingLayerRanges: [(offset: Int, count: Int)] = []
        for layer in movingLayers {
            let bytes = layer.count * stride
            layer.withUnsafeBytes { raw in
                if let src = raw.baseAddress {
                    memcpy(base.advanced(by: cursor), src, bytes)
                }
            }
            movingLayerRanges.append((offset: cursor, count: layer.count))
            cursor += bytes
        }

        if reuseStationary, let cachedScene = stationaryCacheScene {
            stationaryCacheHits += 1
            copyTexture(cachedScene, to: tex.scene, commandBuffer: commandBuffer)
        }

        // Render each stationary depth layer over a freshly blurred live backdrop.
        for (layerIndex, range) in layerRanges.enumerated() where range.count > 0 {
            let region = Self.layerRegion(layers[layerIndex], canvasOrigin: canvasOrigin, pixelsPerPoint: uniforms.pixelsPerPoint, width: target.width, height: target.height)
            encodeBackdropBlur(scene: tex.scene, half: tex.half, quarter: tex.quarter, eighth: tex.eighth, commandBuffer: commandBuffer, region: region)
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = tex.scene
            pass.colorAttachments[0].loadAction = .load
            pass.colorAttachments[0].storeAction = .store
            guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            if let scissor { encoder.setScissorRect(scissor) }
            encoder.setRenderPipelineState(liquidGlassCardPipeline)
            encoder.setVertexBuffer(frameBuffer, offset: range.offset, index: 0)
            encoder.setVertexBytes(&xform, length: MemoryLayout<TableTransform>.stride, index: 1)
            encoder.setFragmentTexture(cardAtlas.texture, index: 0)
            encoder.setFragmentTexture(tex.half, index: 1)
            encoder.setFragmentSamplerState(cardSampler, index: 0)
            encoder.setFragmentSamplerState(clampSampler, index: 1)
            encoder.setFragmentBytes(&viewportPixels, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            bindGlassRayTracing(encoder)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: range.count)
            encoder.endEncoding()
        }

        // Pile count badges over stationary cards.
        if !pileBadges.isEmpty && !reuseStationary {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = tex.scene
            pass.colorAttachments[0].loadAction = .load
            pass.colorAttachments[0].storeAction = .store
            if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) {
                if let scissor { encoder.setScissorRect(scissor) }
                drawDecorators(pileBadges, encoder: encoder, xform: &xform, backingScale: backingScale, canvasOrigin: canvasOrigin)
                encoder.endEncoding()
            }
        }

        // Store the composed stationary board for the next moving frame (non-RT only).
        if cacheEligible, let cacheKey, !reuseStationary {
            if stationaryCacheScene == nil || stationaryCacheScene!.width != tex.scene.width || stationaryCacheScene!.height != tex.scene.height {
                stationaryCacheScene = makeCacheTexture(width: tex.scene.width, height: tex.scene.height)
                stationaryCacheBlur = makeCacheTexture(width: tex.half.width, height: tex.half.height)
                stationaryCacheBlurValid = false
            }
            if let cachedScene = stationaryCacheScene {
                copyTexture(tex.scene, to: cachedScene, commandBuffer: commandBuffer)
                stationaryCacheKey = cacheKey
                stationaryCacheTime = CACurrentMediaTime()
                stationaryCacheBlurValid = false
            } else {
                stationaryCacheKey = nil
            }
        } else if cacheEligible && movingScratch.isEmpty {
            stationaryCacheKey = nil
        }

        // Draw fading victory-cascade ghost stamps first with the lightweight cardPipeline
        // (no extra Kawase blurs or per-ghost ray tracing).
        if let ghostRange, ghostRange.count > 0 {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = tex.scene
            pass.colorAttachments[0].loadAction = .load
            pass.colorAttachments[0].storeAction = .store
            if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) {
                if let scissor { encoder.setScissorRect(scissor) }
                drawCards(buffer: frameBuffer, offset: ghostRange.offset, count: ghostRange.count, encoder: encoder, xform: &xform, cardAtlas: cardAtlas)
                encoder.endEncoding()
            }
        }

        // Moving (dragged / flying) cards refract both the stationary board AND any lower cards
        // in the same dragged cascade live on every frame (scissored per depth layer for speed).
        for (layerIndex, range) in movingLayerRanges.enumerated() where range.count > 0 {
            if layerIndex == 0 {
                let reuseBlur = reuseStationary && stationaryCacheBlurValid && stationaryCacheBlur != nil
                if reuseBlur, let cachedBlur = stationaryCacheBlur {
                    copyTexture(cachedBlur, to: tex.half, commandBuffer: commandBuffer)
                } else {
                    // A blur that will be cached must be complete everywhere, because the moving
                    // cards can travel anywhere on later frames; otherwise scissor to this layer's region.
                    let willCache = cacheEligible && stationaryCacheKey != nil && stationaryCacheBlur != nil
                    let region = willCache ? nil : Self.layerRegion(movingLayers[0], canvasOrigin: canvasOrigin, pixelsPerPoint: uniforms.pixelsPerPoint, width: target.width, height: target.height)
                    encodeBackdropBlur(scene: tex.scene, half: tex.half, quarter: tex.quarter, eighth: tex.eighth, commandBuffer: commandBuffer, region: region)
                    if cacheEligible, stationaryCacheKey != nil, let cachedBlur = stationaryCacheBlur,
                       cachedBlur.width == tex.half.width, cachedBlur.height == tex.half.height {
                        copyTexture(tex.half, to: cachedBlur, commandBuffer: commandBuffer)
                        stationaryCacheBlurValid = true
                    }
                }
            } else {
                let region = Self.layerRegion(movingLayers[layerIndex], canvasOrigin: canvasOrigin, pixelsPerPoint: uniforms.pixelsPerPoint, width: target.width, height: target.height)
                encodeBackdropBlur(scene: tex.scene, half: tex.half, quarter: tex.quarter, eighth: tex.eighth, commandBuffer: commandBuffer, region: region)
            }
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = tex.scene
            pass.colorAttachments[0].loadAction = .load
            pass.colorAttachments[0].storeAction = .store
            if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) {
                if let scissor { encoder.setScissorRect(scissor) }
                encoder.setRenderPipelineState(liquidGlassCardPipeline)
                encoder.setVertexBuffer(frameBuffer, offset: range.offset, index: 0)
                encoder.setVertexBytes(&xform, length: MemoryLayout<TableTransform>.stride, index: 1)
                encoder.setFragmentTexture(cardAtlas.texture, index: 0)
                encoder.setFragmentTexture(tex.half, index: 1)
                encoder.setFragmentSamplerState(cardSampler, index: 0)
                encoder.setFragmentSamplerState(clampSampler, index: 1)
                encoder.setFragmentBytes(&viewportPixels, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
                bindGlassRayTracing(encoder)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: range.count)
                encoder.endEncoding()
            }
        }

        // Final fullscreen copy from glassSceneTexture into target drawable (compatible with framebufferOnly = true).
        let copyPass = MTLRenderPassDescriptor()
        copyPass.colorAttachments[0].texture = target
        copyPass.colorAttachments[0].loadAction = .dontCare
        copyPass.colorAttachments[0].storeAction = .store
        if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: copyPass) {
            encoder.setRenderPipelineState(copyPipeline)
            encoder.setFragmentTexture(tex.scene, index: 0)
            encoder.setFragmentSamplerState(clampSampler, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
    }

    private func prepareGlassFrame(
        stationary: [CardInstance],
        moving: [CardInstance],
        viewportPoints: CGSize,
        canvasOrigin: SIMD2<Float>,
        pixelsPerPoint: Float,
        commandBuffer: MTLCommandBuffer
    ) {
        var u = GlassUniforms(
            glowCore: glassAppearance.glowCoreLinear,
            rayTracing: 0,
            glowHighlight: glassAppearance.glowHighlightLinear,
            pixelsPerPoint: Float(max(pixelsPerPoint, 1)),
            canvasOrigin: canvasOrigin,
            viewportPoints: SIMD2(Float(viewportPoints.width), Float(viewportPoints.height)),
            time: Float((CACurrentMediaTime() - rayTracingStart).truncatingRemainder(dividingBy: 3600.0)),
            instanceCount: 0,
            foregroundOnTop: glassAppearance.stainedGlass ? 2 : (glassAppearance.foregroundOnTop ? 1 : 0)
        )
        frameRayTracingActive = false
        if glassAppearance.rayTracing, let rayTracingScene, tableRayTracePipeline != nil {
            let scale = stationary.first?.cardScale ?? moving.first?.cardScale ?? 1
            if rayTracingScene.update(stationary: stationary, moving: moving, cardScale: scale, viewportPoints: viewportPoints, commandBuffer: commandBuffer) {
                frameRayTracingActive = true
                u.rayTracing = 1
                u.instanceCount = Float(rayTracingScene.totalInfoCount)
                u.maxCardZ = rayTracingScene.maxCardZ
                u.movingInfoRange = SIMD2(Float(rayTracingScene.movingInfoStart), Float(rayTracingScene.movingInfoEnd))
                u.rtShadowBounds = rayTracingScene.shadowBounds
            }
        }
        frameGlassUniforms = u
    }

    /// Binds the metallic satin card reflection inputs for a felt draw. Only procedural metallic
    /// collections (patternKind != 0) with at least one glass-deck card receive a non-zero
    /// strength; every other table gets strength 0 and renders exactly as before.
    private func bindMetallicReflection(
        _ encoder: MTLRenderCommandEncoder,
        uniforms: FeltUniforms,
        cards: [CardInstance],
        canvasOrigin: SIMD2<Float>,
        liquidGlass: Bool
    ) {
        reflectionCards.removeAll(keepingCapacity: true)
        let active = uniforms.patternKind != 0 && liquidGlass
        if active {
            for card in cards {
                if reflectionCards.count >= MetallicReflectionUniforms.maxCards { break }
                if card.opacity < 0.02 { continue }
                if (card.flags & (CardInstance.flagStackEdge | CardInstance.flagUnderStackFace)) != 0 { continue }
                reflectionCards.append(card)
            }
        }
        let glow = glassAppearance.glowCoreLinear
        var r = MetallicReflectionUniforms()
        r.tint = SIMD4<Float>(glow.x, glow.y, glow.z, reflectionCards.isEmpty ? 0 : MetallicReflectionUniforms.strength)
        r.canvasOrigin = canvasOrigin
        r.cardCount = UInt32(reflectionCards.count)
        encoder.setFragmentBytes(&r, length: MemoryLayout<MetallicReflectionUniforms>.stride, index: 1)

        guard !reflectionCards.isEmpty else {
            encoder.setFragmentBuffer(dummyRTBuffer, offset: 0, index: 2)
            return
        }
        let bytes = MemoryLayout<CardInstance>.stride * reflectionCards.count
        if bytes <= 4096 {
            reflectionCards.withUnsafeBytes { raw in
                encoder.setFragmentBytes(raw.baseAddress!, length: bytes, index: 2)
            }
            return
        }
        if reflectionCardBuffer == nil || reflectionCardBuffer!.length < bytes {
            reflectionCardBuffer = device.makeBuffer(length: max(bytes, 16_384), options: .storageModeShared)
        }
        if let buf = reflectionCardBuffer {
            reflectionCards.withUnsafeBytes { raw in
                buf.contents().copyMemory(from: raw.baseAddress!, byteCount: bytes)
            }
            encoder.setFragmentBuffer(buf, offset: 0, index: 2)
        } else {
            encoder.setFragmentBuffer(dummyRTBuffer, offset: 0, index: 2)
        }
    }

    /// Binds glass uniforms and, when active, the TLAS. Dummy buffers keep every slot bound otherwise.
    private func bindGlassRayTracing(_ encoder: MTLRenderCommandEncoder) {
        encoder.setFragmentBytes(&frameGlassUniforms, length: MemoryLayout<GlassUniforms>.stride, index: 1)
        var selfIndex: UInt32 = 0xFFFF_FFFF
        if frameRayTracingActive, let tlas = rayTracingScene?.currentTLAS, let info = rayTracingScene?.currentInfo {
            encoder.setFragmentAccelerationStructure(tlas, bufferIndex: 2)
            encoder.setFragmentBuffer(info, offset: 0, index: 3)
            encoder.useResource(tlas, usage: .read, stages: .fragment)
        } else {
            encoder.setFragmentBuffer(dummyRTBuffer, offset: 0, index: 2)
            encoder.setFragmentBuffer(dummyRTBuffer, offset: 0, index: 3)
        }
        encoder.setFragmentBytes(&selfIndex, length: MemoryLayout<UInt32>.stride, index: 4)
    }

    private func acquireCardInstanceBuffer(bytes: Int) -> MTLBuffer? {
        let slot = cardBufferSlot
        cardBufferSlot = (cardBufferSlot + 1) % cardInstanceBuffers.count
        if let existing = cardInstanceBuffers[slot], existing.length >= bytes {
            return existing
        }
        // Round up to at least 16 KB (enough for >140 cards) so growth happens at most once.
        let capacity = max(16_384, ((bytes + 4095) / 4096) * 4096)
        guard let created = device.makeBuffer(length: capacity, options: .storageModeShared) else {
            return nil
        }
        cardInstanceBuffers[slot] = created
        cardInstanceBufferAllocations += 1
        return created
    }

    private func drawCards(
        buffer: MTLBuffer,
        offset: Int,
        count: Int,
        encoder: MTLRenderCommandEncoder,
        xform: inout TableTransform,
        cardAtlas: CardTextureAtlas
    ) {
        encoder.setRenderPipelineState(cardPipeline)
        encoder.setVertexBuffer(buffer, offset: offset, index: 0)
        encoder.setVertexBytes(&xform, length: MemoryLayout<TableTransform>.stride, index: 1)
        encoder.setFragmentTexture(cardAtlas.texture, index: 0)
        encoder.setFragmentSamplerState(cardSampler, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
    }

    private func drawDecorators(
        _ decorators: [TableDecorator],
        encoder: MTLRenderCommandEncoder,
        xform: inout TableTransform,
        backingScale: Int,
        canvasOrigin: SIMD2<Float>
    ) {
        guard let packed = decoratorAtlas.pack(decorators, backingScale: backingScale, canvasOrigin: canvasOrigin) else { return }
        let bytes = MemoryLayout<DecoratorInstance>.stride * packed.instances.count
        encoder.setRenderPipelineState(decoratorPipeline)
        if bytes <= 4096 {
            var list = packed.instances
            encoder.setVertexBytes(&list, length: bytes, index: 0)
        } else if let buf = device.makeBuffer(bytes: packed.instances, length: bytes, options: .storageModeShared) {
            encoder.setVertexBuffer(buf, offset: 0, index: 0)
        }
        encoder.setVertexBytes(&xform, length: MemoryLayout<TableTransform>.stride, index: 1)
        encoder.setFragmentTexture(packed.texture, index: 0)
        encoder.setFragmentSamplerState(clampSampler, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: packed.instances.count)
    }

    private func clampedScissor(_ rect: MTLScissorRect?, width: Int, height: Int) -> MTLScissorRect? {
        guard let rect, width > 0, height > 0 else { return nil }
        guard rect.x < width, rect.y < height, rect.width > 0, rect.height > 0 else { return nil }
        let x = max(rect.x, 0)
        let y = max(rect.y, 0)
        let w = min(rect.width, width - x)
        let h = min(rect.height, height - y)
        guard w > 0, h > 0 else { return nil }
        return MTLScissorRect(x: x, y: y, width: w, height: h)
    }

    /// Offscreen render used by tests and software snapshots. Returns BGRA8 bytes, sRGB-encoded.
    func renderOffscreen(
        uniforms: FeltUniforms,
        tile: MTLTexture?,
        slots: [SlotInstance] = [],
        slotGlyphs: [TableDecorator] = [],
        cards: [CardInstance] = [],
        pileBadges: [TableDecorator] = [],
        cardAtlas: CardTextureAtlas? = nil,
        canvasOrigin: SIMD2<Float> = .zero,
        contentClipPixels: MTLScissorRect? = nil,
        pixelWidth: Int,
        pixelHeight: Int,
        glass: GlassAppearance? = nil
    ) -> [UInt8]? {
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.pixelFormat, width: pixelWidth, height: pixelHeight, mipmapped: false)
        td.usage = [.renderTarget, .shaderRead]
        td.storageMode = .shared
        guard let target = device.makeTexture(descriptor: td),
              let buffer = commandQueue.makeCommandBuffer() else { return nil }
        let points = CGSize(
            width: CGFloat(pixelWidth) / CGFloat(max(uniforms.pixelsPerPoint, 1)),
            height: CGFloat(pixelHeight) / CGFloat(max(uniforms.pixelsPerPoint, 1))
        )
        encode(
            into: target,
            commandBuffer: buffer,
            uniforms: uniforms,
            tile: tile,
            slots: slots,
            slotGlyphs: slotGlyphs,
            cards: cards,
            pileBadges: pileBadges,
            cardAtlas: cardAtlas,
            viewportPoints: points,
            canvasOrigin: canvasOrigin,
            contentClipPixels: contentClipPixels,
            glass: glass
        )
        buffer.commit()
        buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: pixelWidth * pixelHeight * 4)
        bytes.withUnsafeMutableBytes { raw in
            target.getBytes(raw.baseAddress!, bytesPerRow: pixelWidth * 4, from: MTLRegionMake2D(0, 0, pixelWidth, pixelHeight), mipmapLevel: 0)
        }
        return bytes
    }

    /// Offscreen render returning both BGRA8 pixels and Metal GPU execution time in milliseconds.
    func renderOffscreenTimed(
        uniforms: FeltUniforms,
        tile: MTLTexture?,
        slots: [SlotInstance] = [],
        slotGlyphs: [TableDecorator] = [],
        cards: [CardInstance] = [],
        pileBadges: [TableDecorator] = [],
        cardAtlas: CardTextureAtlas? = nil,
        canvasOrigin: SIMD2<Float> = .zero,
        contentClipPixels: MTLScissorRect? = nil,
        pixelWidth: Int,
        pixelHeight: Int,
        glass: GlassAppearance? = nil,
        readPixels: Bool = true
    ) -> (bytes: [UInt8], gpuMs: Double)? {
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.pixelFormat, width: pixelWidth, height: pixelHeight, mipmapped: false)
        td.usage = [.renderTarget, .shaderRead]
        td.storageMode = .shared
        guard let target = device.makeTexture(descriptor: td),
              let buffer = commandQueue.makeCommandBuffer() else { return nil }
        let points = CGSize(
            width: CGFloat(pixelWidth) / CGFloat(max(uniforms.pixelsPerPoint, 1)),
            height: CGFloat(pixelHeight) / CGFloat(max(uniforms.pixelsPerPoint, 1))
        )
        encode(
            into: target,
            commandBuffer: buffer,
            uniforms: uniforms,
            tile: tile,
            slots: slots,
            slotGlyphs: slotGlyphs,
            cards: cards,
            pileBadges: pileBadges,
            cardAtlas: cardAtlas,
            viewportPoints: points,
            canvasOrigin: canvasOrigin,
            contentClipPixels: contentClipPixels,
            glass: glass
        )
        buffer.commit()
        buffer.waitUntilCompleted()
        let gpuMs = max(0, (buffer.gpuEndTime - buffer.gpuStartTime) * 1000.0)
        var bytes: [UInt8] = []
        if readPixels {
            bytes = [UInt8](repeating: 0, count: pixelWidth * pixelHeight * 4)
            bytes.withUnsafeMutableBytes { raw in
                target.getBytes(raw.baseAddress!, bytesPerRow: pixelWidth * 4, from: MTLRegionMake2D(0, 0, pixelWidth, pixelHeight), mipmapLevel: 0)
            }
        }
        return (bytes, gpuMs)
    }

    /// Renders an offscreen Metal frame into a CGImage for AppKit cacheDisplay and freeze snapshots.
    func renderCGImage(
        uniforms: FeltUniforms,
        tile: MTLTexture?,
        slots: [SlotInstance],
        slotGlyphs: [TableDecorator] = [],
        cards: [CardInstance],
        pileBadges: [TableDecorator] = [],
        cardAtlas: CardTextureAtlas?,
        canvasOrigin: SIMD2<Float>,
        contentClipPixels: MTLScissorRect?,
        pixelWidth: Int,
        pixelHeight: Int,
        glass: GlassAppearance? = nil,
        opaque: Bool = false
    ) -> CGImage? {
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.pixelFormat, width: pixelWidth, height: pixelHeight, mipmapped: false)
        td.usage = [.renderTarget, .shaderRead]
        td.storageMode = .shared
        guard let target = device.makeTexture(descriptor: td),
              let buffer = commandQueue.makeCommandBuffer(),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else {
            return nil
        }
        let points = CGSize(
            width: CGFloat(pixelWidth) / CGFloat(max(uniforms.pixelsPerPoint, 1)),
            height: CGFloat(pixelHeight) / CGFloat(max(uniforms.pixelsPerPoint, 1))
        )
        encode(
            into: target,
            commandBuffer: buffer,
            uniforms: uniforms,
            tile: tile,
            slots: slots,
            slotGlyphs: slotGlyphs,
            cards: cards,
            pileBadges: pileBadges,
            cardAtlas: cardAtlas,
            viewportPoints: points,
            canvasOrigin: canvasOrigin,
            contentClipPixels: contentClipPixels,
            glass: glass
        )
        buffer.commit()
        buffer.waitUntilCompleted()
        var data = Data(count: pixelWidth * pixelHeight * 4)
        data.withUnsafeMutableBytes { raw in
            target.getBytes(raw.baseAddress!, bytesPerRow: pixelWidth * 4, from: MTLRegionMake2D(0, 0, pixelWidth, pixelHeight), mipmapLevel: 0)
        }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let alphaInfo: CGImageAlphaInfo = opaque ? .noneSkipFirst : .premultipliedFirst
        let bitmapInfo = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | alphaInfo.rawValue)
        return CGImage(
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: pixelWidth * 4,
            space: space,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }
}

// MARK: - Uniform mapping

extension FeltUniforms {
    /// Builds the felt uniforms from the same inputs FeltBackground receives.
    static func make(theme: FeltTheme, tile: NSImage?, tileTexture: MTLTexture?, scale: TileScale, viewportPoints: CGSize, pixelsPerPoint: CGFloat) -> FeltUniforms {
        var u = FeltUniforms()
        u.viewportSize = SIMD2(Float(viewportPoints.width), Float(viewportPoints.height))
        let spec = theme.spec
        u.highlight = SIMD4<Float>(spec.highlight.x, spec.highlight.y, spec.highlight.z, 1)
        u.base = SIMD4<Float>(spec.shadow.x, spec.shadow.y, spec.shadow.z, 1)
        u.midColor = SIMD4<Float>(spec.mid.x, spec.mid.y, spec.mid.z, 1)
        u.metallicParams = SIMD4<Float>(spec.brushStrength, spec.flakeStrength, spec.sheenStrength, spec.patternStrength)
        u.patternKind = spec.pattern.rawValue
        u.pixelsPerPoint = Float(pixelsPerPoint)
        if let tile, let tileTexture {
            u.tilePixelSize = SIMD2(Float(tileTexture.width), Float(tileTexture.height))
            u.tilePointSize = SIMD2(Float(tile.size.width), Float(tile.size.height))
            switch scale {
            case .tile: u.tileMode = FeltTileMode.tile.rawValue
            case .stretch: u.tileMode = FeltTileMode.stretch.rawValue
            case .aspect: u.tileMode = FeltTileMode.aspectFill.rawValue
            }
        } else {
            u.tileMode = FeltTileMode.none.rawValue
        }
        return u
    }

    /// sRGB-encoded components, as SwiftUI stores Color(red:green:blue:).
    static func srgbComponents(_ color: Color) -> SIMD4<Float> {
        let ns = NSColor(color)
        let c = ns.usingColorSpace(.sRGB) ?? ns
        return SIMD4(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent), Float(c.alphaComponent))
    }
}

