import Foundation
import PolytopeKit

/// Fields are grouped by the options sheet's tabs; each tab's `restore…` resets its group.
public struct PolychoraSettings: Sendable {
    public enum Projection: Int, CaseIterable, Sendable {
        case alternate, perspective, stereographic

        public var label: String {
            switch self {
            case .alternate: return "Alternate"
            case .perspective: return "Perspective"
            case .stereographic: return "Stereographic"
            }
        }
    }

    public enum OverlayLayout: Int, CaseIterable, Sendable {
        /// Deprecated. Single info card bottom left, clock bottom right.
        case compact
        /// Title, projection, geometry table and clock in the four corners.
        case quadrants

        public var label: String { self == .compact ? "Compact" : "Quadrants" }
    }

    /// The options sheet's fly-through presets, written into `polytopeModes` while the polytope tree is hidden.
    public enum FlyThrough: Int, CaseIterable, Sendable {
        case off, large, all

        public var label: String {
            switch self {
            case .off: return "Off"
            case .large: return "120- and 600-cell"
            case .all: return "All polytopes"
            }
        }
    }

    public enum Coloring: Int, CaseIterable, Sendable {
        /// One hue per polytope, rendered in the theme's lightness and chroma.
        case signature
        /// Theme base colours with Hopf-ring tinting.
        case rings

        public var label: String { self == .signature ? "Signature" : "Hopf rings" }
    }

    /// Raw values are the stored defaults (none was added later); `allCases` is the menu order.
    public enum Surfaces: Int, CaseIterable, Sendable {
        /// Frame only.
        case none = 2
        /// Glass faces (bubbles in stereographic projection).
        case faces = 0
        /// Solid cells, acrylic morphing into jelly; one Hopf ring at a time.
        case cells = 1

        public var label: String {
            switch self {
            case .none: return "None"
            case .faces: return "Faces"
            case .cells: return "Cells"
            }
        }
    }

    /// Cell material: acrylic (thickness-shaded, morphing into jelly), or clear resin (experiment).
    public enum CellMaterial: Int, CaseIterable, Sendable {
        case acrylic, resin

        public var label: String { self == .acrylic ? "Acrylic" : "Clear resin" }
    }

    /// Trial switches from the rendering review, each off by default (the Experiments tab).
    public struct Experiments: Equatable, Sendable {
        /// Cells mode: the frame outside the highlighted ring keeps about a fifth of its contrast.
        public var dimContext = false
        /// Cells shrunk to 95% about their 4D centroids, leaving narrow gaps (not exact geometry).
        public var insetCells = false
        /// A broad highlight laps the ring in cell order, once per slot.
        public var travellingHighlight = false
        /// Ring hand-over in stages (old volume out, then new in; edges overlap briefly) instead of a cross-fade.
        public var stagedHandover = false
        /// Cells facing the eye in 4D, which perspective projects around the others, lose most of their body.
        public var attenuateEnclosing = false
        /// One-segment tubes when the projection is pure perspective (edges are straight there).
        public var straightTubes = false

        public init() {}

        public static let keys = ["dimContext", "insetCells", "travellingHighlight", "stagedHandover",
                           "attenuateEnclosing", "straightTubes"]
        public static let paths: [WritableKeyPath<Experiments, Bool>] = [\.dimContext, \.insetCells, \.travellingHighlight,
                                                                  \.stagedHandover, \.attenuateEnclosing, \.straightTubes]
    }

    /// Tessellation density of faces and cells, relative to the default.
    public enum Detail: Int, CaseIterable, Sendable {
        case low, medium, high

        public var label: String { ["Low", "Medium", "High"][rawValue] }
        public var density: Double { [0.5, 1, 1.5][rawValue] }
    }

    /// Per-theme adjustment of faces and cells: multipliers of chroma and of optical density.
    public struct SurfaceAdjust: Equatable, Sendable {
        public var intensity: Double
        public var opacity: Double
        public init(intensity: Double = 1, opacity: Double = 1) {
            self.intensity = intensity
            self.opacity = opacity
        }
    }

    // MARK: General

