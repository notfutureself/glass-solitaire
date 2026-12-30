import AppKit
import Foundation
import QuartzCore
import simd

// MARK: - Analytical spring

/// Closed-form solution of a damped harmonic oscillator, parameterized like SwiftUI's Spring
/// by response (natural period in seconds) and dampingRatio.
/// Because the state after dt is computed exactly, 60Hz, 120Hz, and variable ProMotion
/// refresh rates trace the same trajectory.
struct AnalyticalSpring: Equatable, Sendable {
    var value: Float
    var velocity: Float = 0

    init(_ value: Float = 0) {
        self.value = value
    }

    mutating func snap(to target: Float) {
        value = target
        velocity = 0
    }

    /// Advances exactly dt seconds toward a fixed target.
    mutating func advance(toward target: Float, dt: Float, response: Float, dampingRatio: Float) {
        guard dt > 0 else { return }
        let omega = 2 * Float.pi / max(response, 0.005)
        let zeta = max(dampingRatio, 0.05)
        let x0 = value - target
        let v0 = velocity
        if abs(zeta - 1) < 1e-3 {
            // Critically damped: x(t) = (c1 + c2 t) e^(-omega t)
            let c1 = x0
            let c2 = v0 + omega * x0
            let e = exp(-omega * dt)
            value = target + (c1 + c2 * dt) * e
            velocity = (c2 - omega * (c1 + c2 * dt)) * e
        } else if zeta < 1 {
            // Under-damped.
            let wd = omega * sqrt(1 - zeta * zeta)
            let a = zeta * omega
            let c1 = x0
            let c2 = (v0 + a * x0) / wd
            let e = exp(-a * dt)
            let cosT = cos(wd * dt)
            let sinT = sin(wd * dt)
            let osc = c1 * cosT + c2 * sinT
            value = target + e * osc
            velocity = e * (-a * osc + wd * (-c1 * sinT + c2 * cosT))
        } else {
            // Over-damped.
            let root = sqrt(zeta * zeta - 1)
            let r1 = -omega * (zeta - root)
            let r2 = -omega * (zeta + root)
            let c2 = (v0 - r1 * x0) / (r2 - r1)
            let c1 = x0 - c2
            let e1 = exp(r1 * dt)
            let e2 = exp(r2 * dt)
            value = target + c1 * e1 + c2 * e2
            velocity = c1 * r1 * e1 + c2 * r2 * e2
        }
        if !value.isFinite || !velocity.isFinite {
            snap(to: target)
        }
    }

    func isSettled(at target: Float, positionTolerance: Float, velocityTolerance: Float) -> Bool {
        abs(value - target) <= positionTolerance && abs(velocity) <= velocityTolerance
    }
}

// MARK: - Tuning

enum CardMotionTuning {
    /// Critically damped travel across the table.
    static let travelResponse: Float = 0.30
    static let travelDamping: Float = 1.0
    /// Lightly under-damped drop / return, for an organic settle.
    static let settleResponse: Float = 0.26
    static let settleDamping: Float = 0.86
    /// Grabbed card follows the pointer almost rigidly.
    static let dragResponse: Float = 0.035
    /// Each trailing card in a dragged stack lags a little more.
    static let stackLagPerCard: Float = 0.014
    /// Gentle upper bound on trailing-card drag response. With 0.014 s per card it only applies
    /// from the 8th card of a dragged stack on, so normal 2-6 card columns keep their fluid lag
    /// while tall stacks (Russian Solitaire, Yukon) stay cohesive instead of fanning out.
    static let maxStackDragResponse: Float = 0.12
    static let dragDamping: Float = 1.0
    static let liftResponse: Float = 0.16
    static let tiltResponse: Float = 0.12
    /// Seconds for a full 3D flip (half turn).
    static let flipDuration: Float = 0.30
    static let maxTilt: Float = 14 * .pi / 180
    static let maxRoll: Float = 6 * .pi / 180
    /// Points per second of pointer speed that maps to the maximum tilt.
    static let tiltSpeedScale: Float = 2600
    static let positionTolerance: Float = 0.1
    static let velocityTolerance: Float = 0.5
    static let angleTolerance: Float = 0.0015
    static let cascadeGravity: Float = 2200
    static let cascadeRestitution: Float = 0.80
    /// Delay between consecutive cards of one automatic flight or of the initial deal (25-45 ms).
    static let flightStagger: Float = 0.035
    /// Longest total stagger of one batch, so a 52-card deal still finishes promptly.
    static let maxStaggerTotal: Float = 0.70
    /// Seconds a card takes to fly its arc.
    static let arcDuration: Float = 0.46
    /// Launch spacing of a subsequent multi-card stock-row deal (Spider: 10 cards).
    static let stockRowStagger: Float = 0.080
    /// Peak sideways bow of the flight curve, in points, and its share of the travel distance.
    static let arcBowMax: Float = 26
    static let arcBowFraction: Float = 0.10
    /// Peak extra lift of the parabolic elevation arc (0...1 elevation units).
    static let arcLift: Float = 0.45
    /// Minimum travel that counts as a flight worth arcing.
    static let arcMinTravel: Float = 24
}

/// A short parabolic flight: the card waits out its stagger, then follows the spring while a
/// parabola lifts it and a gentle sideways bow bends the path. Offsets are added at compose
/// time, so the spring still lands exactly on the target.
struct FlightArc: Equatable, Sendable {
    var delay: Float
    var elapsed: Float = 0
    var duration: Float = CardMotionTuning.arcDuration
    var origin: SIMD2<Float>
    /// Unit vector perpendicular to the flight direction, signed for the bow side.
    var perpendicular: SIMD2<Float>
    var bow: Float
    var started = false
    /// Initial-deal card: reports departure and landing sound cues.
    var reportsSound = false
    /// Sequential initial-deal flight: driven directly by duration-eased trajectory so each
    /// card lands cleanly before the next card peels off the stock.
    var isDealFlight = false

    /// 0 at departure, 1 at landing. Driven by the distance left to the target (the spring's
    /// own progress), so the bow follows the flight and never runs on after the card arrives.
    var progress: Float = 0
    var isWaiting: Bool { delay > 0 }

    /// 4 t (1 - t): 0 at departure, 1 at mid-flight, 0 at landing.
    var parabola: Float {
        let t = progress
        return 4 * t * (1 - t)
    }

    var lateralOffset: SIMD2<Float> {
        perpendicular * (bow * parabola)
    }
}

/// Shared sequential initial-deal timing calculation used by both CardMotionEngine and
/// AppModel so the deal audio duration matches the exact visual deal animation.
enum DealAnimationTiming {
    static let maxDealTotal: Float = 3.40
    static let stageBeat: Float = 0.09

    static func rawCardDuration(distance: Float, refSpan: Float, flipsFaceUp: Bool) -> Float {
        let u = min(1, max(0, distance / max(refSpan, 700)))
        if flipsFaceUp {
            return max(0.088, 0.062 + 0.078 * u)
        }
        return 0.054 + 0.076 * u
    }

    static func schedule(
        origin: SIMD2<Float>,
        stage0: [(id: Int32, center: SIMD2<Float>)],
        stage1: [(id: Int32, center: SIMD2<Float>)],
        stage2: [(id: Int32, center: SIMD2<Float>)],
        refSpan: Float
    ) -> (entries: [Int32: (delay: Float, duration: Float, launchOrder: Int, stage: UInt8)], totalDuration: Float) {
        let span = max(refSpan, 700)
        let raw0 = stage0.map { ($0.id, rawCardDuration(distance: simd_distance(origin, $0.center), refSpan: span, flipsFaceUp: false)) }
        let raw1 = stage1.map { ($0.id, rawCardDuration(distance: simd_distance(origin, $0.center), refSpan: span, flipsFaceUp: true)) }
        let raw2 = stage2.map { ($0.id, rawCardDuration(distance: simd_distance(origin, $0.center), refSpan: span, flipsFaceUp: true)) }
        let beat01: Float = (!raw0.isEmpty && !raw1.isEmpty) ? stageBeat : 0
        let beat12: Float = ((!raw0.isEmpty || !raw1.isEmpty) && !raw2.isEmpty) ? stageBeat : 0
        let rawTotal = raw0.reduce(0) { $0 + $1.1 }
            + beat01
            + raw1.reduce(0) { $0 + $1.1 }
            + beat12
            + raw2.reduce(0) { $0 + $1.1 }
        let timeScale: Float = rawTotal > maxDealTotal ? (maxDealTotal / rawTotal) : 1.0

        var entries: [Int32: (delay: Float, duration: Float, launchOrder: Int, stage: UInt8)] = [:]
        entries.reserveCapacity(raw0.count + raw1.count + raw2.count)
        var cursor: Float = 0
        var launchIdx = 0
        if !raw0.isEmpty {
            for (id, raw) in raw0 {
                let dur = raw * timeScale
                entries[id] = (cursor, dur, launchIdx, 0)
                cursor += dur
                launchIdx += 1
            }
            cursor += beat01 * timeScale
        }
        if !raw1.isEmpty {
            for (id, raw) in raw1 {
                let dur = raw * timeScale
                entries[id] = (cursor, dur, launchIdx, 1)
                cursor += dur
                launchIdx += 1
            }
            cursor += beat12 * timeScale
        }
        if !raw2.isEmpty {
            for (id, raw) in raw2 {
                let dur = raw * timeScale
                entries[id] = (cursor, dur, launchIdx, 2)
                cursor += dur
                launchIdx += 1
            }
        }
        return (entries, cursor)
    }
}

/// Sound moments reported by the motion engine so card sounds can follow the picture.
enum CardMotionSoundCue: Equatable, Sendable {
    /// A staggered card (initial deal) leaves its origin.
    case departure
    /// A staggered card reaches its place.
    case landing
}
// MARK: - Card motion engine

/// Keeps the visual state of every card (position, velocity, lift, tilt, flip) separate from the
/// logical game state. Each frame it springs the visuals toward the latest target scene coming
/// from the layout, so moves, drags, undo, and flips animate at the display refresh and can be
/// interrupted at any moment.
@MainActor
final class CardMotionEngine {
    struct Visual {
        var x = AnalyticalSpring()
        var y = AnalyticalSpring()
        var elevation = AnalyticalSpring()
        var tiltX = AnalyticalSpring()
        var tiltY = AnalyticalSpring()
        var roll = AnalyticalSpring()
        /// Current flip angle and where the running flip started and ends.
        var flip: Float = 0
        var flipFrom: Float = 0
        var flipTo: Float = 0
        var flipElapsed: Float = 0
        var flipping = false
        var faceDown = false
        var held = false
        /// Launched from a drop / release: use the lightly under-damped settle.
        var settling = false
        /// Gliding with a sidebar toggle or window resize reflow (stays flat on the felt).
        var reflowing = false
        /// Logical pile of this card in the previous scene, so a card that only slides
        /// inside its own pile (tall-column compression changing spacing) is a reflow, not a flight.
        var pile: Int? = nil
        /// This card changed logical pile and has not come to rest since: it is a real flight
        /// between piles, even though later frames of that flight keep the same (destination) pile.
        var crossedPile = false
        var target = CardInstance()
        /// Running flight arc (initial deal, automatic flights, undo), if any.
        var arc: FlightArc?
        /// Waiting out a stagger at this position before the flight starts.
        var holdPosition: SIMD2<Float>?
        /// Distance from the flight origin to the target, for progress.
        var arcTravel: Float = 0
        /// Initial-deal face-up card waiting at the stock face-down; flips 3D on departure.
        var dealFlipPending = false
        /// Sequential launch order within an active initial deal (-1 when not dealing).
        var dealLaunchOrder: Int = -1
        /// Deal stage (0 = face-down, 1 = face-up tableau, 2 = waste).
        var dealStage: UInt8 = 0
        /// Card of the opening deal (not a later stock-row deal): counted by the stock badge
        /// until it leaves the stock.
        var openingDealCard = false
        /// Spawned card waiting out its stagger at its origin (drawn behind stationary cards).
        var waitsAsSpawn = false
        /// Face side the spawned card had before the move.
        var spawnWasFaceDown = true
    }

