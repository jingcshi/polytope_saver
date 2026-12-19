import Metal
import MetalKit
import simd
import PolytopeKit

/// Layout mirrors `Uniforms` in Polychora.metal.
struct Uniforms {
    var rot4: simd_float4x4
    var viewProj: simd_float4x4
    var cameraPos: SIMD4<Float>
    var proj: SIMD4<Float>
    var radii: SIMD4<Float>
    var fog: SIMD4<Float>
    var bgTop: SIMD4<Float>
    var bgBottom: SIMD4<Float>
    var edgeColor: SIMD4<Float>
    var vertexColor: SIMD4<Float>
    var faceColor: SIMD4<Float>
    var lightDir: SIMD4<Float>
    var palA: SIMD4<Float>
    var palB: SIMD4<Float>
    var palC: SIMD4<Float>
    var palD: SIMD4<Float>
    var style: SIMD4<Float>
    var viewport: SIMD4<Float>
    var pole: SIMD4<Float>
    var glow: SIMD4<Float>
    var glowShape: SIMD4<Float>
    var rimLight: SIMD4<Float>
    var highlight: SIMD4<Float>
    var hdr: SIMD4<Float>
    var metal: SIMD4<Float>
    var metalTint: SIMD4<Float>
    var glass: SIMD4<Float>
    var cellColor: SIMD4<Float>
    var cells: SIMD4<Float>
    var disco: SIMD4<Float>
    var selection: SIMD4<Float>
    var selectionEdges: SIMD4<Float>
    var crystal: SIMD4<Float>
}

/// Layout mirrors `Instance` in Polychora.metal.
struct Instance {
    var a: SIMD4<Float>
    var b: SIMD4<Float> = .zero
    var c: SIMD4<Float> = .zero
    var info: SIMD4<Float> = .zero
}

public final class Renderer {
    public static let depthFormat = MTLPixelFormat.depth32Float
    /// Both outputs use Display P3 primaries. The 8-bit format applies the sRGB
    /// transfer curve shared by Display P3; EDR stores extended linear values.
    public private(set) var hdr: Bool
    public var colorFormat: MTLPixelFormat { hdr ? .rgba16Float : .bgra8Unorm_srgb }
    var colorSpace: CGColorSpace {
        CGColorSpace(name: hdr ? CGColorSpace.extendedLinearDisplayP3 : CGColorSpace.displayP3)!
    }
    /// Current EDR headroom of the target display (1 = SDR).
    public var headroom: Float = 1

    public enum Transition {
        /// Edges, vertices and faces burn away along 4D noise attached to the polytope.
        case dissolve
        /// Deprecated: plain cross-fade of the whole frame to the background. Kept for comparison.
        case fade
    }
    public var transition: Transition = .dissolve
    public var coloring: PolychoraSettings.Coloring = .signature
    public var surfaces: PolychoraSettings.Surfaces = .faces
    /// The frame takes the signature hue instead of the theme's metal.
    public var frameColored = false
    /// Signature hues (OKLCH degrees); missing kinds use the taxonomy default.
    public var hues: [PolytopeKind: Float] = [:]
    /// Chroma and optical density multipliers for faces and cells.
    public var surfaceAdjust = PolychoraSettings.SurfaceAdjust()
    public var disco = false
    public var cellMaterial: PolychoraSettings.CellMaterial = .defaultStyle
    /// Scale around each 4D centroid; 1 preserves exact shared faces.
    public var cellInset: Float = 1
    /// Disco hues turn by this many degrees per second of highlight-clock time.
    static let discoDrift = 6.0
    private var discoWheel: (lc: SIMD2<Float>, buffer: MTLBuffer)?

    /// Gamut-map once per palette, not once per tessellated vertex. Metal
    /// interpolates between adjacent degrees, including the wrap back to red.
    private func discoColors() -> MTLBuffer {
        let intensity = Float(surfaceAdjust.intensity)
        let lc: SIMD2<Float> = surfaces == .cells
            ? [theme.cells.L, theme.cells.C * intensity]
            : [theme.signature.faceL, max(theme.signature.faceC, 0.12) * intensity]
        if let wheel = discoWheel, wheel.lc == lc { return wheel.buffer }
        let colors = (0...360).map { Theme.paletteColor(lc.x, lc.y, Float($0 % 360)) }
        let buffer = device.makeBuffer(bytes: colors, length: MemoryLayout<SIMD3<Float>>.stride * colors.count)!
        discoWheel = (lc, buffer)
        return buffer
    }

    public var detail: PolychoraSettings.Detail = .medium {
        didSet { if detail != oldValue { models.removeAll() } }
    }

    public let device: MTLDevice
    public private(set) var sampleCount: Int
    public var theme: Theme = .ink

