import Foundation
import simd
import PolytopeKit

/// Linear sRGB → linear Display P3 (D65). Preserve negative and above-white values:
/// an out-of-sRGB colour may be inside P3, and EDR lights can exceed SDR white.
func linearP3(_ rgb: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3(0.822461969 * rgb.x + 0.177538031 * rgb.y,
          0.033194199 * rgb.x + 0.966805801 * rgb.y,
          0.017082631 * rgb.x + 0.072397441 * rgb.y + 0.910519929 * rgb.z)
}

/// Convert OKLCH to linear Display P3. Reduce only chroma at the gamut boundary,
/// so even a 4× intensity setting preserves the hue and lightness of the material.
func oklch(_ L: Float, _ C: Float, _ hDegrees: Float) -> SIMD3<Float> {
    let h = hDegrees * .pi / 180
    let a = cos(h), b = sin(h)
    let direction = SIMD3<Float>(0.3963377774 * a + 0.2158037573 * b,
                                -0.1055613458 * a - 0.0638541728 * b,
                                -0.0894841775 * a - 1.2914855480 * b)
    func colour(_ chroma: Float) -> SIMD3<Float> {
        let v = L + chroma * direction
        let lms = v * v * v
        return linearP3(SIMD3(4.0767416621 * lms.x - 3.3077115913 * lms.y + 0.2309699292 * lms.z,
                             -1.2684380046 * lms.x + 2.6097574011 * lms.y - 0.3413193965 * lms.z,
                             -0.0041960863 * lms.x - 0.7034186147 * lms.y + 1.7076147010 * lms.z))
    }
    func fits(_ rgb: SIMD3<Float>) -> Bool { rgb.min() >= 0 && rgb.max() <= 1 }
    let requested = colour(C)
    if fits(requested) { return requested }
    var low: Float = 0, high = C
    for _ in 0..<12 {
        let mid = (low + high) / 2
        if fits(colour(mid)) { low = mid } else { high = mid }
    }
    return colour(low)
}

/// Fixed theme colours are authored in linear sRGB; generated palettes are linear Display P3.
public struct Theme: Sendable {
    /// Light added to the background gradient.
    public enum Glow: Sendable {
        case none
        /// Horizontal band centred at `y` (0 bottom … 1 top), Gaussian half-width `width`.
        case horizon(color: SIMD3<Float>, y: Float, width: Float)
        /// Soft halo behind the object, as in a museum case lit from behind.
        /// `center` in uv (0…1), `radius` in units of screen height. The halo is added to the
        /// background, so `color`'s magnitude is its strength.
        case backlight(color: SIMD3<Float>, center: SIMD2<Float>, radius: Float)
    }

    public var name: String
    public var backgroundTop: SIMD3<Float>
    public var backgroundBottom: SIMD3<Float>
    public var edge: SIMD3<Float>
    public var vertex: SIMD3<Float>
    public var face: SIMD3<Float>
    public var text: SIMD3<Float>
    /// Cosine palette a + b·cos(2π(c·t + d)) for ring colouring.
    public var palette: (a: SIMD3<Float>, b: SIMD3<Float>, c: SIMD3<Float>, d: SIMD3<Float>)
    /// 0: element base colours only, 1: ring palette only.
    public var ringMix: Float
    public var faceAlpha: Float
    public var fresnelPower: Float
    public var specular: Float
    public var fogDensity: Float
    /// Key light direction (towards the light), world space; the camera looks down −z.
    public var lightDir: SIMD3<Float> = [-0.45, 0.75, 0.5]
    public var glow: Glow = .none
    /// Rim light colour × strength, added at grazing angles (light from behind the object).
    public var rim: SIMD3<Float> = .zero
    /// What "highlighting" means in this theme; used for the dissolve front. May exceed 1 on EDR.
    public var highlight: SIMD3<Float> = [1, 1, 1]
    /// EDR multiplier for specular highlights and the dissolve front (applies only with headroom).
    public var highlightGain: Float = 1
    /// Brightest value highlights may reach, as a multiple of SDR white (also capped by the display).
    public var peak: Float = 1
    /// How this theme renders the polytopes' signature hues (OKLCH lightness and chroma).
    public var signature = Signature(edgeL: 0.8, edgeC: 0.07, vertexL: 0.86, vertexC: 0.06,
                                     faceL: 0.62, faceC: 0.04, faceAlphaScale: 0.85)
    /// Framework material; `edge` is the metal's base colour.
    public var metal = Metal(sharpness: 60, reflection: 0.8, softbox: 0.35, diffuse: 0.7, tint: 0.2)