    private struct SlotVisual {
        var x = AnalyticalSpring()
        var y = AnalyticalSpring()
        var width = AnalyticalSpring()
        var height = AnalyticalSpring()
        var cornerRadius = AnalyticalSpring()
        var target = SlotInstance()

        mutating func snap(to slot: SlotInstance) {
            target = slot
            x.snap(to: slot.center.x)
            y.snap(to: slot.center.y)
            width.snap(to: slot.size.x)
            height.snap(to: slot.size.y)
            cornerRadius.snap(to: slot.cornerRadius)
        }

        func isSettled() -> Bool {
            let p = CardMotionTuning.positionTolerance
            let v = CardMotionTuning.velocityTolerance
            return x.isSettled(at: target.center.x, positionTolerance: p, velocityTolerance: v)
                && y.isSettled(at: target.center.y, positionTolerance: p, velocityTolerance: v)
                && width.isSettled(at: target.size.x, positionTolerance: p, velocityTolerance: v)
                && height.isSettled(at: target.size.y, positionTolerance: p, velocityTolerance: v)
        }

        func current() -> SlotInstance {
            var out = target
            out.center = SIMD2(x.value, y.value)
            out.size = SIMD2(max(1, width.value), max(1, height.value))
            out.cornerRadius = max(0, cornerRadius.value)
            return out
        }
    }

    private struct DecoratorVisual {
        var x = AnalyticalSpring()
        var y = AnalyticalSpring()
        var scale = AnalyticalSpring()
        var target: TableDecorator

        init(_ decorator: TableDecorator) {
            target = decorator
            x.snap(to: decorator.center.x)
            y.snap(to: decorator.center.y)
            scale.snap(to: decorator.scale)
        }

        mutating func snap(to decorator: TableDecorator) {
            target = decorator
            x.snap(to: decorator.center.x)
            y.snap(to: decorator.center.y)
            scale.snap(to: decorator.scale)
        }

        func isSettled() -> Bool {
            let p = CardMotionTuning.positionTolerance
            let v = CardMotionTuning.velocityTolerance
            return x.isSettled(at: target.center.x, positionTolerance: p, velocityTolerance: v)
                && y.isSettled(at: target.center.y, positionTolerance: p, velocityTolerance: v)
                && abs(scale.value - target.scale) < 0.002
        }
    }

    private(set) var visuals: [Int32: Visual] = [:]
    private var slotVisuals: [Int: SlotVisual] = [:]
    private var slotGlyphVisuals: [Int: DecoratorVisual] = [:]
    private var pileBadgeVisuals: [Int: DecoratorVisual] = [:]
    private var lastScene: MetalTableScene?
    private var dealSerial: Int?
    private var lastTime: CFTimeInterval?
    private var reduceMotionOverride: Bool?

    // Pointer velocity for the drag tilt.
    private var lastHeldCenter: SIMD2<Float>?
    private var lastHeldTime: CFTimeInterval?
    private var pointerVelocity = SIMD2<Float>(0, 0)
    private var dragActive = false

    // Victory cascade.
    private(set) var cascade = VictoryCascade()
    private var cascadeRunning = false
    private var cascadeCompleted = false
    private var wonLast = false

    // Deal and flight arcs.
    private var dealAnimationArmed = false
    private var lastRetargetTime: CFTimeInterval = -10
    private var soundCues: [CardMotionSoundCue] = []
    /// Sound cues collected since the last drain. Tests and the table view read them.
    func drainSoundCues() -> [CardMotionSoundCue] {
        let out = soundCues
        soundCues.removeAll()
        return out
    }

