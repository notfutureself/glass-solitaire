// Metal shaders for the Glass Solitaire table.
// Phase 1: procedural felt background (radial theme gradient or table image, fine grain,
// soft vignette, triangular-PDF dithering) and rounded empty-slot outlines drawn with an SDF.
// Phase 2: instanced playing cards from a texture2d_array with anisotropic mipmapping,
// analytical Gaussian rounded-rectangle soft shadows, anti-aliased rounded corners,
// optional covered-suit overlays, and SDF highlight rings.
//
// Credits:
// - Signed distance function for a rounded box: Inigo Quilez, "2D distance functions",
//   https://iquilezles.org/articles/distfunctions2d/
// - Analytical Gaussian rounded-rectangle shadow approximation: Evan Wallace,
//   "Fast Rounded Rectangle Shadows" (CC0),
//   https://madebyevan.com/shaders/fast-rounded-rectangle-shadows/
//   and Raph Levien, "Blurred rounded rectangles",
//   https://raphlinus.github.io/graphics/2020/04/21/blurred-rounded-rects.html
// - Triangular-PDF dithering against gradient banding: Mikkel Gjoel and others.
// - Dual Kawase blur for the frosted glass backdrop: Masaki Kawase,
//   "Frame Buffer Postprocessing Effects in DOUBLE-S.T.E.A.L (Wreckless)", GDC 2003.

#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal;
using namespace metal::raytracing;
using namespace metal;

// Mirror of FeltUniforms in MetalRenderTypes.swift. Keep both in sync (128 bytes).
struct FeltUniforms {
    float2 viewportSize;   // points
    float2 tilePixelSize;  // image pixels
    float2 tilePointSize;  // image points (the size SwiftUI tiles at)
    float2 pad0;
    float4 highlight;      // sRGB-encoded, straight alpha (bright metallic specular accent)
    float4 base;           // sRGB-encoded, straight alpha (deep metallic shadow tone)
    float4 midColor;       // sRGB-encoded, straight alpha (mid metallic satin body)
    float4 metallicParams; // (brushStrength, flakeStrength, sheenStrength, patternStrength)
    float gradientStart;
    float gradientEnd;
    uint tileMode;         // 0 none, 1 repeat, 2 stretch, 3 aspect-fill (cover)
    uint patternKind;      // 0 radial fallback, 1 resonance, 2 waves, 3 lawn, 4 forbiddenFruit, 5 obsidian, 6 itanhaem, 7 universe, 8 sky, 9 seaSky
    float grainStrength;
    float vignetteStrength;
    float pixelsPerPoint;
    float maxCardZ;
};


// Mirror of MetallicReflectionUniforms in MetalRenderTypes.swift. Size 32, 16-byte aligned.
// Cards on a procedural metallic table leave a soft satin sheen on the anodized surface,
// tinted gently by the Frisco internal light. Purely positional: no time input, so the
// table only redraws when the board changes (on-demand rendering stays intact).
struct MetallicReflectionUniforms {
    float4 tint;           // linear RGB of the internal light; w = strength (0 disables)
    float2 canvasOrigin;   // canvas (0, 0) expressed in Metal view points
    uint cardCount;
    uint _pad0;
};

// Mirror of TableTransform in MetalRenderTypes.swift.
struct TableTransform {
    float2 viewportSize;   // points
    float2 canvasOrigin;   // canvas (0, 0) expressed in Metal view points
};

// Mirror of SlotInstance in MetalRenderTypes.swift.
struct SlotInstance {
    float2 center;      // canvas points, top-left origin
    float2 size;        // points
    float cornerRadius;
    float lineWidth;
    float fillAlpha;
    float strokeAlpha;
    float4 ringColor;   // sRGB RGBA; alpha == 0 uses default white stroke
};

// Mirror of DecoratorInstance in MetalRenderTypes.swift.
struct DecoratorInstance {
    float2 center;      // canvas points, top-left origin
    float2 size;        // points
    uint sliceIndex;    // slice in the decorator texture2d_array
    float2 uvMax;       // UV of the quad's bottom-right corner inside its slice
    float _pad0;
};

// Mirror of CardInstance in MetalRenderTypes.swift.
struct CardInstance {
    float2 center;          // canvas points, top-left origin
    float2 size;            // points
    float elevation;        // 0 = resting, 1 = lifted
    float rotationZ;        // radians
    float scaleX;
    float scaleY;
    float cornerRadius;
    uint sliceIndex;
    uint overlaySlice;      // 0xFFFFFFFF = none
    float ringWidth;
    float4 highlightColor;  // sRGB RGBA
    float opacity;
    float borderAlpha;
    float cardScale;
    uint flags;             // bit 0 = dimmed, bit 1 = moving, bit 2 = held
    // Phase 3 motion fields.
    int cardID;
    uint faceSlice;
    float flipAngle;        // 0 = face, pi = back (3D rotation around the vertical axis)
    float tiltX;            // pitch, radians
    float tiltY;            // roll around the vertical axis from drag velocity, radians
    int stackIndex;
    float motionPad;
};

struct DecoratorVaryings {
    float4 position [[position]];
    float2 uv [[user(uv)]];
    uint sliceIndex [[flat]];
};

struct FeltVaryings {
    float4 position [[position]];
};

struct SlotVaryings {
    float4 position [[position]];
    float2 local [[user(local)]];   // points from the slot center
    float2 halfSize [[flat]];
    float radius [[flat]];
    float lineWidth [[flat]];
    float fillAlpha [[flat]];
    float strokeAlpha [[flat]];
    float4 ringColor [[flat]];
};

struct CardVaryings {
    float4 position [[position]];
    float2 localPos [[user(localPos)]];  // unrotated card-local points from center
    float2 halfSize [[flat]];
    float2 shadowOffsetLocal [[flat]];
    float radius [[flat]];
    float shadowSigma [[flat]];
    float shadowAlpha [[flat]];
    float contactAlpha [[flat]];
    uint sliceIndex [[flat]];
    uint overlaySlice [[flat]];
    float ringWidth [[flat]];
    float4 highlightColor [[flat]];
    float opacity [[flat]];
    float borderAlpha [[flat]];
    float cardScale [[flat]];
    uint flags [[flat]];
    uint faceSlice [[flat]];
    float flipAngle [[flat]];
    float shade [[flat]];
    float2 cardCenter [[flat]];   // canvas points
    float cardRotation [[flat]];
    float cardElevation [[flat]];
    uint cardFlagsRaw [[flat]];
};

constant float kSlotPad = 2.0;
constant uint kNoOverlay = 0xFFFFFFFFu;