    /// Cast metal: specular exponent, strength of the environment reflection (theme gradient, glow and an
    /// overhead softbox of strength `softbox`), diffuse weight, and how far reflections take the base
    /// colour (0 steel, 1 brass).
    public struct Metal: Sendable {
        public var sharpness, reflection, softbox, diffuse, tint: Float
    }
    /// Faces: solid glass in perspective, morphing into soap-film bubbles in stereographic projection.
    public var glass = Glass(glassAlpha: 0.18, bubbleAlpha: 0.06, seam: 0.02)

    /// `glassAlpha` / `bubbleAlpha`: face-on opacity of each material (both rise at grazing angles);
    /// `seam`: brightness of the glass's polygon-border seams.
    public struct Glass: Sendable {
        public var glassAlpha, bubbleAlpha, seam: Float
    }
    /// Cells: only the highlighted Hopf ring is drawn, in this colour.
    public var cells = CellPalette(L: 0.84, C: 0.14, opacity: 1.0)

    /// OKLCH lightness / chroma (hue from the polytope's signature) and an opacity multiplier.
    public struct CellPalette: Sendable {
        public var L, C, opacity: Float
    }
    /// Cells mode: contrast against the background kept by the frame outside the highlighted ring.
    /// Dark themes need less than light ones for the same perceived recession.
    public var dimmedContrast: Float = 0.1
    /// Gel: independent controls for light scattered inside and light transmitted from behind.
    public var gel = Gel()
    public struct Gel: Sendable {
        public var scatter: Float = 1
        public var filter: Float = 0.72
    }
    /// Crystal cells, which filter what lies behind them.
    public var crystal = Crystal()
    public struct Crystal: Sendable {
        /// Share of light the crystal scatters itself; much of it reads as haze.
        public var scatter: Float = 0.17
        /// Strength of the filter at full thickness (0: none, 1: the full cell colour).
        public var filter: Float = 0.8
        /// Lines along the cells' face edges: bright (dark-field) and dark (bright-field) lighting.
        public var edgeLight: Float = 0.45
        public var edgeDark: Float = 0
        /// Strength of the white studio reflection, independent of the coloured internal bounce.
        public var gloss: Float = 1
    }
    /// Info card text colours where the background differs by corner; nil uses `text` everywhere.
    public var cardText: CardText?

    public struct CardText: Sendable {
        public var topLeft, topRight, bottomLeft, bottomRight: SIMD3<Float>
    }

    /// Per-theme lightness / chroma for the signature palette; the hue comes from the polytope.
    public struct Signature: Sendable {
        public var edgeL, edgeC, vertexL, vertexC, faceL, faceC: Float
        public var faceAlphaScale: Float
    }

    /// Peak chroma lift for greens and cyans. Ease out toward yellow and blue so
    /// hue sliders and the rotating Disco palette cross the boundaries smoothly.
    static let greenCyanBoost: Float = 0.14

    static func paletteColor(_ L: Float, _ C: Float, _ hue: Float) -> SIMD3<Float> {
        let distance = abs((hue - 175).remainder(dividingBy: 360))
        let t = min(max((70 - distance) / 40, 0), 1)
        return oklch(L, C * (1 + greenCyanBoost * t * t * (3 - 2 * t)), hue)
    }

    /// Edge, vertex and face colours (linear Display P3) for a signature hue in this theme's palette;
    /// `intensity` scales the face chroma.
    public func signatureColors(hue h: Float, intensity: Float = 1) -> (edge: SIMD3<Float>, vertex: SIMD3<Float>, face: SIMD3<Float>) {
        let s = signature
        return (Self.paletteColor(s.edgeL, s.edgeC, h), Self.paletteColor(s.vertexL, s.vertexC, h),
                Self.paletteColor(s.faceL, s.faceC * intensity, h))
    }

