/// A presentation can revisit a cell in any number of selections. The structural
/// frame is the union of their actual boundaries, not all edges between their vertices.
public struct CellSelection: Sendable {
    public enum Kind: Sendable { case single, ring, layer, cellType, orbit }
    public let kind: Kind
    public let cells: [Int]
    public let edges: [Int]
    public let vertices: [Int]
    public internal(set) var caption: String?

    fileprivate init(_ kind: Kind, cells: [Int], geometry: PolytopeGeometry) {
        self.kind = kind
        self.cells = cells
        edges = Set(cells.flatMap { geometry.cellEdges[$0] }).sorted()
        vertices = Set(cells.flatMap { geometry.cellVertices[$0] }).sorted()
    }
}

extension PolytopeGeometry {
    /// Traverse the induced face-adjacency graph. Degree two alone would also
    /// accept a disconnected union of cycles.
    func cycle(_ members: Set<Int>) -> [Int]? {
        guard members.count >= 3, let first = members.min() else { return nil }
        var path = [Int](), current = first
        repeat {
            let adjacent = neighbours[current].intersection(members)
            guard adjacent.count == 2, path.count < members.count else { return nil }
            let next = adjacent.filter { $0 != path.last }.min()!
            path.append(current)
            current = next
        } while current != first
        return path.count == members.count ? path : nil
    }

    public func selection(_ kind: CellSelection.Kind, cells ids: [Int]) throws -> CellSelection {
        let members = Set(ids)
        guard !ids.isEmpty, members.count == ids.count, ids.allSatisfy(cells.indices.contains) else {
            throw GeometryError.invalidSelection
        }
        switch kind {
        case .ring:
            guard let ordered = cycle(members) else { throw GeometryError.notRing }
            return CellSelection(kind, cells: ordered, geometry: self)
        case .single:
            guard ids.count == 1 else { throw GeometryError.invalidSelection }
        case .cellType:
            guard ids.allSatisfy({ cells[$0].type == cells[ids[0]].type }) else { throw GeometryError.invalidSelection }
        case .orbit:
            // A symmetry, not the incidence graph, determines orbit membership.
            throw GeometryError.invalidSelection
        case .layer: break
        }
        return CellSelection(kind, cells: ids, geometry: self)
    }
}

extension Polytope {
    public func orbitSelection(containing cell: Int) throws -> CellSelection {
        guard cellOrbit.indices.contains(cell) else { throw GeometryError.invalidSelection }
        let members = cellOrbit.indices.filter { cellOrbit[$0] == cellOrbit[cell] }
        return CellSelection(.orbit, cells: members, geometry: geometry)
    }
}