    /// nil runs the slideshow. Not loaded from defaults: a single polytope is preview-app only.
    public var polytope: PolytopeKind?
    public var projection: Projection = .alternate
    public var theme: String = Theme.ink.name
    public var surfaces: Surfaces = .faces
    public var cellMaterial: CellMaterial = .acrylic
    public var showInfo = true
    public var showClock = true
    /// Mode per taxonomy node; a node without one inherits from its nearest ancestor that has one.
    public var polytopeModes: [String: PolytopeMode] = Self.defaultModes
    static let defaultModes: [String: PolytopeMode] = [
        Taxonomy.root.id: .view, Taxonomy.id(of: .cell120): .flyThrough, Taxonomy.id(of: .cell600): .flyThrough,
    ]
    /// Not loaded from defaults: compact is deprecated and only reachable from the preview app.
    public var overlayLayout: OverlayLayout = .quadrants
    /// Not loaded from defaults: the options sheet doesn't offer it (Hopf rings remain in the preview app).
    public var coloring: Coloring = .signature

    // MARK: Colors

    /// Signature hues (OKLCH degrees) by taxonomy node id; missing entries use `Taxonomy.defaultHue`.
    public var hues: [String: Float] = [:]
    /// Every face and cell its own hue, spread by the golden angle from the signature hue and drifting
    /// slowly; overrides the single signature hue on faces and cells.
    public var disco = false
    /// The frame takes the polytope's signature hue instead of the theme's metal.
    public var frameColored = false
    /// By theme name; missing themes are unadjusted.
    public var surfaceAdjust: [String: SurfaceAdjust] = [:]

    // MARK: Tempo

    /// Still-camera animation (rotation hold, fades, morph): durations scale by 1 / animationSpeed.
    public var animationSpeed: Double = 1
    /// The 360° panorama at the projection centre: its duration scales by 1 / panSpeed.
    public var panSpeed: Double = 1
    /// Camera travel (fly-through approach and withdraw): durations scale by 1 / motionSpeed.
    public var motionSpeed: Double = 1
    /// Rotation speed ω.
    public var speed: Double = 1

    // MARK: Advanced

    /// MSAA samples for the frame.
    public var msaa = 4
    public static let msaaSteps = [1, 2, 4]
    /// Extended dynamic range output where the display has headroom.
    public var hdr = true
    public var detail: Detail = .medium
    /// Frame rate requested from the display link; the display's refresh rate caps it.
    public var targetFPS = 60
    public var showFPS = false

    // MARK: Experiments

    public var experiments = Experiments()

    /// Range of the speed and surface multipliers; the options sheet maps them onto log2-scaled sliders.
    public static let speedRange: ClosedRange<Double> = 0.25...4
    /// Mainstream display refresh rates.
    public static let refreshRates = [60, 75, 100, 120, 144, 165, 180]
    /// Values offered for `targetFPS`: every whole divisor of a mainstream refresh rate within 30…180 Hz,
    /// since display links only run at divisors of the refresh rate (see `effectiveFPS`).
    public static let targetFPSSteps: [Int] = Array(Set(refreshRates.flatMap { r in
        (1...r / 24).filter { r % $0 == 0 }.map { r / $0 }.filter { $0 >= 30 }
    })).sorted()

    /// The rate a display link actually runs at for `target` on a `refresh` Hz display: the largest
    /// whole divisor of the refresh rate not above the target (90 on 120 Hz runs at 60).
    public static func effectiveFPS(target: Int, refresh: Int) -> Int {
        guard refresh > 0, target > 0 else { return max(refresh, 1) }
        return refresh / Int((Double(refresh) / Double(target)).rounded(.up))
    }

    public init() {}

    // MARK: Derived

    public func mode(of id: String) -> PolytopeMode {
        for n in Taxonomy.lineage(of: id) { if let m = polytopeModes[n] { return m } }
        return .view
    }

    public func mode(of kind: PolytopeKind) -> PolytopeMode { mode(of: Taxonomy.id(of: kind)) }

    /// Sets a node's mode for it and everything below it.
    public mutating func setMode(_ mode: PolytopeMode, for id: String) {
        for d in Taxonomy.descendants(of: id) { polytopeModes[d] = nil }
        polytopeModes[id] = mode
    }

    /// The shipped polytopes the slideshow shows, in order; all six if every one is hidden.
    public var shownKinds: [PolytopeKind] {
        let shown = PolytopeKind.allCases.filter { mode(of: $0) != .hide }
        return shown.isEmpty ? PolytopeKind.allCases : shown
    }