    var reduceMotion: Bool {
        reduceMotionOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    func setReduceMotionForTesting(_ value: Bool?) {
        reduceMotionOverride = value
    }

    var isDragging: Bool { dragActive }
    var isCascadeRunning: Bool { cascadeRunning }

    /// True while anything still moves and the display link must keep running.
    var hasActiveMotion: Bool {
        if cascadeRunning { return true }
        for (_, v) in visuals where v.arc != nil { return true }
        // A held stack keeps animating only while it or its tilt is still moving; a hand held
        // perfectly still lets the link pause until the next pointer event.
        if dragActive && simd_length(pointerVelocity) > 2 { return true }
        for (_, v) in visuals where !isSettled(v) { return true }
        for (_, sv) in slotVisuals where !sv.isSettled() { return true }
        for (_, gv) in slotGlyphVisuals where !gv.isSettled() { return true }
        for (_, bv) in pileBadgeVisuals where !bv.isSettled() { return true }
        return false
    }

    private func isSettled(_ v: Visual) -> Bool {
        if v.flipping { return false }
        let t = v.target
        if !v.x.isSettled(at: t.center.x, positionTolerance: CardMotionTuning.positionTolerance, velocityTolerance: CardMotionTuning.velocityTolerance) { return false }
        if !v.y.isSettled(at: t.center.y, positionTolerance: CardMotionTuning.positionTolerance, velocityTolerance: CardMotionTuning.velocityTolerance) { return false }
        if abs(v.elevation.value - targetElevation(v)) > 0.01 { return false }
        if abs(v.tiltX.value) > CardMotionTuning.angleTolerance || abs(v.tiltY.value) > CardMotionTuning.angleTolerance { return false }
        if abs(v.roll.value - t.rotationZ) > CardMotionTuning.angleTolerance { return false }
        return true
    }

    private func targetElevation(_ v: Visual) -> Float {
        v.held ? 1 : v.target.elevation
    }

    /// Forgets all motion. The next scene is drawn exactly as given.
    func reset() {
        visuals.removeAll()
        slotVisuals.removeAll()
        slotGlyphVisuals.removeAll()
        pileBadgeVisuals.removeAll()
        lastScene = nil
        lastTime = nil
        lastHeldCenter = nil
        lastHeldTime = nil
        pointerVelocity = .zero
        dragActive = false
        cascade.reset()
        cascadeRunning = false
        cascadeCompleted = false
        wonLast = false
        dealAnimationArmed = false
        lastRetargetTime = -10
        soundCues.removeAll()
    }

    /// Advances motion to `time` (the display link's target presentation timestamp) and returns
    /// the cards to draw: stationary cards first (scene order), then moving / flipping / held
    /// cards, then the victory cascade.
    @discardableResult
    func step(scene: MetalTableScene, at time: CFTimeInterval) -> [CardInstance] {
        var dt: Float = 0
        if let lastTime {
            dt = Float(max(0, min(time - lastTime, 0.1)))
        }
        lastTime = time

        var freshDeal = false
        if let dealSerial, dealSerial != scene.dealSerial {
            // New deal, replay, or game switch: no motion carries over. After the first scene,
            // the new layout is dealt in with staggered arcs from the stock.
            let hadScene = lastScene != nil
            reset()
            lastTime = time
            // The new deal starts on this frame: no card has flown yet.
            dt = 0
            // A restored saved game resets motion too, but its cards appear already laid out.
            freshDeal = hadScene && scene.dealAnimationEnabled
        }
        dealSerial = scene.dealSerial

        let reduce = reduceMotion
        // A new deal resets lastScene, but it is not the first scene: its cards fly in from the stock.
        let first = lastScene == nil && !freshDeal
        dealAnimationArmed = freshDeal && !reduce && scene.dealOrigin != nil && !scene.won
        syncTargets(scene: scene, snapAll: first || reduce, at: time)
        dealAnimationArmed = false
        updatePointerVelocity(time: time, dt: dt)
        integrate(dt: dt, reduce: reduce || first, pendingFlightIDs: scene.pendingFlightCardIDs)
        updateCascade(scene: scene, dt: dt, reduce: reduce)
        lastScene = scene
        let composed = compose(scene: scene)
        // Remember each card's pile for the next frame (same-pile slides are reflows).
        for (id, pile) in scene.cardPiles {
            guard var v = visuals[id] else { continue }
            if let previous = v.pile, previous != pile { v.crossedPile = true }
            v.pile = pile
            visuals[id] = v
        }
        return composed
    }

    private static func isFaceDown(_ card: CardInstance) -> Bool {
        card.sliceIndex == CardSliceLayout.backSlice
    }

    private static func restFlip(_ card: CardInstance) -> Float {
        isFaceDown(card) ? .pi : 0
    }

    private static func staggerStep(count: Int) -> Float {
        guard count > 1 else { return 0 }
        return min(CardMotionTuning.flightStagger, CardMotionTuning.maxStaggerTotal / Float(count - 1))
    }

    private static func makeArc(from origin: SIMD2<Float>, to target: SIMD2<Float>, delay: Float, side: Float) -> FlightArc {
        let d = target - origin
        let len = simd_length(d)
        var perp = SIMD2<Float>(0, -1)
        if len > 0.5 {
            perp = SIMD2<Float>(-d.y, d.x) / len
        }
        // Bow upward-ish: prefer the perpendicular that points toward the top of the table.
        if perp.y > 0 { perp = -perp }
        let bow = min(CardMotionTuning.arcBowMax, len * CardMotionTuning.arcBowFraction) * side
        return FlightArc(delay: delay, origin: origin, perpendicular: perp, bow: bow)
    }

    /// Arms one card of a subsequent stock-row deal exactly like an initial-deal card: it waits
    /// flat and face-down at the stock, then flies on the eased deal trajectory and flips in flight.
    private static func armStockRowDeal(
        _ v: inout Visual,
        card: CardInstance,
        origin: SIMD2<Float>,
        scheduled: (delay: Float, duration: Float, order: Int),
        down: Bool,
        soundCues: inout [CardMotionSoundCue]
    ) {
        v.target = card
        v.held = false
        v.settling = false
        v.faceDown = down
        v.flip = .pi
        v.flipping = false
        v.dealFlipPending = !down
        v.dealLaunchOrder = scheduled.order
        v.dealStage = 1
        v.waitsAsSpawn = false
        v.x.snap(to: origin.x)
        v.y.snap(to: origin.y)
        v.elevation.snap(to: 0)
        v.roll.snap(to: card.rotationZ)
        v.tiltX.snap(to: 0)
        v.tiltY.snap(to: 0)
        var arc = makeArc(from: origin, to: card.center, delay: scheduled.delay, side: 1)
        arc.duration = scheduled.duration
        arc.started = false
        arc.reportsSound = true
        arc.isDealFlight = true
        v.arc = arc
        v.arcTravel = simd_distance(origin, card.center)
        v.holdPosition = origin
        if scheduled.delay <= 0 {
            v.holdPosition = nil
            v.arc?.started = true
            v.elevation.snap(to: 0.2)
            if v.dealFlipPending {
                v.flip = .pi
                v.flipping = true
                v.dealFlipPending = false
            }
            soundCues.append(.departure)
        }
    }

    private func syncTargets(scene: MetalTableScene, snapAll: Bool, at time: CFTimeInterval) {
        var seen = Set<Int32>()
        var heldNow = false
        let arcsAllowed = !snapAll && !reduceMotion
        // Staged initial deal:
        // Stage 0: face-down cards first (row-by-row), crisp tight stagger.
        // Stage 1: face-up non-waste cards next (leave stock face-down and 3D-flip mid-flight).
        // Stage 2: waste / initial stock-turn card(s) last.
        var dealSchedule: [Int32: (delay: Float, duration: Float, launchOrder: Int, stage: UInt8)] = [:]
        if dealAnimationArmed, arcsAllowed, let origin = scene.dealOrigin {
            var stage0: [(id: Int32, order: Int, center: SIMD2<Float>)] = []
            var stage1: [(id: Int32, order: Int, center: SIMD2<Float>)] = []
            var stage2: [(id: Int32, order: Int, center: SIMD2<Float>)] = []
            var seenDeal = Set<Int32>()
            let useExplicitPlan = !scene.dealPlan.isEmpty
            for (idx, card) in scene.cards.enumerated() {
                let id = card.cardID
                guard id != CardInstance.noCardID,
                      (card.flags & CardInstance.flagStackEdge) == 0,
                      seenDeal.insert(id).inserted else { continue }
                if useExplicitPlan {
                    guard let plan = scene.dealPlan[id] else { continue }
                    switch plan.stage {
                    case 0: stage0.append((id, plan.order, card.center))
                    case 1: stage1.append((id, plan.order, card.center))
                    default: stage2.append((id, plan.order, card.center))
                    }
                } else {
                    guard simd_distance(card.center, origin) >= 1.0 else { continue }
                    if Self.isFaceDown(card) {
                        stage0.append((id, idx, card.center))
                    } else {
                        stage1.append((id, idx, card.center))
                    }
                }
            }
            stage0.sort { $0.order < $1.order }
            stage1.sort { $0.order < $1.order }
            stage2.sort { $0.order < $1.order }

            let computed = DealAnimationTiming.schedule(
                origin: origin,
                stage0: stage0.map { ($0.id, $0.center) },
                stage1: stage1.map { ($0.id, $0.center) },
                stage2: stage2.map { ($0.id, $0.center) },
                refSpan: scene.canvasSize.x
            )
            dealSchedule = computed.entries
        }
        // Automatic flights: cards already on the table whose target jumped (click moves,
        // auto-foundation, gather, undo). Staggered in layout order when several fly together.
        // Rapid consecutive retargets (e.g. holding Cmd+Z) glide directly on the spring without
        // stacking new arc bows or stagger delays.
        var flightOrder: [Int32: Int] = [:]
        var isReflow = false
        if arcsAllowed && !dealAnimationArmed {
            var n = 0
            var identified = 0
            var shifted = 0
            var shiftedPiles = Set<Int>()
            var rescaled = false
            for card in scene.cards {
                let id = card.cardID
                guard id != CardInstance.noCardID, let v = visuals[id] else { continue }
                identified += 1
                if abs(v.target.cardScale - card.cardScale) > 0.001 { rescaled = true }
                if simd_distance(v.target.center, card.center) > 0.5 {
                    shifted += 1
                    if let pile = scene.cardPiles[id] { shiftedPiles.insert(pile) }
                }
                let held = (card.flags & CardInstance.flagHeld) != 0
                if held || v.held { continue }
                if v.settling { continue }
                let jump = simd_distance(v.target.center, card.center)
                if jump >= CardMotionTuning.arcMinTravel {
                    flightOrder[id] = n
                    n += 1
                }
            }
            // A window / sidebar resize or scale change moves cards across multiple piles at once:
            // that is a reflow, not a single-stack move, so it keeps the plain spring and glides flat.
            let multiPileReflow = identified > 0 && shifted * 10 >= identified * 6 && shifted > 6 && (scene.cardPiles.isEmpty || shiftedPiles.count >= 3)
            if rescaled || multiPileReflow {
                isReflow = true
                flightOrder.removeAll()
            }
            // Tall-column compression (auto-fit) rescales the spacing of one column when a card
            // leaves or joins it. The remaining cards slide inside the same pile: that is a reflow,
            // never a flight, so they must not enter the moving pass and paint over the card that
            // is really flying to another pile.
            if !scene.cardPiles.isEmpty {
                for card in scene.cards {
                    let id = card.cardID
                    guard id != CardInstance.noCardID, flightOrder[id] != nil,
                          let v = visuals[id], let previous = v.pile,
                          let current = scene.cardPiles[id], previous == current,
                          v.dealLaunchOrder < 0, v.arc?.isDealFlight != true, !v.crossedPile else { continue }
                    flightOrder.removeValue(forKey: id)
                }
            }
            if !flightOrder.isEmpty {
                let rapidBurst = (time - lastRetargetTime) < 0.15
                lastRetargetTime = time
                if rapidBurst {
                    flightOrder.removeAll()
                }
            }
        }
        let flightStep = Self.staggerStep(count: flightOrder.count)
        var spawnOrder = 0
        let spawnCount = scene.spawnTransitions.count
        let spawnStep = Self.staggerStep(count: spawnCount)
        // Subsequent multi-card stock-row deals (Spider deals 10 cards from the stock onto the
        // 10 columns). The visible top card of the stock is an existing visual that jumps
        // (flightOrder) while the buried cards are spawnTransitions from the same stock slot.
        // Route the whole row through the initial-deal pipeline with a readable cadence.
        var stockRow: [Int32: (delay: Float, duration: Float, order: Int)] = [:]
        var stockRowOrigin: SIMD2<Float>?
        if arcsAllowed && !dealAnimationArmed {
            let freshSpawns = scene.spawnTransitions.filter { visuals[$0.key] == nil }
            if freshSpawns.count >= 2 {
                var bestGroup: [Int32] = []
                var bestOrigin = SIMD2<Float>(0, 0)
                for (_, seed) in freshSpawns {
                    let group = freshSpawns.filter { simd_distance($0.value.origin, seed.origin) <= 4 }.map(\.key)
                    if group.count > bestGroup.count {
                        bestGroup = group
                        bestOrigin = seed.origin
                    }
                }
                if bestGroup.count >= 2 {
                    var batch = Set(bestGroup)
                    // The stock top card is looked up directly: it may be missing from flightOrder
                    // (for example when the rapid-retarget rule cleared that batch).
                    for card in scene.cards {
                        let id = card.cardID
                        guard id != CardInstance.noCardID, let v = visuals[id], !batch.contains(id) else { continue }
                        guard (card.flags & CardInstance.flagHeld) == 0 else { continue }
                        guard simd_distance(v.target.center, card.center) >= CardMotionTuning.arcMinTravel else { continue }
                        // The visible stock top can sit a few points off the slot center because of
                        // the pile's drawn thickness, so allow a slightly wider match.
                        let reach = max(24, v.target.size.y * 0.25)
                        if simd_distance(SIMD2(v.x.value, v.y.value), bestOrigin) <= reach {
                            batch.insert(id)
                        }
                    }
                    var centers: [Int32: SIMD2<Float>] = [:]
                    for card in scene.cards where card.cardID != CardInstance.noCardID && centers[card.cardID] == nil {
                        centers[card.cardID] = card.center
                    }
                    // AppModel marks a stock-row deal (Spider: one card onto each column) from the
                    // destination layout. Drawn positions still sit at the stock on the first
                    // frame, and a multi-card draw onto one pile (Klondike draw 3) is never marked.
                    let spread = batch.count >= 3 && batch.isSubset(of: scene.stockRowDeal)
                    let ordered = batch.sorted { lhs, rhs in
                        let lx = centers[lhs]?.x ?? 0
                        let rx = centers[rhs]?.x ?? 0
                        if lx != rx { return lx < rx }
                        return lhs < rhs
                    }
                    let refSpan = max(scene.canvasSize.x, 700)
                    for (order, id) in (spread ? ordered : []).enumerated() {
                        let target = centers[id] ?? bestOrigin
                        let u = min(1, max(0, simd_distance(bestOrigin, target) / refSpan))
                        stockRow[id] = (Float(order) * CardMotionTuning.stockRowStagger, 0.13 + 0.07 * u, order)
                    }
                    if spread { stockRowOrigin = bestOrigin }
                }
            }
        }
        for card in scene.cards {
            let id = card.cardID
            guard id != CardInstance.noCardID else { continue }
            seen.insert(id)
            let held = (card.flags & CardInstance.flagHeld) != 0
            if held { heldNow = true }
            let down = Self.isFaceDown(card)
            if var v = visuals[id] {
                let wasHeld = v.held
                if down != v.faceDown {
                    // Face changed: start a 3D flip toward the canonical target side (pi or 0/2pi),
                    // so interrupting a flip mid-turn still lands cleanly on the new face.
                    if reduceMotion || snapAll {
                        v.flip = down ? .pi : 0
                        v.flipping = false
                    } else {
                        let current = v.flip.truncatingRemainder(dividingBy: 2 * .pi)
                        let normalized = current < 0 ? current + 2 * .pi : current
                        v.flip = normalized
                        v.flipFrom = normalized
                        v.flipTo = down ? .pi : (normalized >= .pi ? 2 * .pi : 0)
                        v.flipElapsed = 0
                        v.flipping = true
                    }
                    v.faceDown = down
                }
                if wasHeld && !held {
                    v.settling = true
                }
                let stayedInPile: Bool = {
                    guard let previous = v.pile, let current = scene.cardPiles[id] else { return false }
                    return previous == current
                }()
                // Pending (settleOffsets hold) also covers cards that only slid inside their pile,
                // because the model holds every card whose rect changed. Those are still slides.
                // Compression only moves cards vertically inside their column. A same-pile
                // retarget that also moves sideways (cascade parents travelling across the
                // table) stays a flight.
                let verticalSlide = abs(card.center.x - v.target.center.x) < 0.5
                    || scene.pendingFlightCardIDs.contains(id)
                let samePileSlide = stayedInPile && !v.crossedPile && !held && v.dealLaunchOrder < 0
                    && v.arc?.isDealFlight != true && verticalSlide
                    && (simd_distance(v.target.center, card.center) > 0.5 || scene.pendingFlightCardIDs.contains(id))
                if held {
                    v.settling = false
                    v.reflowing = false
                    v.arc = nil
                    v.holdPosition = nil
                } else if samePileSlide {
                    // Sliding inside its own pile (compression spacing change): glide flat in the
                    // stationary pass, under any card that is flying between piles.
                    v.reflowing = true
                    v.arc = nil
                    v.holdPosition = nil
                } else if isReflow && simd_distance(v.target.center, card.center) > 0.5 {
                    // A card that is mid-flight between piles (arc, drop settle, pre-flight hold,
                    // or still travelling from an earlier move) keeps its flight when a layout
                    // reflow shifts its target, so it stays in the moving pass above the pile it
                    // lands on. Cards already gliding with the reflow stay flat.
                    let travellingFromEarlierMove = !v.reflowing
                        && simd_distance(SIMD2(v.x.value, v.y.value), v.target.center) > 0.05
                    let inFlight = v.arc != nil || v.settling
                        || scene.pendingFlightCardIDs.contains(id) || travellingFromEarlierMove
                    if inFlight {
                        v.reflowing = false
                    } else {
                        v.reflowing = true
                    }
                } else if flightOrder[id] != nil || scene.pendingFlightCardIDs.contains(id) {
                    v.reflowing = false
                }
                if v.arc?.isDealFlight == true, v.dealLaunchOrder >= 0, !held {
                    // A stock-row deal card keeps its scheduled deal flight when its target
                    // settles (for example when a settle offset clears); the flight follows
                    // the latest target center.
                } else if let scheduled = stockRow[id], let origin = stockRowOrigin, !held {
                    Self.armStockRowDeal(&v, card: card, origin: origin, scheduled: scheduled, down: down, soundCues: &soundCues)
                } else if let order = flightOrder[id], !held {
                    // Fly from where the card is drawn now toward the new target.
                    let from = SIMD2(v.x.value, v.y.value)
                    let delay = Float(order) * flightStep
                    v.arc = Self.makeArc(from: from, to: card.center, delay: delay, side: 1)
                    v.arcTravel = simd_distance(from, card.center)
                    if delay > 0 {
                        v.holdPosition = from
                    } else {
                        v.holdPosition = nil
                        v.arc?.started = true
                    }
                } else if v.arc != nil, v.arc?.isDealFlight != true, simd_distance(v.target.center, card.center) >= CardMotionTuning.arcMinTravel {
                    // Retargeted mid-flight by another move: drop the old arc.
                    v.arc = nil
                    v.holdPosition = nil
                }
                v.held = held
                v.target = card
                if snapAll {
                    snap(&v)
                }
                visuals[id] = v
            } else if dealAnimationArmed, let origin = scene.dealOrigin, let scheduled = dealSchedule[id] {
                var v = Visual()
                v.target = card
                v.held = held
                v.faceDown = down
                // Every dealt card waits at the stock face-down; face-up cards flip 3D on departure.
                v.flip = .pi
                v.flipping = false
                v.dealFlipPending = !down
                v.dealLaunchOrder = scheduled.launchOrder
                v.dealStage = scheduled.stage
                v.openingDealCard = true
                v.x.snap(to: origin.x)
                v.y.snap(to: origin.y)
                v.elevation.snap(to: 0)
                v.roll.snap(to: card.rotationZ)
                let delay = scheduled.delay
                var arc = Self.makeArc(from: origin, to: card.center, delay: delay, side: 1)
                arc.duration = scheduled.duration
                arc.started = false
                arc.reportsSound = true
                arc.isDealFlight = true
                v.arc = arc
                v.arcTravel = simd_distance(origin, card.center)
                v.holdPosition = origin
                if delay <= 0 {
                    v.holdPosition = nil
                    v.arc?.started = true
                    v.elevation.snap(to: 0.2)
                    if v.dealFlipPending {
                        v.flip = .pi
                        v.flipping = true
                        v.dealFlipPending = false
                    }
                    soundCues.append(.departure)
                }
                visuals[id] = v
            } else if !snapAll, !reduceMotion, let spawn = scene.spawnTransitions[id] {
                var v = Visual()
                v.target = card
                v.held = held
                v.faceDown = down
                if let scheduled = stockRow[id], let origin = stockRowOrigin {
                    Self.armStockRowDeal(&v, card: card, origin: origin, scheduled: scheduled, down: down, soundCues: &soundCues)
                    visuals[id] = v
                    continue
                }
                v.x.snap(to: spawn.origin.x)
                v.y.snap(to: spawn.origin.y)
                let delay = Float(spawnOrder) * spawnStep
                spawnOrder += 1
                if simd_distance(spawn.origin, card.center) >= CardMotionTuning.arcMinTravel {
                    v.arc = Self.makeArc(from: spawn.origin, to: card.center, delay: delay, side: 1)
                    v.arcTravel = simd_distance(spawn.origin, card.center)
                    if delay > 0 { v.holdPosition = spawn.origin } else { v.arc?.started = true }
                }
                v.roll.snap(to: card.rotationZ)
                v.tiltX.snap(to: 0)
                v.tiltY.snap(to: 0)
                let startFlip: Float = spawn.faceDown ? .pi : 0
                v.flip = startFlip
                if delay > 0, v.holdPosition != nil {
                    // Waiting spawned cards stay flat on the stock, face as they were before the
                    // move, behind the stationary cards, and only flip once they depart.
                    v.elevation.snap(to: 0)
                    v.flipping = false
                    v.dealFlipPending = spawn.faceDown != down
                    v.waitsAsSpawn = true
                    v.spawnWasFaceDown = spawn.faceDown
                } else {
                    v.elevation.snap(to: 0)
                    if spawn.faceDown != down {
                        v.flipFrom = startFlip
                        v.flipTo = down ? .pi : 2 * .pi
                        v.flipElapsed = 0
                        v.flipping = true
                    } else {
                        v.flipping = false
                    }
                }
                visuals[id] = v
            } else {
                var v = Visual()
                v.target = card
                v.held = held
                v.faceDown = down
                v.flip = Self.restFlip(card)
                snap(&v)
                visuals[id] = v
            }
        }
        for id in visuals.keys where !seen.contains(id) {
            visuals.removeValue(forKey: id)
        }
        if dragActive && !heldNow {
            // Released: tilt springs back to flat.
            pointerVelocity = .zero
            lastHeldCenter = nil
            lastHeldTime = nil
        }
        dragActive = heldNow
        syncSlotsAndDecorators(scene: scene, snapAll: snapAll)
    }

    private func slotKey(at index: Int, in scene: MetalTableScene) -> Int {
        if scene.slotPileIndices.indices.contains(index) {
            return scene.slotPileIndices[index]
        }
        return -(index + 1)
    }

    private func decoratorKey(_ decorator: TableDecorator, fallback index: Int) -> Int {
        decorator.pileIndex >= 0 ? decorator.pileIndex : -(index + 1)
    }

    private func syncSlotsAndDecorators(scene: MetalTableScene, snapAll: Bool) {
        var seenSlots = Set<Int>()
        for (index, slot) in scene.slots.enumerated() {
            let key = slotKey(at: index, in: scene)
            seenSlots.insert(key)
            if var sv = slotVisuals[key] {
                sv.target = slot
                if snapAll { sv.snap(to: slot) }
                slotVisuals[key] = sv
            } else {
                var sv = SlotVisual()
                sv.snap(to: slot)
                slotVisuals[key] = sv
            }
        }
        for key in slotVisuals.keys where !seenSlots.contains(key) {
            slotVisuals.removeValue(forKey: key)
        }

        var seenGlyphs = Set<Int>()
        for (index, glyph) in scene.slotGlyphs.enumerated() {
            let key = decoratorKey(glyph, fallback: index)
            seenGlyphs.insert(key)
            if var gv = slotGlyphVisuals[key] {
                gv.target = glyph
                if snapAll { gv.snap(to: glyph) }
                slotGlyphVisuals[key] = gv
            } else {
                slotGlyphVisuals[key] = DecoratorVisual(glyph)
            }
        }
        for key in slotGlyphVisuals.keys where !seenGlyphs.contains(key) {
            slotGlyphVisuals.removeValue(forKey: key)
        }

        var seenBadges = Set<Int>()
        for (index, badge) in scene.pileBadges.enumerated() {
            let key = decoratorKey(badge, fallback: index)
            seenBadges.insert(key)
            if var bv = pileBadgeVisuals[key] {
                bv.target = badge
                if snapAll { bv.snap(to: badge) }
                pileBadgeVisuals[key] = bv
            } else {
                pileBadgeVisuals[key] = DecoratorVisual(badge)
            }
        }
        for key in pileBadgeVisuals.keys where !seenBadges.contains(key) {
            pileBadgeVisuals.removeValue(forKey: key)
        }
    }

    private func snap(_ v: inout Visual) {
        v.x.snap(to: v.target.center.x)
        v.y.snap(to: v.target.center.y)
        v.elevation.snap(to: targetElevation(v))
        v.roll.snap(to: v.target.rotationZ)
        v.tiltX.snap(to: 0)
        v.tiltY.snap(to: 0)
        v.flip = Self.restFlip(v.target)
        v.flipping = false
        v.arc = nil
        v.holdPosition = nil
        v.dealFlipPending = false
        v.dealLaunchOrder = -1
        v.dealStage = 0
        v.openingDealCard = false
        v.waitsAsSpawn = false
        v.reflowing = false
    }

    private func updatePointerVelocity(time: CFTimeInterval, dt: Float) {
        guard dragActive else { return }
        // Leader = held card with stack index 0.
        guard let leader = visuals.values.first(where: { $0.held && $0.target.stackIndex <= 0 })
            ?? visuals.values.first(where: { $0.held }) else { return }
        let center = leader.target.center
        if let last = lastHeldCenter, let lastT = lastHeldTime {
            let d = Float(time - lastT)
            if d > 1e-4 {
                let instant = (center - last) / d
                let alpha = 1 - exp(-d / 0.03)
                pointerVelocity += (instant - pointerVelocity) * alpha
                lastHeldCenter = center
                lastHeldTime = time
            } else if dt > 0 {
                // Pointer stopped sending events: decay toward zero.
                pointerVelocity *= exp(-dt / 0.05)
            }
        } else {
            lastHeldCenter = center
            lastHeldTime = time
        }
    }

    private func integrate(dt: Float, reduce: Bool, pendingFlightIDs: Set<Int32>) {
        let vx = max(-1, min(1, pointerVelocity.x / CardMotionTuning.tiltSpeedScale))
        let vy = max(-1, min(1, pointerVelocity.y / CardMotionTuning.tiltSpeedScale))
        let tiltTargetY = vx * CardMotionTuning.maxTilt
        let tiltTargetX = -vy * CardMotionTuning.maxTilt
        let rollTarget = vx * CardMotionTuning.maxRoll

        // Integrate held cards first in strict ascending stackIndex order so trailing cards
        // always follow the leader's freshly integrated position with zero hash-order jitter.
        let heldOrder = visuals.compactMap { (id, v) -> (Int32, Int32)? in
            v.held ? (max(0, v.target.stackIndex), id) : nil
        }.sorted { $0.0 < $1.0 }
        let leaderID = heldOrder.first?.1
        let orderedIDs = heldOrder.map(\.1) + visuals.compactMap { (id, v) in v.held ? nil : id }

        for id in orderedIDs {
            guard var v = visuals[id] else { continue }
            if reduce {
                snap(&v)
                visuals[id] = v
                continue
            }
            guard dt > 0 else { continue }
            var stepDt = dt
            if var arc = v.arc {
                if arc.delay > 0 {
                    // Stagger: wait at the origin before leaving.
                    arc.delay -= dt
                    if arc.delay > 0 {
                        if let hold = v.holdPosition {
                            v.x.snap(to: hold.x)
                            v.y.snap(to: hold.y)
                        }
                        v.arc = arc
                        visuals[id] = v
                        continue
                    }
                    let leftover = -arc.delay
                    arc.delay = 0
                    arc.started = true
                    v.holdPosition = nil
                    v.elevation.snap(to: 0.2)
                    if v.waitsAsSpawn {
                        v.waitsAsSpawn = false
                        if v.dealFlipPending {
                            v.flipFrom = v.spawnWasFaceDown ? .pi : 0
                            v.flipTo = v.faceDown ? .pi : (v.flipFrom >= .pi ? 2 * .pi : .pi)
                            if v.faceDown && !v.spawnWasFaceDown { v.flipTo = .pi }
                            v.flip = v.flipFrom
                            v.flipElapsed = 0
                            v.flipping = true
                            v.dealFlipPending = false
                        }
                    } else if v.dealFlipPending {
                        v.flip = .pi
                        v.flipFrom = .pi
                        v.flipTo = 2 * .pi
                        v.flipElapsed = 0
                        v.flipping = true
                        v.dealFlipPending = false
                    }
                    if arc.reportsSound {
                        soundCues.append(.departure)
                    }
                    v.arc = arc
                    if leftover <= 0 {
                        visuals[id] = v
                        continue
                    }
                    stepDt = leftover
                }
                if arc.isDealFlight && arc.started {
                    arc.elapsed += stepDt
                    let p = min(1, arc.elapsed / max(0.001, arc.duration))
                    let eased = 1 - pow(1 - p, 2.2)
                    let pos = arc.origin + (v.target.center - arc.origin) * eased
                    v.x.snap(to: pos.x)
                    v.y.snap(to: pos.y)
                    arc.progress = p
                    if !v.faceDown {
                        let flipT = p * p * (3 - 2 * p)
                        v.flip = .pi + .pi * flipT
                        v.flipping = p < 1
                    }
                    if p >= 1 {
                        v.x.snap(to: v.target.center.x)
                        v.y.snap(to: v.target.center.y)
                        v.elevation.snap(to: v.target.elevation)
                        v.roll.snap(to: v.target.rotationZ)
                        v.tiltX.snap(to: 0)
                        v.tiltY.snap(to: 0)
                        v.flip = Self.restFlip(v.target)
                        v.flipping = false
                        v.dealLaunchOrder = -1
                        v.arc = nil
                        if arc.reportsSound { soundCues.append(.landing) }
                    } else {
                        let lift: Float = min(1, 0.35 + CardMotionTuning.arcLift * (4 * p * (1 - p)))
                        v.elevation.snap(to: lift)
                        v.arc = arc
                    }
                    visuals[id] = v
                    continue
                }
            }
            var tx = v.target.center.x
            var ty = v.target.center.y
            var response = v.settling ? CardMotionTuning.settleResponse : CardMotionTuning.travelResponse
            var damping = v.settling ? CardMotionTuning.settleDamping : CardMotionTuning.travelDamping
            if v.held {
                let index = max(0, v.target.stackIndex)
                response = min(
                    CardMotionTuning.dragResponse + CardMotionTuning.stackLagPerCard * Float(index),
                    CardMotionTuning.maxStackDragResponse
                )
                damping = CardMotionTuning.dragDamping
                if index > 0, let leaderID, let leader = visuals[leaderID] {
                    // Anchor trailing cards directly to the leader with bounded lag so tall
                    // stacks (Russian Solitaire / Yukon) stay cohesive instead of whipping.
                    tx = leader.x.value + (v.target.center.x - leader.target.center.x)
                    ty = leader.y.value + (v.target.center.y - leader.target.center.y)
                }
            }
            v.x.advance(toward: tx, dt: stepDt, response: response, dampingRatio: damping)
            v.y.advance(toward: ty, dt: stepDt, response: response, dampingRatio: damping)

            // Lift: in the hand, or while travelling / flipping (never during a layout reflow).
            var lift = targetElevation(v)
            let travel = hypot(v.x.value - v.target.center.x, v.y.value - v.target.center.y)
            if !v.held && !v.reflowing && travel > 1.5 { lift = max(lift, 0.55) }
            if v.flipping {
                let turn = abs(sin(v.flip))
                lift = max(lift, 0.35 + 0.5 * turn)
            }
            v.elevation.advance(toward: lift, dt: stepDt, response: CardMotionTuning.liftResponse, dampingRatio: 1)

            if v.held {
                v.tiltX.advance(toward: tiltTargetX, dt: stepDt, response: CardMotionTuning.tiltResponse, dampingRatio: 0.9)
                v.tiltY.advance(toward: tiltTargetY, dt: stepDt, response: CardMotionTuning.tiltResponse, dampingRatio: 0.9)
                v.roll.advance(toward: v.target.rotationZ + rollTarget, dt: stepDt, response: CardMotionTuning.tiltResponse, dampingRatio: 0.9)
            } else {
                v.tiltX.advance(toward: 0, dt: stepDt, response: CardMotionTuning.tiltResponse, dampingRatio: 1)
                v.tiltY.advance(toward: 0, dt: stepDt, response: CardMotionTuning.tiltResponse, dampingRatio: 1)
                v.roll.advance(toward: v.target.rotationZ, dt: stepDt, response: 0.18, dampingRatio: 1)
            }

            if v.flipping {
                v.flipElapsed += stepDt
                let t = min(1, v.flipElapsed / CardMotionTuning.flipDuration)
                let e = t * t * (3 - 2 * t)
                v.flip = v.flipFrom + (v.flipTo - v.flipFrom) * e
                if t >= 1 {
                    v.flip = v.flipTo.truncatingRemainder(dividingBy: 2 * .pi)
                    v.flipping = false
                }
            }

            if var arc = v.arc {
                arc.elapsed += stepDt
                let arrived = simd_distance(SIMD2(v.x.value, v.y.value), v.target.center) < 1.0
                _ = arrived
                // End only when the parabola and bow are back at zero, so the offset never pops.
                if arc.elapsed >= CardMotionTuning.arcDuration {
                    if arc.reportsSound { soundCues.append(.landing) }
                    v.arc = nil
                } else {
                    v.arc = arc
                }
            }

            // Snap tiny remainders so the table reaches exact rest and the link can pause.
            if !v.held && !v.flipping {
                if v.x.isSettled(at: v.target.center.x, positionTolerance: CardMotionTuning.positionTolerance, velocityTolerance: CardMotionTuning.velocityTolerance) { v.x.snap(to: v.target.center.x) }
                if v.y.isSettled(at: v.target.center.y, positionTolerance: CardMotionTuning.positionTolerance, velocityTolerance: CardMotionTuning.velocityTolerance) { v.y.snap(to: v.target.center.y) }
                if v.x.value == v.target.center.x && v.y.value == v.target.center.y {
                    // Keep settling armed while settleOffsets holds a dropped card at its
                    // release point so the subsequent settle does not spawn a parabolic arc.
                    if !pendingFlightIDs.contains(id) {
                        v.settling = false
                    }
                    v.reflowing = false
                    // A pre-flight hold keeps the card at its origin, which is not its destination yet.
                    if !pendingFlightIDs.contains(id) { v.crossedPile = false }
                    if v.arc == nil { v.dealLaunchOrder = -1 }
                    if abs(v.elevation.value - v.target.elevation) < 0.01 { v.elevation.snap(to: v.target.elevation) }
                    if abs(v.tiltX.value) < CardMotionTuning.angleTolerance { v.tiltX.snap(to: 0) }
                    if abs(v.tiltY.value) < CardMotionTuning.angleTolerance { v.tiltY.snap(to: 0) }
                    if abs(v.roll.value - v.target.rotationZ) < CardMotionTuning.angleTolerance { v.roll.snap(to: v.target.rotationZ) }
                }
            }
            visuals[id] = v
        }
        integrateSlotsAndDecorators(dt: dt, reduce: reduce)
    }

    private func integrateSlotsAndDecorators(dt: Float, reduce: Bool) {
        let p = CardMotionTuning.positionTolerance
        let v = CardMotionTuning.velocityTolerance
        let r = CardMotionTuning.travelResponse
        let d = CardMotionTuning.travelDamping
        for (key, var sv) in slotVisuals {
            if reduce {
                sv.snap(to: sv.target)
            } else if dt > 0 {
                sv.x.advance(toward: sv.target.center.x, dt: dt, response: r, dampingRatio: d)
                sv.y.advance(toward: sv.target.center.y, dt: dt, response: r, dampingRatio: d)
                sv.width.advance(toward: sv.target.size.x, dt: dt, response: r, dampingRatio: d)
                sv.height.advance(toward: sv.target.size.y, dt: dt, response: r, dampingRatio: d)
                sv.cornerRadius.advance(toward: sv.target.cornerRadius, dt: dt, response: r, dampingRatio: d)
                if sv.x.isSettled(at: sv.target.center.x, positionTolerance: p, velocityTolerance: v) { sv.x.snap(to: sv.target.center.x) }
                if sv.y.isSettled(at: sv.target.center.y, positionTolerance: p, velocityTolerance: v) { sv.y.snap(to: sv.target.center.y) }
                if sv.width.isSettled(at: sv.target.size.x, positionTolerance: p, velocityTolerance: v) { sv.width.snap(to: sv.target.size.x) }
                if sv.height.isSettled(at: sv.target.size.y, positionTolerance: p, velocityTolerance: v) { sv.height.snap(to: sv.target.size.y) }
                if sv.cornerRadius.isSettled(at: sv.target.cornerRadius, positionTolerance: p, velocityTolerance: v) { sv.cornerRadius.snap(to: sv.target.cornerRadius) }
            }
            slotVisuals[key] = sv
        }
        for (key, var gv) in slotGlyphVisuals {
            if reduce {
                gv.snap(to: gv.target)
            } else if dt > 0 {
                gv.x.advance(toward: gv.target.center.x, dt: dt, response: r, dampingRatio: d)
                gv.y.advance(toward: gv.target.center.y, dt: dt, response: r, dampingRatio: d)
                gv.scale.advance(toward: gv.target.scale, dt: dt, response: r, dampingRatio: d)
                if gv.x.isSettled(at: gv.target.center.x, positionTolerance: p, velocityTolerance: v) { gv.x.snap(to: gv.target.center.x) }
                if gv.y.isSettled(at: gv.target.center.y, positionTolerance: p, velocityTolerance: v) { gv.y.snap(to: gv.target.center.y) }
                if abs(gv.scale.value - gv.target.scale) < 0.002 { gv.scale.snap(to: gv.target.scale) }
            }
            slotGlyphVisuals[key] = gv
        }
        for (key, var bv) in pileBadgeVisuals {
            if reduce {
                bv.snap(to: bv.target)
            } else if dt > 0 {
                bv.x.advance(toward: bv.target.center.x, dt: dt, response: r, dampingRatio: d)
                bv.y.advance(toward: bv.target.center.y, dt: dt, response: r, dampingRatio: d)
                bv.scale.advance(toward: bv.target.scale, dt: dt, response: r, dampingRatio: d)
                if bv.x.isSettled(at: bv.target.center.x, positionTolerance: p, velocityTolerance: v) { bv.x.snap(to: bv.target.center.x) }
                if bv.y.isSettled(at: bv.target.center.y, positionTolerance: p, velocityTolerance: v) { bv.y.snap(to: bv.target.center.y) }
                if abs(bv.scale.value - bv.target.scale) < 0.002 { bv.scale.snap(to: bv.target.scale) }
            }
            pileBadgeVisuals[key] = bv
        }
    }

    /// Empty slots (including foundations) stepped in lockstep with card reflows.
    func activeSlots(for scene: MetalTableScene) -> [SlotInstance] {
        scene.slots.enumerated().map { index, slot in
            let key = slotKey(at: index, in: scene)
            return slotVisuals[key]?.current() ?? slot
        }
    }

    /// Empty-slot glyphs stepped in lockstep with their slots on sidebar toggle/resize.
    func activeSlotGlyphs(for scene: MetalTableScene) -> [TableDecorator] {
        scene.slotGlyphs.enumerated().map { index, glyph in
            let key = decoratorKey(glyph, fallback: index)
            guard let gv = slotGlyphVisuals[key] else { return glyph }
            var out = glyph
            out.center = SIMD2(gv.x.value, gv.y.value)
            out.scale = max(0.25, gv.scale.value)
            return out
        }
    }

    /// Pile count badges adjusted for the victory cascade: counts shrink as cards launch off
    /// each pile and disappear completely once a pile empties. During the opening deal the stock
    /// badge also counts the dealt cards that have not left the stock yet.
    func activePileBadges(for scene: MetalTableScene) -> [TableDecorator] {
        let stockAdjusted = stockDealBadges(adjusting: basePileBadges(for: scene), scene: scene)
        let wasteAdjusted = wasteDealBadges(adjusting: stockAdjusted, scene: scene)
        return wasteAdjusted.enumerated().map { index, badge in
            let key = decoratorKey(badge, fallback: index)
            guard let bv = pileBadgeVisuals[key] else { return badge }
            let dx = bv.x.value - bv.target.center.x
            let dy = bv.y.value - bv.target.center.y
            var out = badge
            out.center = SIMD2(badge.center.x + dx, badge.center.y + dy)
            out.scale = max(0.25, bv.scale.value)
            return out
        }
    }

    /// Waste cards of the opening deal (stage 2, dealt last) that have not landed yet.
    private func openingDealWasteCardsPending(scene: MetalTableScene) -> Int {
        guard visuals.values.contains(where: { $0.openingDealCard && $0.dealLaunchOrder >= 0 }) else { return 0 }
        var pending = 0
        for (id, plan) in scene.dealPlan where plan.stage == 2 {
            guard let v = visuals[id] else { pending += 1; continue }
            if v.dealLaunchOrder >= 0 { pending += 1 }
        }
        return pending
    }

    /// The waste count badge counts only cards that have landed during the opening deal
    /// (Draw 3 games deal three cards onto the waste last). Later stock draws already leave
    /// the drawn cards out of the badge until they land, through the landing marks.
    /// Like the resting badge, it stays hidden until two cards are there.
    private func wasteDealBadges(adjusting badges: [TableDecorator], scene: MetalTableScene) -> [TableDecorator] {
        guard scene.wastePileIndex >= 0 else { return badges }
        let pending = openingDealWasteCardsPending(scene: scene)
        guard pending > 0 else { return badges }
        var out: [TableDecorator] = []
        out.reserveCapacity(badges.count)
        for badge in badges {
            guard badge.style == .pileBadge, badge.pileIndex == scene.wastePileIndex else {
                out.append(badge)
                continue
            }
            let landed = (Int(badge.text) ?? 0) - pending
            guard landed > 1 else { continue }
            var updated = badge
            updated.text = "\(landed)"
            out.append(updated)
        }
        return out
    }

    /// Opening-deal cards that are still on the stock: waiting for their turn, or just launched
    /// but not yet moved off the stock position.
    private func openingDealCardsOnStock(origin: SIMD2<Float>) -> Int {
        var count = 0
        for v in visuals.values where v.openingDealCard && v.dealLaunchOrder >= 0 {
            if let arc = v.arc, arc.isWaiting {
                count += 1
                continue
            }
            let position = v.holdPosition ?? SIMD2(v.x.value, v.y.value)
            if simd_distance(position, origin) < 1.0 {
                count += 1
            }
        }
        return count
    }

    private func stockDealBadges(adjusting badges: [TableDecorator], scene: MetalTableScene) -> [TableDecorator] {
        guard scene.stockPileIndex >= 0, let origin = scene.dealOrigin else { return badges }
        let pending = openingDealCardsOnStock(origin: origin)
        guard pending > 0 else { return badges }
        var out = badges
        if let index = out.firstIndex(where: { $0.style == .pileBadge && $0.pileIndex == scene.stockPileIndex }) {
            let resting = Int(out[index].text) ?? 0
            out[index].text = "\(resting + pending)"
        } else if var badge = scene.emptyStockBadge {
            // The stock ends the deal empty, so it has no badge of its own yet.
            badge.text = "\(pending)"
            out.append(badge)
        }
        return out
    }

    private func basePileBadges(for scene: MetalTableScene) -> [TableDecorator] {
        let landedStacks = landedDealStackCounts(scene: scene)
        if !landedStacks.isEmpty {
            var out: [TableDecorator] = []
            for badge in scene.pileBadges {
                guard badge.pileIndex >= 0, let landed = landedStacks[badge.pileIndex] else {
                    out.append(badge)
                    continue
                }
                // Reserve badges show only the cards that have landed (hidden until two are there).
                guard landed > 1 else { continue }
                var updated = badge
                let full = scene.dealStackedPiles[badge.pileIndex]?.count ?? landed
                let delta = PileStackVolume.bottomThickness(for: full) - PileStackVolume.bottomThickness(for: landed)
                updated.text = "\(landed)"
                updated.center.y -= delta * badge.scale
                out.append(updated)
            }
            return out
        }
        guard (cascadeRunning || cascadeCompleted), cascade.hasPiles else {
            return scene.pileBadges
        }
        var out: [TableDecorator] = []
        out.reserveCapacity(scene.pileBadges.count)
        for badge in scene.pileBadges {
            if badge.pileIndex >= 0, cascade.cascadePileIndices.contains(badge.pileIndex) {
                let remaining = cascade.remainingCount(forPile: badge.pileIndex)
                guard remaining > 0 else { continue }
                var updated = badge
                updated.text = "\(remaining)"
                if let pile = cascade.pile(forIndex: badge.pileIndex) {
                    let stackBottom = PileStackVolume.bottomThickness(for: remaining) * pile.cardScale
                    updated.center.y = pile.badgeBaseY + stackBottom
                }
                out.append(updated)
            } else {
                out.append(badge)
            }
        }
        return out
    }

    private func updateCascade(scene: MetalTableScene, dt: Float, reduce: Bool) {
        if scene.won && !reduce {
            if !wonLast {
                cascadeCompleted = false
                cascade.start(
                    piles: scene.victoryPiles,
                    fallbackCards: scene.victoryCards,
                    canvas: scene.canvasSize,
                    seed: UInt64(truncatingIfNeeded: scene.dealSerial) &+ 1
                )
                cascadeRunning = !scene.victoryPiles.isEmpty || !scene.victoryCards.isEmpty
            } else if cascadeRunning {
                cascade.advance(dt: dt, canvas: scene.canvasSize)
                if cascade.isFinished {
                    // Keep cascadeCompleted = true with empty remainingByPile so emptied piles
                    // stay visibly empty while the display link pauses at 0% GPU.
                    cascadeRunning = false
                    cascadeCompleted = true
                }
            }
        } else if cascadeRunning || cascadeCompleted || !cascade.cards.isEmpty || cascade.hasPiles {
            cascade.reset()
            cascadeRunning = false
            cascadeCompleted = false
        }
        wonLast = scene.won && !reduce
    }

    /// During the opening deal, how many cards of each squarely stacked reserve pile have landed.
    /// Empty when no initial deal is running.
    private func landedDealStackCounts(scene: MetalTableScene) -> [Int: Int] {
        guard !scene.dealStackedPiles.isEmpty,
              visuals.values.contains(where: { $0.dealLaunchOrder >= 0 }) else { return [:] }
        var landed: [Int: Int] = [:]
        for (pile, ids) in scene.dealStackedPiles {
            landed[pile] = ids.filter { id in
                guard let v = visuals[id] else { return false }
                return v.dealLaunchOrder < 0
            }.count
        }
        return landed
    }

    private func compose(scene: MetalTableScene) -> [CardInstance] {
        let overrideCascadePiles = (cascadeRunning || cascadeCompleted) && cascade.hasPiles
        let landedStacks = overrideCascadePiles ? [:] : landedDealStackCounts(scene: scene)
        var keptEdges: [Int: Int] = [:]
        let dealActive = visuals.values.contains { $0.dealLaunchOrder >= 0 }
        var waitingDeal: [CardInstance] = []
        var stationary: [CardInstance] = []
        var movingDeal: [(stage: UInt8, launchOrder: Int, card: CardInstance)] = []
        var movingOther: [CardInstance] = []
        for card in scene.cards {
            if overrideCascadePiles {
                if card.cardID != CardInstance.noCardID, cascade.cascadeCardIDs.contains(card.cardID) {
                    continue
                }
                if (card.flags & (CardInstance.flagStackEdge | CardInstance.flagUnderStackFace)) != 0,
                   cascade.cascadePileIndices.contains(Int(card.stackIndex)) {
                    continue
                }
            }
            if !landedStacks.isEmpty, (card.flags & CardInstance.flagStackEdge) != 0,
               let landed = landedStacks[Int(card.stackIndex)] {
                // Reserve stack depth grows as its dealt cards land; nothing shows on the empty slot.
                let allowed = PileStackVolume.layerCount(for: landed)
                let kept = keptEdges[Int(card.stackIndex), default: 0]
                guard kept < allowed else { continue }
                keptEdges[Int(card.stackIndex)] = kept + 1
                var edge = card
                edge.motionPad = Float(landed)
                stationary.append(edge)
                continue
            }
            if !landedStacks.isEmpty, (card.flags & CardInstance.flagUnderStackFace) != 0,
               let landed = landedStacks[Int(card.stackIndex)], landed < 2 {
                continue
            }
            guard card.cardID != CardInstance.noCardID, let v = visuals[card.cardID] else {
                var passthrough = card
                if (card.flags & (CardInstance.flagStackEdge | CardInstance.flagUnderStackFace)) != 0 {
                    let pile = Int(card.stackIndex)
                    if let sv = slotVisuals[pile] {
                        passthrough.center += SIMD2(sv.x.value - sv.target.center.x, sv.y.value - sv.target.center.y)
                    } else if let ref = visuals.values.first(where: { $0.reflowing && scene.cardPiles[$0.target.cardID] == pile }) {
                        passthrough.center += SIMD2(ref.x.value - ref.target.center.x, ref.y.value - ref.target.center.y)
                    }
                }
                if (passthrough.flags & CardInstance.flagMoving) != 0 { movingOther.append(passthrough) } else { stationary.append(passthrough) }
                continue
            }
            var out = card
            if let arc = v.arc, arc.isWaiting, v.dealLaunchOrder >= 0 || (v.waitsAsSpawn && v.holdPosition != nil) {
                // Waiting dealt cards stay flat and face-down at the stock behind stationary cards,
                // never showing face-up on top of the stock or floating above earlier launchers.
                out.center = v.holdPosition ?? SIMD2(v.x.value, v.y.value)
                out.elevation = 0
                out.rotationZ = card.rotationZ
                out.tiltX = 0
                out.tiltY = 0
                if v.dealLaunchOrder >= 0 || v.spawnWasFaceDown {
                    out.flipAngle = .pi
                    out.sliceIndex = CardSliceLayout.backSlice
                    out.overlaySlice = CardInstance.noOverlay
                } else {
                    out.flipAngle = v.flip
                }
                out.flags &= ~CardInstance.flagMoving
                waitingDeal.append(out)
                continue
            }
            out.center = SIMD2(v.x.value, v.y.value)
            out.elevation = max(card.elevation, min(1, v.elevation.value))
            if var arc = v.arc, !arc.isWaiting, arc.started {
                if !arc.isDealFlight {
                    let left = simd_distance(SIMD2(v.x.value, v.y.value), card.center)
                    arc.progress = v.arcTravel > 1 ? min(1, max(0, 1 - left / v.arcTravel)) : 1
                    out.elevation = min(1, out.elevation + CardMotionTuning.arcLift * arc.parabola)
                }
                out.center += arc.lateralOffset
            }
            out.rotationZ = v.roll.value
            out.tiltX = v.tiltX.value
            out.tiltY = v.tiltY.value
            out.flipAngle = v.flip
            let travel = hypot(v.x.value - card.center.x, v.y.value - card.center.y)
            let isDealtCard = v.dealLaunchOrder >= 0
            let inMotion: Bool
            if isDealtCard {
                // An active sequential deal card stays strictly in the moving layer above every
                // stationary/landed card until its duration completes and it snaps to rest.
                inMotion = v.held || v.flipping || (v.arc?.isDealFlight == true && v.arc?.started == true) || travel >= 0.05
            } else if dealActive && !v.held && !v.flipping && travel <= 0.05 {
                // While a deal is active, stationary non-dealt cards (such as the stock top card)
                // stay strictly in the stationary layer below every peeling/flying deal card.
                inMotion = false
            } else {
                // The scene keeps a card in the flight layer until the raise timer ends
                // (flightHold, 0.70 s), which is after the card has visually landed.
                // Lighting must not stay in the moving state for that tail: once the card
                // has reached its slot and is not held or flipping, it is at rest.
                // During a pre-flight settleOffsets hold, keep the card in the moving pass so
                // it never flashes behind stationary piles before its spring launches.
                // A pending hold keeps a real flight above the table, but a card that only slid
                // inside its own pile (tall-column compression) is held the same way and must
                // stay in the stationary pass.
                let stayedInPile = v.pile != nil && scene.cardPiles[card.cardID] == v.pile
                let isPendingFlight = scene.pendingFlightCardIDs.contains(card.cardID)
                    && !(stayedInPile && !v.crossedPile && !v.held && v.dealLaunchOrder < 0)
                inMotion = v.held || v.flipping || isPendingFlight || (!v.reflowing && travel > 0.05)
            }
            if v.flipping {
                // Mid-flip the covered-suit overlay would show on the wrong side.
                out.overlaySlice = CardInstance.noOverlay
            }
            if inMotion {
                out.flags |= CardInstance.flagMoving
                if isDealtCard {
                    movingDeal.append((v.dealStage, v.dealLaunchOrder, out))
                } else {
                    movingOther.append(out)
                }
            } else {
                out.flags &= ~CardInstance.flagMoving
                stationary.append(out)
            }
        }
        if overrideCascadePiles {
            stationary.append(contentsOf: cascade.stationaryPileInstances())
        }
        if movingDeal.count > 1 {
            // Stage 0 < Stage 1 < Stage 2; within a stage, earlier launchers (lower launchOrder)
            // draw ABOVE later launchers so every card visibly peels off the TOP of the stock deck.
            movingDeal.sort { lhs, rhs in
                if lhs.stage != rhs.stage { return lhs.stage < rhs.stage }
                return lhs.launchOrder > rhs.launchOrder
            }
        }
        var composed = waitingDeal + stationary + movingDeal.map(\.card) + movingOther + cascade.instances()
        restoreLandedStackVolume(scene: scene, cards: &composed)
        liftLandedCascadeChildren(scene: scene, cards: &composed)
        return composed
    }

    /// A multi-card flight (undo, redo, click moves, drop settle) staggers its cards, so the
    /// lower cards of a cascade can land while the cards above them are still flying. The
    /// landed children lose `flagMoving` and would be drawn in the stationary pass, under
    /// every card still in flight, so their still-flying parents painted over them.
    /// Such a landed child is moved into the moving section, right after the nearest cascade
    /// card above it, and flagged `flagDrawWithMoving` so the renderer keeps it there without
    /// changing its resting lighting. Cascade order comes from the scene order (layout z).
    private func liftLandedCascadeChildren(scene: MetalTableScene, cards: inout [CardInstance]) {
        guard cards.contains(where: { ($0.flags & CardInstance.flagMoving) != 0 }) else { return }
        var rank: [Int32: Int] = [:]
        var sceneCenter: [Int32: SIMD2<Float>] = [:]
        for (index, card) in scene.cards.enumerated() where card.cardID != CardInstance.noCardID {
            if rank[card.cardID] == nil {
                rank[card.cardID] = index
                sceneCenter[card.cardID] = card.center
            }
        }
        // Deal flights (opening deal, stock draws, Spider rows) have their own peel order and
        // waiting cards that must stay behind the stock, so they never take part here.
        func isDealCard(_ id: Int32) -> Bool {
            guard let v = visuals[id] else { return false }
            // `openingDealCard` stays set after an opening-deal card has landed, so it must not
            // count here: otherwise every card dealt at the start stays excluded from cascade
            // ordering for the rest of the deal, and a landed child can flash under its
            // still-flying parent on undo / redo. Only cards still waiting or flying in a deal do.
            return v.dealLaunchOrder >= 0 || v.waitsAsSpawn || v.arc?.isDealFlight == true
        }
        func isCascadeCard(_ card: CardInstance) -> Bool {
            card.cardID != CardInstance.noCardID
                && (card.flags & (CardInstance.flagHeld | CardInstance.flagStackEdge | CardInstance.flagUnderStackFace)) == 0
                && rank[card.cardID] != nil
                && !isDealCard(card.cardID)
        }
        // Same cascade: when logical pile IDs are present, require identical pile membership so
        // cards flying to/from another pile (e.g. a foundation above a tableau column) never lift
        // unrelated stationary cards. Fall back to column X only for synthetic test scenes.
        func sameColumn(_ a: CardInstance, _ b: CardInstance) -> Bool {
            let pa = scene.cardPiles[a.cardID]
            let pb = scene.cardPiles[b.cardID]
            if let pa, let pb {
                return pa == pb
            }
            // A live scene records pile IDs. If only one card has one, the other is not a
            // cascade neighbor: matching by X would lift the tableau card sitting under the
            // waste whenever a stock draw flies onto the waste.
            if !scene.cardPiles.isEmpty {
                return false
            }
            guard let ca = sceneCenter[a.cardID], let cb = sceneCenter[b.cardID] else { return false }
            return abs(ca.x - cb.x) < a.size.x * 0.45
        }
        // Pile order inside a column. Layout z follows the pile, but a card the model still marks
        // flying sorts into the flight band, after cards of the same pile that already landed, so
        // scene order alone can put a landed child before its flying parent. Down the column the
        // scene y grows, and a flight offset moves a whole cascade together, so order by scene y
        // and fall back to scene order for cards that share a y (stacked piles).
        func pileOrder(_ a: Int32, _ b: Int32) -> Bool {
            if let pa = scene.cardPiles[a], let pb = scene.cardPiles[b], pa == pb,
               let ia = scene.cardPileIndices[a], let ib = scene.cardPileIndices[b], ia != ib {
                return ia < ib
            }
            let ya = scene.cardRestingY[a] ?? sceneCenter[a]?.y ?? 0
            let yb = scene.cardRestingY[b] ?? sceneCenter[b]?.y ?? 0
            if abs(ya - yb) > 0.5 { return ya < yb }
            return (rank[a] ?? 0) < (rank[b] ?? 0)
        }
        func restsStrictlyBelow(_ candidate: Int32, _ anchor: Int32) -> Bool {
            if let pa = scene.cardPiles[candidate], let pb = scene.cardPiles[anchor], pa == pb,
               let ic = scene.cardPileIndices[candidate], let ia = scene.cardPileIndices[anchor] {
                guard ic > ia else { return false }
            }
            guard let yc = scene.cardRestingY[candidate] ?? sceneCenter[candidate]?.y,
                  let ya = scene.cardRestingY[anchor] ?? sceneCenter[anchor]?.y else { return false }
            return yc > ya + 0.5
        }
        func inMovingPass(_ card: CardInstance) -> Bool {
            (card.flags & CardInstance.movingPassMask) != 0
        }
        // Work by card identity: indices shift as landed children are moved.
        // Current overlap is deliberately not required: during a rapid undo/redo the cards above
        // are still far from the column while the cards below have already settled there, and a
        // settled child must still be drawn above its parents once they fly back over it.
        let candidates = cards.filter { card in
            isCascadeCard(card) && !inMovingPass(card)
        }.map(\.cardID).sorted(by: pileOrder)
        for candidateID in candidates {
            guard let candidate = cards.firstIndex(where: { $0.cardID == candidateID && !inMovingPass($0) }) else { continue }
            let child = cards[candidate]
            // Nearest cascade card above this one in pile order that is in the moving pass.
            // The child must rest strictly below that card: a vertical cascade offsets each
            // child downward, while stacked piles (waste, stock, foundations) share one resting
            // position, so a buried waste card is never lifted over an incoming dealt card.
            var anchorID: Int32?
            for other in cards where other.cardID != candidateID && isCascadeCard(other) {
                guard inMovingPass(other),
                      restsStrictlyBelow(candidateID, other.cardID),
                      pileOrder(other.cardID, candidateID),
                      sameColumn(child, other) else { continue }
                if let current = anchorID, !pileOrder(current, other.cardID) { continue }
                anchorID = other.cardID
            }
            guard let anchorID else { continue }
            var lifted = child
            lifted.flags |= CardInstance.flagDrawWithMoving
            cards.remove(at: candidate)
            guard let anchorNow = cards.firstIndex(where: { $0.cardID == anchorID && inMovingPass($0) }) else {
                cards.insert(child, at: min(candidate, cards.count))
                continue
            }
            cards.insert(lifted, at: anchorNow + 1)
        }
        // Moving-pass cards of one column can still be out of pile order when the scene sorted a
        // landed-but-still-travelling child before its flying parent. Put each column's moving-pass
        // cards back into pile order within the slots they already occupy.
        var columns: [[Int]] = []
        var columnPiles: [Int?] = []
        var columnX: [Float] = []
        for (index, card) in cards.enumerated() where isCascadeCard(card) && inMovingPass(card) {
            let pile = scene.cardPiles[card.cardID]
            guard let x = sceneCenter[card.cardID]?.x else { continue }
            if let pile, let ci = columnPiles.firstIndex(where: { $0 == pile }) {
                columns[ci].append(index)
            } else if pile == nil, let ci = columnX.indices.first(where: { columnPiles[$0] == nil && abs(columnX[$0] - x) < card.size.x * 0.45 }) {
                columns[ci].append(index)
            } else {
                columnPiles.append(pile)
                columnX.append(x)
                columns.append([index])
            }
        }
        for slots in columns where slots.count > 1 {
            let members = slots.map { cards[$0] }
            let sorted = members.sorted { pileOrder($0.cardID, $1.cardID) }
            for (slot, card) in zip(slots.sorted(), sorted) {
                cards[slot] = card
            }
        }
    }

    /// Stack edges and their resting counts are built from cards the model still marks
    /// unlanded until the raise timer (flightHold) expires. Once a flight card has reached
    /// its slot, include it in that pile's thickness so the shadow and glass depth appear
    /// on landing instead of when the timer ends.
    private func restoreLandedStackVolume(scene: MetalTableScene, cards: inout [CardInstance]) {
        let landedFlightIDs: Set<Int32> = Set(scene.cards.compactMap { card in
            guard card.cardID != CardInstance.noCardID,
                  (card.flags & CardInstance.flagMoving) != 0,
                  (card.flags & CardInstance.flagHeld) == 0,
                  let v = visuals[card.cardID] else { return nil }
            if v.held || v.flipping { return nil }
            if v.dealLaunchOrder >= 0 { return nil }
            if let arc = v.arc, arc.isWaiting || !arc.started { return nil }
            let travel = hypot(v.x.value - card.center.x, v.y.value - card.center.y)
            guard travel <= 0.05 else { return nil }
            return card.cardID
        })
        guard !landedFlightIDs.isEmpty else { return }

        // Occupied stock and waste slots are not in scene.slots (only empty outlines and
        // foundations are). Locate stacked piles from their edge slices, and otherwise from
        // the landed card itself when it sits on a square stack rather than a fanned column.
        var piles: [(center: SIMD2<Float>, landed: [CardInstance])] = []
        for card in cards where landedFlightIDs.contains(card.cardID) {
            guard (card.flags & (CardInstance.flagStackEdge | CardInstance.flagUnderStackFace)) == 0 else { continue }
            if isFannedColumnCard(card, in: cards) { continue }
            let center = stackCenter(near: card, in: cards) ?? card.center
            if let idx = piles.firstIndex(where: { hypot($0.center.x - center.x, $0.center.y - center.y) < 8 }) {
                piles[idx].landed.append(card)
            } else {
                piles.append((center, [card]))
            }
        }

        for pile in piles {
            var edgeIndices: [Int] = []
            var encoded = 0
            for (i, card) in cards.enumerated() where (card.flags & CardInstance.flagStackEdge) != 0 {
                let dx = abs(card.center.x - pile.center.x)
                let dy = abs(card.center.y - pile.center.y)
                if dx < card.size.x * 0.55 && dy < card.size.y * 0.55 {
                    edgeIndices.append(i)
                    encoded = max(encoded, Int(card.motionPad.rounded()))
                }
            }
            if edgeIndices.isEmpty {
                let others = cards.filter { other in
                    guard other.cardID != CardInstance.noCardID || (other.flags & CardInstance.flagUnderStackFace) != 0 else { return false }
                    guard (other.flags & (CardInstance.flagStackEdge | CardInstance.flagUnderStackFace)) == 0 || (other.flags & CardInstance.flagUnderStackFace) != 0 else { return false }
                    guard !pile.landed.contains(where: { $0.cardID == other.cardID }) else { return false }
                    return abs(other.center.x - pile.center.x) < other.size.x * 0.35 && abs(other.center.y - pile.center.y) < other.size.y * 0.35
                }
                // A face already resting on the slot means the pile had at least one card.
                // An under-stack face means at least two cards were already counted below the top.
                encoded = others.isEmpty ? 0 : 1
                if others.contains(where: { ($0.flags & CardInstance.flagUnderStackFace) != 0 }) {
                    encoded = max(encoded, 2)
                }
            }
            let desired = encoded + pile.landed.count
            let wantLayers = PileStackVolume.layerCount(for: desired)
            if wantLayers == edgeIndices.count {
                for i in edgeIndices { cards[i].motionPad = Float(max(desired, encoded)) }
                continue
            }
            let sample = pile.landed[0]
            let pileIndex = edgeIndices.first.map { Int(cards[$0].stackIndex) } ?? -1
            let glassEdge = edgeIndices.first.map { (cards[$0].flags & CardInstance.flagGlassEdge) != 0 }
                ?? cards.contains { ($0.flags & CardInstance.flagGlassEdge) != 0 }
            let replacement = PileStackVolume.makeEdgeSlices(
                slotCenter: pile.center,
                cardSize: sample.size,
                cornerRadius: sample.cornerRadius,
                cardScale: sample.cardScale,
                restingCount: desired,
                pileIndex: pileIndex
            ).map { slice -> CardInstance in
                var slice = slice
                if glassEdge { slice.flags |= CardInstance.flagGlassEdge }
                slice.motionPad = Float(desired)
                return slice
            }
            for i in edgeIndices.reversed() { cards.remove(at: i) }
            let insertAt = cards.firstIndex { ($0.flags & CardInstance.flagStackEdge) == 0 } ?? 0
            cards.insert(contentsOf: replacement, at: min(insertAt, cards.count))
        }
    }

    /// Tableau columns fan vertically, so a landed card there has neighbors offset in Y.
    /// Square stacks (stock, waste, foundations, reserves) share one center.
    private func isFannedColumnCard(_ card: CardInstance, in cards: [CardInstance]) -> Bool {
        for other in cards {
            guard other.cardID != card.cardID else { continue }
            guard (other.flags & (CardInstance.flagStackEdge | CardInstance.flagUnderStackFace)) == 0 else { continue }
            guard other.cardID != CardInstance.noCardID else { continue }
            let dx = abs(other.center.x - card.center.x)
            let dy = abs(other.center.y - card.center.y)
            if dx < card.size.x * 0.35 && dy > card.size.y * 0.08 && dy < card.size.y * 0.85 {
                return true
            }
        }
        return false
    }

    private func stackCenter(near card: CardInstance, in cards: [CardInstance]) -> SIMD2<Float>? {
        var best: SIMD2<Float>?
        var bestDist = Float.greatestFiniteMagnitude
        for edge in cards where (edge.flags & CardInstance.flagStackEdge) != 0 {
            let dx = card.center.x - edge.center.x
            let dy = card.center.y - edge.center.y
            let dist = hypot(dx, dy)
            if abs(dx) < card.size.x * 0.9 && abs(dy) < card.size.y * 0.55 && dist < bestDist {
                bestDist = dist
                best = edge.center
            }
        }
        guard let best else { return nil }
        // Edge slices are offset down-right from the slot center. Recover the slot from the
        // nearest face instead when a resting face shares the pile.
        for face in cards {
            guard (face.flags & (CardInstance.flagStackEdge | CardInstance.flagUnderStackFace)) == 0 else { continue }
            if abs(face.center.x - card.center.x) < card.size.x * 0.9 && abs(face.center.y - card.center.y) < card.size.y * 0.2 {
                if face.cardID != card.cardID { return face.center }
            }
        }
        return SIMD2(best.x - PileStackVolume.stepX * card.cardScale, best.y - PileStackVolume.stepY * card.cardScale)
    }
}

// MARK: - Victory cascade

/// Classic solitaire bouncing cards: cards launch from the foundations with an upward and sideways
/// velocity, fall under gravity, bounce off the floor with restitution, and leave a trail of
/// stamped copies. Runs a finite time, then reports finished so the display link can pause.
struct VictoryCascade: Sendable {
    struct Card: Sendable {
        var position: SIMD2<Float>
        var velocity: SIMD2<Float>
        var template: CardInstance
        /// Ring buffer of recent positions with the cascade time they were stamped.
        var trail: [(position: SIMD2<Float>, time: Float)] = []
        var alive = true
    }