static float srgbToLinear(float c) {
    return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

static float3 srgbToLinear3(float3 c) {
    return float3(srgbToLinear(c.r), srgbToLinear(c.g), srgbToLinear(c.b));
}

static float3 linearToSrgb3(float3 c) {
    c = clamp(c, 0.0, 1.0);
    return select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
}

static float hash21(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// Inigo Quilez, rounded box SDF.
static float sdRoundedBox(float2 p, float2 b, float r) {
    float2 q = abs(p) - b + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// Evan Wallace (CC0), Fast Rounded Rectangle Shadows.
static float gaussian1D(float x, float sigma) {
    const float kInvSqrt2Pi = 0.3989422804014327;
    return exp(-(x * x) / (2.0 * sigma * sigma)) * (kInvSqrt2Pi / sigma);
}

static float2 erfApprox(float2 x) {
    float2 s = sign(x);
    float2 a = abs(x);
    float2 t = 1.0 + (0.278393 + (0.230389 + 0.078108 * (a * a)) * a) * a;
    t *= t;
    return s - s / (t * t);
}

static float roundedBoxShadowX(float x, float y, float sigma, float corner, float2 halfSize) {
    float delta = min(halfSize.y - corner - abs(y), 0.0);
    float curved = halfSize.x - corner + sqrt(max(0.0, corner * corner - delta * delta));
    float2 integral = 0.5 + 0.5 * erfApprox((x + float2(-curved, curved)) * (0.7071067811865475 / sigma));
    return integral.y - integral.x;
}

static float roundedBoxShadow(float2 lower, float2 upper, float2 point, float sigma, float corner) {
    float2 center = (lower + upper) * 0.5;
    float2 halfSize = (upper - lower) * 0.5;
    point -= center;

    float low = point.y - halfSize.y;
    float high = point.y + halfSize.y;
    float start = clamp(-3.0 * sigma, low, high);
    float end = clamp(3.0 * sigma, low, high);

    float step = (end - start) / 4.0;
    float y = start + step * 0.5;
    float value = 0.0;
    for (int i = 0; i < 4; i++) {
        value += roundedBoxShadowX(point.x, point.y - y, sigma, corner, halfSize) * gaussian1D(y, sigma) * step;
        y += step;
    }
    return clamp(value, 0.0, 1.0);
}

// MARK: Felt

vertex FeltVaryings feltVertex(uint vid [[vertex_id]]) {
    // One oversized triangle covering the viewport.
    float2 uv = float2(float((vid << 1) & 2), float(vid & 2));
    FeltVaryings out;
    out.position = float4(uv * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
    return out;
}

// Smooth 2D value noise for directional brushed metal grain & organic flow.
static float metalValueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float2 rotate2D(float2 p, float angle) {
    float c = cos(angle);
    float s = sin(angle);
    return float2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// Evaluates one of the 6 procedural metallic relief fields in [0, 1].
static float metallicPatternField(float2 p, uint kind) {
    if (kind == 1u) {
        // Resonance: standing-wave / Chladni-inspired harmonic interference rings & contours.
        // Rings stay radial, but the angular harmonics use smooth Cartesian forms damped to 0
        // at the center (cos 2t = (x^2 - y^2) / r^2, cos 3t = (x^3 - 3xy^2) / r^3), so the
        // center has no pinch. Away from the center they match the original harmonics.
        float r2 = dot(p, p);
        float r = sqrt(r2);
        float cos2 = (p.x * p.x - p.y * p.y) / (r2 + 0.05);
        float r3 = pow(r2 + 0.05, 1.5);
        float cos3 = (p.x * p.x * p.x - 3.0 * p.x * p.y * p.y) / r3;
        float sin3 = (3.0 * p.x * p.x * p.y - p.y * p.y * p.y) / r3;
        float ring1 = cos(r * 13.5 - 0.55 * cos2);
        float mode = (cos3 * cos(0.4) - sin3 * sin(0.4)) * cos(r * 7.2);
        float nodal = sin(p.x * 5.0) * sin(p.y * 5.0);
        float envelope = exp(-r * 0.55);
        float raw = 0.50 * ring1 * (0.45 + 0.55 * envelope)
                  + 0.30 * mode * (0.35 + 0.65 * envelope)
                  + 0.20 * nodal;
        return clamp(0.5 + 0.46 * raw, 0.0, 1.0);
    } else if (kind == 2u) {
        // Waves: flowing parallel metallic ripples & gentle fluid wave swells.
        float warp = 0.14 * sin(p.x * 2.8 + 0.5 * cos(p.y * 2.1))
                   + 0.06 * cos(p.x * 5.4 - p.y * 1.9);
        float yFlow = p.y * 0.88 + p.x * 0.28 + warp;
        float primary = sin(yFlow * 10.5);
        float secondary = sin(yFlow * 21.0 + p.x * 1.8) * 0.32;
        float crossSwell = cos(p.x * 2.4 - p.y * 1.6) * 0.22;
        return clamp(0.5 + 0.38 * (primary * 0.68 + secondary + crossSwell), 0.0, 1.0);
    } else if (kind == 3u) {
        // Lawn: refined fine-brushed satin metallic weave with subtle organic contour flow.
        float contour = sin(p.x * 2.5 + 0.7 * sin(p.y * 2.0)) * cos(p.y * 2.3 - 0.45 * p.x);
        float drift = sin((p.x + p.y) * 4.2 + 0.6 * cos(p.x * 3.1 - p.y * 2.7)) * 0.30;
        float2 wA = rotate2D(p, 0.30);
        float2 wB = rotate2D(p, -0.30);
        float weave = (sin(wA.x * 36.0) * 0.5 + sin(wB.x * 36.0) * 0.5) * 0.10;
        return clamp(0.5 + 0.42 * (contour * 0.65 + drift) + weave, 0.0, 1.0);
    } else if (kind == 4u) {
        // Forbidden Fruit: deep satin metallic silk swirls & subtle botanical curves.
        // Satin silk: smooth diagonal flows only. No atan2 / polar angle, so the middle of
        // the table has no radial pinch where streaks would converge into one point.
        float2 q = p - float2(-0.08, 0.05);
        float r2 = dot(q, q);
        float flow = q.x * 0.80 + q.y * 0.60;
        float crossFlow = -q.x * 0.60 + q.y * 0.80;
        float swirl = sin(flow * 4.4 + 1.05 * sin(crossFlow * 2.6) + 0.45 * sin(q.x * 3.2 - q.y * 2.6));
        float ribbon = cos(q.x * 3.6 + 1.1 * sin(q.y * 2.8 + 0.5 * q.x));
        float petal = sin((q.x * 0.62 - q.y * 0.78) * 7.4 + 0.7 * sin(q.x * 2.2 + q.y * 1.6)) * exp(-r2 * 0.65) * 0.35;
        return clamp(0.5 + 0.40 * (swirl * 0.48 + ribbon * 0.38 + petal), 0.0, 1.0);
    } else if (kind == 5u) {
        // Obsidian: dark brushed titanium with a refined geometric eclipse specular arc.
        float2 ec = p - float2(0.04, -0.02);
        float r = length(ec);
        float2 dir = ec / max(r, 1e-4);
        float crescent = smoothstep(-0.35, 0.85, dot(dir, normalize(float2(0.58, -0.81))));
        float ring = exp(-pow((r - 0.54) * 5.2, 2.0)) * crescent;
        float outerHalo = exp(-pow((r - 0.54) * 1.85, 2.0)) * (0.25 + 0.75 * crescent) * 0.35;
        float chamfer = 0.5 + 0.5 * cos((p.x * 0.65 + p.y * 0.76) * 6.5);
        return clamp(0.28 + 0.56 * ring + 0.24 * outerHalo + 0.14 * chamfer, 0.0, 1.0);
    } else {
        // Itanhaem: coastal sunset anodized horizon & gentle brushed tide swells.
        float coastalArc = p.y * 0.92 - 0.10 * p.x + 0.08 * sin(p.x * 2.2 + 0.4);
        float horizonGlow = exp(-pow((coastalArc + 0.26) * 2.35, 2.0));
        float tideWarp = 0.10 * sin(p.x * 3.1 + 0.5 * cos(p.y * 2.4));
        float tidePrimary = sin((coastalArc + tideWarp) * 8.6);
        float tideSecondary = cos((p.x * 1.6 - coastalArc * 4.4) + 0.4 * sin(p.y * 3.0)) * 0.34;
        float tideWeight = smoothstep(-0.38, 0.45, coastalArc);
        float raw = horizonGlow * 0.54 + (0.5 + 0.5 * (tidePrimary * 0.62 + tideSecondary)) * (0.34 + 0.22 * tideWeight);
        return clamp(0.14 + 0.82 * raw, 0.0, 1.0);
    }
}

static float3 renderMetallicBackground(float2 point, float2 pixel, float2 center, constant FeltUniforms &u) {
    float minDim = max(min(u.viewportSize.x, u.viewportSize.y), 1.0);
    float2 p = (point - center) / minDim;

    float brushStrength = u.metallicParams.x;
    float flakeStrength = u.metallicParams.y;
    float sheenStrength = u.metallicParams.z;
    float patternStrength = u.metallicParams.w;

    // Evaluate pattern height & finite-difference gradient for micro-normal specular reflection.
    float eps = 0.0045;
    float h = metallicPatternField(p, u.patternKind);
    float hx = metallicPatternField(p + float2(eps, 0.0), u.patternKind);
    float hy = metallicPatternField(p + float2(0.0, eps), u.patternKind);
    float2 grad = float2(hx - h, hy - h) / eps;

    // Directional anisotropic brushed-metal grain (resolution-stable in points).
    float brushAngle = (u.patternKind == 2u) ? -0.28 :
                       (u.patternKind == 3u) ?  0.14 :
                       (u.patternKind == 4u) ?  0.42 :
                       (u.patternKind == 5u) ? -0.08 :
                       (u.patternKind == 6u) ? -0.12 : 0.22;
    float2 bp = rotate2D(point, brushAngle);
    float brushFine = metalValueNoise(float2(bp.x * 0.025, bp.y * 0.62)) - 0.5;
    float brushBroad = metalValueNoise(float2(bp.x * 0.009, bp.y * 0.18)) - 0.5;
    float brush = (brushFine * 0.68 + brushBroad * 0.32) * brushStrength;

    // Soft overhead studio light dome (gentle falloff from slightly above center).
    float2 lightOffset = p - float2(0.0, -0.14);
    float lightDome = exp(-dot(lightOffset, lightOffset) * 1.10);

    // Anodized 3-tone metallic body in linear space.
    float3 cShadow = srgbToLinear3(u.base.rgb);
    float3 cMid = srgbToLinear3(u.midColor.rgb);
    float3 cHi = srgbToLinear3(u.highlight.rgb);

    // Combine studio light dome + pattern relief + subtle brush modulation.
    // For Itanhaem (kind == 6), add a graceful coastal horizon gradient so deep ocean blue,
    // twilight purple, and coral-orange sunset flow organically across the anodized metal.
    float horizonBias = (u.patternKind == 6u) ? clamp(-p.y * 0.52 + p.x * 0.12, -0.34, 0.36) : 0.0;
    float toneT = clamp(0.18 + 0.52 * lightDome + horizonBias + (h - 0.5) * patternStrength * 1.35 + brush * 0.18, 0.0, 1.0);
    float3 body = (toneT < 0.52)
        ? mix(cShadow, cMid, toneT / 0.52)
        : mix(cMid, cHi, (toneT - 0.52) / 0.48);

    // Calibrated studio exposure: keeps saturated anodized colors refined and calm under glass cards,
    // while keeping dark Obsidian rich and dimensional rather than crushed.
    float isObsidian = (u.patternKind == 5u) ? 1.0 : 0.0;
    float shadeMin = mix(0.36, 0.70, isObsidian);
    float shadeMax = mix(0.84, 1.04, isObsidian);
    float studioExposure = mix(shadeMin, shadeMax, lightDome);
    float3 lit = body * studioExposure;

    // Micro-normal metallic grazing specular (tinted by the collection's own highlight tone).
    float3 N = normalize(float3(-grad.x * 0.16 * patternStrength, -grad.y * 0.16 * patternStrength, 1.0));
    float3 L = normalize(float3(0.22 - p.x * 0.55, -0.34 - p.y * 0.55, 0.88));
    float3 V = float3(0.0, 0.0, 1.0);
    float3 H = normalize(L + V);
    float ndoth = max(dot(N, H), 0.0);
    float specBroad = pow(ndoth, 10.0) * 0.24;
    float specCrisp = pow(ndoth, 36.0) * 0.34;
    float3 specTint = mix(cHi, float3(1.0), 0.18);
    lit += specTint * (specBroad + specCrisp) * sheenStrength * (0.45 + 0.55 * h);

    // Subtle anodized brush glint along the grazing studio highlight.
    lit += specTint * max(brush, 0.0) * lightDome * 0.16;

    // Micro-metallic flake shimmer (pixel-locked, very fine satin sparkle modulated by lightDome).
    float2 flakeCell = floor(pixel * 0.5);
    float f1 = hash21(flakeCell);
    float f2 = hash21(flakeCell + float2(37.0, 113.0));
    float flake = smoothstep(0.82, 0.99, f1 * f2) * flakeStrength * (0.35 + 0.65 * lightDome);
    lit += mix(cHi, float3(1.0), 0.35) * flake * 0.22;

    return linearToSrgb3(clamp(lit, 0.0, 1.0));
}


// Smooth 4-octave fractal value noise for deep-space nebula depth (Cartesian only, no atan2).
static float universeFbm(float2 p) {
    float value = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 4; i++) {
        value += amp * metalValueNoise(p);
        p = rotate2D(p * 2.03 + float2(7.31, -4.17), 0.61);
        amp *= 0.5;
    }
    return value;
}

// One jittered procedural star layer. Returns linear RGB starlight contribution.
// Rotated per layer to prevent any visible grid alignment.
static float3 universeStarLayer(float2 p, float scale, float angle, float densityThreshold, float coreSharpness, float haloStrength, float brightness) {
    float2 q = rotate2D(p, angle) * scale;
    float2 cell = floor(q);
    float2 f = fract(q);

    float3 light = float3(0.0);
    // Check 3x3 neighborhood so stars near cell borders never clip cleanly at edges.
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            float2 c = cell + float2(float(dx), float(dy));
            float h0 = hash21(c * 1.13 + float2(13.7, 29.3));
            if (h0 < densityThreshold) continue;

            float h1 = hash21(c * 2.37 + float2(41.1, 7.9));
            float h2 = hash21(c * 3.19 + float2(5.3, 67.1));
            float h3 = hash21(c * 4.71 + float2(83.2, 19.4));

            // Jitter star center inside [0.15, 0.85] of its cell.
            float2 starPos = float2(dx, dy) + mix(float2(0.15), float2(0.85), float2(h1, h2));
            float2 d = f - starPos;
            float dist2 = dot(d, d);

            // Magnitude distribution: mostly subtle stars, fewer bright ones.
            float mag = (h0 - densityThreshold) / max(1.0 - densityThreshold, 1e-4);
            mag = pow(mag, 1.85);

            float core = exp(-dist2 * coreSharpness);
            float halo = haloStrength * exp(-dist2 * (coreSharpness * 0.18));

            // Starlight palette: majority soft crisp off-white (#F0F0EE) with subtle punctual gold (#F0E541).
            float3 starWhite = srgbToLinear3(float3(240.0 / 255.0, 240.0 / 255.0, 238.0 / 255.0));
            float3 starGold  = srgbToLinear3(float3(240.0 / 255.0, 229.0 / 255.0,  65.0 / 255.0));
            float3 tint;
            if (h3 < 0.82) {
                tint = starWhite;
            } else {
                // Keep the pinpoint core bright and luminous while carrying the warm gold hue.
                tint = mix(starGold, starWhite, core * 0.38);
            }

            light += tint * (core + halo) * (0.28 + 0.72 * mag) * brightness;
        }
    }
    return light;
}

// Deep dark starry cosmos built from charcoal graphite (#313131), deep indigo-slate (#2B2A32),
// blackened teal-blue (#222C2F), and subtle grape-plum (#312B2E) nebula depth.
static float3 renderUniverseBackground(float2 point, float2 pixel, float2 center, constant FeltUniforms &u) {
    float minDim = max(min(u.viewportSize.x, u.viewportSize.y), 1.0);
    float2 p = (point - center) / minDim;

    // Dark cosmic palette in linear space (scaled deep so Liquid Glass cards stay luminous).
    float3 charcoalGraphite = srgbToLinear3(float3(49.0 / 255.0, 49.0 / 255.0, 49.0 / 255.0)); // #313131
    float3 indigoSlate      = srgbToLinear3(u.base.rgb);                                       // #2B2A32
    float3 blackenedTeal    = srgbToLinear3(u.midColor.rgb);                                   // #222C2F
    float3 grapePlum        = srgbToLinear3(float3(49.0 / 255.0, 43.0 / 255.0, 46.0 / 255.0)); // #312B2E

    // Deep void anchor derived from charcoal graphite + indigo-slate.
    float3 deepSpace = mix(charcoalGraphite, indigoSlate, 0.65) * 0.10;

    // Domain-warped subtle galactic band (Cartesian only, no atan2 pinch).
    float2 warp = float2(
        universeFbm(p * 1.9 + float2(3.1, -1.7)),
        universeFbm(p * 1.9 + float2(-2.4, 4.3))
    );
    float n1 = universeFbm(p * 2.2 + (warp - 0.5) * 0.95);
    float n2 = universeFbm(rotate2D(p, 0.48) * 3.4 - (warp - 0.5) * 0.65);
    float n3 = universeFbm(rotate2D(p, -0.35) * 2.7 + (warp - 0.5) * 0.55);

    // Gentle diagonal nebula corridor across the table.
    float bandAxis = p.y * 0.78 - p.x * 0.42 + (warp.x - 0.5) * 0.34;
    float galacticBand = exp(-bandAxis * bandAxis * 3.0);

    float indigoWisp = smoothstep(0.32, 0.84, n1) * (0.35 + 0.65 * galacticBand);
    float tealWisp   = smoothstep(0.38, 0.86, n2) * (0.25 + 0.75 * galacticBand);
    float plumWisp   = smoothstep(0.44, 0.88, n3) * galacticBand;

    float3 linearColor = deepSpace;
    linearColor += indigoSlate * (indigoWisp * 0.34);
    linearColor += blackenedTeal * (tealWisp * 0.32);
    linearColor += grapePlum * (plumWisp * 0.28);

    // Subtle dark dust lane carving depth through the nebula band.
    float dust = smoothstep(0.44, 0.76, universeFbm(p * 4.1 + float2(11.2, -6.8))) * galacticBand;
    linearColor *= (1.0 - dust * 0.38);

    // Three crisp pinpoint starfield layers (#F0F0EE majority + punctual #F0E541 gold).
    float3 stars = float3(0.0);
    stars += universeStarLayer(p, 56.0, 0.37, 0.72, 1100.0, 0.00, 0.44);
    stars += universeStarLayer(p, 30.0, 1.19, 0.84,  820.0, 0.03, 0.80);
    stars += universeStarLayer(p, 15.0, 2.08, 0.93,  680.0, 0.09, 1.12);

    // Slightly enrich star density along the faint galactic band.
    stars *= (0.85 + 0.30 * galacticBand);

    linearColor += stars;
    return linearToSrgb3(clamp(linearColor, 0.0, 1.0));
}

// Soft satin reflection of the cards on an anodized / brushed metallic table.
// Each card leaves a faint satin sheen that follows its own rounded-rectangle glass
// silhouette (never a radial ball), stretched slightly along the brush grain. A lifted
// (dragged / flying) card sits farther from the metal, so its ambient reflection spreads
// a little and fades: the lifted drop shadow carries the elevation cue, and no bright
// halo is ever projected around a dragged card.
// The summed energy is compressed (1 - exp) so stacked piles never bloom into a hot spot.
static float3 applyMetallicCardReflection(float3 color, float2 point, constant FeltUniforms &u,
                                          constant MetallicReflectionUniforms &r,
                                          constant CardInstance *cards) {
    if (u.patternKind == 0u || r.tint.w <= 0.0 || r.cardCount == 0u) {
        return color;
    }
    float brushAngle = (u.patternKind == 2u) ? -0.28 :
                       (u.patternKind == 3u) ?  0.14 :
                       (u.patternKind == 4u) ?  0.42 :
                       (u.patternKind == 5u) ? -0.08 :
                       (u.patternKind == 6u) ? -0.12 : 0.22;
    float2 brushDir = float2(cos(brushAngle), sin(brushAngle));
    float2 brushPerp = float2(-brushDir.y, brushDir.x);
    float2 canvasPoint = point - r.canvasOrigin;

    // Gentle low-frequency spatial domain warp & brushed-metal modulation (purely spatial:
    // strictly on-demand, 0% idle GPU) so the silhouette-hugging sheen reads as a softly
    // diffused reflection rather than a sharp outline. Kept small so the reflection keeps
    // the card's rectangular shape.
    float n1 = metalValueNoise(canvasPoint * 0.010 + float2(3.7, -2.1)) - 0.5;
    float n2 = metalValueNoise(canvasPoint * 0.021 + float2(-5.3, 4.9)) - 0.5;
    float2 organicWarp = float2(n1 * 20.0 + n2 * 8.0, n2 * 20.0 - n1 * 8.0);
    float organicMod = 0.88 + 0.24 * metalValueNoise(canvasPoint * 0.014 + float2(11.2, 6.4));

    float sheenSum = 0.0;
    uint n = min(r.cardCount, 256u);
    for (uint i = 0; i < n; ++i) {
        CardInstance c = cards[i];
        float opacity = clamp(c.opacity, 0.0, 1.0);
        if (opacity < 0.02) continue;
        // Stack-edge slabs and hidden under-stack faces sit behind a visible card: skip them.
        if ((c.flags & ((1u << 4) | (1u << 5))) != 0u) continue;
        float elev = clamp(c.elevation, 0.0, 1.0);
        bool inHand = (c.flags & ((1u << 1) | (1u << 2))) != 0u;
        float lift = inHand ? elev : 0.0;
        float scale = max(c.cardScale, 0.4);
        float2 delta = canvasPoint - c.center;
        float reach = length(c.size) * 0.5 + mix(26.0, 44.0, lift) * scale;
        if (dot(delta, delta) > reach * reach) continue;

        float cs = cos(c.rotationZ);
        float sn = sin(c.rotationZ);
        float2 warpedDelta = delta + organicWarp * (mix(0.22, 0.40, lift) * scale);
        float2 local = float2(warpedDelta.x * cs + warpedDelta.y * sn, -warpedDelta.x * sn + warpedDelta.y * cs);
        float2 halfSize = c.size * 0.5 * float2(max(c.scaleX, 0.05), max(c.scaleY, 0.05));
        // A flipping card narrows on screen; follow that projected width.
        halfSize.x *= max(abs(cos(c.flipAngle)), 0.10);
        float radius = clamp(c.cornerRadius, 0.0, min(halfSize.x, halfSize.y));
        float sd = sdRoundedBox(local, halfSize, radius);

        // Silhouette-following satin sheen: tight and quiet under a resting card, a little
        // softer but clearly dimmer under a lifted card.
        float spread = mix(7.0, 11.0, lift) * scale;
        float outside = max(sd, 0.0);
        float rim = exp(-outside / spread);
        float under = (sd < 0.0) ? 0.62 + 0.38 * exp(sd / (spread * 1.6)) : 0.0;
        float body = ((sd >= 0.0) ? rim : under) * organicMod;

        // Faint anisotropic stretch along the brushed grain, confined to the silhouette's
        // neighborhood so it never turns into a wide elliptical pool.
        float2 bd = float2(dot(warpedDelta, brushDir), dot(warpedDelta, brushPerp));
        float streakLen = max(halfSize.y * 1.15, 1.0);
        float streakWid = max(halfSize.x * 0.60, 1.0);
        float streak = exp(-(bd.x * bd.x) / (streakLen * streakLen) - (bd.y * bd.y) / (streakWid * streakWid));
        streak *= exp(-outside / (spread * 1.6));

        float energy = opacity * mix(1.0, 0.42, lift);
        sheenSum += (body * 0.80 + streak * 0.14) * energy;
    }
    float sheen = 0.50 * (1.0 - exp(-sheenSum * 1.05));

    float3 lin = srgbToLinear3(color);
    // Gently tinted by the internal light, pulled toward the metal's own bright tone and a
    // touch of white so it reads as satin aluminum catching light, never neon or mirror-like.
    float3 metalHi = srgbToLinear3(u.highlight.rgb);
    float3 sheenTint = mix(metalHi, r.tint.rgb, 0.58);
    sheenTint = mix(sheenTint, float3(1.0), 0.10);
    // Dark anodized surfaces (Obsidian) show the sheen a little more; bright ones stay calm.
    float luma = dot(lin, float3(0.2126, 0.7152, 0.0722));
    float surfaceGain = mix(1.22, 0.84, smoothstep(0.05, 0.35, luma));
    lin += sheenTint * sheen * r.tint.w * surfaceGain;
    return linearToSrgb3(clamp(lin, 0.0, 1.0));
}

static float skyCloudPuff(float2 uv, float2 c, float2 r, float warpScale) {
    float2 d = (uv - c) / max(r, float2(0.001));
    float n = universeFbm(uv * warpScale + c * 7.3) - 0.5;
    float dist = length(d) + n * 0.42;
    return 1.0 - smoothstep(0.42, 1.05, dist);
}

// Density of one cumulus cluster: a flat-bottomed envelope filled with domain-warped
// fractal noise, so the silhouette breaks into rounded cauliflower lobes.
static float skyCumulusDensity(float2 uv, float2 c, float2 r, float seed) {
    float2 d = (uv - c) / r;
    // Flat base: squash the lower half so the cloud sits on a level underside.
    float dy = d.y > 0.0 ? d.y * 1.55 : d.y;
    float2 q = uv * float2(1.0, 1.35);
    float2 warp = float2(
        universeFbm(q * 3.1 + float2(seed, -seed * 0.7)),
        universeFbm(q * 3.1 + float2(-seed * 1.3, seed * 0.9))
    );
    float lobes = universeFbm(q * 4.6 + (warp - 0.5) * 1.1 + seed);
    float detail = universeFbm(q * 11.0 + (warp - 0.5) * 0.6 - seed);
    float envelope = 1.0 - length(float2(d.x, dy));
    // Billowing tops: a few round bumps rising from the upper half of the envelope.
    float bumps = 0.0;
    for (int k = 0; k < 4; k++) {
        float bx = -0.62 + 0.41 * float(k) + 0.08 * sin(seed * 3.1 + float(k) * 2.3);
        float s = sin(seed * 1.7 + float(k) * 1.9);
        float by = -0.30 - 0.22 * s * s;
        float br = 0.46 + 0.10 * sin(seed + float(k));
        float bd = length(float2((d.x - bx) / br, (d.y - by) / (br * 0.95)));
        bumps = max(bumps, 1.0 - bd);
    }
    envelope = max(envelope, bumps * 0.92);
    return envelope * 0.80 + (lobes - 0.5) * 0.66 + (detail - 0.5) * 0.22;
}

static float3 renderSkyBackground(float2 point, float2 pixel, float2 center, constant FeltUniforms &u) {
    (void)pixel;
    (void)center;
    float aspect = u.viewportSize.x / max(u.viewportSize.y, 1.0);
    float2 uv = point / max(u.viewportSize, float2(1.0));
    // Aspect-correct coordinates so clouds keep round lobes on wide windows.
    float2 auv = float2(uv.x * aspect, uv.y);

    // Reference palette in linear space (attribution in CREDITS.md):
    // Cloud 11-4201 TCX (#F0EEE9), Sky 20-0152 TPM (#97BBD8), Sky variation 20-0171 TPM (#0099A6),
    // Grass 20-0185 TPM (#588317).
    float3 skyReference = srgbToLinear3(u.base.rgb);                                        // #97BBD8
    float3 skyTeal    = srgbToLinear3(u.midColor.rgb);                                    // #0099A6
    float3 cloudCol   = srgbToLinear3(u.highlight.rgb);                                   // #F0EEE9
    float3 grassCol   = srgbToLinear3(float3(88.0 / 255.0, 131.0 / 255.0, 23.0 / 255.0)); // #588317

    // "Mr. Blue Sky": Han Blue lifted and saturated into a luminous clear blue.
    // Zenith is the deepest, most saturated blue; the sky lightens toward the horizon.
    float3 clearBlue = srgbToLinear3(float3(58.0 / 255.0, 150.0 / 255.0, 232.0 / 255.0));  // #3A96E8
    float3 deepBlue  = srgbToLinear3(float3(30.0 / 255.0, 118.0 / 255.0, 214.0 / 255.0));  // #1E76D6
    float3 paleBlue  = srgbToLinear3(float3(150.0 / 255.0, 204.0 / 255.0, 244.0 / 255.0)); // #96CCF4
    float3 zenith = mix(deepBlue, skyReference, 0.10);
    float3 midSky = mix(clearBlue, skyReference, 0.22);
    float3 horizonSky = mix(paleBlue, skyReference, 0.30);
    float3 sky = mix(zenith, midSky, smoothstep(0.0, 0.55, uv.y));
    sky = mix(sky, horizonSky, smoothstep(0.55, 0.95, uv.y));

    // Faint sunny warmth high in the sky (kept very subtle so cards stay readable).
    float sunGlow = exp(-dot((auv - float2(0.18 * aspect, 0.06)) * float2(0.9, 1.3), (auv - float2(0.18 * aspect, 0.06)) * float2(0.9, 1.3)) * 2.2);
    sky = mix(sky, mix(sky, float3(1.0), 0.35), sunGlow * 0.16);

    // Three full, fluffy cumulus clouds.
    float dA = skyCumulusDensity(auv, float2(0.30 * aspect, 0.33), float2(0.19 * aspect + 0.05, 0.19), 1.7);
    float dB = skyCumulusDensity(auv, float2(0.74 * aspect, 0.22), float2(0.16 * aspect + 0.04, 0.17), 4.3);
    float dC = skyCumulusDensity(auv, float2(0.66 * aspect, 0.66), float2(0.13 * aspect + 0.04, 0.14), 8.1);
    float density = max(dA, max(dB, dC));

    // Density a little higher up estimates how much cloud sits above this point (self-shadowing).
    float dA2 = skyCumulusDensity(auv + float2(0.006, -0.022), float2(0.30 * aspect, 0.33), float2(0.20 * aspect + 0.06, 0.15), 1.7);
    float dB2 = skyCumulusDensity(auv + float2(0.006, -0.022), float2(0.74 * aspect, 0.22), float2(0.17 * aspect + 0.05, 0.13), 4.3);
    float dC2 = skyCumulusDensity(auv + float2(0.006, -0.022), float2(0.66 * aspect, 0.66), float2(0.14 * aspect + 0.04, 0.11), 8.1);
    float above = max(dA2, max(dB2, dC2));

    float body = smoothstep(0.02, 0.20, density);
    float core = smoothstep(0.16, 0.46, density);
    // Light from above: tops bright white, undersides and crevices a soft cool blue-grey.
    float lit = clamp(0.55 + (density - above) * 3.2 + core * 0.35, 0.0, 1.0);
    float3 cloudShadow = mix(srgbToLinear3(float3(176.0 / 255.0, 200.0 / 255.0, 226.0 / 255.0)), sky, 0.25);
    float3 cloudLight = mix(cloudCol, float3(1.0), 0.55);
    float3 cloudShade = mix(cloudShadow, cloudLight, lit);
    // Soft silver lining where the edge is thin.
    float edge = body * (1.0 - core);
    cloudShade = mix(cloudShade, cloudLight, edge * 0.35);

    // Soft cloud shadow cast on the sky just below each cloud adds depth.
    float shadowBelow = smoothstep(0.02, 0.25, max(
        skyCumulusDensity(auv + float2(0.004, -0.035), float2(0.30 * aspect, 0.33), float2(0.20 * aspect + 0.06, 0.15), 1.7),
        max(
            skyCumulusDensity(auv + float2(0.004, -0.035), float2(0.74 * aspect, 0.22), float2(0.17 * aspect + 0.05, 0.13), 4.3),
            skyCumulusDensity(auv + float2(0.004, -0.035), float2(0.66 * aspect, 0.66), float2(0.14 * aspect + 0.04, 0.11), 8.1)
        ))) * (1.0 - body);
    float3 color = sky * (1.0 - shadowBelow * 0.06);
    color = mix(color, cloudShade, body * (0.55 + 0.45 * core));
    (void)skyTeal;

    // Thin curved grass-only horizon at the very bottom edge ("from high in the sky").
    float dx = (uv.x - 0.5) * 2.0;
    float horizonY = 0.905 + 0.068 * dx * dx;
    float belowHorizon = uv.y - horizonY;

    float limbGlow = exp(-pow(belowHorizon / 0.028, 2.0)) * 0.22;
    color = mix(color, cloudCol, limbGlow);

    float earthMask = smoothstep(-0.005, 0.007, belowHorizon);
    if (earthMask > 0.001) {
        float terrainTex = universeFbm(float2(uv.x * 16.0, uv.y * 28.0) + float2(2.7, 5.1));
        float3 grassShaded = grassCol * (0.92 + 0.24 * terrainTex);
        float3 ground = grassShaded;
        float horizonHaze = 1.0 - smoothstep(0.0, 0.022, belowHorizon);
        ground = mix(ground, mix(paleBlue, grassShaded, 0.55), horizonHaze * 0.30);
        color = mix(color, ground, earthMask);
    }

    return linearToSrgb3(clamp(color, 0.0, 1.0));
}

// Open sky used by Sea Sky: same luminous blue and cumulus as Sky, with no land.
static float3 renderSeaSkyAir(float2 uv, float2 auv, float aspect, constant FeltUniforms &u) {
    float3 skyReference = srgbToLinear3(u.base.rgb);
    float3 cloudCol   = srgbToLinear3(u.highlight.rgb);
    float3 clearBlue = srgbToLinear3(float3(58.0 / 255.0, 150.0 / 255.0, 232.0 / 255.0));
    float3 deepBlue  = srgbToLinear3(float3(30.0 / 255.0, 118.0 / 255.0, 214.0 / 255.0));
    float3 paleBlue  = srgbToLinear3(float3(150.0 / 255.0, 204.0 / 255.0, 244.0 / 255.0));
    float3 zenith = mix(deepBlue, skyReference, 0.10);
    float3 midSky = mix(clearBlue, skyReference, 0.22);
    float3 horizonSky = mix(paleBlue, skyReference, 0.30);
    float3 sky = mix(zenith, midSky, smoothstep(0.0, 0.55, uv.y));
    sky = mix(sky, horizonSky, smoothstep(0.55, 0.95, uv.y));

    float sunGlow = exp(-dot((auv - float2(0.18 * aspect, 0.06)) * float2(0.9, 1.3),
                             (auv - float2(0.18 * aspect, 0.06)) * float2(0.9, 1.3)) * 2.2);
    sky = mix(sky, mix(sky, float3(1.0), 0.35), sunGlow * 0.16);

    // Same cumulus sizes and lighting as Sky, lifted so the sea horizon stays clear.
    float dA = skyCumulusDensity(auv, float2(0.30 * aspect, 0.26), float2(0.19 * aspect + 0.05, 0.17), 1.7);
    float dB = skyCumulusDensity(auv, float2(0.74 * aspect, 0.18), float2(0.16 * aspect + 0.04, 0.15), 4.3);
    float dC = skyCumulusDensity(auv, float2(0.54 * aspect, 0.34), float2(0.13 * aspect + 0.04, 0.13), 8.1);
    float density = max(dA, max(dB, dC));

    float dA2 = skyCumulusDensity(auv + float2(0.006, -0.022), float2(0.30 * aspect, 0.26), float2(0.20 * aspect + 0.06, 0.14), 1.7);
    float dB2 = skyCumulusDensity(auv + float2(0.006, -0.022), float2(0.74 * aspect, 0.18), float2(0.17 * aspect + 0.05, 0.12), 4.3);
    float dC2 = skyCumulusDensity(auv + float2(0.006, -0.022), float2(0.54 * aspect, 0.34), float2(0.14 * aspect + 0.04, 0.10), 8.1);
    float above = max(dA2, max(dB2, dC2));

    float body = smoothstep(0.02, 0.20, density);
    float core = smoothstep(0.16, 0.46, density);
    float lit = clamp(0.55 + (density - above) * 3.2 + core * 0.35, 0.0, 1.0);
    float3 cloudShadow = mix(srgbToLinear3(float3(176.0 / 255.0, 200.0 / 255.0, 226.0 / 255.0)), sky, 0.25);
    float3 cloudLight = mix(cloudCol, float3(1.0), 0.55);
    float3 cloudShade = mix(cloudShadow, cloudLight, lit);
    float edge = body * (1.0 - core);
    cloudShade = mix(cloudShade, cloudLight, edge * 0.35);

    float shadowBelow = smoothstep(0.02, 0.25, max(
        skyCumulusDensity(auv + float2(0.004, -0.035), float2(0.30 * aspect, 0.26), float2(0.20 * aspect + 0.06, 0.14), 1.7),
        max(
            skyCumulusDensity(auv + float2(0.004, -0.035), float2(0.74 * aspect, 0.18), float2(0.17 * aspect + 0.05, 0.12), 4.3),
            skyCumulusDensity(auv + float2(0.004, -0.035), float2(0.54 * aspect, 0.34), float2(0.14 * aspect + 0.04, 0.10), 8.1)
        ))) * (1.0 - body);
    float3 color = sky * (1.0 - shadowBelow * 0.06);
    return mix(color, cloudShade, body * (0.55 + 0.45 * core));
}

// Sea Sky: open sky meeting a calm sea that mirrors the clouds. No grass or land.
static float3 renderSeaSkyBackground(float2 point, float2 pixel, float2 center, constant FeltUniforms &u) {
    (void)pixel;
    (void)center;
    float aspect = u.viewportSize.x / max(u.viewportSize.y, 1.0);
    float2 uv = point / max(u.viewportSize, float2(1.0));
    float2 auv = float2(uv.x * aspect, uv.y);

    // Glass-still sea: higher horizon, stronger mirror, almost no ripple.
    float horizonY = 0.54;
    float waveAmp = 0.0012;
    float mirror = 0.90;
    float3 horizonWater = srgbToLinear3(float3(78.0 / 255.0, 150.0 / 255.0, 204.0 / 255.0));
    float3 deepWater = srgbToLinear3(float3(34.0 / 255.0, 102.0 / 255.0, 158.0 / 255.0));

    float3 sky = renderSeaSkyAir(uv, auv, aspect, u);

    float depth = saturate((uv.y - horizonY) / max(1.0 - horizonY, 0.001));
    // Ripples move slowly with depth so a column does not paint a vertical streak.
    float rippleNoise = universeFbm(float2(uv.x * 2.4, depth * 1.6 + 1.7)) - 0.5;
    float ripple = sin((uv.x * 14.0 + depth * 2.2 + rippleNoise * 1.6) * 6.2831853);
    // Compress the mirror slightly so the far sky is not stretched across the whole sea.
    float2 reflUV = float2(uv.x + ripple * waveAmp * (0.30 + depth * 0.50),
                           horizonY - (uv.y - horizonY) * 0.82);
    reflUV.x = clamp(reflUV.x, 0.0, 1.0);
    reflUV.y = clamp(reflUV.y, 0.0, horizonY);
    float2 reflAuv = float2(reflUV.x * aspect, reflUV.y);
    float3 reflected = renderSeaSkyAir(reflUV, reflAuv, aspect, u);

    float fresnel = pow(1.0 - depth, 1.55);
    float3 waterBody = mix(horizonWater, deepWater, smoothstep(0.02, 0.92, depth));
    float3 water = mix(waterBody, reflected, mix(0.28, mirror, fresnel));
    // Soft sun glitter near the horizon, kept faint so cards stay readable.
    float glitter = pow(saturate(1.0 - abs(uv.x - 0.22) * 3.4), 2.0) * exp(-depth * 8.0);
    water = mix(water, mix(water, float3(1.0), 0.22), glitter * 0.14);
    // Gentle horizontal sheen so the surface reads as water without busy texture.
    float sheen = 0.5 + 0.5 * sin((uv.x * 7.0 + depth * 1.4) * 6.2831853);
    water *= 0.97 + 0.03 * sheen;

    float seaMask = smoothstep(horizonY - 0.004, horizonY + 0.010, uv.y);
    float3 color = mix(sky, water, seaMask);

    // Thin luminous seam where sky meets water.
    float seam = exp(-pow((uv.y - horizonY) / 0.010, 2.0));
    color = mix(color, mix(color, srgbToLinear3(u.highlight.rgb), 0.40), seam * 0.22);

    return linearToSrgb3(clamp(color, 0.0, 1.0));
}

fragment float4 feltFragment(FeltVaryings in [[stage_in]],
                             constant FeltUniforms &u [[buffer(0)]],
                             texture2d<float> tile [[texture(0)]],
                             sampler tileSampler [[sampler(0)]],
                             constant MetallicReflectionUniforms &reflection [[buffer(1)]],
                             constant CardInstance *reflectionCards [[buffer(2)]]) {
    float2 pixel = in.position.xy;                  // drawable pixels, top-left origin
    float ppp = max(u.pixelsPerPoint, 1.0);
    float2 point = pixel / ppp;                     // same point coordinates SwiftUI uses
    float2 center = u.viewportSize * 0.5;

    float3 color;
    if (u.patternKind == 9u) {
        color = renderSeaSkyBackground(point, pixel, center, u);
    } else if (u.patternKind == 8u) {
        color = renderSkyBackground(point, pixel, center, u);
    } else if (u.patternKind == 7u) {
        color = renderUniverseBackground(point, pixel, center, u);
    } else if (u.patternKind != 0u) {
        color = renderMetallicBackground(point, pixel, center, u);
    } else {
        // Legacy radial gradient fallback when patternKind == 0.
        float dist = length(point - center);
        float t = clamp((dist - u.gradientStart) / max(u.gradientEnd - u.gradientStart, 0.001), 0.0, 1.0);
        color = mix(u.highlight.rgb, u.base.rgb, t);
    }

    if (u.tileMode != 0 && tile.get_width() > 0) {
        float4 texel = float4(0.0);
        bool inside = true;
        if (u.tileMode == 1) {
            // Repeat at the image's point size, anchored at the top-left like SwiftUI.
            float2 uv = point / max(u.tilePointSize, float2(0.001));
            texel = tile.sample(tileSampler, uv);
        } else if (u.tileMode == 2) {
            float2 uv = point / max(u.viewportSize, float2(0.001));
            texel = tile.sample(tileSampler, uv);
        } else {
            // Aspect-fill (cover), centered, matching TableTileFrame.cover.
            float2 img = max(u.tilePixelSize, float2(1.0));
            float2 view = max(u.viewportSize, float2(1.0));
            float scale = max(view.x / img.x, view.y / img.y);
            float2 drawn = img * scale;
            float2 origin = (u.viewportSize - drawn) * 0.5;
            float2 uv = (point - origin) / max(drawn, float2(0.001));
            inside = all(uv >= 0.0) && all(uv <= 1.0);
            texel = tile.sample(tileSampler, clamp(uv, 0.0, 1.0));
        }
        if (inside && texel.a > 0.0) {
            // Texture reads from an sRGB texture are linear and premultiplied; blend in linear.
            float3 under = srgbToLinear3(color);
            float3 blended = texel.rgb + under * (1.0 - texel.a);
            color = linearToSrgb3(blended);
        }
    }

    // Satin card sheen on the metallic surface (no-op for Sky, Sea Sky, or when cards are unbound).
    if (u.patternKind != 8u && u.patternKind != 9u) {
        color = applyMetallicCardReflection(color, point, u, reflection, reflectionCards);
    }

    // Soft vignette: clear in the middle, gently darker toward the corners (off for Sky and Sea Sky).
    float2 n = (point - center) / max(length(center), 1.0);
    float v = smoothstep(0.55, 1.25, length(n));
    float vigScale = (u.patternKind == 8u || u.patternKind == 9u) ? 0.0 : 1.0;
    color *= 1.0 - (u.vignetteStrength * vigScale) * v;

    // Fine grain, fixed to pixels so it does not swim when the window resizes.
    float g = hash21(floor(pixel)) - 0.5;
    float grainScale = (u.patternKind != 0u) ? (u.grainStrength * 0.45) : u.grainStrength;
    color += g * grainScale;

    // Triangular-PDF dither of about +/- 1 LSB to hide banding in dark gradients.
    float d1 = hash21(pixel + float2(17.0, 59.0));
    float d2 = hash21(pixel + float2(91.0, 7.0));
    color += (d1 + d2 - 1.0) / 255.0;

    return float4(srgbToLinear3(clamp(color, 0.0, 1.0)), 1.0);
}

// MARK: Empty slots (SDF)

vertex SlotVaryings slotVertex(uint vid [[vertex_id]],
                               uint iid [[instance_id]],
                               constant SlotInstance *slots [[buffer(0)]],
                               constant TableTransform &xform [[buffer(1)]]) {
    SlotInstance s = slots[iid];
    float2 corner = float2(float(vid & 1), float((vid >> 1) & 1));
    float2 halfExtent = s.size * 0.5 + kSlotPad;
    float2 local = (corner * 2.0 - 1.0) * halfExtent;
    float2 point = xform.canvasOrigin + s.center + local;
    float2 ndc = point / max(xform.viewportSize, float2(1.0)) * 2.0 - 1.0;
    SlotVaryings out;
    out.position = float4(ndc.x, -ndc.y, 0.0, 1.0);
    out.local = local;
    out.halfSize = s.size * 0.5;
    out.radius = s.cornerRadius;
    out.lineWidth = s.lineWidth;
    out.fillAlpha = s.fillAlpha;
    out.strokeAlpha = s.strokeAlpha;
    out.ringColor = s.ringColor;
    return out;
}

fragment float4 slotFragment(SlotVaryings in [[stage_in]]) {
    float r = min(in.radius, min(in.halfSize.x, in.halfSize.y));
    float d = sdRoundedBox(in.local, in.halfSize, r);
    float aa = max(fwidth(d) * 0.75, 0.0005);
    float inside = 1.0 - smoothstep(-aa, aa, d);
    float strokeInner = 1.0 - smoothstep(-aa, aa, d + in.lineWidth);
    float stroke = inside * (1.0 - strokeInner);

    // Black fill under either the highlight ring or the default white stroke (premultiplied).
    float fillA = in.fillAlpha * inside;
    float3 strokeRGB;
    float strokeA;
    if (in.ringColor.a > 0.001) {
        strokeRGB = srgbToLinear3(in.ringColor.rgb);
        strokeA = stroke * in.ringColor.a;
    } else {
        strokeRGB = float3(1.0);
        strokeA = stroke * in.strokeAlpha;
    }
    float outA = strokeA + fillA * (1.0 - strokeA);
    return float4(strokeRGB * strokeA, outA);
}

// MARK: Playing cards (instanced, texture2d_array + analytical SDF shadows)

constant float kFlipFocal = 1400.0;
// Card stock thickness in design points (about 0.3 mm of paper at card scale).
constant float kCardThickness = 3.0;

// Rotates a card-local point by the flip (Y axis), drag tilt (X and Y axes), and in-plane roll (Z),
// then applies a soft perspective projection with a fixed focal distance.
static float3 cardRotate(float3 p, float flip, float tiltX, float tiltY, float roll) {
    float cf = cos(flip + tiltY);
    float sf = sin(flip + tiltY);
    float3 q = float3(p.x * cf + p.z * sf, p.y, -p.x * sf + p.z * cf);
    float cx = cos(tiltX);
    float sx = sin(tiltX);
    q = float3(q.x, q.y * cx - q.z * sx, q.y * sx + q.z * cx);
    float cs = cos(roll);
    float sn = sin(roll);
    return float3(q.x * cs - q.y * sn, q.x * sn + q.y * cs, q.z);
}

vertex CardVaryings cardVertex(uint vid [[vertex_id]],
                               uint iid [[instance_id]],
                               constant CardInstance *cards [[buffer(0)]],
                               constant TableTransform &xform [[buffer(1)]]) {
    CardInstance c = cards[iid];
    float elev = clamp(c.elevation, 0.0, 1.0);
    float cScale = max(c.cardScale, 0.4);
    float sx = max(c.scaleX, 0.02);
    float sy = max(c.scaleY, 0.02);
    float2 halfSize = c.size * 0.5 * float2(sx, sy);

    // Shadow parameters smoothly driven by card elevation (or stack-edge layer role).
    bool stackEdge = (c.flags & (1u << 4)) != 0u;
    float sigma = stackEdge
        ? max((c.elevation > 0.001 ? 2.6 : 0.9) * cScale, 0.5)
        : max(mix(2.2, 11.0, elev) * cScale, 0.6);
    float2 shadowOffsetScreen = stackEdge
        ? (c.elevation > 0.001 ? float2(0.4, 2.2) * cScale : float2(0.0, 0.4) * cScale)
        : float2(0.4 * (1.0 - elev) * cScale, mix(1.8, 10.0, elev) * cScale);
    float shadowAlpha = stackEdge
        ? (c.elevation > 0.001 ? 0.42 : 0.12)
        : mix(0.36, 0.48, elev);
    float contactAlpha = stackEdge ? 0.0 : mix(0.24, 0.0, elev);

    float flip = c.flipAngle;
    bool turned = abs(flip) > 0.0005 || abs(c.tiltX) > 0.0005 || abs(c.tiltY) > 0.0005;

    float pad = ceil(3.2 * sigma) + length(shadowOffsetScreen) + 4.0;
    float2 corner = float2(float(vid & 1), float((vid >> 1) & 1));
    float2 local = (corner * 2.0 - 1.0) * (halfSize + pad);

    float cs = cos(c.rotationZ);
    float sn = sin(c.rotationZ);
    float2 shadowOffsetLocal = float2(
        shadowOffsetScreen.x * cs + shadowOffsetScreen.y * sn,
       -shadowOffsetScreen.x * sn + shadowOffsetScreen.y * cs
    );

    float2 vp = max(xform.viewportSize, float2(1.0));
    float4 clip;
    float shade = 1.0;
    if (!turned) {
        // Flat card: identical to the Phase 2 path.
        float2 rotated = float2(local.x * cs - local.y * sn, local.x * sn + local.y * cs);
        float2 point = xform.canvasOrigin + c.center + rotated;
        float2 ndc = point / vp * 2.0 - 1.0;
        clip = float4(ndc.x, -ndc.y, 0.0, 1.0);
    } else {
        // 3D turn: rotate the corner in space, project with a fixed focal distance, and put the
        // perspective divisor in clip.w so the rasterizer interpolates localPos correctly.
        // Paper thickness: the left and right halves sit on opposite faces of a thin slab, so at
        // exactly 90 degrees the card still projects a visible ivory edge instead of vanishing.
        float halfThickness = 0.5 * kCardThickness * cScale;
        // The side follows the visible face, so the thickness always adds to the projected width
        // (never cancels the foreshortened face) on both halves of the turn.
        float sideSign = cos(flip) >= 0.0 ? 1.0 : -1.0;
        float slabZ = stackEdge ? 0.0 : (local.x < 0.0 ? -halfThickness : halfThickness) * sideSign;
        float3 q = cardRotate(float3(local, slabZ), flip, c.tiltX, c.tiltY, c.rotationZ);
        float focal = kFlipFocal * cScale;
        float w = max(focal - q.z, 1.0) / focal;          // clip.w; screen scale = 1 / w
        float2 base = xform.canvasOrigin + c.center;
        float2 ndcCenter = base / vp * 2.0 - 1.0;
        ndcCenter.y = -ndcCenter.y;
        float2 ndcScale = q.xy / vp * 2.0;                  // projected offset = q.xy / w
        clip = float4(ndcCenter.x * w + ndcScale.x, ndcCenter.y * w - ndcScale.y, 0.0, w);

        // Paper lighting while turning: the visible side's normal against a light from above-left.
        float facing = cos(flip) >= 0.0 ? 1.0 : -1.0;
        float3 n = cardRotate(float3(0.0, 0.0, facing), flip, c.tiltX, c.tiltY, c.rotationZ);
        float3 L = normalize(float3(-0.35, -0.45, 0.82));
        float diffuse = clamp(dot(n, L), 0.0, 1.0);
        shade = 1.0 + (diffuse - L.z) * 0.6;
        shade *= 1.0 - 0.10 * abs(sin(flip));
    }

    CardVaryings out;
    out.position = clip;
    out.localPos = local;
    out.halfSize = halfSize;
    out.shadowOffsetLocal = shadowOffsetLocal;
    out.radius = min(c.cornerRadius * min(sx, sy), min(halfSize.x, halfSize.y));
    out.shadowSigma = sigma;
    out.shadowAlpha = shadowAlpha;
    out.contactAlpha = contactAlpha;
    out.sliceIndex = c.sliceIndex;
    out.overlaySlice = c.overlaySlice;
    out.ringWidth = c.ringWidth;
    out.highlightColor = c.highlightColor;
    out.opacity = clamp(c.opacity, 0.0, 1.0);
    out.borderAlpha = c.borderAlpha;
    out.cardScale = cScale;
    out.flags = turned ? (c.flags | (1u << 3)) : (c.flags & ~(1u << 3));
    out.faceSlice = c.faceSlice;
    out.flipAngle = flip;
    out.shade = shade;
    out.cardCenter = c.center;
    out.cardRotation = c.rotationZ;
    out.cardElevation = elev;
    out.cardFlagsRaw = c.flags;
    return out;
}

fragment float4 cardFragment(CardVaryings in [[stage_in]],
                             texture2d_array<float> cardTextures [[texture(0)]],
                             sampler cardSampler [[sampler(0)]]) {
    float r = in.radius;
    float d = sdRoundedBox(in.localPos, in.halfSize, r);
    float aa = max(fwidth(d) * 0.75, 0.001);
    float cardMask = 1.0 - smoothstep(-aa, aa, d);

    float3 bodyRGB = float3(0.0);
    float bodyA = 0.0;

    if (cardMask > 0.0005) {
        if ((in.flags & (1u << 4)) != 0u) {
            // Procedural warm-ivory paper-edge slice for multi-card stack volume.
            float3 paperRGB = srgbToLinear3(in.highlightColor.rgb);
            float4 texel = float4(paperRGB, 1.0);
            if (in.borderAlpha > 0.001) {
                float bw = max(1.0, in.cardScale * 0.95);
                float borderInner = 1.0 - smoothstep(-aa, aa, d + bw);
                float borderA = (1.0 - borderInner) * in.borderAlpha;
                texel.rgb *= (1.0 - borderA);
                texel.a = borderA + texel.a * (1.0 - borderA);
            }
            bodyRGB = texel.rgb * cardMask;
            bodyA = texel.a * cardMask;
        } else {
        float2 uv = (in.localPos / max(in.halfSize, float2(0.001))) * 0.5 + 0.5;
        uint slice = in.sliceIndex;
        bool turned = (in.flags & (1u << 3)) != 0u;
        bool showBack = false;
        if (turned) {
            // Front/back swap exactly at 90 degrees, where the card is edge-on.
            showBack = cos(in.flipAngle) < 0.0;
            slice = showBack ? 52u : in.faceSlice;
            if (showBack) {
                uv.x = 1.0 - uv.x;
            }
        }
        float4 texel = cardTextures.sample(cardSampler, clamp(uv, 0.0, 1.0), slice);
        if (turned) {
            texel.rgb *= in.shade;
            // Edge-on paper band: blend to warm ivory with a faint vertical grain as the card
            // approaches 90 degrees, so the thin edge reads as stacked paper, not a squashed face.
            float edgeOn = smoothstep(0.955, 0.9985, 1.0 - abs(cos(in.flipAngle)));
            if (edgeOn > 0.001) {
                float grain = 0.90 + 0.10 * hash21(float2(floor(in.localPos.y * 0.9), 3.0));
                float3 ivory = srgbToLinear3(float3(0.95, 0.93, 0.87)) * grain;
                texel.rgb = mix(texel.rgb, ivory, edgeOn);
                texel.a = mix(texel.a, 1.0, edgeOn);
            }
        }

        if (in.overlaySlice != kNoOverlay && !turned) {
            float4 ov = cardTextures.sample(cardSampler, clamp(uv, 0.0, 1.0), in.overlaySlice);
            texel.rgb = ov.rgb + texel.rgb * (1.0 - ov.a);
            texel.a = ov.a + texel.a * (1.0 - ov.a);
        }

        if ((in.flags & 1u) != 0u) {
            texel.rgb *= 0.65;
        }

        // Subtle inner border so white paper cards separate cleanly in cascades.
        if (in.borderAlpha > 0.001) {
            float bw = max(1.0, in.cardScale);
            float borderInner = 1.0 - smoothstep(-aa, aa, d + bw);
            float borderA = (1.0 - borderInner) * in.borderAlpha;
            texel.rgb *= (1.0 - borderA);
            texel.a = borderA + texel.a * (1.0 - borderA);
        }

        // Selection / destination / hint ring along the rounded SDF edge.
        if (in.highlightColor.a > 0.001 && in.ringWidth > 0.001) {
            float ringInner = 1.0 - smoothstep(-aa, aa, d + in.ringWidth);
            float ringA = (1.0 - ringInner) * in.highlightColor.a;
            float3 ringRGB = srgbToLinear3(in.highlightColor.rgb);
            texel.rgb = ringRGB * ringA + texel.rgb * (1.0 - ringA);
            texel.a = ringA + texel.a * (1.0 - ringA);
        }

            bodyRGB = texel.rgb * cardMask;
            bodyA = texel.a * cardMask;
        }
    }

    // Analytical Gaussian rounded-rectangle soft shadow (zero extra shadow pass).
    // Skipped for opaque interior pixels where (1.0 - bodyA) is 0 and shadowA is discarded.
    float shadowA = 0.0;
    if (bodyA < 0.999) {
        float shadowMask = roundedBoxShadow(
            -in.halfSize,
            in.halfSize,
            in.localPos - in.shadowOffsetLocal,
            in.shadowSigma,
            r
        );
        shadowA = clamp(shadowMask * in.shadowAlpha, 0.0, 1.0);
        // Tight ambient contact occlusion when a card rests on the felt or overlaps another card
        // (gives fanned tableau columns crisp tactile separation along the top overlap seam).
        if (in.contactAlpha > 0.001) {
            float contactSigma = max(1.15 * in.cardScale, 0.5);
            float contactMask = roundedBoxShadow(
                -in.halfSize,
                in.halfSize,
                in.localPos,
                contactSigma,
                r
            );
            shadowA = max(shadowA, clamp(contactMask * in.contactAlpha, 0.0, 1.0));
        }
    }

    // Premultiplied composition: card body over black shadow, scaled by overall opacity.
    float outA = (bodyA + shadowA * (1.0 - bodyA)) * in.opacity;
    float3 outRGB = bodyRGB * in.opacity;
    return float4(outRGB, outA);
}


// MARK: Table decorators (slot glyphs and pile count badges, textured quads)

vertex DecoratorVaryings decoratorVertex(uint vid [[vertex_id]],
                                         uint iid [[instance_id]],
                                         constant DecoratorInstance *decorators [[buffer(0)]],
                                         constant TableTransform &xform [[buffer(1)]]) {
    DecoratorInstance d = decorators[iid];
    float2 corner = float2(float(vid & 1), float((vid >> 1) & 1));
    float2 local = (corner * 2.0 - 1.0) * d.size * 0.5;
    float2 point = xform.canvasOrigin + d.center + local;
    float2 ndc = point / max(xform.viewportSize, float2(1.0)) * 2.0 - 1.0;
    DecoratorVaryings out;
    out.position = float4(ndc.x, -ndc.y, 0.0, 1.0);
    // corner (0, 0) is the top-left of the quad, which is texel row 0.
    out.uv = corner * d.uvMax;
    out.sliceIndex = d.sliceIndex;
    return out;
}

fragment float4 decoratorFragment(DecoratorVaryings in [[stage_in]],
                                  texture2d_array<float> decoratorTextures [[texture(0)]],
                                  sampler decoratorSampler [[sampler(0)]]) {
    // sRGB texture reads are linear and premultiplied, matching the premultiplied blend.
    return decoratorTextures.sample(decoratorSampler, in.uv, in.sliceIndex);
}


// MARK: Frisco Liquid Glass look + Metal ray tracing

// Cathédrale: outer stained-glass border glow on face-down cards relative to face-up cards.
constant float kCathedraleFaceDownBorderGlow = 0.50;

struct GlassUniforms {
    float3 glowCore;        // linear RGB
    float rayTracing;       // 1 when the TLAS is bound and tracing is enabled
    float3 glowHighlight;   // linear RGB
    float pixelsPerPoint;
    float2 canvasOrigin;
    float2 viewportPoints;
    float time;             // seconds, drives the card-back shimmer
    float instanceCount;
    float foregroundOnTop;  // 0 = Frisco Etched, 1 = Frisco Classic/Monochrome, 2 = Cathédrale stained glass
    float maxCardZ;         // highest card plane in the TLAS (points); nothing can occlude a point at/above it
    float2 movingInfoRange;
    float4 rtShadowBounds;  // canvas points: minX, minY, maxX, maxY where a card can cast shadow/AO
};

// Per-instance data mirrored for ray hits (parallel to the TLAS instance order).
struct RTCardInfo {
    float2 center;      // canvas points
    float2 halfSize;    // points
    float cosNegRot;    // cos(-rotation), precomputed on the CPU
    float sinNegRot;    // sin(-rotation), precomputed on the CPU
    float height;       // points above the felt
    float radius;       // corner radius, points
    float alpha;        // opacity
    float emitterWeight;// physical cards represented by this entry (collapsed stacked emitters)
    uint flags;
    uint pad;
};



// Direction from a surface toward the key light: nearly overhead with a subtle frontal tilt,
// as if looking down at the table from above and slightly in front. Shadows and caustics stay
// anchored directly beneath each card instead of sliding away as decoupled ghost outlines.
static float3 rtLightDirection() {
    return normalize(float3(0.06, -0.14, 0.988));
}

// Resting card count of the pile a card tops (flag bits 8...12), 1 when unknown.
static float rtStackCount(uint flags) {
    uint c = (flags >> 8) & 31u;
    return c == 0u ? 1.0 : float(c);
}

// Light energy multiplier for a stack: every card continuously emits its own share,
// accumulating uniformly as cards stack (from 1 card up to 13+ cards).
static float rtStackEnergy(uint flags) {
    float n = rtStackCount(flags);
    return 1.0 + 0.84 * clamp((n - 1.0) / 12.0, 0.0, 1.0);
}

// Subtle iridescent / prismatic dispersion tint for light-mixing and refractive highlights.
static float3 lgPrismTint(float phase) {
    return 0.5 + 0.5 * cos(6.2831853 * (phase + float3(0.0, 0.33, 0.67)));
}

// Height of a resting card above the felt, in points. Thick stacks (stock, waste,
// foundations) lift their top card by the stack factor stored in borderAlpha.
static float rtRestingHeight(float stackFactor) {
    return 2.0 + 3.0 * clamp(stackFactor, 0.0, 1.0);
}

// Rotate by -rotation using the CPU-precomputed cos/sin stored in RTCardInfo (no trig per pixel).
static float2 rtRotateNeg(float2 v, RTCardInfo info) {
    return float2(v.x * info.cosNegRot - v.y * info.sinNegRot, v.x * info.sinNegRot + v.y * info.cosNegRot);
}

static float2 rtRotate(float2 v, float a) {
    float c = cos(a);
    float sn = sin(a);
    return float2(v.x * c - v.y * sn, v.x * sn + v.y * c);
}

static float rtRoundedBox(float2 p, float2 b, float r) {
    float2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

struct RTHit {
    bool hit;
    uint instance;
    float distance;
    float3 position;
};

// Closest hit, skipping instance 'skip' (the receiver) and rounded-corner misses.
static RTHit rtTrace(instance_acceleration_structure scene,
                     device const RTCardInfo *infos,
                     float3 origin,
                     float3 direction,
                     float minDistance,
                     float maxDistance,
                     uint skip,
                     thread bool &hitTable,
                     uint instanceMask = 0xFFu) {
    RTHit out;
    out.hit = false;
    out.instance = 0;
    out.distance = maxDistance;
    out.position = origin;
    hitTable = false;
    intersector<triangle_data, instancing> tracer;
    tracer.force_opacity(forced_opacity::opaque);
    // Apple Silicon best practice (WWDC22 "Maximize your Metal ray tracing performance").
    tracer.assume_geometry_type(geometry_type::triangle);
    float tMin = minDistance;
    // Rounded-corner misses re-trace at most once or twice; 3 steps is plenty.
    for (int step = 0; step < 3; step++) {
        ray r(origin, direction, tMin, maxDistance);
        intersection_result<triangle_data, instancing> result = tracer.intersect(r, scene, instanceMask);
        if (result.type == intersection_type::none) {
            return out;
        }
        uint inst = result.instance_id;
        float t = result.distance;
        if (inst == skip) {
            tMin = t + 0.05;
            continue;
        }
        float3 p = origin + direction * t;
        // Table instance uses bit 30 so it never collides with stackCountMask (bits 8...12).
        if ((infos[inst].flags & (1u << 30)) == 0u) {
            RTCardInfo info = infos[inst];
            float2 local = rtRotateNeg(p.xy - info.center, info);
            if (rtRoundedBox(local, info.halfSize, info.radius) > 0.0 || info.alpha < 0.5) {
                tMin = t + 0.02;
                continue;
            }
        } else {
            hitTable = true;
        }
        out.hit = true;
        out.instance = inst;
        out.distance = t;
        out.position = p;
        return out;
    }
    return out;
}

// Soft shadow + ambient occlusion from cards above this point. Returns visibility in 0...1.
static float rtVisibility(instance_acceleration_structure scene,
                          device const RTCardInfo *infos,
                          float3 P,
                          uint skip,
                          float2 pixel,
                          float scale,
                          uint instanceMask = 0xFFu) {
    float3 L = rtLightDirection();
    float3 up = float3(0.0, 0.0, 1.0);
    float3 T = normalize(cross(up, L));
    float3 B = cross(L, T);
    // Temporally stable, screen-anchored stratification (no per-frame or per-pixel random seed),
    // so shadows glide with a dragged card instead of flickering.
    float jitter = 0.7;
    float shadow = 0.0;
    const int kShadowRays = 4;
    for (int i = 0; i < kShadowRays; i++) {
        float fi = float(i);
        float ang = jitter + fi * 1.5707963;
        float rad = 0.07 + 0.05 * fi;
        float3 dir = normalize(L + (T * cos(ang) + B * sin(ang)) * rad);
        bool table = false;
        RTHit h = rtTrace(scene, infos, P + float3(0.0, 0.0, 0.15 * scale), dir, 0.05, 900.0 * scale, skip, table, instanceMask);
        if (h.hit && !table) {
            // Closer occluders cast darker, tighter shadows.
            float dz = max(h.position.z - P.z, 0.0);
            shadow += mix(1.0, 0.45, clamp(dz / (70.0 * scale), 0.0, 1.0));
        }
    }
    shadow /= float(kShadowRays);

    // Short-range ambient occlusion: a few rays in the upper hemisphere.
    float ao = 0.0;
    const int kAORays = 2;
    for (int i = 0; i < kAORays; i++) {
        float ang = 2.0 + float(i) * 3.1415926;
        // Keep ambient-occlusion rays mostly vertical. The older sideways cone (0.75, 0.66)
        // skimmed the sides of thick resting stacks and drew a dark hairline on the felt
        // just outside the left edge, and along the top-left edge, only while ray tracing.
        float3 dir = normalize(float3(cos(ang) * 0.35, sin(ang) * 0.35, 0.94));
        bool table = false;
        RTHit h = rtTrace(scene, infos, P + float3(0.0, 0.0, 0.15 * scale), dir, 0.05, 26.0 * scale, skip, table, instanceMask);
        if (h.hit && !table) {
            ao += 1.0 - clamp(h.distance / (26.0 * scale), 0.0, 1.0);
        }
    }
    ao /= float(kAORays);
    return clamp(1.0 - 0.55 * shadow - 0.30 * ao, 0.0, 1.0);
}
// MARK: Frisco Liquid Glass (Dual Kawase backdrop blur + real-time refractive card shader)

struct FullscreenVaryings {
    float4 position [[position]];
    float2 uv;
};

vertex FullscreenVaryings fullscreenCopyVertex(uint vid [[vertex_id]]) {
    float2 pos = float2(vid == 1 ? 3.0 : -1.0, vid == 2 ? -3.0 : 1.0);
    float2 uv = float2(pos.x * 0.5 + 0.5, 0.5 - pos.y * 0.5);
    FullscreenVaryings out;
    out.position = float4(pos, 0.0, 1.0);
    out.uv = uv;
    return out;
}

fragment float4 fullscreenCopyFragment(FullscreenVaryings in [[stage_in]],
                                       texture2d<float> src [[texture(0)]],
                                       sampler samp [[sampler(0)]]) {
    return src.sample(samp, clamp(in.uv, 0.0, 1.0));
}

fragment float4 kawaseDownFragment(FullscreenVaryings in [[stage_in]],
                                   texture2d<float> src [[texture(0)]],
                                   sampler samp [[sampler(0)]],
                                   constant float2 &halfPixel [[buffer(0)]]) {
    float2 uv = in.uv;
    float4 sum = src.sample(samp, clamp(uv, 0.0, 1.0)) * 4.0;
    sum += src.sample(samp, clamp(uv - halfPixel, 0.0, 1.0));
    sum += src.sample(samp, clamp(uv + halfPixel, 0.0, 1.0));
    sum += src.sample(samp, clamp(uv + float2(halfPixel.x, -halfPixel.y), 0.0, 1.0));
    sum += src.sample(samp, clamp(uv + float2(-halfPixel.x, halfPixel.y), 0.0, 1.0));
    return sum * 0.125;
}

fragment float4 kawaseUpFragment(FullscreenVaryings in [[stage_in]],
                                 texture2d<float> src [[texture(0)]],
                                 sampler samp [[sampler(0)]],
                                 constant float2 &halfPixel [[buffer(0)]]) {
    float2 uv = in.uv;
    float4 sum = float4(0.0);
    sum += src.sample(samp, clamp(uv + float2(-halfPixel.x * 2.0, 0.0), 0.0, 1.0));
    sum += src.sample(samp, clamp(uv + float2(-halfPixel.x, halfPixel.y), 0.0, 1.0)) * 2.0;
    sum += src.sample(samp, clamp(uv + float2(0.0, halfPixel.y * 2.0), 0.0, 1.0));
    sum += src.sample(samp, clamp(uv + float2(halfPixel.x, halfPixel.y), 0.0, 1.0)) * 2.0;
    sum += src.sample(samp, clamp(uv + float2(halfPixel.x * 2.0, 0.0), 0.0, 1.0));
    sum += src.sample(samp, clamp(uv + float2(halfPixel.x, -halfPixel.y), 0.0, 1.0)) * 2.0;
    sum += src.sample(samp, clamp(uv + float2(0.0, -halfPixel.y * 2.0), 0.0, 1.0));
    sum += src.sample(samp, clamp(uv + float2(-halfPixel.x, -halfPixel.y), 0.0, 1.0)) * 2.0;
    return sum / 12.0;
}

static float3 lgNoiseAndGrad(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    // Quintic Hermite interpolation for C2-smooth organic refractive waves
    float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    float k0 = a;
    float k1 = b - a;
    float k2 = c - a;
    float k3 = a - b - c + d;
    float val = k0 + k1 * u.x + k2 * u.y + k3 * u.x * u.y;
    float2 grad = du * float2(k1 + k3 * u.y, k2 + k3 * u.x);
    return float3(val * 2.0 - 1.0, grad);
}

static float3 lgSaturateLinear(float3 rgb, float k) {
    float lum = dot(rgb, float3(0.2126, 0.7152, 0.0722));
    return max(float3(0.0), mix(float3(lum), rgb, k));
}

fragment float4 liquidGlassCardFragment(CardVaryings in [[stage_in]],
                                        texture2d_array<float> cardTextures [[texture(0)]],
                                        texture2d<float> backdropBlur [[texture(1)]],
                                        sampler cardSampler [[sampler(0)]],
                                        sampler backdropSampler [[sampler(1)]],
                                        constant float2 &viewportPixels [[buffer(0)]],
                                        constant GlassUniforms &glass [[buffer(1)]],
                                        instance_acceleration_structure rtScene [[buffer(2)]],
                                        device const RTCardInfo *rtInfos [[buffer(3)]],
                                        constant uint &rtSelf [[buffer(4)]]) {
    float r = in.radius;
    float d = sdRoundedBox(in.localPos, in.halfSize, r);
    float aa = max(fwidth(d) * 0.75, 0.001);
    float cardMask = 1.0 - smoothstep(-aa, aa, d);

    float3 bodyRGB = float3(0.0);
    float bodyA = 0.0;
    float3 goldCore = glass.glowCore;
    float3 goldWarm = glass.glowHighlight;
    bool rtOn = glass.rayTracing > 0.5;

    if (cardMask > 0.0005) {
        if ((in.flags & (1u << 4)) != 0u) {
          if ((in.flags & (1u << 6)) != 0u) {
            // Frisco: translucent glass-edge slice (no paper). The rim catches the internal
            // light; the interior stays mostly clear so the felt and lower glass show through.
            float rimLine = 1.0 - smoothstep(-aa, aa, d + max(1.6, in.cardScale * 1.6));
            float rim = 1.0 - rimLine;
            float3 rimRGB = mix(float3(0.92), goldWarm, 0.45);
            bodyRGB = rimRGB * (0.55 * rim * cardMask);
            bodyA = 0.55 * rim * cardMask;
          } else {
            // Luminous frosted glass slab edge for multi-card stack volume (Waste, Stock, Foundations).
            float3 slabRGB = srgbToLinear3(float3(0.86, 0.89, 0.915));
            float3 blueHint = srgbToLinear3(float3(0.529, 0.808, 0.824));
            float rimLine = 1.0 - smoothstep(-aa, aa, d + max(1.4, in.cardScale * 1.25));
            slabRGB = mix(slabRGB, mix(float3(1.0), blueHint, 0.55), (1.0 - rimLine) * 0.55);
            bodyRGB = slabRGB * (0.90 * cardMask);
            bodyA = 0.90 * cardMask;
          }
        } else {
            float2 uv = (in.localPos / max(in.halfSize, float2(0.001))) * 0.5 + 0.5;
            float inside = max(-d, 0.0);
            // Multi-card stack thickness factor (0 = single/cascade card, 1 = 13+ card stack).
            float stackFactor = clamp(in.borderAlpha, 0.0, 1.0);

            // Analytical outward normal of the rounded-box SDF (band-free at all scales).
            float2 q = abs(in.localPos) - (in.halfSize - r);
            float2 sgn = select(float2(-1.0), float2(1.0), in.localPos >= 0.0);
            float2 gradRaw = (max(q.x, q.y) > 0.0)
                ? (max(q, 0.0) * sgn)
                : ((q.x > q.y) ? float2(sgn.x, 0.0) : float2(0.0, sgn.y));
            float2 edgeN = gradRaw / max(length(gradRaw), 0.0001);

            // 1. Two-scale organic refractive distortion + curved perimeter edge lensing
            float2 screenUV = in.position.xy / max(viewportPixels, float2(1.0));
            float cardSeed = float(in.sliceIndex) * 1.37;
            float3 ng1 = lgNoiseAndGrad(uv * float2(3.1, 4.3) + float2(cardSeed, cardSeed * 0.61));
            float3 ng2 = lgNoiseAndGrad(uv * float2(8.2, 11.4) + float2(cardSeed * 1.7, -cardSeed * 0.9));
            float undul = ng1.x * 0.72 + ng2.x * 0.28;

            // On thick multi-card stacks, dampen outward displacement and pull edge samples inward
            // so bare green felt outside the stack silhouette never bleeds through 12-14 cards.
            float dispScale = mix(1.0, 0.35, stackFactor);
            float2 orgOff = (ng1.yz * 0.015 + ng2.yz * 0.0055) * dispScale;

            float rimLensW = max(10.0 * in.cardScale, 3.8);
            float rimT = pow(clamp(1.0 - inside / rimLensW, 0.0, 1.0), 1.65);
            float2 lensOff = -edgeN * rimT * (0.013 * in.cardScale) * dispScale;
            float2 inwardBias = -edgeN * (stackFactor * 0.022 * (0.35 + 0.65 * rimT));
            float2 baseUV = screenUV + inwardBias;
            // Wide band near the silhouette where thick-stack refraction stays as calm as before,
            // so the extra prismatic scatter never reaches the felt outside the pile.
            float edgeCalm = pow(clamp(1.0 - inside / (rimLensW * 3.0), 0.0, 1.0), 1.2);

            // Chromatic dispersion along the curved bevel rim (R/G/B slightly separated).
            // Thick stacks split R/B further, and add a fine crystal-facet offset, so the
            // glass stays prismatic instead of hiding the cards below under white milk.
            float prismSpread = 0.18 * (1.0 + stackFactor * 2.4 * (1.0 - edgeCalm));
            float2 facetDir = ng2.yz / max(length(ng2.yz), 0.0001);
            float2 facetOff = (facetDir * (stackFactor * 0.0075) + ng1.yz * (stackFactor * 0.0045)) * (1.0 - edgeCalm);
            float2 uvR = clamp(baseUV + orgOff + lensOff * (1.0 + prismSpread) + facetOff, 0.002, 0.998);
            float2 uvG = clamp(baseUV + orgOff + lensOff * 1.00, 0.002, 0.998);
            float2 uvB = clamp(baseUV + orgOff + lensOff * (1.0 - prismSpread) - facetOff, 0.002, 0.998);
            float3 frostedMid = float3(
                backdropBlur.sample(backdropSampler, uvR).r,
                backdropBlur.sample(backdropSampler, uvG).g,
                backdropBlur.sample(backdropSampler, uvB).b
            );

            // Wide 4-tap scatter so stacked cards beneath dissolve into lush shifting color washes
            // Wider frosted scatter on thick stacks, but only away from the rim, so the
            // inward edge bias still keeps bare felt from leaking in at the silhouette.
            float scatterWiden = 1.0 + stackFactor * 2.2 * (1.0 - edgeCalm);
            float2 scatter = float2(0.011, 0.011 * (viewportPixels.x / max(viewportPixels.y, 1.0))) * dispScale * scatterWiden;
            float3 frostedWide = (
                backdropBlur.sample(backdropSampler, clamp(uvG + float2( scatter.x,  scatter.y), 0.002, 0.998)).rgb +
                backdropBlur.sample(backdropSampler, clamp(uvG + float2(-scatter.x,  scatter.y), 0.002, 0.998)).rgb +
                backdropBlur.sample(backdropSampler, clamp(uvG + float2( scatter.x, -scatter.y), 0.002, 0.998)).rgb +
                backdropBlur.sample(backdropSampler, clamp(uvG + float2(-scatter.x, -scatter.y), 0.002, 0.998)).rgb
            ) * 0.25;

            float3 transmitted = mix(frostedMid, frostedWide, mix(0.32, 0.68, stackFactor));
            // Energy-conserving adaptive transmission: gently lifts dark felt backdrops while
            // absorbing slightly on already-bright stacked cards so multi-card cascades NEVER
            // compound past 1.0 or pop to flat opaque white!
            float transLum = dot(transmitted, float3(0.2126, 0.7152, 0.0722));
            // Smooth indicator of an already-luminous glass card behind this layer.
            float brightBackdrop = smoothstep(0.22, 0.60, transLum);
            float gain = mix(1.14, 0.72, smoothstep(0.14, 0.66, transLum));
            transmitted = lgSaturateLinear(transmitted, 1.36) * gain;

            // 2. Milky frosted Liquid Glass body (thickens naturally as cards stack in a pile,
            // while letting light pass cleanly through overlapping cascade cards without compounding).
            float3 milkLin = srgbToLinear3(float3(0.915, 0.938, 0.955));
            // Thick stacks no longer ramp toward opaque white milk; the prismatic split and
            // wider scatter above obscure the cards underneath without shifting the hue.
            // The center of a thick stack drops the white milk; the rim keeps the old
            // thickness so the curved edge still hides the felt outside the silhouette.
            float thickMilk = mix(0.03, 0.53, rimT);
            float baseMilk = mix(0.26, thickMilk, pow(stackFactor, 1.4));
            float milk = baseMilk * mix(1.0, 0.44, brightBackdrop * (1.0 - stackFactor));
            float3 body = mix(transmitted, milkLin, milk);
            body *= (1.0 + 0.026 * undul);

            // Fine frosted micro-grain & diagonal glass sheen
            float fineGrain = hash21(floor(in.localPos * 2.2) + float2(cardSeed, 7.0)) - 0.5;
            body *= (1.0 + 0.018 * fineGrain);
            float diag = -((uv.x - 0.5) * 0.72 + (uv.y - 0.5) * 0.68);
            body *= (1.0 + 0.055 * diag);
            float sheenCenter = 0.42 + 0.08 * sin(in.flipAngle);
            float sheenBand = exp(-pow(((uv.x * 0.85 + uv.y * 0.65) - sheenCenter) / 0.26, 2.0));
            body += (1.0 - body) * (0.062 * sheenBand * mix(1.0, 0.50, brightBackdrop));

            // 3. Center-out internal light radiating smoothly from the card core outward
            // (never a bright border ring — fades gently toward the translucent crystal edges).
            float2 fromCenter = (uv - float2(0.50, 0.50)) * float2(1.18, 0.92);
            float rc = length(fromCenter);
            float coreGlow = exp(-rc * rc * 2.4);
            float spreadGlow = exp(-rc * rc * 0.85);
            float internalLight = (coreGlow * 0.62 + spreadGlow * 0.38) * (0.86 + 0.14 * undul);
            // Energy-conserving emission attenuation on bright glass backdrops prevents 3-7 card
            // cascades (resting or dragged) and cards peeling off/landing on stock/waste from
            // compounding brightness into a 1-frame flash.
            bool isMovingFlag = (in.flags & ((1u << 1) | (1u << 2))) != 0u;
            // 0 while a card is lifted, 1 once it is at rest. A moving card converges to the
            // resting look as its elevation reaches 0, so touchdown does not change its light in one frame.
            float landingSettle = isMovingFlag ? (1.0 - smoothstep(0.0, 0.12, clamp(in.cardElevation, 0.0, 1.0))) : 1.0;
            float movingAtten = mix(1.0, 0.16, brightBackdrop);
            float restingAtten = mix(1.0, 0.30, brightBackdrop * (1.0 - stackFactor * 0.6));
            float cascadeEmitAtten = mix(movingAtten, restingAtten, landingSettle);
            // Smooth center-out tint of the frosted glass slab (-15% calmer center so luminous suits/numbers pop).
            body = mix(body, body * mix(float3(1.0), goldWarm * 1.05, 0.74) + goldCore * (0.068 * cascadeEmitAtten), 0.72 * internalLight);

            // 4. Crisp crystal Apple Liquid Glass bevel rim (neutral clear glass specular so the
            // internal Golden Gate / The Bay / Fog City color unmistakably comes from the center, not borders).
            float2 light2D = normalize(float2(-0.64, -0.77));
            float rimW = max(4.2 * in.cardScale, 1.8);
            float rimSlope = 1.0 - clamp(inside / rimW, 0.0, 1.0);
            float lit = clamp(-dot(edgeN, light2D), 0.0, 1.0);
            float shadeEdge = clamp(dot(edgeN, light2D), 0.0, 1.0);

            float rimBand = pow(rimSlope, 1.65);
            body *= (1.0 - 0.13 * rimBand * shadeEdge);
            float prismEdgePhase = atan2(uv.y - 0.5, uv.x - 0.5) * 0.15915 + (uv.x + uv.y) * 0.35 + glass.time * 0.015;
            float3 prismEdge = lgPrismTint(prismEdgePhase);
            float3 rimTint = mix(mix(float3(1.0), goldWarm, 0.15), prismEdge, 0.14 * rimBand);
            float specRim = rimBand * (0.20 + 0.80 * pow(lit, 1.35));
            body += (1.0 - body) * (0.68 * specRim) * rimTint;

            float edgeLine = clamp(1.0 - inside / max(1.0 * in.cardScale, 0.8), 0.0, 1.0);
            body += (1.0 - body) * (edgeLine * (0.34 + 0.66 * lit));
            body *= (1.0 - 0.10 * edgeLine * shadeEdge);

            float innerDark = exp(-pow((inside - rimW * 0.95) / max(1.6 * in.cardScale, 0.8), 2.0)) * (0.25 + 0.75 * shadeEdge);
            body *= (1.0 - 0.065 * innerDark);

            // Soft highlight roll-off on the passive glass slab
            body = body / (1.0 + max(body - 0.88, 0.0) * 0.60);

            // 5. Ray-traced soft shadows / AO on the passive frosted glass slab ONLY,
            // followed by true per-card physical emission (ZERO artificial stackCount boost in RT mode;
            // light from lower cards in a pile naturally leaks upward through the translucent glass!).
            float stackEnergy = rtOn ? 1.0 : rtStackEnergy(in.cardFlagsRaw);
            float3 rtSurfaceAdd = float3(0.0);
            float underBleed = 0.0;
            float rtVis = 1.0;
            if (rtOn && d < 0.0) {
                float scale = max(in.cardScale, 0.4);
                float3 P = float3(in.cardCenter + rtRotate(in.localPos, in.cardRotation), 0.0);
                bool rtMovingFlag = (in.flags & ((1u << 1) | (1u << 2))) != 0u;
                float landingSettleRT = rtMovingFlag ? (1.0 - smoothstep(0.0, 0.12, clamp(in.cardElevation, 0.0, 1.0))) : 1.0;
                // Continuous height matching RayTracingScene.swift (zero snap when flagMoving clears).
                P.z = (rtRestingHeight(in.borderAlpha) + clamp(in.cardElevation, 0.0, 1.0) * 36.0) * scale;
                // Exact early-out: if no card plane is above P, no shadow/AO ray can hit a card.
                float vis = 1.0;
                if (P.z < glass.maxCardZ - 0.5) {
                    vis = rtVisibility(rtScene, rtInfos, P, 0xFFFFFFFFu, in.position.xy, scale);
                }
                rtVis = vis;
                // Gentle shadow on passive external light only, so revealed cards beneath a dragged card never go dark.
                body *= mix(0.84, 1.0, vis);

                // Natural upward light transmission through squarely stacked resting piles ONLY.
                // Held/moving cards stay at the same balanced brightness as resting cards (no lift boost).
                uint totalInfo = uint(max(glass.instanceCount, 0.0));
                bool isMovingCard = ((in.flags & ((1u << 1) | (1u << 2))) != 0u) || (in.cardElevation > 0.05);
                float restingLightWeight = isMovingCard ? landingSettleRT : 1.0;
                if (restingLightWeight > 0.001 && in.borderAlpha > 0.001) {
                    for (uint ei = 0u; ei < totalInfo; ei++) {
                        RTCardInfo einfo = rtInfos[ei];
                        if ((einfo.flags & (1u << 30)) != 0u || einfo.alpha < 0.5) { continue; }
                        float dz = P.z - einfo.height;
                        if (dz <= 0.12 * scale) { continue; }
                        float2 dxy = abs(P.xy - einfo.center);
                        if (dxy.x > einfo.halfSize.x * 1.15 || dxy.y > einfo.halfSize.y * 1.15) { continue; }
                        float2 uSub = rtRotateNeg(P.xy - einfo.center, einfo) / max(einfo.halfSize, float2(1.0));
                        float radSub = exp(-dot(uSub, uSub) * 1.35);
                        float zAtten = exp(-dz / (14.0 * scale));
                        underBleed += radSub * zAtten * einfo.emitterWeight;
                    }
                    underBleed *= restingLightWeight;
                }

                // Bevel normal: flat in the middle, tilting outward across the rim.
                float rimT2 = pow(clamp(1.0 - inside / max(8.5 * scale, 3.0), 0.0, 1.0), 1.45);
                float3 N = normalize(float3(edgeN * rimT2 * 0.85, 1.0));
                float3 V = float3(0.0, 0.0, 1.0);

                // Reflection: crisp specular image of nearby cards / table with subtle prismatic dispersion.
                float3 R = reflect(-V, N);
                R.z = max(R.z, 0.08);
                bool tableHit = false;
                RTHit rh;
                rh.hit = false;
                rh.instance = 0;
                rh.distance = 0.0;
                rh.position = P;
                // On the flat interior N = (0,0,1), so R points straight up and can only hit a card
                // above P; when vis says nothing is above, skip the ray (exact).
                if (rimT2 > 0.01 || vis < 0.99) {
                    rh = rtTrace(rtScene, rtInfos, P + float3(0.0, 0.0, 0.2 * scale), normalize(R), 0.05, 700.0 * scale, 0xFFFFFFFFu, tableHit);
                }
                float fresnel = 0.04 + 0.96 * pow(1.0 - clamp(dot(N, V), 0.0, 1.0), 3.0);
                if (rh.hit && !tableHit) {
                    float fade = 1.0 - clamp(rh.distance / (420.0 * scale), 0.0, 1.0);
                    float3 reflTint = mix(mix(float3(1.0), goldWarm, 0.25), prismEdge, 0.22);
                    rtSurfaceAdd += (0.18 + 0.45 * rimT2) * fresnel * 2.4 * fade * reflTint;
                }

                // Subtle prismatic refraction shimmer through the glass.
                // focus = rimT2 * (...) is exactly 0 on the flat interior (~85% of the card), so skip the ray there.
                float3 T = rimT2 > 0.01 ? refract(-V, N, 1.0 / 1.5) : float3(0.0);
                if (dot(T, T) > 0.001 && T.z < -0.001) {
                    bool tableHit2 = false;
                    RTHit th = rtTrace(rtScene, rtInfos, P - float3(0.0, 0.0, 0.3 * scale), normalize(T), 0.05, 700.0 * scale, 0xFFFFFFFFu, tableHit2);
                    if (th.hit) {
                        float focus = rimT2 * (0.28 + 0.72 * rimT2);
                        float pool = focus * (1.0 - clamp(th.distance / (260.0 * scale), 0.0, 1.0));
                        float3 causticTint = mix(goldWarm, prismEdge, 0.32);
                        rtSurfaceAdd += causticTint * pool * (tableHit2 ? 0.07 : 0.12);
                    }
                }

                // Subtle reciprocal card-to-card light bounce: stationary glass cards beneath or
                // adjacent to a dragged/passing glass card softly catch a gentle tinted sheen and
                // bevel-rim reflection from the passing card's internal light without washing out faces.
                uint movingStart = uint(max(glass.movingInfoRange.x, 0.0));
                uint movingEnd = min(uint(max(glass.movingInfoRange.y, 0.0)), totalInfo);
                if (restingLightWeight > 0.001 && movingStart < movingEnd) {
                    float bounceSum = 0.0;
                    for (uint ei = movingStart; ei < movingEnd; ei++) {
                        RTCardInfo einfo = rtInfos[ei];
                        if ((einfo.flags & (1u << 30)) != 0u || einfo.alpha < 0.5) { continue; }
                        if ((einfo.flags & ((1u << 1) | (1u << 2))) == 0u) { continue; }
                        float2 delta = P.xy - einfo.center;
                        float2 reach = einfo.halfSize * 2.15 + float2(32.0 * scale);
                        if (abs(delta.x) > reach.x || abs(delta.y) > reach.y) { continue; }
                        float2 uMov = rtRotateNeg(delta, einfo) / max(einfo.halfSize * 1.35, float2(1.0));
                        float r2 = dot(uMov, uMov);
                        float dz = max(einfo.height - P.z, 0.0);
                        // Smoothly fade bounce in only once a card has lifted clear of the stack,
                        // preventing a 1-frame luminance flash as cards peel off or land on stock/waste.
                        float liftGate = smoothstep(4.0 * scale, 20.0 * scale, dz);
                        if (liftGate <= 0.001) { continue; }
                        float zNorm = dz / max(48.0 * scale, 1.0);
                        float zFade = liftGate / (1.0 + zNorm * zNorm);
                        float prox = exp(-r2 * 0.72) * zFade;
                        float2 toMover = -delta / max(length(delta), 1.0);
                        float rimCatch = rimT2 * (0.35 + 0.65 * max(dot(edgeN, toMover), 0.0));
                        bounceSum += prox * (0.28 + 0.92 * rimCatch);
                    }
                    if (bounceSum > 0.002) {
                        float stackCalm = 1.0 - 0.50 * clamp(in.borderAlpha, 0.0, 1.0);
                        float bounce = 1.0 - exp(-bounceSum * 0.65);
                        float3 bounceTint = mix(goldWarm, goldCore, 0.42);
                        rtSurfaceAdd += bounceTint * bounce * stackCalm * restingLightWeight * (0.08 + 0.12 * rimT2);
                    }
                }
            }

            // Continuous self-emitted center-out internal light (-15% calmer center):
            // every physical card emits its own steady unit of light, attenuated cleanly over
            // already-bright glass backdrops so stacked cascades stay rich and never wash out.
            float emitStrength = rtOn ? 1.0 : 0.65;
            body += goldCore * coreGlow * 0.102 * emitStrength * stackEnergy * cascadeEmitAtten;
            body += goldWarm * spreadGlow * 0.051 * emitStrength * stackEnergy * cascadeEmitAtten;
            if (rtOn && underBleed > 0.001) {
                float bleedFactor = 1.0 - exp(-underBleed * 0.075);
                body += (goldCore * 0.125 + goldWarm * 0.055) * bleedFactor;
            }
            // Chroma-preserving highlight roll-off: compress by the brightest channel so
            // bright gold, teal, and mist keep their hue instead of washing toward white.
            float bodyPeak = max(body.r, max(body.g, body.b));
            float bodyRolled = bodyPeak / (1.0 + max(bodyPeak - 0.80, 0.0) * 0.80);
            body *= bodyRolled / max(bodyPeak, 1e-4);

            // 6. Foreground layer (indices, pips, court art, or card back).
            // Frisco Classic & Monochrome: glossy Onyx / Colored Liquid Glass ON TOP of the glass!
                // Frisco Etched: artwork stays embedded INSIDE the glass!
            uint slice = in.sliceIndex;
            bool turned = (in.flags & (1u << 3)) != 0u;
            float2 fgUV = uv;
            if (turned) {
                bool showBack = cos(in.flipAngle) < 0.0;
                slice = showBack ? 52u : in.faceSlice;
                if (showBack) {
                    fgUV.x = 1.0 - fgUV.x;
                }
            }
            float4 fg = cardTextures.sample(cardSampler, clamp(fgUV, 0.0, 1.0), slice);
            bool isStainedGlass = glass.foregroundOnTop > 1.5;
            bool fgOnTop = glass.foregroundOnTop > 0.5;

            if (isStainedGlass) {
                // Cathédrale Gothic stained glass: genuine translucent leaded stained glass.
                // Dark lead cames stay 100% opaque metal; front corner medallions stay crisp high-contrast
                // frosted ivory; colored stained-glass panes & outer border transmit and Beer-Lambert-filter
                // the real-time refracted backdrop (stars, felt, and underlying cards in cascades).
                float3 paneRGB = fg.rgb;
                float paneLum = dot(paneRGB, float3(0.2126, 0.7152, 0.0722));
                // 0 on opaque dark lead cames, 1 on translucent stained-glass panes.
                float glassMask = smoothstep(0.012, 0.052, paneLum);

                // Border and front-medallion masks (symmetric outer border on both front & Rose Window back).
                float inBorderX = max(1.0 - smoothstep(0.068, 0.074, fgUV.x), smoothstep(0.926, 0.932, fgUV.x));
                float inBorderY = max(1.0 - smoothstep(0.049, 0.054, fgUV.y), smoothstep(0.946, 0.951, fgUV.y));
                float borderBand = max(inBorderX, inBorderY);
                float medMask = 0.0;
                if (slice != 52u) {
                    float topLeftMed = (1.0 - smoothstep(0.210, 0.222, fgUV.x)) * (1.0 - smoothstep(0.252, 0.264, fgUV.y));
                    float botRightMed = smoothstep(0.778, 0.790, fgUV.x) * smoothstep(0.736, 0.748, fgUV.y);
                    medMask = max(topLeftMed, botRightMed);
                }
                float borderGlass = borderBand * glassMask * (1.0 - medMask);

                // Beer-Lambert stained-glass transmission: colored panes filter and transmit the
                // refracted backdrop (stars, nebula, felt, and cards beneath) rather than painting over it.
                float3 lightTint = mix(goldCore, goldWarm, 0.42);
                float3 glassFilter = clamp(lgSaturateLinear(paneRGB, 1.28) * 1.48 + float3(0.05), 0.0, 1.0);
                float3 filteredBackdrop = transmitted * glassFilter * 1.48;
                float3 clearThrough = transmitted * 0.35;

                // Intrinsic jewel-toned glass body (semi-transparent) + Beer-Lambert filtered backdrop + clear frosted bleed.
                float3 translucentPane = paneRGB * 0.48 + filteredBackdrop + clearThrough;
                // Keep corner index medallions crisp & high-contrast (light 16% frosted glass feel).
                float3 crispMedallion = mix(paneRGB, paneRGB * 0.84 + transmitted * 0.20, 0.82);
                // Blend by glassMask (lead stays 100% opaque) and medMask.
                float3 stained = mix(paneRGB, mix(translucentPane, crispMedallion, medMask), glassMask);

                // Balanced Internal Light backlighting through the translucent panes (keeps ruby/cobalt vivid).
                float3 warmFactor = mix(float3(1.0), float3(0.84) + lightTint * 0.46, 0.36 * glassMask * (1.0 - medMask * 0.75));
                stained = stained * warmFactor
                    + lightTint * (0.068 * coreGlow + 0.036 * spreadGlow) * glassMask * (1.0 - medMask * 0.65) * emitStrength;

                // Luminous translucent outer stained-glass border reacting to Internal Light (front + back).
                // Face-down Rose Window backs keep the same border but glow at about half intensity,
                // so face-down cards recede and face-up cards on top read as the foreground plane.
                // slice is the side currently shown, so a 3D flip switches exactly when the side does.
                if (borderGlass > 0.001) {
                    float faceDownBorder = (slice == 52u) ? kCathedraleFaceDownBorderGlow : 1.0;
                    float3 borderFilter = clamp(lightTint * 1.35 + float3(0.10), 0.0, 1.0);
                    float3 borderLit = paneRGB * (0.20 + 0.78 * lightTint)
                        + transmitted * borderFilter * 0.78
                        + transmitted * 0.26
                        + goldCore * (0.16 * emitStrength)
                        + goldWarm * (0.10 * specRim);
                    borderLit *= faceDownBorder;
                    stained = mix(stained, borderLit, borderGlass * 0.92);
                }

                // Crystal glass bevel specular + ray-traced shadows, reflections, and caustics.
                if (rtOn) {
                    stained *= mix(0.84, 1.0, rtVis);
                    if (underBleed > 0.001) {
                        float bleedFactor = 1.0 - exp(-underBleed * 0.070);
                        stained += (goldCore * 0.09 + goldWarm * 0.04) * bleedFactor * glassMask;
                    }
                    stained += (1.0 - stained) * rtSurfaceAdd * 0.58;
                }
                stained *= (1.0 - 0.11 * rimBand * shadeEdge);
                stained += (1.0 - stained) * (0.42 * specRim) * rimTint;
                stained += (1.0 - stained) * (edgeLine * (0.24 + 0.50 * lit));

                // Soft chroma-preserving highlight roll-off.
                float sPeak = max(stained.r, max(stained.g, stained.b));
                float sRolled = sPeak / (1.0 + max(sPeak - 0.88, 0.0) * 0.75);
                stained *= sRolled / max(sPeak, 1e-4);

                // Covered top-right suit overlay in Compact / Normal cascades.
                if (in.overlaySlice != kNoOverlay && !turned) {
                    float4 ov = cardTextures.sample(cardSampler, clamp(fgUV, 0.0, 1.0), in.overlaySlice);
                    if (ov.a > 0.002) {
                        stained = ov.rgb + stained * (1.0 - ov.a);
                    }
                }

                body = stained;
            } else if (slice == 52u) {
                // Card back: center-out diamond emblem glow + shimmering lattice.
                if (fg.a > 0.002) {
                    float3 straight = fg.rgb / fg.a;
                    float lum = dot(straight, float3(0.2126, 0.7152, 0.0722));
                    float warm = straight.r - straight.b;
                    float lattice = smoothstep(0.10, 0.45, warm) * smoothstep(0.08, 0.35, lum);
                    float3 tinted = mix(goldCore, goldWarm, smoothstep(0.25, 0.85, lum));
                    float3 recolored = tinted * (lum / max(dot(tinted, float3(0.2126, 0.7152, 0.0722)), 0.05));
                    straight = mix(straight, min(recolored, float3(1.0)), lattice * 0.85);
                    float sweep = fgUV.x * 0.62 + fgUV.y * 0.78;
                    float phase = fract(glass.time * 0.11 + (in.cardCenter.x + in.cardCenter.y) * 0.0011
                                        + in.cardRotation * 0.35 + in.flipAngle * 0.08);
                    float band = exp(-pow((sweep - (-0.2 + 1.8 * phase)) / 0.11, 2.0));
                    float ridge = lattice * (0.35 + 0.65 * smoothstep(0.2, 0.7, lum));
                    straight += mix(goldWarm, float3(1.0), 0.45) * band * ridge * 0.75;
                    float latticeAtten = isMovingFlag ? mix(1.0, 0.48, brightBackdrop) : 1.0;
                    straight += mix(goldWarm, float3(1.0), 0.35) * lattice * (0.18 + 0.55 * spreadGlow) * (rtOn ? 1.0 : 0.6) * stackEnergy * latticeAtten;
                    fg.rgb = min(straight, float3(1.0)) * fg.a;
                }
                float backEmitAtten = isMovingFlag ? mix(1.0, 0.28, brightBackdrop) : 1.0;
                body += goldCore * coreGlow * (rtOn ? 0.32 : 0.19) * stackEnergy * backEmitAtten * (1.0 - fg.a * 0.35);
                body += goldWarm * spreadGlow * (rtOn ? 0.153 : 0.085) * stackEnergy * backEmitAtten * (1.0 - fg.a * 0.5);
                body = fg.rgb + body * (1.0 - fg.a);
                body += (1.0 - body) * rtSurfaceAdd;
            } else {
                // Face-up cards: strongly luminous 50% translucent colored Liquid Glass for suits,
                // numbers, and artwork, with rich two-ring emissive bloom & prismatic light mixing.
                // Across ALL 3 SF variations, corner indices (top-left & bottom-right) sit ON TOP
                // of the glass; in SF 3 (Gravado), only central art/pips stay inside.
                // Suit/number emissive bloom: 2 hardware trilinear mipmap taps replace the old
                // 16-tap ring (CardTextureAtlas already builds per-slice mipmaps). The level-0
                // sample is blended in so the halo keeps the crisp inner ring of v4.
                float4 sIn = cardTextures.sample(cardSampler, clamp(fgUV, 0.0, 1.0), slice, level(2.3));
                float4 sOut = cardTextures.sample(cardSampler, clamp(fgUV, 0.0, 1.0), slice, level(3.4));
                // v4 calibration: a box-filtered mip averages lower than the v4 8-point ring taps
                // (which sat on the ink outline), so gains restore v4's halo radius and intensity.
                const float kInnerGain = 1.15;
                const float kOuterGain = 1.25;
                float haloInner = min(sIn.a * kInnerGain, 1.0);
                float haloOuter = min(sOut.a * kOuterGain, 1.0);
                float3 haloRGB = min(sIn.rgb * kInnerGain, float3(1.0)) * 0.68 + min(sOut.rgb * kOuterGain, float3(1.0)) * 0.32;
                float haloTotal = haloInner * 0.65 + haloOuter * 0.35;

                float ink = fg.a;
                float3 inkRGB = ink > 0.002 ? fg.rgb / ink : float3(0.0);
                float inkLum = dot(inkRGB, float3(0.2126, 0.7152, 0.0722));
                float redness = inkRGB.r - max(inkRGB.g, inkRGB.b);
                float redInk = smoothstep(0.08, 0.30, redness);
                float darkInk = (1.0 - smoothstep(0.18, 0.45, inkLum)) * (1.0 - redInk);
                float3 haloStraight = haloTotal > 0.002 ? haloRGB / haloTotal : inkRGB;
                float haloLum = dot(haloStraight, float3(0.2126, 0.7152, 0.0722));
                float haloRed = smoothstep(0.05, 0.24, haloStraight.r - max(haloStraight.g, haloStraight.b));
                float haloDark = (1.0 - smoothstep(0.18, 0.45, haloLum)) * (1.0 - haloRed);

                // Vivid self-luminous emission colors:
                // - Red suits/numbers: glowing deep crimson-ruby light
                // - Black suits/numbers: luminous cool pearl-cyan / silver-indigo onyx light
                // - Court artwork: saturated self-luminous hues
                // Linear RGB: keep G/B ultra-low for ruby so red glows rich crimson (never pastel pink!).
                float3 redGlow = float3(1.0, 0.005, 0.010);
                float3 pearlGlow = float3(0.42, 0.66, 1.0);
                float3 artGlow = clamp(pow(max(haloStraight, float3(0.001)), float3(1.15)) * 1.35 + goldWarm * 0.08, 0.0, 1.0);
                float3 glowHalo = mix(mix(artGlow, pearlGlow, haloDark), redGlow, haloRed);

                float amount = rtOn ? 1.40 : 1.00;
                float innerMask = clamp(haloInner - ink * 0.40, 0.0, 1.0) * (1.0 - ink);
                float outerMask = clamp(haloOuter - ink * 0.30, 0.0, 1.0) * (1.0 - ink);

                // Iridescent prismatic dispersion ("arco-íris i wanna be") where suit light mixes with card light.
                float mixPrismPhase = (fgUV.x * 1.65 - fgUV.y * 1.25) + rc * 0.85 + glass.time * 0.012;
                float3 mixPrism = lgPrismTint(mixPrismPhase);
                float3 haloWithPrism = mix(glowHalo, mix(glowHalo, mixPrism, 0.42), 0.32 * spreadGlow);
                float3 emissiveBloom = haloWithPrism * (innerMask * 0.58 + outerMask * 0.24) * amount * stackEnergy;

                // Corner index zones (top-left & bottom-right rank + corner suit pip) are ALWAYS on top
                // of the glass across all 3 SF variations for crisp legibility; only center art/pips stay
                // inside the glass in SF 3 (Gravado).
                bool inCornerZone = (fgUV.x < 0.195 && fgUV.y < 0.265) || (fgUV.x > 0.805 && fgUV.y > 0.735);
                bool renderOnTop = fgOnTop || inCornerZone;

                if (renderOnTop) {
                    body += (1.0 - body) * rtSurfaceAdd;
                }
                // Apply rich colored emissive bloom onto the frosted card glass around every pip/number/drawing!
                // Blend additively with soft saturation preservation so red/colored halos glow unmistakably even on bright glass.
                body = mix(body, body * mix(float3(1.0), haloWithPrism * 1.10, 0.46), clamp((innerMask * 0.65 + outerMask * 0.35), 0.0, 0.55));
                body += emissiveBloom * (1.0 - body * 0.58);

                if (ink > 0.002) {
                    // v1.1.2: the v1.1.1 ramp still hardened partial coverage on thin court linework
                    // (the K, the inner frame, the sword, hair and beard), leaving a stair-stepped
                    // bright fringe. Widen the ramp with the screen-space footprint of the ink so a
                    // magnified stroke keeps its partial coverage instead of snapping to on or off.
                    float inkFootprint = fwidth(ink);
                    float inkAA = clamp(inkFootprint * 1.6, 0.12, 0.34);
                    float gemMask = smoothstep(max(0.005, 0.10 - inkAA), min(0.88, 0.62 + inkAA), ink);
                    // Thin strokes are almost all edge, so their alpha gradient flips from pixel to
                    // pixel and the gem rim and specular sparkle along them. Calm both as the ink
                    // footprint grows; broad filled areas keep the full Liquid Glass rim.
                    float thinInk = smoothstep(0.05, 0.28, inkFootprint);
                    float rimCalm = mix(1.0, 0.22, thinInk);
                    float specCalm = mix(1.0, 0.30, thinInk);
                    // Domed 3D Liquid Glass normal from 4-tap alpha gradient.
                    float2 gStep = float2(0.0042, 0.0030);
                    float aR = cardTextures.sample(cardSampler, clamp(fgUV + float2( gStep.x, 0.0), 0.0, 1.0), slice).a;
                    float aL = cardTextures.sample(cardSampler, clamp(fgUV + float2(-gStep.x, 0.0), 0.0, 1.0), slice).a;
                    float aD = cardTextures.sample(cardSampler, clamp(fgUV + float2(0.0,  gStep.y), 0.0, 1.0), slice).a;
                    float aU = cardTextures.sample(cardSampler, clamp(fgUV + float2(0.0, -gStep.y), 0.0, 1.0), slice).a;
                    float3 gemN = normalize(float3((aL - aR) * 2.8, (aU - aD) * 2.8, 1.0));
                    float3 L_gem = normalize(float3(-0.55, -0.65, 0.92));
                    float3 H_gem = normalize(L_gem + float3(0.0, 0.0, 1.0));
                    float gemSpec = pow(max(dot(gemN, H_gem), 0.0), 72.0);
                    float gemFresnel = pow(1.0 - clamp(gemN.z, 0.0, 1.0), 1.6);
                    float tightRim = pow(gemFresnel, 1.5);

                    // 50% translucent colored Liquid Glass refracting the glowing frosted card beneath:
                    float3 refractedSlab = body * (0.95 + 0.35 * spreadGlow);

                    // 1) 50% Translucent Smoky Obsidian-Onyx Liquid Glass (Spades / Clubs / Black Numbers):
                    //    Deep jewel-like dark obsidian core transmitting 50% smoky refracted glass + luminous rim & spec!
                    float3 obsidianCore = float3(0.003, 0.004, 0.007);
                    float3 obsidianTransmitted = refractedSlab * float3(0.042, 0.052, 0.078);
                    float3 onyxGlass = mix(obsidianCore, obsidianTransmitted, 0.50);
                    float3 onyxLit = onyxGlass
                        + mix(float3(1.0), mixPrism, 0.28) * (gemSpec * 1.40 * specCalm)
                        + mix(pearlGlow, mixPrism, 0.36) * (tightRim * smoothstep(0.20, 0.65, ink) * 1.05 * amount * stackEnergy * rimCalm);

                    // 2) 50% Translucent Luminous Ruby Liquid Glass (Hearts / Diamonds / Red Numbers):
                    //    True Beer-Lambert ruby glass: transmits 50% glowing red light, filters out G/B (zero pink!).
                    float3 rubyCore = float3(0.30, 0.002, 0.005);
                    float3 rubyTransmitted = float3(refractedSlab.r * 0.78, refractedSlab.g * 0.003, refractedSlab.b * 0.007);
                    float3 rubyGlass = mix(rubyCore, rubyTransmitted, 0.50);
                    float3 rubyLit = rubyGlass
                        + redGlow * (0.28 * amount * stackEnergy)
                        + mix(float3(1.0), mixPrism, 0.20) * (gemSpec * 1.15 * specCalm)
                        + mix(redGlow, mixPrism, 0.28) * (tightRim * 0.85 * amount * rimCalm);

                    // 3) 50% Translucent Colored Liquid Glass for Court Artwork:
                    //    Rich jewel-toned translucent glass preserving deep ink contrast + luminous colored glow!
                    float3 artTint = pow(max(inkRGB, float3(0.005)), float3(1.12));
                    float3 artTransmitted = refractedSlab * artTint * 0.92;
                    float3 artGlass = mix(inkRGB * 0.78, artTransmitted, 0.50);
                    float3 artLit = artGlass
                        + artGlow * (0.16 * amount * stackEnergy)
                        + mix(float3(1.0), mixPrism, 0.25) * (gemSpec * 1.05 * specCalm)
                        + mix(artGlow, mixPrism, 0.30) * (tightRim * 0.68 * amount * rimCalm);

                    float3 finalGem = mix(mix(artLit, onyxLit, darkInk), rubyLit, redInk);
                    // SF deck pips have built-in partial alpha (~0.55-0.75); normalize coverage with
                    // smoothstep so our 50% translucent colored Liquid Glass controls the exact
                    // filtered transmission instead of unfiltered bright card yellow washing out the hue!
                    // Preserve texture subpixel anti-aliasing with screen-space derivative width
                    // while keeping SF deck pips (~0.55-0.75 alpha) richly saturated.
                    if (renderOnTop) {
                        // Subtle smooth bevel contact line without harsh stepped fringing on thin strokes.
                        float raiseEdge = clamp(gemMask * (1.0 - gemMask) * 2.8, 0.0, 1.0) * smoothstep(0.08, 0.38, ink);
                        body *= (1.0 - 0.10 * raiseEdge);
                    }
                    body = min(finalGem, float3(1.0)) * gemMask + body * (1.0 - gemMask);
                }

                if (!renderOnTop) {
                    // SF 3 (Gravado) central artwork/pips ONLY:
                    // subtle top-glass frosted veil & ray-traced surface reflections over the embedded center design.
                    body = mix(body, mix(body, milkLin, 0.07) + goldWarm * (0.035 * coreGlow), 0.24);
                    body += (1.0 - body) * rtSurfaceAdd;
                }

                // Far-right covered suit overlay (Compact / Normal spacing on all 3 SF variations):
                // ALWAYS rendered ON TOP of the glass with matching 50% translucent luminous Liquid Glass!
                if (in.overlaySlice != kNoOverlay && !turned) {
                    float4 ov = cardTextures.sample(cardSampler, clamp(fgUV, 0.0, 1.0), in.overlaySlice);
                    float4 sOv = cardTextures.sample(cardSampler, clamp(fgUV, 0.0, 1.0), in.overlaySlice, level(2.3));
                    float ovHalo = ov.a * 0.0 + sOv.a * (1.0 - 0.0);
                    float3 ovHaloRGB = ov.rgb * 0.0 + sOv.rgb * (1.0 - 0.0);
                    if (ovHalo > 0.002 || ov.a > 0.002) {
                        float3 ovStraight = ov.a > 0.002 ? ov.rgb / ov.a : (ovHalo > 0.002 ? ovHaloRGB / ovHalo : float3(0.0));
                        float ovRed = smoothstep(0.08, 0.30, ovStraight.r - max(ovStraight.g, ovStraight.b));
                        float3 ovGlow = mix(pearlGlow, redGlow, ovRed);
                        float ovMask = clamp(ovHalo - ov.a * 0.4, 0.0, 1.0) * (1.0 - ov.a);
                        body += mix(ovGlow, mixPrism, 0.25) * ovMask * 0.70 * amount;
                        if (ov.a > 0.002) {
                            float3 ovRefr = body * (0.95 + 0.30 * spreadGlow);
                            float3 ovRuby = mix(float3(0.30, 0.002, 0.005), float3(ovRefr.r * 0.78, ovRefr.g * 0.003, ovRefr.b * 0.007), 0.50) + redGlow * (0.28 * amount);
                            float3 ovOnyx = mix(float3(0.003, 0.004, 0.007), ovRefr * float3(0.042, 0.052, 0.078), 0.50);
                            float3 ovGem = mix(ovOnyx, ovRuby, ovRed);
                            body = min(ovGem, float3(1.0)) * ov.a + body * (1.0 - ov.a);
                        }
                    }
                }
            }

            if (turned) {
                body *= in.shade;
                // Edge-on frosted glass slab band when flipping through 90 degrees
                float edgeOn = smoothstep(0.955, 0.9985, 1.0 - abs(cos(in.flipAngle)));
                if (edgeOn > 0.001) {
                    float3 glassEdge = mix(milkLin, goldCore, 0.30);
                    body = mix(body, glassEdge, edgeOn);
                }
            }

            if ((in.flags & 1u) != 0u) {
                body *= 0.65;
            }

            // Selection / destination / hint ring along the rounded SDF edge
            if (in.highlightColor.a > 0.001 && in.ringWidth > 0.001) {
                float ringInner = 1.0 - smoothstep(-aa, aa, d + in.ringWidth);
                float ringA = (1.0 - ringInner) * in.highlightColor.a;
                float3 ringRGB = srgbToLinear3(in.highlightColor.rgb);
                body = ringRGB * ringA + body * (1.0 - ringA);
            }

            bodyRGB = clamp(body, 0.0, 1.0) * cardMask;
            bodyA = cardMask;
        }
    }

    // Analytical Gaussian rounded-rectangle soft shadow + contact AO
    float shadowA = 0.0;
    if (bodyA < 0.999) {
        float shadowMask = roundedBoxShadow(
            -in.halfSize,
            in.halfSize,
            in.localPos - in.shadowOffsetLocal,
            in.shadowSigma,
            r
        );
        shadowA = clamp(shadowMask * in.shadowAlpha, 0.0, 1.0);
        if (in.contactAlpha > 0.001) {
            float contactSigma = max(1.15 * in.cardScale, 0.5);
            float contactMask = roundedBoxShadow(
                -in.halfSize,
                in.halfSize,
                in.localPos,
                contactSigma,
                r
            );
            shadowA = max(shadowA, clamp(contactMask * in.contactAlpha, 0.0, 1.0));
        }
    }

    float outA = (bodyA + shadowA * (1.0 - bodyA)) * in.opacity;
    float3 outRGB = bodyRGB * in.opacity;
    return float4(outRGB, outA);
}

// Fullscreen ray-traced lighting for the felt: soft shadows and ambient occlusion cast by the
// cards above the table, plus the internal light of the glass cards transmitted onto the felt.
// The transmitted light follows each card's rounded-rectangle glass silhouette (never a radial
// ball): resting cards leave only a faint soft rim on the felt, while a lifted (dragged) card
// lets its light spill past its edges as a soft, slightly amorphous card-shaped pool that
// widens and dims with lift height and is partly blocked where resting cards lie beneath.
fragment float4 glassTableRayTraceFragment(FullscreenVaryings in [[stage_in]],
                                          constant GlassUniforms &glass [[buffer(0)]],
                                          instance_acceleration_structure rtScene [[buffer(1)]],
                                          device const RTCardInfo *rtInfos [[buffer(2)]]) {
    if (glass.rayTracing < 0.5) {
        return float4(0.0);
    }
    bool movingOnly = glass.rayTracing > 1.5;
    uint count = min(uint(glass.instanceCount), 512u);
    uint movingStart = min(uint(max(glass.movingInfoRange.x, 0.0)), count);
    uint movingEnd = min(uint(max(glass.movingInfoRange.y, 0.0)), count);
    bool hasMovingEmitters = movingStart < movingEnd;

    float2 canvas = in.position.xy / max(glass.pixelsPerPoint, 0.5) - glass.canvasOrigin;
    float scale = 1.0;
    float3 P = float3(canvas, 0.05);
    // Empty felt margins outside every card's shadow reach skip the 6 shadow/AO rays (exact).
    float vis = 1.0;
    if (canvas.x >= glass.rtShadowBounds.x && canvas.y >= glass.rtShadowBounds.y
        && canvas.x <= glass.rtShadowBounds.z && canvas.y <= glass.rtShadowBounds.w) {
        uint mask = movingOnly ? 0x02u : 0xFFu;
        vis = rtVisibility(rtScene, rtInfos, P, 0xFFFFFFFFu, in.position.xy, scale, mask);
    }

    // Is this felt point covered by a resting card? Only needed when lifted moving emitters exist.
    float coveredBelow = 0.0;
    if (hasMovingEmitters) {
        for (uint j = 0; j < movingStart; j++) {
            RTCardInfo o = rtInfos[j];
            if ((o.flags & ((1u << 30) | (1u << 29))) != 0u || o.alpha < 0.5) { continue; }
            if (o.height > 8.0) { continue; }
            float2 od = abs(canvas - o.center);
            if (od.x > o.halfSize.x + o.halfSize.y || od.y > o.halfSize.x + o.halfSize.y) { continue; }
            float osd = rtRoundedBox(rtRotateNeg(canvas - o.center, o), o.halfSize, o.radius);
            coveredBelow = max(coveredBelow, 1.0 - smoothstep(-1.5, 1.5, osd));
            if (coveredBelow > 0.995) { break; }
        }
    }

    // Low-frequency spatial warp so the transmitted pool has soft, slightly irregular edges.
    float2 lightWarp = float2(0.0);
    float lightMod = 1.0;
    if (hasMovingEmitters || !movingOnly) {
        float wn1 = metalValueNoise(canvas * 0.016 + float2(1.3, 7.9)) - 0.5;
        float wn2 = metalValueNoise(canvas * 0.031 + float2(-4.1, 2.6)) - 0.5;
        lightWarp = float2(wn1 * 14.0 + wn2 * 5.0, wn2 * 14.0 - wn1 * 5.0);
        lightMod = 0.86 + 0.28 * metalValueNoise(canvas * 0.022 + float2(5.5, -8.2));
    }

    float3 lightAccum = float3(0.0);
    float totalEnergy = 0.0;
    uint loopStart = movingOnly ? movingStart : 0u;
    uint loopEnd = movingOnly ? movingEnd : count;
    for (uint i = loopStart; i < loopEnd; i++) {
        RTCardInfo info = rtInfos[i];
        if ((info.flags & (1u << 30)) != 0u || info.alpha < 0.5) { continue; }
        float2 delta = canvas - info.center;
        bool emitterMoving = (info.flags & ((1u << 1) | (1u << 2))) != 0u;
        float liftT = emitterMoving ? smoothstep(5.0, 38.0, info.height) : 0.0;
        // Penumbra of the transmitted light grows with the emitter's height above the felt.
        float spread = mix(5.0, 17.0, liftT);
        float maxBound = max(info.halfSize.x, info.halfSize.y) * (movingOnly ? 2.2 : 1.0) + spread * 3.0 + 16.0;
        if (abs(delta.x) > maxBound || abs(delta.y) > maxBound) { continue; }
        float reach = length(info.halfSize) * (movingOnly ? 1.85 : 1.0) + spread * 3.0 + 12.0;
        float dist2 = dot(delta, delta);
        if (dist2 > reach * reach) { continue; }
        float window = 1.0 - smoothstep(reach * 0.55, reach * 0.98, sqrt(dist2));

        float2 local = rtRotateNeg(delta + lightWarp * mix(0.20, 0.55, liftT), info);
        float sd = rtRoundedBox(local, info.halfSize, max(info.radius, 1.0));
        float outside = max(sd, 0.0);
        float profile;
        float strength;
        if (liftT > 0.001) {
            // Lifted glass: light passes through the card and spills softly past its edges,
            // shaped like the card, spreading and dimming as it rises.
            float insideFill = (sd < 0.0) ? 0.55 + 0.25 * exp(sd / (spread * 1.5)) : 0.0;
            profile = (sd < 0.0) ? insideFill : 0.55 * exp(-outside / spread);
            strength = mix(0.0, 0.150, liftT) * (movingOnly ? (1.0 - coveredBelow) : mix(1.0, 0.45, coveredBelow));
        } else {
            // Resting glass: a faint rim hugging the card outline on the felt.
            // The felt ray tracing is stored at half resolution. A zero inside the card,
            // blended with the rim just outside it, used to pull the felt pixel beside a
            // thick stack down into a dark hairline once the cards were large (Full Screen).
            // Carry the rim peak under the card instead; the card itself covers that area.
            profile = (sd < 0.0) ? 1.0 : exp(-outside / 4.5);
            strength = 0.050;
        }
        float contrib = profile * strength * window * info.emitterWeight * lightMod;
        if (movingOnly && coveredBelow > 0.25 && liftT > 0.55) {
            float2 uMov = rtRotateNeg(delta, info) / max(info.halfSize * 1.35, float2(1.0));
            float r2 = dot(uMov, uMov);
            // Subtle reciprocal sheen on adjacent cards when a held/high card glides nearby,
            // suppressed directly underneath (r2 < 0.35) so stock/waste deals never flash.
            float sideMask = smoothstep(0.35, 0.95, r2);
            float highGate = smoothstep(0.55, 0.95, liftT);
            float bounceProx = exp(-r2 * 0.72) * highGate * sideMask;
            contrib += bounceProx * 0.10 * coveredBelow * info.emitterWeight;
        }
        totalEnergy += contrib;

        // Subtle iridescent prismatic dispersion at the soft outer fringe of the pool.
        float3 cardLight = mix(glass.glowCore, glass.glowHighlight, clamp(0.45 + 0.35 * profile, 0.0, 1.0));
        float fringe = exp(-pow((outside - spread * 0.9) / max(spread * 0.8, 1.0), 2.0)) * window * step(0.0, sd);
        if (fringe >= 0.004) {
            float2 u = local / max(info.halfSize, float2(1.0));
            float prismPhase = atan2(u.y, u.x) * 0.15915 + (info.center.x + info.center.y) * 0.0018 + glass.time * 0.01;
            cardLight = mix(cardLight, lgPrismTint(prismPhase), 0.18 * fringe);
        }
        lightAccum += cardLight * contrib;
    }

    // Soft energy roll-off so overlapping stacks accumulate warmly without clipping to flat white.
    float rolloff = 1.0 / (1.0 + totalEnergy * 0.72);
    float3 tint = lightAccum * rolloff;
    float shadow = (1.0 - vis) * 0.52;
    // Premultiplied: soft ray-traced shadow darkening plus additive center-out felt illumination.
    return float4(tint, clamp(shadow, 0.0, 0.46));
}
