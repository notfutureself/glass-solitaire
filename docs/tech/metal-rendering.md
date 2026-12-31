# Metal rendering

## Views and renderer

- `Sources/GlassSolitaireApp/Metal/MetalTableView.swift`: `MetalTableNSView`, driven by `CAMetalDisplayLink`.
- `Sources/GlassSolitaireApp/Metal/MetalTableRenderer.swift`: pipelines, samplers, and the offscreen rendering used by tests.
- `Sources/GlassSolitaireApp/Shaders/CardTableShaders.metal`: felt, slots, cards, decorators, Dual Kawase blur, Liquid Glass cards, and the ray-traced table. Open backgrounds (`patternKind` 8 Sky and 9 Sea Sky) skip the metallic card sheen and the vignette.

Card textures are a 2D array with mipmaps (`CardTextureAtlas`). The card sampler uses linear min, mag, and mip filtering.

## Frisco Liquid Glass

Face-up Frisco cards are drawn by `liquidGlassCardFragment`.

Suit and number bloom uses two mip samples (levels 2.3 and 3.4) around the ink. The ink itself is the foreground alpha.

The ink coverage mask, `gemMask`, turns partial texture alpha into the colored Liquid Glass. Since v1.1.2 it is computed before the gem lighting:

- `inkFootprint = fwidth(ink)`
- `inkAA = clamp(inkFootprint * 1.6, 0.12, 0.34)`
- `gemMask = smoothstep(max(0.005, 0.10 - inkAA), min(0.88, 0.62 + inkAA), ink)`

v1.1.1 used `inkAA = max(fwidth(ink) * 0.75, 0.06)` and `smoothstep(max(0.01, 0.16 - inkAA), min(0.72, 0.56 + inkAA), ink)`. That ramp still hardened thin court linework, so the bright fringe around the K, the inner frame, the sword, and hair or beard strokes looked stair-stepped.

Thin strokes also made the alpha-gradient normal flip between pixels, which sparkled the gem rim and specular. v1.1.2 measures that with the same footprint:

- `thinInk = smoothstep(0.05, 0.28, inkFootprint)`
- `rimCalm = mix(1.0, 0.22, thinInk)`
- `specCalm = mix(1.0, 0.30, thinInk)`

`rimCalm` scales the tight rim on the onyx, ruby, and court-art glass. `specCalm` scales `gemSpec` on those three. Broad filled areas keep the full rim. The raised contact line `raiseEdge` is unchanged.

## Frame cadence

`MetalTableNSView.frameRateRange(rayTracing:)`:

- Ray Tracing: locked 30 fps (`rayTracingFrameRateRange`).
- Classic, Ray Tracing off: locked 60 fps (`classicFrameRateRange`).

Ray Tracing draws the full scene every frame. The earlier stationary RT cache is not used.

Ambient occlusion on the ray-traced felt uses two rays aimed mostly upward (`0.35` sideways, `0.94` up). A wider sideways cone skimmed the sides of thick resting stacks and drew a dark hairline on the felt just outside the left and top-left edges. The felt ray-traced lighting is stored at half resolution and upsampled with bilinear filtering. For a resting card the transmitted rim used to be zero inside the card, so the half-resolution sample under the card pulled the felt pixel just outside a large card down into a dark hairline, most visible on thick stock and waste stacks in Full Screen. Resting cards now carry the rim peak (profile 1) under the card, which the card covers, so the bilinear blend beside the edge no longer dips.

## Motion, reflow, and z-order

`CardMotionEngine` (`Sources/GlassSolitaireApp/Metal/CardMotionEngine.swift`) springs cards, empty slots (`activeSlots`), slot glyphs (`activeSlotGlyphs`), pile badges (`activePileBadges`), and stack edge slices in lockstep on sidebar toggle and window resize reflows, keeping cards flat on the felt without lifting.

Multi-card drags integrate held cards in ascending `stackIndex` order anchored to the leader with a bounded trailing response (`CardMotionTuning.stackLagPerCard` 0.014 s per card, gently capped by `CardMotionTuning.maxStackDragResponse` 0.12 s from the 8th card on), so normal columns keep a fluid lag while tall stacks (Russian Solitaire, Yukon) stay cohesive. A card that is mid-flight between piles keeps its flight when a layout reflow shifts its target, so it stays in the moving pass. Pre-flight `settleOffsets` holds (`MetalTableScene.pendingFlightCardIDs`) keep cards in the moving pass, and `liftLandedCascadeChildren` orders cascades by logical pile index (`cardPileIndices`) and resting Y (`cardRestingY`) so incoming cards never render behind stationary destination cards. Only cards still waiting or flying in a deal are excluded from that cascade ordering (`dealLaunchOrder >= 0`, `waitsAsSpawn`, or a deal arc); `openingDealCard` stays set after an opening-deal card lands, so using it there left every dealt card out of cascade ordering for the rest of the deal and let a landed child flash under its still-flying parent on undo or redo.

Tall-column compression changes the spacing of the cards left in a column when a card leaves or joins it. Those cards slide inside their own pile, but the model records a settle offset and a raise for every card whose rect changed, so they used to be treated as flights: they entered the moving pass and, because their layout z was above the destination foundation z, painted over the card really flying to another pile (Double Russian, double-click of a 2♠ from a compressed column). `CardMotionEngine` now remembers each card's logical pile. A card whose pile did not change and that has not crossed piles (`crossedPile`) is a same-pile slide: it glides flat in the stationary pass, including during its pre-flight hold, so a card flying between piles stays above it. A card that changed pile keeps `crossedPile` until it comes to rest, so the later frames of its flight, when its pile is already the destination, stay in the moving pass.

## FPS HUD

`FPSHUDOverlay` is the Pro FPS pill in the bottom-trailing corner. It is shown only when the preference is on, refreshes its text 4 times a second, and does not request frames. `FrameTelemetry` collects the readings.

### Victory cascade RT and blur budgeting
- During large multi-card cascades (e.g. Spider's 104-card victory cascade), `RayTracingScene` skips semi-transparent ghost trail stamps (`opacity < 0.95`) and caps simultaneous moving TLAS instances at `RayTracingScene.maxMovingRTInstances` (24).
- `MetalTableRenderer.encodeLiquidGlass` collapses large cascades into a single backdrop blur pass and draws fading ghost stamps through the lightweight `cardPipeline`.
