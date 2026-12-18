import Testing
@testable import PolytopeKit

@Suite struct IncidenceTests {
    @Test(arguments: PolytopeKind.allCases)
    func boundariesClose(_ kind: PolytopeKind) throws {
        let p = Polytope.make(kind)
        let g = p.geometry
        var uses = Array(repeating: [Bool](), count: g.faces.count)
        for (id, cell) in g.cells.enumerated() {
            if let type = kind.info.cellType { #expect(cell.type == type) }
            var directed = [SIMD2<Int>: Int]()
            for ref in cell.faces {
                uses[ref.face].append(ref.reversed)
                let face = g.faces[ref.face]
                let boundary = ref.reversed ? Array(face.reversed()) : face
                for (a, b) in zip(boundary, boundary.dropFirst() + [boundary[0]]) {
                    directed[[a,b], default: 0] += 1
                }
            }
            #expect(directed.allSatisfy { edge, count in count == 1 && directed[[edge.y, edge.x]] == 1 })
            #expect(directed.count == 2 * g.cellEdges[id].count)
            #expect(g.neighbours[id].count == cell.faces.count)
        }
        #expect(uses.allSatisfy { $0.count == 2 && $0[0] != $0[1] })
        #expect(g.faceEdges.enumerated().allSatisfy { i, ids in ids.count == g.faces[i].count })
    }

    @Test func malformedBoundariesAreRejected() {
        let g = Polytope.make(.cell8).geometry
        var faces = g.faces
        faces[0].swapAt(0, 1) // A square diagonal is not an edge.
        #expect(throws: GeometryError.self) {
            try PolytopeGeometry(vertices: g.vertices, edges: g.edges, faces: faces, cells: g.cells)
        }
        var cells = g.cells
        cells[0].faces[0].reversed.toggle()
        #expect(throws: GeometryError.self) {
            try PolytopeGeometry(vertices: g.vertices, edges: g.edges, faces: g.faces, cells: cells)
        }
        cells[0].faces.removeFirst()
        #expect(throws: GeometryError.self) {
            try PolytopeGeometry(vertices: g.vertices, edges: g.edges, faces: g.faces, cells: cells)
        }
    }

    @Test(arguments: [PolytopeKind.cell16, .cell600])
    func disconnectedOrbitsAreNotRings(_ kind: PolytopeKind) throws {
        let p = Polytope.make(kind)
        let orbit = try p.orbitSelection(containing: 0)
        #expect(orbit.kind == .orbit)
        #expect(orbit.cells.count == (kind == .cell16 ? 4 : 10))
        #expect(orbit.cells.allSatisfy { p.geometry.neighbours[$0].isDisjoint(with: orbit.cells) })
        #expect(Set(orbit.cells).isStrictSubset(of: Set(p.selections[0].cells)))
        #expect(throws: GeometryError.notRing) { try p.geometry.selection(.ring, cells: orbit.cells) }
    }

    @Test func selectionsNeedNotPartitionOrFollowOrbits() throws {
        let p = Polytope.make(.cell16)
        #expect(throws: GeometryError.self) { try p.geometry.selection(.layer, cells: []) }
        #expect(throws: GeometryError.self) { try p.geometry.selection(.layer, cells: [1, 1]) }
        #expect(throws: GeometryError.self) { try p.geometry.selection(.layer, cells: [16]) }
        let a = try p.geometry.selection(.layer, cells: [0, 1])
        let b = try p.geometry.selection(.layer, cells: [1, 2, 3])
        #expect(Set(a.cells).intersection(b.cells) == [1])
        #expect(Set(a.edges) == Set(p.geometry.cellEdges[0] + p.geometry.cellEdges[1]))
        #expect(Set(a.vertices) == Set(p.cells[0] + p.cells[1]))
    }

    @Test(arguments: PolytopeKind.classics)
    func regularSelectionsAreOrderedAndComplete(_ kind: PolytopeKind) {
        let p = Polytope.make(kind)
        #expect(p.selections.flatMap(\.cells).sorted() == Array(p.cells.indices))
        for group in p.selections {
            if kind == .cell5 {
                #expect(group.kind == .single && group.cells.count == 1)
            } else {
                #expect(group.kind == .ring)
                for (a, b) in zip(group.cells, group.cells.dropFirst() + [group.cells[0]]) {
                    #expect(p.geometry.neighbours[a].contains(b))
                }
            }
        }
    }
}
