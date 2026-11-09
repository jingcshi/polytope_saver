import Testing
@testable import PolytopeKit

@Suite struct RingTests {
    /// Rings (count × cells): face-connected cycles of cells.
    static let expected: [PolytopeKind: (rings: Int, size: Int)] = [
        .cell8: (2, 4), .cell16: (2, 8), .cell24: (4, 6), .cell120: (12, 10), .cell600: (20, 30),
    ]

    private func neighbours(_ p: Polytope) -> [Set<Int>] {
        var n = [Set<Int>](repeating: [], count: p.cells.count)
        for fc in p.faceCells { n[fc.x].insert(fc.y); n[fc.y].insert(fc.x) }
        return n
    }

    @Test(arguments: Array(expected.keys))
    func ringsAreSingleFaceConnectedCycles(_ kind: PolytopeKind) {
        let p = Polytope.make(kind)
        let n = neighbours(p)
        let (count, size) = Self.expected[kind]!
        #expect(p.cellRingCount == count)
        for r in 0..<p.cellRingCount {
            let cells = Set(p.cells.indices.filter { p.cellRing[$0] == r })
            #expect(cells.count == size)
            // Two face-neighbours within the ring, and connected: one cycle, not several.
            #expect(cells.allSatisfy { n[$0].intersection(cells).count == 2 })
            var seen: Set<Int> = [cells.first!], stack = [cells.first!]
            while let c = stack.popLast() { for d in n[c].intersection(cells) where seen.insert(d).inserted { stack.append(d) } }
            #expect(seen == cells)
        }
    }

    /// Faces count as adjacency only when two cells share a whole polygon.
    @Test(arguments: PolytopeKind.allCases)
    func faceCellsShareWholeFaces(_ kind: PolytopeKind) {
        let p = Polytope.make(kind)
        for (f, fc) in zip(p.faces, p.faceCells) {
            #expect(Set(f).isSubset(of: Set(p.cells[fc.x])) && Set(f).isSubset(of: Set(p.cells[fc.y])))
        }
    }

    @Test func fiveCellKeepsOneOrbit() {
        let p = Polytope.make(.cell5)
        #expect(p.cellRingCount == 1)
    }
}