    private struct PendingLaunch: Sendable {
        var time: Float
        var pileIndex: Int
        var card: CardInstance
    }

    private(set) var cards: [Card] = []
    private(set) var piles: [VictoryPile] = []
    private(set) var remainingByPile: [Int: [CardInstance]] = [:]
    private(set) var cascadeCardIDs: Set<Int32> = []
    private(set) var cascadePileIndices: Set<Int> = []
    /// Card IDs in exact launch order (top-down round-robin across piles).
    private(set) var launchedOrder: [Int32] = []
    private var pending: [PendingLaunch] = []
    private var elapsed: Float = 0
    private var lastLaunchTime: Float = 0
    private var rng: UInt64 = 0x9E37_79B9_7F4A_7C15
    private(set) var bounces = 0
    /// Distance between trail stamps, in points.
    static let trailSpacing: Float = 16
    /// Ring buffer size: ghost stamps kept per bouncing card (bounded, so the instance
    /// count stays tiny even with every foundation launching).
    static let maxTrail = 6
    /// Seconds a ghost stamp takes to fade out.
    static let trailLifetime: Float = 0.55

    var hasPiles: Bool { !piles.isEmpty }

    var isFinished: Bool {
        pending.isEmpty && cards.allSatisfy { !$0.alive } && elapsed > 0
    }