    /// Highlighted cell colour for a signature hue, rgb + opacity; `intensity` scales the chroma.
    public func cellColor(hue: Float, intensity: Float = 1) -> SIMD4<Float> {
        SIMD4(Self.paletteColor(cells.L, cells.C * intensity, hue), cells.opacity)
    }

    public static let ink = Theme(
        name: "Ink",
        backgroundTop: [0.022, 0.028, 0.048], backgroundBottom: [0.003, 0.005, 0.010],
        edge: [0.40, 0.41, 0.43], vertex: [0.92, 0.86, 0.72], face: [0.32, 0.46, 0.66],
        text: [0.70, 0.68, 0.62],
        palette: ([0.50, 0.48, 0.46], [0.28, 0.24, 0.22], [1, 1, 1], [0.00, 0.33, 0.67]),
        ringMix: 0.6, faceAlpha: 0.10, fresnelPower: 2.5, specular: 0.35, fogDensity: 0.05,
        glow: .horizon(color: [0.016, 0.024, 0.046], y: 0.25, width: 0.18),
        highlight: [0.62, 0.82, 1.0], highlightGain: 2.2, peak: 3.0,    // cool filament
        signature: .init(edgeL: 0.80, edgeC: 0.075, vertexL: 0.86, vertexC: 0.06,
                         faceL: 0.62, faceC: 0.05, faceAlphaScale: 0.85),
        metal: .init(sharpness: 80, reflection: 0.9, softbox: 0.30, diffuse: 0.6, tint: 0.15))

    /// Late afternoon: halfway (in sRGB) between a clear day sky and dusk, with a warm horizon.
    public static let sky = Theme(
        name: "Sky",
        backgroundTop: [0.119, 0.235, 0.461], backgroundBottom: [0.451, 0.511, 0.625],
        edge: [0.03, 0.035, 0.045], vertex: [0.04, 0.05, 0.09], face: [0.92, 0.93, 1.00],
        text: [0.04, 0.07, 0.13],
        palette: ([0.40, 0.42, 0.48], [0.20, 0.18, 0.16], [1, 1, 1], [0.55, 0.85, 0.15]),
        ringMix: 0.3, faceAlpha: 0.16, fresnelPower: 2.0, specular: 0.3, fogDensity: 0.03,
        lightDir: [-0.3, 0.85, 0.45],
        glow: .horizon(color: [0.258, 0.163, 0.088], y: 0.25, width: 0.18),
        highlight: [1.0, 0.62, 0.38], highlightGain: 1.6, peak: 2.0,     // sunset peach
        signature: .init(edgeL: 0.40, edgeC: 0.095, vertexL: 0.36, vertexC: 0.08,
                         faceL: 0.88, faceC: 0.04, faceAlphaScale: 0.9),
        metal: .init(sharpness: 90, reflection: 0.06, softbox: 4.0, diffuse: 0.5, tint: 0),
        cells: .init(L: 0.60, C: 0.19, opacity: 1.0),
        dimmedContrast: 0.35,
        crystal: .init(scatter: 0.075, filter: 0.78, edgeLight: 0.12, edgeDark: 0.3),
        cardText: .init(topLeft: [0.86, 0.87, 0.90], topRight: [0.86, 0.87, 0.90],
                        bottomLeft: [0.04, 0.07, 0.13], bottomRight: [0.04, 0.07, 0.13]))

    public static let porcelain = Theme(
        name: "Porcelain",
        backgroundTop: [0.80, 0.79, 0.76], backgroundBottom: [0.60, 0.60, 0.58],
        edge: [0.05, 0.055, 0.06], vertex: [0.07, 0.07, 0.08], face: [0.50, 0.58, 0.68],
        text: [0.12, 0.12, 0.13],
        palette: ([0.40, 0.38, 0.36], [0.22, 0.18, 0.16], [1, 1, 1], [0.05, 0.38, 0.72]),
        ringMix: 0.35, faceAlpha: 0.16, fresnelPower: 2.0, specular: 0.2, fogDensity: 0.03,
        lightDir: [-0.2, 0.6, -0.35],
        glow: .backlight(color: [0.16, 0.11, 0.05], center: [0.5, 0.52], radius: 0.42),
        rim: [0.26, 0.20, 0.12],
        highlight: [0.60, 0.40, 0.12],     // gold seams (kintsugi); no EDR boost, the look stays as is
        signature: .init(edgeL: 0.42, edgeC: 0.115, vertexL: 0.37, vertexC: 0.095,
                         faceL: 0.72, faceC: 0.06, faceAlphaScale: 0.85),
        metal: .init(sharpness: 80, reflection: 0.06, softbox: 4.0, diffuse: 0.5, tint: 0),
        cells: .init(L: 0.56, C: 0.19, opacity: 1.0),
        dimmedContrast: 0.45,
        crystal: .init(scatter: 0.075, filter: 0.78, edgeLight: 0.12, edgeDark: 0.3))

