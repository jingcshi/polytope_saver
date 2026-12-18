import simd

public enum GeometryError: Error, Equatable {
    case emptyGeometry, invalidVertex(Int), invalidEdge(Int), invalidFace(Int)
    case invalidCell(Int), openBoundary(Int), inconsistentFace(Int)
    case invalidSelection, notRing
}

/// Orientation of a polygon's stored vertex cycle as seen from one incident cell.
public struct OrientedFace: Sendable {
    public let face: Int
    public var reversed: Bool

    public init(_ face: Int, reversed: Bool) {
        self.face = face
        self.reversed = reversed
    }
}

public struct Cell: Sendable {
    /// Geometric type, independent of the cell's symmetry orbit and presentation.
    public let type: String
    public var faces: [OrientedFace]

    public init(type: String, faces: [OrientedFace]) {
        self.type = type
        self.faces = faces
    }
}

/// A closed, oriented polychoron. Indices identify elements, not their coordinates.
/// A polygon is stored in traversal order, never re-sorted by angle here.
public struct PolytopeGeometry: Sendable {
    public let vertices: [Vec4]
    public let edges: [SIMD2<Int>]
    public let faces: [[Int]]
    public let cells: [Cell]
    /// Edge i joins vertex i to its successor in the corresponding face.
    public let faceEdges: [[Int]]
    public let faceCells: [SIMD2<Int>]
    public let cellVertices: [[Int]]
    public let cellEdges: [[Int]]
    public let neighbours: [Set<Int>]

    /// Derive reverse incidence from explicit boundaries. No convex hull, edge-length
    /// heuristic or assumptions about which cells may share vertices are needed.
    public init(vertices: [Vec4], edges: [SIMD2<Int>], faces: [[Int]], cells: [Cell]) throws {
        guard !cells.isEmpty else { throw GeometryError.emptyGeometry }
        for (i, v) in vertices.enumerated() where !simd_length_squared(v).isFinite {
            throw GeometryError.invalidVertex(i)
        }
        func key(_ a: Int, _ b: Int) -> SIMD2<Int> { [min(a, b), max(a, b)] }
        var index = [SIMD2<Int>: Int]()
        for (i, e) in edges.enumerated() {
            guard vertices.indices.contains(e.x), vertices.indices.contains(e.y), e.x != e.y,
                  index.updateValue(i, forKey: key(e.x, e.y)) == nil else { throw GeometryError.invalidEdge(i) }
        }
        var faceEdges = [[Int]]()
        for (i, face) in faces.enumerated() {
            guard face.count >= 3, Set(face).count == face.count else { throw GeometryError.invalidFace(i) }
            faceEdges.append(try face.indices.map { j in
                let pair = key(face[j], face[(j + 1) % face.count])
                guard let e = index[pair] else { throw GeometryError.invalidFace(i) }
                return e
            })
        }

        var owners = Array(repeating: SIMD2<Int>(repeating: -1), count: faces.count)
        var cellVertices = [[Int]](), cellEdges = [[Int]]()
        for (i, cell) in cells.enumerated() {
            guard !cell.type.isEmpty, cell.faces.count >= 4 else { throw GeometryError.invalidCell(i) }
            var seen = Set<Int>(), verticesHere = Set<Int>()
            var directions = [Int: [Bool]]()
            for ref in cell.faces {
                let f = ref.face, side = ref.reversed ? 1 : 0
                guard faces.indices.contains(f), seen.insert(f).inserted else { throw GeometryError.invalidCell(i) }
                guard owners[f][side] == -1 else { throw GeometryError.inconsistentFace(f) }
                owners[f][side] = i
                verticesHere.formUnion(faces[f])
                for (j, e) in faceEdges[f].enumerated() {
                    let forward = edges[e].x == faces[f][j]
                    directions[e, default: []].append(forward != ref.reversed)
                }
            }
            // The boundary of each cell has zero boundary: each edge occurs once each way.
            guard directions.values.allSatisfy({ $0.count == 2 && $0[0] != $0[1] }) else {
                throw GeometryError.openBoundary(i)
            }
            cellVertices.append(verticesHere.sorted())
            cellEdges.append(directions.keys.sorted())
        }
        var neighbours = Array(repeating: Set<Int>(), count: cells.count)
        for (f, pair) in owners.enumerated() {
            guard pair.x >= 0, pair.y >= 0 else { throw GeometryError.inconsistentFace(f) }
            neighbours[pair.x].insert(pair.y)
            neighbours[pair.y].insert(pair.x)
        }
        let usedEdges = Set(faceEdges.joined()), usedVertices = Set(cellVertices.joined())
        if let e = edges.indices.first(where: { !usedEdges.contains($0) }) { throw GeometryError.invalidEdge(e) }
        if let v = vertices.indices.first(where: { !usedVertices.contains($0) }) { throw GeometryError.invalidVertex(v) }
        self.vertices = vertices
        self.edges = edges
        self.faces = faces
        self.cells = cells
        self.faceEdges = faceEdges
        self.faceCells = owners
        self.cellVertices = cellVertices
        self.cellEdges = cellEdges
        self.neighbours = neighbours
    }
}
