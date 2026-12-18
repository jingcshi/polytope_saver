import simd

extension Polytope {
    /// Rectification leaves one midpoint per edge. For an octagonal cut the
    /// remaining length 1−2t must equal the corner chord √2 t.
    static func cutEdges(_ kind: PolytopeKind) -> Polytope {
        let parent = make(kind == .rectified24 ? .cell24 : .cell8)
        let truncate = kind == .truncatedTesseract
        let t = truncate ? 1 / (2 + sqrt(2.0)) : 0.5
        var points = [Vec4]()
        for edge in parent.edges {
            let a = parent.vertices[edge.x], b = parent.vertices[edge.y]
            points.append(simd_normalize((1 - t) * a + t * b))
            if truncate { points.append(simd_normalize(t * a + (1 - t) * b)) }
        }
        // The two families of supporting planes come from old cells and old vertices.
        let cells = (parent.cellCentres + parent.vertices).map { facet(points, direction: $0) }
        let inherited = Array(repeating: truncate ? "truncated cubes" : "cuboctahedra", count: parent.cells.count)
        let corners = Array(repeating: kind == .rectified24 ? "cubes" : "tetrahedra", count: parent.vertices.count)
        return convex(kind, points, edges(points), cells, types: inherited + corners)
    }

    /// The 600-cell's left quaternion step carries 1 and k around orthogonal
    /// great decagons. Each deleted vertex exposes its ten remaining neighbours.
    static func grandAntiprism() -> Polytope {
        let parent = make(.cell600)
        let seeds: [Vec4] = [[1, 0, 0, 0], [0, 0, 0, 1]]
        let removed = seeds.flatMap { seed in
            let orbit = parent.vertexRing[parent.vertices.firstIndex(of: seed)!]
            return parent.vertices.indices.filter { parent.vertexRing[$0] == orbit }
        }
        let deleted = Set(removed)
        let kept = parent.vertices.indices.filter { !deleted.contains($0) }
        let points = kept.map { parent.vertices[$0] }
        let antiprisms = removed.map { facet(points, direction: parent.vertices[$0]) }
        let indices = Dictionary(uniqueKeysWithValues: zip(kept, points.indices))
        let tetrahedra = parent.cells.filter { deleted.isDisjoint(with: $0) }.map { cell in
            cell.map { indices[$0]! }
        }
        let types = Array(repeating: "pentagonal antiprisms", count: antiprisms.count)
            + Array(repeating: "tetrahedra", count: tetrahedra.count)
        return convex(.grandAntiprism, points, edges(points), antiprisms + tetrahedra, types: types)
    }
}

extension PolytopeGeometry {
    /// Alternate pure symmetry orbits with a local view across a real interface.
    /// The cut cells at old vertices need not be adjacent to one another.
    func uniformSelections(_ kind: PolytopeKind, orbit: [Int]) throws -> [CellSelection] {
        let groups = Dictionary(grouping: cells.indices) { orbit[$0] }.sorted { $0.key < $1.key }.map(\.value)
        let primary = groups.filter { cells[$0[0]].type == cells[0].type }
        let secondary = groups.filter { cells[$0[0]].type != cells[0].type }
        var result = [CellSelection]()
        func add(_ type: CellSelection.Kind, _ ids: [Int], _ text: String) throws {
            var group = try selection(type, cells: ids)
            group.caption = text
            result.append(group)
        }
        if kind == .grandAntiprism {
            // A tetrahedron on an antiprism's triangular wall belongs to its
            // neighbourhood. The remaining tetrahedra form the middle layer.
            let wall = Set(primary.joined().flatMap { neighbours[$0] })
            let middle = secondary.filter { wall.isDisjoint(with: $0) }
            // Reprise the two rings about once per projection. Then trace
            // corresponding positions around both rims in cyclic order.
            let rings = try primary.map { try selection(.ring, cells: $0).cells }
            for (i, group) in middle.enumerated() {
                if i.isMultiple(of: 4) {
                    try add(.ring, primary[0], "First ring · 10 antiprisms joined at pentagons")
                    try add(.ring, primary[1], "Second ring · 10 antiprisms in the orthogonal plane")
                    try add(.layer, primary.flatMap { $0 }, "Two linked rings · 20 pentagonal antiprisms")
                }
                var pair = [Int]()
                for ring in rings {
                    let c = ring[i]
                    let adjacent = neighbours[c].filter { cells[$0].type == "tetrahedra" }.sorted()
                    pair += [c] + adjacent
                }
                try add(.layer, pair, "Each antiprism meets ten tetrahedra at triangles")
                try add(.layer, group, "Between the rings · 10 tetrahedra in a rotation orbit")
            }
        } else {
            for (i, group) in secondary.enumerated() {
                let first = primary[i % primary.count]
                try add(.cellType, first, "\(first.count) \(cells[first[0]].type) from the original cells")
                try add(.cellType, group, "\(group.count) \(cells[group[0]].type) at the original vertices")
                let c = group[0]
                let note = kind == .rectified24 ? "A cube meets six cuboctahedra at squares"
                    : "A tetrahedron meets four \(cells[first[0]].type) at triangles"
                try add(.layer, [c] + neighbours[c].sorted(), note)
            }
        }
        precondition(Set(result.flatMap(\.cells)) == Set(cells.indices))
        return result
    }
}
