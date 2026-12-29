
import Foundation
import Metal
import simd

/// Per-instance data read by the ray tracing shaders. Mirrors RTCardInfo in CardTableShaders.metal.
struct RTCardInfo {
    var center: SIMD2<Float>
    var halfSize: SIMD2<Float>
    /// cos(-rotation) and sin(-rotation), precomputed once per card so the shader rotates
    /// with 2 FMAs and no per-pixel trigonometry.
    var cosNegRot: Float
    var sinNegRot: Float
    var height: Float
    var radius: Float
    var alpha: Float
    /// Physical cards represented by this entry: 1 for a real card, beneathCount for a
    /// collapsed stack of co-located emitters beneath a pile's top card.
    var emitterWeight: Float = 1
    var flags: UInt32
    var pad: UInt32 = 0

    init(center: SIMD2<Float>, halfSize: SIMD2<Float>, rotation: Float, height: Float, radius: Float,
         alpha: Float, emitterWeight: Float = 1, flags: UInt32) {
        self.center = center
        self.halfSize = halfSize
        self.cosNegRot = cos(rotation)
        self.sinNegRot = -sin(rotation)
        self.height = height
        self.radius = radius
        self.alpha = alpha
        self.emitterWeight = emitterWeight
        self.flags = flags
    }
}

/// Hardware Metal ray tracing for the Frisco Liquid Glass table.
///
/// One compact triangle BLAS holds a unit quad (two triangles, corners at +/-1). Each frame a
/// TLAS instances that quad once per card (plus one large instance for the felt table plane),
/// so the acceleration structures are reused and only the small instance buffers are rewritten.
@MainActor
final class RayTracingScene {
    /// Uses bit 30 so it never collides with CardInstance.stackCountMask (bits 8...12).
    static let tableFlag: UInt32 = 1 << 30
    /// Uses bit 29 for extra per-card physical light emitters stacked beneath a pile's top card.
    static let emitterOnlyFlag: UInt32 = 1 << 29
    static let maxInstances = 512
    static let maxInfoEntries = 1024
    static let maxEmittersPerPile = 24
    /// Upper bound on simultaneous moving cards inserted into the RT TLAS (e.g. Spider's 104-card victory cascade).
    static let maxMovingRTInstances = 24

    private let device: MTLDevice
    private(set) var blas: MTLAccelerationStructure?
    private var tlas: [MTLAccelerationStructure?] = [nil, nil, nil]
    private var instanceBuffers: [MTLBuffer?] = [nil, nil, nil]
    private var infoBuffers: [MTLBuffer?] = [nil, nil, nil]
    /// One TLAS scratch buffer per ring slot, so Metal hazard tracking never serializes
    /// TLAS builds of consecutive in-flight frames that share one scratch buffer.
    private var scratchBuffers: [MTLBuffer?] = [nil, nil, nil]
    private var slot = 0
    // Reusable per-frame arrays (kept capacity) so no heap allocation happens per frame.
    private var descriptors: [MTLAccelerationStructureInstanceDescriptor] = []
    private var infos: [RTCardInfo] = []
    private var extraEmitters: [RTCardInfo] = []
    private var stationaryTopCenters: [SIMD2<Float>] = []
    private(set) var instanceCount = 0
    private(set) var totalInfoCount = 0
    private(set) var movingInfoStart = 0
    private(set) var movingInfoEnd = 0

    private(set) var currentTLAS: MTLAccelerationStructure?
    private(set) var currentInfo: MTLBuffer?
    /// Highest card plane (points above the felt) among TLAS card instances this frame.
    private(set) var maxCardZ: Float = 0
    /// Canvas-space bounds (minX, minY, maxX, maxY) outside which no card can shadow the felt.
    private(set) var shadowBounds = SIMD4<Float>(-1e9, -1e9, 1e9, 1e9)
    /// Pose fingerprint of the last built TLAS and info buffer.
    private var lastPoseHash: UInt64?
    private var lastBuiltSlot = 0
    private var builtOnce = false
    /// Diagnostic counter read by tests.
    private(set) var tlasBuildCount = 0

