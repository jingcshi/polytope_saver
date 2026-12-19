#include <metal_stdlib>
using namespace metal;

// Layout mirrors `Uniforms` in Renderer.swift: float4 / float4x4 members only.
struct Uniforms {
    float4x4 rot4;
    float4x4 viewProj;
    float4 cameraPos;   // xyz
    float4 proj;        // d, sphericalBlend, scale, poleEpsilon
    float4 radii;       // edge, vertex, fade, time
    float4 fog;         // density, nearFadeStart, nearFadeEnd, faceAlpha
    float4 bgTop;
    float4 bgBottom;
    float4 edgeColor;
    float4 vertexColor;
    float4 faceColor;
    float4 lightDir;
    float4 palA, palB, palC, palD;
    float4 style;       // ringMix, fresnelPower, specular, transition (0 legacy fade, 1 dissolve)
    float4 viewport;    // width, height (pixels), focal length 1/tan(fovY/2)
    float4 pole;        // radius cap (in λ), pole-fog start λ, pole-fog end λ
    float4 glow;        // rgb, mode (0 none, 1 horizon band, 2 backlight halo)
    float4 glowShape;   // centre x, centre y (uv), width / radius (screen heights)
    float4 rimLight;    // rgb (colour × strength)
    float4 highlight;   // rgb: the theme's "highlight" (dissolve glow), w: EDR highlight gain
    float4 hdr;         // x: highlight ceiling = min(theme peak, display headroom), y: EDR active 0…1
    float4 metal;       // specular exponent, reflection, softbox, diffuse
    float4 metalTint;   // x: how far reflections take the base colour (0 steel, 1 brass), y: crystal gloss
    float4 glass;       // glass alpha, bubble alpha, seam brightness, optical density multiplier
    float4 cellColor;   // rgb, opacity (only the highlighted Hopf ring is drawn)
    float4 cells;       // scale (1: exact), Gel scatter, Gel filter, optical density multiplier
    float4 disco;       // on (0/1), hue drift (degrees), signature hue (degrees), cell material (0 Gel, 1 Crystal)
    float4 selection;   // selection A, selection B, volume weight of A, of B
    float4 selectionEdges;  // edge weight of A, of B, dimming of the unselected frame (0…1), its kept contrast
    float4 crystal;     // scatter, filter strength, edge light, edge dark (per theme)
};

static float selectedWeight(const device uint* mask, constant Uniforms& u) {
    uint a = uint(u.selection.x), b = uint(u.selection.y);
    float w = 0.0;
    if (mask[a / 32] & (1u << (a % 32))) w += u.selectionEdges.x;
    if (mask[b / 32] & (1u << (b % 32))) w += u.selectionEdges.y;
    return saturate(w);
}

// The CPU supplies one linear P3 sample per degree, with the first sample repeated at 360°.
static float3 surfaceColor(float4 info, float3 base, constant Uniforms& u, const device float3* wheel) {
    if (u.disco.x < 0.5 && info.w == 0.0) return base;
    float hue = u.disco.z + (u.disco.x > 0.5 ? 137.50776 * info.y + u.disco.y : info.w);
    float h = hue - 360.0 * floor(hue / 360.0);
    uint j = min(uint(max(h, 0.0)), 359u);
    return mix(wheel[j], wheel[j + 1], saturate(h - float(j)));
}

// Scales optical density by k: an alpha a becomes 1 − (1 − a)^k, which stays within [0, 1].
static float denser(float a, float k) { return 1.0 - pow(1.0 - saturate(a), k); }

// EDR gain for highlights; 1 on SDR displays.
static float highlightGain(constant Uniforms& u) { return 1.0 + (u.highlight.w - 1.0) * u.hdr.y; }

// Values above 1 roll off exponentially towards the ceiling (hard clip at 1 on SDR).
static float3 toneCeiling(float3 c, constant Uniforms& u) {
    float k = u.hdr.x - 1.0;
    if (k < 1e-3) return min(c, 1.0);
    return min(c, 1.0) + k * (1.0 - exp(-max(c - 1.0, 0.0) / k));
}

struct Instance {
    float4 a;
    float4 b;
    float4 c;
    float4 info;        // x: ring index (<0: none)
};

struct VOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float3 color;
    float valid;
    float lambda;
    float4 obj;         // unrotated 4D position, so the dissolve pattern stays attached to the polytope
    float coverage;     // < 1 for tubes/spheres thinner than the pixel floor (alpha-to-coverage)
    float selected [[flat]];    // belongs to a highlighted ring's cells (dims the rest when enabled)
};

// Thin far tubes alias under MSAA. Floor the radius at `minPx` pixels and report the true
// fraction as coverage, which alpha-to-coverage turns into partial sample coverage.
struct Floored { float radius; float coverage; };
static Floored pixelFloor(float3 centre, float r, float minPx, constant Uniforms& u) {
    float w = max((u.viewProj * float4(centre, 1.0)).w, 1e-4);
    float pxPerUnit = 0.5 * u.viewport.y * u.viewport.z / w;
    Floored f;
    f.coverage = saturate(r * pxPerUnit / minPx);
    f.radius = max(r, minPx / pxPerUnit);
    return f;
}