    /// The preset matching the shipped polytopes' modes (custom combinations read as the nearest).
    public var flyThrough: FlyThrough {
        get {
            let flying = Set(PolytopeKind.allCases.filter { mode(of: $0) == .flyThrough })
            if flying.isEmpty { return .off }
            if flying.count == PolytopeKind.allCases.count { return .all }
            return .large
        }
        set {
            switch newValue {
            case .off: setMode(.view, for: Taxonomy.root.id)
            case .all: setMode(.flyThrough, for: Taxonomy.root.id)
            case .large:
                setMode(.view, for: Taxonomy.root.id)
                setMode(.flyThrough, for: Taxonomy.id(of: .cell120))
                setMode(.flyThrough, for: Taxonomy.id(of: .cell600))
            }
        }
    }

    public func hue(of id: String) -> Float { hues[id] ?? Taxonomy.defaultHue(of: id) }
    public func hue(of kind: PolytopeKind) -> Float { hue(of: Taxonomy.id(of: kind)) }
    public func adjust(for theme: String) -> SurfaceAdjust { surfaceAdjust[theme] ?? SurfaceAdjust() }

    // MARK: Restore

    private static let defaults = PolychoraSettings()

    public mutating func restoreGeneral() {
        let d = Self.defaults
        (projection, theme, surfaces, cellMaterial, showInfo, showClock, polytopeModes) =
            (d.projection, d.theme, d.surfaces, d.cellMaterial, d.showInfo, d.showClock, d.polytopeModes)
    }

    /// Includes every theme's surface adjustment, not only the selected theme's.
    public mutating func restoreColors() {
        let d = Self.defaults
        (hues, disco, frameColored, surfaceAdjust) = (d.hues, d.disco, d.frameColored, d.surfaceAdjust)
    }

    public mutating func restoreTempo() {
        let d = Self.defaults
        (animationSpeed, panSpeed, motionSpeed, speed) = (d.animationSpeed, d.panSpeed, d.motionSpeed, d.speed)
    }

    public mutating func restoreAdvanced() {
        let d = Self.defaults
        (msaa, hdr, detail, targetFPS, showFPS) = (d.msaa, d.hdr, d.detail, d.targetFPS, d.showFPS)
    }

    public mutating func restoreExperiments() { experiments = Experiments() }

    public mutating func restoreAll() {
        restoreGeneral(); restoreColors(); restoreTempo(); restoreAdvanced(); restoreExperiments()
    }

    // MARK: Persistence

    private enum Key {
        static let polytope = "polytope", projection = "projection", speed = "speed", theme = "theme"
        static let showInfo = "showInfo", showClock = "showClock", showFPS = "showFPS", layout = "overlayLayout"
        static let animation = "animationSpeed", motion = "motionSpeed", coloring = "coloring"
        static let surfaces = "surfaces", pan = "panSpeed", targetFPS = "targetFPS"
        static let modes = "polytopeModes", hues = "hues", disco = "disco", frameColored = "frameColored"
        static let surfaceAdjust = "surfaceAdjust", msaa = "msaa", hdr = "hdr", detail = "detail"
        static let cellMaterial = "cellMaterial", experiments = "experiments"
        /// Read for migration from 1.0 only.
        static let legacyFly = "flyThrough", legacyFrameColors = "frameColors"
    }