    private static func hashCards(_ hasher: inout UInt64, _ cards: [CardInstance]) {
        for c in cards {
            for f in [c.center.x, c.center.y, c.size.x, c.size.y, c.scaleX, c.scaleY, c.rotationZ,
                      c.elevation, c.borderAlpha, c.opacity, c.cornerRadius, c.cardScale] {
                hasher = (hasher ^ UInt64(f.bitPattern)) &* 0x100000001b3
            }
            hasher = (hasher ^ UInt64(c.flags)) &* 0x100000001b3
            hasher = (hasher ^ UInt64(bitPattern: Int64(c.cardID))) &* 0x100000001b3
        }
        hasher = (hasher ^ UInt64(cards.count)) &* 0x100000001b3
    }

    init?(device: MTLDevice) {
        guard device.supportsRaytracing, device.supportsRaytracingFromRender else { return nil }
        self.device = device
        let vertices: [SIMD3<Float>] = [
            SIMD3(-1, -1, 0), SIMD3(1, -1, 0), SIMD3(1, 1, 0), SIMD3(-1, 1, 0)
        ]
        let indices: [UInt16] = [0, 1, 2, 0, 2, 3]
        guard let vb = device.makeBuffer(bytes: vertices, length: MemoryLayout<SIMD3<Float>>.stride * vertices.count, options: .storageModeShared),
              let ib = device.makeBuffer(bytes: indices, length: MemoryLayout<UInt16>.stride * indices.count, options: .storageModeShared) else {
            return nil
        }
        let geo = MTLAccelerationStructureTriangleGeometryDescriptor()
        geo.vertexBuffer = vb
        geo.vertexStride = MemoryLayout<SIMD3<Float>>.stride
        geo.indexBuffer = ib
        geo.indexType = .uint16
        geo.triangleCount = 2
        geo.opaque = true
        let desc = MTLPrimitiveAccelerationStructureDescriptor()
        desc.geometryDescriptors = [geo]
        let sizes = device.accelerationStructureSizes(descriptor: desc)
        guard let accel = device.makeAccelerationStructure(size: sizes.accelerationStructureSize),
              let scratchBuffer = device.makeBuffer(length: max(sizes.buildScratchBufferSize, 256), options: .storageModePrivate),
              let queue = device.makeCommandQueue(),
              let cb = queue.makeCommandBuffer(),
              let enc = cb.makeAccelerationStructureCommandEncoder() else {
            return nil
        }
        enc.build(accelerationStructure: accel, descriptor: desc, scratchBuffer: scratchBuffer, scratchBufferOffset: 0)
        enc.endEncoding()
        cb.commit()
        cb.waitUntilCompleted()
        blas = accel
        for i in 0..<3 {
            instanceBuffers[i] = device.makeBuffer(
                length: MemoryLayout<MTLAccelerationStructureInstanceDescriptor>.stride * Self.maxInstances,
                options: .storageModeShared
            )
            infoBuffers[i] = device.makeBuffer(
                length: MemoryLayout<RTCardInfo>.stride * Self.maxInfoEntries,
                options: .storageModeShared
            )
        }
    }