    func remainingCount(forPile pileIndex: Int) -> Int {
        remainingByPile[pileIndex]?.count ?? 0
    }

    func pile(forIndex pileIndex: Int) -> VictoryPile? {
        piles.first { $0.pileIndex == pileIndex }
    }

    mutating func reset() {
        cards = []
        piles = []
        remainingByPile = [:]
        cascadeCardIDs = []
        cascadePileIndices = []
        launchedOrder = []
        pending = []
        elapsed = 0
        lastLaunchTime = 0
        bounces = 0
    }

    private mutating func random() -> Float {
        rng ^= rng << 13
        rng ^= rng >> 7
        rng ^= rng << 17
        return Float(rng % 10_000) / 10_000
    }

    /// Starts a strict top-down round-robin cascade across piles (K -> Q -> J -> ... -> A),
    /// peeling cards off each pile as they launch. Falls back to fallbackCards for tests
    /// that supply anonymous launcher lists without pile metadata.
    mutating func start(
        piles victoryPiles: [VictoryPile] = [],
        fallbackCards launchers: [CardInstance] = [],
        canvas: SIMD2<Float>,
        seed: UInt64
    ) {
        reset()
        rng = (seed &* 0x2545_F491_4F6C_DD1D) | 1
        _ = canvas
        if !victoryPiles.isEmpty {
            piles = victoryPiles
            var ordered: [(pileIndex: Int, card: CardInstance)] = []
            for p in victoryPiles {
                remainingByPile[p.pileIndex] = p.cards
                cascadePileIndices.insert(p.pileIndex)
                for c in p.cards where c.cardID != CardInstance.noCardID {
                    cascadeCardIDs.insert(c.cardID)
                }
            }
            let deepest = victoryPiles.map { $0.cards.count }.max() ?? 0
            for depth in 0..<deepest {
                for p in victoryPiles {
                    let i = p.cards.count - 1 - depth
                    guard i >= 0 else { continue }
                    ordered.append((p.pileIndex, p.cards[i]))
                }
            }
            let step: Float = ordered.count <= 52 ? 0.13 : min(0.13, 9.0 / Float(max(1, ordered.count)))
            for (i, item) in ordered.enumerated() {
                pending.append(PendingLaunch(time: Float(i) * step, pileIndex: item.pileIndex, card: item.card))
            }
            lastLaunchTime = ordered.isEmpty ? 0 : Float(ordered.count - 1) * step
        } else if !launchers.isEmpty {
            let step: Float = 0.14
            for (i, card) in launchers.enumerated() {
                pending.append(PendingLaunch(time: Float(i) * step, pileIndex: -1, card: card))
            }
            lastLaunchTime = Float(launchers.count - 1) * step
        }
    }