    private let queue: MTLCommandQueue
    private let shaderSource: () throws -> String
    private var pipelines: Pipelines?
    private let depthWrite: MTLDepthStencilState
    private let depthRead: MTLDepthStencilState
    private let depthOff: MTLDepthStencilState

    /// Few segments: pure perspective keeps edges straight. Not one: tile-based GPUs bin each
    /// screen-long sliver triangle into every tile it crosses (measured slower on the 600-cell).
    private let straightTube: Mesh
    private let sphere: Mesh
    private var models: [PolytopeKind: Model] = [:]
    private var layers: [PolytopeKind: [CellSelection]] = [:]
    private var layerRevision = 0

    /// Override the default presentation with an ordered sequence of possibly overlapping layers.
    func setLayers(_ ids: [[Int]], for kind: PolytopeKind) throws {
        guard !ids.isEmpty else { throw GeometryError.invalidSelection }
        let geometry = polytope(kind).geometry
        layers[kind] = try ids.map { try geometry.selection(.layer, cells: $0) }
        layerRevision += 1
        models[kind] = nil
    }

    private struct Pipelines {
        let background, fade, edge, vertex, face, cellBack, cell, composite: MTLRenderPipelineState
    }

    /// Weighted blended order-independent transparency (McGuire & Bavoil 2013) for faces and cells.
    /// The accumulation targets are memoryless: they live in tile memory for the duration of the pass.
    static let accumFormat = MTLPixelFormat.rgba16Float
    static let revealFormat = MTLPixelFormat.r16Float
    /// Up to four exits of the current cell per ray (a curved projection can intersect it repeatedly).
    static let backsFormat = MTLPixelFormat.rgba32Float
    /// Nearest exit normal (xyz) and owner of the exit list (w). No clear between cells.
    static let backSurfaceFormat = MTLPixelFormat.rgba16Uint
    /// Product of the coloured transmittances of the visible cells.
    static let transmitFormat = MTLPixelFormat.rgba16Float

    /// Single-sample targets of the transparent pass: OIT accumulators, cell back faces, and the
    /// frame's depth, resolved from the multisampled pass so the tubes still hide the glass behind them.
    private struct TransparentTargets { let accum, reveal, backs, backSurface, transmit, depth: MTLTexture }
    private var transparentTargets: TransparentTargets?

