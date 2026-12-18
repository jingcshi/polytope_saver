import simd

public enum PolytopeKind: Int, CaseIterable, Codable, Sendable {
    case cell5, cell8, cell16, cell24, cell120, cell600
    case rectifiedTesseract, truncatedTesseract, rectified24, grandAntiprism

    public static let classics: [Self] = [.cell5, .cell8, .cell16, .cell24, .cell120, .cell600]
}

public struct PolytopeInfo: Sendable {
    public private(set) var profile: PolytopeProfile = .regular
    public let name: String
    public private(set) var altName: String? = nil
    public private(set) var schlafli: String? = nil
    public private(set) var cellType: String? = nil
    public private(set) var faceType: String? = nil
    public let vertexFigure: String
    public let symmetry: String
    public let symmetryOrder: Int
    /// 3D analogue of the polytope. 24-cell is unique to 4D.
    public private(set) var analogue: String? = nil
    /// Interior angle between adjacent cells, in degrees.
    public private(set) var dichoralAngle: Double? = nil
    public private(set) var dual: String? = nil
}

extension PolytopeKind {
    public var info: PolytopeInfo {
        switch self {
        case .cell5:
            return PolytopeInfo(name: "5-cell", altName: "pentachoron", schlafli: "{3,3,3}",
                                cellType: "tetrahedra", faceType: "triangles", vertexFigure: "tetrahedron",
                                symmetry: "A₄", symmetryOrder: 120, analogue: "tetrahedron", dichoralAngle: 75.5225, dual: "self-dual")
        case .cell8:
            return PolytopeInfo(name: "8-cell", altName: "tesseract", schlafli: "{4,3,3}",
                                cellType: "cubes", faceType: "squares", vertexFigure: "tetrahedron",
                                symmetry: "B₄", symmetryOrder: 384, analogue: "cube", dichoralAngle: 90, dual: "16-cell")
        case .cell16:
            return PolytopeInfo(name: "16-cell", altName: "hexadecachoron", schlafli: "{3,3,4}",
                                cellType: "tetrahedra", faceType: "triangles", vertexFigure: "octahedron",
                                symmetry: "B₄", symmetryOrder: 384, analogue: "octahedron", dichoralAngle: 120, dual: "8-cell")
        case .cell24:
            return PolytopeInfo(name: "24-cell", altName: "icositetrachoron", schlafli: "{3,4,3}",
                                cellType: "octahedra", faceType: "triangles", vertexFigure: "cube",
                                symmetry: "F₄", symmetryOrder: 1152, dichoralAngle: 120, dual: "self-dual")
        case .cell120:
            return PolytopeInfo(name: "120-cell", altName: "hecatonicosachoron", schlafli: "{5,3,3}",
                                cellType: "dodecahedra", faceType: "pentagons", vertexFigure: "tetrahedron",
                                symmetry: "H₄", symmetryOrder: 14400, analogue: "dodecahedron", dichoralAngle: 144, dual: "600-cell")
        case .cell600:
            return PolytopeInfo(name: "600-cell", altName: "hexacosichoron", schlafli: "{3,3,5}",
                                cellType: "tetrahedra", faceType: "triangles", vertexFigure: "icosahedron",
                                symmetry: "H₄", symmetryOrder: 14400, analogue: "icosahedron", dichoralAngle: 164.4775, dual: "120-cell")
        case .rectifiedTesseract:
            return PolytopeInfo(profile: .uniform(WythoffChain(4, 3, 3, active: [1])),
                                name: "Rectified 8-cell",
                                vertexFigure: "triangular prism", symmetry: "B₄", symmetryOrder: 384)
        case .truncatedTesseract:
            return PolytopeInfo(profile: .uniform(WythoffChain(4, 3, 3, active: [0, 1])),
                                name: "Truncated 8-cell",
                                vertexFigure: "triangular pyramid", symmetry: "B₄", symmetryOrder: 384)
        case .rectified24:
            return PolytopeInfo(profile: .uniform(WythoffChain(3, 4, 3, active: [1])),
                                name: "Rectified 24-cell",
                                vertexFigure: "triangular prism", symmetry: "F₄", symmetryOrder: 1152)
        case .grandAntiprism:
            return PolytopeInfo(profile: .exceptional("Two linked rings of ten pentagonal antiprisms"),
                                name: "Grand antiprism", altName: "exceptional uniform polychoron",
                                vertexFigure: "12 triangles and 2 quadrilaterals",
                                symmetry: "H₂ × H₂ extension", symmetryOrder: 400)
        }
    }

    var isSimplicial: Bool { self == .cell5 || self == .cell16 || self == .cell600 }

    /// Rotation whose orbits follow the polytope's rings, and the smallest angle
    /// at which it maps the polytope onto itself.
    public var naturalRotation: (rotation: NaturalRotation, period: Double) {
        let phi = (1 + 5.0.squareRoot()) / 2
        switch self {
        case .cell5: return (.petrie, 2 * .pi / 5)
        case .cell8, .cell16, .rectifiedTesseract, .truncatedTesseract:
            return (.leftIsoclinic(axis: [1, 0, 0]), .pi / 2)
        case .cell24, .rectified24: return (.leftIsoclinic(axis: [1, 1, 1]), .pi / 3)
        case .cell120, .cell600, .grandAntiprism:
            return (.leftIsoclinic(axis: [1, 1 / phi, 0]), .pi / 5)
        }
    }
}

/// A uniform 4-polytope inscribed in the unit 3-sphere.
public struct Polytope: Sendable {
    public let kind: PolytopeKind
    public let geometry: PolytopeGeometry
    public var vertices: [Vec4] { geometry.vertices }
    public var edges: [SIMD2<Int>] { geometry.edges }
    public var faces: [[Int]] { geometry.faces }
    public var faceCells: [SIMD2<Int>] { geometry.faceCells }
    public var cells: [[Int]] { geometry.cellVertices }
    /// Unit direction of each cell's centre.
    public let cellCentres: [Vec4]
    /// Orbit index of each vertex under the natural rotation's period step.
    public let vertexRing: [Int]
    public let cellOrbit: [Int]
    public let selections: [CellSelection]
    /// Ring index of each cell: a union of cell orbits forming one face-connected cycle (see `faceRings`);
    /// the 5-cell keeps its single orbit.
    public let cellRing: [Int]

    public var edgeLength: Double { simd_distance(vertices[edges[0].x], vertices[edges[0].y]) }
    public var ringCount: Int { (vertexRing.max() ?? -1) + 1 }
    public var cellRingCount: Int { (cellRing.max() ?? -1) + 1 }
}