    mutating func advance(dt: Float, canvas: SIMD2<Float>) {
        guard dt > 0 else { return }
        // Fixed substeps keep the bounce identical at 60 and 120 Hz.
        let h: Float = 1.0 / 240.0
        var remaining = dt
        while remaining > 1e-6 {
            let step = min(h, remaining)
            substep(step, canvas: canvas)
            remaining -= step
        }
    }

    private mutating func substep(_ dt: Float, canvas: SIMD2<Float>) {
        elapsed += dt
        while let next = pending.first, next.time <= elapsed {
            pending.removeFirst()
            if next.pileIndex >= 0, var stack = remainingByPile[next.pileIndex], !stack.isEmpty {
                stack.removeLast()
                remainingByPile[next.pileIndex] = stack
            }
            if next.card.cardID != CardInstance.noCardID {
                launchedOrder.append(next.card.cardID)
            }
            var template = next.card
            template.flags = CardInstance.flagMoving
            template.cardID = CardInstance.noCardID
            template.elevation = 0.5
            template.rotationZ = 0
            template.overlaySlice = CardInstance.noOverlay
            template.flipAngle = 0
            template.tiltX = 0
            template.tiltY = 0
            template.stackIndex = -1
            template.sliceIndex = template.faceSlice
            let dir: Float = random() < 0.5 ? -1 : 1
            let vx = dir * (180 + random() * 280)
            let vy = -(380 + random() * 360)
            cards.append(Card(position: template.center, velocity: SIMD2(vx, vy), template: template))
        }
        let floor = canvas.y
        for i in cards.indices where cards[i].alive {
            cards[i].velocity.y += CardMotionTuning.cascadeGravity * dt
            cards[i].position += cards[i].velocity * dt
            let halfH = cards[i].template.size.y / 2
            if cards[i].position.y + halfH >= floor && cards[i].velocity.y > 0 {
                cards[i].position.y = floor - halfH
                cards[i].velocity.y = -cards[i].velocity.y * CardMotionTuning.cascadeRestitution
                bounces += 1
            }
            if let last = cards[i].trail.last {
                if simd_distance(last.position, cards[i].position) >= Self.trailSpacing {
                    cards[i].trail.append((cards[i].position, elapsed))
                    if cards[i].trail.count > Self.maxTrail { cards[i].trail.removeFirst() }
                }
            } else {
                cards[i].trail.append((cards[i].position, elapsed))
            }
            // Drop ghosts that have fully faded.
            cards[i].trail.removeAll { elapsed - $0.time > Self.trailLifetime }
            let halfW = cards[i].template.size.x / 2
            if cards[i].position.x + halfW < 0 || cards[i].position.x - halfW > canvas.x {
                cards[i].alive = false
            }
        }
        cards.removeAll { !$0.alive }
        // Only apply a safety cutoff AFTER every single card has launched, so no card is ever left behind.
        if pending.isEmpty && elapsed >= lastLaunchTime + 6.0 {
            cards.removeAll()
        }
    }