struct Projected { float3 p; float lambda; float valid; };

// Unified 4D→3D map: perspective from (0,0,0,d), optionally after pushing the
// point onto S³. d = 1 with full blend is stereographic projection.
static Projected project4(float4 q, constant Uniforms& u) {
    float4 s = mix(q, normalize(q), u.proj.y);
    float denom = u.proj.x - s.w;
    Projected r;
    r.valid = step(u.proj.w, denom);
    denom = max(denom, u.proj.w);
    r.lambda = u.proj.z / denom;
    r.p = s.xyz * r.lambda;
    return r;
}

// `t` is the ring index normalised to [0, 1); negative means "not on a ring".
static float3 ringColor(float t, float baseMix, float3 base, constant Uniforms& u) {
    if (t < 0.0 || baseMix == 0.0) return base;
    // The legacy cosine palette is authored in linear sRGB. Convert its result,
    // not the phase and frequency coefficients (same matrix as linearP3 in Swift).
    float3 pal = u.palA.xyz + u.palB.xyz * cos(6.2831853 * (u.palC.xyz * t + u.palD.xyz));
    float3 p3 = float3(dot(pal, float3(0.822461969, 0.177538031, 0)),
                       dot(pal, float3(0.033194199, 0.966805801, 0)),
                       dot(pal, float3(0.017082631, 0.072397441, 0.910519929)));
    return mix(base, p3, baseMix);
}

// Visibility near the projection pole, where stereographic scale λ blows up.
static float poleVisibility(float lambda, constant Uniforms& u) {
    return 1.0 - smoothstep(u.pole.y, u.pole.z, lambda);
}

static float3 applyFog(float3 c, float3 world, float lambda, constant Uniforms& u) {
    float dist = length(u.cameraPos.xyz - world);
    float f = exp(-u.fog.x * max(dist - 1.0, 0.0)) * poleVisibility(lambda, u);
    float3 fogColor = mix(u.bgBottom.xyz, u.bgTop.xyz, 0.5);
    return mix(fogColor, c, f);
}

// MARK: Dissolve transition

static float hash4(float4 p) {
    p = fract(p * float4(0.1031, 0.1030, 0.0973, 0.1099));
    p += dot(p, p.wzxy + 33.33);
    return fract((p.x + p.y) * (p.z + p.w));
}

// 4D value noise: smooth interpolation of hashed lattice values over the 16 corners of the cell.
static float noise4(float4 p) {
    float4 i = floor(p), f = fract(p);
    float4 w = f * f * (3.0 - 2.0 * f);
    float r = 0.0;
    for (int k = 0; k < 16; k++) {
        float4 o = float4(k & 1, (k >> 1) & 1, (k >> 2) & 1, (k >> 3) & 1);
        float4 s = mix(1.0 - w, w, o);
        r += hash4(i + o) * s.x * s.y * s.z * s.w;
    }
    return r;
}

// Progress is radii.z (1 = fully present). Fragments whose noise exceeds the threshold are gone;
// a thin band just inside it glows. Returns the glow amount.
// `lead` > 0 makes an element leave earlier and return later (faces go first, then the frame).
static float dissolve(float4 obj, float lead, constant Uniforms& u) {
    if (u.style.w < 0.5 || u.radii.z > 0.999) return 0.0;
    float n = 0.65 * noise4(obj * 3.0 + 11.0) + 0.35 * noise4(obj * 7.0 - 5.0);
    n = saturate((n - 0.22) / 0.56);    // value noise clusters around 0.5; spread it over [0, 1]
    const float band = 0.05;
    float progress = saturate((u.radii.z - lead) / (1.0 - lead));
    float k = progress * (1.0 + band);
    if (k <= 0.0 || n > k) discard_fragment();
    return smoothstep(k - band, k, n);
}

// The dissolve front takes the theme's highlight colour (ember for Brass, gold seams for Porcelain…).
static float3 ember(float3 c, float glow, constant Uniforms& u) {
    return mix(c, u.highlight.xyz * highlightGain(u), glow);
}

// MARK: Background

struct BgOut { float4 position [[position]]; float2 uv; };

vertex BgOut background_vs(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    BgOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = p;
    return o;
}

static float3 glowLight(float2 uv, constant Uniforms& u) {
    float mode = u.glow.w;
    if (mode < 0.5) return float3(0.0);
    float aspect = u.viewport.x / max(u.viewport.y, 1.0);
    if (mode < 1.5) {
        float dy = (uv.y - u.glowShape.y) / u.glowShape.z;
        float dx = uv.x - 0.5;
        return u.glow.xyz * exp(-dy * dy) * (1.0 - 0.6 * dx * dx);
    }
    // Elliptical halo, a little taller than wide, as light spilling round an object on a plinth.
    float2 d = float2((uv.x - u.glowShape.x) * aspect, (uv.y - u.glowShape.y) * 0.85) / u.glowShape.z;
    return u.glow.xyz * exp(-dot(d, d));
}