    public static func load(from d: UserDefaults) -> PolychoraSettings {
        var s = PolychoraSettings()
        if let p = d.object(forKey: Key.projection) as? Int, let m = Projection(rawValue: p) { s.projection = m }
        if let v = d.object(forKey: Key.speed) as? Double { s.speed = v }
        if let v = d.string(forKey: Key.theme) { s.theme = v }
        if let v = d.object(forKey: Key.showInfo) as? Bool { s.showInfo = v }
        if let v = d.object(forKey: Key.showClock) as? Bool { s.showClock = v }
        if let v = d.object(forKey: Key.showFPS) as? Bool { s.showFPS = v }
        if let v = d.object(forKey: Key.animation) as? Double { s.animationSpeed = v }
        if let v = d.object(forKey: Key.motion) as? Double { s.motionSpeed = v }
        if let v = d.object(forKey: Key.pan) as? Double { s.panSpeed = v }
        if let v = d.object(forKey: Key.surfaces) as? Int, let f = Surfaces(rawValue: v) { s.surfaces = f }
        if let v = d.object(forKey: Key.targetFPS) as? Int, targetFPSSteps.contains(v) { s.targetFPS = v }

        if let v = d.dictionary(forKey: Key.modes) as? [String: Int] {
            s.polytopeModes = v.reduce(into: [:]) { out, e in
                if Taxonomy.node(e.key) != nil, let m = PolytopeMode(rawValue: e.value) { out[e.key] = m }
            }
        } else if let v = d.object(forKey: Key.legacyFly) as? Int, let f = FlyThrough(rawValue: v) {
            s.flyThrough = f
        }
        if let v = d.dictionary(forKey: Key.hues) as? [String: Double] {
            s.hues = v.reduce(into: [:]) { out, e in if Taxonomy.node(e.key) != nil { out[e.key] = Float(e.value) } }
        }
        if let v = d.object(forKey: Key.disco) as? Bool { s.disco = v }
        if let v = d.object(forKey: Key.cellMaterial) as? Int, let m = CellMaterial(rawValue: v) { s.cellMaterial = m }
        if let v = d.object(forKey: Key.frameColored) as? Bool {
            s.frameColored = v
        } else if let v = d.object(forKey: Key.legacyFrameColors) as? Int {
            s.frameColored = v == 1
        }
        if let v = d.dictionary(forKey: Key.surfaceAdjust) as? [String: [Double]] {
            s.surfaceAdjust = v.reduce(into: [:]) { out, e in
                if e.value.count == 2 { out[e.key] = SurfaceAdjust(intensity: e.value[0], opacity: e.value[1]) }
            }
        }
        if let v = d.object(forKey: Key.msaa) as? Int, msaaSteps.contains(v) { s.msaa = v }
        if let v = d.object(forKey: Key.hdr) as? Bool { s.hdr = v }
        if let v = d.object(forKey: Key.detail) as? Int, let f = Detail(rawValue: v) { s.detail = f }
        if let v = d.dictionary(forKey: Key.experiments) as? [String: Bool] {
            for (k, path) in zip(Experiments.keys, Experiments.paths) { if let b = v[k] { s.experiments[keyPath: path] = b } }
        }
        return s
    }

    public func save(to d: UserDefaults) {
        d.set(polytope?.rawValue ?? -1, forKey: Key.polytope)
        d.set(projection.rawValue, forKey: Key.projection)
        d.set(speed, forKey: Key.speed)
        d.set(theme, forKey: Key.theme)
        d.set(showInfo, forKey: Key.showInfo)
        d.set(showClock, forKey: Key.showClock)
        d.set(showFPS, forKey: Key.showFPS)
        d.set(animationSpeed, forKey: Key.animation)
        d.set(motionSpeed, forKey: Key.motion)
        d.set(panSpeed, forKey: Key.pan)
        d.set(coloring.rawValue, forKey: Key.coloring)
        d.set(overlayLayout.rawValue, forKey: Key.layout)
        d.set(surfaces.rawValue, forKey: Key.surfaces)
        d.set(targetFPS, forKey: Key.targetFPS)
        d.set(polytopeModes.mapValues(\.rawValue), forKey: Key.modes)
        d.set(hues.mapValues(Double.init), forKey: Key.hues)
        d.set(disco, forKey: Key.disco)
        d.set(cellMaterial.rawValue, forKey: Key.cellMaterial)
        d.set(frameColored, forKey: Key.frameColored)
        d.set(surfaceAdjust.mapValues { [$0.intensity, $0.opacity] }, forKey: Key.surfaceAdjust)
        d.set(msaa, forKey: Key.msaa)
        d.set(hdr, forKey: Key.hdr)
        d.set(detail.rawValue, forKey: Key.detail)
        d.set(Dictionary(uniqueKeysWithValues: zip(Experiments.keys, Experiments.paths.map { experiments[keyPath: $0] })),
              forKey: Key.experiments)
        d.removeObject(forKey: Key.legacyFly)
        d.removeObject(forKey: Key.legacyFrameColors)
        d.synchronize()
    }
}
