import Testing
import simd
@testable import PolytopeKit

@Suite struct UniformTests {
    static let kinds: [PolytopeKind] = [.rectifiedTesseract, .truncatedTesseract, .rectified24, .grandAntiprism]

    @Test(arguments: kinds)
    func inventoriesAndSupports(_ kind: PolytopeKind) {
        let p = Polytope.make(kind), g = p.geometry
        let n = g.inventory
        switch kind {
        case .rectifiedTesseract:
            #expect(n.vertices == 32 && n.edges == 96)
            #expect(n.faceSizes == [3: 64, 4: 24])
            #expect(n.cellTypes == ["cuboctahedra": 8, "tetrahedra": 16])
        case .truncatedTesseract:
            #expect(n.vertices == 64 && n.edges == 128)
            #expect(n.faceSizes == [3: 64, 8: 24])
            #expect(n.cellTypes == ["truncated cubes": 8, "tetrahedra": 16])
        case .rectified24:
            #expect(n.vertices == 96 && n.edges == 288)
            #expect(n.faceSizes == [3: 96, 4: 144])
            #expect(n.cellTypes == ["cuboctahedra": 24, "cubes": 24])
        case .grandAntiprism:
            #expect(n.vertices == 100 && n.edges == 500)
            #expect(n.faceSizes == [3: 700, 5: 20])
            #expect(n.cellTypes == ["pentagonal antiprisms": 20, "tetrahedra": 300])
        default: Issue.record("Unexpected uniform kind")
        }
        #expect(n.characteristic == 0)
        for (id, direction) in p.cellCentres.enumerated() {
            #expect(Polytope.facet(p.vertices, direction: direction) == p.cells[id])
        }
        let figures = p.vertices.indices.map { v in
            p.cells.indices.filter { p.cells[$0].contains(v) }.map { g.cells[$0].type }.sorted()
        }
        #expect(Set(figures).count == 1)
    }

    @Test(arguments: kinds)
    func presentations(_ kind: PolytopeKind) {
        let p = Polytope.make(kind)
        #expect(Set(p.selections.flatMap(\.cells)) == Set(p.cells.indices))
        #expect(p.selections.allSatisfy { $0.caption != nil })
        #expect(p.selections.contains { group in Set(group.cells.map { p.geometry.cells[$0].type }).count == 2 })
        if kind == .grandAntiprism {
            let rings = p.selections.filter { $0.kind == .ring }
            #expect(rings.allSatisfy { $0.cells.count == 10 })
            #expect(Set(rings.map(\.cells)).count == 2)
            #expect(Set(rings.flatMap(\.cells)).count == 20)
            #expect(rings.flatMap(\.cells).allSatisfy { p.geometry.cells[$0].type == "pentagonal antiprisms" })
            let interface = p.selections.filter { $0.cells.count == 22 }
            #expect(interface.count == 10)
            #expect(Set(interface.flatMap(\.cells)).count == 220)
        }
    }
}