static float3 backgroundColor(float2 uv, float4 frag, constant Uniforms& u) {
    // A constant black field needs no gradient dithering.
    if (u.glow.w == 0.0 && all(u.bgTop.xyz == 0.0) && all(u.bgBottom.xyz == 0.0)) {
        return float3(0.0);
    }
    float3 c = mix(u.bgBottom.xyz, u.bgTop.xyz, saturate(uv.y));
    float2 d = uv - 0.5;
    c *= 1.0 - 0.35 * dot(d, d);
    c += glowLight(uv, u);
    // Dither against 8-bit banding.
    float n = fract(sin(dot(frag.xy, float2(12.9898, 78.233))) * 43758.5453);
    return c + (n - 0.5) / 255.0;
}

fragment float4 background_fs(BgOut in [[stage_in]], constant Uniforms& u [[buffer(0)]]) {
    return float4(backgroundColor(in.uv, in.position, u), 1.0);
}

// Deprecated: plain cross-fade to background, superseded by the dissolve. Used only with transition = fade.
fragment float4 fade_fs(BgOut in [[stage_in]], constant Uniforms& u [[buffer(0)]]) {
    float a = 1.0 - u.radii.z;
    return float4(backgroundColor(in.uv, in.position, u) * a, a);
}

// MARK: Edges (tubes along the projected 4D segment / great arc)

vertex VOut edge_vs(uint vid [[vertex_id]], uint iid [[instance_id]],
                    const device float2* tmpl [[buffer(0)]],
                    const device Instance* inst [[buffer(1)]],
                    constant Uniforms& u [[buffer(2)]],
                    const device uint* membership [[buffer(3)]]) {
    float2 tv = tmpl[vid];
    Instance e = inst[iid];
    float4 a = u.rot4 * e.a;
    float4 b = u.rot4 * e.b;
    const float h = 0.02;
    Projected c = project4(mix(a, b, tv.x), u);
    Projected c0 = project4(mix(a, b, tv.x - h), u);
    Projected c1 = project4(mix(a, b, tv.x + h), u);
    float3 T = normalize(c1.p - c0.p);
    float3 V = normalize(u.cameraPos.xyz - c.p);
    float3 N1 = cross(T, V);
    if (length(N1) < 1e-4) N1 = cross(T, float3(0.0, 1.0, 0.0));
    N1 = normalize(N1);
    float3 N2 = cross(T, N1);
    float3 n = cos(tv.y) * N1 + sin(tv.y) * N2;
    Floored r = pixelFloor(c.p, u.radii.x * min(c.lambda, u.pole.x), 0.7, u);
    float3 world = c.p + n * r.radius;

    VOut o;
    o.coverage = r.coverage;
    o.position = u.viewProj * float4(world, 1.0);
    o.world = world;
    o.normal = n;
    o.color = ringColor(e.info.x, u.style.x, u.edgeColor.xyz, u);
    o.selected = selectedWeight(membership + uint(e.info.y), u);
    o.valid = c.valid * c0.valid * c1.valid;
    o.lambda = c.lambda;
    o.obj = mix(e.a, e.b, tv.x);
    return o;
}

// MARK: Vertices (spheres)

vertex VOut vertex_vs(uint vid [[vertex_id]], uint iid [[instance_id]],
                      const device float3* tmpl [[buffer(0)]],
                      const device Instance* inst [[buffer(1)]],
                      constant Uniforms& u [[buffer(2)]],
                      const device uint* membership [[buffer(3)]]) {
    float3 n = tmpl[vid];
    Instance v = inst[iid];
    Projected c = project4(u.rot4 * v.a, u);
    Floored r = pixelFloor(c.p, u.radii.y * min(c.lambda, u.pole.x), 0.7, u);
    float3 world = c.p + n * r.radius;
    VOut o;
    o.coverage = r.coverage;
    o.position = u.viewProj * float4(world, 1.0);
    o.world = world;
    o.normal = n;
    o.color = ringColor(v.info.x, u.style.x, u.vertexColor.xyz, u);
    o.selected = selectedWeight(membership + uint(v.info.y), u);
    o.valid = c.valid;
    o.lambda = c.lambda;
    o.obj = v.a;
    return o;
}

// What the framework reflects: the theme gradient by elevation, an overhead softbox (so dark themes
// still have something to mirror), and the theme's glow (horizon band, or halo behind the object).
static float3 environment(float3 R, constant Uniforms& u) {
    float3 c = mix(u.bgBottom.xyz, u.bgTop.xyz, saturate(0.5 + 0.5 * R.y));
    c += u.metal.z * smoothstep(0.55, 0.85, R.y);
    if (u.glow.w > 1.5) {
        c += u.glow.xyz * pow(saturate(-R.z), 4.0);
    } else if (u.glow.w > 0.5) {
        float dy = (R.y - (u.glowShape.y * 2.0 - 1.0) * 0.5) / (2.0 * u.glowShape.z);
        c += u.glow.xyz * exp(-dy * dy);
    }
    return c;
}