    private func transparentTargets(width: Int, height: Int) -> TransparentTargets {
        if let t = transparentTargets, t.depth.width == width, t.depth.height == height { return t }
        func make(_ format: MTLPixelFormat, _ storage: MTLStorageMode) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
            d.usage = .renderTarget
            d.storageMode = storage
            return device.makeTexture(descriptor: d)!
        }
        let t = TransparentTargets(accum: make(Self.accumFormat, .memoryless), reveal: make(Self.revealFormat, .memoryless),
                                   backs: make(Self.backsFormat, .memoryless), backSurface: make(Self.backSurfaceFormat, .memoryless),
                                   transmit: make(Self.transmitFormat, .memoryless),
                                   depth: make(Self.depthFormat, .private))
        transparentTargets = t
        return t
    }

    private struct Mesh {
        let vertices: MTLBuffer
        let indices: MTLBuffer
        let indexCount: Int
    }

    private struct Model {
        let polytope: Polytope
        let edges: MTLBuffer
        let vertices: MTLBuffer
        let faces: MTLBuffer
        let faceCount: Int
        let grid: Mesh
        /// Edge tubes outside pure perspective, where edges project to arcs.
        let tube: Mesh
        /// Every cell's faces at full size; info.y = cell index.
        let cellTris: MTLBuffer
        let membership: MTLBuffer
        /// Selections reuse the same contiguous instance range for each cell.
        let groupRanges: [[Range<Int>]]
        var highlightGroups: Int { groupRanges.count }
        let cellGrid: Mesh
        /// Unrotated 4D centroid of each cell (not normalised).
        let cellCentroids: MTLBuffer
        /// One vertex per cell, which fixes each cell's projected size.
        let cellAnchors: MTLBuffer
        /// Unrotated 4D centroid of each face (not normalised), indexed by the face triangles' info.y.
        let faceCentroids: MTLBuffer
        let edgeRadius: Float
        /// Keyring framing: takes a cell centroid to the projection pole (0,0,0,1), so the pole sits on
        /// that centroid's Hopf fibre and every vertex ring stays bounded in the stereographic view.
        let framing: Mat4
    }

    public init(device: MTLDevice, sampleCount: Int, hdr: Bool = false, precompiledLibrary: URL? = nil,
                shaderSource: @escaping () throws -> String) throws {
        self.hdr = hdr
        self.precompiledLibrary = precompiledLibrary
        self.device = device
        self.sampleCount = sampleCount
        self.shaderSource = shaderSource
        queue = device.makeCommandQueue()!

        func depthState(_ compare: MTLCompareFunction, write: Bool) -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = compare
            d.isDepthWriteEnabled = write
            return device.makeDepthStencilState(descriptor: d)!
        }
        depthWrite = depthState(.less, write: true)
        depthRead = depthState(.less, write: false)
        depthOff = depthState(.always, write: false)

        straightTube = Self.mesh(device, Meshes.tube(segments: 4, sides: 10))
        sphere = Self.mesh(device, Meshes.sphere(subdivisions: 2))

        try reloadShaders()
    }

    private static func mesh<V: BitwiseCopyable>(_ device: MTLDevice, _ m: (vertices: [V], indices: [UInt32])) -> Mesh {
        Mesh(vertices: device.makeBuffer(bytes: m.vertices, length: MemoryLayout<V>.stride * m.vertices.count)!,
             indices: device.makeBuffer(bytes: m.indices, length: 4 * m.indices.count)!,
             indexCount: m.indices.count)
    }

    /// Face tessellation, shared by polytopes with the same level.
    private var grids: [Int: Mesh] = [:]
    private func grid(level: Int) -> Mesh {
        if let g = grids[level] { return g }
        let g = Self.mesh(device, Meshes.triangleGrid(level: level))
        grids[level] = g
        return g
    }

    /// Shipped builds use a precompiled metallib; development compiles from source for hot reload.
    public var precompiledLibrary: URL?

    /// Changes the frame's MSAA sample count and the output format, rebuilding the pipelines.
    /// The caller reconfigures its view (sample count, colour format) to match.
    public func configure(sampleCount: Int, hdr: Bool) throws {
        guard sampleCount != self.sampleCount || hdr != self.hdr else { return }
        let old = (self.sampleCount, self.hdr)
        (self.sampleCount, self.hdr) = (sampleCount, hdr)
        do {
            try reloadShaders()
        } catch {
            (self.sampleCount, self.hdr) = old
            throw error
        }
    }

    /// Recompile shaders; on failure the previous pipelines stay active.
    public func reloadShaders() throws {
        let library: MTLLibrary
        if let url = precompiledLibrary, let lib = try? device.makeLibrary(URL: url) {
            library = lib
        } else {
            let options = MTLCompileOptions()
            options.mathMode = .fast
            library = try device.makeLibrary(source: try shaderSource(), options: options)
        }

        // Opaque pipelines run in the multisampled pass (colour only). Transparent ones run in the
        // single-sample pass, which always carries the two OIT attachments (only faces / cells write them)
        // and the cell back-face distances (only `cellBack` writes them).
        func pipeline(_ vs: String, _ fs: String, blend: Bool, alphaToCoverage: Bool = false,
                      transparent: Bool = false, accumulate: Bool = false,
                      backs: Bool = false) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: vs)
            d.fragmentFunction = library.makeFunction(name: fs)
            d.rasterSampleCount = transparent ? 1 : sampleCount
            d.isAlphaToCoverageEnabled = alphaToCoverage && sampleCount > 1
            d.colorAttachments[0].pixelFormat = colorFormat
            if transparent {
                d.colorAttachments[1].pixelFormat = Self.accumFormat
                d.colorAttachments[2].pixelFormat = Self.revealFormat
                d.colorAttachments[3].pixelFormat = Self.backsFormat
                d.colorAttachments[4].pixelFormat = Self.backSurfaceFormat
                d.colorAttachments[5].pixelFormat = Self.transmitFormat
                if !backs { d.colorAttachments[3].writeMask = []; d.colorAttachments[4].writeMask = [] }
                if !accumulate { d.colorAttachments[5].writeMask = [] }
            }
            if backs {
                for i in 0...2 { d.colorAttachments[i].writeMask = [] }
            }
            d.depthAttachmentPixelFormat = Self.depthFormat
            if blend {
                let c = d.colorAttachments[0]!
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .one
                c.sourceAlphaBlendFactor = .one
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            if accumulate {
                d.colorAttachments[0].writeMask = []
                let a = d.colorAttachments[1]!    // Σ w·(premultiplied colour, α)
                a.isBlendingEnabled = true
                a.sourceRGBBlendFactor = .one; a.sourceAlphaBlendFactor = .one
                a.destinationRGBBlendFactor = .one; a.destinationAlphaBlendFactor = .one
                let r = d.colorAttachments[2]!    // Π (1 − α)
                r.isBlendingEnabled = true
                r.sourceRGBBlendFactor = .zero; r.sourceAlphaBlendFactor = .zero
                r.destinationRGBBlendFactor = .oneMinusSourceColor; r.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                let m = d.colorAttachments[5]!    // Π T
                m.isBlendingEnabled = true
                m.sourceRGBBlendFactor = .zero; m.sourceAlphaBlendFactor = .zero
                m.destinationRGBBlendFactor = .sourceColor; m.destinationAlphaBlendFactor = .sourceAlpha
            } else if transparent && !backs {
                d.colorAttachments[1].writeMask = []
                d.colorAttachments[2].writeMask = []
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        pipelines = Pipelines(
            background: try pipeline("background_vs", "background_fs", blend: false),
            fade: try pipeline("background_vs", "fade_fs", blend: true, transparent: true),
            edge: try pipeline("edge_vs", "opaque_fs", blend: false, alphaToCoverage: true),
            vertex: try pipeline("vertex_vs", "opaque_fs", blend: false, alphaToCoverage: true),
            face: try pipeline("face_vs", "face_fs", blend: false, transparent: true, accumulate: true),
            cellBack: try pipeline("cell_vs", "cell_back_fs", blend: false, transparent: true, backs: true),
            cell: try pipeline("cell_vs", "cell_fs", blend: false, transparent: true, accumulate: true),
            // Reads the frame beneath (programmable blending) to filter it through the cells.
            composite: try pipeline("background_vs", "oit_composite_fs", blend: false, transparent: true))
    }

    /// OKLCH offsets from the user-selected signature. Keep the two antiprism
    /// rings distinct even when both are shown together.
    static func cellAccents(_ p: Polytope) -> [Float] {
        let cells = p.geometry.cells
        return cells.indices.map { c in
            if cells[c].type != cells[0].type { return 100 }
            if p.kind == .grandAntiprism && p.cellOrbit[c] != p.cellOrbit[0] { return -100 }
            return 0
        }
    }

    private func model(_ kind: PolytopeKind) -> Model {
        if let m = models[kind] { return m }
        let p = Polytope.make(kind)
        func f4(_ v: Vec4) -> SIMD4<Float> { SIMD4<Float>(v) }
        let rings = Float(max(p.ringCount, 1)), cellRings = Float(max(p.cellRingCount, 1))
        let singleRing = p.ringCount <= 1

        let groups = layers[kind] ?? p.selections
        // One variable-width bitset per edge and joint. Instance info.y indexes its first word.
        let words = (groups.count + 31) / 32
        let edgeCount = p.edges.count
        var membership = [UInt32](repeating: 0, count: (edgeCount + p.vertices.count) * words)
        for (g, group) in groups.enumerated() {
            let bit = UInt32(1) << (g % 32)
            for e in group.edges { membership[e * words + g / 32] |= bit }
            for v in group.vertices { membership[(edgeCount + v) * words + g / 32] |= bit }
        }
        let edges = p.edges.enumerated().map { i, e -> Instance in
            let r = p.vertexRing[e.x]
            let onRing = !singleRing && r == p.vertexRing[e.y]
            return Instance(a: f4(p.vertices[e.x]), b: f4(p.vertices[e.y]),
                            info: [onRing ? Float(r) / rings : -1, Float(i * words), 0, 0])
        }
        let verts = p.vertices.enumerated().map { i, v in
            Instance(a: f4(v), info: [-1, Float((edgeCount + i) * words), 0, 0])
        }
        var tris: [Instance] = []
        let accents = Self.cellAccents(p)
        for (fi, face) in p.faces.enumerated() {
            let cr = p.cellRing[p.faceCells[fi].x]
            let ring: Float = p.cellRingCount > 1 && cr == p.cellRing[p.faceCells[fi].y] ? Float(cr) / cellRings : -1
            // Distinguish the shared interface from faces within the inherited family.
            let pair = p.faceCells[fi]
            let accent: Float = p.geometry.cells[pair.x].type != p.geometry.cells[pair.y].type ? 100 : 0
            // Fan triangle (a, b, c): bc is always on the polygon border; ab only for the first
            // triangle (flag 1), ac only for the last (flag 2).
            for k in 1..<(face.count - 1) {
                let border = (k == 1 ? 1 : 0) + (k == face.count - 2 ? 2 : 0)
                tris.append(Instance(a: f4(p.vertices[face[0]]), b: f4(p.vertices[face[k]]),
                                     c: f4(p.vertices[face[k + 1]]), info: [ring, Float(fi), Float(border), accent]))
            }
        }
        let centroids = p.cells.map { c in c.reduce(Vec4.zero) { $0 + p.vertices[$1] } / Double(c.count) }
        precondition(p.cells.count <= Int(UInt16.max)) // 0xffff is the empty exit-list sentinel.
        var cellTris: [Instance] = []
        let ranges = p.geometry.cells.enumerated().map { cell, boundary in
            let start = cellTris.count
            for ref in boundary.faces {
                let face = p.faces[ref.face]
                for k in 1..<(face.count - 1) {
                    // Which sides of this fan triangle are sides of the face: bit 0 a–b, 1 b–c, 2 c–a.
                    let sides = (k == 1 ? 1 : 0) | 2 | (k == face.count - 2 ? 4 : 0)
                    cellTris.append(Instance(a: f4(p.vertices[face[0]]), b: f4(p.vertices[face[k]]),
                                             c: f4(p.vertices[face[k + 1]]),
                                             info: [0, Float(cell), Float(sides), accents[cell]]))
                }
            }
            return start..<cellTris.count
        }
        // Stable accumulation order even when the mathematical cycle traverses cells differently.
        let groupRanges = groups.map { group in group.cells.sorted().map { ranges[$0] } }
        func buffer<T: BitwiseCopyable>(_ a: [T]) -> MTLBuffer {
            device.makeBuffer(bytes: a, length: MemoryLayout<T>.stride * a.count)!
        }
        // Same grid spacing on S³ for every polytope (≈ 0.04 of the unit radius), so large
        // stereographic bubbles keep a smooth silhouette.
        func gridLevel(_ length: Double) -> Int {
            let lo = Int((8 * detail.density).rounded()), hi = Int((48 * detail.density).rounded())
            return min(max(Int((length * detail.density / 0.04).rounded(.up)), lo), hi)
        }
        // Arcs as fine on S³ as the face grid, so the long edges of small polytopes stay round in
        // stereographic projection while the 120-cell's short ones need few.
        func tubeSegments(_ length: Double) -> Int {
            min(max(Int((length * detail.density / 0.025).rounded(.up)), 8), 96)
        }
        let m = Model(polytope: p, edges: buffer(edges), vertices: buffer(verts), faces: buffer(tris),
                      faceCount: tris.count,
                      grid: grid(level: gridLevel(p.edgeLength)),
                      tube: Self.mesh(device, Meshes.tube(segments: tubeSegments(p.edgeLength), sides: 10)),
                      cellTris: buffer(cellTris), membership: buffer(membership), groupRanges: groupRanges,
                      // Budget of the earlier 70% cells, measured at a steady 120 fps on the 600-cell.
                      cellGrid: grid(level: gridLevel(p.edgeLength * 0.7)),
                      cellCentroids: buffer(centroids.map { SIMD4<Float>($0) }),
                      cellAnchors: buffer(p.cells.map { SIMD4<Float>(p.vertices[$0[0]]) }),
                      faceCentroids: buffer(p.faces.map { f in
                          SIMD4<Float>(f.reduce(Vec4.zero) { $0 + p.vertices[$1] } / Double(f.count))
                      }),
                      edgeRadius: Float(0.012 * pow(p.edgeLength, 0.4)),
                      framing: Rotation4.aligning(p.cellCentres[0], to: Vec4(0, 0, 0, 1)))
        models[kind] = m
        return m
    }

    public func polytope(_ kind: PolytopeKind) -> Polytope { model(kind).polytope }

    /// Follow the stronger frame highlight through the gap between volumes.
    func cardSelection(_ frame: FrameState) -> CardSelection? {
        guard surfaces == .cells, frame.focus > 0, frame.stage == .view else { return nil }
        let m = model(frame.kind)
        let sel = selection(frame, m)
        let index = sel.edges.b > sel.edges.a ? sel.b : sel.a
        let groups = layers[frame.kind] ?? m.polytope.selections
        return CardSelection(index: index, count: groups.count, group: groups[index], revision: layerRevision)
    }

    /// Build geometry ahead of time so the first frame of each polytope doesn't stall.
    public func preload(_ kinds: [PolytopeKind]) { kinds.forEach { _ = model($0) } }

    private func uniforms(_ frame: FrameState, model m: Model, size: CGSize) -> Uniforms {
        let s = Float(frame.stereo)
        let d = 2.2 - 1.2 * s
        let camDistance = 4.6 + 0.6 * s
        let eye = SIMD3<Float>(0, 0, camDistance * Float(1 - frame.approach))
        let yaw = Float(frame.yaw)
        let forward = SIMD3<Float>(-sin(yaw), 0, -cos(yaw))
        let aspect = Float(size.width / max(size.height, 1))
        let fovY: Float = 38 * .pi / 180
        let viewProj = perspective(fovY: fovY, aspect: aspect, near: 0.01, far: 100)
            * lookAt(eye: eye, target: eye + forward, up: [0, 1, 0])
        let t = theme
        let r = m.framing * frame.rotation
        let signature = coloring == .signature
        let hue = hues[frame.kind] ?? Taxonomy.defaultHue(of: Taxonomy.id(of: frame.kind))
        let intensity = Float(surfaceAdjust.intensity), density = Float(surfaceAdjust.opacity)
        let colors = t.signatureColors(hue: hue, intensity: intensity)
        let face = signature ? colors.face : linearP3(t.face)
        // Joints take the tube colour too, so the frame stays one casting.
        let metal = frameColored ? colors.edge : linearP3(t.edge)
        let sel = selection(frame, m)
        let drift = Float((frame.discoTime * Self.discoDrift).truncatingRemainder(dividingBy: 360))
        func c(_ v: SIMD3<Float>) -> SIMD4<Float> { SIMD4<Float>(v, 1) }
        // EDR: highlights roll off towards min(theme peak, display headroom); the highlight gain only
        // applies to the extent the display has headroom, so SDR output is unchanged.
        let ceiling = max(1, min(t.peak, headroom))
        let hdrActive = min(max(headroom - 1, 0), 1)
        return Uniforms(
            rot4: simd_float4x4(columns: (SIMD4<Float>(r.columns.0), SIMD4<Float>(r.columns.1),
                                          SIMD4<Float>(r.columns.2), SIMD4<Float>(r.columns.3))),
            viewProj: viewProj,
            cameraPos: c(eye),
            proj: [d, s, d, 0.02],
            radii: [m.edgeRadius, m.edgeRadius, Float(frame.fade), 0],
            fog: [t.fogDensity, 0.15, 0.9, signature ? t.faceAlpha * t.signature.faceAlphaScale : t.faceAlpha],
            bgTop: c(linearP3(t.backgroundTop)), bgBottom: c(linearP3(t.backgroundBottom)),
            edgeColor: c(metal), vertexColor: c(metal), faceColor: c(face),
            lightDir: SIMD4<Float>(t.lightDir, 0),
            palA: c(t.palette.a), palB: c(t.palette.b), palC: c(t.palette.c), palD: c(t.palette.d),
            style: [signature ? 0 : t.ringMix, t.fresnelPower, t.specular, transition == .dissolve ? 1 : 0],
            viewport: [Float(size.width), Float(size.height), 1 / tan(fovY / 2), 0],
            pole: [2.5, 3, 9, 0],
            glow: t.glowUniforms.0, glowShape: t.glowUniforms.1,
            rimLight: SIMD4<Float>(linearP3(t.rim), 0),
            highlight: SIMD4<Float>(linearP3(t.highlight), t.highlightGain),
            hdr: [ceiling, hdrActive, 0, 0],
            metal: [t.metal.sharpness, t.metal.reflection, t.metal.softbox, t.metal.diffuse],
            metalTint: [t.metal.tint, t.crystal.gloss, 0, 0],
            glass: [t.glass.glassAlpha, t.glass.bubbleAlpha, t.glass.seam, density],
            cellColor: t.cellColor(hue: hue, intensity: intensity),
            cells: [cellInset, t.gel.scatter, t.gel.filter, density],
            disco: [disco ? 1 : 0, drift, hue, cellMaterial == .crystal ? 1 : 0],
            selection: [Float(sel.a), Float(sel.b), sel.volume.a, sel.volume.b],
            selectionEdges: [sel.edges.a, sel.edges.b, surfaces == .cells ? Float(frame.focus) : 0, t.dimmedContrast],
            crystal: [t.crystal.scatter, t.crystal.filter, t.crystal.edgeLight, t.crystal.edgeDark])
    }

    /// The highlighted ring and, during the hand-over, the next one (b == a otherwise), with the weights of
    /// their cell volumes and of their edges. Staged, so two rings never crowd the view at once: the old
    /// volume fades out before the new one fades in, while the edges cross over in the gap between them.
    private func selection(_ frame: FrameState, _ m: Model)
        -> (a: Int, b: Int, volume: (a: Float, b: Float), edges: (a: Float, b: Float)) {
        let n = m.highlightGroups
        let phase = frame.highlight.truncatingRemainder(dividingBy: Double(n))
        let a = Int(phase), b = (a + 1) % n
        let start = frame.highlightHandoverStart, f = phase - Double(a)
        guard f > start, n > 1 else { return (a, a, (1, 0), (1, 0)) }
        let s = (f - start) / (1 - start)
        return (a, b, (Float(1 - smoothstep(0, 0.45, s)), Float(smoothstep(0.55, 1, s))),
                // Edges overlap through the gap between the volumes, so a ring stays marked throughout.
                (Float(1 - smoothstep(0.4, 0.65, s)), Float(smoothstep(0.35, 0.6, s))))
    }

    public func encode(_ frame: FrameState, pass: MTLRenderPassDescriptor, size: CGSize,
                       commandBuffer: MTLCommandBuffer) {
        guard let p = pipelines, let target = pass.colorAttachments[0].texture else { return }
        let t = transparentTargets(width: target.width, height: target.height)
        let m = model(frame.kind)
        var u = uniforms(frame, model: m, size: size)
        let uSize = MemoryLayout<Uniforms>.stride

        // Pass 1, multisampled: background and frame. Colour resolves into the output as configured by
        // the caller; depth resolves (or, single-sampled, is stored) into `t.depth` for pass 2.
        if sampleCount > 1 {
            pass.depthAttachment.resolveTexture = t.depth
            pass.depthAttachment.depthResolveFilter = .sample0
            pass.depthAttachment.storeAction = .multisampleResolve
        } else {
            pass.depthAttachment.texture = t.depth
            pass.depthAttachment.storeAction = .store
        }
        func draw(_ enc: MTLRenderCommandEncoder, _ mesh: Mesh, _ inst: MTLBuffer, count: Int) {
            enc.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            enc.setVertexBuffer(inst, offset: 0, index: 1)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32,
                                      indexBuffer: mesh.indices, indexBufferOffset: 0, instanceCount: count)
        }

        guard let opaque = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        opaque.setVertexBytes(&u, length: uSize, index: 2)
        opaque.setFragmentBytes(&u, length: uSize, index: 0)
        opaque.setDepthStencilState(depthOff)
        opaque.setRenderPipelineState(p.background)
        opaque.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        opaque.setDepthStencilState(depthWrite)
        opaque.setRenderPipelineState(p.edge)
        opaque.setVertexBuffer(m.membership, offset: 0, index: 3)
        let straight = frame.stereo == 0
        draw(opaque, straight ? straightTube : m.tube, m.edges, count: m.polytope.edges.count)
        opaque.setRenderPipelineState(p.vertex)
        draw(opaque, sphere, m.vertices, count: m.polytope.vertices.count)
        opaque.endEncoding()

        // Pass 2, single-sampled: faces / cells into the OIT accumulators over the resolved frame. The
        // bubbles' soft Fresnel edges need no multisampling, and blending once per pixel rather than per
        // sample is most of their cost.
        let second = MTLRenderPassDescriptor()
        second.colorAttachments[0].texture = pass.colorAttachments[0].resolveTexture ?? target
        second.colorAttachments[0].loadAction = .load
        second.colorAttachments[0].storeAction = .store
        for (i, tex, clear) in [(1, t.accum, MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)),
                                (2, t.reveal, MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1)),
                                (3, t.backs, MTLClearColor(red: 1e9, green: 1e9, blue: 1e9, alpha: 1e9)),    // kNoBack
                                (4, t.backSurface, MTLClearColor(red: 0, green: 0, blue: 0, alpha: 65535)),
                                (5, t.transmit, MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1))] {
            let a = second.colorAttachments[i]!
            a.texture = tex
            a.loadAction = .clear
            a.storeAction = .dontCare
            a.clearColor = clear
        }
        second.depthAttachment.texture = t.depth
        second.depthAttachment.loadAction = .load
        second.depthAttachment.storeAction = .dontCare
        guard let enc = commandBuffer.makeRenderCommandEncoder(descriptor: second) else { return }
        enc.setVertexBytes(&u, length: uSize, index: 2)
        enc.setFragmentBytes(&u, length: uSize, index: 0)

        enc.setDepthStencilState(depthRead)
        enc.setCullMode(.none)
        if surfaces != .none { enc.setVertexBuffer(discoColors(), offset: 0, index: 5) }
        switch surfaces {
        case .none:
            break
        case .faces:
            enc.setRenderPipelineState(p.face)
            enc.setVertexBuffer(m.faceCentroids, offset: 0, index: 3)
            draw(enc, m.grid, m.faces, count: m.faceCount)
        case .cells:
            enc.setVertexBuffer(m.cellCentroids, offset: 0, index: 3)
            enc.setVertexBuffer(m.cellAnchors, offset: 0, index: 4)
            enc.setVertexBuffer(m.cellGrid.vertices, offset: 0, index: 0)
            enc.setVertexBuffer(m.cellTris, offset: 0, index: 1)
            // Finish a cell before starting the next: no overlapping neighbour can evict its exits.
            // Staged hand-overs never draw two volumes at once.
            let sel = selection(frame, m)
            for (g, weight) in [(sel.a, sel.volume.a), (sel.b, sel.volume.b)] where weight > 0 {
                for r in m.groupRanges[g] {
                    func drawCell(_ pipeline: MTLRenderPipelineState, depth: MTLDepthStencilState) {
                        enc.setRenderPipelineState(pipeline)
                        enc.setDepthStencilState(depth)
                        enc.drawIndexedPrimitives(type: .triangle, indexCount: m.cellGrid.indexCount, indexType: .uint32,
                                                  indexBuffer: m.cellGrid.indices, indexBufferOffset: 0,
                                                  instanceCount: r.count, baseVertex: 0, baseInstance: r.lowerBound)
                    }
                    drawCell(p.cellBack, depth: depthOff)
                    drawCell(p.cell, depth: depthRead)
                }
            }
        }

        enc.setDepthStencilState(depthOff)
        enc.setRenderPipelineState(p.composite)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        if transition == .fade, frame.fade < 0.999 {
            enc.setDepthStencilState(depthOff)
            enc.setRenderPipelineState(p.fade)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        enc.endEncoding()
    }

    /// Presents at least `interval` seconds after the previous frame, so reduced frame rates hold
    /// each frame for the same number of refreshes. Returns false if no drawable was available.
    @discardableResult
    public func draw(_ frame: FrameState, in view: MTKView, interval: Double = 0) -> Bool {
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let cb = queue.makeCommandBuffer() else { return false }
        let target = drawable.texture
        encode(frame, pass: pass, size: CGSize(width: target.width, height: target.height), commandBuffer: cb)
        if interval > 0 {
            cb.present(drawable, afterMinimumDuration: interval)
        } else {
            cb.present(drawable)
        }
        cb.commit()
        return true
    }

    /// GPU milliseconds for each of `frames` offscreen renders, the rotation advancing between them
    /// (development benchmark: compares rendering modes at a given drawable size).
    public func gpuTimes(_ show: Slideshow, width: Int, height: Int, frames: Int) -> [Double] {
        let (pass, _) = offscreenPass(width: width, height: height)
        var times: [Double] = []
        for _ in 0..<frames {
            show.advance(by: 1.0 / 120)
            guard let cb = queue.makeCommandBuffer() else { break }
            encode(show.frame(), pass: pass, size: CGSize(width: width, height: height), commandBuffer: cb)
            cb.commit()
            cb.waitUntilCompleted()
            guard cb.status == .completed else { break }
            times.append((cb.gpuEndTime - cb.gpuStartTime) * 1000)
        }
        return times
    }

    /// Render one frame offscreen and return it as a profiled Display P3 image.
    public func snapshot(_ frame: FrameState, width: Int, height: Int) -> CGImage? {
        precondition(!hdr, "snapshots read back 8-bit Display P3; use an SDR renderer")
        let (pass, resolve) = offscreenPass(width: width, height: height)
        guard let cb = queue.makeCommandBuffer() else { return nil }
        encode(frame, pass: pass, size: CGSize(width: width, height: height), commandBuffer: cb)
        cb.commit()
        cb.waitUntilCompleted()
        guard cb.status == .completed else { return nil }

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        resolve.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: colorSpace,
                       bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue
                                                | CGImageAlphaInfo.premultipliedFirst.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// Offscreen pass (multisampled when sampleCount > 1) and its single-sample resolve texture.
    private func offscreenPass(width: Int, height: Int) -> (MTLRenderPassDescriptor, MTLTexture) {
        func texture(_ format: MTLPixelFormat, samples: Int, usage: MTLTextureUsage, storage: MTLStorageMode) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
            d.textureType = samples > 1 ? .type2DMultisample : .type2D
            d.sampleCount = samples
            d.usage = usage
            d.storageMode = storage
            return device.makeTexture(descriptor: d)!
        }
        let resolve = texture(colorFormat, samples: 1, usage: [.renderTarget, .shaderRead], storage: .shared)
        let pass = MTLRenderPassDescriptor()
        if sampleCount > 1 {
            pass.colorAttachments[0].texture = texture(colorFormat, samples: sampleCount, usage: .renderTarget, storage: .private)
            pass.colorAttachments[0].resolveTexture = resolve
            pass.colorAttachments[0].storeAction = .multisampleResolve
        } else {
            pass.colorAttachments[0].texture = resolve
            pass.colorAttachments[0].storeAction = .store
        }
        pass.colorAttachments[0].loadAction = .clear
        pass.depthAttachment.texture = texture(Self.depthFormat, samples: sampleCount, usage: .renderTarget, storage: .private)
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        return (pass, resolve)
    }
}

// MARK: Matrices (right-handed view, Metal clip depth 0…1)

func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
    let y = 1 / tan(fovY / 2), x = y / aspect, z = far / (near - far)
    return simd_float4x4(columns: ([x, 0, 0, 0], [0, y, 0, 0], [0, 0, z, -1], [0, 0, z * near, 0]))
}

func lookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
    let f = simd_normalize(target - eye)
    let s = simd_normalize(simd_cross(f, up))
    let u = simd_cross(s, f)
    return simd_float4x4(columns: (
        [s.x, u.x, -f.x, 0], [s.y, u.y, -f.y, 0], [s.z, u.z, -f.z, 0],
        [-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1]))
}