    public static let brass = Theme(
        name: "Brass",
        backgroundTop: [0.014, 0.011, 0.008], backgroundBottom: [0.001, 0.001, 0.001],
        edge: [0.72, 0.50, 0.22], vertex: [0.86, 0.64, 0.30], face: [0.30, 0.27, 0.24],
        text: [0.62, 0.52, 0.36],
        palette: ([0.5, 0.5, 0.5], [0.0, 0.0, 0.0], [1, 1, 1], [0, 0, 0]),
        ringMix: 0.0, faceAlpha: 0.07, fresnelPower: 3.0, specular: 0.8, fogDensity: 0.05,
        lightDir: [-0.3, 0.55, -0.4],
        glow: .backlight(color: [0.038, 0.021, 0.007], center: [0.5, 0.50], radius: 0.40),
        rim: [0.30, 0.19, 0.08],
        highlight: [1.48, 0.96, 0.46], highlightGain: 2.5, peak: 3.5,    // ember (the original dissolve glow)
        signature: .init(edgeL: 0.74, edgeC: 0.12, vertexL: 0.80, vertexC: 0.10,
                         faceL: 0.50, faceC: 0.06, faceAlphaScale: 0.9),
        metal: .init(sharpness: 50, reflection: 0.7, softbox: 0.25, diffuse: 0.45, tint: 0.9),
        cells: .init(L: 0.80, C: 0.14, opacity: 1.0))

    /// A black field with a single cool key. Leave enough diffuse light to
    /// trace the far edges even when no facet catches a reflection.
    public static let void = Theme(
        name: "Void",
        backgroundTop: .zero, backgroundBottom: .zero,
        edge: [0.32, 0.36, 0.42], vertex: [0.32, 0.36, 0.42], face: [0.25, 0.38, 0.50],
        text: [0.49, 0.52, 0.56],
        palette: ink.palette, ringMix: 0.55, faceAlpha: 0.08, fresnelPower: 2.8,
        specular: 0.20, fogDensity: 0.085, lightDir: [-0.58, 0.74, 0.34],
        highlight: [0.74, 0.89, 1.0], highlightGain: 1.65, peak: 2,
        signature: .init(edgeL: 0.78, edgeC: 0.095, vertexL: 0.78, vertexC: 0.095,
                         faceL: 0.61, faceC: 0.095, faceAlphaScale: 0.8),
        metal: .init(sharpness: 115, reflection: 0.48, softbox: 0.14, diffuse: 0.46, tint: 0.35),
        glass: .init(glassAlpha: 0.13, bubbleAlpha: 0.045, seam: 0.012),
        cells: .init(L: 0.76, C: 0.16, opacity: 1),
        dimmedContrast: 0.075,
        crystal: .init(scatter: 0.10, filter: 0.8, edgeLight: 0.32, gloss: 0.52))

    public static let all: [Theme] = [.ink, .sky, .porcelain, .brass, .void]

    public static func named(_ name: String) -> Theme {
        all.first { $0.name == name } ?? .ink
    }

    /// Shader packing: (rgb, mode) and (centre x, centre y, width/radius, 0); mode 0 none, 1 horizon, 2 backlight.
    var glowUniforms: (SIMD4<Float>, SIMD4<Float>) {
        switch glow {
        case .none: return (.zero, .zero)
        case let .horizon(c, y, w): return (SIMD4(linearP3(c), 1), [0.5, y, w, 0])
        case let .backlight(c, p, r): return (SIMD4(linearP3(c), 2), [p.x, p.y, r, 0])
        }
    }
}