// Edges and joints as one cast-metal piece: environment reflection plus a sharp key highlight,
// tinted by the base colour to the theme's degree, over a weak diffuse term.
static float3 metalShade(float3 base, float3 n, float3 world, constant Uniforms& u) {
    float3 V = normalize(u.cameraPos.xyz - world);
    if (dot(n, V) < 0.0) n = -n;
    float3 L = normalize(u.lightDir.xyz);
    float3 H = normalize(L + V);
    float3 R = reflect(-V, n);
    float NoV = saturate(dot(n, V));
    float3 tint = mix(float3(1.0), base / max(max(base.r, max(base.g, base.b)), 1e-3), u.metalTint.x);
    float spec = pow(saturate(dot(n, H)), u.metal.x) * u.style.z * highlightGain(u);
    // Schlick reflectance from metal.y head-on, rising at grazing angles but capped at 0.35 so dark
    // metal never grows a bright outline.
    float F = mix(u.metal.y, max(u.metal.y, 0.35), pow(1.0 - NoV, 5.0));
    float3 reflection = tint * (F * environment(R, u) + spec);
    float3 diffuse = base * (0.6 * saturate(dot(n, L)) + 0.3 * (0.5 + 0.5 * n.y) + 0.1) * u.metal.w;
    float rim = pow(1.0 - NoV, 3.0);
    return diffuse + reflection + u.rimLight.xyz * rim;
}

fragment float4 opaque_fs(VOut in [[stage_in]], constant Uniforms& u [[buffer(0)]]) {
    if (in.valid < 0.999 || in.lambda > u.pole.z) discard_fragment();
    float glow = dissolve(in.obj, 0.0, u);
    float3 c = metalShade(in.color, normalize(in.normal), in.world, u);
    c = toneCeiling(applyFog(ember(c, glow, u), in.world, in.lambda, u), u);
    if (u.selectionEdges.z > 0.0) {
        // The frame outside the highlighted ring recedes towards the background behind it, keeping the
        // theme's share of its contrast.
        float3 bg = mix(u.bgTop.rgb, u.bgBottom.rgb, saturate(in.position.y / u.viewport.y));
        float kept = mix(1.0, u.selectionEdges.w, u.selectionEdges.z);
        c = mix(bg, c, mix(kept, 1.0, in.selected));
    }
    return float4(c, in.coverage);
}

// MARK: Faces (subdivided triangles, curved onto S³ by the blend)

struct FaceOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float3 color;
    float valid;
    float lambda;
    float4 obj;
    float3 border;      // distance to each polygon-border side of the fan triangle, in edge lengths (10: not a border)
    float presence [[flat]];    // whole-face fade as its centroid nears the pole (as for cells)
};

vertex FaceOut face_vs(uint vid [[vertex_id]], uint iid [[instance_id]],
                       const device float2* tmpl [[buffer(0)]],
                       const device Instance* inst [[buffer(1)]],
                       constant Uniforms& u [[buffer(2)]],
                       const device float4* centroids [[buffer(3)]],
                       const device float3* wheel [[buffer(5)]]) {
    float2 bc = tmpl[vid];
    Instance f = inst[iid];
    float4 a = u.rot4 * f.a, b = u.rot4 * f.b, c = u.rot4 * f.c;
    const float h = 0.01;
    float4 p = a + bc.x * (b - a) + bc.y * (c - a);
    Projected q = project4(p, u);
    Projected qu = project4(p + h * (b - a), u);
    Projected qv = project4(p + h * (c - a), u);
    FaceOut o;
    o.position = u.viewProj * float4(q.p, 1.0);
    o.world = q.p;
    o.normal = normalize(cross(qu.p - q.p, qv.p - q.p));
    o.color = surfaceColor(f.info, ringColor(f.info.x, u.style.x, u.faceColor.xyz, u), u, wheel);
    o.valid = q.valid;
    o.lambda = q.lambda;
    o.obj = f.a + bc.x * (f.b - f.a) + bc.y * (f.c - f.a);

    // Barycentric weight × height = distance to the opposite side (in the flat 4D triangle).
    float4 ab = f.b - f.a, ac = f.c - f.a;
    float twiceArea = sqrt(max(dot(ab, ab) * dot(ac, ac) - dot(ab, ac) * dot(ab, ac), 1e-12));
    float lbc = length(f.c - f.b), lab = length(ab), lac = length(ac);
    float wa = 1.0 - bc.x - bc.y, wb = bc.x, wc = bc.y;
    int flags = int(f.info.z + 0.5);
    o.border = float3(wa * twiceArea / lbc,
                      (flags & 1) ? wc * twiceArea / lab : 10.0 * lbc,
                      (flags & 2) ? wb * twiceArea / lac : 10.0 * lbc) / lbc;

    // Faces near the pole balloon across the screen; fade them whole, and skip rasterising
    // faded-out ones entirely (a clip-space position outside the view culls the triangle).
    o.presence = 1.0 - smoothstep(2.5, 5.0, project4(u.rot4 * centroids[int(f.info.y + 0.5)], u).lambda);
    if (o.presence < 1e-3) o.position = float4(0.0, 0.0, 2.0, 1.0);
    return o;
}