    /// Rebuilds the TLAS for this frame from the stationary and moving card lists (passed
    /// separately so the renderer never concatenates them into a fresh array). Returns false
    /// when tracing cannot run.
    func update(stationary: [CardInstance], moving: [CardInstance], cardScale: Float, viewportPoints: CGSize, commandBuffer: MTLCommandBuffer) -> Bool {
        guard let blas else { return false }
        var poseHash: UInt64 = 0xcbf29ce484222325
        Self.hashCards(&poseHash, stationary)
        Self.hashCards(&poseHash, moving)
        poseHash = (poseHash ^ UInt64(cardScale.bitPattern)) &* 0x100000001b3
        poseHash = (poseHash ^ UInt64(Float(viewportPoints.width).bitPattern)) &* 0x100000001b3
        poseHash = (poseHash ^ UInt64(Float(viewportPoints.height).bitPattern)) &* 0x100000001b3
        if builtOnce, poseHash == lastPoseHash, currentTLAS != nil, currentInfo != nil {
            // Nothing that feeds the TLAS or the info buffer changed: reuse the last build.
            return true
        }
        slot = (slot + 1) % 3
        guard let instanceBuffer = instanceBuffers[slot], let infoBuffer = infoBuffers[slot] else { return false }

        descriptors.removeAll(keepingCapacity: true)
        infos.removeAll(keepingCapacity: true)
        extraEmitters.removeAll(keepingCapacity: true)
        stationaryTopCenters.removeAll(keepingCapacity: true)
        maxCardZ = 0
        let total = stationary.count + moving.count
        descriptors.reserveCapacity(total + 1)
        infos.reserveCapacity(min(Self.maxInfoEntries, total * 2 + 16))
        extraEmitters.reserveCapacity(64)
        stationaryTopCenters.reserveCapacity(total)

        let scale = max(cardScale, 0.4)

        for card in stationary {
            guard descriptors.count < Self.maxInstances - 1 else { break }
            if card.opacity < 0.5 { continue }
            let stackEdge = (card.flags & CardInstance.flagStackEdge) != 0
            let under = (card.flags & CardInstance.flagUnderStackFace) != 0
            if stackEdge || under { continue }
            let isMoving = (card.flags & CardInstance.flagMoving) != 0
            let elevation = min(max(card.elevation, 0), 1)
            let resting: Float = 2.0 + 3.0 * min(max(card.borderAlpha, 0), 1)
            // Continuous height driven solely by elevation so cards glide smoothly down to rest
            // with zero binary height snap when flagMoving clears after the spring settle tail.
            let height = (resting + elevation * 36.0) * scale
            let hx = card.size.x * 0.5 * max(card.scaleX, 0.05)
            let hy = card.size.y * 0.5 * max(card.scaleY, 0.05)
            let c = cos(card.rotationZ)
            let s = sin(card.rotationZ)
            var d = MTLAccelerationStructureInstanceDescriptor()
            d.transformationMatrix = MTLPackedFloat4x3(columns: (
                MTLPackedFloat3Make(c * hx, s * hx, 0),
                MTLPackedFloat3Make(-s * hy, c * hy, 0),
                MTLPackedFloat3Make(0, 0, 1),
                MTLPackedFloat3Make(card.center.x, card.center.y, height)
            ))
            d.options = .opaque
            d.mask = 0x01
            d.intersectionFunctionTableOffset = 0
            d.accelerationStructureIndex = 0
            descriptors.append(d)
            maxCardZ = max(maxCardZ, height)
            infos.append(RTCardInfo(
                center: card.center,
                halfSize: SIMD2(hx, hy),
                rotation: card.rotationZ,
                height: height,
                radius: card.cornerRadius,
                alpha: card.opacity,
                flags: card.flags
            ))

            if !isMoving {
                stationaryTopCenters.append(card.center)
                let rawStack = Int((card.flags & CardInstance.stackCountMask) >> 8)
                let pileCount = min(max(rawStack, 1), Self.maxEmittersPerPile)
                if pileCount > 1 {
                    let beneathCount = pileCount - 1
                    let minZ: Float = 0.45 * scale
                    let maxZ: Float = max(minZ, height - 0.25 * scale)
                    // v5: the beneath cards of a stationary pile share center/halfSize/rotation and
                    // span only z = 0.45..~5 pt, where heightSpread/heightAtten vary < 2.5%. Collapse
                    // them into ONE emitter at the mean height carrying emitterWeight = beneathCount,
                    // preserving continuous per-card emission with far fewer per-pixel loop entries.
                    extraEmitters.append(RTCardInfo(
                        center: card.center,
                        halfSize: SIMD2(hx, hy),
                        rotation: card.rotationZ,
                        height: (minZ + maxZ) * 0.5,
                        radius: card.cornerRadius,
                        alpha: card.opacity,
                        emitterWeight: Float(beneathCount),
                        flags: Self.emitterOnlyFlag
                    ))
                }
            }
        }

        movingInfoStart = infos.count
        // Skip semi-transparent cascade trail ghosts (opacity < 0.95) and cap simultaneous moving
        // RT instances so Spider's 104-card victory cascade stays smooth at 60-120 fps.
        let eligibleMoving = moving.filter {
            $0.opacity >= 0.95
                && ($0.flags & CardInstance.flagStackEdge) == 0
                && ($0.flags & CardInstance.flagUnderStackFace) == 0
        }
        let rtMovingSlice = eligibleMoving.count > Self.maxMovingRTInstances
            ? Array(eligibleMoving.suffix(Self.maxMovingRTInstances))
            : eligibleMoving
        for card in rtMovingSlice {
            guard descriptors.count < Self.maxInstances - 1 else { break }
            let stackEdge = (card.flags & CardInstance.flagStackEdge) != 0
            let under = (card.flags & CardInstance.flagUnderStackFace) != 0
            if stackEdge || under { continue }
            let elevation = min(max(card.elevation, 0), 1)
            let resting: Float = 2.0 + 3.0 * min(max(card.borderAlpha, 0), 1)
            let height = (resting + elevation * 36.0) * scale
            let hx = card.size.x * 0.5 * max(card.scaleX, 0.05)
            let hy = card.size.y * 0.5 * max(card.scaleY, 0.05)
            let c = cos(card.rotationZ)
            let s = sin(card.rotationZ)
            var d = MTLAccelerationStructureInstanceDescriptor()
            d.transformationMatrix = MTLPackedFloat4x3(columns: (
                MTLPackedFloat3Make(c * hx, s * hx, 0),
                MTLPackedFloat3Make(-s * hy, c * hy, 0),
                MTLPackedFloat3Make(0, 0, 1),
                MTLPackedFloat3Make(card.center.x, card.center.y, height)
            ))
            d.options = .opaque
            d.mask = 0x02
            d.intersectionFunctionTableOffset = 0
            d.accelerationStructureIndex = 0
            descriptors.append(d)
            maxCardZ = max(maxCardZ, height)
            infos.append(RTCardInfo(
                center: card.center,
                halfSize: SIMD2(hx, hy),
                rotation: card.rotationZ,
                height: height,
                radius: card.cornerRadius,
                alpha: card.opacity,
                flags: card.flags
            ))

            // A moving card settling onto a pile carries a blended stack count (see
            // MetalTableRenderer). Fade in the light of the cards beneath it before touchdown,
            // weighted by how close it is to rest, so landing does not add that light in one frame.
            let rawStack = Int((card.flags & CardInstance.stackCountMask) >> 8)
            let pileCount = min(max(rawStack, 1), Self.maxEmittersPerPile)
            if pileCount > 1 {
                let settle = 1.0 - min(max(elevation / 0.45, 0), 1)
                let beneathCount = Float(pileCount - 1) * settle
                if beneathCount > 0.001 {
                    let minZ: Float = 0.45 * scale
                    let maxZ: Float = max(minZ, height - 0.25 * scale)
                    extraEmitters.append(RTCardInfo(
                        center: card.center,
                        halfSize: SIMD2(hx, hy),
                        rotation: card.rotationZ,
                        height: (minZ + maxZ) * 0.5,
                        radius: card.cornerRadius,
                        alpha: card.opacity,
                        emitterWeight: beneathCount,
                        flags: Self.emitterOnlyFlag
                    ))
                }
            }
        }

        movingInfoEnd = infos.count

        // If a pile's top card is currently moving/flying/held, its stationary flagUnderStackFace card
        // (and any cards beneath it) still sit on the slot and must keep emitting continuously!
        for card in stationary {
            if card.opacity < 0.5 { continue }
            guard (card.flags & CardInstance.flagUnderStackFace) != 0 else { continue }
            let coveredByStationary = stationaryTopCenters.contains {
                abs($0.x - card.center.x) < 12.0 && abs($0.y - card.center.y) < 12.0
            }
            if coveredByStationary { continue }
            let hx = card.size.x * 0.5 * max(card.scaleX, 0.05)
            let hy = card.size.y * 0.5 * max(card.scaleY, 0.05)
            let rawStack = Int((card.flags & CardInstance.stackCountMask) >> 8)
            let beneathCount = min(max(rawStack - 1, 1), Self.maxEmittersPerPile)
            let minZ: Float = 0.45 * scale
            let maxZ: Float = 1.75 * scale
            // Collapsed exactly: the old loop placed the k-th emitter at frac = k/(n-1), whose mean
            // is 0.5 for n > 1 (and 1.0 for n == 1).
            let meanFrac: Float = beneathCount > 1 ? 0.5 : 1.0
            extraEmitters.append(RTCardInfo(
                center: card.center,
                halfSize: SIMD2(hx, hy),
                rotation: card.rotationZ,
                height: minZ + (maxZ - minZ) * meanFrac,
                radius: card.cornerRadius,
                alpha: card.opacity,
                emitterWeight: Float(beneathCount),
                flags: Self.emitterOnlyFlag
            ))
        }

        // Felt table plane: one large quad at z = 0 (last TLAS instance).
        let tw = Float(viewportPoints.width) * 2 + 2000
        let th = Float(viewportPoints.height) * 2 + 2000
        var table = MTLAccelerationStructureInstanceDescriptor()
        table.transformationMatrix = MTLPackedFloat4x3(columns: (
            MTLPackedFloat3Make(tw, 0, 0),
            MTLPackedFloat3Make(0, th, 0),
            MTLPackedFloat3Make(0, 0, 1),
            MTLPackedFloat3Make(0, 0, 0)
        ))
        table.options = .opaque
        table.mask = 0x04
        table.intersectionFunctionTableOffset = 0
        table.accelerationStructureIndex = 0
        descriptors.append(table)
        infos.append(RTCardInfo(
            center: .zero, halfSize: SIMD2(tw, th), rotation: 0, height: 0, radius: 0, alpha: 1,
            flags: Self.tableFlag
        ))

        let count = descriptors.count
        let room = max(0, Self.maxInfoEntries - infos.count)
        if room > 0 && !extraEmitters.isEmpty {
            infos.append(contentsOf: extraEmitters.prefix(room))
        }
        totalInfoCount = infos.count
        descriptors.withUnsafeBytes { raw in
            instanceBuffer.contents().copyMemory(from: raw.baseAddress!, byteCount: raw.count)
        }
        infos.withUnsafeBytes { raw in
            infoBuffer.contents().copyMemory(from: raw.baseAddress!, byteCount: raw.count)
        }

        let desc = MTLInstanceAccelerationStructureDescriptor()
        desc.instanceDescriptorBuffer = instanceBuffer
        desc.instanceCount = count
        desc.instancedAccelerationStructures = [blas]
        // Full rebuild with preferFastBuild: for a 30-60 instance TLAS it costs well under 0.1 ms
        // and keeps optimal BVH quality, whereas refitting across full-screen deal flights degrades it.
        desc.usage = .preferFastBuild
        let sizes = device.accelerationStructureSizes(descriptor: desc)
        if tlas[slot] == nil || tlas[slot]!.size < sizes.accelerationStructureSize {
            tlas[slot] = device.makeAccelerationStructure(size: sizes.accelerationStructureSize)
        }
        if scratchBuffers[slot] == nil || scratchBuffers[slot]!.length < sizes.buildScratchBufferSize {
            scratchBuffers[slot] = device.makeBuffer(length: max(sizes.buildScratchBufferSize, 256), options: .storageModePrivate)
        }
        guard let accel = tlas[slot], let scratch = scratchBuffers[slot],
              let enc = commandBuffer.makeAccelerationStructureCommandEncoder() else { return false }
        enc.build(accelerationStructure: accel, descriptor: desc, scratchBuffer: scratch, scratchBufferOffset: 0)
        enc.endEncoding()
        currentTLAS = accel
        currentInfo = infoBuffer
        instanceCount = count
        tlasBuildCount += 1
        lastPoseHash = poseHash
        lastBuiltSlot = slot
        builtOnce = true
        shadowBounds = Self.computeShadowBounds(infos: infos, scale: scale)
        return true
    }

    /// Union of card rectangles expanded by the card's rotated extent already included in its
    /// axis half sizes' diagonal, the shadow slant (light is near-vertical, slant < 0.5 per unit
    /// height including the soft-shadow cone) and the 26 pt AO ray reach.
    static func computeShadowBounds(infos: [RTCardInfo], scale: Float) -> SIMD4<Float> {
        var b = SIMD4<Float>(.greatestFiniteMagnitude, .greatestFiniteMagnitude, -.greatestFiniteMagnitude, -.greatestFiniteMagnitude)
        var any = false
        for info in infos where (info.flags & tableFlag) == 0 {
            any = true
            let extent = (info.halfSize.x * info.halfSize.x + info.halfSize.y * info.halfSize.y).squareRoot()
            let reach = extent + max(info.height, 0) * 0.6 + 32 * scale + 8
            b.x = min(b.x, info.center.x - reach)
            b.y = min(b.y, info.center.y - reach)
            b.z = max(b.z, info.center.x + reach)
            b.w = max(b.w, info.center.y + reach)
        }
        return any ? b : SIMD4<Float>(0, 0, 0, 0)
    }
}