    /// Stationary stack-edge slices and unlaunched top cards for every cascade pile.
    /// Emits nothing for a pile once all of its cards have launched.
    func stationaryPileInstances() -> [CardInstance] {
        var out: [CardInstance] = []
        for p in piles {
            let remaining = remainingByPile[p.pileIndex] ?? []
            guard !remaining.isEmpty else { continue }
            if p.isSingleRectStack {
                let edges = PileStackVolume.makeEdgeSlices(
                    slotCenter: p.slotCenter,
                    cardSize: p.cardSize,
                    cornerRadius: p.cornerRadius,
                    cardScale: p.cardScale,
                    restingCount: remaining.count,
                    pileIndex: p.pileIndex
                )
                out.append(contentsOf: edges)
                if var top = remaining.last {
                    top.flags &= ~CardInstance.flagMoving
                    top.elevation = 0
                    out.append(top)
                }
            } else {
                for var c in remaining {
                    c.flags &= ~CardInstance.flagMoving
                    c.elevation = 0
                    out.append(c)
                }
            }
        }
        return out
    }

    /// Fading ghost stamps first (oldest faintest), then the flying card on top of its own trail.
    func instances() -> [CardInstance] {
        var out: [CardInstance] = []
        for card in cards {
            let ghosts = card.trail.filter { simd_distance($0.position, card.position) >= Self.trailSpacing * 0.5 }
            for ghost in ghosts {
                let age = max(0, elapsed - ghost.time) / Self.trailLifetime
                let alpha = max(0, 1 - age) * 0.55
                guard alpha > 0.02 else { continue }
                var inst = card.template
                inst.center = ghost.position
                inst.elevation = 0
                inst.opacity = alpha
                out.append(inst)
            }
        }
        for card in cards {
            var inst = card.template
            inst.center = card.position
            out.append(inst)
        }
        return out
    }

    /// Ghost stamps currently alive across all bouncing cards. Tests read this.
    var trailInstanceCount: Int {
        instances().filter { $0.opacity < 0.999 }.count
    }
}