struct OITOut {
    float4 accum [[color(1)]];
    float reveal [[color(2)]];
    float4 transmit [[color(5)]];   // multiplied in: coloured transmittance of what lies behind
};

// Solid glass (perspective) morphing into soap-film bubbles (stereographic), weighted into the OIT targets.
fragment OITOut face_fs(FaceOut in [[stage_in]], constant Uniforms& u [[buffer(0)]]) {
    if (in.valid < 0.999 || in.lambda > u.pole.z) discard_fragment();
    // Cheap visibility first: near-camera and pole fades. Fragments they erase skip all shading.
    float dist = length(u.cameraPos.xyz - in.world);
    float visibility = smoothstep(u.fog.y, u.fog.z, dist) * poleVisibility(in.lambda, u) * in.presence;
    if (visibility < 0.004) discard_fragment();
    float glow = 0.5 * dissolve(in.obj, 0.35, u);
    float3 n = normalize(in.normal);
    float3 V = normalize(u.cameraPos.xyz - in.world);
    if (dot(n, V) < 0.0) n = -n;
    float facing = saturate(dot(n, V));
    float3 L = normalize(u.lightDir.xyz);
    float3 H = normalize(L + V);
    float3 env = environment(reflect(-V, n), u);
    float schlick = pow(1.0 - facing, 5.0);
    float NoH = saturate(dot(n, H));
    float t = smoothstep(0.0, 1.0, u.proj.y);
    float body = 0.55 * saturate(dot(n, L)) + 0.35 * (0.5 + 0.5 * n.y) + 0.1;

    // t is uniform across the frame, so outside the morph only one material is evaluated.
    // Glass: substantial body, Fresnel reflection, sharp highlight, bright seams along the polygon border.
    float aGlass = 0.0;
    float3 lGlass = 0.0;
    if (t < 1.0) {
        float d = min(in.border.x, min(in.border.y, in.border.z));
        float seam = 1.0 - smoothstep(0.0, 0.08, d);
        aGlass = u.glass.x + (1.0 - u.glass.x) * 0.6 * schlick + 0.02 * seam;
        lGlass = (0.04 + 0.96 * schlick) * 0.8 * env
               + pow(NoH, 120.0) * u.style.z * highlightGain(u)
               + mix(in.color, float3(1.0), 0.5) * seam * u.glass.z;
    }
    // Bubble: nearly clear face-on, the film thickening towards its silhouette; broad soft highlight.
    float aBubble = 0.0;
    float3 lBubble = 0.0;
    if (t > 0.0) {
        aBubble = u.glass.y + 0.55 * pow(1.0 - facing, 2.5);
        lBubble = (0.03 + 0.97 * schlick) * 0.6 * env + pow(NoH, 30.0) * 0.5 * u.style.z * highlightGain(u);
    }

    float alpha = denser(mix(aGlass, aBubble, t), u.glass.w);
    float3 c = in.color * body + mix(lGlass, lBubble, t) / max(alpha, 1e-3);
    alpha *= visibility;
    c = toneCeiling(applyFog(ember(c, glow, u), in.world, in.lambda, u), u);
    alpha = mix(alpha, 0.5, glow);

    // McGuire & Bavoil's depth weight (their eq. 10), with distances in our scene units.
    float w = alpha * clamp(10.0 / (1e-5 + pow(dist / 5.0, 2.0) + pow(dist / 200.0, 6.0)), 1e-2, 3e3);
    OITOut o;
    o.accum = float4(c * alpha, alpha) * w;
    o.reveal = alpha;
    o.transmit = 1.0;
    return o;
}

// MARK: Cells (Gel and Crystal)


struct CellOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float3 color [[flat]];
    float opacity [[flat]];     // fades in / out with the ring hand-over
    float valid;
    float lambda;
    float4 obj;
    float3 centre [[flat]];     // projected cell centroid
    float radius [[flat]];      // 4D circumradius × magnification at the centroid: independent of vertex order
    float presence [[flat]];    // fades cells whose centroid nears the pole (they would engulf the view)
    float3 outward;             // projected direction leaving the cell, from its 4D geometry
    float cellID [[flat]];
    float enclosing [[flat]];   // 1 for cells facing the eye in 4D, which perspective projects around the rest
    float edgePresence [[flat]]; // suppress outline swaps at a flat projection
    float2 bary;                // position in the fan triangle (b, c weights)
    float sides [[flat]];       // which of its sides are face edges (bits a–b, b–c, c–a)
};

