/// Rank-four string diagrams, numbered from the vertex end of the base symbol.
public struct WythoffChain: Equatable, Sendable {
    public let orders: [Int]
    public let active: Set<Int>

    public init(_ p: Int, _ q: Int, _ r: Int, active: Set<Int>) {
        precondition(min(p, q, r) >= 3 && !active.isEmpty && active.isSubset(of: 0...3))
        orders = [p, q, r]
        self.active = active
    }

    public var symbol: String {
        let indices = active.sorted().map { ["₀", "₁", "₂", "₃"][$0] }.joined(separator: ",")
        return "t\(indices){\(orders.map(String.init).joined(separator: ","))}"
    }
}

public enum PolytopeProfile: Sendable {
    case regular
    case star(density: Int?)
    case uniform(WythoffChain)
    case exceptional(String)
}

public struct Inventory: Sendable {
    public let vertices, edges, faces, cells: Int
    public var characteristic: Int { vertices - edges + faces - cells }
    public let cellTypes: [String: Int]
    public let faceSizes: [Int: Int]
}

extension PolytopeGeometry {
    public var inventory: Inventory {
        Inventory(vertices: vertices.count, edges: edges.count, faces: faces.count, cells: cells.count,
                  cellTypes: cells.reduce(into: [:]) { $0[$1.type, default: 0] += 1 },
                  faceSizes: faces.reduce(into: [:]) { $0[$1.count, default: 0] += 1 })
    }
}