vertex CellOut cell_vs(uint vid [[vertex_id]], uint iid [[instance_id]],
                       const device float2* tmpl [[buffer(0)]],
                       const device Instance* inst [[buffer(1)]],
                       constant Uniforms& u [[buffer(2)]],
                       const device float4* centroids [[buffer(3)]],
                       const device float4* anchors [[buffer(4)]],
                       const device float3* wheel [[buffer(5)]]) {
    Instance f = inst[iid];
    int cell = int(f.info.y + 0.5);
    float4 c0 = centroids[cell];
    float inset = u.cells.x;
    float4 anchor = c0 + inset * (anchors[cell] - c0);
    float4 oa = c0 + inset * (f.a - c0), ob = c0 + inset * (f.b - c0), oc = c0 + inset * (f.c - c0);

    float2 bc = tmpl[vid];
    float4 a = u.rot4 * oa, b = u.rot4 * ob, c = u.rot4 * oc;
    const float h = 0.01;
    float4 p = a + bc.x * (b - a) + bc.y * (c - a);
    Projected q = project4(p, u);
    Projected qu = project4(p + h * (b - a), u);
    Projected qv = project4(p + h * (c - a), u);
    Projected pc = project4(u.rot4 * c0, u);

    // Renderer submits only the active selection. Volume fades never overlap.
    float active = max(u.selection.z, u.selection.w);

    CellOut o;
    o.position = u.viewProj * float4(q.p, 1.0);
    o.world = q.p;
    o.normal = normalize(cross(qu.p - q.p, qv.p - q.p));
    o.color = surfaceColor(f.info, u.cellColor.rgb, u, wheel);
    o.opacity = u.cellColor.a * active;
    o.valid = q.valid * pc.valid;
    o.lambda = q.lambda;
    o.obj = oa + bc.x * (ob - oa) + bc.y * (oc - oa);
    o.centre = pc.p;
    o.radius = length(anchor - c0) * pc.lambda;
    // Stepping away from the centroid within the cell's hyperplane leaves the cell; its image gives the
    // outward side even where the projected centroid can't (cells near the stereographic pole).
    o.outward = project4(p + h * (p - u.rot4 * c0), u).p - q.p;
    o.cellID = float(cell);
    o.bary = bc;
    o.sides = f.info.z;
    o.presence = 1.0 - smoothstep(2.5, 5.0, pc.lambda);
    float4 rc = u.rot4 * c0;
    o.enclosing = (1.0 - u.proj.y) * smoothstep(0.6, 0.85, rc.w / max(length(rc), 1e-6));
    // The cell plane is dot(rc, x) = |rc|². At the projection eye (0,0,0,d)
    // the front and rear polygons swap, including which of their edges are visible.
    float gap = abs(rc.w - dot(rc, rc) / u.proj.x) / max(length(rc), 1e-6);
    o.edgePresence = smoothstep(0.0, 0.018, gap + u.proj.y);
    return o;
}

// Each cell draws its backs then its fronts, reusing the same tile storage. A front reads
// the nearest exit beyond it; the owner tag rejects pixels untouched by this cell's backs.
constant float kNoBack = 1e9;

// Gel tuning. Keep one material through the morph; pairs are (perspective, stereographic).
constant float kGelAbsorption = 1.9;  // dye saturation with thickness
constant float kGelScatter = 0.29;    // maximum diffuse coverage, before theme scaling
constant float kGelWrap = 0.65;       // how far the key light reaches into shadow
constant float kGelBacklight = 0.38;  // light entering through the far wall
constant float kGelThin = 1.45;       // extra coloured light through short paths
constant float2 kGelRim = float2(0.18, 0.26);
constant float2 kGelGloss = float2(0.85, 1.10);
constant float kGelSoftPower = 22.0;  // larger exponents narrow the reflection
constant float kGelGlintPower = 115.0;

// Crystal tuning: each pair is (perspective crystal, stereographic hard candy).
// Theme.Crystal sets the colour and lighting budget for dark vs light surroundings.
constant float2 kCrystalAbsorption = float2(1.65, 2.65); // saturation with optical thickness
constant float2 kCrystalFacet = float2(0.43, 0.06);    // contrast between neighbouring exit facets
constant float2 kCrystalFill = float2(0.11, 0.24);     // fraction of the theme's diffuse scatter
constant float2 kCrystalReturn = float2(0.3, 0.18);   // coloured light from the far surface
constant float2 kCrystalRim = float2(0.07, 0.32);      // grazing light through the curved wall
constant float2 kCrystalGloss = float2(0.2, 0.6);    // peak white highlight
constant float2 kCrystalEdge = float2(1.0, 0.55);      // polygon edge accents
constant float kCrystalIOR = 1.49;
constant float kCrystalEdgeWidth = 1.2;       // face-edge line half-width, pixels at 700 px viewport height
constant float kCrystalEdgeTint = 0.25;       // edge light: 0 the cell colour, 1 white

static float finish(float2 pair, float t) { return mix(pair.x, pair.y, t); }

// A long polished reflection and a compact glint. The same lights sweep across curved
// surfaces as the projection morphs; avoid a bright rectangular patch on an entire facet.
static float studio(float3 R) {
    float strip = 1.0 - smoothstep(0.015, 0.065, abs(R.x - 0.55 * R.z));
    strip *= smoothstep(0.15, 0.55, R.z) * smoothstep(-0.35, 0.5, R.y);
    float glint = pow(saturate(dot(R, normalize(float3(-0.48, 0.59, 0.65)))), 100.0);
    return glint + 0.70 * strip;
}

struct CellBacks {
    float4 d [[color(3)]];
    ushort4 surface [[color(4)]]; // half normal bits + exact owner ID (half aliases IDs above 2048)
};

static float cellFacing(CellOut in, constant Uniforms& u, thread float3& n, thread float3& V) {
    n = normalize(in.normal);
    if (dot(n, in.outward) < 0.0) n = -n;
    V = normalize(u.cameraPos.xyz - in.world);
    return dot(n, V);
}

fragment CellBacks cell_back_fs(CellOut in [[stage_in]], constant Uniforms& u [[buffer(0)]],
                                float4 backs [[color(3)]], ushort4 surface [[color(4)]]) {
    if (in.valid < 0.999 || in.lambda > u.pole.z || in.presence * in.opacity < 1e-3) discard_fragment();
    float3 n, V;
    if (cellFacing(in, u, n, V) > 0.0) discard_fragment();
    float x = length(u.cameraPos.xyz - in.world);
    ushort id = ushort(in.cellID);
    if (surface.w != id) backs = kNoBack;
    if (x < backs.x) surface = ushort4(as_type<ushort3>(half3(n)), id);
    for (int i = 0; i < 4; i++) {
        float d = backs[i];
        backs[i] = min(x, d);
        x = max(x, d);
    }
    CellBacks o;
    o.d = backs;
    o.surface = surface;
    return o;
}

fragment OITOut cell_fs(CellOut in [[stage_in]], constant Uniforms& u [[buffer(0)]],
                        float4 backs [[color(3)]], ushort4 surface [[color(4)]]) {
    if (in.valid < 0.999 || in.lambda > u.pole.z || in.presence * in.opacity < 1e-3) discard_fragment();
    float3 n, V;
    float facing = cellFacing(in, u, n, V);
    if (facing <= 0.0) discard_fragment();
    float glow = 0.5 * dissolve(in.obj, 0.35, u);

    // Thickness as a fraction of the cell's diameter: the nearest exit of this cell beyond the entry.
    float dist = length(u.cameraPos.xyz - in.world);
    float diameter = max(2.0 * in.radius, 1e-6);
    ushort id = ushort(in.cellID);
    float exit = kNoBack;
    for (int i = 3; i >= 0; i--) {
        if (surface.w == id && backs[i] > dist + 1e-4 * diameter) exit = backs[i];
    }
    float tau = (exit - dist) / diameter;
    if (exit >= kNoBack) {
        // Perspective cells flatten to zero thickness as the projection eye crosses their
        // supporting hyperplane. A sphere there would flash at full thickness for one frame.
        // Only near stereographic projection can pole clipping remove a distant exit.
        float3 oc = in.centre - u.cameraPos.xyz;
        float along = dot(oc, -V);
        float b2 = max(dot(oc, oc) - along * along, 0.0);
        tau = smoothstep(0.8, 1.0, u.proj.y) * sqrt(saturate(1.0 - b2 / max(in.radius * in.radius, 1e-8))) / 1.7;
    }
    // Real cells are thinner than their circumsphere (a cube face-on: 1/√3 of its diameter); the
    // material constants below were tuned on the sphere's chord, so restore its density.
    tau = 1.7 * tau;

    float3 env = environment(reflect(-V, n), u);
    float schlick = pow(saturate(1.0 - facing), 5.0);
    float t = smoothstep(0.0, 1.0, u.proj.y);
    // Enclosing cells lose most of their body, keeping their reflections.
    float bodyScale = 1.0 - 0.8 * in.enclosing;
    float path = (u.disco.w > 0.5 ? saturate(tau) : tau) * u.cells.w * bodyScale;
    float3 filter = in.color / max(max(in.color.r, in.color.g), max(in.color.b, 1e-3));
    // Only the nearest exit has a stored normal. Never borrow it for a later interval.
    bool matched = exit < kNoBack && exit == backs.x;
    float3 back = matched ? normalize(float3(as_type<half3>(surface.xyz))) : -n;
    float visibility = in.opacity * smoothstep(u.fog.y, u.fog.z, dist) * poleVisibility(in.lambda, u) * in.presence;
    float3 transmit, light;
    float coverage = 0.0;
    if (u.disco.w > 0.5) {
        // Approximate one internal bounce with the exit normal on the original view ray.
        // This preserves sharp frame lines through the material; no screen-space refraction.
        float3 T = refract(-V, n, 1.0 / kCrystalIOR);
        float3 bounce = reflect(T, back);
        float critical = sqrt(1.0 - 1.0 / (kCrystalIOR * kCrystalIOR));
        float internal = 1.0 - smoothstep(critical - 0.08, critical + 0.08, dot(T, back));
        float facet = 0.12 + 0.70 * smoothstep(-0.30, 0.78, bounce.y) + 0.18 * studio(bounce);
        float returning = matched ? finish(kCrystalReturn, t) * facet * (0.35 + 0.65 * internal) : 0.0;
        float rim = finish(kCrystalRim, t) * pow(saturate(1.0 - facing), 1.6);
        float3 colour = saturate(1.0 - 1.45 * (1.0 - filter));
        float3 inside = colour * (returning + rim) * (1.0 - exp(-6.0 * path));

        // White surface reflections are independent of the dye. Round forms carry a
        // stronger glint; the internal reflection changes abruptly across planar facets.
        float3 R = reflect(-V, n);
        // A curved reflection band rolls around the candy independently of the glint.
        float band = 1.0 - smoothstep(0.025, 0.14, abs(R.y - 0.20 * R.x - 0.60));
        float specular = studio(R) + t * 0.54 * band * smoothstep(-0.20, 0.65, R.z);
        float3 refl = (0.02 + 0.32 * schlick) * env + finish(kCrystalGloss, t) * specular * highlightGain(u) * u.metalTint.y;
        float solid = smoothstep(0.0, 0.045, path);
        float facetContrast = matched ? finish(kCrystalFacet, t) * solid : 0.0;
        float depthTint = 1.0 - exp(-finish(kCrystalAbsorption, t) * path);
        float strength = u.crystal.y * mix(depthTint, 0.90 - 0.55 * facet, facetContrast);
        float scatter = u.crystal.x * finish(kCrystalFill, t) * (1.0 - exp(-2.0 * path));
        // Face edges, a few pixels wide: glass shows its edges bright against dark surroundings and
        // dark against light ones. With exact cells they lie under the frame's tubes.
        float3 e = float3(in.bary.y, 1.0 - in.bary.x - in.bary.y, in.bary.x);
        float3 px = e / max(fwidth(e), 1e-6) / max(1.0, u.viewport.y / 700.0);
        uint sides = uint(in.sides + 0.5);
        float edge = 0.0;
        for (uint i = 0; i < 3; i++) {
            if (sides & (1u << i)) edge = max(edge, 1.0 - smoothstep(0.5 * kCrystalEdgeWidth, kCrystalEdgeWidth, px[i]));
        }
        edge *= bodyScale * finish(kCrystalEdge, t) * in.edgePresence;
        float shade = facetContrast * internal * (1.0 - facet);
        transmit = mix(float3(1.0), filter * (1.0 - shade), strength * visibility)
                 * (1.0 - u.crystal.w * edge * visibility);
        refl += u.crystal.z * edge * mix(in.color, float3(1.0), kCrystalEdgeTint);
        light = refl + inside + in.color * scatter;
    } else {
        // Dye filters the frame independently of the soft, partially opaque body.
        float dye = 1.0 - exp(-kGelAbsorption * path);
        transmit = mix(float3(1.0), filter, u.cells.z * dye * visibility);
        coverage = kGelScatter * u.cells.y * (1.0 - exp(-7.0 * path));

        // Approximate scattering with a wrapped key and light from the exit face.
        // Short paths brighten in the cell's own colour, without adding white.
        float3 L = normalize(u.lightDir.xyz);
        float wrap = saturate((dot(n, L) + kGelWrap) / (1.0 + kGelWrap));
        float farLight = matched ? saturate(dot(back, L)) : 0.0;
        float body = (0.32 + 0.56 * wrap + kGelBacklight * farLight) * (1.0 + kGelThin * (1.0 - dye));
        float rim = finish(kGelRim, t) * schlick * (1.0 - exp(-12.0 * path));

        // A compact wet glint sits inside the broad reflection. No polygon outlines.
        float NoH = saturate(dot(n, normalize(L + V)));
        float gloss = 0.42 * pow(NoH, kGelSoftPower) + 0.85 * pow(NoH, kGelGlintPower);
        float3 skin = (0.015 + 0.24 * schlick) * env
                    + finish(kGelGloss, t) * gloss * u.style.z * highlightGain(u);
        light = in.color * (coverage * body + rim) + skin;
    }
    // Preserve the strongest channel in SDR without washing saturated light to white.
    float alpha = saturate(max(coverage, max(light.r, max(light.g, light.b))));
    float3 c = light / max(alpha, 1e-3);
    alpha *= visibility;
    c = toneCeiling(applyFog(ember(c, glow, u), in.world, in.lambda, u), u);
    alpha = mix(alpha, 0.5, glow);

    float w = alpha * clamp(10.0 / (1e-5 + pow(dist / 5.0, 2.0) + pow(dist / 200.0, 6.0)), 1e-2, 3e3);
    OITOut o;
    o.accum = float4(c * alpha, alpha) * w;
    o.reveal = alpha;
    o.transmit = float4(transmit, 1.0);
    return o;
}

// Resolve: weighted average colour covering 1 − Π(1 − α), over the frame filtered by Π T.
fragment float4 oit_composite_fs(BgOut in [[stage_in]], float4 frame [[color(0)]], float4 accum [[color(1)]],
                                 float reveal [[color(2)]], float4 transmit [[color(5)]]) {
    float a = 1.0 - reveal;
    if (a < 1e-4 && all(transmit.rgb > 0.9999)) discard_fragment();
    return float4(frame.rgb * transmit.rgb * reveal + accum.rgb / max(accum.a, 1e-5) * a, frame.a);
}
